"""Shared helpers for the slide diagrams: palette, SVG primitives, PNG rendering.

Every diagram script builds an SVG string with these helpers, writes NAME.svg next to
itself, then renders NAME.png with headless Chrome (2x, 3840x2160 for a 1920x1080 canvas).

    python3 docs/slides/build_all.py          # regenerate every diagram
    python3 docs/slides/fsm_dino_game.py      # just one
"""
import math
import os
import subprocess
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))

RED = "#C8102E"
GREEN = "#1E7F4F"
SNOW = "#BFE3F5"
SNOW_DARK = "#4A90B8"
SLATE = "#2F4858"
TEXT = "#222222"
BG = "#F7FBFD"
WHITE = "#FFFFFF"
GRAY = "#A9B3BA"
GRAY_LIGHT = "#E4E9EC"
GRAY_DARK = "#5E6A72"
FONT = "PingFang TC, Heiti TC, sans-serif"

W, H = 1920, 1080
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"


def esc(s):
    return (str(s).replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;"))


def svg_doc(body, w=W, h=H, bg=BG):
    marker = []
    for name, color in (("g", GREEN), ("r", RED), ("k", TEXT), ("b", SNOW_DARK), ("s", SLATE), ("d", GRAY_DARK)):
        marker.append(
            f'<marker id="ah-{name}" viewBox="0 0 10 10" refX="8.5" refY="5" '
            f'markerWidth="5" markerHeight="5" orient="auto-start-reverse">'
            f'<path d="M0,0 L10,5 L0,10 z" fill="{color}"/></marker>')
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" '
            f'viewBox="0 0 {w} {h}" font-family="{FONT}">'
            f'<defs>{"".join(marker)}</defs>'
            f'<rect width="{w}" height="{h}" fill="{bg}"/>{body}</svg>')


def arrow_id(color):
    return {GREEN: "g", RED: "r", TEXT: "k", SNOW_DARK: "b", SLATE: "s", GRAY_DARK: "d"}.get(color, "k")


def text(x, y, s, size=32, color=TEXT, weight=400, anchor="middle", family=None):
    fam = f' font-family="{family}"' if family else ""
    return (f'<text x="{x}" y="{y}" font-size="{size}" fill="{color}" font-weight="{weight}" '
            f'text-anchor="{anchor}" dominant-baseline="central"{fam}>{esc(s)}</text>')


def lines(x, y, rows, size=32, color=TEXT, weight=400, anchor="middle", gap=1.3):
    """Several centred text rows; y is the vertical centre of the whole block.

    rows: list of str or (str, dict(size=, color=, weight=)).
    """
    items = [(r, {}) if isinstance(r, str) else r for r in rows]
    heights = [it[1].get("size", size) * gap for it in items]
    top = y - sum(heights) / 2
    out = []
    for (s, opt), hgt in zip(items, heights):
        out.append(text(x, top + hgt / 2, s, opt.get("size", size), opt.get("color", color),
                        opt.get("weight", weight), anchor))
        top += hgt
    return "".join(out)


def box(x, y, w, h, fill=WHITE, stroke=TEXT, sw=5, r=24, dash=None):
    d = f' stroke-dasharray="{dash}"' if dash else ""
    return (f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" ry="{r}" '
            f'fill="{fill}" stroke="{stroke}" stroke-width="{sw}"{d}/>')


def circle(cx, cy, r, fill=WHITE, stroke=TEXT, sw=5):
    return f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="{fill}" stroke="{stroke}" stroke-width="{sw}"/>'


def line(x1, y1, x2, y2, color=TEXT, sw=6, arrow=True, dash=None, start_arrow=False):
    d = f' stroke-dasharray="{dash}"' if dash else ""
    a = f' marker-end="url(#ah-{arrow_id(color)})"' if arrow else ""
    s = f' marker-start="url(#ah-{arrow_id(color)})"' if start_arrow else ""
    return (f'<line x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}" stroke="{color}" '
            f'stroke-width="{sw}" stroke-linecap="round"{d}{a}{s}/>')


def path(d, color=TEXT, sw=6, arrow=True, dash=None, fill="none"):
    ds = f' stroke-dasharray="{dash}"' if dash else ""
    a = f' marker-end="url(#ah-{arrow_id(color)})"' if arrow else ""
    return (f'<path d="{d}" stroke="{color}" stroke-width="{sw}" fill="{fill}" '
            f'stroke-linecap="round" stroke-linejoin="round"{ds}{a}/>')


def polyline(points, color=TEXT, sw=4, arrow=False, dash=None):
    d = "M" + " L".join(f"{x},{y}" for x, y in points)
    return path(d, color, sw, arrow, dash)


def on_circle(cx, cy, r, deg):
    """Point on a circle; 0 deg = right, 90 deg = down (SVG coordinates)."""
    t = math.radians(deg)
    return cx + r * math.cos(t), cy + r * math.sin(t)


def self_loop(cx, cy, r, deg, color=TEXT, sw=6, spread=28, reach=1.15):
    """Self loop sticking out of a circle state in direction deg."""
    x1, y1 = on_circle(cx, cy, r, deg - spread)
    x2, y2 = on_circle(cx, cy, r, deg + spread)
    c1x, c1y = on_circle(cx, cy, r * (1 + reach * 1.6), deg - spread * 1.6)
    c2x, c2y = on_circle(cx, cy, r * (1 + reach * 1.6), deg + spread * 1.6)
    return path(f"M{x1:.1f},{y1:.1f} C{c1x:.1f},{c1y:.1f} {c2x:.1f},{c2y:.1f} {x2:.1f},{y2:.1f}",
                color, sw)


def write_and_render(name, svg, w=W, h=H, scale=2):
    svg_path = os.path.join(HERE, name + ".svg")
    png_path = os.path.join(HERE, name + ".png")
    with open(svg_path, "w", encoding="utf-8") as f:
        f.write(svg)
    render(svg_path, png_path, w, h, scale)
    print("wrote", png_path)


def render(svg_path, png_path, w, h, scale=2, timeout=60):
    """Headless Chrome screenshot. Chrome writes the PNG but may not exit, so poll and kill."""
    if os.path.exists(png_path):
        os.remove(png_path)
    with tempfile.TemporaryDirectory() as prof:
        proc = subprocess.Popen(
            [CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars",
             f"--user-data-dir={prof}", f"--force-device-scale-factor={scale}",
             f"--window-size={w},{h}", f"--screenshot={png_path}",
             "file://" + svg_path],
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        deadline = time.time() + timeout
        last = -1
        while time.time() < deadline:
            if proc.poll() is not None and os.path.exists(png_path):
                break
            if os.path.exists(png_path):
                size = os.path.getsize(png_path)
                if size > 0 and size == last:
                    break
                last = size
            time.sleep(0.5)
        if proc.poll() is None:
            proc.kill()
            proc.wait()
    if not os.path.exists(png_path):
        raise RuntimeError(f"Chrome did not produce {png_path}")
