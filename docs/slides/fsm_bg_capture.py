"""State diagram of rtl/game/bg_capture.v (IDLE / COUNT).

Block 2 of the code:
  IDLE : start                      -> COUNT   (digit = 3)
  COUNT: digit_done && digit == 1   -> IDLE    (send pulse, take the background)
  start during COUNT is ignored; one digit = TICKS_PER_DIGIT VGA ticks = 1 s.
"""
from fsm_common import *

R = 140
IDLE = (560, 560)
COUNT = (1360, 560)

body = []
body.append(state(IDLE, "IDLE", "待命", SNOW_DARK, R, 36))
body.append(state(COUNT, "COUNT", "倒數 3 2 1", GREEN, R, 34))
body.append(entry(IDLE, R, 180, 170))

svg, (px, py) = arc(IDLE, COUNT, GREEN, R, bend=170)
body.append(svg)
body.append(label(px, py - 50, ["按 KEY1", "start 脈衝"], GREEN, 40))

svg, (px, py) = arc(COUNT, IDLE, RED, R, bend=170)
body.append(svg)
body.append(label(px, py + 60, ["數到 1 又滿 1 秒", "送出 send，拍背景"], RED, 40))

body.append(loop(IDLE, R, -90, SNOW_DARK, ["沒按"]))
body.append(loop(COUNT, R, -90, GREEN, ["每秒減 1", "再按 KEY1 不理"]))

body.append(note(30, 1040, "active = 1 只在 COUNT（Moore）；一個數字 = 60 個 VGA tick = 1 秒"))

write_and_render("fsm_bg_capture", svg_doc("".join(body)))
