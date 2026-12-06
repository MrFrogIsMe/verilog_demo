// ov7670_init: 開機時把 OV7670 設成 YUV、VGA 640x480，之後依需要鎖住或放開自動曝光。
//
//   開機等 WAIT 個時脈 -> 寫 0x12 = 0x80（軟體重置）-> 再等 WAIT -> 依序寫 REGS 表 -> 待命
//   待命時：unlock 脈衝寫 COM8 = 0xE7（自動曝光、增益、白平衡打開）
//           lock   脈衝寫 COM8 = 0xE0（關掉，停在目前的值）
//
// 背景相減要求每一幀亮度一致，所以拍背景前（KEY1 倒數開始）放開讓鏡頭適應房間，
// 倒數結束拍背景的那一刻鎖住，之後的畫面都用同一組曝光。
// 網頁版是每幀算整張的亮度中位數去抵消自動曝光，鏡頭模組可以直接鎖，FPGA 就不用做中位數。
//
//   S_WAIT0 -> S_SEND -> S_BUSY -> S_WAIT1（只在軟體重置後）-> S_SEND -> S_BUSY -> ... -> S_IDLE
//   S_IDLE --lock／unlock--> S_BUSY --寫完--> S_IDLE
//
// 狀態機分三塊：
//   Block 1 狀態暫存器    always @(posedge clk)，state <= next_state
//   Block 2 下一狀態邏輯  always @(*)，case (state)
//   Block 3 輸出邏輯      always @(posedge clk)，done、寫入要求、表的索引和等待計數器
module ov7670_init #(
    parameter        WAIT    = 2_500_000,   // 50 ms
    parameter        QUARTER = 125,
    parameter [7:0]  MVFP    = 8'h00        // 0x30 = 左右 + 上下翻轉（鏡頭倒著裝時用）
)(
    input  wire clk,
    input  wire rst,
    input  wire lock,
    input  wire unlock,
    output reg  done,        // 初始設定寫完
    output wire sioc,
    output wire siod_low
);

    localparam N_REGS = 9;

    // 暫存器表（位址, 值）。第 0 筆是軟體重置，寫完要多等一段時間。
    function [15:0] reg_at(input [3:0] i);
        case (i)
            4'd0: reg_at = {8'h12, 8'h80};   // COM7：軟體重置
            4'd1: reg_at = {8'h11, 8'h00};   // CLKRC：內部時脈 = XCLK（25 MHz，約 31 fps）
            4'd2: reg_at = {8'h12, 8'h00};   // COM7：YUV、VGA
            4'd3: reg_at = {8'h0C, 8'h00};   // COM3：不縮放
            4'd4: reg_at = {8'h3E, 8'h00};   // COM14：PCLK 不除頻
            4'd5: reg_at = {8'h3A, 8'h04};   // TSLB：輸出順序 Y U Y V（亮度在偶數 byte）
            4'd6: reg_at = {8'h40, 8'hC0};   // COM15：輸出範圍 00..FF
            4'd7: reg_at = {8'h1E, MVFP};    // MVFP：翻轉
            default: reg_at = {8'h13, 8'hE7};// COM8：自動曝光、增益、白平衡
        endcase
    endfunction

    localparam [2:0] S_WAIT0 = 3'd0, S_SEND = 3'd1, S_BUSY = 3'd2, S_WAIT1 = 3'd3, S_IDLE = 3'd4;

    reg  [2:0]  state, next_state;
    reg  [3:0]  idx;
    reg  [31:0] cnt;
    reg         w_start;
    reg  [15:0] w_word;
    reg         pend_lock, pend_unlock, extra;
    wire        w_busy;

    wire wait_end = (cnt == WAIT - 1);
    wire w_done   = !w_busy && !w_start;     // 這一筆寫完了
    wire pending  = pend_lock || pend_unlock;

    sccb_write #(.QUARTER(QUARTER)) u_w (
        .clk(clk), .rst(rst), .start(w_start), .addr(w_word[15:8]), .data(w_word[7:0]),
        .busy(w_busy), .sioc(sioc), .siod_low(siod_low));

    // Block 1: 狀態暫存器
    always @(posedge clk) begin
        if (rst) state <= S_WAIT0;
        else     state <= next_state;
    end

    // Block 2: 下一狀態邏輯
    always @(*) begin
        next_state = state;
        case (state)
            S_WAIT0: begin
                if (wait_end) next_state = S_SEND;
            end
            S_SEND: begin
                next_state = S_BUSY;
            end
            S_BUSY: begin
                if (w_done) begin
                    if (extra)                    next_state = S_IDLE;    // 執行完一個鎖／放開
                    else if (idx == 4'd0)         next_state = S_WAIT1;   // 重置後再等
                    else if (idx == N_REGS - 1)   next_state = S_IDLE;    // 表寫完
                    else                          next_state = S_SEND;
                end
            end
            S_WAIT1: begin
                if (wait_end) next_state = S_SEND;
            end
            S_IDLE: begin
                if (pending) next_state = S_BUSY;
            end
            default: next_state = S_IDLE;
        endcase
    end

    // Block 3: 輸出邏輯（done、寫入要求與計數器）
    always @(posedge clk) begin
        if (rst) begin
            idx         <= 4'd0;
            cnt         <= 32'd0;
            w_start     <= 1'b0;
            w_word      <= 16'd0;
            done        <= 1'b0;
            pend_lock   <= 1'b0;
            pend_unlock <= 1'b0;
            extra       <= 1'b0;
        end else begin
            w_start <= 1'b0;
            // 後到的要求蓋掉先到的：最後一次按的才算
            if (lock)        begin pend_lock <= 1'b1; pend_unlock <= 1'b0; end
            else if (unlock) begin pend_unlock <= 1'b1; pend_lock <= 1'b0; end

            case (state)
                S_WAIT0, S_WAIT1: begin
                    cnt <= wait_end ? 32'd0 : cnt + 32'd1;
                end
                S_SEND: begin
                    w_word  <= reg_at(idx);
                    w_start <= 1'b1;
                    extra   <= 1'b0;
                end
                S_BUSY: if (w_done && !extra) begin
                    if (idx == N_REGS - 1) done <= 1'b1;
                    else                   idx  <= idx + 4'd1;
                end
                S_IDLE: if (pending) begin
                    w_word      <= {8'h13, pend_lock ? 8'hE0 : 8'hE7};
                    w_start     <= 1'b1;
                    extra       <= 1'b1;
                    pend_lock   <= lock;              // 同一個時脈又來的要求留著
                    pend_unlock <= unlock && !lock;
                end
                default: ;
            endcase
        end
    end

endmodule
