`timescale 1ns/1ps

// ov7670_model: 測試用的 OV7670 行為模型（不是設計的一部分）。
//
// 輸出 YUV 順序 Y U Y V：每個像素 2 個 byte，亮度在偶數 byte，另一個是色度固定 0x80。
// 一張畫面：VSYNC 高 3 列 -> 空白 VBLANK 列 -> H 列有效（每列 HREF 高 2W 個 byte，之後空 HBLANK 個 byte）。
// 資料在 PCLK 下降緣換。
//
// 圖案：背景亮度 = 60 + (3x + 2y) % 80（60..139，有變化才測得出縮圖對不對）；
// person_on 時 (p_left..p_left+p_w-1, p_top..p_top+p_h-1) 這塊方塊亮度是 p_y。
module ov7670_model #(
    parameter W      = 90,
    parameter H      = 124,
    parameter HBLANK = 20,
    parameter VBLANK = 4,
    parameter HALF   = 19      // PCLK 半週期（ns），和 50 MHz 不同步
)(
    output reg        pclk,
    output reg        vsync,
    output reg        href,
    output reg [7:0]  d,
    input  wire       person_on,
    input  wire [9:0] p_left,
    input  wire [9:0] p_top,
    input  wire [9:0] p_w,
    input  wire [9:0] p_h,
    input  wire [7:0] p_y
);

    integer frames = 0;

    function [7:0] bgpix(input integer x, input integer y);
        bgpix = 60 + ((3 * x + 2 * y) % 80);
    endfunction

    function [7:0] luma(input integer x, input integer y);
        if (person_on && x >= p_left && x < p_left + p_w && y >= p_top && y < p_top + p_h) luma = p_y;
        else luma = bgpix(x, y);
    endfunction

    initial begin pclk = 1'b0; vsync = 1'b0; href = 1'b0; d = 8'h00; end
    always #HALF pclk = ~pclk;

    task idle_bytes(input integer n);
        integer k;
        begin for (k = 0; k < n; k = k + 1) @(negedge pclk) d = 8'h00; end
    endtask

    integer x, y, b;
    initial begin
        @(negedge pclk);
        forever begin
            vsync = 1'b1;
            idle_bytes(3 * (2 * W + HBLANK));
            @(negedge pclk) vsync = 1'b0;
            idle_bytes(VBLANK * (2 * W + HBLANK));
            for (y = 0; y < H; y = y + 1) begin
                for (b = 0; b < 2 * W; b = b + 1) begin
                    @(negedge pclk);
                    href = 1'b1;
                    x = b / 2;
                    d = (b % 2 == 0) ? luma(x, y) : 8'h80;
                end
                @(negedge pclk) begin href = 1'b0; d = 8'h00; end
                idle_bytes(HBLANK - 1);
            end
            frames = frames + 1;
        end
    end

endmodule
