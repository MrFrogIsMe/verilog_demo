`timescale 1ns/1ps

// Testbench: vga_test_top（vga_sync + pixel_test_gen 接起來）
// 跑兩張完整畫面：
//   第 1 張 mode 1（直條）：可見區每個像素都不是黑色，消隱區一律黑色。
//   第 2 張 mode 3（方塊）：方塊正好 32x32 = 1024 個紅色像素，且 frame_tick 讓它動了。
module tb_vga_test_top;

    reg        clk = 1'b0;
    reg  [1:0] KEY = 2'b00;                 // KEY0 按下 = reset
    reg  [9:0] SW  = 10'b0000000001;        // mode 1
    wire [3:0] VGA_R, VGA_G, VGA_B;
    wire       VGA_HS, VGA_VS;

    vga_test_top dut (
        .MAX10_CLK1_50(clk), .KEY(KEY), .SW(SW),
        .VGA_R(VGA_R), .VGA_G(VGA_G), .VGA_B(VGA_B),
        .VGA_HS(VGA_HS), .VGA_VS(VGA_VS)
    );

    always #10 clk = ~clk;

    wire [11:0] rgb = {VGA_R, VGA_G, VGA_B};
    wire        von = dut.u_sync.video_on;

    integer n = 0, errors = 0, tests = 0;
    integer blank_viol = 0, bars_nonblack = 0, sq_red = 0, sq_bg = 0;
    reg     monitor_en = 1'b0;

    always @(negedge clk) if (monitor_en && dut.u_sync.pix_tick) begin
        if (!von && rgb !== 12'h000) blank_viol = blank_viol + 1;
        if (n < 420000) begin
            if (von && rgb !== 12'h000) bars_nonblack = bars_nonblack + 1;
        end else begin
            if (von && rgb === 12'hF00) sq_red = sq_red + 1;
            if (von && rgb === 12'h008) sq_bg  = sq_bg + 1;
        end
        if (n == 419999) SW[1:0] = 2'd3;    // 第 1 張最後一個像素（消隱區）切到方塊模式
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
        @(negedge clk) KEY[0] = 1'b1;       // 放開 reset
        monitor_en = 1'b1;

        wait (n >= 840000);
        monitor_en = 1'b0;

        check(blank_viol == 0,           "blanking region always black");
        check(bars_nonblack == 307200,   "every visible bar pixel lit");
        check(sq_red == 1024,            "square is exactly 32x32");
        check(sq_bg == 307200 - 1024,    "rest of frame is background");

        repeat (4) @(posedge clk);
        check(dut.u_gen.sq_x === 10'd4,  "square moved 2 px per frame");

        if (errors == 0) $display("PASS: %0d checks over 2 frames, 0 errors", tests);
        else             $display("FAIL: %0d checks, %0d errors", tests, errors);
        $finish;
    end

endmodule
