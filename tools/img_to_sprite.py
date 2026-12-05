#!/usr/bin/env python3
"""Shrink a drawing (PNG) into a sprite text file that tools/make_sprites.py reads.

Made for line drawings: black outlines, flat colors, plain light background.
The result is a starting point; expect to fix single cells (eyes, thin lines) by hand
in the .txt file or in Piskel afterwards.

Steps:
    1. background = transparent pixels, plus everything connected to the image border
       whose color is close to the corner color (flood fill), so the inside of a white
       body is kept even if it is the same color as the paper
    2. crop to the drawing, scale to fit W x H keeping the aspect ratio,
       centered left/right and standing on the bottom row
    3. each output cell looks at the source pixels it covers (see pick_cell)

Output:
    <out>.txt            one palette char per cell, "." = transparent (make_sprites input)
    <out>_preview.png    zoomed preview on a checkerboard, to look at quickly

Usage (from final/):
    python3 tools/img_to_sprite.py drawing.png assets/player_run_a --size 24x24
    python3 tools/img_to_sprite.py drawing.png assets/player_run_a --size 24x32 --line 0.12
Note: if assets/<name>.png also exists, make_sprites uses the PNG instead of the .txt.
Only PNG input (8-bit, non-interlaced); export JPG/HEIC to PNG first.
"""
import argparse
import sys
from collections import Counter, deque
from typing import NoReturn
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from png_io import read_png, write_png  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
PREVIEW_ZOOM = 12
DARK_LUMA = 90          # 0..255; darker than this counts as outline ink


def fail(msg) -> NoReturn:
    sys.exit(f'img_to_sprite: {msg}')


def read_palette():
    """[(char, (r, g, b))] without the transparent entry "."."""
    out = []
    for line in (ROOT / 'assets' / 'palette.txt').read_text().splitlines():
        if line.strip() and not line.startswith('#'):
            ch, hexv = line.split()[:2]
            if ch != '.':
                out.append((ch, tuple(int(c, 16) * 17 for c in hexv)))
    return out


def luma(rgb):
    r, g, b = rgb[:3]
    return (299 * r + 587 * g + 114 * b) // 1000


def color_dist(a, b):
    return sum((x - y) ** 2 for x, y in zip(a[:3], b[:3]))


def nearest_char(palette, rgb):
    return min(palette, key=lambda e: color_dist(e[1], rgb))[0]


def background_mask(w, h, rows, tol):
    """True where the pixel is background."""
    corner = rows[0][0]
    tol2 = 3 * tol * tol
    bg = [[px[3] < 128 for px in row] for row in rows]

    def similar(x, y):
        return color_dist(rows[y][x], corner) <= tol2

    seen = [[False] * w for _ in range(h)]
    queue = deque()
    for x in range(w):
        queue.extend([(x, 0), (x, h - 1)])
    for y in range(h):
        queue.extend([(0, y), (w - 1, y)])
    while queue:
        x, y = queue.popleft()
        if seen[y][x]:
            continue
        seen[y][x] = True
        if not (bg[y][x] or similar(x, y)):
            continue
        bg[y][x] = True
        for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            if 0 <= nx < w and 0 <= ny < h and not seen[ny][nx]:
                queue.append((nx, ny))
    return bg


def bounding_box(w, h, bg):
    ys = [y for y in range(h) if not all(bg[y])]
    xs = [x for x in range(w) if any(not bg[y][x] for y in ys)]
    if not ys or not xs:
        fail('no drawing found (everything looks like background); try a smaller --tol')
    return xs[0], ys[0], xs[-1] + 1, ys[-1] + 1


def pick_cell(pixels, palette, cover, line):
    """Decide one output cell from the source pixels it covers.

    pixels: list of (r, g, b, a) or None for background.
    cover:  min fraction of drawing pixels for the cell to be drawn at all.
    line:   min fraction of dark pixels (among drawing pixels) for the cell to become outline "K".
    Outline wins early on purpose: a 1-cell line is thinner than one cell, so a cell that is
    only partly crossed by ink should still show the line, or the outline breaks into dots.
    """
    fg = [p for p in pixels if p is not None]
    if not pixels or len(fg) < cover * len(pixels):
        return '.'
    dark = [p for p in fg if luma(p) < DARK_LUMA]
    if len(dark) >= line * len(fg):
        return 'K'
    light = [p for p in fg if luma(p) >= DARK_LUMA]
    votes = Counter(nearest_char(palette, p) for p in light)
    return votes.most_common(1)[0][0]


def convert(path, out_w, out_h, tol, cover, line):
    w, h, rows = read_png(path)
    bg = background_mask(w, h, rows, tol)
    x0, y0, x1, y1 = bounding_box(w, h, bg)
    scale = max((x1 - x0) / out_w, (y1 - y0) / out_h)   # source pixels per cell
    used_w = (x1 - x0) / scale
    left = (out_w - used_w) / 2                          # center left/right
    top = out_h - (y1 - y0) / scale                      # stand on the bottom row
    palette = read_palette()
    grid = []
    for cy in range(out_h):
        sy0 = y0 + (cy - top) * scale
        row = []
        for cx in range(out_w):
            sx0 = x0 + (cx - left) * scale
            pixels = []
            for sy in range(int(sy0), int(sy0 + scale)):
                for sx in range(int(sx0), int(sx0 + scale)):
                    inside = x0 <= sx < x1 and y0 <= sy < y1
                    pixels.append(rows[sy][sx] if inside and not bg[sy][sx] else None)
            row.append(pick_cell(pixels, palette, cover, line))
        grid.append(''.join(row))
    return grid


def write_preview(grid, path):
    colors = dict(read_palette())
    zoomed = []
    for y, line in enumerate(grid):
        for zy in range(PREVIEW_ZOOM):
            out = []
            for x, ch in enumerate(line):
                if ch == '.':
                    check = ((x * PREVIEW_ZOOM // 6) + (y * PREVIEW_ZOOM + zy) // 6) % 2
                    rgb = (200, 200, 200) if check else (240, 240, 240)
                else:
                    rgb = colors[ch]
                out.extend([rgb] * PREVIEW_ZOOM)
            zoomed.append(out)
    write_png(path, len(grid[0]) * PREVIEW_ZOOM, len(grid) * PREVIEW_ZOOM, zoomed)


def parse_size(text):
    try:
        w, h = (int(v) for v in text.lower().split('x'))
    except ValueError:
        raise argparse.ArgumentTypeError('size must look like 24x24')
    if not (4 <= w <= 64 and 4 <= h <= 64):
        raise argparse.ArgumentTypeError('size must be between 4 and 64 cells')
    return w, h


def main():
    ap = argparse.ArgumentParser(description='Turn a line drawing PNG into a sprite .txt')
    ap.add_argument('image', type=Path, help='input PNG')
    ap.add_argument('out', type=Path, help='output path without extension, e.g. assets/player_run_a')
    ap.add_argument('--size', type=parse_size, default=(24, 24), help='cells, default 24x24')
    ap.add_argument('--tol', type=int, default=24, help='background color tolerance per channel (default 24)')
    ap.add_argument('--cover', type=float, default=0.35, help='min drawing fraction for a cell (default 0.35)')
    ap.add_argument('--line', type=float, default=0.15, help='min ink fraction for an outline cell (default 0.15)')
    args = ap.parse_args()
    if not args.image.exists():
        fail(f'{args.image}: no such file')
    if args.image.suffix.lower() != '.png':
        fail('input must be a PNG')
    try:
        out_w, out_h = args.size
        grid = convert(args.image, out_w, out_h, args.tol, args.cover, args.line)
    except ValueError as err:
        fail(str(err))
    txt = args.out.with_suffix('.txt')
    preview = args.out.parent / f'{args.out.name}_preview.png'
    txt.write_text('\n'.join(grid) + '\n')
    write_preview(grid, preview)
    print('\n'.join(grid))
    print(f'wrote {txt} and {preview}')


if __name__ == '__main__':
    main()
