#!/usr/bin/env python3
"""Draw the default snowy background into assets/background.png (160x120, palette colors only).

Run once to get a starting picture, then open assets/background.png in Piskel and paint over it.
Running this again OVERWRITES the PNG, so only do that if you want the default back.

Layout (cells; each cell is 4x4 screen pixels):
    rows   0..99  scenery, scrolls slowly to the left in the game, so column 159 must join column 0
    rows 100..119 ground snow, does not scroll here (the game draws moving snow on it)

Usage (from final/):  python3 tools/make_background.py
"""
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from png_io import write_png  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
W, H, GROUND = 160, 120, 100


def palette():
    colors = {}
    for line in (ROOT / 'assets' / 'palette.txt').read_text().splitlines():
        if line.strip() and not line.startswith('#'):
            ch, hexv = line.split()[:2]
            colors[ch] = tuple(int(c, 16) * 17 for c in hexv)
    return colors


def wave(x, terms):
    """Sum of sines that repeats every W columns, so the picture wraps around."""
    return sum(a * math.sin(2 * math.pi * k * x / W + p) for a, k, p in terms)


def draw():
    pic = [['B'] * W for _ in range(H)]

    def put(x, y, ch):
        if 0 <= y < H:
            pic[y][x % W] = ch

    # Sky: light at the top, a little bluer lower down, with checkerboard rows between bands.
    for y in range(GROUND):
        for x in range(W):
            if y < 18:
                ch = '.'
            elif y < 26:
                ch = '.' if (x + y) % 2 else 'L'
            elif y < 40:
                ch = 'L'
            elif y < 48:
                ch = 'L' if (x + y) % 2 else 'B'
            else:
                ch = 'B'
            pic[y][x] = ch

    # Far mountains with snow caps.
    for x in range(W):
        top = round(58 - wave(x, [(9, 2, 0.0), (6, 3, 1.3), (3, 7, 0.5)]))
        for y in range(top, GROUND):
            pic[y][x] = 'b'
        if top < 54:
            for y in range(top, top + 3 + (x % 2)):
                pic[y][x] = 'W'

    # Near snowy hills.
    hill = [round(84 + wave(x, [(4, 2, 0.7), (2, 5, 0.0)])) for x in range(W)]
    for x in range(W):
        for y in range(hill[x], GROUND):
            pic[y][x] = 'S' if y == hill[x] or (y < hill[x] + 3 and (x + y) % 2) else 'W'

    # Small pine trees on the hills.
    for x0, size in [(6, 5), (27, 4), (41, 6), (66, 4), (79, 5), (118, 6), (133, 4), (150, 5)]:
        base = hill[x0 % W]
        top = base - 2 * size - 1
        for i in range(2 * size):
            y = top + i
            half = i // 2
            for dx in range(-half, half + 1):
                snow = (i % 4 == 3) and abs(dx) >= half - 1
                put(x0 + dx, y, 'W' if snow else ('D' if dx > 0 else 'G'))
        put(x0, top - 1, 'Y')
        put(x0, base - 1, 'N')
        put(x0, base, 'N')

    # A cabin with a red roof and a warm window.
    cx, base = 96, hill[96] + 1
    for y in range(base - 6, base):
        for x in range(cx - 6, cx + 7):
            put(x, y, 'N')
    for x, y in [(cx - 3, base - 4), (cx - 2, base - 4), (cx - 3, base - 3), (cx - 2, base - 3)]:
        put(x, y, 'Y')
    for x, y in [(cx + 2, base - 4), (cx + 3, base - 4), (cx + 2, base - 3), (cx + 3, base - 3)]:
        put(x, y, 'Y')
    for i in range(5):
        for x in range(cx - 8 + i, cx + 9 - i):
            put(x, base - 7 - i, 'W' if i == 4 or x in (cx - 8 + i, cx + 8 - i) else 'R')
    put(cx + 4, base - 13, 'K')
    put(cx + 4, base - 12, 'K')

    # Ground.
    for y in range(GROUND, H):
        for x in range(W):
            pic[y][x] = 'W'
    return pic


def main():
    colors = palette()
    pic = draw()
    out = ROOT / 'assets' / 'background.png'
    write_png(out, W, H, [[colors[ch] for ch in row] for row in pic])
    print(f'wrote {out.relative_to(ROOT)} ({W}x{H})')


if __name__ == '__main__':
    main()
