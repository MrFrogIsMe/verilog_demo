`timescale 1ns/1ps

// Testbench: silhouette_top（整合）
// 另一組 uart_tx / uart_rx 扮演 HC-05：用真的 UART 位元送幀、收板子回的 ACK / NAK。
// 畫面逐像素比對，參考值用除法算（和設計用乘法比較邊界的寫法不同）。
//   1. 還沒收到幀：視窗內全是底色
//   2. 好幀：回 0x06，下一張畫面出現剪影（4:3 和 16:9 兩種格寬）
//   3. 壞幀：回 0x15，畫面不變，壞幀數加 1
//   4. 第二個好幀：畫面換成新剪影
module tb_silhouette_top;

    localparam CPB = 8;
    localparam [11:0] BLACK = 12'h000, WINDOW = 12'h123, PERSON = 12'hFFF;

    reg        clk = 1'b0;
    reg  [0:0] KEY = 1'b0;
    reg  [0:0] SW  = 1'b0;
    wire [9:0] LEDR;
    wire [7:0] HEX0, HEX1, HEX2, HEX3, HEX4, HEX5;
    wire [3:0] VGA_R, VGA_G, VGA_B;
    wire       VGA_HS, VGA_VS;
    wire       to_board, from_board;

    silhouette_top #(.CLKS_PER_BIT(CPB)) dut (
        .MAX10_CLK1_50(clk), .KEY(KEY), .SW(SW), .LEDR(LEDR),
        .HEX0(HEX0), .HEX1(HEX1), .HEX2(HEX2), .HEX3(HEX3), .HEX4(HEX4), .HEX5(HEX5),
        .VGA_R(VGA_R), .VGA_G(VGA_G), .VGA_B(VGA_B), .VGA_HS(VGA_HS), .VGA_VS(VGA_VS),
        .LINK_RX(to_board), .LINK_TX(from_board));

    always #10 clk = ~clk;

    // ---- 假的 HC-05 ----
    reg        m_rst = 1'b1;
    reg        m_start = 1'b0;
    reg  [7:0] m_data = 8'd0;
    wire       m_busy, m_valid, m_ferr;
    wire [7:0] m_rx;

    uart_tx #(.CLKS_PER_BIT(CPB)) m_tx (
        .clk(clk), .rst(m_rst), .start(m_start), .data(m_data), .tx(to_board), .busy(m_busy));
    uart_rx #(.CLKS_PER_BIT(CPB)) m_rxu (
        .clk(clk), .rst(m_rst), .rx(from_board), .data(m_rx), .valid(m_valid), .frame_err(m_ferr));

    reg [7:0] last_reply = 8'd0;
    integer   replies = 0;
    always @(posedge clk) if (m_valid) begin last_reply <= m_rx; replies <= replies + 1; end

    task send_byte(input [7:0] b);
        begin
            @(negedge clk) begin m_data = b; m_start = 1'b1; end
            @(negedge clk) m_start = 1'b0;
            @(negedge clk);
            wait (m_busy === 1'b0);
        end
    endtask

    // ---- 參考剪影 ----
    reg [5:0] ref_l [0:59];    // 目前畫面上應該有的
    reg [5:0] ref_r [0:59];
    reg [5:0] nxt_l [0:59];    // 下一幀要送的
    reg [5:0] nxt_r [0:59];

    task set_next(input integer kind);
        integer r;
        begin
            for (r = 0; r < 60; r = r + 1) begin nxt_l[r] = 6'h3F; nxt_r[r] = 6'h3F; end
            if (kind == 1) begin
                for (r = 10; r < 50; r = r + 1) begin nxt_l[r] = 15; nxt_r[r] = 24; end
                nxt_l[0] = 0;   nxt_r[0] = 39;   // 整列
                nxt_l[59] = 39; nxt_r[59] = 39;  // 最右一格
            end else begin
                for (r = 5; r < 55; r = r + 1) begin nxt_l[r] = r % 20; nxt_r[r] = r % 20 + 10; end
            end
        end
    endtask

    task send_frame(input corrupt);
        integer r;
        reg [5:0] x;
        begin
            x = 6'd0;
            send_byte(8'hFE);
            for (r = 0; r < 60; r = r + 1) begin
                send_byte({2'b00, nxt_l[r]}); x = x ^ nxt_l[r];
                send_byte({2'b00, nxt_r[r]}); x = x ^ nxt_r[r];
            end
            send_byte({2'b00, corrupt ? ~x : x});
            repeat (CPB * 12) @(negedge clk);   // 等回覆
        end
    endtask

    task accept_next;
        integer r;
        begin for (r = 0; r < 60; r = r + 1) begin ref_l[r] = nxt_l[r]; ref_r[r] = nxt_r[r]; end end
    endtask

    function [11:0] expect_px(input integer px, input integer py, input nar);
        integer cw, x0, col, row;
        begin
            cw = nar ? 6 : 8;
            x0 = nar ? 200 : 160;
            if (px >= 640 || py >= 480)             expect_px = BLACK;
            else if (px < x0 || px >= x0 + 40 * cw) expect_px = BLACK;
            else begin
                col = (px - x0) / cw;
                row = py / 8;
                if (ref_l[row] <= 39 && ref_r[row] <= 39 && ref_l[row] <= col && col <= ref_r[row])
                    expect_px = PERSON;
                else
                    expect_px = WINDOW;
            end
        end
    endfunction

    // ---- 逐像素比對 ----
    reg     cmp_en = 1'b0;
    integer mism = 0, lit = 0;
    wire [11:0] rgb = {VGA_R, VGA_G, VGA_B};
    always @(negedge clk) if (cmp_en && dut.u_sync.pix_tick) begin
        if (rgb !== expect_px(dut.u_sync.x, dut.u_sync.y, SW[0])) mism = mism + 1;
        if (rgb === PERSON) lit = lit + 1;
    end

    // 比對下一張完整畫面（frame_tick 同時也是換緩衝的時間點）
    task compare_frame;
        begin
            @(posedge dut.u_sync.frame_tick);
            @(negedge clk) begin mism = 0; lit = 0; cmp_en = 1'b1; end
            @(posedge dut.u_sync.frame_tick);
            @(negedge clk) cmp_en = 1'b0;
        end
    endtask

    integer errors = 0, tests = 0;
    task check(input ok, input [8*44-1:0] msg);
        begin
            tests = tests + 1;
            if (!ok) begin errors = errors + 1; $display("FAIL: %0s (mism %0d lit %0d)", msg, mism, lit); end
        end
    endtask

    integer r;
    initial begin
        for (r = 0; r < 60; r = r + 1) begin ref_l[r] = 6'h3F; ref_r[r] = 6'h3F; end
        repeat (6) @(posedge clk);
        @(negedge clk) begin KEY[0] = 1'b1; m_rst = 1'b0; end

        compare_frame;
        check(mism == 0 && lit == 0, "no silhouette before the first frame");

        set_next(1);
        send_frame(1'b0);
        check(replies == 1 && last_reply == 8'h06, "good frame answered with 0x06");
        check(dut.good_count == 16'd1 && LEDR[9], "good frame counted, LEDR9 on");
        accept_next;
        compare_frame;
        check(mism == 0, "silhouette drawn with 8x8 cells");
        check(lit == (40 * 10 + 40 + 1) * 64, "lit pixel count, 8x8 cells");

        @(negedge clk) SW[0] = 1'b1;
        compare_frame;
        check(mism == 0, "silhouette drawn with 6x8 cells");

        set_next(2);
        send_frame(1'b1);
        check(replies == 2 && last_reply == 8'h15, "bad frame answered with 0x15");
        check(dut.bad_count == 8'd1, "bad frame counted");
        compare_frame;
        check(mism == 0, "bad frame leaves the picture alone");

        send_frame(1'b0);
        check(replies == 3 && last_reply == 8'h06, "second good frame answered");
        accept_next;
        compare_frame;
        check(mism == 0 && lit > 0, "second frame replaces the picture");

        check(LEDR[8] == 1'b0, "no UART framing error seen");

        if (errors == 0) $display("PASS: %0d checks, 0 errors", tests);
        else             $display("FAIL: %0d checks, %0d errors", tests, errors);
        $finish;
    end

endmodule
