// vga_chess_top: DE10-Lite VGA 滿版棋盤
//
//   KEY0  reset
//   SW0   0 = 8x8 滿版，1 = 正方形格子
//
// 輸出固定 640x480@60，螢幕自己放大到滿版。
// Quartus 專案在 quartus/vga_chess/，腳位已填好。
module vga_chess_top (
    input  wire       MAX10_CLK1_50,
    input  wire [0:0] KEY,
    input  wire [0:0] SW,
    output wire [3:0] VGA_R,
    output wire [3:0] VGA_G,
    output wire [3:0] VGA_B,
    output wire       VGA_HS,
    output wire       VGA_VS
);

    wire clk = MAX10_CLK1_50;

    // KEY 低電位有效，兩級同步後當 reset
    reg [1:0] rst_sync;
    always @(posedge clk) rst_sync <= {rst_sync[0], ~KEY[0]};
    wire rst = rst_sync[1];

    // 開關也是非同步輸入
    reg [1:0] sw_sync;
    always @(posedge clk) sw_sync <= {sw_sync[0], SW[0]};

    wire       video_on;
    wire [9:0] x, y;

    vga_sync u_sync (
        .clk(clk), .rst(rst), .pix_tick(),
        .hsync(VGA_HS), .vsync(VGA_VS), .video_on(video_on),
        .x(x), .y(y), .frame_tick());

    chess_gen u_chess (
        .square(sw_sync[1]), .x(x), .y(y), .video_on(video_on),
        .r(VGA_R), .g(VGA_G), .b(VGA_B));

endmodule
