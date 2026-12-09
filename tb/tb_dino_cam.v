`timescale 1ns/1ps

// Testbench: dino_top 的鏡頭模式（SW8 = 1），接 ov7670_model。
// 鏡頭用縮小的設定（每格 2x2、裁切 x = 5..84、畫面 90x124），SCCB 和等待時間縮短。
// 流程：開機寫完鏡頭設定 -> 還沒拍背景時剪影是空的 -> KEY1 倒數 -> 鎖曝光、拍 16 張背景 ->
//       人走進來 -> 偵測校正、站立、頭頂在對的列 -> 人往上 4 列 -> 偵測到跳、遊戲開始 ->
//       小視窗畫出剪影（左右翻轉）-> SW6 看原圖 -> SW8 = 0 回到藍牙時不再收鏡頭的剪影。
module tb_dino_cam;

    reg        clk = 1'b0;
    reg  [1:0] KEY = 2'b11;
    reg  [9:0] SW  = 10'd0;
    wire [9:0] LEDR;
    wire [7:0] HEX0, HEX1, HEX2, HEX3, HEX4, HEX5;
    wire [3:0] VGA_R, VGA_G, VGA_B;
    wire       VGA_HS, VGA_VS, link_tx;

    wire       pclk, vsync, href, xclk, sioc, cam_rst, pwdn;
    wire [7:0] d;
    wire       siod;
    pullup (siod);

    reg        person_on = 1'b0;
    reg  [9:0] p_top = 10'd20;

    // 人：x = 35..50 -> 格 15..22；y = p_top..p_top+79 -> 頭頂在第 p_top / 2 格列
    ov7670_model #(.W(90), .H(124)) cam (
        .pclk(pclk), .vsync(vsync), .href(href), .d(d),
        .person_on(person_on), .p_left(10'd35), .p_top(p_top), .p_w(10'd16), .p_h(10'd80), .p_y(8'd230));

    dino_top #(.CLKS_PER_BIT(8), .DEBOUNCE_CYCLES(4), .FLASH_CYCLES(100), .TICKS_PER_DIGIT(1),
               .CAM_WAIT(50), .CAM_QUARTER(2), .CAM_LOG2_CELL(1), .CAM_CROP_X0(5),
               .DUMP_WAIT_W(17), .DUMP_LINE(60)) dut (
        .MAX10_CLK1_50(clk), .KEY(KEY), .SW(SW), .LEDR(LEDR),
        .HEX0(HEX0), .HEX1(HEX1), .HEX2(HEX2), .HEX3(HEX3), .HEX4(HEX4), .HEX5(HEX5),
        .VGA_R(VGA_R), .VGA_G(VGA_G), .VGA_B(VGA_B), .VGA_HS(VGA_HS), .VGA_VS(VGA_VS),
        .LINK_RX(1'b1), .LINK_TX(link_tx),
        .CAM_XCLK(xclk), .CAM_SIOC(sioc), .CAM_SIOD(siod), .CAM_VSYNC(vsync), .CAM_HREF(href),
        .CAM_PCLK(pclk), .CAM_D(d), .CAM_RESET(cam_rst), .CAM_PWDN(pwdn));

    always #10 clk = ~clk;

    localparam [11:0] PERSON = 12'hFFF;

    integer errors = 0, tests = 0;
    task check(input ok, input [8*52-1:0] msg);
        begin
            tests = tests + 1;
            if (!ok) begin errors = errors + 1; $display("FAIL: %0s (phase %0d jumps %0d)", msg, dut.u_jump.phase, dut.u_jump.jumps); end
        end
    endtask

    integer goods = 0, valids = 0;
    always @(posedge clk) begin
        if (dut.c_good)   goods  = goods + 1;
        if (dut.st_valid) valids = valids + 1;
    end

    task cam_frames(input integer n);
        integer f0;
        begin f0 = cam.frames; wait (cam.frames == f0 + n); repeat (20000) @(negedge clk); end
    endtask

    task press(input integer k);
        begin
            @(negedge clk) KEY[k] = 1'b0;
            repeat (20) @(negedge clk);
            @(negedge clk) KEY[k] = 1'b1;
            repeat (20) @(negedge clk);
        end
    endtask

    wire [11:0] rgb = {VGA_R, VGA_G, VGA_B};
    task sample(input integer px, input integer py, output [11:0] c);
        begin
            @(negedge clk);
            while (!(dut.u_sync.pix_tick && dut.u_sync.x == px && dut.u_sync.y == py)) @(negedge clk);
            @(posedge clk); @(negedge clk);
            c = rgb;
        end
    endtask

    // link_tx 解碼（CLKS_PER_BIT = 8 -> 一個位元 160 ns），傾印的檢查用
    reg [7:0] rxb;
    reg [7:0] rxmem [0:4095];
    integer   rxn = 0, ri;
    always @(negedge link_tx) begin
        #240;
        for (ri = 0; ri < 8; ri = ri + 1) begin rxb[ri] = link_tx; #160; end
        rxmem[rxn % 4096] = rxb;
        rxn = rxn + 1;
    end

    reg [11:0] c;
    integer g0, kk, bad;
    initial begin
        SW[8] = 1'b1;
        wait (dut.rst == 1'b0);
        check(cam_rst === 1'b1 && pwdn === 1'b0, "camera RESET high, PWDN low");

        cam_frames(2);
        check(dut.u_cam_init.done, "camera registers written over SCCB");
        check(goods >= 1 && dut.u_jump.phase == 2'd0, "frames flow, no background: nobody");

        // ---- KEY1：倒數完拍背景（倒數開始放開曝光、結束鎖住）----
        press(1);
        check(dut.cap_active, "KEY1 starts the countdown");
        wait (dut.cap_send);
        @(negedge clk);
        check(dut.u_cam_init.pend_lock || dut.u_cam_init.extra, "exposure lock requested at the end");
        cam_frames(18);
        check(dut.u_cam_fe.bg_ready, "16-frame background captured");

        // ---- 人走進來，站好校正 ----
        person_on = 1'b1;
        cam_frames(20);
        check(dut.u_jump.phase == 2'd2, "person detected and calibrated (standing)");
        check(dut.u_jump.cur_row == 10 && dut.u_jump.base_row == 10, "head row 10, baseline row 10");

        // ---- 往上 4 列：跳 ----
        g0 = dut.u_jump.jumps;
        p_top = 10'd12;
        cam_frames(2);
        check(dut.u_jump.jumps == g0 + 1, "jump detected from the camera");
        @(posedge dut.frame_tick); repeat (5) @(negedge clk);   // 遊戲每張 VGA 畫面才更新一次
        check(dut.u_game.state == 2'd1, "the jump started the game");
        p_top = 10'd20;
        cam_frames(3);

        // ---- 小視窗：人在格 15..22，翻轉後是 17..24；第 30 格列 ----
        sample(16 + 2 * 20, 16 + 2 * 30, c);
        check(c == PERSON, "mirrored silhouette drawn in the window");
        sample(16 + 2 * 3, 16 + 2 * 30, c);
        check(c != PERSON, "left of the person is empty");

        // ---- SW6：原圖（人的亮度 230 -> 每色 0xE）----
        @(negedge clk) SW[6] = 1'b1;
        sample(16 + 2 * 20, 16 + 2 * 30, c);
        check(c == 12'hEEE, "SW6 shows the camera image (bright person)");
        sample(16 + 2 * 3, 16 + 2 * 30, c);
        check(c != 12'hEEE && c[11:8] == c[7:4] && c[7:4] == c[3:0], "background shown in gray");
        @(negedge clk) SW[6] = 1'b0;

        // ---- SW8 = 1、SW6 = 1：除錯傾印（縮圖 + 一列原始 byte 經 link_tx 送出）----
        repeat (3000) @(negedge clk);
        rxn = 0;
        @(negedge clk) SW[6] = 1'b1;
        wait (rxn >= 2 + 2400 + 1024);
        check(rxmem[0] == 8'hA5 && rxmem[1] == 8'h5A, "dump: packet header A5 5A on link_tx");
        // 人在格 15..22、第 30 格列（第 60 列像素）：縮圖該格 = 230；背景格是 60 + (3x + 2y) % 80 的平均，不用逐格比
        check(rxmem[2 + 30 * 40 + 18] == 8'd230, "dump: grid byte of the person cell is bright");
        check(rxmem[2 + 30 * 40 + 2] != 8'd230, "dump: grid byte outside the person is not");
        // 原始：第 60 列（y = 60）：偶數 byte = 亮度，奇數 byte = 0x80；人 x = 35..50 -> byte 70..101
        bad = 0;
        for (kk = 0; kk < 180; kk = kk + 2)
            if (rxmem[2 + 2400 + kk] !== ((kk / 2 >= 35 && kk / 2 < 51) ? 8'd230 : 8'd60 + ((3 * (kk / 2) + 120) % 80))) bad = bad + 1;
        for (kk = 1; kk < 180; kk = kk + 2)
            if (rxmem[2 + 2400 + kk] !== 8'h80) bad = bad + 1;
        check(bad == 0, "dump: raw line bytes are Y U Y V as sent by camera");
        @(negedge clk) SW[6] = 1'b0;
        repeat (3000) @(negedge clk);

        // ---- SW8 = 0：回到藍牙，鏡頭的剪影不再進來 ----
        @(negedge clk) SW[8] = 1'b0;
        valids = 0;
        cam_frames(2);
        check(valids == 0 && dut.u_jump.phase == 2'd2, "Bluetooth mode ignores camera frames");

        if (errors == 0) $display("PASS: %0d checks, 0 errors", tests);
        else             $display("FAIL: %0d checks, %0d errors", tests, errors);
        $finish;
    end

    initial begin #400_000_000; $display("FAIL: timeout"); $finish; end

endmodule
