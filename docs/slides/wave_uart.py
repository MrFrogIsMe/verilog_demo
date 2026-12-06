"""Waveform of tb_uart: one byte tx -> rx loopback (start / 8 data LSB first / stop), and a
bit-banged byte with a bad stop bit (frame_err). CLKS_PER_BIT = 16 in the testbench.
"""
import waveforms as WV
from waveforms import Mark, Sig, Window

TB = "tb_uart"
P = TB + "."
CLK_NS = 20
CLKS = 16
BIT_NS = CLK_NS * CLKS


def bit_lane(falls):
    """Synthetic row: which bit is on the line, counted from each start-bit falling edge."""
    names = ["start"] + [f"D{i}" for i in range(8)] + ["stop"]
    ch = [(0.0, "z")]
    for t_fall in falls:
        for k, _ in enumerate(names):
            ch.append((t_fall + k * BIT_NS, format(k, "b")))
        ch.append((t_fall + len(names) * BIT_NS, "z"))
    return ch, {k: n for k, n in enumerate(names)}


def main():
    st_tx = WV.read_states("rtl/uart/uart_tx.v", {"S_IDLE", "S_START", "S_DATA", "S_STOP"})
    st_rx = WV.read_states("rtl/uart/uart_rx.v", {"S_IDLE", "S_START", "S_DATA", "S_STOP"})
    fills = {"IDLE": WV.IDLE_C, "START": WV.BUSY_C, "DATA": WV.WORK_C, "STOP": WV.ALT_C}
    base = [P + n for n in ("start", "tx_data", "line", "busy", "u_tx.state", "rx_line",
                            "u_rx.state", "rx_data", "rx_valid", "rx_ferr", "sel_bb")]
    v = WV.Vcd(WV.vcd_path(TB), base)

    # the 0xA5 loopback frame (second byte the testbench sends)
    t_a5 = next(t for t, x in v.changes[P + "tx_data"] if WV.to_int(x) == 0xA5)
    fall = next(t for t in v.edges(P + "line", 0) if t > t_a5)
    valid = next(t for t in v.edges(P + "rx_valid", 1) if t > fall)

    # bad stop bit: frame_err pulse, the byte started 9.5 bits before it
    ferr = v.edges(P + "rx_ferr", 1)[0]
    bb_fall = max(t for t in v.edges(P + "rx_line", 0) if t < ferr - 9 * BIT_NS)
    lane, names = bit_lane([fall, bb_fall])
    v.changes["bits"] = lane
    v.width["bits"] = 4

    def bits_fmt(val, width):
        n = WV.to_int(val)
        return "" if n is None else names.get(n, "")

    sigs = [
        Sig(P + "start", "tx start"),
        Sig(P + "tx_data", "tx data", "bus"),
        Sig(P + "line", "tx 線"),
        Sig(P + "busy", "tx busy"),
        Sig(P + "u_tx.state", "tx state", "state", states=st_tx, fills=fills),
        Sig("bits", "線上位元", "bus", fmt=bits_fmt),
        Sig(P + "rx_line", "rx 線"),
        Sig(P + "u_rx.state", "rx state", "state", states=st_rx, fills=fills),
        Sig(P + "rx_data", "rx data", "bus"),
        Sig(P + "rx_valid", "rx valid"),
        Sig(P + "rx_ferr", "frame_err"),
    ]
    windows = [
        Window(t_a5 - 200, valid + 260, "送 0xA5（1010_0101），tx 接回 rx：起始 0、資料 LSB 先、停止 1", 1.45),
        Window(bb_fall - 200, ferr + 260, "手動送 0x77，停止位元給 0：frame_err", 1.25),
    ]
    marks = [
        Mark(t_a5, "start", "start"),
        Mark(valid, "收到 A5", "end"),
        Mark(ferr, "停止位元錯", "end"),
    ]
    WV.render_wave(
        "wave_uart", v, sigs, windows,
        "tb_uart：8N1 傳一個位元組，起始位元 → 8 個資料位元（LSB 先）→ 停止位元",
        marks,
        note=f"模擬裡 CLKS_PER_BIT = {CLKS}（一個位元 {BIT_NS} ns）；板子上是 5208（9600 baud）。"
             "線上位元那列是從起始位元下降緣起每 320 ns 標一格。")


if __name__ == "__main__":
    main()
