`timescale 1ns/1ps

// Testbench: dino_game（遊戲狀態，不含畫面）
// tick 用幾個時脈一次代替 60 Hz，跑得快。兩個實體：
//   g0：CACTI = 0（沒有障礙物），測跳躍物理、分數、加速、restart
//   g1：CACTI = 1，測障礙物移動、兩種障礙物、碰撞、跳過障礙物、結束後重來
module tb_dino_game;

    reg clk = 1'b0;
    reg rst = 1'b1;
    reg tick = 1'b0;
    reg jump0 = 1'b0;
    reg jump1 = 1'b0;
    reg rs0 = 1'b0;
    reg rs1 = 1'b0;

    always #10 clk = ~clk;

    wire [1:0]  st0, st1;
    wire [7:0]  h0, h1;
    wire [1:0]  pose0, pose1;
    wire signed [10:0] c0a, c0b, c1a, c1b;
    wire        on0a, on0b, on1a, on1b, t0a, t0b, t1a, t1b;
    wire [19:0] sc0, sc1, hi0, hi1;
    wire [3:0]  sp0, sp1;
    wire [9:0]  scr0, scr1;

    dino_game #(.CACTI(0)) g0 (
        .clk(clk), .rst(rst), .tick(tick), .jump(jump0), .restart(rs0),
        .state(st0), .dino_h(h0), .pose(pose0),
        .cact_x_a(c0a), .cact_on_a(on0a), .cact_type_a(t0a),
        .cact_x_b(c0b), .cact_on_b(on0b), .cact_type_b(t0b),
        .score(sc0), .hi_score(hi0), .speed(sp0), .scroll(scr0));

    dino_game #(.CACTI(1)) g1 (
        .clk(clk), .rst(rst), .tick(tick), .jump(jump1), .restart(rs1),
        .state(st1), .dino_h(h1), .pose(pose1),
        .cact_x_a(c1a), .cact_on_a(on1a), .cact_type_a(t1a),
        .cact_x_b(c1b), .cact_on_b(on1b), .cact_type_b(t1b),
        .score(sc1), .hi_score(hi1), .speed(sp1), .scroll(scr1));

    localparam READY = 2'd0, RUN = 2'd1, OVER = 2'd2;

    integer errors = 0, tests = 0;
    task check(input ok, input [8*44-1:0] msg);
        begin
            tests = tests + 1;
            if (!ok) begin errors = errors + 1; $display("FAIL: %0s", msg); end
        end
    endtask

    task do_tick;
        begin
            @(negedge clk) tick = 1'b1;
            @(negedge clk) tick = 1'b0;
            @(negedge clk);
        end
    endtask

    task ticks(input integer n);
        integer i;
        begin for (i = 0; i < n; i = i + 1) do_tick; end
    endtask

    // 一個時脈的 jump，和 jump_detect 的輸出一樣
    task press;  begin @(negedge clk) jump0 = 1'b1; @(negedge clk) jump0 = 1'b0; end endtask
    task press1; begin @(negedge clk) jump1 = 1'b1; @(negedge clk) jump1 = 1'b0; end endtask
    task restart0; begin @(negedge clk) rs0 = 1'b1; @(negedge clk) rs0 = 1'b0; end endtask

    // 記錄 g1 生出過哪幾種障礙物（剛出現在右緣那一刻）
    reg seen_tree = 1'b0, seen_gift = 1'b0;
    always @(posedge clk) begin
        if (on1a && c1a == 11'sd640) begin if (t1a) seen_gift <= 1'b1; else seen_tree <= 1'b1; end
        if (on1b && c1b == 11'sd640) begin if (t1b) seen_gift <= 1'b1; else seen_tree <= 1'b1; end
    end

    integer i, peak, air, neg, last_x, passed, top;
    reg     step_ok;
    initial begin
        $dumpfile("tb_dino_game.vcd");
        $dumpvars(0, tb_dino_game);
        repeat (3) @(negedge clk);
        rst = 1'b0;

        check(st0 == READY && h0 == 0 && sc0 == 0 && !on0a && !on0b, "reset: ready, on ground, score 0");
        ticks(10);
        check(st0 == READY && sc0 == 0, "ticks without a jump stay ready");

        // ---- 開始與跳躍物理（g0）----
        press; do_tick;
        check(st0 == RUN && h0 == 16, "jump starts the game and the dino jumps");
        peak = h0; air = 1; neg = 0; top = 0;
        press;                                    // 空中再跳不理
        while (h0 != 0 && air < 100) begin
            do_tick; air = air + 1;
            if (h0 > peak) peak = h0;
            if (h0 == 136) top = top + 1;
        end
        check(peak == 136, "jump peak is 136 px");
        check(air == 39, "air time is 39 ticks (6 at the top)");
        check(top == 8, "stays at the peak for 8 ticks (2 + hang 6)");
        check(pose0 != 0, "running pose once back on the ground");
        ticks(7);
        last_x = pose0;
        ticks(6);
        check(pose0 != 0 && last_x != 0 && pose0 != last_x, "running legs alternate on the ground");

        // ---- 分數（BCD）與加速 ----
        ticks(600);
        // 開局後共約 652 tick（跳 39 + 走 13 + 600），652 / 6 約 108
        check(sc0 >= 20'h00100 && sc0 <= 20'h00110, "score counts in BCD, 1 per 6 ticks");
        check(sp0 == 4'd7, "speed goes up after 100 points");
        check(sc0[3:0] <= 4'd9 && sc0[7:4] <= 4'd9 && sc0[11:8] <= 4'd9, "score digits stay 0..9");

        // ---- KEY0 restart（g0）：在空中按也會從地上、0 分重來 ----
        press; do_tick; ticks(3);
        check(h0 > 0 && sc0 > 20'h00100, "g0 in the air with a score");
        restart0; do_tick;
        check(st0 == RUN && h0 == 0 && sc0 == 0 && sp0 == 4'd6, "restart: new game on the ground");

        // ---- 障礙物（g1）----
        check(st1 == READY, "g1 waits for its own jump");
        press1; do_tick;
        while (!on1a && !on1b && st1 == RUN) do_tick;
        check(st1 == RUN, "still running when the first obstacle appears");
        check((on1a && c1a >= 600) || (on1b && c1b >= 600), "obstacle enters at the right edge");
        last_x = on1a ? c1a : c1b;
        do_tick;
        check((on1a ? c1a : c1b) == last_x - sp1, "obstacle moves left by speed each tick");

        // 不跳就撞
        i = 0;
        while (st1 == RUN && i < 400) begin do_tick; i = i + 1; end
        check(st1 == OVER, "hitting a obstacle ends the game");
        check(hi1 == sc1 && sc1 != 0, "high score saved");
        check(pose1 == 2'd3, "hit pose when the game is over");

        // 結束後 1 秒內按跳不理，之後才重來
        press1; do_tick;
        check(st1 == OVER, "restart ignored right after game over");
        ticks(60);
        press1; do_tick;
        check(st1 == RUN && sc1 == 0 && !on1a && !on1b, "restart clears score and obstacles");

        // 看準時機跳過障礙物：障礙物左緣到 x = 190 時跳
        ticks(40);   // 先落地
        while (!((on1a && c1a <= 190) || (on1b && c1b <= 190)) && st1 == RUN) do_tick;
        press1;
        passed = 0; step_ok = 1'b1;
        for (i = 0; i < 40; i = i + 1) begin
            do_tick;
            if (st1 != RUN) step_ok = 1'b0;
        end
        check(step_ok, "well-timed jump clears the obstacle");
        check(h1 == 0, "player has landed afterwards");

        // 多跑一陣子（一直跳），兩種障礙物都要出現過
        i = 0;
        while (!(seen_tree && seen_gift) && i < 3000) begin
            if (st1 != RUN) begin ticks(60); press1; end
            else if (h1 == 0) press1;
            do_tick; i = i + 1;
        end
        check(seen_tree && seen_gift, "both obstacle types appear");

        // ---- reset ----
        @(negedge clk) rst = 1'b1;
        @(negedge clk) rst = 1'b0;
        check(st1 == READY && sc1 == 0 && hi1 == 0, "reset clears state and high score");

        if (errors == 0) $display("PASS: %0d checks, 0 errors", tests);
        else             $display("FAIL: %0d checks, %0d errors", tests, errors);
        $finish;
    end

endmodule
