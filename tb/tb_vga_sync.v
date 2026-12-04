`timescale 1ns/1ps

// Testbench: vga_sync（640x480 @ 60 Hz）
// 規格數字全部直接寫在這裡，和 DUT 內的 localparam 互相獨立：
//   水平 640 + 16 + 96 + 48 = 800 像素，同步脈衝在 x = 656..751
//   垂直 480 + 10 +  2 + 33 = 525 行，  同步脈衝在 y = 490..491
//   兩個同步訊號都是低電位有效；一個像素 = 2 個 50 MHz 時脈
// 跑完整兩張畫面（2 x 420000 個像素），逐像素檢查。
module tb_vga_sync;

    reg  clk = 1'b0;
    reg  rst = 1'b1;
    wire pix_tick, hsync, vsync, video_on, frame_tick;
    wire [9:0] x, y;

    vga_sync dut (
        .clk(clk), .rst(rst), .pix_tick(pix_tick),
        .hsync(hsync), .vsync(vsync), .video_on(video_on),
        .x(x), .y(y), .frame_tick(frame_tick)
    );

    always #10 clk = ~clk;            // 50 MHz

    integer errors = 0;
    integer tests  = 0;
    integer n      = 0;               // 已取樣的像素數
    integer clks   = 0;
    integer last_clk = 0;

    integer last_h_fall = -1, h_fall = -1, v_fall = -1;
    integer h_falls = 0, h_rises = 0, v_falls = 0, v_rises = 0;
    integer frames = 0, on_count = 0, max_x = 0, max_y = 0;
    reg     prev_h = 1'b1, prev_v = 1'b1;
    reg     monitor_en = 1'b0;

    task fail(input [8*40-1:0] msg);
        begin
            errors = errors + 1;
            if (errors <= 10)
                $display("FAIL: %0s (x=%0d y=%0d n=%0d)", msg, x, y, n);
        end
    endtask

    task check(input ok, input [8*40-1:0] msg);
        begin
            tests = tests + 1;
            if (!ok) fail(msg);
        end
    endtask

    always @(posedge clk) clks <= clks + 1;

    // 每個像素只在 pix_tick 為 1 時取樣一次（取下降緣，避開時脈邊緣競爭）
    always @(negedge clk) if (monitor_en && pix_tick) begin
        if (n > 0 && (clks - last_clk) != 2) fail("pix_tick not every 2 clocks");
        last_clk = clks;

        if (video_on !== (x < 640 && y < 480)) fail("video_on wrong");
        if (video_on) on_count = on_count + 1;
        if (x > max_x) max_x = x;
        if (y > max_y) max_y = y;

        if (prev_h && !hsync) begin                      // hsync 下降
            h_falls = h_falls + 1;
            if (x !== 10'd656) fail("hsync falls at wrong x");
            if (last_h_fall >= 0 && (n - last_h_fall) != 800) fail("hsync period != 800");
            last_h_fall = n; h_fall = n;
        end
        if (!prev_h && hsync) begin                      // hsync 上升
            h_rises = h_rises + 1;
            if (x !== 10'd752)        fail("hsync rises at wrong x");
            if ((n - h_fall) != 96)   fail("hsync width != 96");
        end

        if (prev_v && !vsync) begin                      // vsync 下降
            v_falls = v_falls + 1;
            if (y !== 10'd490 || x !== 10'd0) fail("vsync falls at wrong y");
            v_fall = n;
        end
        if (!prev_v && vsync) begin                      // vsync 上升
            v_rises = v_rises + 1;
            if (y !== 10'd492 || x !== 10'd0) fail("vsync rises at wrong y");
            if ((n - v_fall) != 1600)         fail("vsync width != 2 lines");
        end

        if (frame_tick) begin
            frames = frames + 1;
            if (x !== 10'd799 || y !== 10'd524) fail("frame_tick not on last pixel");
        end

        prev_h = hsync; prev_v = vsync;
        n = n + 1;
    end

    // 波形只存兩段：前兩行（看 hsync），和 vsync 前後（看 vsync）
    initial begin
        $dumpfile("tb_vga_sync.vcd");
        $dumpvars(0, tb_vga_sync);
        #(20 * 3300)            $dumpoff;
        #(20 * (780000 - 3300)) $dumpon;
        #(20 * 12000)           $dumpoff;
    end

    initial begin
        repeat (4) @(posedge clk);
        @(negedge clk) rst = 1'b0;

        // reset 剛放開：計數歸零，同步訊號在非作用狀態
        check(x === 10'd0 && y === 10'd0,  "counters zero after reset");
        check(hsync === 1'b1 && vsync === 1'b1, "sync idle high after reset");
        monitor_en = 1'b1;

        wait (n >= 840000);              // 剛好兩張畫面
        monitor_en = 1'b0;

        check(h_falls == 1050 && h_rises == 1050, "525 hsync pulses per frame");
        check(v_falls == 2    && v_rises == 2,    "one vsync pulse per frame");
        check(frames == 2,                        "one frame_tick per frame");
        check(on_count == 614400,                 "640x480 visible per frame");
        check(max_x == 799 && max_y == 524,       "counter ranges 800 x 525");
        check(errors == 0,                        "no per-pixel violations");

        // 畫面跑到一半 reset：回到左上角，同步訊號回到非作用狀態
        @(negedge clk) rst = 1'b1;
        repeat (3) @(posedge clk);
        @(negedge clk);
        check(x === 10'd0 && y === 10'd0,         "reset mid-frame -> (0,0)");
        check(hsync === 1'b1 && vsync === 1'b1,   "reset mid-frame -> sync idle");
        check(video_on === 1'b1,                  "(0,0) is visible");
        rst = 1'b0;
        repeat (10) @(posedge clk);
        check(x !== 10'd0 && x < 10'd8,           "resumes counting after reset");

        if (errors == 0) $display("PASS: %0d checks over 2 frames, 0 errors", tests);
        else             $display("FAIL: %0d checks, %0d errors", tests, errors);
        $finish;
    end

endmodule
