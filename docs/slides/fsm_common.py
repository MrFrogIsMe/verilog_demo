"""Small helpers shared by the fsm_*.py state diagrams (same look as fsm_dino_game.py).

state()  circle with the state name and a short Chinese subtitle
arc()    arrow from one state circle to another, straight (bend=0) or bowed
loop()   self loop plus its label
label()  centred text block on a background-coloured pad so crossing lines never hide it
"""
import math

from slides_lib import *

MONO = "Menlo, Consolas, monospace"


def text_w(s, size, mono=False):
    """Rough rendered width of s in px (CJK = 1 em, ASCII = 0.58 em, mono = 0.6 em)."""
    w = 0
    for ch in s:
        if ord(ch) > 0x2E80:
            w += size
        elif mono:
            w += 0.6 * size
        elif ch == " ":
            w += 0.3 * size
        else:
            w += 0.58 * size
    return w


def state(c, name, sub, color, r, sub_size=32):
    cx, cy = c
    name_size = min(46, int((2 * r - 50) / (0.68 * len(name))))
    return (circle(cx, cy, r, WHITE, color, 8)
            + text(cx, cy - 24, name, name_size, color, 700)
            + text(cx, cy + 34, sub, sub_size, TEXT))


def label(x, y, rows, color=TEXT, size=36, sub_size=32, pad=10, bg=BG):
    """rows: str or (str, dict(size=, weight=, color=, mono=)). First row bold by default."""
    items = []
    for i, r in enumerate(rows):
        s, opt = (r, {}) if isinstance(r, str) else r
        sz = opt.get("size", size if i == 0 else sub_size)
        items.append((s, sz, opt.get("weight", 700 if i == 0 else 400),
                      opt.get("color", color), opt.get("mono", False)))
    heights = [it[1] * 1.3 for it in items]
    width = max(text_w(s, sz, mono) for s, sz, _, _, mono in items)
    top = y - sum(heights) / 2
    out = [f'<rect x="{x - width / 2 - pad:.0f}" y="{top - 2:.0f}" width="{width + 2 * pad:.0f}" '
           f'height="{sum(heights) + 4:.0f}" rx="10" fill="{bg}"/>']
    for (s, sz, wt, col, mono), hgt in zip(items, heights):
        out.append(text(x, top + hgt / 2, s, sz, col, wt, "middle", MONO if mono else None))
        top += hgt
    return "".join(out)


def arc(a, b, color, ra, rb=None, bend=0, sw=7, gap=8):
    """Arrow from circle a to circle b. bend > 0 bows to the left of the travel direction
    (up when going right, down when going left). Returns (svg, peak_xy)."""
    rb = ra if rb is None else rb
    (x1, y1), (x2, y2) = a, b
    dx, dy = x2 - x1, y2 - y1
    L = math.hypot(dx, dy)
    nx, ny = dy / L, -dx / L
    mx, my = (x1 + x2) / 2, (y1 + y2) / 2
    cx, cy = mx + nx * bend, my + ny * bend
    a1 = math.degrees(math.atan2(cy - y1, cx - x1))
    a2 = math.degrees(math.atan2(cy - y2, cx - x2))
    sx, sy = on_circle(x1, y1, ra + 2, a1)
    ex, ey = on_circle(x2, y2, rb + gap, a2)
    if bend == 0:
        svg = line(sx, sy, ex, ey, color, sw)
    else:
        svg = path(f"M{sx:.1f},{sy:.1f} Q{cx:.1f},{cy:.1f} {ex:.1f},{ey:.1f}", color, sw)
    peak = (0.25 * sx + 0.5 * cx + 0.25 * ex, 0.25 * sy + 0.5 * cy + 0.25 * ey)
    return svg, peak


def label_size(rows, size=36, sub_size=32, pad=10):
    ws, hs = [], []
    for i, r in enumerate(rows):
        s, opt = (r, {}) if isinstance(r, str) else r
        sz = opt.get("size", size if i == 0 else sub_size)
        ws.append(text_w(s, sz, opt.get("mono", False)))
        hs.append(sz * 1.3)
    return max(ws) + 2 * pad, sum(hs)


def loop(c, r, deg, color, rows, gap=16, sw=6, size=36):
    """Self loop in direction deg with its label just outside the loop."""
    cx, cy = c
    w, h = label_size(rows, size)
    t = math.radians(deg)
    extent = abs(math.cos(t)) * w / 2 + abs(math.sin(t)) * h / 2
    lx, ly = on_circle(cx, cy, r * 1.75 + gap + extent, deg)
    return self_loop(cx, cy, r, deg, color, sw) + label(lx, ly, rows, color, size)


def entry(c, r, deg=180, length=130, color=TEXT, name="reset"):
    """Reset arrow pointing into the initial state from direction deg."""
    cx, cy = c
    x1, y1 = on_circle(cx, cy, r + length, deg)
    x2, y2 = on_circle(cx, cy, r + 8, deg)
    if abs(math.sin(math.radians(deg))) > 0.7:          # vertical: name past the tail
        lx, ly = on_circle(cx, cy, r + length + 24, deg)
        return line(x1, y1, x2, y2, color, 7) + text(lx, ly, name, 30, color, 600)
    return line(x1, y1, x2, y2, color, 7) + text(x1, y1 - 34, name, 30, color, 600)


def note(x, y, s, anchor="start", size=30):
    return text(x, y, s, size, "#555", 400, anchor)
