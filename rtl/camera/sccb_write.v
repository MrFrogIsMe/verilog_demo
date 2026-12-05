// sccb_write: 對 OV7670 寫一個暫存器（SCCB，類似 I2C 的 3 段寫入）。
//
//   START，{ID, X}，{位址, X}，{資料, X}，STOP；每段 8 位元 + 1 個不管的位元（鏡頭可能拉 ACK）。
//   SIOD 是開汲極：要送 0 就拉低，送 1 或第 9 個位元就放開，由上拉電阻拉高。
//   SIOC 由 FPGA 推挽輸出。
//
//   每個位元分 4 拍（QUARTER 個時脈一拍）：
//     拍 0：SIOC 低，換 SIOD   拍 1、2：SIOC 高（鏡頭在這時讀）   拍 3：SIOC 低
//   50 MHz、QUARTER = 125 時一個位元 10 us（100 kHz）。
//   START：SIOC 高時 SIOD 由高變低；STOP：SIOC 高時 SIOD 由低變高。
module sccb_write #(
    parameter [7:0] ID      = 8'h42,   // OV7670 的寫入位址
    parameter       QUARTER = 125
)(
    input  wire       clk,
    input  wire       rst,
    input  wire       start,      // busy = 0 時給一個脈衝
    input  wire [7:0] addr,
    input  wire [7:0] data,
    output reg        busy,
    output reg        sioc,
    output reg        siod_low    // 1 = 把 SIOD 拉低，0 = 放開
);

    localparam [1:0] IDLE = 2'd0, START = 2'd1, BITS = 2'd2, STOP = 2'd3;

    reg [1:0]  state;
    reg [1:0]  q;            // 這個位元的第幾拍
    reg [4:0]  bit_i;        // 0..26
    reg [26:0] shift;        // 要送的 27 個位元，最高位先送
    reg [15:0] div;

    wire step = (div == QUARTER - 1);

    always @(posedge clk) begin
        if (rst) begin
            state    <= IDLE;
            busy     <= 1'b0;
            sioc     <= 1'b1;
            siod_low <= 1'b0;
            q        <= 2'd0;
            bit_i    <= 5'd0;
            shift    <= 27'd0;
            div      <= 16'd0;
        end else begin
            div <= (state == IDLE || step) ? 16'd0 : div + 16'd1;
            case (state)
                IDLE: begin
                    sioc     <= 1'b1;
                    siod_low <= 1'b0;
                    if (start) begin
                        busy  <= 1'b1;
                        state <= START;
                        q     <= 2'd0;
                        // 第 9 個位元送 1 = 放開 SIOD
                        shift <= {ID, 1'b1, addr, 1'b1, data, 1'b1};
                    end
                end
                START: if (step) begin
                    q <= q + 2'd1;
                    if (q == 2'd0) siod_low <= 1'b1;          // SIOC 高時 SIOD 拉低 = START
                    if (q == 2'd1) begin
                        sioc  <= 1'b0;
                        state <= BITS;
                        q     <= 2'd0;
                        bit_i <= 5'd0;
                    end
                end
                BITS: if (step) begin
                    q <= q + 2'd1;
                    case (q)
                        2'd0: siod_low <= ~shift[26];
                        2'd1: sioc <= 1'b1;
                        2'd2: sioc <= 1'b1;
                        default: begin
                            sioc  <= 1'b0;
                            shift <= {shift[25:0], 1'b0};
                            if (bit_i == 5'd26) begin
                                state <= STOP;
                            end else begin
                                bit_i <= bit_i + 5'd1;
                            end
                        end
                    endcase
                end
                default: if (step) begin   // STOP
                    q <= q + 2'd1;
                    case (q)
                        2'd0: siod_low <= 1'b1;
                        2'd1: sioc <= 1'b1;
                        2'd2: siod_low <= 1'b0;                // SIOC 高時 SIOD 放開 = STOP
                        default: begin
                            busy  <= 1'b0;
                            state <= IDLE;
                        end
                    endcase
                end
            endcase
        end
    end

endmodule
