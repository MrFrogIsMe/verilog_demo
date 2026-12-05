// jump_detect: 從每幀剪影的統計判斷有沒有起跳（和網頁 jump-core.mjs 同一套規則）。
//
//   重心列 cy = sum_y / count（用 divider 算，小數 4 位），身高 h = bottom - top + 1。
//   位置都用 1/256 列為單位（Q8），列號越小越高，所以「上升量」= 基準 - 目前。
//
//   NONE ──有人──> CALIB ──滿 16 幀──> STAND <──落回──> AIR
//     ^              ^                                │
//     └─沒人（任何狀態）  └────────── 在空中超過 MAX_AIR 幀 ┘
//
//   STAND：上升 > 身高 x 3/64（約 4.7%）連續 CONFIRM 幀 -> AIR，jump 拉高一個時脈
//          沒跳時，基準每幀往目前位置靠近 1/16，跟上慢慢的移動
//   AIR  ：上升 < 身高/32（約 3%）才算落地，才能再跳下一次
//
// 門檻用移位相加（1/32 + 1/64），不需要乘法器。
// 2026/12/05 上板實測跳了常常沒反應，門檻從 1/16 降到 3/64、CONFIRM 從 2 改成 1。
//
// 畫線用的輸出（列號，0..59，給左上剪影小視窗）：
//   base_row 站姿基準（紅）、thr_row 起跳門檻（黃）、cur_row 目前重心（綠）
//   ref_ok = 站立或跳起時基準和門檻才有意義；cur_ok = 畫面裡有人
module jump_detect #(
    parameter MIN_PIXELS = 40,   // 少於這麼多格視為畫面裡沒有人
    parameter CONFIRM    = 1,
    parameter MAX_AIR    = 45
)(
    input  wire        clk,
    input  wire        rst,
    input  wire        stats_valid,
    input  wire [11:0] count,
    input  wire [17:0] sum_y,
    input  wire [5:0]  top,
    input  wire [5:0]  bottom,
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

    // ---- 算重心 ----
    reg         div_start, waiting;
    reg  [5:0]  h;                     // 這一幀的身高（列）
    wire        div_done;
    wire [21:0] quot;

    divider #(.N(22), .D(12)) u_div (
        .clk(clk), .rst(rst), .start(div_start), .num({sum_y, 4'b0000}), .den(count),
        .busy(), .done(div_done), .quot(quot));

    wire [13:0] cy8 = {quot[9:0], 4'b0000};   // Q4 -> Q8
    wire [13:0] h8  = {h, 8'b0};

    // ---- 狀態 ----
    reg [13:0] base_y, base_h;
    reg [17:0] cal_y, cal_h;
    reg [4:0]  frames;
    reg [1:0]  above;
    reg [6:0]  air;

    wire signed [15:0] rise     = $signed({2'b00, base_y}) - $signed({2'b00, cy8});
    wire signed [15:0] dy       = -rise;
    wire signed [15:0] dh       = $signed({2'b00, h8}) - $signed({2'b00, base_h});
    wire [13:0]        thr_q8   = {5'd0, base_h[13:5]} + {6'd0, base_h[13:6]};   // 身高 x 3/64
    wire signed [15:0] rise_thr = $signed({2'b00, thr_q8});
    wire signed [15:0] land_thr = $signed({7'd0, base_h[13:5]});

    // 往目前位置靠近 1/16。取位元的結果是無號數，負數要自己補符號位元。
    wire [13:0] base_y_next = base_y + {{2{dy[15]}}, dy[15:4]};
    wire [13:0] base_h_next = base_h + {{2{dh[15]}}, dh[15:4]};
    wire [17:0] cal_y_sum   = cal_y + cy8;
    wire [17:0] cal_h_sum   = cal_h + h8;

    wire [13:0] thr_y = base_y - thr_q8;
    assign base_row = base_y[13:8];
    assign thr_row  = thr_y[13:8];
    assign ref_ok   = (phase == STAND) || (phase == AIR);

    always @(posedge clk) begin
        if (rst) begin
            jump      <= 1'b0;
            phase     <= NONE;
            jumps     <= 8'd0;
            div_start <= 1'b0;
            waiting   <= 1'b0;
            h         <= 6'd0;
            base_y    <= 14'd0;
            base_h    <= 14'd0;
            cal_y     <= 18'd0;
            cal_h     <= 18'd0;
            frames    <= 5'd0;
            above     <= 2'd0;
            air       <= 7'd0;
            cur_row   <= 6'd0;
            cur_ok    <= 1'b0;
        end else begin
            jump      <= 1'b0;
            div_start <= 1'b0;

            if (stats_valid && !waiting) begin
                if (count < MIN_PIXELS || bottom < top) begin
                    phase <= NONE;               // 沒人：重來，但保留次數
                    cur_ok <= 1'b0;
                    above <= 2'd0;
                    air   <= 7'd0;
                end else begin
                    h         <= bottom - top + 6'd1;
                    div_start <= 1'b1;
                    waiting   <= 1'b1;
                end
            end

            if (waiting && div_done) begin
                waiting <= 1'b0;
                cur_row <= cy8[13:8];
                cur_ok  <= 1'b1;
                case (phase)
                    NONE: begin
                        phase  <= CALIB;
                        cal_y  <= {4'd0, cy8};
                        cal_h  <= {4'd0, h8};
                        frames <= 5'd1;
                    end
                    CALIB: begin
                        cal_y  <= cal_y_sum;
                        cal_h  <= cal_h_sum;
                        frames <= frames + 5'd1;
                        if (frames + 5'd1 == CALIB_FRAMES) begin
                            base_y <= cal_y_sum[17:4];   // 16 幀平均
                            base_h <= cal_h_sum[17:4];
                            phase  <= STAND;
                            above  <= 2'd0;
                        end
                    end
                    STAND: begin
                        if (rise > rise_thr) begin
                            if (above + 2'd1 >= CONFIRM) begin
                                phase <= AIR;
                                jump  <= 1'b1;
                                jumps <= jumps + 8'd1;
                                above <= 2'd0;
                                air   <= 7'd0;
                            end else begin
                                above <= above + 2'd1;
                            end
                        end else begin
                            above  <= 2'd0;
                            base_y <= base_y_next;
                            base_h <= base_h_next;
                        end
                    end
                    default: begin   // AIR
                        if (rise < land_thr) begin
                            phase <= STAND;
                        end else if (air + 7'd1 > MAX_AIR) begin
                            phase  <= CALIB;
                            cal_y  <= {4'd0, cy8};
                            cal_h  <= {4'd0, h8};
                            frames <= 5'd1;
                            air    <= 7'd0;
                        end else begin
                            air <= air + 7'd1;
                        end
                    end
                endcase
            end
        end
    end

endmodule
