"""State diagram of rtl/silhouette/frame_rx.v (IDLE / DATA / CHECK).

Block 2 of the code (only moves when a byte arrives, valid = 1):
  IDLE : 0xFE                     -> DATA
  DATA : 0xFE                     -> DATA   (restart, previous frame counted bad)
         byte >= 0x40             -> IDLE   (bad frame)
         120th data byte          -> CHECK
  CHECK: 0xFE -> DATA (bad), any other byte -> IDLE (good if it equals the XOR, else bad)
"""
from fsm_common import *

R = 115
IDLE = (460, 770)
DATA = (960, 360)
CHECK = (1460, 770)

body = []
body.append(state(IDLE, "IDLE", "等開頭", SNOW_DARK, R))
body.append(state(DATA, "DATA", "收 120 個", GREEN, R))
body.append(state(CHECK, "CHECK", "比檢查碼", SLATE, R))
body.append(entry(IDLE, R, -150, 130))

# IDLE -> DATA (outer, upper-left) / DATA -> IDLE (inner)
svg, (px, py) = arc(IDLE, DATA, GREEN, R, bend=110)
body.append(svg)
body.append(label(px - 120, py - 30, ["收到 0xFE"], GREEN, 38))
svg, (px, py) = arc(DATA, IDLE, RED, R, bend=60)
body.append(svg)
body.append(label(px, py, ["資料 ≥ 0x40", "壞幀"], RED, 36))

# DATA -> CHECK (outer, upper-right) / CHECK -> DATA (inner)
svg, (px, py) = arc(DATA, CHECK, SLATE, R, bend=110)
body.append(svg)
body.append(label(px + 120, py - 30, ["第 120 個"], SLATE, 38))
svg, (px, py) = arc(CHECK, DATA, RED, R, bend=60)
body.append(svg)
body.append(label(px, py, ["收到 0xFE", "壞幀，從頭收"], RED, 36))

# CHECK -> IDLE (bottom)
svg, (px, py) = arc(CHECK, IDLE, SNOW_DARK, R, bend=0)
body.append(svg)
body.append(label(px, py + 64, ["收到檢查碼", "XOR 相同 good，不同 bad"], SNOW_DARK, 38))

# self loops
body.append(loop(DATA, R, -90, GREEN, ["資料 < 0x40：存起來", "0xFE：從頭收，壞幀"]))
body.append(loop(IDLE, R, 150, SNOW_DARK, ["其他位元組"]))

body.append(note(30, 1040, "一幀 = 0xFE、120 個資料、檢查碼；沒收到位元組時留在原狀態"))

write_and_render("fsm_frame_rx", svg_doc("".join(body)))
