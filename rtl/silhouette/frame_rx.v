// frame_rx: 從 UART 位元組組出一幀剪影（格式見 docs/design.md 第 9 節）。
//
//   0xFE、120 個資料（每列左、右邊界，0..63）、檢查碼（資料全部 XOR）
//
//   IDLE  --0xFE-->  DATA  --第 120 個-->  CHECK  --檢查碼-->  IDLE
//   任何狀態收到 0xFE：從頭收（DATA、CHECK 中途收到算壞幀）
//   DATA 收到 >= 0x40：壞幀，回 IDLE 等下一個 0xFE
//
// 每個資料位元組直接寫出去（we / waddr / wdata），由 span_buffer 寫進接收中的那組緩衝。
// 一幀結束時 good 或 bad 拉高一個時脈。
//
// 狀態機分三塊：
//   Block 1 狀態暫存器    always @(posedge clk)，state <= next_state
//   Block 2 下一狀態邏輯  always @(*)，case (state) 照上面的轉移表
//   Block 3 輸出與資料路徑 always @(posedge clk)，idx、xsum 和 we、good、bad 等打一拍的輸出
module frame_rx (
    input  wire       clk,
    input  wire       rst,
    input  wire [7:0] data,
    input  wire       valid,
    output reg        we,
    output reg  [6:0] waddr,
    output reg  [5:0] wdata,
    output reg        good,
    output reg        bad
);

    localparam [7:0] START = 8'hFE;
    localparam [6:0] LAST  = 7'd119;

    localparam S_IDLE  = 2'd0,
               S_DATA  = 2'd1,
               S_CHECK = 2'd2;

    reg [1:0] state, next_state;
    reg [6:0] idx;
    reg [5:0] xsum;

    wire is_start = (data == START);
    wire bad_data = (data[7:6] != 2'b00);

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
                if (valid && is_start) next_state = S_DATA;
            end
            S_DATA: begin
                if (valid) begin
                    if (is_start)          next_state = S_DATA;    // 從頭收
                    else if (bad_data)     next_state = S_IDLE;
                    else if (idx == LAST)  next_state = S_CHECK;
                end
            end
            S_CHECK: begin
                if (valid) next_state = is_start ? S_DATA : S_IDLE;
            end
            default: next_state = S_IDLE;
        endcase
    end

    // Block 3: 輸出與資料路徑
    always @(posedge clk) begin
        if (rst) begin
            idx   <= 7'd0;
            xsum  <= 6'd0;
            we    <= 1'b0;
            waddr <= 7'd0;
            wdata <= 6'd0;
            good  <= 1'b0;
            bad   <= 1'b0;
        end else begin
            we   <= 1'b0;
            good <= 1'b0;
            bad  <= 1'b0;
            if (valid) begin
                if (is_start) begin
                    if (state != S_IDLE) bad <= 1'b1;   // 上一幀沒收完
                    idx   <= 7'd0;
                    xsum  <= 6'd0;
                end else begin
                    case (state)
                        S_DATA: begin
                            if (bad_data) begin
                                bad <= 1'b1;
                            end else begin
                                we    <= 1'b1;
                                waddr <= idx;
                                wdata <= data[5:0];
                                xsum  <= xsum ^ data[5:0];
                                if (idx != LAST) idx <= idx + 7'd1;
                            end
                        end
                        S_CHECK: begin
                            if (data == {2'b00, xsum}) good <= 1'b1;
                            else                       bad  <= 1'b1;
                        end
                        default: ;                     // IDLE：等 0xFE
                    endcase
                end
            end
        end
    end

endmodule
