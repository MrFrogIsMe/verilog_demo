`timescale 1ns/1ps

// Testbench: jump_detect
// 用方塊剪影的統計值餵進去（和網頁 test/jump-core.test.mjs 同樣的情境）：
// 校正、起跳只報一次、小幅晃動不算、要落回才能再跳、在空中太久重新校正、
// 慢慢偏移不誤報、人離開畫面重置但保留次數、reset、畫線用的列號。
module tb_jump_detect;

    reg         clk = 1'b0;
    reg         rst = 1'b1;
    reg         sv = 1'b0;
    reg  [11:0] count = 12'd0;
    reg  [17:0] sum_y = 18'd0;
    reg  [5:0]  top = 6'd0, bottom = 6'd0;
    wire        jump;
    wire [1:0]  phase;
    wire [7:0]  jumps;
    wire [5:0]  base_row, thr_row, cur_row;
    wire        ref_ok, cur_ok;

    jump_detect dut (
        .clk(clk), .rst(rst), .stats_valid(sv), .count(count), .sum_y(sum_y),
        .top(top), .bottom(bottom), .jump(jump), .phase(phase), .jumps(jumps),
        .base_row(base_row), .thr_row(thr_row), .cur_row(cur_row), .ref_ok(ref_ok), .cur_ok(cur_ok));

    always #10 clk = ~clk;

    localparam NONE = 2'd0, CALIB = 2'd1, STAND = 2'd2, AIR = 2'd3;

    integer events = 0;
    always @(posedge clk) if (jump) events = events + 1;

    integer errors = 0, tests = 0;
    task check(input ok, input [8*44-1:0] msg);
        begin
            tests = tests + 1;
            if (!ok) begin errors = errors + 1; $display("FAIL: %0s (phase %0d jumps %0d events %0d)", msg, phase, jumps, events); end
        end
    endtask

    // 方塊：寬 10，第 a..a+39 列（身高 40 列）。往上移 k 列就是重心上升 k 列。
    // 起跳門檻 40 x 3/64 = 1.875 列，落回門檻 40/32 = 1.25 列。重心列 = a + 19.5。
    task frame_at(input integer a);
        integer r;
        begin
            @(negedge clk);
            count = 400;
            sum_y = 0;
            for (r = a; r < a + 40; r = r + 1) sum_y = sum_y + 10 * r;
            top = a;
            bottom = a + 39;
            sv = 1'b1;
            @(negedge clk) sv = 1'b0;
            repeat (40) @(negedge clk);   // 除法要幾十個時脈
        end
    endtask

    task frame_empty;
        begin
            @(negedge clk) begin count = 0; sum_y = 0; top = 0; bottom = 0; sv = 1'b1; end
            @(negedge clk) sv = 1'b0;
            repeat (40) @(negedge clk);
        end
    endtask

    task frames_at(input integer a, input integer n);
        integer i;
        begin for (i = 0; i < n; i = i + 1) frame_at(a); end
    endtask

    task stand_up;   // 從頭校正到站立，基準在第 10 列開始
        begin
            frame_empty;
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
        check(ref_ok && cur_ok && base_row == 29 && cur_row == 29 && thr_row == 27,
              "lines: base row 29, threshold row 27, centroid 29");

        // 起跳：上升 2 列（超過 1.875）第一幀就算
        events = 0;
        frame_at(8);
        check(events == 1 && phase == AIR && jumps == 1, "jump on the first frame 2 rows up");
        check(cur_row == 27, "centroid line follows the body");
        frames_at(4, 3);
        check(events == 1, "no repeat while in the air");

        // 落回再跳
        frame_at(10);
        check(phase == STAND, "back to standing");
        frames_at(6, 2);
        check(events == 2 && jumps == 2, "second jump after landing");

        // 上下晃 1 列（小於 1.875）
        stand_up;
        frame_at(9); frame_at(10); frame_at(9); frame_at(10);
        check(events == 0, "1-row wobble is ignored");

        // 還在落地門檻以上（上升 2 列）：不算落地，不能再跳
        frames_at(6, 2);
        check(events == 1, "jump before the hover test");
        frames_at(8, 5);
        frames_at(6, 2);
        check(events == 1 && phase == AIR, "hovering above the landing line keeps airborne");

        // 在空中太久：重新校正，次數保留
        stand_up;
        frames_at(6, 2);
        frames_at(2, 46);
        check(phase == CALIB, "too long in the air recalibrates");

        // 慢慢偏移 1 列：不誤報，基準跟上
        stand_up;
        frames_at(9, 100);
        check(events == 0 && phase == STAND, "slow drift does not fire");
        frames_at(8, 2);
        check(events == 0, "baseline followed: row 8 is 1 row over row 9");
        frame_at(9);
        frame_at(6);
        check(events == 1, "3 rows over the new baseline fires");

        // 人離開：回到 NONE，次數保留
        begin : leave
            reg [7:0] before;
            before = jumps;
            frame_empty;
            check(phase == NONE && jumps == before && !ref_ok && !cur_ok, "leaving resets phase, keeps count");
        end

        // reset
        @(negedge clk) rst = 1'b1;
        @(negedge clk) rst = 1'b0;
        check(phase == NONE && jumps == 0, "reset clears everything");

        if (errors == 0) $display("PASS: %0d checks, 0 errors", tests);
        else             $display("FAIL: %0d checks, %0d errors", tests, errors);
        $finish;
    end

endmodule
