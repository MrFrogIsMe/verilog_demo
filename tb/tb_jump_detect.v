`timescale 1ns/1ps

// Testbench: jump_detect（頭頂版）
// 直接餵頭頂列號：校正、起跳只報一次、頭頂上下閃不算、落地遲滯、落地後冷卻、
// 在空中太久重新校正、慢慢偏移不誤報、SW 調門檻、人離開或只有雜點重置但保留次數、reset、畫線用的列號。
module tb_jump_detect;

    reg         clk = 1'b0;
    reg         rst = 1'b1;
    reg         sv = 1'b0;
    reg  [11:0] count = 12'd0;
    reg  [5:0]  head = 6'd0;
    reg         head_ok = 1'b0;
    reg  [2:0]  msel = 3'd0;
    reg         mlow = 1'b0;
    wire        jump;
    wire [1:0]  phase;
    wire [7:0]  jumps;
    wire [5:0]  base_row, thr_row, cur_row;
    wire        ref_ok, cur_ok;

    jump_detect dut (
        .clk(clk), .rst(rst), .stats_valid(sv), .count(count), .head(head), .head_ok(head_ok),
        .margin_sel(msel), .margin_low(mlow), .jump(jump), .phase(phase), .jumps(jumps),
        .base_row(base_row), .thr_row(thr_row), .cur_row(cur_row), .ref_ok(ref_ok), .cur_ok(cur_ok));

    always #10 clk = ~clk;

    localparam NONE = 2'd0, CALIB = 2'd1, STAND = 2'd2, AIR = 2'd3;

    integer events = 0;
    always @(posedge clk) if (jump) events = events + 1;

    integer errors = 0, tests = 0;
    task check(input ok, input [8*48-1:0] msg);
        begin
            tests = tests + 1;
            if (!ok) begin errors = errors + 1; $display("FAIL: %0s (phase %0d jumps %0d events %0d)", msg, phase, jumps, events); end
        end
    endtask

    // 一幀：頭頂在第 a 列（人 400 格）。門檻預設 N = 3 列，落地 1.5 列。
    task frame_at(input integer a);
        begin
            @(negedge clk) begin count = 400; head = a; head_ok = 1'b1; sv = 1'b1; end
            @(negedge clk) sv = 1'b0;
            repeat (3) @(negedge clk);
        end
    endtask

    task frame_raw(input [11:0] c, input ok);
        begin
            @(negedge clk) begin count = c; head = 0; head_ok = ok; sv = 1'b1; end
            @(negedge clk) sv = 1'b0;
            repeat (3) @(negedge clk);
        end
    endtask

    task frames_at(input integer a, input integer n);
        integer i;
        begin for (i = 0; i < n; i = i + 1) frame_at(a); end
    endtask

    task stand_up;   // 從頭校正到站立，頭頂基準在第 10 列
        begin
            frame_raw(0, 1'b0);
            frames_at(10, 16);
            events = 0;
        end
    endtask

    initial begin
        $dumpfile("tb_jump_detect.vcd");
        $dumpvars(0, tb_jump_detect);
        repeat (3) @(negedge clk);
        rst = 1'b0;

        check(phase == NONE, "starts with nobody");
        frame_at(10);
        check(phase == CALIB, "first person frame starts calibration");
        frames_at(10, 14);
        check(phase == CALIB, "still calibrating after 15 frames");
        frame_at(10);
        check(phase == STAND && events == 0, "standing after 16 frames, no event");
        check(ref_ok && cur_ok && base_row == 10 && thr_row == 7 && cur_row == 10,
              "lines: base 10, threshold 7, head 10");

        // 上升 2 列不夠，3 列第一幀就算
        events = 0;
        frame_at(8);
        check(events == 0 && phase == STAND, "2 rows up is not a jump");
        stand_up;
        frame_at(7);
        check(events == 1 && phase == AIR && jumps == 1, "3 rows up jumps on the first frame");
        check(cur_row == 7, "head line follows the body");
        frames_at(2, 3);
        check(events == 1, "no repeat while in the air");

        // 頭頂上下閃 2 列（小於 3）
        stand_up;
        frame_at(8); frame_at(10); frame_at(8); frame_at(11); frame_at(8); frame_at(10);
        check(events == 0, "2-row flicker is ignored");

        // 落地遲滯：停在上升 2 列（> 1.5）還算在空中，不能再跳
        frame_at(7);
        frames_at(8, 5);
        frame_at(6);
        check(events == 1 && phase == AIR, "hovering above the landing line stays airborne");

        // 落地後冷卻 6 幀：回彈不算第二跳，之後可以再跳
        frame_at(10);
        check(phase == STAND, "landed");
        frames_at(6, 2);
        check(events == 1, "bounce right after landing is ignored");
        frames_at(10, 4);
        frame_at(6);
        check(events == 2 && jumps == 3, "jump again after the cooldown");

        // 在空中太久：重新校正，次數保留
        stand_up;
        frame_at(6);
        frames_at(2, 46);
        check(phase == CALIB, "too long in the air recalibrates");

        // 慢慢往前走：每次移 1 列、停一陣子，基準跟上，不誤報
        //（基準沒跟上的話，第 7 列比第 10 列高 3 列就會誤報）
        stand_up;
        frames_at(9, 40);
        frames_at(8, 40);
        frames_at(7, 40);
        check(events == 0 && phase == STAND && base_row == 7, "slow drift: baseline follows to row 7");
        frame_at(4);
        check(events == 1, "3 rows over the new baseline fires");

        // SW 調門檻：margin_sel = 2 -> N = 5
        msel = 3'd2;
        stand_up;
        check(thr_row == 5, "threshold line moves with the switches");
        frame_at(6);
        check(events == 0, "4 rows is not enough when N = 5");
        stand_up;
        frame_at(5);
        check(events == 1, "5 rows fires when N = 5");
        msel = 3'd0;

        // SW5 降黃線 2 列：N = 1，上升 1 列就算，回到原位才算落地
        mlow = 1'b1;
        stand_up;
        check(thr_row == 9, "SW5 lowers the threshold line to 1 row");
        frame_at(9);
        check(events == 1, "1 row up fires when lowered");
        frame_at(10);
        check(phase == STAND, "lands back at the standing row");
        mlow = 1'b0;

        // 頭頂貼著畫面上緣：門檻是負的，黃線不畫
        frame_raw(0, 1'b0);
        frames_at(1, 16);
        check(phase == STAND && thr_row > 59, "head at the top edge: no threshold line");

        // 只剩雜點（沒有連續兩列）：當成沒人，次數保留
        begin : noise
            reg [7:0] before;
            before = jumps;
            frame_raw(400, 1'b0);
            check(phase == NONE && jumps == before && !ref_ok && !cur_ok, "noise only resets phase, keeps count");
        end

        // 人離開
        stand_up;
        frame_raw(10, 1'b1);
        check(phase == NONE && !cur_ok, "too few pixels: nobody");

        // reset
        @(negedge clk) rst = 1'b1;
        @(negedge clk) rst = 1'b0;
        check(phase == NONE && jumps == 0, "reset clears everything");

        if (errors == 0) $display("PASS: %0d checks, 0 errors", tests);
        else             $display("FAIL: %0d checks, %0d errors", tests, errors);
        $finish;
    end

endmodule
