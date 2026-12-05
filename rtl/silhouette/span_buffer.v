// span_buffer: 三組剪影緩衝，讓接收和顯示互不干擾。
//
//   wb 接收中：frame_rx 寫這組
//   rb 等待中：最近收完的好幀
//   fb 顯示中：VGA 讀這組
//
//   commit（好幀收完）：wb 和 rb 對調，標記有新幀
//   swap_tick（VGA 畫完一張）：有新幀就把 rb 和 fb 對調
//
// 只用兩組的話，好幀收完到換畫面之間（最多一張畫面，約 16.7 ms）若下一幀已開始送，
// 就會寫壞還沒顯示的那幀；藍牙偶爾會把幾幀一起送到，所以用三組。
//
// 記憶體位址 {組別, 列}，左右邊界分開存，各是 4 x 64 格，讀取同步一個時脈，
// Quartus 可以放進 M9K。還沒顯示過任何幀時輸出 0x3F（空列）。
// 有兩個讀取埠（row / row_b），同一條掃描線上可以畫兩個不同大小的剪影；
// 只用一個埠時 row_b 接 0，Quartus 會把用不到的那份記憶體刪掉。
module span_buffer (
    input  wire       clk,
    input  wire       rst,
    input  wire       we,
    input  wire [6:0] waddr,      // 偶數 = 左邊界，奇數 = 右邊界；列 = waddr / 2
    input  wire [5:0] wdata,
    input  wire       commit,
    input  wire       swap_tick,
    input  wire [5:0] row,        // 0..59
    output reg  [5:0] left,
    output reg  [5:0] right,
    input  wire [5:0] row_b,      // 第二個讀取埠
    output reg  [5:0] left_b,
    output reg  [5:0] right_b
);

    localparam [5:0] EMPTY = 6'h3F;

    reg [5:0] mem_left  [0:255];
    reg [5:0] mem_right [0:255];

    reg [1:0] wb, rb, fb;
    reg       ready;   // rb 裡有還沒顯示的好幀
    reg       shown;   // 至少顯示過一幀

    always @(posedge clk) begin
        if (we) begin
            if (waddr[0]) mem_right[{wb, waddr[6:1]}] <= wdata;
            else          mem_left [{wb, waddr[6:1]}] <= wdata;
        end
    end

    always @(posedge clk) begin
        if (rst) begin
            wb    <= 2'd2;
            rb    <= 2'd1;
            fb    <= 2'd0;
            ready <= 1'b0;
            shown <= 1'b0;
        end else if (commit && swap_tick) begin
            // 先把剛收完的幀放到等待區，再立刻拿去顯示
            fb    <= wb;
            rb    <= fb;
            wb    <= rb;
            ready <= 1'b0;
            shown <= 1'b1;
        end else if (commit) begin
            wb    <= rb;
            rb    <= wb;
            ready <= 1'b1;
        end else if (swap_tick && ready) begin
            fb    <= rb;
            rb    <= fb;
            ready <= 1'b0;
            shown <= 1'b1;
        end
    end

    always @(posedge clk) begin
        left  <= shown ? mem_left [{fb, row}] : EMPTY;
        right <= shown ? mem_right[{fb, row}] : EMPTY;
        left_b  <= shown ? mem_left [{fb, row_b}] : EMPTY;
        right_b <= shown ? mem_right[{fb, row_b}] : EMPTY;
    end

endmodule
