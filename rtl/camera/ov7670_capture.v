// ov7670_capture: 在鏡頭的像素時脈（PCLK）底下收像素，縮成 40x60 的亮度圖寫進雙時脈 RAM。
//
// OV7670 設成 YUV、VGA：每列 640 個像素、1280 個 byte（Y U Y V ...），HREF 高的時候是有效的一列，
// VSYNC 高是兩張畫面之間。資料在 PCLK 下降緣換、上升緣讀。
//
// 縮圖（和網頁一樣取中間 2:3 的直條，人站著才放得進去）：
//   每格 CELL x CELL 個像素（CELL = 2^LOG2_CELL，VGA 用 8），只取每格中間那一列，
//   橫向 CELL 個亮度相加再右移，就是這一格的亮度。
//   橫向只取 x = CROP_X0 .. CROP_X0 + 40 x CELL - 1（VGA：160..479），縱向 60 格（480 列）。
//   位址 = 格列 x 40 + 格欄，和 frame_rx 的列順序一樣由上往下。
//
// 每張畫面結束（VSYNC 升起）把 frame_tgl 反相，50 MHz 那邊看到變化就知道有新的一張。
// 50 MHz 那邊掃一張只要約 0.1 ms，VSYNC 之後到下一張第一列還有約 1 ms 的空白，不會讀到寫一半的圖。
//
// y_odd：亮度在奇數 byte（U Y V Y 順序）時設 1。鏡頭設定照理是偶數，接好線若畫面亂掉用 SW7 試另一邊。
module ov7670_capture #(
    parameter LOG2_CELL = 3,
    parameter CROP_X0   = 160
)(
    input  wire        pclk,
    input  wire        vsync,
    input  wire        href,
    input  wire [7:0]  d,
    input  wire        y_odd,       // 非同步（開關），這裡自己同步
    output reg         we,
    output reg  [11:0] waddr,
    output reg  [7:0]  wdata,
    output reg         frame_tgl
);

    localparam CELL = 1 << LOG2_CELL;
    localparam CROP_W = 40 * CELL;

    // 腳位先存一拍，之後都用存起來的值
    reg       vs_q, vs_qq, hr_q, hr_qq;
    reg [7:0] d_q;
    reg [1:0] yo_sync;

    reg [10:0] bx;       // 這一列的第幾個 byte
    reg [9:0]  ln;       // 第幾列
    reg [LOG2_CELL+7:0] acc;

    initial begin
        vs_q = 1'b0; vs_qq = 1'b0; hr_q = 1'b0; hr_qq = 1'b0; d_q = 8'd0; yo_sync = 2'b00;
        bx = 11'd0; ln = 10'd0; acc = 0; we = 1'b0; waddr = 12'd0; wdata = 8'd0; frame_tgl = 1'b0;
    end

    wire [9:0]  px      = bx[10:1];
    wire        is_y    = hr_q && (bx[0] == yo_sync[1]);
    wire [9:0]  rel     = px - CROP_X0;
    wire        in_crop = (px >= CROP_X0) && (px < CROP_X0 + CROP_W);
    wire [5:0]  col     = rel[LOG2_CELL+5:LOG2_CELL];
    wire [LOG2_CELL-1:0] pos = rel[LOG2_CELL-1:0];
    wire [9:0]  row_l   = ln >> LOG2_CELL;
    wire [5:0]  row     = row_l[5:0];
    wire        mid_ln  = (ln[LOG2_CELL-1:0] == CELL / 2) && (row_l < 10'd60);
    wire [LOG2_CELL+7:0] sum = acc + d_q;
    wire [11:0] addr    = {row, 5'd0} + {2'd0, row, 3'd0} + {6'd0, col};   // row * 40 + col

    always @(posedge pclk) begin
        vs_q    <= vsync;
        vs_qq   <= vs_q;
        hr_q    <= href;
        hr_qq   <= hr_q;
        d_q     <= d;
        yo_sync <= {yo_sync[0], y_odd};
        we      <= 1'b0;

        if (vs_q)               ln <= 10'd0;
        else if (hr_qq && !hr_q) ln <= ln + 10'd1;          // 一列結束

        bx <= hr_q ? bx + 11'd1 : 11'd0;

        if (is_y && in_crop && mid_ln) begin
            acc <= (pos == 0) ? {{LOG2_CELL{1'b0}}, d_q} : sum;
            if (pos == CELL - 1) begin
                we    <= 1'b1;
                waddr <= addr;
                wdata <= sum[LOG2_CELL+7:LOG2_CELL];
            end
        end

        if (vs_q && !vs_qq) frame_tgl <= ~frame_tgl;
    end

endmodule
