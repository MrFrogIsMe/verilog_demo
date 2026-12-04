// seg7_char: ASCII 字元 -> DE10-Lite 七段顯示（低電位有效，含小數點位元）
//
// 輸出 hex_n = {dp, g, f, e, d, c, b, a}，全部低電位點亮，dp 恆熄滅。
// 0x00 與不認得的字元顯示空白。
//
// 注意：七段顯示器畫不出 K、M、V、W、X、Z，這裡用近似圖形，
// 例如 X 畫成三條橫線、Z 與 2 相同、O 用小寫 o。顯示字母本來就受限。
module seg7_char (
    input  wire [7:0] ascii,
    output wire [7:0] hex_n
);

    reg [6:0] seg;   // 高電位點亮，順序 {g,f,e,d,c,b,a}

    always @(*) begin
        case (ascii)
            "0": seg = 7'b0111111;
            "1": seg = 7'b0000110;
            "2": seg = 7'b1011011;
            "3": seg = 7'b1001111;
            "4": seg = 7'b1100110;
            "5": seg = 7'b1101101;
            "6": seg = 7'b1111101;
            "7": seg = 7'b0000111;
            "8": seg = 7'b1111111;
            "9": seg = 7'b1101111;
            "A": seg = 7'b1110111;
            "B": seg = 7'b1111100;   // b
            "C": seg = 7'b0111001;
            "D": seg = 7'b1011110;   // d
            "E": seg = 7'b1111001;
            "F": seg = 7'b1110001;
            "G": seg = 7'b0111101;
            "H": seg = 7'b1110110;
            "I": seg = 7'b0110000;   // 左側兩段，避免和 1 混淆
            "J": seg = 7'b0011110;
            "K": seg = 7'b1110101;   // 近似
            "L": seg = 7'b0111000;
            "M": seg = 7'b0110111;   // 近似
            "N": seg = 7'b1010100;   // n
            "O": seg = 7'b1011100;   // o
            "P": seg = 7'b1110011;
            "Q": seg = 7'b1100111;
            "R": seg = 7'b1010000;   // r
            "S": seg = 7'b1101101;   // 與 5 相同
            "T": seg = 7'b1111000;   // t
            "U": seg = 7'b0111110;
            "V": seg = 7'b0011100;   // 近似
            "W": seg = 7'b1111110;   // 近似
            "X": seg = 7'b1001001;   // 近似：三條橫線
            "Y": seg = 7'b1101110;
            "Z": seg = 7'b1011011;   // 與 2 相同
            default: seg = 7'b0000000;
        endcase
    end

    assign hex_n = {1'b1, ~seg};

endmodule
