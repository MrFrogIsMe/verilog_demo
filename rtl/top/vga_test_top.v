// vga_test_top: DE10-Lite VGA 時序與座標測試頂層（練習路線第 1~3 步）
//
//   KEY0   reset（按下 = 重來）
//   SW[1:0] 圖案：0 = 純色，1 = 直條，2 = 白框加十字，3 = 移動方塊
//   SW[9:7] 純色模式的顏色 {R,G,B}
//
// 接法：VGA_R/G/B[3:0]、VGA_HS、VGA_VS 沿用 Terasic DE10-Lite 範例專案的腳位指定。
// 螢幕要有 VGA 輸入（或用 VGA 轉 HDMI 轉接器）。
// 先用 SW[1:0] = 0 看純色，螢幕有畫面代表時序正確；再切 2，白框四邊都看得到、
// 十字在正中央，代表 640x480 的座標沒偏。
module vga_test_top (
    input  wire       MAX10_CLK1_50,
    input  wire [1:0] KEY,
    input  wire [9:0] SW,
    output wire [3:0] VGA_R,
    output wire [3:0] VGA_G,
    output wire [3:0] VGA_B,
    output wire       VGA_HS,
    output wire       VGA_VS
);

    wire clk = MAX10_CLK1_50;

    // KEY 是低電位有效、人按的，先兩級同步再當 reset
    reg [1:0] rst_sync;
    always @(posedge clk) rst_sync <= {rst_sync[0], ~KEY[0]};
    wire rst = rst_sync[1];

    wire       video_on, frame_tick;
    wire [9:0] x, y;

    vga_sync u_sync (
        .clk(clk), .rst(rst), .pix_tick(),
        .hsync(VGA_HS), .vsync(VGA_VS), .video_on(video_on),
        .x(x), .y(y), .frame_tick(frame_tick));

    pixel_test_gen u_gen (
        .clk(clk), .rst(rst), .frame_tick(frame_tick),
        .mode(SW[1:0]), .solid_rgb(SW[9:7]),
        .x(x), .y(y), .video_on(video_on),
        .r(VGA_R), .g(VGA_G), .b(VGA_B));

endmodule
