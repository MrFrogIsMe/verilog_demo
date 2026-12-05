`timescale 1ns/1ps

// Testbench: bg_capture（KEY1 倒數 3 秒拍背景）
// TICKS_PER_DIGIT = 4，tick 每 3 個時脈一次。
// 檢查：平常不動作、按下後 3 -> 2 -> 1、數完送一個 send、倒數中再按不理、reset 中斷倒數。
module tb_bg_capture;

    reg clk = 1'b0, rst = 1'b1, start = 1'b0, tick = 1'b0;
    wire       active, send;
    wire [1:0] digit;

    bg_capture #(.TICKS_PER_DIGIT(4)) dut (
        .clk(clk), .rst(rst), .start(start), .tick(tick),
        .active(active), .digit(digit), .send(send));

    always #10 clk = ~clk;

    integer sends = 0;
    always @(posedge clk) if (send) sends = sends + 1;

    integer errors = 0, tests = 0;
    task check(input ok, input [8*44-1:0] msg);
        begin
            tests = tests + 1;
            if (!ok) begin errors = errors + 1; $display("FAIL: %0s", msg); end
        end
    endtask

    task ticks(input integer n);
        integer i;
        begin
            for (i = 0; i < n; i = i + 1) begin
                @(negedge clk) tick = 1'b1;
                @(negedge clk) tick = 1'b0;
                @(negedge clk);
            end
        end
    endtask

    task press; begin @(negedge clk) start = 1'b1; @(negedge clk) start = 1'b0; end endtask

    initial begin
        $dumpfile("tb_bg_capture.vcd");
        $dumpvars(0, tb_bg_capture);
        repeat (3) @(negedge clk);
        rst = 1'b0;

        ticks(10);
        check(!active && sends == 0, "idle without a press");

        press;
        check(active && digit == 3, "press starts the countdown at 3");
        ticks(4);
        check(active && digit == 2, "then 2");
        press;
        ticks(4);
        check(active && digit == 1, "then 1, a second press is ignored");
        ticks(3);
        check(active && sends == 0, "nothing sent before the end");
        ticks(1);
        @(negedge clk);
        check(!active && sends == 1, "one send at the end, back to idle");
        ticks(10);
        check(sends == 1, "no extra sends afterwards");

        press;
        ticks(2);
        @(negedge clk) rst = 1'b1;
        @(negedge clk) rst = 1'b0;
        ticks(20);
        check(!active && sends == 1, "reset cancels the countdown");

        if (errors == 0) $display("PASS: %0d checks, 0 errors", tests);
        else             $display("FAIL: %0d checks, %0d errors", tests, errors);
        $finish;
    end

endmodule
