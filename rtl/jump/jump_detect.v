// jump_detect: 看頭頂有沒有往上跑，判斷起跳（2026/12/06 從重心改成頭頂）。
//
//   頭頂 head 由 frame_stats 給：最上面連續兩列都有剪影的那一列，頭上方的單列雜點不算。
//   列號越小越高，所以上升量 rise = 基準 - 目前頭頂。位置用 1/256 列為單位（Q8）。
//
//   NONE ──有人──> CALIB ──滿 16 幀──> STAND <──落回──> AIR
//     ^              ^                                │
//     └─沒人（任何狀態）  └────────── 在空中超過 MAX_AIR 幀 ┘
//
//   門檻 N = 3 + margin_sel - 2 x margin_low 列（SW4..SW2 加、SW5 降 2，1..10 列）。
//   站得近、人在畫面裡大，站著也誤判就調高；跳了沒反應就撥 SW5 降低黃線。
//   STAND：rise >= N 列 -> AIR，jump 拉高一個時脈
//          沒跳時，基準每幀往目前頭頂靠近 1/16，跟上慢慢的移動（走近走遠）
//   AIR  ：rise < N/2 列才算落地
//
// 防抖動：
//   1. 頭頂要連續兩列（frame_stats），單列雜點不會讓頭頂突然變高
//   2. 基準是 16 幀平均，之後每幀只追 1/16，頭頂上下閃 1 列不會讓基準亂跳
//   3. 起跳和落地門檻不同（N 和 N/2），頭頂停在門檻附近不會連續觸發
//   4. 落地後 COOLDOWN 幀內不判斷也不追基準，落地時膝蓋彎、身體回彈不會被當成第二跳
//
// 畫線用的輸出（列號，0..59，給左上剪影小視窗）：
//   base_row 站姿頭頂（紅）、thr_row 起跳門檻（黃）、cur_row 目前頭頂（綠）
//   頭頂太靠近畫面上緣時門檻是負的，thr_row 會大於 59，黃線就不畫（表示要往後站）
//   ref_ok = 站立或跳起時基準和門檻才有意義；cur_ok = 畫面裡有人
module jump_detect #(
    parameter MIN_PIXELS = 40,   // 少於這麼多格視為畫面裡沒有人
    parameter MAX_AIR    = 45,   // 1.5 秒
    parameter COOLDOWN   = 6     // 0.2 秒
)(
    input  wire        clk,
    input  wire        rst,
    input  wire        stats_valid,
    input  wire [11:0] count,
    input  wire [5:0]  head,
    input  wire        head_ok,
    input  wire [2:0]  margin_sel,
    input  wire        margin_low,   // 1 = 黃線往下 2 列（更靈敏）
    output reg         jump,
    output reg  [1:0]  phase,
    output reg  [7:0]  jumps,
    output wire [5:0]  base_row,
    output wire [5:0]  thr_row,
    output reg  [5:0]  cur_row,
    output wire        ref_ok,
    output reg         cur_ok
);

    localparam [1:0] NONE = 2'd0, CALIB = 2'd1, STAND = 2'd2, AIR = 2'd3;
    localparam [4:0] CALIB_FRAMES = 5'd16;

    reg [13:0] base_y;    // 站姿頭頂，Q8
    reg [9:0]  cal_sum;   // 校正時頭頂列號加總（16 幀 = Q4）
    reg [4:0]  frames;
    reg [6:0]  air;
    reg [2:0]  cool;

    wire [13:0] cur_q8 = {head, 8'b0};
    wire [3:0]  n_rows = 4'd3 + {1'b0, margin_sel} - {2'd0, margin_low, 1'b0};
    wire [13:0] thr_q8 = {2'd0, n_rows, 8'b0};
    wire [13:0] land_q8 = {3'd0, n_rows, 7'b0};   // N/2

    wire signed [15:0] rise     = $signed({2'b00, base_y}) - $signed({2'b00, cur_q8});
    wire signed [15:0] dy       = -rise;
    wire signed [15:0] rise_thr = $signed({2'b00, thr_q8});
    wire signed [15:0] land_thr = $signed({2'b00, land_q8});

    // 往目前頭頂靠近 1/16。取位元的結果是無號數，負數要自己補符號位元。
    wire [13:0] base_y_next = base_y + {{2{dy[15]}}, dy[15:4]};
    wire [9:0]  cal_next    = cal_sum + {4'd0, head};

    wire [13:0] thr_y = base_y - thr_q8;
    assign base_row = base_y[13:8];
    assign thr_row  = thr_y[13:8];
    assign ref_ok   = (phase == STAND) || (phase == AIR);

    always @(posedge clk) begin
        if (rst) begin
            jump    <= 1'b0;
            phase   <= NONE;
            jumps   <= 8'd0;
            base_y  <= 14'd0;
            cal_sum <= 10'd0;
            frames  <= 5'd0;
            air     <= 7'd0;
            cool    <= 3'd0;
            cur_row <= 6'd0;
            cur_ok  <= 1'b0;
        end else begin
            jump <= 1'b0;

            if (stats_valid) begin
                if (count < MIN_PIXELS || !head_ok) begin
                    phase  <= NONE;              // 沒人：重來，但保留次數
                    cur_ok <= 1'b0;
                    air    <= 7'd0;
                    cool   <= 3'd0;
                end else begin
                    cur_row <= head;
                    cur_ok  <= 1'b1;
                    case (phase)
                        NONE: begin
                            phase   <= CALIB;
                            cal_sum <= {4'd0, head};
                            frames  <= 5'd1;
                        end
                        CALIB: begin
                            cal_sum <= cal_next;
                            frames  <= frames + 5'd1;
                            if (frames + 5'd1 == CALIB_FRAMES) begin
                                base_y <= {cal_next, 4'b0};   // 16 幀加總 = Q4，再補成 Q8
                                phase  <= STAND;
                                cool   <= 3'd0;
                            end
                        end
                        STAND: begin
                            if (cool != 3'd0) begin
                                cool <= cool - 3'd1;      // 剛落地：不判斷、不追基準
                            end else if (rise >= rise_thr) begin
                                phase <= AIR;
                                jump  <= 1'b1;
                                jumps <= jumps + 8'd1;
                                air   <= 7'd0;
                            end else begin
                                base_y <= base_y_next;
                            end
                        end
                        default: begin   // AIR
                            if (rise < land_thr) begin
                                phase <= STAND;
                                cool  <= COOLDOWN;
                            end else if (air + 7'd1 > MAX_AIR) begin
                                phase   <= CALIB;
                                cal_sum <= {4'd0, head};
                                frames  <= 5'd1;
                                air     <= 7'd0;
                            end else begin
                                air <= air + 7'd1;
                            end
                        end
                    endcase
                end
            end
        end
    end

endmodule
