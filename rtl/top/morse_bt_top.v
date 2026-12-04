// morse_bt_top: 藍牙版頂層（Quartus 的 Top-level entity 選這個）。
//
// 接 HC-05（Android 用 Serial Bluetooth Terminal）或 BLE 模組（iPhone 用）。
// 模組預設 9600 baud：50 MHz / 9600 = 5208 個時脈一個位元。
// 其他全部和 morse_link_top 相同，說明見該檔案檔頭。
//   LINK_RX <- 模組 TXD     LINK_TX -> 模組 RXD
module morse_bt_top (
    input  wire       MAX10_CLK1_50,
    input  wire [1:0] KEY,
    input  wire [9:0] SW,
    output wire [9:0] LEDR,
    output wire [7:0] HEX0,
    output wire [7:0] HEX1,
    output wire [7:0] HEX2,
    output wire [7:0] HEX3,
    output wire [7:0] HEX4,
    output wire [7:0] HEX5,
    input  wire       LINK_RX,
    output wire       LINK_TX
);

    morse_link_top #(.CLKS_PER_BIT(5208)) u_link (   // 9600 baud
        .MAX10_CLK1_50(MAX10_CLK1_50), .KEY(KEY), .SW(SW), .LEDR(LEDR),
        .HEX0(HEX0), .HEX1(HEX1), .HEX2(HEX2), .HEX3(HEX3), .HEX4(HEX4), .HEX5(HEX5),
        .LINK_RX(LINK_RX), .LINK_TX(LINK_TX));

endmodule
