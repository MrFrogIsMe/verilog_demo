`timescale 1ns/1ps

// Testbench: frame_stats
// 模擬 frame_rx 的寫入（waddr 0..119），檢查格數、Σ列號、最上與最下的列；
// 壞幀不更新、空幀、不合法的邊界（> 39、左 > 右）不算；
// 頭頂 head 要連續兩列，頭上方單獨一列的雜點不算。
module tb_frame_stats;

    reg        clk = 1'b0;
    reg        rst = 1'b1;
    reg        we = 1'b0;
    reg  [6:0] waddr = 7'd0;
    reg  [5:0] wdata = 6'd0;
    reg        good = 1'b0;
    reg        bad = 1'b0;
    wire        valid;
    wire [11:0] count;
    wire [17:0] sum_y;
    wire [5:0]  top, bottom, head;
    wire        head_ok;

    frame_stats dut (
        .clk(clk), .rst(rst), .we(we), .waddr(waddr), .wdata(wdata), .good(good), .bad(bad),
        .valid(valid), .count(count), .sum_y(sum_y), .top(top), .bottom(bottom),
        .head(head), .head_ok(head_ok));

    always #10 clk = ~clk;

    integer errors = 0, tests = 0, valids = 0;
    always @(posedge clk) if (valid) valids = valids + 1;

    task check(input ok, input [8*44-1:0] msg);
        begin
            tests = tests + 1;
            if (!ok) begin errors = errors + 1; $display("FAIL: %0s (count %0d sum %0d top %0d bottom %0d)", msg, count, sum_y, top, bottom); end
        end
    endtask

    reg [5:0] fl [0:59];
    reg [5:0] fr [0:59];

    task clear_frame;
        integer r;
        begin for (r = 0; r < 60; r = r + 1) begin fl[r] = 6'h3F; fr[r] = 6'h3F; end end
    endtask

    // 每個位元組之間隔幾個時脈，像 UART 那樣
    task write_frame(input ok);
        integer r;
        begin
            for (r = 0; r < 60; r = r + 1) begin
                @(negedge clk) begin we = 1'b1; waddr = 2 * r;     wdata = fl[r]; end
                @(negedge clk) we = 1'b0;
                @(negedge clk) begin we = 1'b1; waddr = 2 * r + 1; wdata = fr[r]; end
                @(negedge clk) we = 1'b0;
            end
            repeat (3) @(negedge clk);
            if (ok) begin @(negedge clk) good = 1'b1; @(negedge clk) good = 1'b0; end
            else    begin @(negedge clk) bad  = 1'b1; @(negedge clk) bad  = 1'b0; end
            repeat (2) @(negedge clk);
        end
    endtask

    integer r;
    initial begin
        $dumpfile("tb_frame_stats.vcd");
        $dumpvars(0, tb_frame_stats);
        repeat (3) @(negedge clk);
        rst = 1'b0;

        // 方塊：第 10..49 列，第 15..24 欄
        clear_frame;
        for (r = 10; r < 50; r = r + 1) begin fl[r] = 15; fr[r] = 24; end
        valids = 0;
        write_frame(1'b1);
        check(valids == 1, "one valid pulse per good frame");
        check(count == 400 && sum_y == 10 * (10 + 49) * 40 / 2, "rectangle count and row sum");
        check(top == 10 && bottom == 49, "rectangle top and bottom");
        check(head_ok && head == 10, "rectangle head row 10");

        // 頭上方第 3 列一條雜點：top 算進去，head 不算
        fl[3] = 20; fr[3] = 21;
        write_frame(1'b1);
        check(top == 3 && head_ok && head == 10, "noise row above the head is skipped");

        // 隔一列的兩條雜點也不算連續
        clear_frame;
        fl[5] = 1; fr[5] = 2;
        fl[7] = 1; fr[7] = 2;
        write_frame(1'b1);
        check(!head_ok && head == 0, "no two rows in a row: head_ok low");

        // 邊界：第 0 列整列、第 59 列一格，加上兩列不合法的
        clear_frame;
        fl[0] = 0;  fr[0] = 39;
        fl[59] = 39; fr[59] = 39;
        fl[20] = 30; fr[20] = 10;   // 左 > 右
        fl[21] = 5;  fr[21] = 45;   // 超出 39
        write_frame(1'b1);
        check(count == 41 && sum_y == 59, "edge rows counted, invalid rows skipped");
        check(top == 0 && bottom == 59 && !head_ok, "top row 0, bottom row 59, no head");

        // 壞幀不更新輸出
        clear_frame;
        fl[30] = 1; fr[30] = 2;
        valids = 0;
        write_frame(1'b0);
        check(valids == 0 && count == 41, "bad frame keeps previous stats");

        // 空幀
        clear_frame;
        write_frame(1'b1);
        check(count == 0 && sum_y == 0 && !head_ok, "empty frame has count 0");

        // 壞幀之後的好幀從頭算（不累加壞幀的資料）
        clear_frame;
        fl[30] = 1; fr[30] = 2;
        write_frame(1'b1);
        check(count == 2 && sum_y == 60 && top == 30 && bottom == 30, "frame after bad frame starts fresh");

        if (errors == 0) $display("PASS: %0d checks, 0 errors", tests);
        else             $display("FAIL: %0d checks, %0d errors", tests, errors);
        $finish;
    end

endmodule
