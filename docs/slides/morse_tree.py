"""Morse code binary tree, 4 levels: dot = left, dash = right. Only the 26 letters.

Level 4 slots without a standard letter (..--, .-.-, ---., ----) are left out.
"""
from slides_lib import *

# code -> letter for every letter of length 1..4
LETTERS = {
    ".": "E", "-": "T",
    "..": "I", ".-": "A", "-.": "N", "--": "M",
    "...": "S", "..-": "U", ".-.": "R", ".--": "W", "-..": "D", "-.-": "K", "--.": "G", "---": "O",
    "....": "H", "...-": "V", "..-.": "F", ".-..": "L", ".--.": "P", ".---": "J",
    "-...": "B", "-..-": "X", "-.-.": "C", "-.--": "Y", "--..": "Z", "--.-": "Q",
}

LEVEL_Y = [110, 300, 490, 680, 870]
R = [46, 46, 44, 42, 38]
SLOT_W = W / 16


def pos(code):
    """Centre of the node for a code string (root = '')."""
    depth = len(code)
    idx = 0
    for ch in code:
        idx = idx * 2 + (1 if ch == "-" else 0)
    span = 16 >> depth                      # leaf slots under this node
    x = (idx * span + span / 2) * SLOT_W
    return x, LEVEL_Y[depth]


body = []
edges, nodes = [], []
codes = [""] + list(LETTERS)
for code in codes:
    x, y = pos(code)
    for ch in ".-":
        child = code + ch
        if child not in LETTERS:
            continue
        cx, cy = pos(child)
        color = GREEN if ch == "." else RED
        r0, r1 = R[len(code)], R[len(child)]
        # trim the line to the circle edges
        dx, dy = cx - x, cy - y
        d = (dx * dx + dy * dy) ** 0.5
        edges.append(line(x + dx / d * r0, y + dy / d * r0, cx - dx / d * r1, cy - dy / d * r1,
                          color, 7, arrow=False))

for code in codes:
    x, y = pos(code)
    r = R[len(code)]
    if code == "":
        nodes.append(circle(x, y, r, TEXT, TEXT, 5))
        nodes.append(text(x, y + 2, "開始", 28, WHITE, 700))
    else:
        nodes.append(circle(x, y, r, WHITE, SLATE, 5))
        nodes.append(text(x, y + 2, LETTERS[code], 44 if len(code) < 4 else 40, TEXT, 700))

body += edges + nodes

# legend
body.append(line(60, 980, 180, 980, GREEN, 9, arrow=False))
body.append(text(200, 980, "點 ·  往左", 36, GREEN, 700, "start"))
body.append(line(520, 980, 640, 980, RED, 9, arrow=False))
body.append(text(660, 980, "劃 —  往右", 36, RED, 700, "start"))
body.append(text(1880, 980, "例：C = — · — ·  →  右左右左", 34, TEXT, 400, "end"))

write_and_render("morse_tree", svg_doc("".join(body)))
