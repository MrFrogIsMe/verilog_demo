`timescale 1ns/1ps
// 不是 testbench：把 dino_render 的幾種畫面存成文字（每列 640 個 3 位 16 進位），
// 再由 tools/ppm_to_png.py 轉成 PNG。用法：make snap，圖在 sim/snap/。
//   ready      開始畫面，左上小視窗有剪影和三條線（紅站姿頭頂、黃門檻、綠目前頭頂）
//   run        遊戲中，doggy 在空中，剪影往上 4 列，綠線高過黃線
//   over       撞到
//   countdown  KEY1 倒數拍背景
//   doggy      doggy 落地跑（hero 同一張，run_big 跳最高）
//   角色一律用 doggy（skin = 1）
module snap_dino;
    reg clk = 1'b0;
    reg [9:0] x, y;
    reg win, cap, skin;
    reg [5:0] cur, lift;
    reg [1:0] state; reg [7:0] h; reg [1:0] pose;
    reg signed [10:0] xa, xb; reg ona, onb, ta, tb;
    reg [19:0] score, hi; reg [9:0] scroll; reg [7:0] bg_off; reg [9:0] snow_t;

    // 假剪影：站著的人（頭、脖子、肩膀、手臂貼著身體、腿）。每列只有一段（左、右邊界），
    // 跟網頁送來的資料一樣，所以兩腿之間也是填滿的。
    function [11:0] person(input [5:0] row);
        begin
            if (row >= 4 && row < 6)        person = {6'd18, 6'd21};
            else if (row >= 6 && row < 8)   person = {6'd16, 6'd23};
            else if (row >= 8 && row < 13)  person = {6'd15, 6'd24};
            else if (row >= 13 && row < 15) person = {6'd16, 6'd23};
            else if (row == 15)             person = {6'd17, 6'd22};
            else if (row >= 16 && row < 18) person = {6'd18, 6'd21};
            else if (row == 18)             person = {6'd13, 6'd26};
            else if (row >= 19 && row < 31) person = {6'd11, 6'd28};
            else if (row >= 31 && row < 36) person = {6'd12, 6'd27};
            else if (row >= 36 && row < 56) person = {6'd14, 6'd25};
            else if (row >= 56 && row < 59) person = {6'd13, 6'd26};
            else                            person = {6'h3F, 6'h3F};
        end
    endfunction

    wire [12:0] bg_addr; wire [1:0] bg_sel; wire [3:0] bg_idx;
    wire [5:0]  win_row;
    wire [11:0] wspan = person(win_row + lift);
    wire [3:0]  r, g, b;

    bg_rom u_bg (.clk(clk), .addr(bg_addr), .sel(bg_sel), .idx(bg_idx));

    dino_render u (.show_win(win), .skin(skin),
        .x(x), .y(y), .video_on(x < 640 && y < 480),
        .state(state), .dino_h(h), .pose(pose),
        .obst_x_a(xa), .obst_on_a(ona), .obst_type_a(ta),
        .obst_x_b(xb), .obst_on_b(onb), .obst_type_b(tb),
        .score(score), .hi_score(hi), .scroll(scroll), .bg_off(bg_off), .snow_t(snow_t),
        .cap_active(cap), .cap_digit(2'd3),
        .bg_addr(bg_addr), .bg_sel(bg_sel), .bg_idx(bg_idx),
        .win_row(win_row), .win_col(), .win_gray_on(1'b0), .win_gray(8'd0),
        .win_left(wspan[11:6]), .win_right(wspan[5:0]),
        .base_row(6'd4), .thr_row(6'd1), .cur_row(cur), .ref_ok(1'b1), .cur_ok(1'b1),
        .r(r), .g(g), .b(b));

    integer f;
    task shot(input [8*16-1:0] name);
        begin
            f = $fopen(name, "w");
            for (y = 0; y < 480; y = y + 1) begin
                for (x = 0; x < 640; x = x + 1) begin
                    #1 clk = 1'b1; #1 clk = 1'b0; #1;
                    $fwrite(f, "%h%h%h", r, g, b);
                end
                $fwrite(f, "\n");
            end
            $fclose(f);
        end
    endtask

    initial begin
        win = 1; cap = 0; skin = 1; cur = 6'd4; lift = 6'd0;
        state = 0; h = 0; pose = 0; ona = 0; onb = 0; xa = 0; xb = 0; ta = 0; tb = 1;
        score = 0; hi = 20'h00123; scroll = 0; bg_off = 0; snow_t = 0;
        shot("ready.txt");
        state = 1; h = 90; pose = 0; ona = 1; xa = 260; onb = 1; xb = 500;
        score = 20'h00045; scroll = 37; bg_off = 40; snow_t = 200; cur = 6'd0; lift = 6'd4;
        shot("run.txt");
        cur = 6'd4; lift = 6'd0;
        state = 2; h = 0; pose = 3; xa = 150; xb = 430; score = 20'h00078;
        shot("over.txt");
        state = 0; pose = 0; ona = 0; onb = 0; cap = 1;
        shot("countdown.txt");
        state = 1; h = 60; pose = 1; ona = 1; xa = 300; onb = 0; cap = 0; score = 20'h00045;
        shot("doggy.txt");
        shot("hero.txt");
        h = 120; pose = 0; xa = 380; onb = 1; xb = 560; cur = 6'd0; lift = 6'd6;
        shot("run_big.txt");
        $finish;
    end
endmodule
