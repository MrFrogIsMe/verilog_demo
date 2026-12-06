"""State diagram of rtl/camera/cam_frontend.v (IDLE / READ / USE / LEFT / RIGHT / DONE).

Transitions (HEAD version; the three-block rewrite keeps the same behaviour):
  IDLE : new_frame (frame_tgl changed)  -> READ   (row = col = 0)
  READ :                                -> USE    (RAM data arrives next clock)
  USE  : col == 39 -> LEFT, else col + 1 -> READ
  LEFT :                                -> RIGHT  (write left edge)
  RIGHT: row == 59 -> DONE, else row + 1 -> READ (write right edge)
  DONE :                                -> IDLE   (good pulse)
"""
from fsm_common import *

R = 120
TY, BY = 330, 800
IDLE, READ, USE = (330, TY), (960, TY), (1590, TY)
DONE, RIGHT, LEFT = (330, BY), (960, BY), (1590, BY)

body = []
body.append(state(IDLE, "IDLE", "等新畫面", SNOW_DARK, R))
body.append(state(READ, "READ", "送 RAM 位址", GREEN, R))
body.append(state(USE, "USE", "是不是人", GREEN, R))
body.append(state(LEFT, "LEFT", "寫左邊界", SLATE, R))
body.append(state(RIGHT, "RIGHT", "寫右邊界", SLATE, R))
body.append(state(DONE, "DONE", "一張做完", SNOW_DARK, R))
body.append(entry(IDLE, R, 180, 100))


def edge(a, b, color, rows, bend=0, dx=0, dy=0, size=36):
    svg, (px, py) = arc(a, b, color, R, bend=bend)
    return svg + label(px + dx, py + dy, rows, color, size)


body.append(edge(IDLE, READ, GREEN, ["新的一張縮圖"], 0, 0, -44))
body.append(edge(READ, USE, GREEN, ["下個時脈", "RAM 出資料"], 70, 0, -64))
body.append(edge(USE, READ, GREEN, ["下一格"], 70, 0, 44))
body.append(edge(USE, LEFT, SLATE, ["40 格看完"], 0, 110, 0))
body.append(edge(LEFT, RIGHT, SLATE, ["下個時脈"], 0, 0, 44))
body.append(edge(RIGHT, READ, GREEN, ["下一列"], 0, 80, 0))
body.append(edge(RIGHT, DONE, SNOW_DARK, ["60 列做完"], 0, 0, 44))
body.append(edge(DONE, IDLE, SNOW_DARK, ["good 拉高"], 0, -100, 0))

body.append(loop(IDLE, R, -90, SNOW_DARK, ["沒有新畫面"]))

body.append(note(30, 1000, "一格 2 個時脈（READ 讀、USE 判斷）；一張 = 60 列 × 40 格"))
body.append(note(30, 1045, "LEFT、RIGHT 各寫一個邊界（沒有人寫 0x3F）；拍背景時在 DONE 累加張數"))

write_and_render("fsm_cam_frontend", svg_doc("".join(body)))
