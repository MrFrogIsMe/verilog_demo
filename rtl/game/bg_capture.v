// bg_capture: 按 KEY1 後倒數 3、2、1，讓人走出鏡頭，數完送出一個「拍背景」脈衝。
//
//   IDLE --start--> COUNT（digit 3 -> 2 -> 1，每個數字 TICKS_PER_DIGIT 個 tick）--數完--> IDLE
//                                                                         並送出 send 一個時脈
//
// 倒數期間再按 start 不理。tick 是 VGA 每張畫面一次（60 Hz），所以預設一個數字 1 秒。
// 用鏡頭手機時，send 讓 dino_top 經藍牙送 1 byte 給網頁，網頁收到就拍背景；
// 換成相機模組時，send 改成叫 FPGA 自己把這一張存成背景，倒數和畫面不用改。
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

    reg [6:0] t;

    always @(posedge clk) begin
        if (rst) begin
            active <= 1'b0;
            digit  <= 2'd3;
            t      <= 7'd0;
            send   <= 1'b0;
        end else begin
            send <= 1'b0;
            if (!active) begin
                if (start) begin
                    active <= 1'b1;
                    digit  <= 2'd3;
                    t      <= 7'd0;
                end
            end else if (tick) begin
                if (t != TICKS_PER_DIGIT - 1) begin
                    t <= t + 7'd1;
                end else begin
                    t <= 7'd0;
                    if (digit == 2'd1) begin
                        active <= 1'b0;
                        send   <= 1'b1;
                    end else begin
                        digit <= digit - 2'd1;
                    end
                end
            end
        end
    end

endmodule
