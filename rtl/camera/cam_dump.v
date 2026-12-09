// cam_dump: 除錯用。把鏡頭的縮圖和一列原始 byte 用 UART 一直傳出去（藍牙模組 -> 電腦網頁）。
//
// 一包的內容（長度固定）：
//   0xA5 0x5A  標頭
//   GRID 個 byte  縮圖（40 x 60 的亮度，由上往下、每列由左往右，沒有翻轉）
//   RAW  個 byte  鏡頭送來的某一列的原始 byte
// 網頁看到標頭後收滿 GRID + RAW 個 byte；下一包的標頭沒有出現在預期位置就丟掉重找。
//
// 流程：WAIT（原始 RAM 自由寫入）-> SETTLE（hold = 1，等 RAM 在畫面邊界凍結）->
//       標頭 -> 縮圖 -> 原始 byte（hold 一直是 1）-> 回 WAIT。
// 縮圖 RAM 一直在寫，傳的時候可能中間換了一張畫面（上半張新、下半張舊），看靜止畫面沒影響。
//
// 每個 byte：ADDR（位址給 RAM，讀取晚一拍）-> FIRE（傳送器空了就送）-> GAP（等 busy 升起）。
module cam_dump #(
    parameter GRID    = 2400,
    parameter RAW     = 1024,
    parameter WAIT_W  = 22              // WAIT、SETTLE 各等 2^WAIT_W 個時脈（約 84 ms，要超過一張畫面）
)(
    input  wire        clk,
    input  wire        rst,
    input  wire        en,
    input  wire        tx_busy,
    output wire        tx_start,
    output wire [7:0]  tx_data,
    output reg  [11:0] grid_addr,
    input  wire [7:0]  grid_data,
    output reg  [11:0] raw_addr,
    input  wire [7:0]  raw_data,
    output wire        hold
);

    localparam S_IDLE   = 3'd0,
               S_WAIT   = 3'd1,
               S_SETTLE = 3'd2,
               S_HDR    = 3'd3,
               S_GRID   = 3'd4,
               S_RAW    = 3'd5;

    localparam P_ADDR = 2'd0, P_FIRE = 2'd1, P_GAP = 2'd2;

    reg [2:0]  state, next_state;
    reg [1:0]  ph;
    reg [WAIT_W-1:0] wcnt;
    reg [11:0] idx;

    wire wait_done = (wcnt == {WAIT_W{1'b1}});
    wire last_hdr  = (idx == 12'd1);
    wire last_grid = (idx == GRID - 1);
    wire last_raw  = (idx == RAW - 1);
    wire sending   = (state == S_HDR) || (state == S_GRID) || (state == S_RAW);
    wire byte_sent = sending && (ph == P_FIRE) && !tx_busy;   // 這一拍把一個 byte 交給傳送器

    // Block 1: 狀態暫存器
    always @(posedge clk) begin
        if (rst) state <= S_IDLE;
        else     state <= next_state;
    end

    // Block 2: 下一狀態邏輯
    always @(*) begin
        next_state = state;
        if (!en) next_state = S_IDLE;
        else case (state)
            S_IDLE:   next_state = S_WAIT;
            S_WAIT:   if (wait_done) next_state = S_SETTLE;
            S_SETTLE: if (wait_done) next_state = S_HDR;
            S_HDR:    if (byte_sent && last_hdr)  next_state = S_GRID;
            S_GRID:   if (byte_sent && last_grid) next_state = S_RAW;
            S_RAW:    if (byte_sent && last_raw)  next_state = S_WAIT;
            default:  next_state = S_IDLE;
        endcase
    end

    // Block 3: 輸出邏輯
    assign hold     = (state == S_SETTLE) || (state == S_HDR) || (state == S_GRID) || (state == S_RAW);
    assign tx_start = byte_sent;
    assign tx_data  = (state == S_HDR)  ? (idx[0] ? 8'h5A : 8'hA5) :
                      (state == S_GRID) ? grid_data : raw_data;

    always @(posedge clk) begin
        if (rst || state == S_IDLE || next_state != state) begin
            wcnt      <= {WAIT_W{1'b0}};
            idx       <= 12'd0;
            ph        <= P_ADDR;
            grid_addr <= 12'd0;
            raw_addr  <= 12'd0;
        end else begin
            wcnt <= wcnt + 1'b1;
            case (ph)
                P_ADDR: ph <= P_FIRE;
                P_FIRE: if (!tx_busy) begin
                    ph        <= P_GAP;
                    idx       <= idx + 12'd1;
                    grid_addr <= idx + 12'd1;
                    raw_addr  <= idx + 12'd1;
                end
                default: ph <= P_ADDR;
            endcase
        end
    end

endmodule
