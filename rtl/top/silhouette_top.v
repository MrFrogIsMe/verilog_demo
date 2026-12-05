// silhouette_top: 手機或筆電經 HC-05 送來的剪影，畫在 VGA 上（docs/design.md 第 9 節）。
//
//   KEY0     reset
//   SW0      0 = 每格 8x8（4:3 螢幕），1 = 每格 6x8（16:9 螢幕拉寬時用）
//   HEX3..0  收到的好幀數（16 進位）
//   HEX5..4  壞幀數（16 進位）
//   LEDR0    每收到一個好幀切換一次
//   LEDR8    曾經收到停止位元錯誤（baud 不對或接線問題）
//   LEDR9    畫面上已經有剪影
//   LINK_RX <- HC-05 TXD（Arduino 排針 IO0）   LINK_TX -> HC-05 RXD（IO1）
//
// HC-05 已設成 115200 baud：50 MHz / 115200 = 434 個時脈一個位元。
// 每收完一幀回 1 byte：0x06 好幀，0x15 壞幀，網頁靠它做流量控制。
module silhouette_top #(
    parameter CLKS_PER_BIT = 434
)(
    input  wire       MAX10_CLK1_50,
    input  wire [0:0] KEY,
    input  wire [0:0] SW,
    output wire [9:0] LEDR,
    output wire [7:0] HEX0,
    output wire [7:0] HEX1,
    output wire [7:0] HEX2,
    output wire [7:0] HEX3,
    output wire [7:0] HEX4,
    output wire [7:0] HEX5,
    output wire [3:0] VGA_R,
    output wire [3:0] VGA_G,
    output wire [3:0] VGA_B,
    output wire       VGA_HS,
    output wire       VGA_VS,
    input  wire       LINK_RX,
    output wire       LINK_TX
);

    localparam [7:0] ACK = 8'h06, NAK = 8'h15;

    wire clk = MAX10_CLK1_50;

    reg [1:0] rst_sync;
    always @(posedge clk) rst_sync <= {rst_sync[0], ~KEY[0]};
    wire rst = rst_sync[1];

    reg [1:0] sw_sync;
    always @(posedge clk) sw_sync <= {sw_sync[0], SW[0]};

    // ---- 收 ----
    wire [7:0] rx_data;
    wire       rx_valid, rx_ferr;

    uart_rx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_rx (
        .clk(clk), .rst(rst), .rx(LINK_RX),
        .data(rx_data), .valid(rx_valid), .frame_err(rx_ferr));

    wire       we, good, bad;
    wire [6:0] waddr;
    wire [5:0] wdata;

    frame_rx u_frame (
        .clk(clk), .rst(rst), .data(rx_data), .valid(rx_valid),
        .we(we), .waddr(waddr), .wdata(wdata), .good(good), .bad(bad));

    // ---- 回覆 ----
    wire tx_busy;
    uart_tx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_tx (
        .clk(clk), .rst(rst), .start((good || bad) && !tx_busy), .data(good ? ACK : NAK),
        .tx(LINK_TX), .busy(tx_busy));

    // ---- 顯示 ----
    wire       video_on, frame_tick;
    wire [9:0] x, y;

    vga_sync u_sync (
        .clk(clk), .rst(rst), .pix_tick(),
        .hsync(VGA_HS), .vsync(VGA_VS), .video_on(video_on),
        .x(x), .y(y), .frame_tick(frame_tick));

    wire [5:0] left, right;

    span_buffer u_buf (
        .clk(clk), .rst(rst), .we(we), .waddr(waddr), .wdata(wdata),
        .commit(good), .swap_tick(frame_tick), .row(y[8:3]),
        .left(left), .right(right), .row_b(6'd0), .left_b(), .right_b());

    silhouette_gen u_gen (
        .narrow(sw_sync[1]), .x(x), .y(y), .video_on(video_on),
        .left(left), .right(right), .r(VGA_R), .g(VGA_G), .b(VGA_B));

    // ---- 狀態 ----
    reg [15:0] good_count;
    reg [7:0]  bad_count;
    reg        toggle, ferr_seen, shown;

    always @(posedge clk) begin
        if (rst) begin
            good_count <= 16'd0;
            bad_count  <= 8'd0;
            toggle     <= 1'b0;
            ferr_seen  <= 1'b0;
            shown      <= 1'b0;
        end else begin
            if (good) begin
                good_count <= good_count + 16'd1;
                toggle     <= ~toggle;
                shown      <= 1'b1;
            end
            if (bad && bad_count != 8'hFF) bad_count <= bad_count + 8'd1;
            if (rx_ferr) ferr_seen <= 1'b1;
        end
    end

    assign LEDR = {shown, ferr_seen, 7'd0, toggle};

    function [7:0] hex_ascii(input [3:0] v);
        hex_ascii = (v < 4'd10) ? ("0" + v) : ("A" + v - 4'd10);
    endfunction

    seg7_char u_h0 (.ascii(hex_ascii(good_count[3:0])),   .hex_n(HEX0));
    seg7_char u_h1 (.ascii(hex_ascii(good_count[7:4])),   .hex_n(HEX1));
    seg7_char u_h2 (.ascii(hex_ascii(good_count[11:8])),  .hex_n(HEX2));
    seg7_char u_h3 (.ascii(hex_ascii(good_count[15:12])), .hex_n(HEX3));
    seg7_char u_h4 (.ascii(hex_ascii(bad_count[3:0])),    .hex_n(HEX4));
    seg7_char u_h5 (.ascii(hex_ascii(bad_count[7:4])),    .hex_n(HEX5));

endmodule
