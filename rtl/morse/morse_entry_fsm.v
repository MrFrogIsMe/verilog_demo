// morse_entry_fsm: 摩斯輸入狀態機
//
// 使用者按 dot / dash 沿著摩斯樹往下走（node = {1, 符號...}，見 morse_encode.v）。
// 停頓超過 TIMEOUT_CYCLES，或已輸入 5 個符號，就確定這個字母。
//
//   IDLE   --按鍵-->  ENTER
//   ENTER  --按鍵-->  ENTER（重新計時；已是第 5 個符號則 -> COMMIT）
//   ENTER  --逾時-->  COMMIT
//   COMMIT --有效-->  IDLE（push = 1，寫入文字緩衝區）
//   COMMIT --無效-->  ERROR
//   ERROR  --ERROR_CYCLES-->  IDLE
//
// 三段式：狀態暫存器、下一狀態邏輯、輸出邏輯（Moore）。
module morse_entry_fsm #(
    parameter TIMEOUT_CYCLES = 50_000_000,   // 1 s 停頓 -> 確定字母
    parameter ERROR_CYCLES   = 25_000_000    // 0.5 s 錯誤顯示
)(
    input  wire       clk,
    input  wire       rst,
    input  wire       dot,          // 1 個時脈脈衝
    input  wire       dash,         // 1 個時脈脈衝
    input  wire       node_valid,   // 目前 node 是否為有效字元
    output reg  [5:0] node,         // 目前在摩斯樹的位置，1 = 根
    output wire       push,         // 確定一個有效字元，1 個時脈
    output wire       error         // 無效編碼
);

    localparam S_IDLE   = 2'd0,
               S_ENTER  = 2'd1,
               S_COMMIT = 2'd2,
               S_ERROR  = 2'd3;

    reg [1:0]  state, next_state;
    reg [31:0] timer;

    wire sym_in = dot | dash;
    wire sym    = dash;             // 1 = 橫，0 = 點（同時按則橫優先）

    // Block 1: 狀態暫存器
    always @(posedge clk) begin
        if (rst) state <= S_IDLE;
        else     state <= next_state;
    end

    // Block 2: 下一狀態邏輯
    always @(*) begin
        next_state = state;
        case (state)
            S_IDLE: begin
                if (sym_in) next_state = S_ENTER;
            end
            S_ENTER: begin
                if (sym_in) begin
                    if (node[4]) next_state = S_COMMIT;   // 這是第 5 個符號
                end else if (timer == TIMEOUT_CYCLES - 1) begin
                    next_state = S_COMMIT;
                end
            end
            S_COMMIT: begin
                next_state = node_valid ? S_IDLE : S_ERROR;
            end
            S_ERROR: begin
                if (timer == ERROR_CYCLES - 1) next_state = S_IDLE;
            end
            default: next_state = S_IDLE;
        endcase
    end

    // 資料路徑：node 與計時器
    always @(posedge clk) begin
        if (rst) begin
            node  <= 6'd1;
            timer <= 32'd0;
        end else begin
            case (state)
                S_IDLE: begin
                    timer <= 32'd0;
                    if (sym_in) node <= {node[4:0], sym};
                end
                S_ENTER: begin
                    if (sym_in) begin
                        node  <= {node[4:0], sym};
                        timer <= 32'd0;
                    end else begin
                        timer <= timer + 32'd1;
                    end
                end
                S_COMMIT: begin
                    node  <= 6'd1;            // 這個時脈 node 仍是舊值，供 push 使用
                    timer <= 32'd0;
                end
                S_ERROR: begin
                    timer <= timer + 32'd1;
                end
                default: begin
                    node  <= 6'd1;
                    timer <= 32'd0;
                end
            endcase
        end
    end

    // Block 3: 輸出邏輯（只看目前狀態）
    assign push  = (state == S_COMMIT) && node_valid;
    assign error = (state == S_ERROR);

endmodule
