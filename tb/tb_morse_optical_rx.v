`timescale 1ns/1ps

// Testbench: morse_optical_rx_top（光感測輸入 -> 濾波 -> 自適應計時 -> 解碼 -> 七段）
//
// 模擬時 1 ms = CLKS_PER_MS 個時脈，濾波的最短脈衝 5 ms = FILTER_CYCLES 個時脈。
// 測試用的「手機」是 tb 裡的任務：依單位時間 T 產生亮暗，可加抖動。
// 摩斯表在這裡用 ".-" 字串另寫一份，和 DUT 內的表互相獨立。
module tb_morse_optical_rx;

    localparam CLKS_PER_MS   = 10;
    localparam FILTER_CYCLES = 5 * CLKS_PER_MS;
    localparam T_INIT        = 100;

    reg        clk = 1'b0;
    reg  [1:0] KEY = 2'b11;
    reg  [9:0] SW  = 10'b0000000001;        // SW0 = reset
    reg        light_in = 1'b0;
    wire [9:0] LEDR;
    wire [7:0] HEX0, HEX1, HEX2, HEX3, HEX4, HEX5;

    morse_optical_rx_top #(
        .CLKS_PER_MS(CLKS_PER_MS), .FILTER_CYCLES(FILTER_CYCLES), .T_INIT_MS(T_INIT)
    ) dut (
        .MAX10_CLK1_50(clk), .KEY(KEY), .SW(SW), .LEDR(LEDR),
        .HEX0(HEX0), .HEX1(HEX1), .HEX2(HEX2), .HEX3(HEX3), .HEX4(HEX4), .HEX5(HEX5),
        .LIGHT_IN(light_in));

    always #10 clk = ~clk;

    integer tests = 0, errors = 0;
    integer push_cnt = 0, space_cnt = 0, err_cnt = 0, sync_cnt = 0;

    always @(posedge clk) begin
        if (dut.push)       push_cnt  <= push_cnt + 1;
        if (dut.push_space) space_cnt <= space_cnt + 1;
        if (dut.rx_error)   err_cnt   <= err_cnt + 1;
        if (dut.rx_sync)    sync_cnt  <= sync_cnt + 1;
    end

    task check(input ok, input [8*40-1:0] msg);
        begin
            tests = tests + 1;
            if (!ok) begin errors = errors + 1; $display("FAIL: %0s (t=%0t)", msg, $time); end
        end
    endtask

    // ---------- 假手機：依單位時間 T 產生亮暗 ----------
    integer T_ms  = T_INIT;     // 目前的單位時間
    integer J     = 0;          // 抖動 +-J%
    integer seed  = 7;
    reg     inv_drive = 1'b0;   // 1 = 感測器輸出反相（亮 = 低電位）
    integer r, d;

    task hold(input level, input integer ms);
        begin
            light_in = level ^ inv_drive;
            repeat (ms * CLKS_PER_MS) @(posedge clk);
        end
    endtask

    task wait_units(input level, input integer n);
        begin
            d = n * T_ms;
            if (J > 0) begin
                r = $random(seed);
                if (r < 0) r = -r;
                d = d * (100 - J + (r % (2 * J + 1))) / 100;
            end
            hold(level, d);
        end
    endtask

    // 獨立的摩斯表（. = 點，- = 橫）
    function [47:0] pat(input [7:0] c);
        begin
            case (c)
                "A": pat = ".-";    "B": pat = "-...";  "C": pat = "-.-.";  "D": pat = "-..";
                "E": pat = ".";     "F": pat = "..-.";  "G": pat = "--.";   "H": pat = "....";
                "I": pat = "..";    "J": pat = ".---";  "K": pat = "-.-";   "L": pat = ".-..";
                "M": pat = "--";    "N": pat = "-.";    "O": pat = "---";   "P": pat = ".--.";
                "Q": pat = "--.-";  "R": pat = ".-.";    "S": pat = "...";   "T": pat = "-";
                "U": pat = "..-";   "V": pat = "...-";  "W": pat = ".--";   "X": pat = "-..-";
                "Y": pat = "-.--";  "Z": pat = "--..";
                "0": pat = "-----"; "1": pat = ".----"; "2": pat = "..---"; "3": pat = "...--";
                "4": pat = "....-"; "5": pat = ".....";  "6": pat = "-...."; "7": pat = "--...";
                "8": pat = "---.."; "9": pat = "----.";
                "!": pat = "-.-.-";                     // 不在表內的 5 符號組合
                default: pat = 48'd0;
            endcase
        end
    endfunction

    task send_char(input [7:0] c);
        integer i;
        reg [47:0] p;
        reg [7:0] b;
        reg started;
        begin
            p = pat(c); started = 1'b0;
            for (i = 5; i >= 0; i = i - 1) begin
                b = p[i*8 +: 8];
                if (b == "." || b == "-") begin
                    if (started) wait_units(1'b0, 1);
                    wait_units(1'b1, (b == "-") ? 3 : 1);
                    started = 1'b1;
                end
            end
        end
    endtask

    // 字母之間 3T，空白字元讓間隔變成 7T；最後只補 3T，剛好讓最後一個字母確定、還不到單字間隔
    task send_text(input [8*8-1:0] s);
        integer i, gap;
        reg [7:0] c;
        reg have_prev;
        begin
            have_prev = 1'b0; gap = 3;
            for (i = 7; i >= 0; i = i - 1) begin
                c = s[i*8 +: 8];
                if (c == " ") gap = 7;
                else if (c != 0) begin
                    if (have_prev) wait_units(1'b0, gap);
                    send_char(c);
                    have_prev = 1'b1; gap = 3;
                end
            end
            wait_units(1'b0, 3);
        end
    endtask

    // 前導：8 個點（超過 5 個符號，接收端會當作同步標記丟掉），讓接收端抓到速度
    task preamble;
        integer i;
        begin
            for (i = 0; i < 8; i = i + 1) begin
                wait_units(1'b1, 1);
                wait_units(1'b0, 1);
            end
            wait_units(1'b0, 5);
        end
    endtask

    task do_reset;
        begin
            SW[0] = 1'b1; repeat (8) @(posedge clk);
            SW[0] = 1'b0; repeat (6) @(posedge clk);
            light_in = inv_drive;
            T_ms = T_INIT; J = 0;
        end
    endtask

    wire [39:0] chars = dut.u_buf.chars;

    // 七段顯示 t_est 的對照
    function [7:0] nib_ascii(input [3:0] n);
        nib_ascii = (n < 10) ? ("0" + n) : ("A" + n - 10);
    endfunction
    wire [7:0] exp0, exp1, exp2;
    seg7_char u_e0 (.ascii(nib_ascii(dut.t_est[3:0])),  .hex_n(exp0));
    seg7_char u_e1 (.ascii(nib_ascii(dut.t_est[7:4])),  .hex_n(exp1));
    seg7_char u_e2 (.ascii(nib_ascii(dut.t_est[11:8])), .hex_n(exp2));

    integer k, base_push, base_err, base_sync, base_space;

    initial begin
        $dumpfile("tb_morse_optical_rx.vcd");
        $dumpvars(0, tb_morse_optical_rx);

        // ---- 1. 基本：前導加 SOS ----
        do_reset;
        check(dut.t_est === T_INIT, "t_est starts at T_INIT");
        preamble;
        check(sync_cnt >= 1,           "preamble seen as sync mark");
        send_text("SOS");
        check(chars[23:0] === "SOS",   "SOS decoded");
        check(chars[39:24] === 16'd0,  "preamble produced no stray chars");
        check(dut.node === 6'd1,       "node back to root");
        base_space = space_cnt;
        wait_units(1'b0, 30);                          // 訊息結束後螢幕一直黑著
        check(space_cnt == base_space && chars[23:0] === "SOS" && chars[31:24] === 8'd0,
              "no trailing space after message");

        // ---- 2. 單字間隔 7T 會產生一個空白 ----
        do_reset; preamble;
        send_text("A B");
        check(chars[23:0] === "A B",   "word gap -> one space");

        // ---- 3. 很長的間隔只產生一個空白 ----
        do_reset; preamble;
        send_text("E");
        wait_units(1'b0, 30);
        send_text("T");
        check(chars[23:0] === "E T",   "long gap -> still one space");
        check(chars[31:24] === 8'd0,   "no extra spaces");

        // ---- 4. 一開始的長空白不會變成前導空白 ----
        do_reset;
        wait_units(1'b0, 30);
        send_text("E");
        check(chars[7:0] === "E" && chars[15:8] === 8'd0, "no leading space");

        // ---- 5. 數字：5 個點是 5，和前導（8 個點）不一樣 ----
        do_reset;
        send_text("5");
        send_text("0");
        check(chars[15:0] === "50",    "digits 5 and 0 (5-symbol codes)");

        // ---- 6. 速度適應：前導之後速度切換 ----
        do_reset;
        T_ms = 60; preamble;
        send_text("RAT");
        check(chars[23:0] === "RAT",   "decode at T=60");
        check(dut.t_est >= 50 && dut.t_est <= 70, "t_est tracks 60 ms");
        T_ms = 80;                                  // 沒有新前導，直接變慢
        send_text("EAT");
        check(chars[23:0] === "EAT",   "slow down to T=80 without preamble");
        T_ms = 110;
        send_text("EAT");
        check(chars[23:0] === "EAT",   "slow down to T=110 without preamble");
        check(dut.t_est >= 85 && dut.t_est <= 135, "t_est tracks 110 ms");

        // ---- 7. 抖動：每個時間長度隨機 +-20% ----
        for (k = 0; k < 3; k = k + 1) begin
            do_reset; J = 20; preamble;
            send_text("SOS");
            check(chars[23:0] === "SOS", "SOS with +-20% jitter");
        end
        do_reset; J = 20; preamble;
        send_text("OK");
        check(chars[15:0] === "OK",    "OK with +-20% jitter");

        // ---- 8. 毛刺 ----
        do_reset;
        base_push = push_cnt; base_err = err_cnt;
        hold(1'b1, 3); hold(1'b0, 20 * 10);          // 3 ms 閃光，小於濾波的 5 ms
        check(push_cnt == base_push && err_cnt == base_err && dut.node === 6'd1,
              "3 ms flash ignored while idle");
        hold(1'b1, 100); hold(1'b0, 2); hold(1'b1, 198);   // 橫（300 ms）中間掉 2 ms
        hold(1'b0, 3 * T_INIT);
        check(chars[7:0] === "T",      "2 ms dropout inside a dash ignored");

        // ---- 9. 光一直亮著（環境光變化）：當雜訊丟掉，之後恢復正常 ----
        do_reset;
        base_err = err_cnt;
        hold(1'b1, 20 * T_INIT); hold(1'b0, 3 * T_INIT);
        check(err_cnt == base_err + 1, "stuck light raises error");
        check(chars === 40'd0,         "stuck light produces no char");
        send_text("E");
        check(chars[7:0] === "E",      "recovers after stuck light");

        // ---- 10. 無效的 5 符號組合 ----
        do_reset;
        base_err = err_cnt;
        send_text("!");
        check(err_cnt == base_err + 1, "invalid code raises error");
        check(chars === 40'd0,         "invalid code not stored");

        // ---- 11. 感測器輸出反相（SW1）----
        do_reset;
        SW[1] = 1'b1; inv_drive = 1'b1; light_in = 1'b1;
        repeat (20) @(posedge clk);
        preamble;
        send_text("SOS");
        check(chars[23:0] === "SOS",   "inverted sensor, SW1 = 1");
        SW[1] = 1'b0; inv_drive = 1'b0; light_in = 1'b0;

        // ---- 12. 打到一半 reset ----
        do_reset;
        hold(1'b1, T_INIT); hold(1'b0, T_INIT / 2);
        check(dut.node !== 6'd1,       "symbol pending");
        SW[0] = 1'b1; repeat (6) @(posedge clk); SW[0] = 1'b0;
        light_in = 1'b0;
        hold(1'b0, 10 * T_INIT);
        check(dut.node === 6'd1 && chars === 40'd0, "reset mid-letter clears everything");

        // ---- 13. SW9：七段顯示 t_est（十六進位）----
        do_reset; preamble; send_text("E");
        SW[9] = 1'b1; #1;
        check(HEX0 === exp0 && HEX1 === exp1 && HEX2 === exp2, "SW9 shows t_est in hex");
        SW[9] = 1'b0; #1;

        if (errors == 0) $display("PASS: %0d checks, 0 errors", tests);
        else             $display("FAIL: %0d checks, %0d errors", tests, errors);
        $finish;
    end

endmodule
