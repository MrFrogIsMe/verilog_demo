// text_buffer: 保留最近 5 個字元的移位暫存器。最新字元在最低位元組。
// 之後顯示層從七段換成 VGA 時，這個 module 可以直接沿用（改寬度即可）。
module text_buffer (
    input  wire        clk,
    input  wire        rst,
    input  wire        push,
    input  wire [7:0]  char_in,
    output reg  [39:0] chars      // chars[7:0] 最新，chars[39:32] 最舊
);

    always @(posedge clk) begin
        if (rst)       chars <= 40'd0;
        else if (push) chars <= {chars[31:0], char_in};
    end

endmodule
