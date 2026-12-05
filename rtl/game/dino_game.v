// dino_game: 跑酷遊戲的狀態（不含畫面）。tick 每張 VGA 畫面一次（60 Hz）。
//
//   READY --跳--> RUN --撞到障礙物--> OVER --等 1 秒後跳--> RUN
//   restart（KEY0）：任何狀態都直接開新的一局
//
// 座標：畫面 640x480，地面上緣 y = 400。角色（雪人）96x96（24x24 放大 4 倍），左緣固定 x = 96。
// 障礙物 40x72（10x18 放大 4 倍，樹或禮物，生出來時隨機選），兩個欄位輪流用，
// 從 x = 640 往左移，每 tick 移 speed 像素。
//
// 跳躍：初速 JUMP_V 像素/tick，每 tick 減 1（重力），到最高點停 HANG 個 tick 再落下。
//       JUMP_V = 16、HANG = 6 時最高 136 像素、空中 39 tick（0.65 秒）。
//       2026/12/06 使用者覺得太難，加了最高點停留（原本空中 33 tick），高度不變。
// 分數：每 6 tick 加 1，用 BCD 存（5 位數），畫面和七段直接顯示不用換算；每 100 分加速 1。
// 碰撞：角色和障礙物的外框各往內縮一點再比，比較不會沒碰到卻死掉。
//
// 下一個狀態在 always @(*) 算，暫存器在 always @(posedge clk) 用 <= 更新。
// 狀態機分三塊：
//   Block 1 狀態暫存器    always @(posedge clk)，state <= next_state
//   Block 2 下一狀態邏輯  always @(*)，case (state)，只在 tick 時換狀態
//   Block 3 輸出邏輯      pose 看狀態和角色暫存器（Moore）
// 物理、障礙物、分數這些資料路徑的下一個值另外在一個 always @(*) 算，在另一個時序區塊更新。
module dino_game #(
    parameter CACTI       = 1,    // 0 = 不出仙人掌（testbench 測分數和物理用）
    parameter JUMP_V      = 16,
    parameter HANG        = 6,    // 最高點停留幾個 tick
    parameter START_SPEED = 6,
    parameter MAX_SPEED   = 12
)(
    input  wire              clk,
    input  wire              rst,
    input  wire              tick,
    input  wire              jump,
    input  wire              restart,
    output reg  [1:0]        state,
    output reg  [7:0]        dino_h,      // 離地高度（像素）
    output wire [1:0]        pose,        // 0 站（含空中），1、2 跑步兩格，3 撞到
    output reg  signed [10:0] cact_x_a,
    output reg               cact_on_a,
    output reg               cact_type_a, // 0 樹、1 禮物
    output reg  signed [10:0] cact_x_b,
    output reg               cact_on_b,
    output reg               cact_type_b,
    output reg  [19:0]       score,       // BCD
    output reg  [19:0]       hi_score,    // BCD
    output reg  [3:0]        speed,
    output reg  [9:0]        scroll       // 地面花紋的捲動量
);

    localparam [1:0] READY = 2'd0, RUN = 2'd1, OVER = 2'd2;

    localparam signed [10:0] SPAWN_X  = 11'sd640;
    localparam signed [10:0] GONE_X   = -11'sd40;      // 右緣離開畫面
    localparam signed [10:0] HIT_L    = 11'sd120;      // 雪人碰撞框 x：96+24 .. 96+76（身體最寬處往內縮）
    localparam signed [10:0] HIT_R    = 11'sd172;
    localparam [7:0]         SAFE_H   = 8'd60;         // 高於這個高度就碰不到障礙物
    localparam [6:0]         FIRST_GAP = 7'd60;

    reg               jump_req, restart_req;
    reg  signed [6:0] vel;
    reg  [3:0]        hang_t;     // 這次跳躍在最高點已經停了幾個 tick
    reg  [2:0]        score_div, leg_div;
    reg               run_frame;
    reg  [6:0]        spawn_t;
    reg  [5:0]        over_t;
    reg  [15:0]       lfsr;
    reg  [1:0]        next_state;

    // Block 3: 輸出邏輯
    assign pose = (state == OVER) ? 2'd3 :
                  (state != RUN || dino_h != 8'd0) ? 2'd0 : (run_frame ? 2'd2 : 2'd1);

    function [19:0] bcd_inc(input [19:0] v);
        integer k;
        reg     carry;
        begin
            bcd_inc = v;
            carry   = 1'b1;
            for (k = 0; k < 5; k = k + 1) begin
                if (carry) begin
                    if (bcd_inc[4*k +: 4] == 4'd9) bcd_inc[4*k +: 4] = 4'd0;
                    else begin bcd_inc[4*k +: 4] = bcd_inc[4*k +: 4] + 4'd1; carry = 1'b0; end
                end
            end
        end
    endfunction

    // 障礙物和角色碰撞框（障礙物框 x：cx+8 .. cx+32）
    function hits(input on, input signed [10:0] cx, input [7:0] h);
        hits = on && (cx + 11'sd32 > HIT_L) && (cx + 11'sd8 < HIT_R) && (h < SAFE_H);
    endfunction

    // ---- 資料路徑的下一個值 ----
    // starting = 這個 tick 開新的一局（restart，或 READY 時跳，或 OVER 滿 1 秒後跳）
    reg               starting, want_jump;
    reg  signed [9:0] h_sum;
    reg  [7:0]        n_h, cur_h;
    reg  signed [6:0] n_vel;
    reg  [3:0]        n_hang;
    reg  signed [10:0] n_xa, n_xb;
    reg               n_ona, n_onb, n_ta, n_tb;
    reg  [6:0]        n_spawn;
    reg  [19:0]       n_score;
    reg  [3:0]        n_speed;
    reg               n_hit;

    always @(*) begin
        want_jump = jump_req || jump;
        starting  = restart_req || restart ||
                    (state == READY && want_jump) || (state == OVER && want_jump && over_t >= 6'd60);

        // 物理：新的一局從地上開始；在地上按跳就給初速
        cur_h = starting ? 8'd0 : dino_h;
        n_vel = starting ? 7'sd0 : vel;
        if ((starting || state == RUN) && want_jump && cur_h == 8'd0 && n_vel == 7'sd0)
            n_vel = JUMP_V;
        n_hang = (starting || cur_h == 8'd0) ? 4'd0 : hang_t;
        h_sum = $signed({2'b00, cur_h}) + n_vel;
        if (n_vel == 7'sd0 && cur_h == 8'd0) begin
            n_h = 8'd0;
        end else if (n_vel == 7'sd0 && n_hang != HANG) begin
            n_h    = cur_h;              // 最高點：速度 0，先停一下
            n_hang = n_hang + 4'd1;
        end else if (h_sum <= 10'sd0) begin
            n_h   = 8'd0;
            n_vel = 7'sd0;
        end else begin
            n_h   = h_sum[7:0];
            n_vel = n_vel - 7'sd1;
        end

        // 障礙物：新的一局清空；跑的時候往左移，出畫面就關掉，時間到就生一個
        n_xa = cact_x_a - $signed({7'd0, speed});
        n_xb = cact_x_b - $signed({7'd0, speed});
        n_ona = starting ? 1'b0 : cact_on_a && (n_xa > GONE_X);
        n_onb = starting ? 1'b0 : cact_on_b && (n_xb > GONE_X);
        n_ta  = cact_type_a;
        n_tb  = cact_type_b;
        n_spawn = starting ? FIRST_GAP : spawn_t - 7'd1;
        if (!starting && CACTI != 0 && spawn_t == 7'd0) begin
            if (!n_ona) begin
                n_ona = 1'b1; n_xa = SPAWN_X; n_ta = lfsr[7]; n_spawn = 7'd50 + {1'b0, lfsr[5:0]};
            end else if (!n_onb) begin
                n_onb = 1'b1; n_xb = SPAWN_X; n_tb = lfsr[7]; n_spawn = 7'd50 + {1'b0, lfsr[5:0]};
            end else begin
                n_spawn = 7'd10;   // 兩個欄位都在用，稍後再試
            end
        end

        // 分數與速度
        n_score = starting ? 20'd0 : score;
        n_speed = starting ? START_SPEED : speed;
        if (!starting && score_div == 3'd5) begin
            n_score = bcd_inc(score);
            if (n_score[7:0] == 8'h00 && speed < MAX_SPEED) n_speed = speed + 4'd1;
        end

        n_hit = hits(n_ona, n_xa, n_h) || hits(n_onb, n_xb, n_h);
    end

    // Block 1: 狀態暫存器
    always @(posedge clk) begin
        if (rst) state <= READY;
        else     state <= next_state;
    end

    // Block 2: 下一狀態邏輯
    // 開新的一局時兩個障礙物都清掉，n_hit 一定是 0，所以 starting 一律進 RUN。
    always @(*) begin
        next_state = state;
        case (state)
            READY: begin
                if (tick && starting) next_state = RUN;           // 跳或 restart
            end
            RUN: begin
                if (tick && n_hit) next_state = OVER;             // restart 時 n_hit = 0，留在 RUN
            end
            OVER: begin
                if (tick && starting) next_state = RUN;           // restart，或滿 1 秒後跳
            end
            default: next_state = READY;
        endcase
    end

    // ---- 資料路徑暫存器 ----
    always @(posedge clk) begin
        if (rst) begin
            dino_h    <= 8'd0;
            vel       <= 7'sd0;
            hang_t    <= 4'd0;
            cact_x_a  <= SPAWN_X;
            cact_x_b  <= SPAWN_X;
            cact_on_a <= 1'b0;
            cact_on_b <= 1'b0;
            cact_type_a <= 1'b0;
            cact_type_b <= 1'b0;
            score     <= 20'd0;
            hi_score  <= 20'd0;
            speed     <= START_SPEED;
            scroll    <= 10'd0;
            jump_req  <= 1'b0;
            restart_req <= 1'b0;
            score_div <= 3'd0;
            leg_div   <= 3'd0;
            run_frame <= 1'b0;
            spawn_t   <= FIRST_GAP;
            over_t    <= 6'd0;
            lfsr      <= 16'hACE1;
        end else begin
            lfsr <= {lfsr[14:0], lfsr[15] ^ lfsr[13] ^ lfsr[12] ^ lfsr[10]};
            if (jump)    jump_req    <= 1'b1;
            if (restart) restart_req <= 1'b1;

            if (tick) begin
                jump_req    <= 1'b0;   // 這個 tick 用掉或丟掉，不會累積
                restart_req <= 1'b0;
                if (state == RUN || starting) begin
                    dino_h    <= n_h;
                    vel       <= n_vel;
                    hang_t    <= n_hang;
                    cact_x_a  <= n_xa;
                    cact_x_b  <= n_xb;
                    cact_on_a <= n_ona;
                    cact_on_b <= n_onb;
                    cact_type_a <= n_ta;
                    cact_type_b <= n_tb;
                    spawn_t   <= n_spawn;
                    score     <= n_score;
                    speed     <= n_speed;
                    scroll    <= scroll + {6'd0, n_speed};
                    score_div <= (starting || score_div == 3'd5) ? 3'd0 : score_div + 3'd1;
                    leg_div   <= (leg_div == 3'd5) ? 3'd0 : leg_div + 3'd1;
                    if (leg_div == 3'd5) run_frame <= ~run_frame;
                    if (n_hit) begin             // 這個 tick 進 OVER
                        over_t <= 6'd0;
                        if (n_score > hi_score) hi_score <= n_score;
                    end
                end else if (state == OVER && over_t != 6'd63) begin
                    over_t <= over_t + 6'd1;
                end
            end
        end
    end

endmodule
