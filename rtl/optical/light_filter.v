// light_filter: 光感測模組輸出的同步與毛刺過濾。
//
// 光敏模組的數位輸出會有雜訊與不乾淨的邊緣，所以不能直接拿來量時間。
// 這裡先過兩級同步（外部訊號是非同步的），再要求新的電位連續穩定 MIN_CYCLES
// 個時脈才採用，短於這個時間的脈衝（不論亮或暗）都當作雜訊丟掉。
//
// invert = 1 時把電位反過來。不同的模組有的亮時輸出高、有的亮時輸出低，
// 用開關對到「螢幕亮的時候 light = 1」即可。
module light_filter #(
    parameter MIN_CYCLES = 500_000      // 50 MHz 下 10 ms
)(
    input  wire clk,
    input  wire rst,
    input  wire light_raw,
    input  wire invert,
    output reg  light                   // 1 = 亮（已濾波）
);

    reg [1:0]  sync;
    reg [31:0] cnt;
    wire       level = sync[1] ^ invert;

    always @(posedge clk) begin
        if (rst) begin
            sync  <= 2'b00;
            cnt   <= 32'd0;
            light <= 1'b0;
        end else begin
            sync <= {sync[0], light_raw};
            if (level == light) begin
                cnt <= 32'd0;                       // 沒有變化
            end else if (cnt == MIN_CYCLES - 1) begin
                light <= level;                     // 變化持續夠久，才採用
                cnt   <= 32'd0;
            end else begin
                cnt <= cnt + 32'd1;
            end
        end
    end

endmodule
