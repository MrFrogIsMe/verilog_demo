`timescale 1ns/1ps

// Testbench: morse_link_top
//   A、B：兩塊板子，TX / RX 交叉接線（就是跳線版）。
//   C   ：一塊板子接「手機」（tb 直接送 UART 位元組，就是藍牙版）。
//   u_mon：接在 C 的 TX 上，收 C 傳給手機的位元組。
// 使用者在板子上用 KEY 打摩斯，另一塊板子 / 手機要收到；手機傳字進來要顯示。
module tb_morse_link;

    localparam DEB = 3, TMO = 30, ERR = 10, CLKS = 16;

    reg clk = 1'b0;
    reg [1:0] key_a = 2'b11, key_b = 2'b11, key_c = 2'b11;
    reg [9:0] sw_a = 10'b1, sw_b = 10'b1, sw_c = 10'b1;   // SW0 = reset
    reg phone = 1'b1;                                     // 手機 -> C 的 UART 線（閒置 = 1）

    wire a_tx, b_tx, c_tx;
    wire [9:0] ledr_a, ledr_b, ledr_c;
    wire [7:0] a_hex1, b_hex1, c_hex1;

    morse_link_top #(.DEBOUNCE_CYCLES(DEB), .TIMEOUT_CYCLES(TMO), .ERROR_CYCLES(ERR), .CLKS_PER_BIT(CLKS)) dutA (
        .MAX10_CLK1_50(clk), .KEY(key_a), .SW(sw_a), .LEDR(ledr_a),
        .HEX0(), .HEX1(a_hex1), .HEX2(), .HEX3(), .HEX4(), .HEX5(),
        .LINK_RX(b_tx), .LINK_TX(a_tx));

    morse_link_top #(.DEBOUNCE_CYCLES(DEB), .TIMEOUT_CYCLES(TMO), .ERROR_CYCLES(ERR), .CLKS_PER_BIT(CLKS)) dutB (
        .MAX10_CLK1_50(clk), .KEY(key_b), .SW(sw_b), .LEDR(ledr_b),
        .HEX0(), .HEX1(b_hex1), .HEX2(), .HEX3(), .HEX4(), .HEX5(),
        .LINK_RX(a_tx), .LINK_TX(b_tx));

    morse_link_top #(.DEBOUNCE_CYCLES(DEB), .TIMEOUT_CYCLES(TMO), .ERROR_CYCLES(ERR), .CLKS_PER_BIT(CLKS)) dutC (
        .MAX10_CLK1_50(clk), .KEY(key_c), .SW(sw_c), .LEDR(ledr_c),
        .HEX0(), .HEX1(c_hex1), .HEX2(), .HEX3(), .HEX4(), .HEX5(),
        .LINK_RX(phone), .LINK_TX(c_tx));

    reg        mon_rst = 1'b1;
    wire [7:0] mon_data;
    wire       mon_valid;
    uart_rx #(.CLKS_PER_BIT(CLKS)) u_mon (
        .clk(clk), .rst(mon_rst), .rx(c_tx), .data(mon_data), .valid(mon_valid), .frame_err());

    integer mon_cnt = 0;
    reg [7:0] mon_last = 8'd0;
    always @(posedge clk) if (mon_valid) begin mon_cnt <= mon_cnt + 1; mon_last <= mon_data; end

    always #10 clk = ~clk;

    integer tests = 0, errors = 0;
    reg led_before;

    task check(input ok, input [8*40-1:0] msg);
        begin
            tests = tests + 1;
            if (!ok) begin errors = errors + 1; $display("FAIL: %0s (t=%0t)", msg, $time); end
        end
    endtask

    task do_reset;
        begin
            sw_a[0] = 1'b1; sw_b[0] = 1'b1; sw_c[0] = 1'b1; mon_rst = 1'b1;
            repeat (8) @(posedge clk);
            sw_a[0] = 1'b0; sw_b[0] = 1'b0; sw_c[0] = 1'b0; mon_rst = 1'b0;
            repeat (6) @(posedge clk);
        end
    endtask

    // who: 0 = A, 1 = B, 2 = C。KEY[0] = 點，KEY[1] = 橫
    task press(input integer who, input is_dash);
        begin
            case (who)
                0: if (is_dash) key_a[1] = 1'b0; else key_a[0] = 1'b0;
                1: if (is_dash) key_b[1] = 1'b0; else key_b[0] = 1'b0;
                default: if (is_dash) key_c[1] = 1'b0; else key_c[0] = 1'b0;
            endcase
            repeat (DEB + 4) @(posedge clk);
            case (who)
                0: key_a = 2'b11;
                1: key_b = 2'b11;
                default: key_c = 2'b11;
            endcase
            repeat (DEB + 4) @(posedge clk);
        end
    endtask

    task send(input integer who, input [47:0] s);
        integer i;
        reg [7:0] c;
        begin
            for (i = 5; i >= 0; i = i - 1) begin
                c = s[i*8 +: 8];
                if (c == "-")      press(who, 1'b1);
                else if (c == ".") press(who, 1'b0);
            end
        end
    endtask

    // 打完一個字母，等它逾時確定，再等 UART 傳完
    task letter(input integer who, input [47:0] s);
        begin
            send(who, s);
            repeat (TMO + 12) @(posedge clk);
            repeat (CLKS * 14) @(posedge clk);
        end
    endtask

    // 「手機」送一個 UART 位元組（8N1）
    task phone_bit(input v);
        begin
            @(negedge clk) phone = v;
            repeat (CLKS - 1) @(negedge clk);
        end
    endtask

    task phone_byte(input [7:0] b);
        integer i;
        begin
            phone_bit(1'b0);
            for (i = 0; i < 8; i = i + 1) phone_bit(b[i]);
            phone_bit(1'b1);
        end
    endtask

    initial begin
        $dumpfile("tb_morse_link.vcd");
        $dumpvars(0, tb_morse_link);

        do_reset;

        // ---- 跳線版：A 打、B 收 ----
        letter(0, ".");
        check(dutA.u_tx_buf.chars[7:0] === "E", "A: typed E kept locally");
        check(dutB.u_rx_buf.chars[7:0] === "E", "B: received E from A");
        check(dutA.u_rx_buf.chars === 40'd0,    "A: nothing received yet");

        letter(0, "..."); letter(0, "---"); letter(0, "...");
        check(dutB.u_rx_buf.chars[31:0] === "ESOS", "B: received SOS from A");
        check(b_hex1 === 8'h92, "B: HEX1 shows S");

        // ---- 反方向：B 打、A 收（雙向）----
        letter(1, "-");
        check(dutA.u_rx_buf.chars[7:0] === "T", "A: received T from B");
        check(dutB.u_tx_buf.chars[7:0] === "T", "B: typed T kept locally");

        // SW1 切換：改看自己打的字
        sw_b[1] = 1'b1; #1;
        check(b_hex1 === 8'h87, "B: SW1=1 HEX1 shows own T");
        sw_b[1] = 1'b0; #1;
        check(b_hex1 === 8'h92, "B: SW1=0 HEX1 shows received S");

        // 收到資料 LEDR[8] 要翻轉
        led_before = ledr_b[8];
        letter(0, ".");
        check(ledr_b[8] !== led_before, "B: LEDR[8] toggles on receive");

        // ---- 藍牙版：手機傳字進 C ----
        phone_byte("h"); phone_byte("i"); phone_byte(8'h0D); phone_byte(8'h0A);
        repeat (CLKS * 4) @(posedge clk);
        check(dutC.u_rx_buf.chars === "HI", "C: hi+CR+LF -> HI (CR/LF ignored)");
        check(c_hex1 === 8'hCF, "C: HEX1 shows I");

        phone_byte("a"); phone_byte(" "); phone_byte("b");
        repeat (CLKS * 4) @(posedge clk);
        check(dutC.u_rx_buf.chars === "HIA B", "C: space kept between words");

        // ---- 藍牙版：C 打字傳給手機 ----
        letter(2, ".");
        check(mon_cnt == 1 && mon_last === "E", "C: typed E sent to phone");

        if (errors == 0) $display("PASS: %0d checks, 0 errors", tests);
        else             $display("FAIL: %0d checks, %0d errors", tests, errors);
        $finish;
    end

endmodule
