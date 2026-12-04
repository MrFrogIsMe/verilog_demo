`timescale 1ns/1ps

// Testbench: light_filter（光感測器輸入的同步與毛刺過濾）
// MIN_CYCLES 縮成 8：訊號要穩定超過 8 個時脈才算數。
module tb_light_filter;

    localparam MIN = 8;

    reg  clk = 1'b0, rst = 1'b1, raw = 1'b0, invert = 1'b0;
    wire light;

    light_filter #(.MIN_CYCLES(MIN)) dut (
        .clk(clk), .rst(rst), .light_raw(raw), .invert(invert), .light(light));

    always #10 clk = ~clk;

    integer tests = 0, errors = 0;

    task check(input ok, input [8*36-1:0] msg);
        begin
            tests = tests + 1;
            if (!ok) begin errors = errors + 1; $display("FAIL: %0s (t=%0t)", msg, $time); end
        end
    endtask

    initial begin
        repeat (3) @(posedge clk);
        @(negedge clk) rst = 1'b0;
        repeat (4) @(posedge clk);
        check(light === 1'b0, "dark after reset");

        // 持續亮：不會立刻反應，穩定夠久才變 1
        raw = 1'b1;
        repeat (MIN - 2) @(posedge clk);
        check(light === 1'b0, "not yet after MIN-2 cycles");
        repeat (8) @(posedge clk);
        check(light === 1'b1, "lit after MIN+6 cycles");

        // 持續暗：同樣要穩定夠久
        raw = 1'b0;
        repeat (MIN - 2) @(posedge clk);
        check(light === 1'b1, "still lit shortly after drop");
        repeat (8) @(posedge clk);
        check(light === 1'b0, "dark after MIN+6 cycles");

        // 短亮脈衝（毛刺）被濾掉
        raw = 1'b1; repeat (MIN / 2) @(posedge clk);
        raw = 1'b0; repeat (MIN * 3) @(posedge clk);
        check(light === 1'b0, "short bright glitch rejected");

        // 亮的期間出現短暫掉落，也要被濾掉
        raw = 1'b1; repeat (MIN * 3) @(posedge clk);
        check(light === 1'b1, "lit again");
        raw = 1'b0; repeat (MIN / 2) @(posedge clk);
        raw = 1'b1; repeat (MIN * 3) @(posedge clk);
        check(light === 1'b1, "short dropout rejected");

        // 反相：raw 為 0 代表有光
        raw = 1'b0; repeat (MIN * 3) @(posedge clk);
        check(light === 1'b0, "dark before invert");
        invert = 1'b1; repeat (MIN * 3) @(posedge clk);
        check(light === 1'b1, "invert: raw low = lit");
        raw = 1'b1; repeat (MIN * 3) @(posedge clk);
        check(light === 1'b0, "invert: raw high = dark");
        invert = 1'b0; raw = 1'b0;
        repeat (MIN * 3) @(posedge clk);

        // reset 把輸出清成暗
        raw = 1'b1; repeat (MIN * 3) @(posedge clk);
        check(light === 1'b1, "lit before reset");
        @(negedge clk) rst = 1'b1; @(negedge clk);
        check(light === 1'b0, "reset clears output");
        rst = 1'b0;

        if (errors == 0) $display("PASS: %0d checks, 0 errors", tests);
        else             $display("FAIL: %0d checks, %0d errors", tests, errors);
        $finish;
    end

endmodule
