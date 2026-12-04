// uart_rx: UART 接收（8N1，LSB 先）。
//
// 閒置線是高電位。偵測到下降緣後等半個位元，到起始位元中點再確認一次還是低，
// 才算真的起始位元（短脈衝毛刺會被丟掉）；之後每隔一個位元寬在中點取樣。
//   IDLE -> START（確認起始位元）-> DATA x8 -> STOP（檢查停止位元 = 1）-> IDLE
// 停止位元不是 1 時不輸出資料，只在 frame_err 拉一個時脈。
module uart_rx #(
    parameter CLKS_PER_BIT = 5208          // 50 MHz / 9600 baud
)(
    input  wire       clk,
    input  wire       rst,
    input  wire       rx,                  // 來自模組或另一塊板子，非同步
    output reg  [7:0] data,
    output reg        valid,               // 收到一個位元組，1 個時脈
    output reg        frame_err            // 停止位元錯誤，1 個時脈
);

    localparam S_IDLE  = 2'd0,
               S_START = 2'd1,
               S_DATA  = 2'd2,
               S_STOP  = 2'd3;

    reg [1:0]  state;
    reg [15:0] cnt;
    reg [2:0]  bit_idx;
    reg [7:0]  shreg;
    reg [1:0]  sync;                       // 兩級同步，避免亞穩態
    wire       rx_s = sync[1];

    always @(posedge clk) begin
        if (rst) begin
            state     <= S_IDLE;
            cnt       <= 16'd0;
            bit_idx   <= 3'd0;
            shreg     <= 8'd0;
            sync      <= 2'b11;
            data      <= 8'd0;
            valid     <= 1'b0;
            frame_err <= 1'b0;
        end else begin
            sync      <= {sync[0], rx};
            valid     <= 1'b0;
            frame_err <= 1'b0;
            case (state)
                S_IDLE: begin
                    cnt     <= 16'd0;
                    bit_idx <= 3'd0;
                    if (!rx_s) state <= S_START;
                end
                S_START: begin
                    if (cnt == (CLKS_PER_BIT - 1) / 2) begin
                        cnt <= 16'd0;
                        if (!rx_s) state <= S_DATA;     // 起始位元中點仍是低：確認
                        else       state <= S_IDLE;     // 毛刺：放棄
                    end else begin
                        cnt <= cnt + 16'd1;
                    end
                end
                S_DATA: begin
                    if (cnt == CLKS_PER_BIT - 1) begin
                        cnt   <= 16'd0;
                        shreg <= {rx_s, shreg[7:1]};    // LSB 先到，右移進來
                        if (bit_idx == 3'd7) state   <= S_STOP;
                        else                 bit_idx <= bit_idx + 3'd1;
                    end else begin
                        cnt <= cnt + 16'd1;
                    end
                end
                S_STOP: begin
                    if (cnt == CLKS_PER_BIT - 1) begin
                        cnt   <= 16'd0;
                        state <= S_IDLE;
                        if (rx_s) begin
                            data  <= shreg;
                            valid <= 1'b1;
                        end else begin
                            frame_err <= 1'b1;
                        end
                    end else begin
                        cnt <= cnt + 16'd1;
                    end
                end
                default: state <= S_IDLE;
            endcase
        end
    end

endmodule
