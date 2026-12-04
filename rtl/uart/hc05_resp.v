// hc05_resp: 解讀 HC-05 的回覆，留下要顯示在六個七段顯示器上的字。
//
//   只收英文大寫和數字，最新的字在最右邊（chars[7:0]）。
//   ':' 清掉前面的字，所以 "+UART:115200,0,0" 會留下 115200。
//   之後遇到 ',' ')' 或 CR 就凍結畫面。
//   回覆裡出現 "OK" 立 ok 旗標，出現 "ER"（ERROR）立 error 旗標。
//   clear（送出新指令時）把畫面和旗標全部清掉。
module hc05_resp (
    input  wire        clk,
    input  wire        rst,
    input  wire        clear,
    input  wire        valid,
    input  wire [7:0]  data,
    output reg  [47:0] chars,
    output reg         ok,
    output reg         error
);

    reg       frozen;
    reg [7:0] prev;

    wire alnum = (data >= "0" && data <= "9") || (data >= "A" && data <= "Z");
    wire stop  = (data == ",") || (data == ")") || (data == 8'h0D);

    always @(posedge clk) begin
        if (rst || clear) begin
            chars  <= 48'd0;
            ok     <= 1'b0;
            error  <= 1'b0;
            frozen <= 1'b0;
            prev   <= 8'd0;
        end else if (valid) begin
            prev <= data;
            if (prev == "O" && data == "K") ok    <= 1'b1;
            if (prev == "E" && data == "R") error <= 1'b1;
            if (!frozen) begin
                if (data == ":")                chars  <= 48'd0;
                else if (stop && chars != 48'd0) frozen <= 1'b1;
                else if (alnum)                 chars  <= {chars[39:0], data};
            end
        end
    end

endmodule
