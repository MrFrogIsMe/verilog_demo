// frame_stats: 收幀的同時統計剪影，給 jump_detect 用。
//
// 跟著 frame_rx 的寫入（偶數位址 = 左邊界，奇數 = 右邊界，列 = 位址 / 2）累加：
//   count  剪影佔幾格（每列 右 - 左 + 1）
//   sum_y  每格的列號加總（重心列 = sum_y / count）
//   top    最上面有剪影的列，bottom 最下面的列（身高 = bottom - top + 1）
// 左右邊界不合法（> 39 或 左 > 右，含空列 0x3F）的列不算。
// 位址 0 是新一幀的開始，累加器歸零；好幀收完（good）才更新輸出並拉 valid 一個時脈，
// 壞幀的資料不會出現在輸出。
module frame_stats (
    input  wire        clk,
    input  wire        rst,
    input  wire        we,
    input  wire [6:0]  waddr,
    input  wire [5:0]  wdata,
    input  wire        good,
    input  wire        bad,        // 只為了介面完整；壞幀等下一幀位址 0 自然歸零
    output reg         valid,
    output reg  [11:0] count,
    output reg  [17:0] sum_y,
    output reg  [5:0]  top,
    output reg  [5:0]  bottom
);

    reg [5:0]  left;
    reg [11:0] acc_count;
    reg [17:0] acc_sum;
    reg [5:0]  acc_top, acc_bottom;
    reg        seen;

    wire [5:0]  row   = waddr[6:1];
    wire        ok    = (left <= 6'd39) && (wdata <= 6'd39) && (left <= wdata);
    wire [6:0]  width = {1'b0, wdata} - {1'b0, left} + 7'd1;
    wire [12:0] w_row = width * row;

    always @(posedge clk) begin
        if (rst) begin
            valid      <= 1'b0;
            count      <= 12'd0;
            sum_y      <= 18'd0;
            top        <= 6'd0;
            bottom     <= 6'd0;
            left       <= 6'h3F;
            acc_count  <= 12'd0;
            acc_sum    <= 18'd0;
            acc_top    <= 6'd0;
            acc_bottom <= 6'd0;
            seen       <= 1'b0;
        end else begin
            valid <= 1'b0;
            if (we) begin
                if (!waddr[0]) begin
                    left <= wdata;
                    if (waddr == 7'd0) begin
                        acc_count <= 12'd0;
                        acc_sum   <= 18'd0;
                        seen      <= 1'b0;
                    end
                end else if (ok) begin
                    acc_count  <= acc_count + width;
                    acc_sum    <= acc_sum + w_row;
                    acc_bottom <= row;
                    if (!seen) acc_top <= row;
                    seen       <= 1'b1;
                end
            end
            if (good) begin
                valid  <= 1'b1;
                count  <= acc_count;
                sum_y  <= acc_sum;
                top    <= seen ? acc_top    : 6'd0;
                bottom <= seen ? acc_bottom : 6'd0;
            end
        end
    end

endmodule
