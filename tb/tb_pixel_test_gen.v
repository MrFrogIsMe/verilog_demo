`timescale 1ns/1ps

// Testbench: pixel_test_gen（純組合的圖案產生器 + 一個方塊位置暫存器）
// 預期顏色直接寫死在這裡。重點規則：video_on = 0（消隱區）時 RGB 必須全 0。
module tb_pixel_test_gen;

    reg        clk = 1'b0, rst = 1'b1, frame_tick = 1'b0;
    reg  [1:0] mode = 2'd0;
    reg  [2:0] solid = 3'd0;
    reg  [9:0] x = 10'd0, y = 10'd0;
    reg        video_on = 1'b0;
    wire [3:0] r, g, b;
    wire [11:0] rgb = {r, g, b};

    pixel_test_gen dut (
        .clk(clk), .rst(rst), .frame_tick(frame_tick),
        .mode(mode), .solid_rgb(solid), .x(x), .y(y), .video_on(video_on),
        .r(r), .g(g), .b(b)
    );

    always #10 clk = ~clk;

    integer tests = 0, errors = 0, k, i;

    task check_px(input [9:0] xx, input [9:0] yy, input [11:0] exp, input [8*28-1:0] msg);
        begin
            x = xx; y = yy; video_on = (xx < 640 && yy < 480); #1;
            tests = tests + 1;
            if (rgb !== exp) begin
                errors = errors + 1;
                $display("FAIL: %0s at (%0d,%0d): got %h expected %h", msg, xx, yy, rgb, exp);
            end
        end
    endtask

    task check(input ok, input [8*28-1:0] msg);
        begin
            tests = tests + 1;
            if (!ok) begin errors = errors + 1; $display("FAIL: %0s", msg); end
        end
    endtask

    // 送一個 frame_tick（1 個時脈寬）
    task tick_frame;
        begin
            @(negedge clk) frame_tick = 1'b1;
            @(negedge clk) frame_tick = 1'b0;
        end
    endtask

    initial begin
        repeat (3) @(posedge clk);
        @(negedge clk) rst = 1'b0;

        // ---- 消隱區一律黑色（四種模式、solid 全開）----
        for (k = 0; k < 4; k = k + 1) begin
            mode = k[1:0]; solid = 3'b111;
            check_px(10'd640, 10'd10,  12'h000, "blank: right of image");
            check_px(10'd100, 10'd480, 12'h000, "blank: below image");
            check_px(10'd799, 10'd524, 12'h000, "blank: far corner");
            check_px(10'd700, 10'd500, 12'h000, "blank: both");
        end

        // ---- mode 0：純色，顏色由 {R,G,B} 三個開關決定 ----
        mode = 2'd0;
        solid = 3'b100; check_px(10'd10, 10'd10, 12'hF00, "solid red");
        solid = 3'b011; check_px(10'd600, 10'd400, 12'h0FF, "solid cyan");
        solid = 3'b000; check_px(10'd0, 10'd0, 12'h000, "solid black");

        // ---- mode 1：5 條 128 像素寬的直條 ----
        mode = 2'd1;
        check_px(10'd0,   10'd0,   12'hFFF, "bar0 start");
        check_px(10'd127, 10'd5,   12'hFFF, "bar0 end");
        check_px(10'd128, 10'd5,   12'hFF0, "bar1 start");
        check_px(10'd255, 10'd0,   12'hFF0, "bar1 end");
        check_px(10'd256, 10'd0,   12'h0FF, "bar2 start");
        check_px(10'd384, 10'd0,   12'h0F0, "bar3 start");
        check_px(10'd512, 10'd0,   12'hF00, "bar4 start");
        check_px(10'd639, 10'd479, 12'hF00, "bar4 last pixel");

        // ---- mode 2：2 像素白框 + 中央綠色十字（框優先）----
        mode = 2'd2;
        check_px(10'd0,   10'd100, 12'hFFF, "border left 0");
        check_px(10'd1,   10'd100, 12'hFFF, "border left 1");
        check_px(10'd2,   10'd100, 12'h000, "inside left");
        check_px(10'd637, 10'd100, 12'h000, "inside right");
        check_px(10'd638, 10'd100, 12'hFFF, "border right 638");
        check_px(10'd639, 10'd100, 12'hFFF, "border right 639");
        check_px(10'd100, 10'd0,   12'hFFF, "border top");
        check_px(10'd100, 10'd1,   12'hFFF, "border top 1");
        check_px(10'd100, 10'd2,   12'h000, "inside top");
        check_px(10'd100, 10'd477, 12'h000, "inside bottom");
        check_px(10'd100, 10'd478, 12'hFFF, "border bottom 478");
        check_px(10'd100, 10'd479, 12'hFFF, "border bottom 479");
        check_px(10'd320, 10'd100, 12'h0F0, "cross vertical");
        check_px(10'd100, 10'd240, 12'h0F0, "cross horizontal");
        check_px(10'd320, 10'd240, 12'h0F0, "cross center");
        check_px(10'd100, 10'd100, 12'h000, "empty area");
        check_px(10'd320, 10'd0,   12'hFFF, "border beats cross");

        // ---- mode 3：32x32 紅方塊，每張畫面右移 2 像素 ----
        mode = 2'd3;
        check(dut.sq_x === 10'd0, "square starts at x=0");
        check_px(10'd10,  10'd230, 12'hF00, "square body");
        check_px(10'd32,  10'd230, 12'h008, "right of square");
        check_px(10'd10,  10'd100, 12'h008, "above square row");
        check_px(10'd10,  10'd224, 12'hF00, "square top row");
        check_px(10'd10,  10'd255, 12'hF00, "square bottom row");
        check_px(10'd10,  10'd256, 12'h008, "below square");

        for (i = 0; i < 10; i = i + 1) tick_frame;
        check(dut.sq_x === 10'd20, "10 frames -> x=20");
        check_px(10'd19, 10'd230, 12'h008, "left of moved square");
        check_px(10'd20, 10'd230, 12'hF00, "moved square left edge");
        check_px(10'd51, 10'd230, 12'hF00, "moved square right edge");
        check_px(10'd52, 10'd230, 12'h008, "right of moved square");

        // 沒有 frame_tick 就不能動
        repeat (20) @(posedge clk);
        check(dut.sq_x === 10'd20, "no tick -> no move");

        // 走到右端回到 0：reset 後 304 張 = 608，再一張回 0
        @(negedge clk) rst = 1'b1; @(negedge clk) rst = 1'b0;
        check(dut.sq_x === 10'd0, "reset -> x=0");
        for (i = 0; i < 304; i = i + 1) tick_frame;
        check(dut.sq_x === 10'd608, "304 frames -> x=608");
        check_px(10'd639, 10'd230, 12'hF00, "square flush right edge");
        tick_frame;
        check(dut.sq_x === 10'd0, "wraps back to 0");

        if (errors == 0) $display("PASS: %0d checks, 0 errors", tests);
        else             $display("FAIL: %0d checks, %0d errors", tests, errors);
        $finish;
    end

endmodule
