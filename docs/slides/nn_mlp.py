"""Sketch of a fully connected network: 784 inputs (28x28 pixels), one hidden layer, 10 outputs."""
from slides_lib import *

CY = 540
IN_X, HID_X, OUT_X = 620, 1080, 1540
NODE_R = 30


def column(x, n_top, n_bot, gap, dots=True):
    """Circle centres for a layer drawn as n_top circles, a gap with dots, n_bot circles."""
    ys = []
    total = n_top + n_bot + (1 if dots else 0)
    y0 = CY - (total - 1) * gap / 2
    for i in range(total):
        if dots and i == n_top:
            continue
        ys.append(y0 + i * gap)
    dot_y = y0 + n_top * gap if dots else None
    return [(x, y) for y in ys], dot_y


inp, in_dot = column(IN_X, 4, 4, 92)
hid, hid_dot = column(HID_X, 3, 3, 100)
out, _ = column(OUT_X, 10, 0, 92, dots=False)

body = []
# connections
for a in inp:
    for b in hid:
        body.append(line(a[0] + NODE_R, a[1], b[0] - NODE_R, b[1], "#B9C6CE", 2, arrow=False))
for a in hid:
    for b in out:
        body.append(line(a[0] + NODE_R, a[1], b[0] - NODE_R, b[1], "#B9C6CE", 2, arrow=False))

for x, y in inp:
    body.append(circle(x, y, NODE_R, WHITE, SNOW_DARK, 6))
for x, y in hid:
    body.append(circle(x, y, NODE_R, WHITE, GREEN, 6))
for i, (x, y) in enumerate(out):
    body.append(circle(x, y, NODE_R + 4, WHITE, RED, 6))
    body.append(text(x, y + 2, str(i), 34, TEXT, 700))

for x, y in ((IN_X, in_dot), (HID_X, hid_dot)):
    for k in (-22, 0, 22):
        body.append(f'<circle cx="{x}" cy="{y + k}" r="6" fill="{TEXT}"/>')

# 28x28 pixel thumbnail of a handwritten-looking 7
GRID, CELL = 28, 9
gx, gy = 80, CY - GRID * CELL / 2
seven = set()
for c in range(7, 21):
    for r in (6, 7):
        seven.add((r, c))
for k in range(14):
    r = 8 + k
    c = 19 - k * 0.55
    seven.add((r, int(c)))
    seven.add((r, int(c) + 1))
body.append(f'<rect x="{gx}" y="{gy}" width="{GRID * CELL}" height="{GRID * CELL}" fill="#111"/>')
for r, c in seven:
    body.append(f'<rect x="{gx + c * CELL}" y="{gy + r * CELL}" width="{CELL}" height="{CELL}" fill="#F2F2F2"/>')
body.append(box(gx - 4, gy - 4, GRID * CELL + 8, GRID * CELL + 8, "none", SLATE, 4, 6))
body.append(line(gx + GRID * CELL + 24, CY, IN_X - NODE_R - 50, CY, TEXT, 6))

# labels
LBL_Y = 1030
body.append(text(gx + GRID * CELL / 2, CY + GRID * CELL / 2 + 50, "28×28 圖片", 34, TEXT, 600))
body.append(text(IN_X, LBL_Y, "輸入 784 像素", 36, SNOW_DARK, 700))
body.append(text(HID_X, LBL_Y, "隱藏層", 36, GREEN, 700))
body.append(text(OUT_X, LBL_Y, "輸出 0–9", 36, RED, 700))

write_and_render("nn_mlp", svg_doc("".join(body)))
