`timescale 1ns/1ps

// Testbench: morse_encode / morse_decode
// 參考表用「. -」字串另外寫一份，和 DUT 的二進位表互相獨立，
// 這樣抄表抄錯才會被抓到。
module tb_morse_codec;

    reg  [7:0] ascii_in;
    wire [5:0] node;
    wire       enc_valid;
    wire [7:0] ascii_out;
    wire       dec_valid;

    reg  [5:0] node_in;
    wire [7:0] sweep_ascii;
    wire       sweep_valid;

    integer tests;
    integer errors;
    integer valid_count;
    integer k;

    morse_encode u_enc   (.ascii(ascii_in), .node(node),    .valid(enc_valid));
    morse_decode u_rt    (.node(node),      .ascii(ascii_out), .valid(dec_valid));
    morse_decode u_sweep (.node(node_in),   .ascii(sweep_ascii), .valid(sweep_valid));

    // "-.-." -> {1,1,0,1,0}：開頭補 1 標示長度，點 = 0，橫 = 1
    function [5:0] ref_node(input [47:0] s);
        integer i;
        reg [5:0] n;
        reg [7:0] b;
        begin
            n = 6'd1;
            for (i = 5; i >= 0; i = i - 1) begin
                b = s[i*8 +: 8];
                if (b == "-")      n = {n[4:0], 1'b1};
                else if (b == ".") n = {n[4:0], 1'b0};
            end
            ref_node = n;
        end
    endfunction

    // 正常案例：編碼對、解碼對、小寫也對
    task check_char(input [7:0] c, input [47:0] s);
        reg [5:0] expected;
        begin
            expected = ref_node(s);

            ascii_in = c; #1;
            tests = tests + 1;
            if (!enc_valid || node !== expected) begin
                errors = errors + 1;
                $display("FAIL enc  '%c': node=%b expected=%b valid=%b", c, node, expected, enc_valid);
            end else if (!dec_valid || ascii_out !== c) begin
                errors = errors + 1;
                $display("FAIL dec  '%c': got '%c' valid=%b", c, ascii_out, dec_valid);
            end

            if (c >= "A" && c <= "Z") begin
                ascii_in = c | 8'h20; #1;
                tests = tests + 1;
                if (!enc_valid || node !== expected) begin
                    errors = errors + 1;
                    $display("FAIL lower '%c': node=%b expected=%b", c | 8'h20, node, expected);
                end
            end
        end
    endtask

    // 邊界案例：不在表內的字元要回報 invalid，node 為 0
    task check_invalid(input [7:0] c);
        begin
            ascii_in = c; #1;
            tests = tests + 1;
            if (enc_valid !== 1'b0 || node !== 6'd0) begin
                errors = errors + 1;
                $display("FAIL invalid 0x%02h: valid=%b node=%b", c, enc_valid, node);
            end
        end
    endtask

    initial begin
        $dumpfile("tb_morse_codec.vcd");
        $dumpvars(0, tb_morse_codec);
        tests = 0; errors = 0; valid_count = 0;
        ascii_in = 8'd0; node_in = 6'd0;

        // 字母
        check_char("A", ".-");    check_char("B", "-...");  check_char("C", "-.-.");
        check_char("D", "-..");   check_char("E", ".");     check_char("F", "..-.");
        check_char("G", "--.");   check_char("H", "....");  check_char("I", "..");
        check_char("J", ".---");  check_char("K", "-.-");   check_char("L", ".-..");
        check_char("M", "--");    check_char("N", "-.");    check_char("O", "---");
        check_char("P", ".--.");  check_char("Q", "--.-");  check_char("R", ".-.");
        check_char("S", "...");   check_char("T", "-");     check_char("U", "..-");
        check_char("V", "...-");  check_char("W", ".--");   check_char("X", "-..-");
        check_char("Y", "-.--");  check_char("Z", "--..");

        // 數字
        check_char("0", "-----"); check_char("1", ".----"); check_char("2", "..---");
        check_char("3", "...--"); check_char("4", "....-"); check_char("5", ".....");
        check_char("6", "-...."); check_char("7", "--..."); check_char("8", "---..");
        check_char("9", "----.");

        // 無效字元：包含剛好在 0-9、A-Z、a-z 範圍旁邊的字元
        check_invalid(8'h00);  check_invalid(" ");  check_invalid("!");
        check_invalid("/");    check_invalid(":");  check_invalid("@");
        check_invalid("[");    check_invalid("`");  check_invalid("{");
        check_invalid(8'hFF);

        // 解碼器掃過全部 64 個節點：有效的剛好 36 個，node 0 和根節點 1 都無效
        for (k = 0; k < 64; k = k + 1) begin
            node_in = k[5:0]; #1;
            if (sweep_valid) valid_count = valid_count + 1;
        end
        tests = tests + 1;
        if (valid_count !== 36) begin
            errors = errors + 1;
            $display("FAIL sweep: %0d valid nodes, expected 36", valid_count);
        end
        node_in = 6'd0; #1;
        tests = tests + 1;
        if (sweep_valid !== 1'b0) begin errors = errors + 1; $display("FAIL node 0 should be invalid"); end
        node_in = 6'd1; #1;
        tests = tests + 1;
        if (sweep_valid !== 1'b0) begin errors = errors + 1; $display("FAIL root node 1 should be invalid"); end

        if (errors == 0) $display("PASS: %0d checks, 0 errors", tests);
        else             $display("FAIL: %0d checks, %0d errors", tests, errors);
        $finish;
    end

endmodule
