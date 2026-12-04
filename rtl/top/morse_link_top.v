// morse_link_top: 摩斯打字機 + UART 通訊（藍牙版與跳線版共用的頂層）
//
// 在 morse_typer_top 的基礎上加 UART：
//   - 本機用 KEY0 / KEY1 打出的字母，除了存在「已送出」緩衝區，也會從 LINK_TX 傳出去。
//   - 從 LINK_RX 收到的字元（手機或另一塊板子傳來），存在「已收到」緩衝區。
//     小寫自動轉大寫；控制字元（Enter 的 CR / LF 等）直接忽略；空白字元保留。
//
//   KEY0 = 點    KEY1 = 橫    SW0 = reset
//   SW1  = 0：HEX1~HEX5 顯示收到的字     1：顯示自己送出的字
//   HEX0 = 目前輸入中的字母預覽
//   LEDR[5:0] = 摩斯樹節點   LEDR[9] = 無效編碼
//   LEDR[8] 每收到一個位元組翻轉一次   LEDR[7] 每送出一個位元組翻轉一次
//
// 接法（LINK_RX / LINK_TX 請在 Quartus Pin Planner 指定到 GPIO 排針上的兩支腳）：
//   藍牙模組：LINK_RX <- 模組 TXD，LINK_TX -> 模組 RXD，GND 共地，模組供電另接
//   兩塊板子：A.LINK_TX -> B.LINK_RX，B.LINK_TX -> A.LINK_RX（交叉），GND 共地
//   LINK_RX 沒接東西時是浮接，會收到亂碼：請在腳位設定打開 Weak Pull-Up。
module morse_link_top #(
    parameter DEBOUNCE_CYCLES = 500_000,
    parameter TIMEOUT_CYCLES  = 50_000_000,
    parameter ERROR_CYCLES    = 25_000_000,
    parameter CLKS_PER_BIT    = 5208            // 50 MHz / 9600 baud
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
    always @(posedge clk) rst_sync <= {rst_sync[0], SW[0]};
    wire rst = rst_sync[1];

    // ---- 本機輸入：按鍵 -> FSM -> 字元 ----
    wire        dot_p, dash_p;
    wire [5:0]  node;
    wire [7:0]  cur_ascii;
    wire        cur_valid;
    wire        push, err;
    wire [39:0] chars_tx, chars_rx;

    button_cond #(.DEBOUNCE_CYCLES(DEBOUNCE_CYCLES)) u_btn_dot (
        .clk(clk), .rst(rst), .btn_n(KEY[0]), .pressed(dot_p));
    button_cond #(.DEBOUNCE_CYCLES(DEBOUNCE_CYCLES)) u_btn_dash (
        .clk(clk), .rst(rst), .btn_n(KEY[1]), .pressed(dash_p));

    morse_decode u_dec (.node(node), .ascii(cur_ascii), .valid(cur_valid));

    morse_entry_fsm #(
        .TIMEOUT_CYCLES(TIMEOUT_CYCLES), .ERROR_CYCLES(ERROR_CYCLES)
    ) u_fsm (
        .clk(clk), .rst(rst), .dot(dot_p), .dash(dash_p),
        .node_valid(cur_valid), .node(node), .push(push), .error(err));

    text_buffer u_tx_buf (
        .clk(clk), .rst(rst), .push(push), .char_in(cur_ascii), .chars(chars_tx));

    // ---- 傳出：確定的字母送上 UART ----
    wire tx_busy;
    wire tx_start = push && !tx_busy;

    uart_tx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_tx (
        .clk(clk), .rst(rst), .start(tx_start), .data(cur_ascii),
        .tx(LINK_TX), .busy(tx_busy));

    // ---- 收進來：UART -> 轉大寫、濾掉控制字元 -> 緩衝區 ----
    wire [7:0] rx_data;
    wire       rx_valid, rx_ferr;

    uart_rx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_rx (
        .clk(clk), .rst(rst), .rx(LINK_RX),
        .data(rx_data), .valid(rx_valid), .frame_err(rx_ferr));

    wire       rx_lower = (rx_data >= "a") && (rx_data <= "z");
    wire [7:0] rx_char  = rx_lower ? (rx_data - 8'd32) : rx_data;
    wire       rx_push  = rx_valid && (rx_data >= 8'h20);

    text_buffer u_rx_buf (
        .clk(clk), .rst(rst), .push(rx_push), .char_in(rx_char), .chars(chars_rx));

    // ---- 顯示 ----
    wire [39:0] shown = SW[1] ? chars_tx : chars_rx;

    seg7_char u_h0 (.ascii(cur_valid ? cur_ascii : 8'h00), .hex_n(HEX0));
    seg7_char u_h1 (.ascii(shown[7:0]),   .hex_n(HEX1));
    seg7_char u_h2 (.ascii(shown[15:8]),  .hex_n(HEX2));
    seg7_char u_h3 (.ascii(shown[23:16]), .hex_n(HEX3));
    seg7_char u_h4 (.ascii(shown[31:24]), .hex_n(HEX4));
    seg7_char u_h5 (.ascii(shown[39:32]), .hex_n(HEX5));

    reg rx_tog, tx_tog;
    always @(posedge clk) begin
        if (rst) begin
            rx_tog <= 1'b0;
            tx_tog <= 1'b0;
        end else begin
            if (rx_valid)  rx_tog <= ~rx_tog;
            if (tx_start)  tx_tog <= ~tx_tog;
        end
    end

    assign LEDR = {err, rx_tog, tx_tog, 1'b0, node};

endmodule
