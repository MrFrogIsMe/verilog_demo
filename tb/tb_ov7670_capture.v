`timescale 1ns/1ps

// Testbench: ov7670_capture + dual_clock_ram，接 ov7670_model。
// 縮小的設定：每格 2x2（LOG2_CELL = 1），裁切 x = 5..84，畫面 90x124。
// 檢查 2400 格的縮圖都等於「每格中間那列、橫向 2 個亮度的平均」，人的方塊寫在對的格子，
// 每張畫面 frame_tgl 變一次，y_odd = 1 時取到的是色度（0x80）。
module tb_ov7670_capture;

    localparam LOG2 = 1, CELL = 2, X0 = 5;

    wire       pclk, vsync, href;
    wire [7:0] d;
    reg        person_on = 1'b0;
    reg        y_odd = 1'b0;

    ov7670_model #(.W(90), .H(124)) cam (
        .pclk(pclk), .vsync(vsync), .href(href), .d(d),
        .person_on(person_on), .p_left(10'd30), .p_top(10'd20), .p_w(10'd12), .p_h(10'd60), .p_y(8'd230));

    wire        we, tgl;
    wire [11:0] waddr;
    wire [7:0]  wdata;

    ov7670_capture #(.LOG2_CELL(LOG2), .CROP_X0(X0)) dut (
        .pclk(pclk), .vsync(vsync), .href(href), .d(d), .y_odd(y_odd),
        .we(we), .waddr(waddr), .wdata(wdata), .frame_tgl(tgl));

    reg         clk = 1'b0;
    reg  [11:0] raddr = 12'd0;
    wire [7:0]  rdata;
    always #10 clk = ~clk;

    dual_clock_ram ram (.wclk(pclk), .we(we), .waddr(waddr), .wdata(wdata),
                        .rclk(clk), .raddr(raddr), .rdata(rdata));

    integer tgl_changes = 0;
    reg tgl_d = 1'b0;
    always @(posedge clk) begin tgl_d <= tgl; if (tgl !== tgl_d) tgl_changes = tgl_changes + 1; end

    integer errors = 0, tests = 0;
    task check(input ok, input [8*48-1:0] msg);
        begin
            tests = tests + 1;
            if (!ok) begin errors = errors + 1; $display("FAIL: %0s", msg); end
        end
    endtask

    // 預期的一格：第 (row*2 + 1) 列，x = X0 + col*2 和下一個的平均
    function [7:0] expect_cell(input integer row, input integer col);
        integer y, x, a, b;
        begin
            y = row * CELL + CELL / 2;
            x = X0 + col * CELL;
            a = cam.luma(x, y);        // 先存成 integer，相加才不會在 8 位元溢位
            b = cam.luma(x + 1, y);
            expect_cell = (a + b) >> 1;
        end
    endfunction

    integer r, c, bad, cnt_frames;
    task compare_all(output integer nbad);
        begin
            nbad = 0;
            for (r = 0; r < 60; r = r + 1)
                for (c = 0; c < 40; c = c + 1) begin
                    @(negedge clk) raddr = r * 40 + c;
                    @(negedge clk);
                    if (rdata !== expect_cell(r, c)) begin
                        if (nbad < 4) $display("  cell %0d,%0d: %0d, expected %0d", r, c, rdata, expect_cell(r, c));
                        nbad = nbad + 1;
                    end
                end
        end
    endtask

    task wait_frames(input integer n);
        integer f0;
        begin f0 = cam.frames; wait (cam.frames == f0 + n); end
    endtask

    initial begin
        $dumpfile("tb_ov7670_capture.vcd");
        $dumpvars(0, tb_ov7670_capture);

        wait_frames(2);
        compare_all(bad);
        check(bad == 0, "2400 cells match the background averages");

        person_on = 1'b1;
        wait_frames(2);
        compare_all(bad);
        check(bad == 0, "cells match with the person block");
        @(negedge clk) raddr = 20 * 40 + 14;   // 第 41 列、x = 33..34，在方塊裡
        @(negedge clk);
        check(rdata == 8'd230, "person cell is bright");

        wait_frames(1);              // 剛好在一張結束時歸零，下一張的 VSYNC 還沒到
        tgl_changes = 0;
        wait_frames(3);
        if (tgl_changes != 3) $display("  tgl changes %0d", tgl_changes);
        check(tgl_changes == 3, "frame_tgl flips once per frame");

        y_odd = 1'b1;
        wait_frames(2);
        @(negedge clk) raddr = 12'd5;
        @(negedge clk);
        check(rdata == 8'h80, "y_odd picks the chroma byte instead");

        if (errors == 0) $display("PASS: %0d checks, 0 errors", tests);
        else             $display("FAIL: %0d checks, %0d errors", tests, errors);
        $finish;
    end

    initial begin #200_000_000; $display("FAIL: timeout"); $finish; end

endmodule
