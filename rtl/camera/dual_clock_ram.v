// dual_clock_ram: 一個寫入埠、一個讀取埠，各用自己的時脈（Quartus 放進 M9K）。
// 用來把鏡頭時脈寫進來的縮圖交給 50 MHz 讀；讀取晚一個 rclk。開機內容是 0。
module dual_clock_ram #(
    parameter AW    = 12,
    parameter DW    = 8,
    parameter DEPTH = 2400
)(
    input  wire          wclk,
    input  wire          we,
    input  wire [AW-1:0] waddr,
    input  wire [DW-1:0] wdata,
    input  wire          rclk,
    input  wire [AW-1:0] raddr,
    output reg  [DW-1:0] rdata
);

    reg [DW-1:0] mem [0:DEPTH-1];

    integer i;
    initial begin
        for (i = 0; i < DEPTH; i = i + 1) mem[i] = {DW{1'b0}};
        rdata = {DW{1'b0}};
    end

    always @(posedge wclk) if (we) mem[waddr] <= wdata;
    always @(posedge rclk) rdata <= mem[raddr];

endmodule
