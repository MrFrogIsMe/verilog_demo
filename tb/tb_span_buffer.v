`timescale 1ns/1ps

// Testbench: span_buffer（三組緩衝：接收中、等待中、顯示中）
// 檢查：還沒有幀時顯示空白、好幀要等 swap_tick 才換、收到一半的幀不會出現、
// commit 和 swap_tick 同時發生、reset。
module tb_span_buffer;

    reg        clk = 1'b0;
    reg        rst = 1'b1;
    reg        we = 1'b0;
    reg  [6:0] waddr = 7'd0;
    reg  [5:0] wdata = 6'd0;
    reg        commit = 1'b0;
    reg        swap_tick = 1'b0;
    reg  [5:0] row = 6'd0, row_b = 6'd0;
    wire [5:0] left, right, left_b, right_b;

    span_buffer dut (
        .clk(clk), .rst(rst), .we(we), .waddr(waddr), .wdata(wdata),
        .commit(commit), .swap_tick(swap_tick), .row(row), .left(left), .right(right),
        .row_b(row_b), .left_b(left_b), .right_b(right_b));

    always #10 clk = ~clk;

    integer errors = 0, tests = 0;
    task check(input ok, input [8*44-1:0] msg);
        begin
            tests = tests + 1;
            if (!ok) begin errors = errors + 1; $display("FAIL: %0s", msg); end
        end
    endtask

    // 幀 k：第 r 列左 = (r + k) % 30，右 = 左 + 5
    task write_frame(input integer k, input integer count);
        integer i;
        begin
            for (i = 0; i < count; i = i + 1) begin
                @(negedge clk);
                we = 1'b1; waddr = i;
                wdata = (i % 2 == 0) ? ((i / 2 + k) % 30) : ((i / 2 + k) % 30 + 5);
            end
            @(negedge clk) we = 1'b0;
        end
    endtask

    task pulse_commit;  begin @(negedge clk) commit = 1'b1;    @(negedge clk) commit = 1'b0;    end endtask
    task pulse_swap;    begin @(negedge clk) swap_tick = 1'b1; @(negedge clk) swap_tick = 1'b0; end endtask

    // 讀第 r 列（同步讀，等一個時脈）；第二個埠同時讀第 59 - r 列
    task read_row(input integer r);
        begin @(negedge clk) begin row = r; row_b = 59 - r; end @(negedge clk); end
    endtask

    // k >= 0：60 列都要和幀 k 一樣；k < 0：60 列都要是空的（0x3F）
    task expect_frame(input integer k, input [8*44-1:0] msg);
        integer r;
        reg ok;
        begin
            ok = 1'b1;
            for (r = 0; r < 60; r = r + 1) begin
                read_row(r);
                if (k < 0) begin
                    if (left !== 6'h3F || right !== 6'h3F || left_b !== 6'h3F || right_b !== 6'h3F) ok = 1'b0;
                end else if (left !== (r + k) % 30 || right !== (r + k) % 30 + 5 ||
                             left_b !== (59 - r + k) % 30 || right_b !== (59 - r + k) % 30 + 5) begin
                    ok = 1'b0;
                end
            end
            check(ok, msg);
        end
    endtask

    initial begin
        $dumpfile("tb_span_buffer.vcd");
        $dumpvars(0, tb_span_buffer);
        repeat (3) @(negedge clk);
        rst = 1'b0;

        expect_frame(-1, "nothing shown before the first frame");

        write_frame(1, 120); pulse_commit;
        expect_frame(-1, "committed frame waits for swap_tick");
        pulse_swap;
        expect_frame(1, "frame 1 shown after swap_tick");

        write_frame(2, 120); pulse_commit;
        expect_frame(1, "frame 2 waits; frame 1 still shown");

        // 幀 3 收到一半（沒 commit）時 swap：顯示幀 2，幀 3 不能混進來
        write_frame(3, 50);
        pulse_swap;
        expect_frame(2, "swap shows frame 2, half frame 3 hidden");

        // 沒有新幀時 swap 不換
        pulse_swap;
        expect_frame(2, "swap without new frame keeps frame 2");

        // 幀 4 收完，又在等待時收完幀 5：只顯示最新的幀 5
        write_frame(4, 120); pulse_commit;
        write_frame(5, 120); pulse_commit;
        pulse_swap;
        expect_frame(5, "newest waiting frame wins");

        // commit 和 swap_tick 同一個時脈
        write_frame(6, 120);
        @(negedge clk) begin commit = 1'b1; swap_tick = 1'b1; end
        @(negedge clk) begin commit = 1'b0; swap_tick = 1'b0; end
        expect_frame(6, "commit and swap in the same cycle");

        // reset 後回到空白
        @(negedge clk) rst = 1'b1;
        @(negedge clk) rst = 1'b0;
        expect_frame(-1, "reset blanks the display");

        if (errors == 0) $display("PASS: %0d checks, 0 errors", tests);
        else             $display("FAIL: %0d checks, %0d errors", tests, errors);
        $finish;
    end

endmodule
