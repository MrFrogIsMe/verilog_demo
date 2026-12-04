// morse_rx_fsm: 摩斯碼接收機的核心。看一條「亮 / 暗」的訊號，量每一段的長度，
// 自己估計單位時間 T，判斷點、橫、字母結束、單字結束。
//
// 判斷規則（ITU：點 1T、橫 3T、符號間隔 1T、字母間隔 3T、單字間隔 7T），
// 門檻都取兩個標準值的中間，並隨 T 一起縮放：
//   亮的長度   < 2T            點
//              2T ~ 12T        橫
//              > 12T           雜訊（例如環境光卡住），整個字母丟掉
//   暗的長度   < 2T            還在同一個字母內
//              >= 2T           字母結束，輸出字元
//              >= 5T           單字結束。空白等「下一個字母開始」才輸出（一段間隔只輸出一次），
//                              所以開頭與訊息結尾都不會留下空白
//
// T 的估計：每收到一個符號就更新
//   點：T <= 3/4 T + 1/4 長度          橫：T <= 3/4 T + 1/4 (長度 / 3)
// 這樣對方變快變慢都跟得上，單次的抖動只影響 1/4。估計值限制在 [T_MIN, T_MAX]。
//
// 超過 5 個符號（摩斯碼最長 5 個）的一串符號當作同步標記丟掉，發送端用 8 個點當前導，
// 就能讓接收端在不產生字元的情況下抓到速度。
//
//   OFF_IDLE  暗，沒有待處理的符號
//   ON        亮，量長度
//   OFF_SYM   暗，已有符號，等字母結束
//   COMMIT    輸出字母（1 個時脈）
//   OFF_WORD  暗，字母已輸出，等單字結束
//   WORD_WAIT 暗，單字已結束，等下一個字母開始（久到多久都不再輸出）
//   SPACE     輸出空白（1 個時脈），接著進入 ON
//
// 三段式 Moore：狀態暫存器、下一狀態邏輯、輸出邏輯；node 與計時器在另一個時序區塊。
module morse_rx_fsm #(
    parameter T_INIT = 200,         // 開機時假設的單位時間 (ms)
    parameter T_MIN  = 20,
    parameter T_MAX  = 600
)(
    input  wire        clk,
    input  wire        rst,
    input  wire        ms_tick,     // 每毫秒 1 個時脈
    input  wire        light,       // 已濾波的亮 / 暗
    input  wire        node_valid,  // 目前 node 是有效字元
    output reg  [5:0]  node,        // 摩斯樹節點，1 = 還沒有符號
    output reg  [15:0] t_est,       // 單位時間的估計值 (ms)
    output wire        push,        // 輸出一個有效字母
    output wire        push_space,  // 輸出一個空白
    output wire        error,       // 無效編碼，或亮太久被當雜訊
    output wire        sync_mark    // 超過 5 個符號，當作同步標記丟掉
);

    localparam [15:0] TMIN = T_MIN;
    localparam [15:0] TMAX = T_MAX;

    localparam S_OFF_IDLE  = 3'd0,
               S_ON        = 3'd1,
               S_OFF_SYM   = 3'd2,
               S_COMMIT    = 3'd3,
               S_OFF_WORD  = 3'd4,
               S_SPACE     = 3'd5,
               S_WORD_WAIT = 3'd6;

    reg [2:0]  state, next_state;
    reg [15:0] dur;                 // 目前這一段已經持續的毫秒數（飽和）
    reg        overflow;            // 這一串符號超過 5 個
    reg        err_noise;           // 雜訊錯誤，1 個時脈

    // 用 20 位元比較，避免 5T、12T 溢位
    wire [19:0] te  = {4'd0, t_est};
    wire [19:0] d   = {4'd0, dur};
    wire [19:0] t2  = te << 1;
    wire [19:0] t5  = (te << 2) + te;
    wire [19:0] t12 = (te << 3) + (te << 2);

    wire is_noise = (d > t12);
    wire is_dah   = (d >= t2);

    // T 的更新（1/12 用移位相加近似）
    wire [15:0] t_dit  = t_est - (t_est >> 2) + (dur >> 2);
    wire [15:0] t_dah  = t_est - (t_est >> 2) + (dur >> 4) + (dur >> 6) + (dur >> 8) + (dur >> 10);
    wire [15:0] t_raw  = is_dah ? t_dah : t_dit;
    wire [15:0] t_next = (t_raw < TMIN) ? TMIN : (t_raw > TMAX) ? TMAX : t_raw;

    wire [15:0] dur_inc = (dur == 16'hFFFF) ? dur : dur + 16'd1;

    // Block 1: 狀態暫存器
    always @(posedge clk) begin
        if (rst) state <= S_OFF_IDLE;
        else     state <= next_state;
    end

    // Block 2: 下一狀態邏輯
    always @(*) begin
        next_state = state;
        case (state)
            S_OFF_IDLE: if (light) next_state = S_ON;
            S_ON: begin
                if (!light) next_state = is_noise ? S_OFF_IDLE : S_OFF_SYM;
            end
            S_OFF_SYM: begin
                if (light)         next_state = S_ON;
                else if (d >= t2)  next_state = S_COMMIT;
            end
            S_COMMIT:   next_state = (node_valid && !overflow) ? S_OFF_WORD : S_OFF_IDLE;
            S_OFF_WORD: begin
                if (light)         next_state = S_ON;
                else if (d >= t5)  next_state = S_WORD_WAIT;
            end
            S_WORD_WAIT: if (light) next_state = S_SPACE;   // 下一個字母開始了，才補空白
            S_SPACE:    next_state = S_ON;
            default:    next_state = S_OFF_IDLE;
        endcase
    end

    // 資料路徑：node、T 估計、計時
    always @(posedge clk) begin
        if (rst) begin
            node      <= 6'd1;
            t_est     <= T_INIT;
            dur       <= 16'd0;
            overflow  <= 1'b0;
            err_noise <= 1'b0;
        end else begin
            err_noise <= 1'b0;
            case (state)
                S_ON: begin
                    if (!light) begin                       // 亮結束：判斷是點還是橫
                        dur <= 16'd0;
                        if (is_noise) begin
                            node      <= 6'd1;
                            overflow  <= 1'b0;
                            err_noise <= 1'b1;
                        end else begin
                            t_est <= t_next;
                            if (node[5]) overflow <= 1'b1;  // 已經 5 個符號
                            else         node <= {node[4:0], is_dah};
                        end
                    end else if (ms_tick) begin
                        dur <= dur_inc;
                    end
                end
                S_OFF_IDLE, S_OFF_SYM, S_OFF_WORD, S_WORD_WAIT: begin
                    if (light)         dur <= 16'd0;        // 暗結束，開始量亮
                    else if (ms_tick)  dur <= dur_inc;
                end
                S_COMMIT: begin
                    node     <= 6'd1;                       // 這個時脈 node 還是舊值，供輸出使用
                    overflow <= 1'b0;
                    if (ms_tick) dur <= dur_inc;
                end
                default: begin
                    if (ms_tick) dur <= dur_inc;
                end
            endcase
        end
    end

    // Block 3: 輸出邏輯（只看目前狀態）
    assign push       = (state == S_COMMIT) && node_valid && !overflow;
    assign push_space = (state == S_SPACE);
    assign error      = ((state == S_COMMIT) && !node_valid && !overflow) || err_noise;
    assign sync_mark  = (state == S_COMMIT) && overflow;

endmodule
