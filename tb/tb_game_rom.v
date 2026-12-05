`timescale 1ns/1ps

// Testbench: game_rom 與 bg_rom（由 tools/make_sprites.py 產生）
// 抽查幾列，和 assets/ 的文字圖、palette.txt 對照（每格 4 bit 顏色編號，. = 0、K = 1、W = 2、S = 3、R = 6、G = 8、Y = 12）；
// 超出範圍、不認得的字元要讀到 0；bg_rom 晚一個時脈出來。
module tb_game_rom;

    reg  [3:0]  pal = 4'd0;
    reg         skin = 1'b0;
    reg  [1:0]  pose = 2'd0;
    reg  [4:0]  prow = 5'd0, orow_a = 5'd0, orow_b = 5'd0;
    reg         ota = 1'b0, otb = 1'b1;
    reg  [7:0]  ch = "0";
    reg  [2:0]  frow = 3'd0;
    wire [11:0] rgb;
    wire [95:0] pbits;
    wire [39:0] obits_a, obits_b;
    wire [4:0]  fbits;

    game_rom dut (
        .pal_idx(pal), .pal_rgb(rgb),
        .player_skin(skin), .player_pose(pose), .player_row(prow), .player_bits(pbits),
        .obst_type_a(ota), .obst_row_a(orow_a), .obst_bits_a(obits_a),
        .obst_type_b(otb), .obst_row_b(orow_b), .obst_bits_b(obits_b),
        .font_char(ch), .font_row(frow), .font_bits(fbits));

    reg         clk = 1'b0;
    reg  [12:0] addr = 13'd0;
    reg  [1:0]  sel = 2'd0;
    wire [3:0]  bidx;
    bg_rom u_bg (.clk(clk), .addr(addr), .sel(sel), .idx(bidx));

    integer errors = 0, tests = 0;
    task check(input ok, input [8*44-1:0] msg);
        begin
            tests = tests + 1;
            if (!ok) begin errors = errors + 1; $display("FAIL: %0s", msg); end
        end
    endtask

    task bg_read(input integer row, input integer col);
        begin
            addr = row * 40 + col / 4; sel = col % 4;
            #1 clk = 1'b1; #1 clk = 1'b0; #1;
        end
    endtask

    initial begin
        pal = 4'd0; #1 check(rgb == 12'hEEF, "palette 0 sky_top");
        pal = 4'd6; #1 check(rgb == 12'hE66, "palette 6 red");
        // snowman_stand 第 0 列 "..........KWWK.........."
        pose = 0; prow = 0;  #1 check(pbits == 96'h000000000012210000000000, "stand row 0 (pom pom)");
        // snowman_run_b 第 23 列 "..S.S...KKKKKKKK........"
        pose = 2; prow = 23; #1 check(pbits == 96'h003030001111111100000000, "run B row 23 (snow puff)");
        // snowman_hit 第 6 列 "......KWWWWWKWWKWK......"（撞到時眼睛維持黑色）
        pose = 3; prow = 6;  #1 check(pbits == 96'h000000122222122121000000, "hit row 6 (eyes stay dark)");
        pose = 0; prow = 24; #1 check(pbits == 96'd0, "row past the bottom is 0");
        // doggy_stand 第 0 列 "...........KKRKK........"（SW0 換角色）
        skin = 1; prow = 0; #1 check(pbits == 96'h000000000001161100000000, "doggy stand row 0");
        skin = 0;
        // 樹第 0 列 "....YY...."、禮物第 17 列 "KKKKKKKKKK"
        orow_a = 0; orow_b = 17; #1 check(obits_a == 40'h0000cc0000 && obits_b == 40'h1111111111, "tree row 0, gift row 17");
        ch = "0"; frow = 0; #1 check(fbits == 5'b01110, "font 0 row 0");
        ch = "Z"; frow = 0; #1 check(fbits == 5'd0,     "unknown char is blank");
        // 背景：第 0 列是天空（.），第 110 列是雪地（W）
        bg_read(0, 5);    check(bidx == 4'd0, "background row 0 is sky");
        bg_read(110, 77); check(bidx == 4'd2, "background row 110 is snow");

        if (errors == 0) $display("PASS: %0d checks, 0 errors", tests);
        else             $display("FAIL: %0d checks, %0d errors", tests, errors);
        $finish;
    end

endmodule
