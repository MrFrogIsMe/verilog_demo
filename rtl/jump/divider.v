// divider: 無號數逐位元除法（恢復式），一個時脈算一個商位元，N 個時脈算完。
//
// start 時把 num、den 存起來；忙碌期間的 start 不理。done 拉高一個時脈時 quot 有效。
// 除以 0 回傳全 1（不會卡住）。
//
// 用在 jump_detect：一幀只除一次（重心 = Σ列號 / 格數），30 Hz 下時間很充裕，
// 不需要一個時脈就算完的大型組合除法器。
module divider #(
    parameter N = 22,          // 被除數與商的位元數
    parameter D = 12           // 除數位元數
)(
    input  wire         clk,
    input  wire         rst,
    input  wire         start,
    input  wire [N-1:0] num,
    input  wire [D-1:0] den,
    output reg          busy,
    output reg          done,
    output reg  [N-1:0] quot
);

    reg [N-1:0] n_sh;     // 還沒移進來的被除數位元
    reg [N-1:0] q;
    reg [D-1:0] r;        // 部分餘數，永遠小於 den
    reg [D-1:0] d;
    reg [5:0]   left;     // 還剩幾個位元

    wire [D:0]   trial  = {r, n_sh[N-1]};
    wire         fits   = trial >= {1'b0, d};
    wire [D:0]   r_next = fits ? trial - {1'b0, d} : trial;
    wire [N-1:0] q_next = {q[N-2:0], fits};

    always @(posedge clk) begin
        if (rst) begin
            busy <= 1'b0;
            done <= 1'b0;
            quot <= {N{1'b0}};
            n_sh <= {N{1'b0}};
            q    <= {N{1'b0}};
            r    <= {D{1'b0}};
            d    <= {D{1'b0}};
            left <= 6'd0;
        end else begin
            done <= 1'b0;
            if (!busy) begin
                if (start) begin
                    if (den == {D{1'b0}}) begin
                        quot <= {N{1'b1}};
                        done <= 1'b1;
                    end else begin
                        busy <= 1'b1;
                        n_sh <= num;
                        d    <= den;
                        q    <= {N{1'b0}};
                        r    <= {D{1'b0}};
                        left <= N;
                    end
                end
            end else begin
                n_sh <= n_sh << 1;
                q    <= q_next;
                r    <= r_next[D-1:0];
                left <= left - 6'd1;
                if (left == 6'd1) begin
                    busy <= 1'b0;
                    done <= 1'b1;
                    quot <= q_next;
                end
            end
        end
    end

endmodule
