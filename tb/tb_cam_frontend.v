`timescale 1ns/1ps

// Testbench: cam_frontend
// 縮圖 RAM 用 testbench 的陣列代替（讀取晚一個時脈）。檢查：
// 拍背景前和拍的期間每列都是空的、每張一個 good、16 張平均後背景就緒、
// 人的方塊變成正確的左右邊界（MIRROR = 1 翻轉、MIRROR = 0 不翻）、
// 單獨一格的雜點不算、兩格相連算、差異沒超過門檻不算、reset。
module tb_cam_frontend;

    reg clk = 1'b0, rst = 1'b1;
    reg tgl = 1'b0, capture = 1'b0;
    always #10 clk = ~clk;

    reg  [7:0]  img [0:2399];
    wire [11:0] gaddr, gaddr_n;
    reg  [7:0]  gdata, gdata_n;
    always @(posedge clk) begin gdata <= img[gaddr]; gdata_n <= img[gaddr_n]; end

    wire       we, good, bg_ready, capturing;
    wire [6:0] waddr;
    wire [5:0] wdata;
    wire       we_n, good_n;
    wire [6:0] waddr_n;
    wire [5:0] wdata_n;

    cam_frontend #(.THRESH(30), .MIRROR(1)) dut (
        .clk(clk), .rst(rst), .frame_tgl(tgl), .capture(capture),
        .gaddr(gaddr), .gdata(gdata),
        .we(we), .waddr(waddr), .wdata(wdata), .good(good),
        .bg_ready(bg_ready), .capturing(capturing));

    cam_frontend #(.THRESH(30), .MIRROR(0)) dut_n (
        .clk(clk), .rst(rst), .frame_tgl(tgl), .capture(capture),
        .gaddr(gaddr_n), .gdata(gdata_n),
        .we(we_n), .waddr(waddr_n), .wdata(wdata_n), .good(good_n),
        .bg_ready(), .capturing());

    // 收下寫出來的左右邊界
    reg [5:0] sp   [0:119];
    reg [5:0] sp_n [0:119];
    integer goods = 0;
    always @(posedge clk) begin
        if (we)   sp[waddr]     <= wdata;
        if (we_n) sp_n[waddr_n] <= wdata_n;
        if (good) goods = goods + 1;
    end

    integer errors = 0, tests = 0;
    task check(input ok, input [8*48-1:0] msg);
        begin
            tests = tests + 1;
            if (!ok) begin errors = errors + 1; $display("FAIL: %0s", msg); end
        end
    endtask

    function [7:0] bgv(input integer r, input integer c);
        bgv = 60 + ((3 * c + 2 * r) % 80);
    endfunction

    integer r, c;
    task fill_bg(input integer wobble);   // 背景加一點每張不同的雜訊
        begin
            for (r = 0; r < 60; r = r + 1)
                for (c = 0; c < 40; c = c + 1) img[r * 40 + c] = bgv(r, c) + ((r + c + wobble) % 3) - 1;
        end
    endtask

    task frame;   // 送一張，等它掃完
        integer g0;
        begin
            g0 = goods;
            @(negedge clk) tgl = ~tgl;
            wait (goods == g0 + 1);
            repeat (3) @(negedge clk);
        end
    endtask

    integer all_empty, k;
    task check_empty(output integer ok);
        begin
            ok = 1;
            for (k = 0; k < 120; k = k + 1) if (sp[k] !== 6'h3F) ok = 0;
        end
    endtask

    initial begin
        $dumpfile("tb_cam_frontend.vcd");
        $dumpvars(0, tb_cam_frontend);
        for (k = 0; k < 120; k = k + 1) begin sp[k] = 6'd0; sp_n[k] = 6'd0; end
        fill_bg(0);
        repeat (3) @(negedge clk);
        rst = 1'b0;

        frame;
        check_empty(all_empty);
        check(all_empty && !bg_ready && goods == 1, "no background yet: every row empty, one good");

        // 拍背景：下一張開始連續 16 張
        @(negedge clk) capture = 1'b1;
        @(negedge clk) capture = 1'b0;
        for (k = 0; k < 16; k = k + 1) begin
            fill_bg(k);
            frame;
            if (k == 7) check(capturing && !bg_ready, "capturing for 16 frames");
        end
        check(bg_ready && !capturing, "background ready after 16 frames");
        fill_bg(5);
        frame;
        check_empty(all_empty);
        check(all_empty, "background only: every row empty");

        // 人：第 10..49 列、第 5..12 格亮 100
        for (r = 10; r < 50; r = r + 1) for (c = 5; c <= 12; c = c + 1) img[r * 40 + c] = bgv(r, c) + 100;
        frame;
        check(sp[2 * 20] == 27 && sp[2 * 20 + 1] == 34, "person row mirrored: 27..34");
        check(sp_n[2 * 20] == 5 && sp_n[2 * 20 + 1] == 12, "without mirror: 5..12");
        check(sp[2 * 9] == 6'h3F && sp[2 * 50] == 6'h3F, "rows above and below are empty");

        // 第 3 列單獨一格雜點、第 5 列兩格相連、第 7 列差異只有 25
        img[3 * 40 + 30] = bgv(3, 30) + 90;
        img[5 * 40 + 30] = bgv(5, 30) + 90;
        img[5 * 40 + 31] = bgv(5, 31) + 90;
        for (c = 20; c < 30; c = c + 1) img[7 * 40 + c] = bgv(7, c) + 25;
        frame;
        check(sp_n[2 * 3] == 6'h3F, "a single noisy cell is ignored");
        check(sp_n[2 * 5] == 30 && sp_n[2 * 5 + 1] == 31, "two touching cells count");
        check(sp_n[2 * 7] == 6'h3F, "difference under the threshold is ignored");

        // 暗的人（比背景暗）也算
        for (c = 20; c < 24; c = c + 1) img[55 * 40 + c] = 0;
        frame;
        check(sp_n[2 * 55] == 20 && sp_n[2 * 55 + 1] == 23, "darker than the background also counts");

        // 再拍一次背景：拍的期間又變空的
        @(negedge clk) capture = 1'b1;
        @(negedge clk) capture = 1'b0;
        frame;
        check_empty(all_empty);
        check(all_empty && capturing && !bg_ready, "recapture empties the rows again");

        @(negedge clk) rst = 1'b1;
        @(negedge clk) rst = 1'b0;
        check(!bg_ready && !capturing, "reset clears the background state");

        if (errors == 0) $display("PASS: %0d checks, 0 errors", tests);
        else             $display("FAIL: %0d checks, %0d errors", tests, errors);
        $finish;
    end

    initial begin #20_000_000; $display("FAIL: timeout"); $finish; end

endmodule
