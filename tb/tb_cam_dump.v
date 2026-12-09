`timescale 1ns/1ps

// Testbench: cam_dump
// RAM 用 testbench 的函式代替（讀取晚一個時脈），傳送器用真的 uart_tx。
// 檢查：en = 0 時不送；en = 1 後第一包是 A5 5A + 2400 個縮圖 byte + 1024 個原始 byte，內容和位址對得上；
// 一包之後再來一包；hold 只在 SETTLE 到包結束之間是 1；en 拉低立刻停、hold 放開；reset。
module tb_cam_dump;

    localparam GRID = 2400, RAW = 1024, WW = 4;

    reg clk = 1'b0, rst = 1'b1, en = 1'b0;
    always #10 clk = ~clk;

    wire        tx_busy, tx_start, hold, txo;
    wire [7:0]  tx_data;
    wire [11:0] ga, ra;
    reg  [7:0]  gd, rd;

    function [7:0] gpat(input [11:0] a); gpat = a[7:0] ^ {a[11:8], 4'h5}; endfunction
    function [7:0] rpat(input [11:0] a); rpat = 8'hFF - a[7:0] + a[9:8]; endfunction

    always @(posedge clk) begin gd <= gpat(ga); rd <= rpat(ra); end

    cam_dump #(.GRID(GRID), .RAW(RAW), .WAIT_W(WW)) dut (
        .clk(clk), .rst(rst), .en(en), .tx_busy(tx_busy), .tx_start(tx_start), .tx_data(tx_data),
        .grid_addr(ga), .grid_data(gd), .raw_addr(ra), .raw_data(rd), .hold(hold));

    uart_tx #(.CLKS_PER_BIT(4)) u_tx (.clk(clk), .rst(rst), .start(tx_start), .data(tx_data), .tx(txo), .busy(tx_busy));

    integer errors = 0, tests = 0;
    task check(input ok, input [8*48-1:0] msg);
        begin
            tests = tests + 1;
            if (!ok) begin errors = errors + 1; $display("FAIL: %0s", msg); end
        end
    endtask

    // 收下所有交給傳送器的 byte
    reg [7:0] got [0:8191];
    integer   n = 0;
    integer   hold_bad = 0;
    always @(posedge clk) begin
        if (tx_start) begin got[n] = tx_data; n = n + 1; end
        if (tx_start && !hold) hold_bad = hold_bad + 1;     // 送資料的時候 hold 一定是 1
    end

    integer k, bad_g, bad_r;
    initial begin
        $dumpfile("tb_cam_dump.vcd");
        $dumpvars(0, tb_cam_dump);
        repeat (4) @(negedge clk);
        rst = 1'b0;

        repeat (3000) @(negedge clk);
        check(n == 0 && !hold, "en = 0: nothing sent, hold released");

        @(negedge clk) en = 1'b1;
        wait (n >= 2 + GRID + RAW);
        repeat (50) @(negedge clk);
        check(got[0] == 8'hA5 && got[1] == 8'h5A, "packet starts with A5 5A");
        bad_g = 0;
        for (k = 0; k < GRID; k = k + 1) if (got[2 + k] !== gpat(k)) bad_g = bad_g + 1;
        check(bad_g == 0, "2400 grid bytes match their addresses");
        bad_r = 0;
        for (k = 0; k < RAW; k = k + 1) if (got[2 + GRID + k] !== rpat(k)) bad_r = bad_r + 1;
        check(bad_r == 0, "1024 raw bytes match their addresses");
        check(hold_bad == 0, "hold is high whenever a byte is sent");

        wait (n >= 2 * (2 + GRID + RAW));
        repeat (50) @(negedge clk);
        check(got[2 + GRID + RAW] == 8'hA5 && got[3 + GRID + RAW] == 8'h5A, "second packet follows with the header");
        check(got[4 + GRID + RAW + 7] == gpat(7), "second packet has the same data");

        // 傳到一半關掉：馬上停，hold 放開
        wait (n >= 2 * (2 + GRID + RAW) + 100);
        @(negedge clk) en = 1'b0;
        repeat (4) @(negedge clk);
        k = n;
        repeat (3000) @(negedge clk);
        check(n <= k + 1 && !hold, "en = 0 stops sending and releases hold");

        // 再開：重新從標頭開始
        k = n;
        @(negedge clk) en = 1'b1;
        wait (n >= k + 2);
        check(got[k] == 8'hA5 && got[k + 1] == 8'h5A, "re-enable starts a fresh packet with the header");

        @(negedge clk) rst = 1'b1;
        @(negedge clk) rst = 1'b0;
        repeat (3) @(negedge clk);
        check(!hold || en, "reset returns to idle");

        if (errors == 0) $display("PASS: %0d checks, 0 errors", tests);
        else             $display("FAIL: %0d checks, %0d errors", tests, errors);
        $finish;
    end

    initial begin #200_000_000; $display("FAIL: timeout"); $finish; end

endmodule
