"""GTKWave screenshots for the slides: dino_game, jump_detect, frame_rx.

Writes docs/slides/gtkwave/<name>.gtkw (signals, zoom, state names) and, on macOS, opens each
one in GTKWave and saves the window as docs/slides/gtk_<name>.png.

    make dino_game jump_detect frame_rx      # VCDs in sim/waves/
    python3 docs/slides/gtkwave_shots.py     # .gtkw only:  --no-shot

Needs gtkwave and swiftc (for the window id that screencapture -l wants). The time ranges come
from the VCD, so they follow the testbenches.
"""
import math
import os
import subprocess
import sys
import time

import waveforms as WV

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "gtkwave")
WIN_W, WAVE_X = 1333, 245          # window width on this screen, x where the waves start
PS_PER_PX_AT_ZOOM0 = 0.005         # GTKWave: ps per pixel = 0.005 * 2**(-zoom)

BIN, HEX, DEC = "@28", "@22", "@24"
STATE = "@2022"                     # hex + translate filter file
ANALOG = "@8024"                    # analog step, decimal


def widths(vcd):
    """{full.name: '[msb:lsb]' or ''} from the VCD header."""
    out, scope = {}, []
    with open(vcd) as f:
        for line in f:
            if line.startswith("$scope"):
                scope.append(line.split()[2])
            elif line.startswith("$upscope"):
                scope.pop()
            elif line.startswith("$var"):
                p = line.split()
                rng = p[5] if len(p) > 6 and p[5].startswith("[") else ""
                out[".".join(scope + [p[4]])] = rng
            elif line.startswith("$enddefinitions"):
                break
    return out


def gtkw(name, tb, rows, t0, t1):
    """rows: (kind, path, alias, extra). kind: BIN/HEX/DEC/ANALOG/STATE or 'label'."""
    vcd = WV.vcd_path(tb)
    w = widths(vcd)
    ps_px = (t1 - t0) * 1000 / (WIN_W - WAVE_X - 20)
    zoom = -math.log2(ps_px / PS_PER_PX_AT_ZOOM0)
    lines = [
        f'[dumpfile] "{os.path.basename(vcd)}"',     # opened from sim/waves, so the title shows only the name
        f"[timestart] {int(t0 * 1000)}",
        f"*{zoom:.4f} -1" + " -1" * 26,
        "[size]",
        "[pos] 0 0",
        "[sst_expanded] 0",
        "[signals_width] 200",
    ]
    for kind, path, alias, extra in rows:
        if kind == "label":
            lines += ["@200", "-" + alias]
            continue
        full = f"{tb}.{path}"
        if full not in w:
            sys.exit(f"{full} not in {vcd}")
        if kind == STATE:
            filt = os.path.join(OUT, f"{name}_{path.replace('.', '_')}.txt")
            with open(filt, "w") as f:
                f.writelines(f"{v:X} {s}\n" for v, s in sorted(extra.items()))
            lines.append(f"^1 {filt}")
        lines.append(kind)
        lines.append(f"+{{{alias}}} {full}{w[full]}")
        if kind == ANALOG:
            lines += ["@20000"] + ["-"] * (extra or 2)
    n = sum(1 for k, *_ in rows) + sum((r[3] or 2) for r in rows if r[0] == ANALOG)
    lines[3] = f"[size] {WIN_W} {110 + 31 * n}"
    path = os.path.join(OUT, name + ".gtkw")
    with open(path, "w") as f:
        f.write("\n".join(lines) + "\n")
    return path


def shot(gtkw_path, png, tries=3):
    for _ in range(tries):
        if _shot(gtkw_path, png):
            print("[gtkwave]", os.path.relpath(png, HERE))
            return
    sys.exit(f"no GTKWave window for {gtkw_path}")


def _shot(gtkw_path, png):
    helper = os.path.join(OUT, "winid")
    if not os.path.exists(helper):
        subprocess.run(["swiftc", "-O", "-o", helper, os.path.join(HERE, "gtkwave_winid.swift")], check=True)
    subprocess.run(["pkill", "-x", "gtkwave"])
    p = subprocess.Popen(["gtkwave", "-r", os.path.join(HERE, "gtkwaverc"), gtkw_path], cwd=WV.WAVES,
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        wid = ""
        for _ in range(40):
            time.sleep(0.25)
            wid = subprocess.run([helper, str(p.pid)], capture_output=True, text=True).stdout.strip()
            if wid:
                break
        if not wid:
            return False
        time.sleep(1.5)
        subprocess.run(["screencapture", "-x", "-o", f"-l{wid}", png], check=True)
        return True
    finally:
        p.terminate()
        p.wait()


def first(v, name, val, after=0.0):
    return next(t for t in v.edges(name, val) if t > after)


def dino_game():
    tb, P = "tb_dino_game", "tb_dino_game."
    st = WV.read_states("rtl/game/dino_game.v", {"READY", "RUN", "OVER"})
    v = WV.Vcd(WV.vcd_path(tb), [P + "st1", P + "on1a"])
    run1 = first(v, P + "st1", 1)
    over1 = first(v, P + "st1", 2)
    rerun = first(v, P + "st1", 1, over1)
    rows = [
        (BIN, "jump1", "jump", None),
        (STATE, "st1", "state", st),
        (ANALOG, "h1", "dino_h", 3),
        (ANALOG, "c1a", "obstacle_x", 3),
        (BIN, "on1a", "obstacle_on", None),
        (ANALOG, "g1.over_t", "over_t", 2),
    ]
    return gtkw("dino_game", tb, rows, run1 - 1500, rerun + 600)


def jump_detect():
    tb, P = "tb_jump_detect", "tb_jump_detect."
    st = WV.read_states("rtl/jump/jump_detect.v", {"NONE", "CALIB", "STAND", "AIR"})
    v = WV.Vcd(WV.vcd_path(tb), [P + "phase"])
    air1 = first(v, P + "phase", 3)
    air2 = first(v, P + "phase", 3, air1 + 1000)
    land2 = first(v, P + "phase", 2, air2)
    air3 = first(v, P + "phase", 3, land2)
    rows = [
        (BIN, "sv", "stats_valid", None),
        (BIN, "head_ok", "head_ok", None),
        (DEC, "head", "head", None),
        (DEC, "base_row", "base_row", None),
        (DEC, "thr_row", "thr_row", None),
        (STATE, "phase", "phase", st),
        (BIN, "jump", "jump", None),
        (DEC, "jumps", "jumps", None),
    ]
    return gtkw("jump_detect", tb, rows, air2 - 300, air3 + 200)


def frame_rx():
    tb, P = "tb_frame_rx", "tb_frame_rx."
    st = WV.read_states("rtl/silhouette/frame_rx.v", {"S_IDLE", "S_DATA", "S_CHECK"})
    v = WV.Vcd(WV.vcd_path(tb), [P + "data", P + "good"])
    fe = next(t for t, x in v.changes[P + "data"] if WV.to_int(x) == 0xFE)
    good1 = first(v, P + "good", 1)
    rows = [
        (BIN, "valid", "valid", None),
        (HEX, "data", "data", None),
        (STATE, "dut.state", "state", st),
        (BIN, "we", "we", None),
        (DEC, "waddr", "waddr", None),
        (HEX, "dut.xsum", "xsum", None),
        (BIN, "good", "good", None),
        (BIN, "bad", "bad", None),
    ]
    return gtkw("frame_rx", tb, rows, good1 - 800, good1 + 500)


def main():
    os.makedirs(OUT, exist_ok=True)
    for make in (dino_game, jump_detect, frame_rx):
        path = make()
        if "--no-shot" not in sys.argv:
            shot(path, os.path.join(HERE, f"gtk_{make.__name__}.png"))


if __name__ == "__main__":
    main()
