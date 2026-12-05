// hc05_at_top: 用 DE10-Lite 設定 HC-05（取代 USB-TTL）。
//
// HC-05 要先進 AT 模式：按住模組上的小按鈕再上電，LED 約 2 秒慢閃。
// AT 模式固定 38400 baud：50 MHz / 38400 = 1302 個時脈一個位元。
//
//   KEY0       reset
//   KEY1       送出指令
//   SW1..0     0 = AT   1 = AT+UART?   2 = 改 115200   3 = 改回 9600
//   HEX5..0    回覆內容（例如 OK、115200）
//   LEDR9      收到 OK
//   LEDR8      收到 ERROR
//   LEDR7      收到停止位元錯誤（baud 或接線有問題）
//   LEDR0      指令傳送中
//   LINK_RX <- 模組 TXD     LINK_TX -> 模組 RXD
//   接在 Arduino 排針：IO0 = LINK_RX，IO1 = LINK_TX；5V、GND 用 JP7 電源排針
module hc05_at_top #(
    parameter CLKS_PER_BIT    = 1302,
    parameter DEBOUNCE_CYCLES = 500_000
)(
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

    wire clk = MAX10_CLK1_50;

    reg [1:0] rst_sync;
    always @(posedge clk) rst_sync <= {rst_sync[0], ~KEY[0]};
    wire rst = rst_sync[1];

    reg [1:0] sw_meta, sw_sync;
    always @(posedge clk) begin
        sw_meta <= SW[1:0];
        sw_sync <= sw_meta;
    end

    wire send;
    button_cond #(.DEBOUNCE_CYCLES(DEBOUNCE_CYCLES)) u_btn (
        .clk(clk), .rst(rst), .btn_n(KEY[1]), .pressed(send));

    wire       tx_start, tx_busy, at_busy;
    wire [7:0] tx_data;

    hc05_at_tx u_at (
        .clk(clk), .rst(rst), .send(send), .sel(sw_sync), .tx_busy(tx_busy),
        .tx_start(tx_start), .tx_data(tx_data), .busy(at_busy));

    uart_tx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_tx (
        .clk(clk), .rst(rst), .start(tx_start), .data(tx_data),
        .tx(LINK_TX), .busy(tx_busy));

    wire       rx_valid, rx_ferr;
    wire [7:0] rx_data;

    uart_rx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_rx (
        .clk(clk), .rst(rst), .rx(LINK_RX),
        .data(rx_data), .valid(rx_valid), .frame_err(rx_ferr));

    wire        new_cmd = send && !at_busy;
    wire [47:0] chars;
    wire        ok, error;

    hc05_resp u_resp (
        .clk(clk), .rst(rst), .clear(new_cmd), .valid(rx_valid), .data(rx_data),
        .chars(chars), .ok(ok), .error(error));

    reg ferr_seen;
    always @(posedge clk) begin
        if (rst || new_cmd) ferr_seen <= 1'b0;
        else if (rx_ferr)   ferr_seen <= 1'b1;
    end

    assign LEDR = {ok, error, ferr_seen, 6'd0, at_busy};

    seg7_char u_h0 (.ascii(chars[ 7: 0]), .hex_n(HEX0));
    seg7_char u_h1 (.ascii(chars[15: 8]), .hex_n(HEX1));
    seg7_char u_h2 (.ascii(chars[23:16]), .hex_n(HEX2));
    seg7_char u_h3 (.ascii(chars[31:24]), .hex_n(HEX3));
    seg7_char u_h4 (.ascii(chars[39:32]), .hex_n(HEX4));
    seg7_char u_h5 (.ascii(chars[47:40]), .hex_n(HEX5));

endmodule
