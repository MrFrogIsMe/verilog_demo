// cam_frontend: 鏡頭縮圖 -> 剪影的每列左右邊界，輸出和 frame_rx 一樣的寫入訊號（網頁做的事搬進 FPGA）。
//
//   每張新縮圖（frame_tgl 變化）掃一次 60 列 x 40 格，每格 2 個時脈（讀 RAM、用資料）：
//     背景差 |亮度 - 背景| > THRESH 的格子是人
//     去雜點：左右都沒有鄰居的格子不算（和網頁 rowSpans 一樣）
//     每列最左、最右的格子 -> 寫出 waddr = 2 x 列（左）、2 x 列 + 1（右），沒有人寫 0x3F
//     MIRROR = 1 時左右翻轉，大螢幕上像照鏡子（和網頁一樣）
//   一張掃完拉 good 一個時脈。
//
//   拍背景：capture 脈衝之後的下一張開始，連續 16 張的亮度加總存在背景 RAM（每格 12 位元），
//           背景 = 加總 / 16。拍的期間和拍好之前都當作畫面裡沒有人（每列都寫 0x3F）。
module cam_frontend #(
    parameter [7:0] THRESH = 8'd30,
    parameter       MIRROR = 1
)(
    input  wire        clk,
    input  wire        rst,
    input  wire        frame_tgl,    // 鏡頭時脈那邊來的，這裡同步
    input  wire        capture,      // 拍背景
    output wire [11:0] gaddr,        // 讀縮圖 RAM（晚一個時脈出資料）
    input  wire [7:0]  gdata,
    output reg         we,
    output reg  [6:0]  waddr,
    output reg  [5:0]  wdata,
    output reg         good,
    output reg         bg_ready,
    output reg         capturing
);

    localparam [5:0] EMPTY = 6'h3F;
    localparam [2:0] IDLE = 3'd0, READ = 3'd1, USE = 3'd2, LEFT = 3'd3, RIGHT = 3'd4, DONE = 3'd5;

    reg [2:0]  state;
    reg [5:0]  row, col;
    reg [2:0]  tsync;
    reg        cap_pend;
    reg [3:0]  cap_n;
    reg [39:0] mask;          // 這一列每格是不是人，bit i = 第 i 格

    assign gaddr = {row, 5'd0} + {2'd0, row, 3'd0} + {6'd0, col};   // row * 40 + col

    // ---- 背景 RAM：每格 16 張亮度的加總 ----
    reg [11:0] bg_mem [0:2399];
    reg [11:0] bg_q;
    integer i;
    initial for (i = 0; i < 2400; i = i + 1) bg_mem[i] = 12'd0;

    wire [7:0]  bg   = bg_q[11:4];
    wire [7:0]  diff = (gdata > bg) ? gdata - bg : bg - gdata;
    wire        is_person = bg_ready && (diff > THRESH);
    wire        bg_we = (state == USE) && capturing;
    wire [11:0] bg_new = (cap_n == 4'd0) ? {4'd0, gdata} : bg_q + {4'd0, gdata};

    always @(posedge clk) begin
        bg_q <= bg_mem[gaddr];
        if (bg_we) bg_mem[gaddr] <= bg_new;
    end

    // ---- 一列的左右邊界 ----
    wire [39:0] solid = mask & ({mask[38:0], 1'b0} | {1'b0, mask[39:1]});

    function [5:0] lowest(input [39:0] v);
        integer k;
        begin
            lowest = EMPTY;
            for (k = 39; k >= 0; k = k - 1) if (v[k]) lowest = k;
        end
    endfunction

    function [5:0] highest(input [39:0] v);
        integer k;
        begin
            highest = EMPTY;
            for (k = 0; k < 40; k = k + 1) if (v[k]) highest = k;
        end
    endfunction

    wire [5:0] lo = lowest(solid);
    wire [5:0] hi = highest(solid);
    wire       found = (lo != EMPTY);
    wire [5:0] out_l = !found ? EMPTY : (MIRROR ? 6'd39 - hi : lo);
    wire [5:0] out_r = !found ? EMPTY : (MIRROR ? 6'd39 - lo : hi);

    wire new_frame = tsync[2] ^ tsync[1];

    always @(posedge clk) begin
        if (rst) begin
            state     <= IDLE;
            row       <= 6'd0;
            col       <= 6'd0;
            tsync     <= 3'd0;
            cap_pend  <= 1'b0;
            cap_n     <= 4'd0;
            mask      <= 40'd0;
            we        <= 1'b0;
            waddr     <= 7'd0;
            wdata     <= 6'd0;
            good      <= 1'b0;
            bg_ready  <= 1'b0;
            capturing <= 1'b0;
        end else begin
            tsync <= {tsync[1:0], frame_tgl};
            we    <= 1'b0;
            good  <= 1'b0;
            if (capture) cap_pend <= 1'b1;

            case (state)
                IDLE: if (new_frame) begin
                    row   <= 6'd0;
                    col   <= 6'd0;
                    state <= READ;
                    if (cap_pend || capture) begin       // 從這一張開始拍背景
                        cap_pend  <= 1'b0;
                        capturing <= 1'b1;
                        bg_ready  <= 1'b0;
                        cap_n     <= 4'd0;
                    end
                end
                READ: state <= USE;                      // 位址已經送出，等 RAM
                USE: begin
                    mask[col] <= is_person;
                    if (col == 6'd39) begin
                        state <= LEFT;
                    end else begin
                        col   <= col + 6'd1;
                        state <= READ;
                    end
                end
                LEFT: begin
                    we    <= 1'b1;
                    waddr <= {row, 1'b0};
                    wdata <= out_l;
                    state <= RIGHT;
                end
                RIGHT: begin
                    we    <= 1'b1;
                    waddr <= {row, 1'b1};
                    wdata <= out_r;
                    col   <= 6'd0;
                    if (row == 6'd59) begin
                        state <= DONE;
                    end else begin
                        row   <= row + 6'd1;
                        state <= READ;
                    end
                end
                default: begin   // DONE
                    good  <= 1'b1;
                    state <= IDLE;
                    if (capturing) begin
                        cap_n <= cap_n + 4'd1;
                        if (cap_n == 4'd15) begin
                            capturing <= 1'b0;
                            bg_ready  <= 1'b1;
                        end
                    end
                end
            endcase
        end
    end

endmodule
