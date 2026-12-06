"""Waveform of tb_frame_rx: start of a good frame, its checksum -> good, a bad checksum -> bad,
and a data byte >= 0x40 that aborts the next frame. Bytes arrive every 5 clocks.
"""
import waveforms as WV
from waveforms import Mark, Sig, Window

TB = "tb_frame_rx"
P = TB + "."


def main():
    states = WV.read_states("rtl/silhouette/frame_rx.v", {"S_IDLE", "S_DATA", "S_CHECK"})
    fills = {"IDLE": WV.IDLE_C, "DATA": WV.WORK_C, "CHECK": WV.BUSY_C}
    sigs = [
        Sig(P + "valid", "valid"),
        Sig(P + "data", "data", "bus"),
        Sig(P + "dut.state", "state", "state", states=states, fills=fills),
        Sig(P + "we", "we"),
        Sig(P + "waddr", "waddr", "bus", fmt=WV.fmt_dec),
        Sig(P + "dut.xsum", "xsum（XOR）", "bus"),
        Sig(P + "good", "good"),
        Sig(P + "bad", "bad"),
    ]
    v = WV.Vcd(WV.vcd_path(TB), [s.name for s in sigs])

    def first(name, val, after=0.0):
        return next(t for t in v.edges(name, val) if t > after)

    fe = [t for t, x in v.changes[P + "data"] if WV.to_int(x) == 0xFE]
    good1 = first(P + "good", 1)
    bad1 = first(P + "bad", 1)
    bad2 = first(P + "bad", 1, bad1)

    windows = [
        Window(fe[0] - 330, fe[0] + 580, "雜訊不理 → 0xFE 開頭 → 依序寫 0、1、2…", 0.9),
        Window(good1 - 350, good1 + 230, "第 120 筆 → CHECK：檢查碼 = XOR → good", 0.95),
        Window(bad1 - 350, bad2 + 120, "檢查碼錯 → bad；下一幀 0x41 ≥ 0x40 → bad", 1.15),
    ]
    marks = [
        Mark(fe[0] + 10, "0xFE", "start"),
        Mark(good1, "good", "end"),
        Mark(bad1, "bad：檢查碼錯", "end"),
        Mark(bad2, "bad：0x41", "end"),
    ]
    WV.render_wave(
        "wave_frame_rx", v, sigs, windows,
        "tb_frame_rx：好幀 → good，檢查碼錯或資料超出範圍 → bad",
        marks,
        note="一幀 = 0xFE、120 個資料（0..0x3F）、檢查碼（資料全部 XOR）；每 5 個時脈餵一個位元組。")


if __name__ == "__main__":
    main()
