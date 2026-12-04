// pixel_test_gen: 測試圖案產生器。輸入座標 (x, y)，輸出該像素的顏色。
//
// 顏色本身是純組合邏輯：看 x、y 決定顏色。只有 mode 3 的方塊位置要記憶，
// 所以多一個 sq_x 暫存器，在每張畫面結束的 frame_tick 往右移 2 像素。
//
//   mode 0  純色，顏色由 solid_rgb = {R,G,B} 三個開關決定
//   mode 1  5 條 128 像素寬的直條：白、黃、青、綠、紅
//   mode 2  2 像素白框 + 中央綠色十字（確認 640x480 全部看得到、座標沒偏）
//   mode 3  深藍背景上一個 32x32 紅方塊，每張畫面右移 2 像素（確認動畫）
//
// 規則：video_on = 0（消隱區）時，RGB 一定要輸出黑色，否則螢幕會校準錯誤。
module pixel_test_gen (
    input  wire       clk,
    input  wire       rst,
    input  wire       frame_tick,
    input  wire [1:0] mode,
    input  wire [2:0] solid_rgb,
    input  wire [9:0] x,
    input  wire [9:0] y,
    input  wire       video_on,
    output wire [3:0] r,
    output wire [3:0] g,
    output wire [3:0] b
);

    localparam SQ_SIZE = 32;
    localparam SQ_Y    = 224;               // 垂直置中：(480 - 32) / 2
    localparam SQ_MAX  = 640 - SQ_SIZE;     // 方塊左緣最多走到這裡，再回到 0

    // 方塊位置：每張畫面 +2，到右端回 0
    reg [9:0] sq_x;
    always @(posedge clk) begin
        if (rst)             sq_x <= 10'd0;
        else if (frame_tick) sq_x <= (sq_x >= SQ_MAX) ? 10'd0 : sq_x + 10'd2;
    end

    reg [11:0] rgb;
    always @(*) begin
        rgb = 12'h000;
        if (video_on) begin
            case (mode)
                2'd0: rgb = {{4{solid_rgb[2]}}, {4{solid_rgb[1]}}, {4{solid_rgb[0]}}};
                2'd1: begin
                    case (x[9:7])               // x / 128
                        3'd0:    rgb = 12'hFFF; // 白
                        3'd1:    rgb = 12'hFF0; // 黃
                        3'd2:    rgb = 12'h0FF; // 青
                        3'd3:    rgb = 12'h0F0; // 綠
                        3'd4:    rgb = 12'hF00; // 紅
                        default: rgb = 12'h000;
                    endcase
                end
                2'd2: begin
                    if (x < 10'd2 || x >= 10'd638 || y < 10'd2 || y >= 10'd478)
                        rgb = 12'hFFF;          // 框優先
                    else if (x == 10'd320 || y == 10'd240)
                        rgb = 12'h0F0;          // 十字
                    else
                        rgb = 12'h000;
                end
                2'd3: begin
                    if (x >= sq_x && x < sq_x + SQ_SIZE && y >= SQ_Y && y < SQ_Y + SQ_SIZE)
                        rgb = 12'hF00;
                    else
                        rgb = 12'h008;
                end
            endcase
        end
    end

    assign {r, g, b} = rgb;

endmodule
