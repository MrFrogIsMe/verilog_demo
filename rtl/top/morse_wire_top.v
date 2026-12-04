// morse_wire_top: 兩塊板子用跳線連接的版本（兩塊都燒這個檔案）。
//
// 接線（兩塊板子 3.3V 邏輯，可直接相接）：
//   A.LINK_TX -> B.LINK_RX
//   B.LINK_TX -> A.LINK_RX        （交叉）
//   A.GND     -- B.GND            （一定要共地）
// 兩塊對稱：任一塊打字，另一塊的七段顯示（SW1 = 0）就會出現同樣的字，雙向都可以。
// 沒有模組限制，所以用 115200 baud：50 MHz / 115200 = 434 個時脈一個位元（誤差 0.01%）。
// 其他全部和 morse_link_top 相同，說明見該檔案檔頭。
module morse_wire_top (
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

    morse_link_top #(.CLKS_PER_BIT(434)) u_link (    // 115200 baud
        .MAX10_CLK1_50(MAX10_CLK1_50), .KEY(KEY), .SW(SW), .LEDR(LEDR),
        .HEX0(HEX0), .HEX1(HEX1), .HEX2(HEX2), .HEX3(HEX3), .HEX4(HEX4), .HEX5(HEX5),
        .LINK_RX(LINK_RX), .LINK_TX(LINK_TX));

endmodule
