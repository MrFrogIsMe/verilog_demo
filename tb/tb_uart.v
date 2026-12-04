`timescale 1ns/1ps

// Testbench: uart_tx / uart_rx（8N1）
// CLKS_PER_BIT 縮成 16 讓模擬快。涵蓋：
//   tx 的實際線上波形（起始位元、LSB 先、停止位元、busy）、回送、
//   rx 的毛刺過濾、停止位元錯誤、位元組之間沒有空隙的連續接收。
module tb_uart;

    localparam CLKS = 16;

    reg  clk = 1'b0, rst = 1'b1;
    reg  start = 1'b0;
    reg  [7:0] tx_data = 8'd0;
    wire line, busy;

    reg  sel_bb = 1'b0;                     // 1 = rx 改接手動驅動的 bb
    reg  bb = 1'b1;
    wire rx_line = sel_bb ? bb : line;

    wire [7:0] rx_data;
    wire       rx_valid, rx_ferr;

    uart_tx #(.CLKS_PER_BIT(CLKS)) u_tx (
        .clk(clk), .rst(rst), .start(start), .data(tx_data), .tx(line), .busy(busy));
    uart_rx #(.CLKS_PER_BIT(CLKS)) u_rx (
        .clk(clk), .rst(rst), .rx(rx_line), .data(rx_data), .valid(rx_valid), .frame_err(rx_ferr));

    always #10 clk = ~clk;

    integer tests = 0, errors = 0;
    integer got_cnt = 0, ferr_cnt = 0;
    reg [7:0] got_data = 8'd0;

    always @(posedge clk) begin
        if (rx_valid) begin got_cnt <= got_cnt + 1; got_data <= rx_data; end
        if (rx_ferr)  ferr_cnt <= ferr_cnt + 1;
    end

    task check(input ok, input [8*36-1:0] msg);
        begin
            tests = tests + 1;
            if (!ok) begin errors = errors + 1; $display("FAIL: %0s (t=%0t)", msg, $time); end
        end
    endtask

    task send_byte(input [7:0] b);
        begin
            @(negedge clk) begin tx_data = b; start = 1'b1; end
            @(negedge clk) start = 1'b0;
        end
    endtask

    // 看著 tx 線：起始位元 0、8 個資料位元 LSB 先、停止位元 1
    task observe_frame(input [7:0] expected);
        integer i;
        reg ok;
        begin
            ok = 1'b1;
            @(negedge line);
            repeat (3) @(posedge clk);
            if (busy !== 1'b1) ok = 1'b0;
            repeat (CLKS/2 - 3) @(posedge clk);
            if (line !== 1'b0) ok = 1'b0;                       // 起始位元中點
            for (i = 0; i < 8; i = i + 1) begin
                repeat (CLKS) @(posedge clk);
                if (line !== expected[i]) ok = 1'b0;            // 第 i 個資料位元中點
            end
            repeat (CLKS) @(posedge clk);
            if (line !== 1'b1) ok = 1'b0;                       // 停止位元中點
            check(ok, "tx frame: start / data LSB-first / stop");
        end
    endtask

    task loop_byte(input [7:0] b);
        integer before;
        begin
            before = got_cnt;
            send_byte(b);
            repeat (CLKS * 12) @(posedge clk);
            check(got_cnt == before + 1 && got_data === b, "loopback byte received");
            check(busy === 1'b0, "busy low after frame");
        end
    endtask

    // 手動驅動 rx：每個位元持續 CLKS 個時脈
    task bb_bit(input v);
        begin
            @(negedge clk) bb = v;
            repeat (CLKS - 1) @(negedge clk);
        end
    endtask

    task bb_byte(input [7:0] b, input stop_level);
        integer i;
        begin
            bb_bit(1'b0);
            for (i = 0; i < 8; i = i + 1) bb_bit(b[i]);
            bb_bit(stop_level);
        end
    endtask

    integer before;

    initial begin
        $dumpfile("tb_uart.vcd");
        $dumpvars(0, tb_uart);

        repeat (4) @(posedge clk);
        @(negedge clk) rst = 1'b0;
        repeat (4) @(posedge clk);

        check(line === 1'b1 && busy === 1'b0, "idle: line high, not busy");
        check(got_cnt == 0 && ferr_cnt == 0,  "idle: nothing received");

        // ---- tx 波形（同時 rx 在回送路徑上收）----
        fork
            send_byte(8'h55);
            observe_frame(8'h55);
        join
        repeat (CLKS * 4) @(posedge clk);
        check(got_cnt == 1 && got_data === 8'h55, "0x55 received via loopback");

        fork
            send_byte(8'hA5);
            observe_frame(8'hA5);
        join
        repeat (CLKS * 4) @(posedge clk);
        check(got_cnt == 2 && got_data === 8'hA5, "0xA5 received via loopback");

        // ---- 邊界資料值 ----
        loop_byte(8'h00);
        loop_byte(8'hFF);
        loop_byte("A");
        loop_byte(8'h80);
        loop_byte(8'h01);

        // ---- rx 改用手動驅動 ----
        @(negedge clk) sel_bb = 1'b1;
        repeat (4) @(posedge clk);

        before = got_cnt;
        bb_byte(8'h3C, 1'b1);
        repeat (2) @(posedge clk);
        check(got_cnt == before + 1 && got_data === 8'h3C, "bit-banged byte 0x3C");

        // 毛刺：低電位只有 1/4 個位元寬，不能當起始位元
        before = got_cnt;
        @(negedge clk) bb = 1'b0;
        repeat (CLKS/4) @(negedge clk);
        bb = 1'b1;
        repeat (CLKS * 12) @(posedge clk);          // 一個完整 frame 的長度，錯收的話這時已經出現
        check(got_cnt == before && ferr_cnt == 0, "glitch rejected");

        // 停止位元錯誤：回報 frame_err，不能當成有效資料
        before = got_cnt;
        bb_byte(8'h77, 1'b0);
        @(negedge clk) bb = 1'b1;
        repeat (CLKS * 3) @(posedge clk);
        check(got_cnt == before,  "bad stop bit: no data");
        check(ferr_cnt == 1,      "bad stop bit: frame_err raised");

        // 出錯之後還能正常接收
        before = got_cnt;
        bb_byte(8'h5A, 1'b1);
        repeat (2) @(posedge clk);
        check(got_cnt == before + 1 && got_data === 8'h5A, "recovers after frame error");

        // 兩個位元組中間沒有空隙（停止位元後立刻接起始位元）
        before = got_cnt;
        bb_byte(8'h12, 1'b1);
        bb_byte(8'h34, 1'b1);
        repeat (2) @(posedge clk);
        check(got_cnt == before + 2 && got_data === 8'h34, "back-to-back bytes");

        if (errors == 0) $display("PASS: %0d checks, 0 errors", tests);
        else             $display("FAIL: %0d checks, %0d errors", tests, errors);
        $finish;
    end

endmodule
