`timescale 1ns/1ps

// Testbench: dino_top（整合）
// 假的 HC-05 用真的 UART 位元送剪影幀：站著 17 幀、往上 4 列 2 幀。
// 檢查：開機 reset、開始畫面的幾個像素、每幀都有 ACK、FPGA 自己判斷出跳躍、
// 遊戲從 READY 進入 RUN 且角色離地、剪影小視窗與偵測線、SW1 關小視窗、
// SW0 換角色（預設 doggy）、KEY0 重開一局、SW9 開著時 KEY1 當跳、KEY1 倒數完送 0x42 0xBD 給網頁、七段顯示最高分。
module tb_dino_top;

    localparam CPB = 8;
    localparam [11:0] OUTLINE = 12'h446, RED = 12'hE66, SHADE = 12'hCDF, SNOW = 12'hFFF,
                      WIN_BG = 12'h335, PERSON = 12'hFFF;

    reg        clk = 1'b0;
    reg  [1:0] KEY = 2'b11;
    reg  [9:0] SW  = 10'd0;
    wire [9:0] LEDR;
    wire [7:0] HEX0, HEX1, HEX2, HEX3, HEX4, HEX5;
    wire [3:0] VGA_R, VGA_G, VGA_B;
    wire       VGA_HS, VGA_VS, to_board, from_board;

    wire cam_siod;
    pullup (cam_siod);

    dino_top #(.CLKS_PER_BIT(CPB), .DEBOUNCE_CYCLES(4), .FLASH_CYCLES(100), .TICKS_PER_DIGIT(1)) dut (
        .MAX10_CLK1_50(clk), .KEY(KEY), .SW(SW), .LEDR(LEDR),
        .HEX0(HEX0), .HEX1(HEX1), .HEX2(HEX2), .HEX3(HEX3), .HEX4(HEX4), .HEX5(HEX5),
        .VGA_R(VGA_R), .VGA_G(VGA_G), .VGA_B(VGA_B), .VGA_HS(VGA_HS), .VGA_VS(VGA_VS),
        .LINK_RX(to_board), .LINK_TX(from_board),
        .CAM_XCLK(), .CAM_SIOC(), .CAM_SIOD(cam_siod), .CAM_VSYNC(1'b0), .CAM_HREF(1'b0),
        .CAM_PCLK(1'b0), .CAM_D(8'd0), .CAM_RESET(), .CAM_PWDN());   // 這裡只測藍牙，鏡頭不接

    always #10 clk = ~clk;

    // ---- 假的 HC-05 ----
    reg        m_rst = 1'b1, m_start = 1'b0;
    reg  [7:0] m_data = 8'd0;
    wire       m_busy, m_valid, m_ferr;
    wire [7:0] m_rx;

    uart_tx #(.CLKS_PER_BIT(CPB)) m_tx (
        .clk(clk), .rst(m_rst), .start(m_start), .data(m_data), .tx(to_board), .busy(m_busy));
    uart_rx #(.CLKS_PER_BIT(CPB)) m_rxu (
        .clk(clk), .rst(m_rst), .rx(from_board), .data(m_rx), .valid(m_valid), .frame_err(m_ferr));

    integer acks = 0, naks = 0, caps = 0;
    reg [7:0] last_rx = 8'h00;
    always @(posedge clk) if (m_valid) begin
        if (m_rx == 8'h06) acks = acks + 1;
        if (m_rx == 8'h15) naks = naks + 1;
        if (m_rx == 8'hBD && last_rx == 8'h42) caps = caps + 1;   // 拍背景要兩個 byte 連著
        last_rx = m_rx;
    end

    task send_byte(input [7:0] b);
        begin
            @(negedge clk) begin m_data = b; m_start = 1'b1; end
            @(negedge clk) m_start = 1'b0;
            @(negedge clk);
            wait (m_busy === 1'b0);
        end
    endtask

    // 一幀：第 a..a+39 列，第 15..24 欄
    task send_body(input integer a);
        integer r;
        reg [5:0] x, l, rt;
        begin
            x = 6'd0;
            send_byte(8'hFE);
            for (r = 0; r < 60; r = r + 1) begin
                l  = (r >= a && r < a + 40) ? 6'd15 : 6'h3F;
                rt = (r >= a && r < a + 40) ? 6'd24 : 6'h3F;
                send_byte({2'b00, l});  x = x ^ l;
                send_byte({2'b00, rt}); x = x ^ rt;
            end
            send_byte({2'b00, x});
            repeat (CPB * 12) @(negedge clk);
        end
    endtask

    // ---- VGA 輸出只能在像素邊界（pix_tick 的時脈邊緣）改變，像素中間變化就是毛刺 ----
    reg        last_tick = 1'b0;
    reg [13:0] out_prev = 14'd0;
    integer    mid_changes = 0;
    always @(posedge clk) last_tick <= dut.u_sync.pix_tick;
    always @(negedge clk) begin
        if (m_rst == 1'b0 && {VGA_R, VGA_G, VGA_B, VGA_HS, VGA_VS} !== out_prev && !last_tick)
            mid_changes = mid_changes + 1;
        out_prev = {VGA_R, VGA_G, VGA_B, VGA_HS, VGA_VS};
    end

    // ---- 取樣某個像素 ----
    wire [11:0] rgb = {VGA_R, VGA_G, VGA_B};
    task sample(input integer px, input integer py, output [11:0] c);
        begin
            @(negedge clk);
            while (!(dut.u_sync.pix_tick && dut.u_sync.x == px && dut.u_sync.y == py)) @(negedge clk);
            // 輸出有暫存器：這個像素的顏色在像素結束的邊緣才存進去，所以再等一個時脈
            @(posedge clk); @(negedge clk);
            c = rgb;
        end
    endtask

    // 等 n 張畫面；frame_tick 之後下一個時脈遊戲才更新，所以多等幾個時脈
    task frames(input integer n);
        integer k;
        begin
            for (k = 0; k < n; k = k + 1) @(posedge dut.u_sync.frame_tick);
            repeat (3) @(negedge clk);
        end
    endtask

    task press(input integer k);
        begin
            @(negedge clk) KEY[k] = 1'b0;
            repeat (20) @(negedge clk);
            @(negedge clk) KEY[k] = 1'b1;
            repeat (20) @(negedge clk);
        end
    endtask

    integer errors = 0, tests = 0;
    task check(input ok, input [8*48-1:0] msg);
        begin
            tests = tests + 1;
            if (!ok) begin errors = errors + 1; $display("FAIL: %0s", msg); end
        end
    endtask

    reg [11:0] c;
    integer i;
    initial begin
        repeat (300) @(negedge clk);
        @(negedge clk) m_rst = 1'b0;
        check(dut.rst == 1'b0 && dut.u_game.state == 2'd0, "power-on reset done, game in READY");

        // ---- 開始畫面（同一張畫面裡由上往下取樣）----
        frames(1);
        sample(50, 50, c);   check(c == WIN_BG,  "silhouette window, no frame yet");
        sample(177, 21, c);  check(c == OUTLINE, "score text: H of HI");
        sample(121, 201, c); check(c == RED,     "JUMP TO START shown when ready");
        sample(137, 361, c); check(c == SNOW,    "player body (doggy by default)");
        sample(300, 401, c); check(c == SHADE,   "ground line");
        // 預設 doggy；SW0 往上換成雪人：doggy 黑框的地方變成雪人身體的白色
        sample(129, 361, c); check(c == OUTLINE, "doggy outline at (129,361) by default");
        @(negedge clk) SW[0] = 1'b1;
        sample(129, 361, c); check(c == SNOW,    "SW0 up switches to the snowman");
        @(negedge clk) SW[0] = 1'b0;

        // ---- 站著 17 幀，往上 2 幀 ----
        for (i = 0; i < 17; i = i + 1) send_body(10);
        check(dut.u_jump.phase == 2'd2 && dut.u_jump.jumps == 0, "detector calibrated, standing");
        send_body(6);
        send_body(6);
        check(dut.u_jump.jumps == 1, "FPGA detected the jump itself");
        check(acks == 19 && naks == 0, "every frame acknowledged");

        frames(2);
        check(dut.u_game.state == 2'd1 && dut.u_game.dino_h > 0, "jump started the game, player in the air");

        sample(56, 76, c);   check(c == PERSON, "silhouette drawn in the small window");
        sample(121, 201, c); check(c != RED,    "start message gone while running");

        // ---- 偵測線：最後兩幀頭頂在第 6 列 -> 綠線在第 6 列（y 28..29）----
        check(dut.u_jump.cur_ok && dut.u_jump.cur_row == 6, "head row for the green line");
        sample(20, 28, c);   check(c == 12'h4C4, "green head line in the window");

        // ---- SW1 關掉小視窗 ----
        @(negedge clk) SW[1] = 1'b1;
        frames(1);
        sample(56, 76, c);   check(c != PERSON && c != WIN_BG, "SW1 hides the small window");
        @(negedge clk) SW[1] = 1'b0;

        // ---- KEY0 重開一局 ----
        frames(7);
        check(dut.u_game.score != 0, "score counting while running");
        press(0);
        frames(1);
        check(dut.u_game.state == 2'd1 && dut.u_game.score == 0 && dut.u_game.dino_h == 0,
              "KEY0 restarts on the ground with score 0");

        // ---- SW9 + KEY1 = 跳 ----
        @(negedge clk) SW[9] = 1'b1;
        press(1);
        frames(1);
        check(dut.u_game.dino_h > 0 && dut.cap_active == 1'b0, "SW9 on: KEY1 jumps");
        @(negedge clk) SW[9] = 1'b0;

        // ---- KEY1 倒數拍背景（測試時每個數字 1 tick）----
        press(1);
        check(dut.cap_active && caps == 0, "KEY1 starts the countdown");
        frames(4);
        repeat (CPB * 24) @(negedge clk);   // 兩個 byte
        check(!dut.cap_active && caps == 1, "0x42 0xBD sent to the phone after the countdown");

        // ---- 七段顯示最高分 ----
        check(dut.u_game.hi_score == 20'd0 || HEX0 != 8'hFF, "high score digits on HEX");
        check(HEX5 == 8'hFF, "HEX5 blank");
        check(mid_changes == 0, "VGA outputs change only at pixel edges");

        if (errors == 0) $display("PASS: %0d checks, 0 errors", tests);
        else             $display("FAIL: %0d checks, %0d errors", tests, errors);
        $finish;
    end

endmodule
