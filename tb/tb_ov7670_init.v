`timescale 1ns/1ps

// Testbench: ov7670_init + sccb_write
// 在 SIOC/SIOD 上放一個 SCCB 監聽器（START、STOP、SIOC 上升緣取樣），把每次寫入解成三個 byte，
// 檢查：寫入順序和暫存器表一樣、ID 都是 0x42、第 9 個位元有放開 SIOD、
// 重置後有等、開機前不寫、lock / unlock 寫 COM8、在設定途中要求的 lock 會等設定完再寫。
module tb_ov7670_init;

    reg  clk = 1'b0, rst = 1'b1;
    reg  lock = 1'b0, unlock = 1'b0;
    wire done, sioc, siod_low;
    wire siod = siod_low ? 1'b0 : 1'bz;
    pullup (siod);

    localparam WAIT = 200;
    ov7670_init #(.WAIT(WAIT), .QUARTER(4)) dut (
        .clk(clk), .rst(rst), .lock(lock), .unlock(unlock),
        .done(done), .sioc(sioc), .siod_low(siod_low));

    always #10 clk = ~clk;

    // ---- SCCB 監聽器 ----
    reg  [26:0] bits;
    integer     nbits = 0, nwrites = 0, bad_ack = 0, bad_len = 0;
    reg  [7:0]  got_id [0:31];
    reg  [7:0]  got_a  [0:31];
    reg  [7:0]  got_d  [0:31];
    time        t_end  [0:31];
    reg         in_frame = 1'b0;

    always @(negedge siod) if (sioc === 1'b1) begin in_frame = 1'b1; nbits = 0; end       // START
    always @(posedge siod) if (sioc === 1'b1 && in_frame) begin                              // STOP
        in_frame = 1'b0;
        if (nbits != 28) bad_len = bad_len + 1;
        got_id[nwrites] = bits[26:19];
        got_a[nwrites]  = bits[17:10];
        got_d[nwrites]  = bits[8:1];
        t_end[nwrites]  = $time;
        if (bits[18] !== 1'b1 || bits[9] !== 1'b1 || bits[0] !== 1'b1) bad_ack = bad_ack + 1;
        nwrites = nwrites + 1;
    end
    // 27 個資料位元之後還有 STOP 前的一次 SIOC 上升（那時 SIOD 低），不算資料
    always @(posedge sioc) if (in_frame) begin
        if (nbits < 27) bits = {bits[25:0], siod === 1'b0 ? 1'b0 : 1'b1};
        nbits = nbits + 1;
    end

    integer errors = 0, tests = 0;
    task check(input ok, input [8*48-1:0] msg);
        begin
            tests = tests + 1;
            if (!ok) begin errors = errors + 1; $display("FAIL: %0s (writes %0d)", msg, nwrites); end
        end
    endtask

    reg [15:0] expect_list [0:8];
    integer k, ok_list, ok_id;
    initial begin
        expect_list[0] = 16'h1280; expect_list[1] = 16'h1100; expect_list[2] = 16'h1200;
        expect_list[3] = 16'h0C00; expect_list[4] = 16'h3E00; expect_list[5] = 16'h3A04;
        expect_list[6] = 16'h40C0; expect_list[7] = 16'h1E00; expect_list[8] = 16'h13E7;
    end

    initial begin
        $dumpfile("tb_ov7670_init.vcd");
        $dumpvars(0, tb_ov7670_init);
        repeat (3) @(negedge clk);
        rst = 1'b0;

        repeat (WAIT - 10) @(negedge clk);
        check(nwrites == 0 && sioc === 1'b1 && siod === 1'b1, "bus idle while waiting after power-up");

        // 設定途中要求 lock：要等設定寫完才執行
        repeat (WAIT + 400) @(negedge clk);
        @(negedge clk) lock = 1'b1;
        @(negedge clk) lock = 1'b0;

        wait (done);
        check(nwrites == 9, "9 register writes at start-up");
        ok_list = 1; ok_id = 1;
        for (k = 0; k < 9; k = k + 1) begin
            if ({got_a[k], got_d[k]} !== expect_list[k]) begin
                ok_list = 0; $display("  write %0d: %h %h", k, got_a[k], got_d[k]);
            end
            if (got_id[k] !== 8'h42) ok_id = 0;
        end
        check(ok_list, "writes follow the register table");
        check(ok_id, "every write goes to ID 0x42");
        check(bad_ack == 0 && bad_len == 0, "27 bits per write, SIOD released on bit 9");
        check(t_end[1] - t_end[0] > WAIT * 20, "waits after the software reset");

        // 等到 lock 寫完（一次寫入約 460 個時脈）
        repeat (700) @(negedge clk);
        check(nwrites == 10 && got_a[9] == 8'h13 && got_d[9] == 8'hE0, "queued lock writes COM8 = E0 after init");

        @(negedge clk) unlock = 1'b1;
        @(negedge clk) unlock = 1'b0;
        repeat (700) @(negedge clk);
        check(nwrites == 11 && got_a[10] == 8'h13 && got_d[10] == 8'hE7, "unlock writes COM8 = E7");

        // 連著要求：後到的算
        @(negedge clk) unlock = 1'b1;
        @(negedge clk) begin unlock = 1'b0; lock = 1'b1; end
        @(negedge clk) lock = 1'b0;
        repeat (1400) @(negedge clk);
        check(nwrites >= 12 && got_d[nwrites - 1] == 8'hE0, "the last request wins");
        check(sioc === 1'b1 && siod === 1'b1, "bus back to idle");

        if (errors == 0) $display("PASS: %0d checks, 0 errors", tests);
        else             $display("FAIL: %0d checks, %0d errors", tests, errors);
        $finish;
    end

    initial begin #2_000_000; $display("FAIL: timeout"); $finish; end

endmodule
