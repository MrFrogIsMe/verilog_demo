// morse_typer_top: DE10-Lite 頂層。用兩顆鍵打摩斯碼，結果顯示在七段。
//
//   KEY0 = 點      KEY1 = 橫      SW0 = reset（往上撥 = 清除）
//   停頓約 1 秒，或輸入滿 5 個符號，就確定這個字母。
//
//   HEX0       目前輸入中的字母預覽（還沒確定；不是有效編碼則空白）
//   HEX1..HEX5 已確定的字母，HEX1 最新，往左越舊
//   LEDR[5:0]  目前在摩斯樹的節點編號（1 = 尚未輸入）
//   LEDR[9]    輸入了無效的編碼
//
// 腳位名稱沿用 Terasic DE10-Lite 範例專案，可直接套用該專案的腳位指定檔。
module morse_typer_top #(
    parameter DEBOUNCE_CYCLES = 500_000,
    parameter TIMEOUT_CYCLES  = 50_000_000,
    parameter ERROR_CYCLES    = 25_000_000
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
    output wire [7:0] HEX5
);

    wire clk = MAX10_CLK1_50;

    // SW0 是人撥的開關，先過兩級同步再當 reset 用
    reg [1:0] rst_sync;
    always @(posedge clk) rst_sync <= {rst_sync[0], SW[0]};
    wire rst = rst_sync[1];

    wire       dot_p, dash_p;
    wire [5:0] node;
    wire [7:0] cur_ascii;
    wire       cur_valid;
    wire       push, err;
    wire [39:0] chars;

    button_cond #(.DEBOUNCE_CYCLES(DEBOUNCE_CYCLES)) u_btn_dot (
        .clk(clk), .rst(rst), .btn_n(KEY[0]), .pressed(dot_p));

    button_cond #(.DEBOUNCE_CYCLES(DEBOUNCE_CYCLES)) u_btn_dash (
        .clk(clk), .rst(rst), .btn_n(KEY[1]), .pressed(dash_p));

    morse_decode u_dec (
        .node(node), .ascii(cur_ascii), .valid(cur_valid));

    morse_entry_fsm #(
        .TIMEOUT_CYCLES(TIMEOUT_CYCLES), .ERROR_CYCLES(ERROR_CYCLES)
    ) u_fsm (
        .clk(clk), .rst(rst), .dot(dot_p), .dash(dash_p),
        .node_valid(cur_valid), .node(node), .push(push), .error(err));

    text_buffer u_buf (
        .clk(clk), .rst(rst), .push(push), .char_in(cur_ascii), .chars(chars));

    seg7_char u_h0 (.ascii(cur_valid ? cur_ascii : 8'h00), .hex_n(HEX0));
    seg7_char u_h1 (.ascii(chars[7:0]),   .hex_n(HEX1));
    seg7_char u_h2 (.ascii(chars[15:8]),  .hex_n(HEX2));
    seg7_char u_h3 (.ascii(chars[23:16]), .hex_n(HEX3));
    seg7_char u_h4 (.ascii(chars[31:24]), .hex_n(HEX4));
    seg7_char u_h5 (.ascii(chars[39:32]), .hex_n(HEX5));

    assign LEDR = {err, 3'b000, node};

endmodule
