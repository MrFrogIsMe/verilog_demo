// bg_capture: 按 KEY1 後倒數 3、2、1，讓人走出鏡頭，數完送出一個「拍背景」脈衝。
//
//   IDLE --start--> COUNT（digit 3 -> 2 -> 1，每個數字 TICKS_PER_DIGIT 個 tick）--數完--> IDLE
//                                                                         並送出 send 一個時脈
//
// 倒數期間再按 start 不理。tick 是 VGA 每張畫面一次（60 Hz），所以預設一個數字 1 秒。
// 用鏡頭手機時，send 讓 dino_top 經藍牙送 1 byte 給網頁，網頁收到就拍背景；
// 換成相機模組時，send 改成叫 FPGA 自己把這一張存成背景，倒數和畫面不用改。
//
// 狀態機分三塊：
//   Block 1 狀態暫存器    always @(posedge clk)，state <= next_state
//   Block 2 下一狀態邏輯  always @(*)，case (state)
//   Block 3 輸出邏輯      active 只看狀態（Moore）；digit、t 和 send 脈衝在時序區塊
module bg_capture #(
    parameter TICKS_PER_DIGIT = 60
)(
    input  wire       clk,
    input  wire       rst,
    input  wire       start,
    input  wire       tick,
    output reg        active,
    output reg  [1:0] digit,    // 倒數中顯示的數字 3、2、1
    output reg        send
);

    localparam S_IDLE  = 1'b0,
               S_COUNT = 1'b1;

    reg       state, next_state;
    reg [6:0] t;

    wire digit_done = tick && (t == TICKS_PER_DIGIT - 1);   // 這個數字顯示滿了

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
                if (start) next_state = S_COUNT;
            end
            S_COUNT: begin
                if (digit_done && digit == 2'd1) next_state = S_IDLE;   // 倒數期間 start 不理
            end
            default: next_state = S_IDLE;
        endcase
    end

    // Block 3: 輸出邏輯
    always @(*) begin
        active = (state == S_COUNT);
    end

    // 倒數數字、計時與 send 脈衝
    always @(posedge clk) begin
        if (rst) begin
            digit <= 2'd3;
            t     <= 7'd0;
            send  <= 1'b0;
        end else begin
            send <= 1'b0;
            case (state)
                S_IDLE: begin
                    if (start) begin
                        digit <= 2'd3;
                        t     <= 7'd0;
                    end
                end
                S_COUNT: begin
                    if (digit_done) begin
                        t <= 7'd0;
                        if (digit == 2'd1) send  <= 1'b1;
                        else               digit <= digit - 2'd1;
                    end else if (tick) begin
                        t <= t + 7'd1;
                    end
                end
                default: ;
            endcase
        end
    end

endmodule
