// morse_optical_rx_top: 光學摩斯碼接收機（DE10-Lite 頂層）。
//
// 手機螢幕貼近光感測模組，網頁（tools/morse_flash.html）讓螢幕黑白閃爍送出摩斯碼，
// 板子量亮暗的長度、自己估計速度、解碼，結果顯示在七段。板子和手機之間沒有任何連線。
//
//   LIGHT_IN  光感測模組的數位輸出（接 GPIO 排針，3.3V；Pin Planner 自行指定）
//   SW0       reset（往上撥 = 清除）
//   SW1       反相：模組亮時輸出低電位的話撥上去，直到 LEDR[0] 在螢幕亮時點亮
//   SW9       往上撥時，HEX2~HEX0 改顯示目前估計的單位時間 T（毫秒，十六進位）
//   HEX0      目前正在接收的字母預覽（還沒結束）
//   HEX1~HEX5 已收到的文字，HEX1 最新；單字之間的空白顯示為空格
//   LEDR[0]   濾波後的亮暗（校準時看這顆）
//   LEDR[7:2] 摩斯樹節點
//   LEDR[8]   每收到一個字母翻轉一次      LEDR[9]  每次錯誤翻轉一次
//
// 光敏電阻反應慢（上升約 20 ms、衰減約 30~55 ms），單位時間建議 200 ms 以上；
// 模組上的可變電阻用來調亮暗門檻，環境光強時用紙筒圍住感測器。
module morse_optical_rx_top #(
    parameter CLKS_PER_MS   = 50_000,       // 50 MHz 下 1 ms
    parameter FILTER_CYCLES = 500_000,      // 毛刺過濾 10 ms
    parameter T_INIT_MS     = 200,
    parameter T_MIN_MS      = 20,
    parameter T_MAX_MS      = 600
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
    input  wire       LIGHT_IN
);

    wire clk = MAX10_CLK1_50;

    reg [1:0] rst_sync;
    always @(posedge clk) rst_sync <= {rst_sync[0], SW[0]};
    wire rst = rst_sync[1];

    wire        light, ms;
    wire [5:0]  node;
    wire [15:0] t_est;
    wire [7:0]  cur_ascii;
    wire        cur_valid;
    wire        push, push_space, rx_error, rx_sync;
    wire [39:0] chars;

    light_filter #(.MIN_CYCLES(FILTER_CYCLES)) u_filt (
        .clk(clk), .rst(rst), .light_raw(LIGHT_IN), .invert(SW[1]), .light(light));

    ms_tick #(.CLKS_PER_MS(CLKS_PER_MS)) u_ms (
        .clk(clk), .rst(rst), .tick(ms));

    morse_decode u_dec (.node(node), .ascii(cur_ascii), .valid(cur_valid));

    morse_rx_fsm #(
        .T_INIT(T_INIT_MS), .T_MIN(T_MIN_MS), .T_MAX(T_MAX_MS)
    ) u_rx (
        .clk(clk), .rst(rst), .ms_tick(ms), .light(light), .node_valid(cur_valid),
        .node(node), .t_est(t_est),
        .push(push), .push_space(push_space), .error(rx_error), .sync_mark(rx_sync));

    text_buffer u_buf (
        .clk(clk), .rst(rst),
        .push(push | push_space),
        .char_in(push ? cur_ascii : 8'h20),
        .chars(chars));

    // 十六進位的一位數 -> ASCII
    function [7:0] nib_ascii(input [3:0] n);
        nib_ascii = (n < 4'd10) ? ("0" + n) : ("A" + n - 4'd10);
    endfunction

    wire show_t = SW[9];
    wire [7:0] a0 = show_t ? nib_ascii(t_est[3:0])  : (cur_valid ? cur_ascii : 8'h00);
    wire [7:0] a1 = show_t ? nib_ascii(t_est[7:4])  : chars[7:0];
    wire [7:0] a2 = show_t ? nib_ascii(t_est[11:8]) : chars[15:8];
    wire [7:0] a3 = show_t ? 8'h00 : chars[23:16];
    wire [7:0] a4 = show_t ? 8'h00 : chars[31:24];
    wire [7:0] a5 = show_t ? 8'h00 : chars[39:32];

    seg7_char u_h0 (.ascii(a0), .hex_n(HEX0));
    seg7_char u_h1 (.ascii(a1), .hex_n(HEX1));
    seg7_char u_h2 (.ascii(a2), .hex_n(HEX2));
    seg7_char u_h3 (.ascii(a3), .hex_n(HEX3));
    seg7_char u_h4 (.ascii(a4), .hex_n(HEX4));
    seg7_char u_h5 (.ascii(a5), .hex_n(HEX5));

    reg push_tog, err_tog;
    always @(posedge clk) begin
        if (rst) begin
            push_tog <= 1'b0;
            err_tog  <= 1'b0;
        end else begin
            if (push)     push_tog <= ~push_tog;
            if (rx_error) err_tog  <= ~err_tog;
        end
    end

    assign LEDR = {err_tog, push_tog, node, 1'b0, light};

endmodule
