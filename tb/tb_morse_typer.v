`timescale 1ns/1ps

// Testbench: morse_typer_top（按鍵輸入 -> FSM -> 七段顯示）
// 把去彈跳、逾時、錯誤顯示時間縮短，讓模擬幾千個時脈就跑完。
module tb_morse_typer;

    localparam DEB = 3;    // 去彈跳週期
    localparam TMO = 30;   // 停頓多久自動確定字母
    localparam ERR = 10;   // 錯誤燈持續時間

    reg        clk = 1'b0;
    reg  [1:0] KEY = 2'b11;                 // 低電位有效，放開 = 1
    reg  [9:0] SW  = 10'b0000000001;        // SW[0] = reset，一開始先 reset
    wire [9:0] LEDR;
    wire [7:0] HEX0, HEX1, HEX2, HEX3, HEX4, HEX5;

    integer tests  = 0;
    integer errors = 0;
    reg     err_seen = 1'b0;

    morse_typer_top #(
        .DEBOUNCE_CYCLES(DEB), .TIMEOUT_CYCLES(TMO), .ERROR_CYCLES(ERR)
    ) dut (
        .MAX10_CLK1_50(clk), .KEY(KEY), .SW(SW), .LEDR(LEDR),
        .HEX0(HEX0), .HEX1(HEX1), .HEX2(HEX2),
        .HEX3(HEX3), .HEX4(HEX4), .HEX5(HEX5)
    );

    // 單獨測七段字型
    reg  [7:0] seg_in;
    wire [7:0] seg_out;
    seg7_char u_seg_test (.ascii(seg_in), .hex_n(seg_out));

    always #10 clk = ~clk;
    always @(posedge clk) if (LEDR[9]) err_seen <= 1'b1;

    task check(input ok, input [8*40-1:0] msg);
        begin
            tests = tests + 1;
            if (!ok) begin
                errors = errors + 1;
                $display("FAIL: %0s (t=%0t)", msg, $time);
            end
        end
    endtask

    task do_reset;
        begin
            SW[0] = 1'b1; repeat (6) @(posedge clk);
            SW[0] = 1'b0; repeat (4) @(posedge clk);
            err_seen = 1'b0;
        end
    endtask

    // 按一下並放開：KEY[0] = 點，KEY[1] = 橫
    task press(input is_dash);
        begin
            if (is_dash) KEY[1] = 1'b0; else KEY[0] = 1'b0;
            repeat (DEB + 4) @(posedge clk);
            KEY = 2'b11;
            repeat (DEB + 4) @(posedge clk);
        end
    endtask

    // 把 ".-" 這種字串逐個按下去，不等逾時
    task send(input [47:0] s);
        integer i;
        reg [7:0] b;
        begin
            for (i = 5; i >= 0; i = i - 1) begin
                b = s[i*8 +: 8];
                if (b == "-")      press(1'b1);
                else if (b == ".") press(1'b0);
            end
        end
    endtask

    // 送完一個字母再停頓，等它逾時確定
    task letter(input [47:0] s);
        begin
            send(s);
            repeat (TMO + 12) @(posedge clk);
        end
    endtask

    initial begin
        $dumpfile("tb_morse_typer.vcd");
        $dumpvars(0, tb_morse_typer);

        // ---- 七段字型 ----
        seg_in = "8"; #1; check(seg_out === 8'h80, "seg '8' all on");
        seg_in = "1"; #1; check(seg_out === 8'hF9, "seg '1'");
        seg_in = "E"; #1; check(seg_out === 8'h86, "seg 'E'");
        seg_in = 8'h00; #1; check(seg_out === 8'hFF, "seg blank");

        // ---- reset 後的初始狀態 ----
        do_reset;
        check(dut.u_buf.chars === 40'd0, "buffer empty after reset");
        check(dut.node === 6'd1,         "node = root after reset");

        // ---- 沒按鍵就不能自己確定 ----
        repeat (100) @(posedge clk);
        check(dut.u_buf.chars === 40'd0, "idle: nothing committed");
        check(dut.node === 6'd1,         "idle: node stays root");

        // ---- 單一符號：點 -> E，橫 -> T ----
        letter(".");
        check(dut.u_buf.chars[7:0] === "E", "'.' -> E");
        check(HEX1 === 8'h86,               "HEX1 shows E");
        letter("-");
        check(dut.u_buf.chars[15:0] === "ET", "'-' -> T, E shifted");

        // ---- 每次按鍵都會重新計時：兩個點 = I，不是 E E ----
        do_reset;
        letter("..");
        check(dut.u_buf.chars[7:0] === "I",  "'..' -> I");
        check(dut.u_buf.chars[15:8] === 8'd0, "'..' is one letter, not two");

        // ---- SOS ----
        do_reset;
        letter("..."); letter("---"); letter("...");
        check(dut.u_buf.chars[23:0] === "SOS", "SOS");

        // ---- 第 5 個符號不用等逾時，立刻確定 ----
        do_reset;
        send(".....");                       // 5 -> 沒有額外等待
        check(dut.u_buf.chars[7:0] === "5", "5 symbols auto-commit");
        check(dut.node === 6'd1,            "node back to root after commit");

        // ---- 無效的 5 符號組合：亮錯誤燈、不寫入 ----
        do_reset;
        send("-.-.-");
        repeat (ERR + 10) @(posedge clk);
        check(err_seen,                      "invalid code raises error");
        check(dut.u_buf.chars === 40'd0,     "invalid code not stored");
        check(dut.node === 6'd1,             "node back to root after error");
        check(LEDR[9] === 1'b0,              "error clears itself");

        // ---- 輸入到一半按 reset ----
        do_reset;
        press(1'b0);
        check(dut.node !== 6'd1, "pressing moves node");
        SW[0] = 1'b1; repeat (4) @(posedge clk); SW[0] = 1'b0;
        repeat (4) @(posedge clk);
        check(dut.node === 6'd1,        "reset mid-entry -> root");
        repeat (TMO + 10) @(posedge clk);
        check(dut.u_buf.chars === 40'd0, "reset mid-entry commits nothing");

        // ---- 緩衝區只留最近 5 個字母，最舊的被擠掉 ----
        do_reset;
        letter(".-"); letter("-..."); letter("-.-."); letter("-.."); letter("."); letter("..-.");
        check(dut.u_buf.chars === "BCDEF", "scroll keeps last 5");
        check(HEX1 === 8'h8E,              "HEX1 shows F");   // F = 0x8E

        if (errors == 0) $display("PASS: %0d checks, 0 errors", tests);
        else             $display("FAIL: %0d checks, %0d errors", tests, errors);
        $finish;
    end

endmodule
