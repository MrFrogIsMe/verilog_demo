// uart_tx: UART 傳送（8N1，LSB 先）。
//
// start 拉高一個時脈就把 data 送出去；busy 為 1 的期間會忽略新的 start。
//   IDLE -> START（低 1 個位元）-> DATA x8 -> STOP（高 1 個位元）-> IDLE
// 這個專案裡兩次傳送至少隔好幾十毫秒（要先打完一個字母），不會撞到 busy。
//
// 狀態機分三塊：
//   Block 1 狀態暫存器    always @(posedge clk)，state <= next_state
//   Block 2 下一狀態邏輯  always @(*)，case (state)
//   Block 3 輸出邏輯      busy 只看狀態（Moore）；tx 照狀態打一拍輸出，和計數器、移位暫存器放在時序區塊
module uart_tx #(
    parameter CLKS_PER_BIT = 5208          // 50 MHz / 9600 baud
)(
    input  wire       clk,
    input  wire       rst,
    input  wire       start,
    input  wire [7:0] data,
    output reg        tx,
    output wire       busy
);

    localparam S_IDLE  = 2'd0,
               S_START = 2'd1,
               S_DATA  = 2'd2,
               S_STOP  = 2'd3;

    reg [1:0]  state, next_state;
    reg [15:0] cnt;
    reg [2:0]  bit_idx;
    reg [7:0]  shreg;

    wire full_bit = (cnt == CLKS_PER_BIT - 1);   // 一個位元寬到了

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
                if (start) next_state = S_START;
            end
            S_START: begin
                if (full_bit) next_state = S_DATA;
            end
            S_DATA: begin
                if (full_bit && bit_idx == 3'd7) next_state = S_STOP;
            end
            S_STOP: begin
                if (full_bit) next_state = S_IDLE;
            end
            default: next_state = S_IDLE;
        endcase
    end

    // Block 3: 輸出邏輯
    assign busy = (state != S_IDLE);

    // tx（打一拍）與資料路徑
    always @(posedge clk) begin
        if (rst) begin
            cnt     <= 16'd0;
            bit_idx <= 3'd0;
            shreg   <= 8'd0;
            tx      <= 1'b1;
        end else begin
            case (state)
                S_IDLE: begin
                    tx  <= 1'b1;
                    cnt <= 16'd0;
                    if (start) shreg <= data;
                end
                S_START: begin
                    tx <= 1'b0;
                    if (full_bit) begin
                        cnt     <= 16'd0;
                        bit_idx <= 3'd0;
                    end else begin
                        cnt <= cnt + 16'd1;
                    end
                end
                S_DATA: begin
                    tx <= shreg[0];
                    if (full_bit) begin
                        cnt   <= 16'd0;
                        shreg <= {1'b0, shreg[7:1]};
                        if (bit_idx != 3'd7) bit_idx <= bit_idx + 3'd1;
                    end else begin
                        cnt <= cnt + 16'd1;
                    end
                end
                S_STOP: begin
                    tx <= 1'b1;
                    if (!full_bit) cnt <= cnt + 16'd1;
                end
                default: ;
            endcase
        end
    end

endmodule
