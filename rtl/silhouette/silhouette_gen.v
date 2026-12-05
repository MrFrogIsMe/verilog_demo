// silhouette_gen: 依每列的左右邊界畫出 40x60 剪影（純組合邏輯）。
//
//   每格高 8 像素，60 列剛好 480。
//   narrow = 0：每格寬 8，視窗 320 寬，x 從 160 開始
//   narrow = 1：每格寬 6，視窗 240 寬，x 從 200 開始（16:9 螢幕拉寬後比例才對）
//
// 剪影所在格：left <= 欄 <= right。用乘以格寬的邊界比較，不用除法。
// left、right 大於 39（空列送 0x3F）時不畫。
module silhouette_gen (
    input  wire       narrow,
    input  wire [9:0] x,
    input  wire [9:0] y,
    input  wire       video_on,
    input  wire [5:0] left,      // 目前這一列（y / 8）的左邊界
    input  wire [5:0] right,
    output wire [3:0] r,
    output wire [3:0] g,
    output wire [3:0] b
);

    localparam [11:0] BLACK = 12'h000, WINDOW = 12'h123, PERSON = 12'hFFF;

    wire [9:0] x0    = narrow ? 10'd200 : 10'd160;
    wire [9:0] x_end = narrow ? 10'd440 : 10'd480;

    // 格寬 8 = 左移 3；格寬 6 = 乘 4 加乘 2
    function [9:0] times_cell(input [5:0] n, input nar);
        times_cell = nar ? ({4'd0, n} << 2) + ({4'd0, n} << 1) : {4'd0, n} << 3;
    endfunction

    wire       valid_span = (left <= 6'd39) && (right <= 6'd39) && (left <= right);
    wire [9:0] span_l     = x0 + times_cell(left, narrow);
    wire [9:0] span_r     = x0 + times_cell(right + 6'd1, narrow);   // 不含

    wire in_window = (x >= x0) && (x < x_end);
    wire in_person = valid_span && (x >= span_l) && (x < span_r);

    wire [11:0] rgb = !video_on ? BLACK
                    : in_person ? PERSON
                    : in_window ? WINDOW
                    : BLACK;

    assign {r, g, b} = rgb;

endmodule
