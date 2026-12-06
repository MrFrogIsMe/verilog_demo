"""Waveform of tb_jump_detect: NONE -> CALIB -> STAND -> AIR -> STAND, jump pulse, reset.

Head-row frames arrive every 5 clocks (stats_valid). Times come from the VCD.
"""
import waveforms as WV
from waveforms import Mark, Sig, Window

TB = "tb_jump_detect"
P = TB + "."


def main():
    states = WV.read_states("rtl/jump/jump_detect.v", {"NONE", "CALIB", "STAND", "AIR"})
    fills = {"NONE": WV.IDLE_C, "CALIB": WV.BUSY_C, "STAND": WV.WORK_C, "AIR": WV.ALT_C}
    sigs = [
        Sig(P + "rst", "rst"),
        Sig(P + "sv", "stats_valid"),
        Sig(P + "head_ok", "head_ok"),
        Sig(P + "head", "head（列）", "bus", fmt=WV.fmt_dec),
        Sig(P + "base_row", "base_row", "bus", fmt=WV.fmt_dec),
        Sig(P + "thr_row", "thr_row", "bus", fmt=WV.fmt_dec),
        Sig(P + "phase", "phase", "state", states=states, fills=fills),
        Sig(P + "jump", "jump"),
        Sig(P + "jumps", "jumps", "bus", fmt=WV.fmt_dec),
    ]
    v = WV.Vcd(WV.vcd_path(TB), [s.name for s in sigs])

    def first(name, val, after=0.0):
        return next(t for t in v.edges(name, val) if t > after)

    calib = first(P + "phase", 1)
    stand = first(P + "phase", 2)
    air1 = first(P + "phase", 3)
    # second part: the 2-row flicker, a jump, landing, a bounce in the cooldown, a jump again
    air2 = first(P + "phase", 3, air1 + 1000)
    land2 = first(P + "phase", 2, air2)
    air3 = first(P + "phase", 3, land2)
    bounce = first(P + "head", 6, land2)
    rst_on = first(P + "rst", 1, 100)

    windows = [
        Window(0, calib + 320, "有人 → 開始校正", 0.45),
        Window(stand - 260, stand + 330, "站好；上升 2 列不算", 0.7),
        Window(air2 - 250, air3 + 110, "上升 3 列 → AIR → 落地；冷卻 6 幀內回彈不算 → 再跳", 1.6),
        Window(rst_on - 120, v.end, "reset", 0.28),
    ]
    marks = [
        Mark(calib, "有人 → CALIB", "start"),
        Mark(stand, "16 幀 → STAND", "end"),
        Mark(first(P + "head", 8) + 10, "上升 2 列：不算", "start"),
        Mark(air2, "jump", "end"),
        Mark(land2, "落地", "start"),
        Mark(bounce + 10, "回彈：不算", "start"),
        Mark(air3, "再跳", "end"),
        Mark(rst_on, "reset", "end"),
    ]
    WV.render_wave(
        "wave_jump_detect", v, sigs, windows,
        "tb_jump_detect：NONE → CALIB → STAND → AIR → STAND，起跳只出一個 jump 脈衝",
        marks,
        note="每 5 個時脈餵一幀頭頂列號（stats_valid）；列號越小越高，thr_row = base_row − 3。")


if __name__ == "__main__":
    main()
