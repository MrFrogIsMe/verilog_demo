// chess_gen: 640x480 滿版棋盤（純組合邏輯）
//
//   square = 0：8x8 棋盤，格子 80x60，剛好鋪滿畫面
//   square = 1：正方形格子 80x80，橫 8 格、直 6 格
//
// 格子編號的奇偶用比較器判斷，不用除法器。
// 欄奇偶和列奇偶做 XOR：相同是淺色，不同是深色，左上角是淺色。
module chess_gen (
    input  wire       square,
    input  wire [9:0] x,
    input  wire [9:0] y,
    input  wire       video_on,
    output wire [3:0] r,
    output wire [3:0] g,
    output wire [3:0] b
);

    localparam [11:0] LIGHT = 12'hEDB, DARK = 12'h853, BLACK = 12'h000;

    wire col_odd = (x >=  80 && x < 160) || (x >= 240 && x < 320) ||
                   (x >= 400 && x < 480) || (x >= 560 && x < 640);

    wire row_odd_60 = (y >=  60 && y < 120) || (y >= 180 && y < 240) ||
                      (y >= 300 && y < 360) || (y >= 420 && y < 480);

    wire row_odd_80 = (y >=  80 && y < 160) || (y >= 240 && y < 320) ||
                      (y >= 400 && y < 480);

    wire row_odd = square ? row_odd_80 : row_odd_60;

    // 消隱區一定要輸出黑色
    wire [11:0] rgb = !video_on ? BLACK : (col_odd ^ row_odd) ? DARK : LIGHT;

    assign {r, g, b} = rgb;

endmodule
