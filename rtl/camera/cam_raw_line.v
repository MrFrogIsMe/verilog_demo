// cam_raw_line: 除錯用。在鏡頭時脈底下，把每張畫面第 LINE 列的前 N 個原始 byte 存進 RAM。
//
// 用來看鏡頭送來的原始資料（Y U Y V 有沒有交替、哪一位元卡死、有沒有掉 byte）。
// hold 拉高時在下一個 VSYNC 上升緣凍結：RAM 裡留下完整的一張畫面的那一列，
// 50 MHz 那邊可以慢慢讀。hold 放開後下一張就會重新寫入。
module cam_raw_line #(
    parameter LINE = 240,
    parameter N    = 1024
)(
    input  wire        pclk,
    input  wire        vsync,
    input  wire        href,
    input  wire [7:0]  d,
    input  wire        hold,        // 非同步（50 MHz 那邊），這裡自己同步
    output reg         we,
    output reg  [11:0] waddr,
    output reg  [7:0]  wdata
);

    reg       vs_q, vs_qq, hr_q, hr_qq, hold_l;
    reg [7:0] d_q;
    reg [1:0] hs;
    reg [9:0] ln;
    reg [11:0] bx;

    initial begin
        vs_q = 1'b0; vs_qq = 1'b0; hr_q = 1'b0; hr_qq = 1'b0; hold_l = 1'b0; d_q = 8'd0;
        hs = 2'b00; ln = 10'd0; bx = 12'd0; we = 1'b0; waddr = 12'd0; wdata = 8'd0;
    end

    always @(posedge pclk) begin
        vs_q  <= vsync;
        vs_qq <= vs_q;
        hr_q  <= href;
        hr_qq <= hr_q;
        d_q   <= d;
        hs    <= {hs[0], hold};
        we    <= 1'b0;

        if (vs_q && !vs_qq) hold_l <= hs[1];            // 只在畫面邊界改變凍結狀態

        if (vs_q)                ln <= 10'd0;
        else if (hr_qq && !hr_q) ln <= ln + 10'd1;      // 一列結束

        bx <= hr_q ? bx + 12'd1 : 12'd0;

        if (hr_q && ln == LINE && bx < N && !hold_l) begin
            we    <= 1'b1;
            waddr <= bx;
            wdata <= d_q;
        end
    end

endmodule
