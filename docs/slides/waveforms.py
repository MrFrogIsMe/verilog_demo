"""VCD -> PNG waveform renderer for the slides (a plain logic-analyzer look).

No extra packages: the VCD is parsed here, the picture is an SVG drawn with slides_lib
and rendered to PNG by headless Chrome (slides_lib.render).

    python3 docs/slides/waveforms.py           # all four wave_*.png
    python3 docs/slides/wave_uart.py           # just one

A picture is one or more time windows side by side (with a break mark between them),
signals stacked as rows: 1-bit signals as square waves, buses as hex / decimal / state-name
segments. State names come from the localparams in the RTL file (read_states).
"""
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import slides_lib as L  # noqa: E402

ROOT = os.path.abspath(os.path.join(L.HERE, "..", ".."))
WAVES = os.path.join(ROOT, "sim", "waves")

# ---------------------------------------------------------------- VCD parsing

_TS_UNITS = {"s": 1e12, "ms": 1e9, "us": 1e6, "ns": 1e3, "ps": 1.0, "fs": 1e-3}


class Vcd:
    """Value changes of the requested signals. Times are kept in ns."""

    def __init__(self, path, names):
        self.path = path
        self.changes = {n: [] for n in names}
        self.width = {}
        self.end = 0.0
        self._parse(path, set(names))
        missing = [n for n in names if n not in self.width]
        if missing:
            raise KeyError(f"{os.path.basename(path)}: signals not found: {missing}")

    def _parse(self, path, wanted):
        code_to_names = {}
        scope = []
        scale_ns = 1e-3  # default 1ps
        t = 0.0
        with open(path, encoding="utf-8", errors="replace") as f:
            header = True
            ts_buf = None
            for raw in f:
                line = raw.strip()
                if not line:
                    continue
                if header:
                    if ts_buf is not None:
                        if line.startswith("$end"):
                            m = re.match(r"(\d+)\s*(\w+)", ts_buf.strip())
                            scale_ns = int(m.group(1)) * _TS_UNITS[m.group(2)] / 1e3
                            ts_buf = None
                        else:
                            ts_buf += " " + line
                        continue
                    if line.startswith("$timescale"):
                        rest = line[len("$timescale"):].replace("$end", "").strip()
                        if "$end" in line and rest:
                            m = re.match(r"(\d+)\s*(\w+)", rest)
                            scale_ns = int(m.group(1)) * _TS_UNITS[m.group(2)] / 1e3
                        else:
                            ts_buf = rest
                    elif line.startswith("$scope"):
                        scope.append(line.split()[2])
                    elif line.startswith("$upscope"):
                        scope.pop()
                    elif line.startswith("$var"):
                        parts = line.split()
                        width, code, name = int(parts[2]), parts[3], parts[4]
                        full = ".".join(scope + [name])
                        if full in wanted:
                            code_to_names.setdefault(code, []).append(full)
                            self.width[full] = width
                    elif line.startswith("$enddefinitions"):
                        header = False
                    continue
                c = line[0]
                if c == "#":
                    t = int(line[1:]) * scale_ns
                    self.end = t
                elif c in "01xzXZ":
                    self._put(code_to_names, line[1:], t, c.lower())
                elif c in "bB":
                    val, code = line[1:].split()
                    self._put(code_to_names, code, t, val.lower())
                elif c in "rR":
                    val, code = line[1:].split()
                    self._put(code_to_names, code, t, val)

    def _put(self, code_to_names, code, t, val):
        for n in code_to_names.get(code, ()):
            ch = self.changes[n]
            if ch and ch[-1][0] == t:
                ch[-1] = (t, val)
            elif not ch or ch[-1][1] != val:
                ch.append((t, val))

    def value_at(self, name, t):
        v = None
        for tt, val in self.changes[name]:
            if tt > t:
                break
            v = val
        return v

    def edges(self, name, val=None):
        """Times where the signal changes (to val, if given)."""
        out = []
        for tt, v in self.changes[name][1:]:
            if val is None or to_int(v) == val:
                out.append(tt)
        return out


def to_int(v):
    if v is None or any(ch in v for ch in "xz"):
        return None
    return int(v, 2)


def read_states(rtl_path, names=None):
    """{value: name} from `localparam ... NAME = 2'd0, ...` in an RTL file.

    names: the localparam names to keep (in case the file has other numeric constants).
    A leading S_ is dropped from the shown name (S_IDLE -> IDLE).
    """
    with open(os.path.join(ROOT, rtl_path), encoding="utf-8") as f:
        src = f.read()
    out = {}
    for block in re.findall(r"localparam\b(.*?);", src, re.S):
        for name, base, digits in re.findall(r"([A-Z_][A-Z0-9_]*)\s*=\s*\d*'([dhb])([0-9a-fA-F_]+)", block):
            if names is not None and name not in names:
                continue
            val = int(digits.replace("_", ""), {"d": 10, "h": 16, "b": 2}[base])
            out[val] = name[2:] if name.startswith("S_") else name
    return out


# ---------------------------------------------------------------- formatting

def fmt_hex(v, width):
    n = to_int(v)
    if n is None:
        return "x"
    return format(n, "0%dX" % max(1, (width + 3) // 4))


def fmt_dec(v, width, signed=False):
    n = to_int(v)
    if n is None:
        return "x"
    if signed and n >= 1 << (width - 1):
        n -= 1 << width
    return str(n)


def fmt_bcd(v, width):
    n = to_int(v)
    if n is None:
        return "x"
    return str(int(format(n, "X")))


def fmt_state(states):
    def f(v, width):
        n = to_int(v)
        return "x" if n is None else states.get(n, str(n))
    return f



# ---------------------------------------------------------------- drawing

NAME_W = 380           # left column with signal names
RIGHT_PAD = 40
CAPTION_Y = 50
TITLE_Y = 128          # window titles
LANE_H = 38            # one row of event labels
LANES = 2
TOP = 236              # plot starts here
AXIS_H = 64
GAP = 46               # space between windows (break mark)
BIT_COLOR = "#1E6FB8"
ANALOG_COLOR = "#1E7F4F"
BUS_FILL = "#EAF3FA"
BUS_STROKE = "#1E6FB8"
STATE_FILLS = {0: "#ECEFF1", 1: "#D7F0E0", 2: "#FAD9D9", 3: "#FFF0C2"}
# state colours by meaning: idle / waiting = gray, working = green, in progress = yellow, error = red
IDLE_C, WORK_C, BUSY_C, ERR_C, ALT_C = "#ECEFF1", "#D7F0E0", "#FFF0C2", "#FAD9D9", "#DCEBF8"
GRID = "#E4E9EC"
MARK = "#C8102E"
MONO = "Menlo, monospace"


class Sig:
    """One row.

    kind: 'bit' (square wave), 'bus' (value segments), 'state' (segments named from states),
          'analog' (step line from lo to hi; gate = 1-bit signal, drawn only where it is 1).
    """

    def __init__(self, name, label, kind="bit", fmt=None, states=None, lo=0, hi=None, gate=None,
                 fills=None):
        self.name, self.label, self.kind = name, label, kind
        self.fills = fills or {}
        self.states, self.lo, self.hi, self.gate = states, lo, hi, gate
        if kind == "state" and fmt is None:
            fmt = fmt_state(states)
        self.fmt = fmt or fmt_hex


class Window:
    def __init__(self, t0, t1, title="", weight=1.0):
        self.t0, self.t1, self.title, self.weight = t0, t1, title, weight


class Mark:
    """Red dashed line at time t with a label above the plot. anchor: middle / start / end."""

    def __init__(self, t, label, anchor="middle"):
        self.t, self.label, self.anchor = t, label, anchor


def _nice_step(span, target):
    raw = span / max(target, 1)
    mag = 10 ** int(f"{raw:e}".split("e")[1])
    for m in (1, 2, 5, 10):
        if raw <= m * mag:
            return m * mag
    return 10 * mag


def _fmt_time(t_ns):
    if t_ns >= 1e6:
        return f"{t_ns / 1e6:.4g} ms"
    if t_ns >= 1e3:
        return f"{t_ns / 1e3:.4g} µs"
    return f"{t_ns:.4g} ns"


def _segments(changes, t0, t1):
    """[[start, end, value]] covering [t0, t1]."""
    segs = []
    cur = None
    for tt, v in changes:
        if tt <= t0:
            cur = v
            continue
        if tt >= t1:
            break
        segs.append([segs[-1][1] if segs else t0, tt, cur])
        cur = v
    segs.append([segs[-1][1] if segs else t0, t1, cur])
    return [s for s in segs if s[1] > s[0]]


def _widen_pulses(segs, px_per_t, min_px=4.0):
    """Keep 1-clock pulses visible: a high piece thinner than min_px borrows from the next low."""
    out = [list(s) for s in segs]
    for i, s in enumerate(out):
        w = (s[1] - s[0]) * px_per_t
        if s[2] == "1" and w < min_px and i + 1 < len(out):
            dt = min((min_px - w) / px_per_t, out[i + 1][1] - out[i + 1][0])
            s[1] += dt
            out[i + 1][0] += dt
    return [s for s in out if s[1] > s[0]]


def _bit_row(segs, X, y_hi, y_lo):
    out, pts = [], []
    for a, b, v in segs:
        xa, xb = X(a), X(b)
        if v not in ("0", "1"):
            ym = (y_hi + y_lo) / 2
            out.append(f'<rect x="{xa:.1f}" y="{y_hi:.1f}" width="{xb - xa:.1f}" '
                       f'height="{y_lo - y_hi:.1f}" fill="#F6D7D7"/>')
            pts += [(xa, ym), (xb, ym)]
            continue
        if v == "1":
            out.append(f'<rect x="{xa:.1f}" y="{y_hi:.1f}" width="{xb - xa:.1f}" '
                       f'height="{y_lo - y_hi:.1f}" fill="{BIT_COLOR}" fill-opacity="0.12"/>')
        y = y_hi if v == "1" else y_lo
        pts += [(xa, y), (xb, y)]
    d = "M" + " L".join(f"{x:.1f},{y:.1f}" for x, y in pts)
    out.append(f'<path d="{d}" fill="none" stroke="{BIT_COLOR}" stroke-width="4"/>')
    return "".join(out)


def _text_w(s, fs):
    return sum(fs * (1.0 if ord(ch) > 0x2E80 else 0.62) for ch in s)


def _merge_narrow(segs, X, min_px=30.0):
    """Runs of segments narrower than min_px become one band with value '…' (too dense to read)."""
    out = []
    for a, b, v in segs:
        narrow = X(b) - X(a) < min_px
        if narrow and out and out[-1][3]:
            out[-1][1] = b
        else:
            out.append([a, b, v, narrow])
    return [(a, b, ("dense" if n and X(b) - X(a) >= min_px else v)) for a, b, v, n in out]


def _bus_row(sig, segs, X, y_hi, y_lo, width, font):
    out = []
    if sig.kind != "state":
        segs = _merge_narrow(segs, X)
    ym = (y_hi + y_lo) / 2
    for i, (a, b, v) in enumerate(segs):
        xa, xb = X(a), X(b)
        w = xb - xa
        dense = v == "dense"
        txt = "" if dense else (sig.fmt(v, width) if v is not None else "x")
        if txt == "" and not dense:
            continue   # a formatter can blank a stretch (nothing drawn there)
        n = 0 if dense else to_int(v)
        if sig.kind == "state":
            name = sig.states.get(n) if n is not None else None
            fill = (sig.fills.get(name) or STATE_FILLS.get(n, "#E6E0F5")) if n is not None else "#F6D7D7"
        else:
            fill = BUS_FILL if n is not None else "#F6D7D7"
        if dense:
            fill = "#CFE2F0"
        k = min(9.0, w / 2)
        lk = k if i > 0 else 0
        rk = k if i < len(segs) - 1 else 0
        d = (f"M{xa:.1f},{ym:.1f} L{xa + lk:.1f},{y_hi:.1f} L{xb - rk:.1f},{y_hi:.1f} "
             f"L{xb:.1f},{ym:.1f} L{xb - rk:.1f},{y_lo:.1f} L{xa + lk:.1f},{y_lo:.1f} Z")
        out.append(f'<path d="{d}" fill="{fill}" stroke="{BUS_STROKE}" stroke-width="2.5" '
                   f'stroke-linejoin="round"/>')
        room = w - k - 6
        if dense:
            continue
        for fs in (font, int(font * 0.8), int(font * 0.68)):
            if _text_w(txt, fs) <= room:
                out.append(L.text((xa + xb) / 2, ym + 1, txt, fs, L.TEXT,
                                  700 if sig.kind == "state" else 500, family=MONO))
                break
    return "".join(out)


def _analog_row(sig, segs, gate_segs, X, y_hi, y_lo, width):
    """Step plot of an unsigned/signed value between sig.lo and sig.hi."""
    vals = [to_int(v) for _, _, v in segs]
    hi = sig.hi if sig.hi is not None else max([v for v in vals if v is not None] + [1])
    lo = sig.lo

    def Y(n):
        n = max(lo, min(hi, n))
        return y_lo - (n - lo) / max(hi - lo, 1) * (y_lo - y_hi)

    def gated(t):
        if gate_segs is None:
            return True
        for a, b, v in gate_segs:
            if a <= t < b:
                return v == "1"
        return False

    out = [f'<line x1="{X(segs[0][0]):.1f}" y1="{y_lo:.1f}" x2="{X(segs[-1][1]):.1f}" y2="{y_lo:.1f}" '
           f'stroke="{L.GRAY}" stroke-width="2"/>']
    path, prev = [], None
    for a, b, v in segs:
        n = to_int(v)
        if n is not None and width > 1 and sig.lo < 0 and n >= 1 << (width - 1):
            n -= 1 << width
        # split by gate boundaries
        cuts = [a, b]
        if gate_segs is not None:
            cuts = sorted({a, b} | {g[0] for g in gate_segs if a < g[0] < b})
        for ca, cb in zip(cuts, cuts[1:]):
            if n is None or not gated(ca):
                if path:
                    out.append(_poly(path))
                path, prev = [], None
                continue
            y = Y(n)
            if prev is not None:
                path.append((X(ca), prev))
            path.append((X(ca), y))
            path.append((X(cb), y))
            prev = y
    if path:
        out.append(_poly(path))
    best = None
    for a, b, v in segs:
        n = to_int(v)
        if n is not None and gated(a) and (best is None or n > best[0]):
            best = (n, a, b)
    if best is not None and best[0] > lo:
        n, a, b = best
        x = min(max((X(a) + X(b)) / 2, X(segs[0][0]) + 30), X(segs[-1][1]) - 30)
        ty = Y(n) - 16 if Y(n) - 26 >= y_hi - 6 else Y(n) + 18   # above the line when it fits
        out.append(L.text(x, ty, str(n), 22, ANALOG_COLOR, 700, family=MONO))
    return "".join(out)


def _poly(pts):
    d = "M" + " L".join(f"{x:.1f},{y:.1f}" for x, y in pts)
    return (f'<path d="{d}" fill="none" stroke="{ANALOG_COLOR}" stroke-width="4" '
            f'stroke-linejoin="round"/>')


def _lanes(items):
    """Greedy lane choice so event labels do not overlap. items: (x0, x1) -> lane index."""
    ends = [-1e9] * LANES
    lanes = []
    for x0, x1 in items:
        for k in range(LANES):
            if x0 > ends[k] + 8:
                ends[k] = x1
                lanes.append(k)
                break
        else:
            lanes.append(LANES - 1)
    return lanes


def render_wave(name, vcd, sigs, windows, caption, marks=(), value_font=26, note=None):
    """Draw docs/slides/NAME.svg and render NAME.png (1920x1080 canvas, 2x pixels)."""
    W, H = L.W, L.H
    n = len(sigs)
    plot_top = TOP
    bottom_room = AXIS_H + (46 if note else 0)
    rh = (H - plot_top - bottom_room) / n
    plot_bottom = plot_top + rh * n
    x_left, x_right = NAME_W, W - RIGHT_PAD
    avail = x_right - x_left - GAP * (len(windows) - 1)
    tot_w = sum(w.weight for w in windows)
    body = []

    body.append(L.text(40, CAPTION_Y, caption, 40, L.TEXT, 700, anchor="start"))
    body.append(f'<line x1="40" y1="88" x2="{W - 40}" y2="88" stroke="{L.GRAY_LIGHT}" stroke-width="3"/>')

    for i, s in enumerate(sigs):
        y0 = plot_top + i * rh
        if i % 2 == 0:
            body.append(f'<rect x="20" y="{y0:.1f}" width="{W - 40}" height="{rh:.1f}" fill="#F4F7F9"/>')
        body.append(L.text(x_left - 22, y0 + rh / 2, s.label, 30, L.TEXT, 600, anchor="end", family=MONO))

    label_items = []   # (x0, x1, x, label) for event labels, all windows
    win_px = []
    xs = x_left
    for win in windows:
        ww = avail * win.weight / tot_w
        xa, xb = xs, xs + ww
        win_px.append((xa, xb))
        span = win.t1 - win.t0
        ppt = ww / span

        def X(t, xa=xa, t0=win.t0, ppt=ppt):
            return xa + (t - t0) * ppt

        step = _nice_step(span, max(2, int(ww / 200)))
        g = (win.t0 // step + 1) * step
        while g < win.t1:
            gx = X(g)
            if gx - xa > 40 and xb - gx > 40:
                body.append(f'<line x1="{gx:.1f}" y1="{plot_top}" x2="{gx:.1f}" y2="{plot_bottom:.1f}" '
                            f'stroke="{GRID}" stroke-width="2"/>')
                body.append(L.text(gx, plot_bottom + 26, _fmt_time(g), 24, L.GRAY_DARK))
            g += step
        body.append(f'<line x1="{xa:.1f}" y1="{plot_bottom:.1f}" x2="{xb:.1f}" y2="{plot_bottom:.1f}" '
                    f'stroke="{L.GRAY}" stroke-width="3"/>')
        if win.title:
            body.append(f'<rect x="{xa:.1f}" y="{TITLE_Y - 22}" width="{ww:.1f}" height="44" rx="8" '
                        f'fill="#EAF1F5"/>')
            tfs = 28
            while tfs > 20 and _text_w(win.title, tfs) > ww - 16:
                tfs -= 1
            body.append(L.text((xa + xb) / 2, TITLE_Y, win.title, tfs, L.SLATE, 700))

        for i, s in enumerate(sigs):
            y0 = plot_top + i * rh
            pad = max(8.0, rh * 0.17)
            y_hi, y_lo = y0 + pad, y0 + rh - pad
            segs = _segments(vcd.changes[s.name], win.t0, win.t1)
            if s.kind == "bit":
                body.append(_bit_row(_widen_pulses(segs, ppt), X, y_hi, y_lo))
            elif s.kind == "analog":
                gsegs = _segments(vcd.changes[s.gate], win.t0, win.t1) if s.gate else None
                body.append(_analog_row(s, segs, gsegs, X, y_hi, y_lo, vcd.width[s.name]))
            else:
                body.append(_bus_row(s, segs, X, y_hi, y_lo, vcd.width[s.name], value_font))

        for m in marks:
            if win.t0 <= m.t <= win.t1:
                mx = X(m.t)
                body.append(f'<line x1="{mx:.1f}" y1="{plot_top - 4}" x2="{mx:.1f}" '
                            f'y2="{plot_bottom:.1f}" stroke="{MARK}" stroke-width="3" '
                            f'stroke-dasharray="10,8"/>')
                lw = _text_w(m.label, 24) + 18
                x0 = {"start": mx - 2, "end": mx - lw + 2}.get(m.anchor, mx - lw / 2)
                label_items.append((x0, x0 + lw, mx, m.label))
        xs = xb + GAP

    order = sorted(range(len(label_items)), key=lambda i: label_items[i][0])
    lanes = _lanes([label_items[i][:2] for i in order])
    for i, lane in zip(order, lanes):
        x0, x1, mx, label = label_items[i]
        y1 = plot_top - 4 - lane * LANE_H
        y0 = y1 - LANE_H + 6
        if lane:
            body.append(f'<line x1="{mx:.1f}" y1="{y1:.1f}" x2="{mx:.1f}" y2="{plot_top - 4}" '
                        f'stroke="{MARK}" stroke-width="3" stroke-dasharray="10,8"/>')
        body.append(f'<rect x="{x0:.1f}" y="{y0:.1f}" width="{x1 - x0:.1f}" height="{y1 - y0:.1f}" '
                    f'rx="6" fill="{MARK}"/>')
        body.append(L.text((x0 + x1) / 2, (y0 + y1) / 2 + 1, label, 24, L.WHITE, 600))

    for (xa, xb), (na, nb) in zip(win_px, win_px[1:]):
        cx = (xb + na) / 2
        body.append(f'<rect x="{xb + 3:.1f}" y="{plot_top - 2}" width="{na - xb - 6:.1f}" '
                    f'height="{plot_bottom - plot_top + 4:.1f}" fill="{L.WHITE}"/>')
        for dx in (-7, 7):
            pts, y, k = [], plot_top, 0
            while y <= plot_bottom:
                pts.append((cx + dx + (5 if k % 2 else -5), y))
                y += 14
                k += 1
            body.append(L.polyline(pts, L.GRAY_DARK, 3))

    if note:
        body.append(L.text(40, H - 28, note, 26, L.GRAY_DARK, 400, anchor="start"))

    svg = L.svg_doc("".join(body), W, H, bg=L.WHITE)
    L.write_and_render(name, svg)


def vcd_path(tb):
    return os.path.join(WAVES, tb + ".vcd")


def main():
    import importlib
    for mod in ("wave_dino_game", "wave_jump_detect", "wave_uart", "wave_frame_rx"):
        importlib.import_module(mod).main()


if __name__ == "__main__":
    main()
