`timescale 1ns/1ps

// Testbench: frame_rx
// 直接餵 data/valid（不經過 UART），檢查寫入內容、好幀與壞幀判斷、重新同步、reset。
module tb_frame_rx;

    reg        clk = 1'b0;
    reg        rst = 1'b1;
    reg  [7:0] data = 8'd0;
    reg        valid = 1'b0;
    wire       we, good, bad;
    wire [6:0] waddr;
    wire [5:0] wdata;

    frame_rx dut (
        .clk(clk), .rst(rst), .data(data), .valid(valid),
        .we(we), .waddr(waddr), .wdata(wdata), .good(good), .bad(bad));

    always #10 clk = ~clk;

    // 監看輸出
    reg [5:0] seen [0:119];
    integer writes = 0, goods = 0, bads = 0, bad_addr = 0;
    always @(posedge clk) begin
        if (we) begin
            if (waddr > 7'd119) bad_addr = bad_addr + 1;
            else seen[waddr] = wdata;
            writes = writes + 1;
        end
        if (good) goods = goods + 1;
        if (bad)  bads  = bads + 1;
    end

    integer errors = 0, tests = 0;
    task check(input ok, input [8*44-1:0] msg);
        begin
            tests = tests + 1;
            if (!ok) begin errors = errors + 1; $display("FAIL: %0s", msg); end
        end
    endtask

    task clear_counts;
        begin writes = 0; goods = 0; bads = 0; bad_addr = 0; end
    endtask

    task put(input [7:0] b);
        begin
            @(negedge clk) data = b; valid = 1'b1;
            @(negedge clk) valid = 1'b0;
            repeat (3) @(negedge clk);
        end
    endtask

    // 一幀：開頭、120 個 (i * k) % 40、檢查碼（可故意弄錯）
    task send_frame(input integer k, input corrupt_check);
        integer i;
        reg [5:0] x;
        begin
            x = 6'd0;
            put(8'hFE);
            for (i = 0; i < 120; i = i + 1) begin
                put((i * k) % 40);
                x = x ^ ((i * k) % 40);
            end
            put(corrupt_check ? {2'b00, x ^ 6'd1} : {2'b00, x});
        end
    endtask

    function frame_matches(input integer k);
        integer i;
        begin
            frame_matches = 1'b1;
            for (i = 0; i < 120; i = i + 1)
                if (seen[i] !== (i * k) % 40) frame_matches = 1'b0;
        end
    endfunction

    integer i;
    initial begin
        $dumpfile("tb_frame_rx.vcd");
        $dumpvars(0, tb_frame_rx);
        repeat (4) @(negedge clk);
        rst = 1'b0;

        // 開頭前的雜訊不理
        clear_counts;
        put(8'h12); put(8'h3F); put(8'h06);
        check(writes == 0 && goods == 0 && bads == 0, "bytes before START are ignored");

        // 正常一幀
        clear_counts;
        send_frame(7, 1'b0);
        check(writes == 120 && bad_addr == 0, "good frame writes 120 entries");
        check(frame_matches(7),                "good frame data lands at right addresses");
        check(goods == 1 && bads == 0,         "good frame reports good once");

        // 檢查碼錯
        clear_counts;
        send_frame(3, 1'b1);
        check(goods == 0 && bads == 1,         "bad checksum reports bad");

        // 資料超出範圍：回 idle，之後到下一個開頭前都不寫
        clear_counts;
        put(8'hFE); put(8'h05); put(8'h41);
        put(8'h05); put(8'h05);
        check(bads == 1 && goods == 0 && writes == 1, "byte >= 0x40 aborts the frame");
        send_frame(11, 1'b0);
        check(goods == 1 && frame_matches(11), "next frame after abort is fine");

        // 收到一半又看到開頭：壞幀，從頭收
        clear_counts;
        put(8'hFE);
        for (i = 0; i < 50; i = i + 1) put(8'h01);
        send_frame(13, 1'b0);
        check(bads == 1 && goods == 1,         "START mid-frame resyncs");
        check(frame_matches(13),               "resynced frame data correct");

        // 檢查碼位置收到開頭也算重新同步
        clear_counts;
        put(8'hFE);
        for (i = 0; i < 120; i = i + 1) put(8'h02);
        send_frame(17, 1'b0);
        check(bads == 1 && goods == 1,         "START at checksum slot resyncs");

        // 邊界：全部空列（0x3F），檢查碼為 0
        clear_counts;
        put(8'hFE);
        for (i = 0; i < 120; i = i + 1) put(8'h3F);
        put(8'h00);
        check(goods == 1,                      "all-empty frame is good");

        // 收到一半 reset：不會報好幀
        clear_counts;
        put(8'hFE);
        for (i = 0; i < 60; i = i + 1) put(8'h01);
        @(negedge clk) rst = 1'b1;
        @(negedge clk) rst = 1'b0;
        for (i = 0; i < 61; i = i + 1) put(8'h01);
        check(goods == 0 && bads == 0,         "reset drops a half frame silently");

        if (errors == 0) $display("PASS: %0d checks, 0 errors", tests);
        else             $display("FAIL: %0d checks, %0d errors", tests, errors);
        $finish;
    end

endmodule
