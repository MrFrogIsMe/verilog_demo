// hc05_at_tx: 把選到的一條 HC-05 AT 指令（含 CR LF）逐字交給 uart_tx。
//
//   sel = 0  AT                    測試連線
//   sel = 1  AT+UART?              查詢目前 baud
//   sel = 2  AT+UART=115200,0,0    改成 115200
//   sel = 3  AT+UART=9600,0,0      改回 9600
//
// send 拉高一個時脈開始；送出期間 busy = 1，新的 send 和 sel 變化都忽略。
//   IDLE -> LOAD（發 tx_start）-> PULSE -> WAIT（等 uart_tx 送完）-> LOAD 或 IDLE
//
// 狀態機分三塊：
//   Block 1 狀態暫存器    always @(posedge clk)，state <= next_state
//   Block 2 下一狀態邏輯  always @(*)，case (state)
//   Block 3 輸出邏輯      busy 只看狀態（Moore）；tx_start、tx_data 打一拍，和 cmd、idx 放在時序區塊
module hc05_at_tx (
    input  wire       clk,
    input  wire       rst,
    input  wire       send,
    input  wire [1:0] sel,
    input  wire       tx_busy,
    output reg        tx_start,
    output reg  [7:0] tx_data,
    output wire       busy
);

    localparam MAX_LEN = 20;

    localparam S_IDLE  = 2'd0,
               S_LOAD  = 2'd1,
               S_PULSE = 2'd2,
               S_WAIT  = 2'd3;

    reg [1:0] state, next_state;
    reg [1:0] cmd;
    reg [4:0] idx;

    // 指令字串靠右放在 MAX_LEN 個位元組裡
    reg [8*MAX_LEN-1:0] text;
    reg [4:0]           len;

    always @(*) begin
        case (cmd)
            2'd0:    begin text = {"AT", 16'h0D0A};                 len = 5'd4;  end
            2'd1:    begin text = {"AT+UART?", 16'h0D0A};           len = 5'd10; end
            2'd2:    begin text = {"AT+UART=115200,0,0", 16'h0D0A}; len = 5'd20; end
            default: begin text = {"AT+UART=9600,0,0", 16'h0D0A};   len = 5'd18; end
        endcase
    end

    // 第 idx 個要送的字元（從最左邊開始）
    wire [4:0] pos = len - 5'd1 - idx;

    wire last_char = (idx == len - 5'd1);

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
                if (send && !tx_busy) next_state = S_LOAD;
            end
            S_LOAD:  next_state = S_PULSE;
            S_PULSE: next_state = S_WAIT;        // uart_tx 在這個時脈尾端收下
            S_WAIT: begin
                if (!tx_busy) next_state = last_char ? S_IDLE : S_LOAD;
            end
            default: next_state = S_IDLE;
        endcase
    end

    // Block 3: 輸出邏輯
    assign busy = (state != S_IDLE);

    // tx_start、tx_data（打一拍）與資料路徑
    always @(posedge clk) begin
        if (rst) begin
            cmd      <= 2'd0;
            idx      <= 5'd0;
            tx_start <= 1'b0;
            tx_data  <= 8'd0;
        end else begin
            tx_start <= 1'b0;
            case (state)
                S_IDLE: if (send && !tx_busy) begin
                    cmd <= sel;
                    idx <= 5'd0;
                end
                S_LOAD: begin
                    tx_data  <= text[{pos, 3'b000} +: 8];
                    tx_start <= 1'b1;
                end
                S_WAIT: if (!tx_busy && !last_char) idx <= idx + 5'd1;
                default: ;
            endcase
        end
    end

endmodule
