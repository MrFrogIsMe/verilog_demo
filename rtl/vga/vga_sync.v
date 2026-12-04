// vga_sync: VGA 640x480 @ 60 Hz 時序產生器
//
// 螢幕自己從左到右、從上到下掃描；這個 module 只負責數「現在掃到哪裡」，
// 並在對的位置拉低 hsync / vsync。後面的畫面產生器（pixel_gen）看 x、y
// 決定這個位置該是什麼顏色，video_on 為 0 的時候（消隱區）顏色必須輸出黑色。
//
//            可見區  前沿  同步  後沿   總計
//   水平 x     640    16    96    48    800 個像素
//   垂直 y     480    10     2    33    525 行
//   同步脈衝低電位有效。60 Hz = 25 MHz / (800 x 525) ≈ 59.5 Hz
//
// 像素時脈 25 MHz 不另外做時脈，而是用 50 MHz 的「致能脈衝」（pix_tick，每 2 個
// 時脈出現 1 次），所有暫存器都還在同一個 clk 下，才是正確的同步設計。
module vga_sync (
    input  wire       clk,         // 50 MHz
    input  wire       rst,         // 同步 reset，高電位有效
    output wire       pix_tick,    // 每個像素 1 個時脈寬，25 MHz 致能
    output reg        hsync,       // 低電位有效
    output reg        vsync,       // 低電位有效
    output wire       video_on,    // 1 = 目前在可見區 (x < 640 且 y < 480)
    output wire [9:0] x,           // 0..799，影像在 0..639
    output wire [9:0] y,           // 0..524，影像在 0..479
    output wire       frame_tick   // 每張畫面最後一個像素 1 個時脈，做動畫更新用
);

    localparam H_VISIBLE = 640, H_FRONT = 16, H_SYNC = 96, H_BACK = 48;
    localparam V_VISIBLE = 480, V_FRONT = 10, V_SYNC = 2,  V_BACK = 33;

    localparam H_TOTAL      = H_VISIBLE + H_FRONT + H_SYNC + H_BACK;   // 800
    localparam V_TOTAL      = V_VISIBLE + V_FRONT + V_SYNC + V_BACK;   // 525
    localparam H_SYNC_START = H_VISIBLE + H_FRONT;                     // 656
    localparam H_SYNC_END   = H_SYNC_START + H_SYNC;                   // 752
    localparam V_SYNC_START = V_VISIBLE + V_FRONT;                     // 490
    localparam V_SYNC_END   = V_SYNC_START + V_SYNC;                   // 492

    // 50 MHz -> 25 MHz 致能：每個時脈翻轉一次
    reg tick;
    always @(posedge clk) begin
        if (rst) tick <= 1'b0;
        else     tick <= ~tick;
    end
    assign pix_tick = tick;

    reg [9:0] h_count, v_count;

    wire h_end = (h_count == H_TOTAL - 1);
    wire v_end = (v_count == V_TOTAL - 1);

    // 下一個像素的座標
    wire [9:0] h_next = h_end ? 10'd0 : h_count + 10'd1;
    wire [9:0] v_next = h_end ? (v_end ? 10'd0 : v_count + 10'd1) : v_count;

    // 同步訊號用「下一個座標」算好再存進暫存器，
    // 這樣它和 h_count / v_count 同一個時脈邊緣更新，不會有毛刺，也不會慢一拍。
    always @(posedge clk) begin
        if (rst) begin
            h_count <= 10'd0;
            v_count <= 10'd0;
            hsync   <= 1'b1;
            vsync   <= 1'b1;
        end else if (tick) begin
            h_count <= h_next;
            v_count <= v_next;
            hsync   <= ~(h_next >= H_SYNC_START && h_next < H_SYNC_END);
            vsync   <= ~(v_next >= V_SYNC_START && v_next < V_SYNC_END);
        end
    end

    assign x          = h_count;
    assign y          = v_count;
    assign video_on   = (h_count < H_VISIBLE) && (v_count < V_VISIBLE);
    assign frame_tick = tick && h_end && v_end;

endmodule
