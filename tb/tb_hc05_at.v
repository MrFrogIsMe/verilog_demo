`timescale 1ns/1ps

// Testbench: hc05_at_top
// 用另一組 uart_rx / uart_tx 扮演 HC-05：收下板子送的指令、回覆字串。
// 檢查指令內容、OK / ERROR 燈號、七段顯示、忙碌時按鍵、reset。
module tb_hc05_at;

    localparam CPB = 16;                    // 模擬用的短位元時間

    reg        clk = 1'b0;
    reg  [1:0] KEY = 2'b11;
    reg  [9:0] SW  = 10'd0;
    wire [9:0] LEDR;
    wire [7:0] HEX0, HEX1, HEX2, HEX3, HEX4, HEX5;
    wire       to_module;                   // 板子 TX
    wire       from_module;                 // 板子 RX

    hc05_at_top #(.CLKS_PER_BIT(CPB), .DEBOUNCE_CYCLES(4)) dut (
        .MAX10_CLK1_50(clk), .KEY(KEY), .SW(SW), .LEDR(LEDR),
        .HEX0(HEX0), .HEX1(HEX1), .HEX2(HEX2), .HEX3(HEX3), .HEX4(HEX4), .HEX5(HEX5),
        .LINK_RX(from_module), .LINK_TX(to_module));

    always #10 clk = ~clk;

    // ---- 假的 HC-05 ----
    reg        model_rst = 1'b1;
    reg        m_start = 1'b0;
    reg  [7:0] m_data  = 8'd0;
    wire       m_busy, m_valid, m_ferr;
    wire [7:0] m_rx;

    uart_rx #(.CLKS_PER_BIT(CPB)) m_urx (
        .clk(clk), .rst(model_rst), .rx(to_module),
        .data(m_rx), .valid(m_valid), .frame_err(m_ferr));
    uart_tx #(.CLKS_PER_BIT(CPB)) m_utx (
        .clk(clk), .rst(model_rst), .start(m_start), .data(m_data),
        .tx(from_module), .busy(m_busy));

    reg [8*32-1:0] got = 0;                 // 收到的指令，靠右排
    integer        got_n = 0;
    always @(posedge clk) if (m_valid) begin
        got   <= {got[8*31-1:0], m_rx};
        got_n <= got_n + 1;
    end

    // ---- 工具 ----
    integer errors = 0, tests = 0;

    task check(input ok, input [8*44-1:0] msg);
        begin
            tests = tests + 1;
            if (!ok) begin errors = errors + 1; $display("FAIL: %0s", msg); end
        end
    endtask

    task press_send;
        begin
            @(negedge clk) KEY[1] = 1'b0;
            repeat (12) @(posedge clk);
            @(negedge clk) KEY[1] = 1'b1;
            repeat (12) @(posedge clk);
        end
    endtask

    task wait_sent;                         // 等指令整個送完
        begin
            wait (LEDR[0] === 1'b0);
            repeat (CPB * 3) @(posedge clk);
        end
    endtask

    task clear_got;
        begin @(negedge clk) got = 0; got_n = 0; end
    endtask

    task reply_byte(input [7:0] c);
        begin
            @(negedge clk) m_data = c; m_start = 1'b1;
            @(negedge clk) m_start = 1'b0;
            wait (m_busy === 1'b0);
            repeat (4) @(posedge clk);
        end
    endtask

    task reply(input [8*32-1:0] s);         // 送出字串（前面的 0 位元組略過），再補 CR LF
        integer i;
        begin
            for (i = 31; i >= 0; i = i - 1)
                if (s[8*i +: 8] != 8'd0) reply_byte(s[8*i +: 8]);
            reply_byte(8'h0D);
            reply_byte(8'h0A);
            repeat (CPB * 3) @(posedge clk);
        end
    endtask

    // 期望的七段圖形：6 個字元，空白填 0x00
    reg  [47:0] want = 48'd0;
    wire [47:0] want_hex;
    genvar g;
    generate for (g = 0; g < 6; g = g + 1) begin : ref_seg
        seg7_char u (.ascii(want[8*g +: 8]), .hex_n(want_hex[8*g +: 8]));
    end endgenerate

    task check_hex(input [47:0] s, input [8*44-1:0] msg);
        begin
            want = s;
            #1 check({HEX5, HEX4, HEX3, HEX2, HEX1, HEX0} === want_hex, msg);
        end
    endtask

    initial begin
        $dumpfile("tb_hc05_at.vcd");
        $dumpvars(0, tb_hc05_at);

        // reset
        KEY[0] = 1'b0;
        repeat (8) @(posedge clk);
        @(negedge clk) KEY[0] = 1'b1; model_rst = 1'b0;
        repeat (8) @(posedge clk);
        check(to_module === 1'b1,   "reset: TX idles high");
        check(LEDR === 10'd0,       "reset: all LEDs off");
        check_hex(48'd0,            "reset: display blank");

        // SW=0: AT
        press_send; wait_sent;
        check(got_n == 4 && got[31:0] === {"AT", 8'h0D, 8'h0A}, "SW0 sends AT CR LF");
        reply("OK");
        check(LEDR[9] === 1'b1 && LEDR[8] === 1'b0, "OK reply lights LEDR9 only");
        check_hex({32'd0, "OK"},    "OK shown on HEX1..0");

        // SW=1: 查詢 baud
        SW = 10'd1; clear_got; press_send;
        check(LEDR[9] === 1'b0,     "new command clears OK flag");
        check_hex(48'd0,            "new command clears display");
        wait_sent;
        check(got_n == 10 && got[79:0] === {"AT+UART?", 8'h0D, 8'h0A}, "SW1 sends AT+UART?");
        reply("+UART:115200,0,0");
        reply("OK");
        check_hex("115200",         "baud value shown after colon");
        check(LEDR[9] === 1'b1,     "query ends with OK");

        // SW=2: 設 115200，送到一半撥開關、再按一次，都不能影響
        SW = 10'd2; clear_got; press_send;
        SW = 10'd0;
        check(LEDR[0] === 1'b1,     "busy LED on while sending");
        press_send;
        wait_sent;
        repeat (CPB * 12 * 4) @(posedge clk);
        check(got_n == 20 && got[159:0] === {"AT+UART=115200,0,0", 8'h0D, 8'h0A},
              "SW2 command intact, second press ignored");
        reply("ERROR:(1D)");
        check(LEDR[8] === 1'b1 && LEDR[9] === 1'b0, "ERROR lights LEDR8 only");
        check_hex({32'd0, "1D"},    "error code shown");

        // SW=3: 改回 9600
        SW = 10'd3; clear_got; press_send; wait_sent;
        check(got_n == 18 && got[143:0] === {"AT+UART=9600,0,0", 8'h0D, 8'h0A},
              "SW3 sends AT+UART=9600,0,0");

        // 邊界：超過 6 個字只留最後 6 個
        reply("VERSION3");
        check_hex("RSION3",         "long line keeps last six characters");

        // 停止位元錯誤燈號
        force dut.u_rx.rx = 1'b0;
        repeat (CPB * 12) @(posedge clk);
        release dut.u_rx.rx;
        repeat (CPB * 12) @(posedge clk);
        check(LEDR[7] === 1'b1,     "frame error latches LEDR7");

        // 傳送途中 reset
        SW = 10'd2; press_send;
        repeat (CPB * 25) @(posedge clk);
        @(negedge clk) KEY[0] = 1'b0; model_rst = 1'b1;
        repeat (8) @(posedge clk);
        check(to_module === 1'b1 && LEDR === 10'd0, "reset during send stops and clears");
        @(negedge clk) KEY[0] = 1'b1; model_rst = 1'b0;
        repeat (CPB * 12) @(posedge clk);
        SW = 10'd0; clear_got; press_send; wait_sent;
        check(got_n == 4 && got[31:0] === {"AT", 8'h0D, 8'h0A}, "works again after reset");

        if (errors == 0) $display("PASS: %0d checks, 0 errors", tests);
        else             $display("FAIL: %0d checks, %0d errors", tests, errors);
        $finish;
    end

    initial begin
        #2_000_000 $display("FAIL: timeout");
        $finish;
    end

endmodule
