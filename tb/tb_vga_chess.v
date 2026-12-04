`timescale 1ns/1ps

// Testbench: vga_chess_top
// 兩張完整畫面逐像素比對，參考值用除法算（和設計的寫法不同）。
//   第 1 張 SW0 = 0：8x8 滿版，格子 80x60
//   第 2 張 SW0 = 1：正方形格子 80x80（8x6）
//   另外檢查 reset 後座標歸零、消隱區全黑。
module tb_vga_chess;

    localparam FRAME = 800 * 525;
    localparam LIGHT = 12'hEDB, DARK = 12'h853;

    reg        clk = 1'b0;
    reg  [0:0] KEY = 1'b0;                  // KEY0 按下 = reset
    reg  [0:0] SW  = 1'b0;
    wire [3:0] VGA_R, VGA_G, VGA_B;
    wire       VGA_HS, VGA_VS;

    vga_chess_top dut (
        .MAX10_CLK1_50(clk), .KEY(KEY), .SW(SW),
        .VGA_R(VGA_R), .VGA_G(VGA_G), .VGA_B(VGA_B),
        .VGA_HS(VGA_HS), .VGA_VS(VGA_VS));

    always #10 clk = ~clk;

    wire [11:0] rgb = {VGA_R, VGA_G, VGA_B};

    integer n = 0, errors = 0, tests = 0;
    integer bad_full = 0, bad_square = 0, bad_blank = 0, lit_light = 0;
    integer px, py, cell_h;
    reg [11:0] want;
    reg        monitor_en = 1'b0;

    always @(negedge clk) if (monitor_en && dut.u_sync.pix_tick && n < 2 * FRAME) begin
        px     = dut.u_sync.x;
        py     = dut.u_sync.y;
        cell_h = SW[0] ? 80 : 60;
        if (px >= 640 || py >= 480) begin
            if (rgb !== 12'h000) bad_blank = bad_blank + 1;
        end else begin
            want = (((px / 80) + (py / cell_h)) % 2 == 0) ? LIGHT : DARK;
            if (rgb !== want) begin
                if (SW[0]) bad_square = bad_square + 1;
                else       bad_full   = bad_full + 1;
            end
            if (n < FRAME && rgb === LIGHT) lit_light = lit_light + 1;
        end
        if (n == FRAME - 1) SW[0] = 1'b1;   // 第 1 張最後一個像素（消隱區）切換
        n = n + 1;
    end

    task check(input ok, input [8*36-1:0] msg);
        begin
            tests = tests + 1;
            if (!ok) begin errors = errors + 1; $display("FAIL: %0s", msg); end
        end
    endtask

    initial begin
        repeat (6) @(posedge clk);
        check(dut.u_sync.x === 10'd0 && dut.u_sync.y === 10'd0, "reset holds position at 0,0");
        @(negedge clk) KEY[0] = 1'b1;       // 放開 reset
        monitor_en = 1'b1;

        wait (n >= 2 * FRAME);

        check(bad_full == 0,           "8x8 full screen pixels match");
        check(bad_square == 0,         "square-cell mode pixels match");
        check(bad_blank == 0,          "blanking region always black");
        check(lit_light == 307200 / 2, "half of 8x8 board is light");

        if (errors == 0) $display("PASS: %0d checks over 2 frames, 0 errors", tests);
        else             $display("FAIL: %0d checks, %0d errors", tests, errors);
        $finish;
    end

endmodule
