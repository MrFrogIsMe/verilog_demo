`timescale 1ns/1ps

// Testbench: divider（逐位元除法）
// 和 Verilog 的 / 比對：一般值、邊界（被除數 0、除數 1、商剛好整除、最大值）、
// 忙碌時再送 start 不理、除以 0、reset。
module tb_divider;

    reg         clk = 1'b0;
    reg         rst = 1'b1;
    reg         start = 1'b0;
    reg  [21:0] num = 22'd0;
    reg  [11:0] den = 12'd1;
    wire        busy, done;
    wire [21:0] quot;

    divider #(.N(22), .D(12)) dut (
        .clk(clk), .rst(rst), .start(start), .num(num), .den(den),
        .busy(busy), .done(done), .quot(quot));

    always #10 clk = ~clk;

    integer errors = 0, tests = 0;
    task check(input ok, input [8*44-1:0] msg);
        begin
            tests = tests + 1;
            if (!ok) begin errors = errors + 1; $display("FAIL: %0s", msg); end
        end
    endtask

    task divide(input [21:0] n, input [11:0] d, output [21:0] q);
        begin
            @(negedge clk) begin num = n; den = d; start = 1'b1; end
            @(negedge clk) start = 1'b0;
            wait (done === 1'b1);
            q = quot;
            @(negedge clk);
        end
    endtask

    reg [21:0] q;
    integer i, bad;
    initial begin
        $dumpfile("tb_divider.vcd");
        $dumpvars(0, tb_divider);
        repeat (3) @(negedge clk);
        rst = 1'b0;

        divide(22'd141600 << 4, 12'd2400, q);  check(q == (22'd141600 << 4) / 2400, "typical centroid");
        divide(22'd0, 12'd37, q);              check(q == 22'd0,                    "zero numerator");
        divide(22'd12345, 12'd1, q);           check(q == 22'd12345,                "divide by one");
        divide(22'd4096, 12'd64, q);           check(q == 22'd64,                   "exact division");
        divide(22'h3FFFFF, 12'hFFF, q);        check(q == 22'h3FFFFF / 12'hFFF,     "largest values");
        divide(22'd100, 12'd0, q);             check(q == 22'h3FFFFF,               "divide by zero saturates");

        bad = 0;
        for (i = 1; i < 200; i = i + 1) begin
            divide(i * 7919 + 13, i * 37 % 4000 + 1, q);
            if (q !== (i * 7919 + 13) / (i * 37 % 4000 + 1)) bad = bad + 1;
        end
        check(bad == 0, "199 mixed divisions");

        // 忙碌時再按 start 不影響
        @(negedge clk) begin num = 22'd1000; den = 12'd10; start = 1'b1; end
        @(negedge clk) begin num = 22'd5;    den = 12'd5;  end
        @(negedge clk) start = 1'b0;
        wait (done === 1'b1);
        check(quot == 22'd100, "start while busy is ignored");

        // reset 中斷
        @(negedge clk) begin num = 22'd999; den = 12'd3; start = 1'b1; end
        @(negedge clk) start = 1'b0;
        repeat (5) @(negedge clk);
        rst = 1'b1;
        @(negedge clk) rst = 1'b0;
        check(!busy && !done, "reset clears busy");

        if (errors == 0) $display("PASS: %0d checks, 0 errors", tests);
        else             $display("FAIL: %0d checks, %0d errors", tests, errors);
        $finish;
    end

endmodule
