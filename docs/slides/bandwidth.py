"""Why the web page sends left/right edges instead of the picture.

HC-05 at 115200 baud, 8N1 = 10 bits per byte -> 11,520 bytes/s.
  grayscale 40x60 picture (what the page works on): 2,400 B/frame -> at most 4.8 fps
  left/right edge per row: 0xFE + 120 + checksum = 122 B/frame -> at most 94 fps
Measured (docs/progress.md 2026/12/05): 26.1 fps, 0 lost, with at most 4 frames in flight.
Bars = highest frame rate the link allows; dashed line = 30 fps target.
"""
from slides_lib import *

BYTES_PER_S = 115200 // 10
rows = [
    ("灰階原圖 40×60", 2400, RED),
    ("每列左右邊界", 122, GREEN),
]

X0, X1 = 520, 1640            # 0 fps .. MAX_FPS
MAX_FPS = 100
BAR_H = 150
YS = [330, 640]


def fx(fps):
    return X0 + (X1 - X0) * fps / MAX_FPS


body = []
late = []   # drawn on top of the target line
body.append(text(60, 110, f"HC-05 115200 baud ≈ {BYTES_PER_S:,} B/s，最多能傳幾 fps？", 46, TEXT, 700, "start"))

# axis baseline
body.append(line(X0, 220, X0, 820, TEXT, 4, arrow=False))
for v in (0, 30, 60, 90):
    body.append(text(fx(v), 860, f"{v}", 30, "#666"))
body.append(text(fx(MAX_FPS) + 10, 860, "fps", 30, "#666", 400, "start"))

for (name, size, color), y in zip(rows, YS):
    fps = BYTES_PER_S / size
    body.append(text(X0 - 30, y - 28, name, 38, TEXT, 700, "end"))
    body.append(text(X0 - 30, y + 30, f"{size:,} B/幀", 34, "#555", 400, "end"))
    body.append(f'<rect x="{X0}" y="{y - BAR_H / 2}" width="{fx(fps) - X0:.0f}" height="{BAR_H}" '
                f'rx="14" fill="{color}"/>')
    if fps < 10:
        label = text(fx(fps) + 24, y, f"最多 {fps:.1f} fps", 52, color, 700, "start")
        late.append(f'<rect x="{fx(fps) + 14:.0f}" y="{y - 40}" width="400" height="80" fill="{BG}"/>')
        late.append(label)

# the edges bar: label inside the bar
fps_e = BYTES_PER_S / 122
body.append(text(fx(fps_e) - 30, YS[1] - 20, f"最多 {fps_e:.0f} fps", 52, WHITE, 700, "end"))

# 30 fps target line
tx = fx(30)
body.append(line(tx, 220, tx, 820, SLATE, 5, arrow=False, dash="16 12"))
body.append(text(tx + 14, 200, "目標 30 fps", 34, SLATE, 700, "start"))

body += late

# measured note under the edges bar
body.append(text(X0, 960, "實測（左右邊界、最多 4 幀在途）：26.1 fps，0 幀遺失", 40, GREEN, 700, "start"))

write_and_render("bandwidth", svg_doc("".join(body)))
