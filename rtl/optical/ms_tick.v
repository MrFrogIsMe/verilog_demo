// ms_tick: 每 1 毫秒產生 1 個時脈寬的脈衝。
// 接收機的所有時間都用毫秒量，計數器位元數少，也方便跟 T 的估計值比較。
module ms_tick #(
    parameter CLKS_PER_MS = 50_000      // 50 MHz 下 1 ms
)(
    input  wire clk,
    input  wire rst,
    output reg  tick
);

    reg [31:0] cnt;

    always @(posedge clk) begin
        if (rst) begin
            cnt  <= 32'd0;
            tick <= 1'b0;
        end else if (cnt == CLKS_PER_MS - 1) begin
            cnt  <= 32'd0;
            tick <= 1'b1;
        end else begin
            cnt  <= cnt + 32'd1;
            tick <= 1'b0;
        end
    end

endmodule
