"""Waveform of tb_dino_game: start on jump, KEY0 restart, hit -> OVER -> 1 s -> RUN, reset.

g0 (no obstacles) shows the start and the KEY0 restart, g1 (with obstacles) the hit and
the 1-second wait in OVER. Times come from the VCD, so they follow the testbench.
"""
import waveforms as WV
from waveforms import Mark, Sig, Window

TB = "tb_dino_game"
P = TB + "."


def main():
    states = WV.read_states("rtl/game/dino_game.v", {"READY", "RUN", "OVER"})
    fills = {"READY": WV.IDLE_C, "RUN": WV.WORK_C, "OVER": WV.ERR_C}
    sigs = [
        Sig(P + "rst", "rst"),
        Sig(P + "jump0", "g0 jump"),
        Sig(P + "rs0", "g0 restart"),
        Sig(P + "st0", "g0 state", "state", states=states, fills=fills),
        Sig(P + "h0", "g0 dino_h", "analog", lo=0, hi=136),
        Sig(P + "sc0", "g0 score", "bus", fmt=WV.fmt_bcd),
        Sig(P + "jump1", "g1 jump"),
        Sig(P + "st1", "g1 state", "state", states=states, fills=fills),
        Sig(P + "c1a", "g1 障礙物 x", "analog", lo=0, hi=640, gate=P + "on1a"),
        Sig(P + "g1.over_t", "g1 over_t", "analog", lo=0, hi=63),
    ]
    v = WV.Vcd(WV.vcd_path(TB), [s.name for s in sigs] + [P + "on1a"])

    def first(name, val, after=0.0):
        return next(t for t in v.edges(name, val) if t > after)

    rst_off = first(P + "rst", 0)
    run0 = first(P + "st0", 1)
    rs0 = first(P + "rs0", 1)
    run1 = first(P + "st1", 1)
    over1 = first(P + "st1", 2)
    ign = first(P + "jump1", 1, over1)
    rerun = first(P + "st1", 1, over1)
    rst_on = first(P + "rst", 1, rst_off)
    obst = first(P + "on1a", 1)

    windows = [
        Window(0, run0 + 2500, "g0：跳一下開始", 1.0),
        Window(rs0 - 500, run1 + 600, "KEY0 重來、g1 開始", 0.75),
        Window(obst - 300, rerun + 400, "g1：撞到 → OVER，等滿 60 tick（1 秒）才能再開", 1.9),
        Window(rst_on - 60, v.end, "reset", 0.4),
    ]
    marks = [
        Mark(run0, "跳 → RUN"),
        Mark(rs0, "KEY0", "end"),
        Mark(run1, "g1 RUN", "start"),
        Mark(over1, "撞到 → OVER", "end"),
        Mark(ign, "跳：不理", "start"),
        Mark(rerun, "跳 → RUN", "end"),
        Mark(rst_on, "reset", "end"),
    ]
    WV.render_wave(
        "wave_dino_game", v, sigs, windows,
        "tb_dino_game：跳 → 開始，撞到 → OVER，1 秒後跳 → 重新開始，KEY0 隨時重來",
        marks,
        note="tick 在模擬裡每 3 個時脈一次（代替 60 Hz）；g0 沒有障礙物，g1 有。")


if __name__ == "__main__":
    main()
