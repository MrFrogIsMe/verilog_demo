// button_cond: 按鍵整形。同步 -> 去彈跳 -> 每次「按下」只輸出 1 個時脈的脈衝。
// DE10-Lite 的 KEY 是低電位有效（放開 = 1，按下 = 0）。
module button_cond #(
    parameter DEBOUNCE_CYCLES = 500_000   // 50 MHz 下約 10 ms
)(
    input  wire clk,
    input  wire rst,
    input  wire btn_n,      // 原始按鍵，低電位有效
    output reg  pressed     // 按下瞬間 1 個時脈高電位
);

    reg [1:0]  sync;        // 兩級同步，避免亞穩態
    reg        stable;      // 去彈跳後的按鍵狀態（1 = 按下）
    reg [31:0] cnt;

    wire raw = ~sync[1];    // 1 = 目前讀到按下

    always @(posedge clk) begin
        if (rst) begin
            sync    <= 2'b11;
            stable  <= 1'b0;
            cnt     <= 32'd0;
            pressed <= 1'b0;
        end else begin
            sync    <= {sync[0], btn_n};
            pressed <= 1'b0;
            if (raw == stable) begin
                cnt <= 32'd0;                    // 沒變化，重新計
            end else if (cnt == DEBOUNCE_CYCLES - 1) begin
                stable <= raw;                   // 變化持續夠久，才算數
                cnt    <= 32'd0;
                if (raw) pressed <= 1'b1;        // 只在按下時發脈衝
            end else begin
                cnt <= cnt + 32'd1;
            end
        end
    end

endmodule
