// dino_top: 真人跳躍控制的雪地跑酷（docs/design.md 第 9、10 節）。
//
//   網頁 --HC-05--> uart_rx -> frame_rx -> span_buffer -> 左上剪影小視窗（加上偵測的三條線）
//                                       -> frame_stats -> jump_detect --+
//   SW9 開著時的 KEY1（沒有鏡頭時測試用）------------------------------+-> dino_game -> dino_render -> VGA
//   KEY1 -> bg_capture（倒數 3 秒）-> uart_tx 送 0x42 0xBD 給網頁 -> 網頁拍背景
//
//   KEY0     開新的一局（任何時候按都重來，最高分保留）
//   KEY1     倒數 3、2、1 後叫網頁拍背景（SW9 = 1 時改成跳）
//   SW0      角色：0 原創角色 doggy（預設）、1 雪人
//   SW1      1 = 關掉左上剪影小視窗
//   SW4..SW2 起跳門檻：頭頂上升 3 + 這個值 列（全部往下 = 3 列最靈敏；站得近、站著也會誤判就調高）
//   SW5      1 = 黃線往下 2 列（門檻變小，跳了沒反應時用）
//   SW9      1 = KEY1 當跳躍鍵
//   HEX4..0  最高分
//   LEDR1..0 偵測狀態：0 沒人、1 校正中、2 站立、3 跳起
//   LEDR2    每收到一個好幀切換一次
//   LEDR8    曾經收到停止位元錯誤
//   LEDR9    偵測到跳躍時亮約 0.2 秒
//   LINK_RX <- HC-05 TXD（Arduino 排針 IO0）   LINK_TX -> HC-05 RXD（IO1）
//
// reset：開機後自動 reset 一段時間（por），之後只有重新燒錄或斷電才會再 reset。
module dino_top #(
    parameter CLKS_PER_BIT    = 434,        // 115200 baud
    parameter DEBOUNCE_CYCLES = 500_000,
    parameter FLASH_CYCLES    = 10_000_000, // 0.2 s
    parameter TICKS_PER_DIGIT = 60          // 倒數每個數字 1 秒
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
    output wire [3:0] VGA_R,
    output wire [3:0] VGA_G,
    output wire [3:0] VGA_B,
    output wire       VGA_HS,
    output wire       VGA_VS,
    input  wire       LINK_RX,
    output wire       LINK_TX
);

    localparam [7:0] ACK = 8'h06, NAK = 8'h15, CAPTURE = 8'h42, CAPTURE_CHK = 8'hBD;

    wire clk = MAX10_CLK1_50;

    // ---- 開機 reset：FPGA 設定完暫存器都是 0，數到 255 前保持 reset ----
    reg [7:0] por = 8'd0;
    always @(posedge clk) if (por != 8'hFF) por <= por + 8'd1;
    wire rst = (por != 8'hFF);

    reg [9:0] sw_a, sw_s;
    always @(posedge clk) begin
        sw_a <= SW;
        sw_s <= sw_a;
    end

    // ---- 按鍵 ----
    wire key0_press, key1_press;
    button_cond #(.DEBOUNCE_CYCLES(DEBOUNCE_CYCLES)) u_key0 (
        .clk(clk), .rst(rst), .btn_n(KEY[0]), .pressed(key0_press));
    button_cond #(.DEBOUNCE_CYCLES(DEBOUNCE_CYCLES)) u_key1 (
        .clk(clk), .rst(rst), .btn_n(KEY[1]), .pressed(key1_press));

    wire key_jump  = key1_press && sw_s[9];
    wire cap_start = key1_press && !sw_s[9];

    // ---- 剪影接收 ----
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

    // ---- 跳躍偵測 ----
    wire        st_valid;
    wire [11:0] st_count;
    wire [5:0]  st_head;
    wire        st_head_ok;

    frame_stats u_stats (
        .clk(clk), .rst(rst), .we(we), .waddr(waddr), .wdata(wdata), .good(good), .bad(bad),
        .valid(st_valid), .count(st_count), .sum_y(), .top(), .bottom(),
        .head(st_head), .head_ok(st_head_ok));

    wire       body_jump, ref_ok, cur_ok;
    wire [1:0] phase;
    wire [7:0] jumps;
    wire [5:0] base_row, thr_row, cur_row;

    jump_detect u_jump (
        .clk(clk), .rst(rst), .stats_valid(st_valid), .count(st_count),
        .head(st_head), .head_ok(st_head_ok), .margin_sel(sw_s[4:2]), .margin_low(sw_s[5]),
        .jump(body_jump), .phase(phase), .jumps(jumps),
        .base_row(base_row), .thr_row(thr_row), .cur_row(cur_row), .ref_ok(ref_ok), .cur_ok(cur_ok));

    // ---- 畫面時序、倒數拍背景 ----
    wire       video_on, frame_tick, pix_tick, hsync, vsync;
    wire [9:0] x, y;

    vga_sync u_sync (
        .clk(clk), .rst(rst), .pix_tick(pix_tick),
        .hsync(hsync), .vsync(vsync), .video_on(video_on),
        .x(x), .y(y), .frame_tick(frame_tick));

    wire       cap_active, cap_send;
    wire [1:0] cap_digit;

    bg_capture #(.TICKS_PER_DIGIT(TICKS_PER_DIGIT)) u_cap (
        .clk(clk), .rst(rst), .start(cap_start), .tick(frame_tick),
        .active(cap_active), .digit(cap_digit), .send(cap_send));

    // ---- 回傳給網頁：每幀 ACK / NAK，倒數完送 CAPTURE ----
    // 都先記下來，傳送器空的時候依序送出（一幀 122 bytes，ACK 不會疊在一起）。
    // 拍背景是兩個 byte：0x42 後面緊接 0xBD（0x42 反相），網頁兩個連著收到才拍。
    // 2026/12/06 上板時網頁一直被叫去重拍背景，大螢幕卻沒有倒數：線路上偶爾錯一個 byte
    // 剛好變成 0x42 就會誤觸；要連續兩個特定 byte 都對，誤觸的機會小很多。
    reg  pend_ack, pend_nak, pend_cap, pend_chk;
    wire tx_busy;
    wire tx_go = !tx_busy && (pend_chk || pend_cap || pend_ack || pend_nak);
    wire [7:0] tx_byte = pend_chk ? CAPTURE_CHK : pend_cap ? CAPTURE : pend_ack ? ACK : NAK;
    wire send_ack = tx_go && !pend_chk && !pend_cap && pend_ack;
    wire send_nak = tx_go && !pend_chk && !pend_cap && !pend_ack;

    always @(posedge clk) begin
        if (rst) begin
            pend_ack <= 1'b0;
            pend_nak <= 1'b0;
            pend_cap <= 1'b0;
            pend_chk <= 1'b0;
        end else begin
            if (good) pend_ack <= 1'b1;
            else if (send_ack) pend_ack <= 1'b0;
            if (bad) pend_nak <= 1'b1;
            else if (send_nak) pend_nak <= 1'b0;
            if (cap_send) pend_cap <= 1'b1;
            else if (tx_go && !pend_chk && pend_cap) pend_cap <= 1'b0;
            // 0x42 一送出就排 0xBD，優先權最高，中間不會插進 ACK
            if (tx_go && !pend_chk && pend_cap) pend_chk <= 1'b1;
            else if (tx_go && pend_chk) pend_chk <= 1'b0;
        end
    end

    uart_tx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_tx (
        .clk(clk), .rst(rst), .start(tx_go), .data(tx_byte), .tx(LINK_TX), .busy(tx_busy));

    // ---- 遊戲 ----
    wire [1:0]         state, pose;
    wire [7:0]         dino_h;
    wire signed [10:0] oxa, oxb;
    wire               ona, onb, ota, otb;
    wire [19:0]        score, hi_score;
    wire [3:0]         speed;
    wire [9:0]         scroll;

    dino_game u_game (
        .clk(clk), .rst(rst), .tick(frame_tick), .jump(body_jump || key_jump), .restart(key0_press),
        .state(state), .dino_h(dino_h), .pose(pose),
        .cact_x_a(oxa), .cact_on_a(ona), .cact_type_a(ota),
        .cact_x_b(oxb), .cact_on_b(onb), .cact_type_b(otb),
        .score(score), .hi_score(hi_score), .speed(speed), .scroll(scroll));

    // 背景捲動（遊戲中每 4 tick 一格，0..159 繞圈）與雪花計數（一直在動）
    reg [7:0] bg_off;
    reg [1:0] bg_div;
    reg [9:0] snow_t;
    always @(posedge clk) begin
        if (rst) begin
            bg_off <= 8'd0;
            bg_div <= 2'd0;
            snow_t <= 10'd0;
        end else if (frame_tick) begin
            snow_t <= snow_t + 10'd1;
            if (state == 2'd1) begin
                bg_div <= bg_div + 2'd1;
                if (bg_div == 2'd3) bg_off <= (bg_off == 8'd159) ? 8'd0 : bg_off + 8'd1;
            end
        end
    end

    // ---- 畫面 ----
    wire [12:0] bg_addr;
    wire [1:0]  bg_sel;
    wire [3:0]  bg_idx;

    bg_rom u_bg (.clk(clk), .addr(bg_addr), .sel(bg_sel), .idx(bg_idx));

    wire [5:0] win_row, win_left, win_right;
    wire [11:0] rgb;   // dino_render 算出的顏色（組合邏輯），下面存進暫存器再輸出

    span_buffer u_buf (
        .clk(clk), .rst(rst), .we(we), .waddr(waddr), .wdata(wdata),
        .commit(good), .swap_tick(frame_tick),
        .row(win_row), .left(win_left), .right(win_right));

    dino_render u_render (
        .show_win(!sw_s[1]), .skin(!sw_s[0]),   // ROM 裡 skin 1 是 doggy，開關往下就是 doggy
        .x(x), .y(y), .video_on(video_on),
        .state(state), .dino_h(dino_h), .pose(pose),
        .obst_x_a(oxa), .obst_on_a(ona), .obst_type_a(ota),
        .obst_x_b(oxb), .obst_on_b(onb), .obst_type_b(otb),
        .score(score), .hi_score(hi_score), .scroll(scroll), .bg_off(bg_off), .snow_t(snow_t),
        .cap_active(cap_active), .cap_digit(cap_digit),
        .bg_addr(bg_addr), .bg_sel(bg_sel), .bg_idx(bg_idx),
        .win_row(win_row), .win_left(win_left), .win_right(win_right),
        .base_row(base_row), .thr_row(thr_row), .cur_row(cur_row), .ref_ok(ref_ok), .cur_ok(cur_ok),
        .r(rgb[11:8]), .g(rgb[7:4]), .b(rgb[3:0]));

    // ---- VGA 輸出全部經過暫存器，只在像素邊界改變 ----
    // dino_render 的顏色是組合邏輯，背景 ROM 在像素中間（50 MHz 的第二個時脈）才換資料，
    // 直接接到腳位時，顏色會在一個像素中間變化，ROM 換字的地方（每 16 像素）還會出毛刺；
    // 螢幕剛好在那一刻取樣就看到一條條垂直細線（2026/12/06 上板看到）。
    // 在像素結束時（下一個 pix_tick）把算好的顏色存起來，同步訊號也一起晚一個像素，畫面位置不變。
    reg  [11:0] rgb_q;
    reg         hs_q, vs_q;

    always @(posedge clk) begin
        if (rst) begin
            rgb_q <= 12'd0;
            hs_q  <= 1'b1;
            vs_q  <= 1'b1;
        end else if (pix_tick) begin
            rgb_q <= rgb;
            hs_q  <= hsync;
            vs_q  <= vsync;
        end
    end

    assign {VGA_R, VGA_G, VGA_B} = rgb_q;
    assign VGA_HS = hs_q;
    assign VGA_VS = vs_q;

    // ---- 狀態燈與七段 ----
    reg        toggle, ferr_seen;
    reg [23:0] flash;

    always @(posedge clk) begin
        if (rst) begin
            toggle    <= 1'b0;
            ferr_seen <= 1'b0;
            flash     <= 24'd0;
        end else begin
            if (good)    toggle    <= ~toggle;
            if (rx_ferr) ferr_seen <= 1'b1;
            if (body_jump)          flash <= FLASH_CYCLES;
            else if (flash != 24'd0) flash <= flash - 24'd1;
        end
    end

    assign LEDR = {flash != 24'd0, ferr_seen, 5'd0, toggle, phase};

    function [7:0] dec_ascii(input [3:0] v);
        dec_ascii = "0" + v;
    endfunction

    seg7_char u_h0 (.ascii(dec_ascii(hi_score[3:0])),   .hex_n(HEX0));
    seg7_char u_h1 (.ascii(dec_ascii(hi_score[7:4])),   .hex_n(HEX1));
    seg7_char u_h2 (.ascii(dec_ascii(hi_score[11:8])),  .hex_n(HEX2));
    seg7_char u_h3 (.ascii(dec_ascii(hi_score[15:12])), .hex_n(HEX3));
    seg7_char u_h4 (.ascii(dec_ascii(hi_score[19:16])), .hex_n(HEX4));
    seg7_char u_h5 (.ascii(" "),                         .hex_n(HEX5));

endmodule
