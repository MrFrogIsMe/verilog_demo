// dino_render: 依遊戲狀態算出目前像素的顏色（組合邏輯，背景 ROM 在外面）。
//
// 像素風：遊戲畫面以 4x4 為一格（big_px = 1 時 8x8）。先把 x、y 對齊到格子（px、py），
// 背景、角色、障礙物、雪花都用 px、py 查，一整格就是同一個顏色。文字和剪影不對齊。
//
//   圖層（前到後）：剪影小視窗、文字、角色、障礙物、雪花、地面花紋、背景
//   大剪影（show_ghost）：把背景那幾層調暗一半，像玩家的影子映在雪地上，角色和障礙物蓋在上面
//
//   背景：bg_rom 160x120 格；地面以上每 tick 往左捲（bg_off），地面以下不捲
//   角色：x 96..191，y = 304 - 高度 起 96 列（24x24 放大 4 倍）
//   障礙物：y 328..399，x 從 obst_x 起 40 寬（10x18 放大 4 倍），type 0 樹、1 禮物
//   雪花：用格子座標做雜湊，約 1/64 的格子有雪，隨 snow_t 往左下飄
//   文字：5x7 字型放大 4 倍，每字 32 像素寬；訊息底下墊白色方塊
//   剪影小視窗：x 16..95、y 16..135，40x60 格每格 2x2（第一個讀取埠）
//   大剪影：x 160..479、y 0..479，40x60 格每格 8x8（第二個讀取埠）
//
// 位置換算全部用加減和移位，常數乘法只有雪花的雜湊。
module dino_render (
    input  wire              big_px,      // 1 = 每格 8x8
    input  wire              show_win,    // 剪影小視窗
    input  wire              show_ghost,  // 大剪影
    input  wire [9:0]        x,
    input  wire [9:0]        y,
    input  wire              video_on,
    input  wire [1:0]        state,
    input  wire [7:0]        dino_h,
    input  wire [1:0]        pose,
    input  wire signed [10:0] obst_x_a,
    input  wire              obst_on_a,
    input  wire              obst_type_a,
    input  wire signed [10:0] obst_x_b,
    input  wire              obst_on_b,
    input  wire              obst_type_b,
    input  wire [19:0]       score,
    input  wire [19:0]       hi_score,
    input  wire [9:0]        scroll,      // 地面捲動量（像素）
    input  wire [7:0]        bg_off,      // 背景捲動量（格，0..159）
    input  wire [9:0]        snow_t,      // 雪花計數，每 tick 加 1
    input  wire              cap_active,  // 正在倒數拍背景
    input  wire [1:0]        cap_digit,
    output wire [12:0]       bg_addr,     // 給 bg_rom
    output wire [1:0]        bg_sel,
    input  wire [3:0]        bg_idx,      // bg_rom 讀回來的顏色編號
    output wire [5:0]        win_row,     // 給 span_buffer 第一個讀取埠
    input  wire [5:0]        win_left,
    input  wire [5:0]        win_right,
    output wire [5:0]        ghost_row,   // 第二個讀取埠
    input  wire [5:0]        ghost_left,
    input  wire [5:0]        ghost_right,
    output wire [3:0]        r,
    output wire [3:0]        g,
    output wire [3:0]        b
);

    localparam [1:0] READY = 2'd0, OVER = 2'd2;

    // 調色盤編號（assets/palette.txt）
    localparam [3:0] C_OUTLINE = 4'd1, C_SNOW = 4'd2, C_SHADE = 4'd3, C_RED = 4'd6,
                     C_DKGREEN = 4'd10, C_SHADOW = 4'd15;

    localparam [11:0] BLACK = 12'h000, WIN_BG = 12'h335, PERSON = 12'hFFF, GHOST = 12'h678;

    localparam [9:0] PLAYER_X = 10'd96, GROUND = 10'd400, OBST_TOP = 10'd328;
    localparam [9:0] SCORE_X = 10'd176, SCORE_Y = 10'd20;   // 14 字 x 32 = 448
    localparam [9:0] MSG_Y = 10'd200;

    // ---- 對齊格子 ----
    wire [9:0] px = big_px ? {x[9:3], 3'b000} : {x[9:2], 2'b00};
    wire [9:0] py = big_px ? {y[9:3], 3'b000} : {y[9:2], 2'b00};
    wire [7:0] cx = px[9:2];    // 0..159
    wire [6:0] cy = py[8:2];    // 0..119

    // ---- 背景 ROM 位址：地面以上加上捲動量（超過 160 就繞回來）----
    wire [8:0] col_sum = {1'b0, cx} + {1'b0, bg_off};
    wire [7:0] col_wrap = (col_sum >= 9'd160) ? col_sum[7:0] - 8'd160 : col_sum[7:0];
    wire [7:0] bcol = (cy < 7'd100) ? col_wrap : cx;
    assign bg_addr = {cy, 5'd0} + {2'b00, cy, 3'd0} + {7'd0, bcol[7:2]};   // cy * 40 + col / 4
    assign bg_sel  = bcol[1:0];

    // ---- 角色 ----
    wire [9:0] p_top = 10'd304 - {2'b00, dino_h};
    wire [9:0] pdy   = py - p_top;
    wire [9:0] pdx   = px - PLAYER_X;
    wire       in_player = (py >= p_top) && (pdy < 10'd96) && (px >= PLAYER_X) && (pdx < 10'd96);

    // ---- 障礙物 ----
    wire signed [11:0] pxs  = $signed({2'b00, px});
    wire signed [11:0] odxa = pxs - obst_x_a;
    wire signed [11:0] odxb = pxs - obst_x_b;
    wire        in_obst_rows = (py >= OBST_TOP) && (py < GROUND);
    wire        in_obst_a = obst_on_a && in_obst_rows && (odxa >= 0) && (odxa < 40);
    wire        in_obst_b = obst_on_b && in_obst_rows && (odxb >= 0) && (odxb < 40);
    wire [9:0]  ody = py - OBST_TOP;

    // ---- 文字 ----
    // 分數列："HI " + 最高分 5 位 + " " + 分數 5 位
    function [7:0] digit(input [3:0] d);
        digit = "0" + d;
    endfunction
    wire [111:0] score_str = {"HI ", digit(hi_score[19:16]), digit(hi_score[15:12]), digit(hi_score[11:8]),
                              digit(hi_score[7:4]), digit(hi_score[3:0]), " ",
                              digit(score[19:16]), digit(score[15:12]), digit(score[11:8]),
                              digit(score[7:4]), digit(score[3:0])};
    wire [103:0] msg_ready = "JUMP TO START";                    // 13 字
    wire [71:0]  msg_over  = "GAME OVER";                        // 9 字
    wire [79:0]  msg_cap   = {"STEP OUT ", digit({2'b00, cap_digit})};   // 10 字

    wire [9:0] sx = x - SCORE_X;
    wire [9:0] sy = y - SCORE_Y;
    wire       in_score = (x >= SCORE_X) && (sx < 10'd448) && (y >= SCORE_Y) && (sy < 10'd28);

    wire       show_msg = cap_active || state == READY || state == OVER;
    wire [9:0] msg_x0 = cap_active ? 10'd160 : (state == READY) ? 10'd112 : 10'd176;
    wire [9:0] msg_w  = cap_active ? 10'd320 : (state == READY) ? 10'd416 : 10'd288;
    wire [9:0] mx = x - msg_x0;
    wire [9:0] my = y - MSG_Y;
    wire       in_msg = show_msg && (x >= msg_x0) && (mx < msg_w) && (y >= MSG_Y) && (my < 10'd28);
    // 訊息底下的白色方塊，四周多留 12 像素
    wire [9:0] bx = x - msg_x0 + 10'd12;
    wire [9:0] by = y - MSG_Y + 10'd12;
    wire       in_msg_box = show_msg && (bx < msg_w + 10'd24) && (by < 10'd52);

    wire [3:0] s_idx = sx[9:5];
    wire [3:0] m_idx = mx[9:5];
    reg  [7:0] ch;
    always @(*) begin
        if (in_msg)
            ch = cap_active        ? msg_cap[8 * (9 - m_idx) +: 8] :
                 (state == READY)  ? msg_ready[8 * (12 - m_idx) +: 8] :
                                     msg_over[8 * (8 - m_idx) +: 8];
        else if (in_score)
            ch = score_str[8 * (13 - s_idx) +: 8];
        else
            ch = " ";
    end
    wire [2:0] fcol = in_msg ? mx[4:2] : sx[4:2];
    wire [2:0] frow = in_msg ? my[4:2] : sy[4:2];

    // ---- ROM ----
    wire [95:0]  player_bits;
    wire [39:0]  obits_a, obits_b;
    wire [4:0]   font_bits;
    reg  [3:0]   pal_idx;
    wire [11:0]  pal_rgb;

    game_rom u_rom (
        .pal_idx(pal_idx), .pal_rgb(pal_rgb),
        .player_pose(pose), .player_row(pdy[6:2]), .player_bits(player_bits),
        .obst_type_a(obst_type_a), .obst_row_a(ody[6:2]), .obst_bits_a(obits_a),
        .obst_type_b(obst_type_b), .obst_row_b(ody[6:2]), .obst_bits_b(obits_b),
        .font_char(ch), .font_row(frow), .font_bits(font_bits));

    wire [4:0] pcol = pdx[6:2];      // 0..23
    wire [3:0] ocol_a = odxa[5:2];   // 0..9
    wire [3:0] ocol_b = odxb[5:2];
    wire [3:0] player_px = in_player ? player_bits[95 - 4 * pcol -: 4] : 4'd0;
    wire [3:0] obst_px_a = in_obst_a ? obits_a[39 - 4 * ocol_a -: 4] : 4'd0;
    wire [3:0] obst_px_b = in_obst_b ? obits_b[39 - 4 * ocol_b -: 4] : 4'd0;

    wire text_on = (in_msg || in_score) && (fcol < 3'd5) && font_bits[3'd4 - fcol];

    // ---- 雪花與地面花紋：格子座標做雜湊 ----
    wire [7:0]  fx = cx + snow_t[9:2];               // 每 4 tick 往左一格
    wire [6:0]  fy = cy - snow_t[8:2];               // 每 4 tick 往下一格（斜斜飄下）
    wire [23:0] fh = {1'b0, fy, fx} * 24'd40503;
    wire        flake = (fh[21:15] == 7'd0) || (fh[21:15] == 7'd77);

    wire [9:0]  gx = px + scroll;                    // 地面跟著遊戲速度捲
    wire [7:0]  gcx = gx[9:2];
    wire [23:0] gh = {1'b0, cy, gcx} * 24'd52361;
    wire        on_ground = (py >= GROUND);
    wire        ground_line = on_ground && (py < GROUND + 10'd4);
    wire        speck = on_ground && !ground_line && (gh[19:16] == 4'd0);

    // ---- 疊圖層（顏色編號）----
    wire [3:0] scene_idx = ground_line ? C_SHADE :
                           speck       ? (gh[20] ? C_SHADE : C_SHADOW) :
                           flake       ? C_SNOW :
                                         bg_idx;
    wire       sprite_on = (player_px != 4'd0) || (obst_px_a != 4'd0) || (obst_px_b != 4'd0);

    always @(*) begin
        if (text_on)
            pal_idx = in_msg ? ((cap_active) ? C_DKGREEN : C_RED) : C_OUTLINE;
        else if (in_msg_box)
            pal_idx = C_SNOW;
        else if (player_px != 4'd0)
            pal_idx = player_px;
        else if (obst_px_a != 4'd0)
            pal_idx = obst_px_a;
        else if (obst_px_b != 4'd0)
            pal_idx = obst_px_b;
        else
            pal_idx = scene_idx;
    end

    // ---- 大剪影：背景那幾層和 GHOST 色各取一半 ----
    wire [9:0] gwx = x - 10'd160;
    wire [5:0] gcol = gwx[8:3];
    assign ghost_row = y[8:3];
    wire       in_ghost_area = show_ghost && (x >= 10'd160) && (gwx < 10'd320) && (y < 10'd480);
    wire       ghost_on = in_ghost_area && !text_on && !in_msg_box && !sprite_on &&
                          (ghost_left <= 6'd39) && (ghost_right <= 6'd39) &&
                          (ghost_left <= gcol) && (gcol <= ghost_right);
    wire [11:0] half_a = {1'b0, pal_rgb[11:9], 1'b0, pal_rgb[7:5], 1'b0, pal_rgb[3:1]};
    wire [11:0] half_b = {1'b0, GHOST[11:9], 1'b0, GHOST[7:5], 1'b0, GHOST[3:1]};
    wire [11:0] scene_rgb = ghost_on ? half_a + half_b : pal_rgb;

    // ---- 剪影小視窗 ----
    wire [9:0] wx = x - 10'd16;
    wire [9:0] wy = y - 10'd16;
    wire       in_win = show_win && (x >= 10'd16) && (wx < 10'd80) && (y >= 10'd16) && (wy < 10'd120);
    wire [5:0] wcol = wx[6:1];
    assign win_row = wy[6:1];
    wire       win_on = in_win && (win_left <= 6'd39) && (win_right <= 6'd39) &&
                        (win_left <= wcol) && (wcol <= win_right);

    wire [11:0] rgb = !video_on ? BLACK
                    : win_on    ? PERSON
                    : in_win    ? WIN_BG
                    : scene_rgb;

    assign {r, g, b} = rgb;

endmodule
