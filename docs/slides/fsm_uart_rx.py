"""State diagram of rtl/uart/uart_rx.v (IDLE / START / DATA / STOP), 8N1, LSB first.

Block 2 of the code:
  IDLE : rx low                         -> START
  START: half a bit later, rx still low -> DATA, rx high again (glitch) -> IDLE
  DATA : one bit time and bit_idx == 7  -> STOP
  STOP : one bit time                   -> IDLE  (stop bit 1: valid, 0: frame_err)
"""
from fsm_common import *

R = 115
Y = 560
IDLE, START, DATA, STOP = (300, Y), (760, Y), (1220, Y), (1680, Y)

body = []
body.append(state(IDLE, "IDLE", "線是高", SNOW_DARK, R))
body.append(state(START, "START", "確認起始", SLATE, R))
body.append(state(DATA, "DATA", "收 8 bit", GREEN, R))
body.append(state(STOP, "STOP", "停止位元", SLATE, R))
body.append(entry(IDLE, R, 180, 110))


def straight(a, b, color, rows):
    svg, _ = arc(a, b, color, R)
    return svg + label((a[0] + b[0]) / 2, Y - 66, rows, color, 36)


body.append(straight(IDLE, START, SLATE, ["rx 變低"]))
body.append(straight(START, DATA, GREEN, ["半個位元後", "還是低"]))
body.append(straight(DATA, STOP, SLATE, ["收滿 8 bit"]))

# START -> IDLE glitch (below)
svg, (px, py) = arc(START, IDLE, RED, R, bend=150)
body.append(svg)
body.append(label(px, py + 56, ["半個位元後變高", "毛刺，丟掉"], RED, 36))

# STOP -> IDLE (big arc on top)
svg, (px, py) = arc(STOP, IDLE, SNOW_DARK, R, bend=-560)
body.append(svg)
body.append(label(px, py - 76, ["再等 1 個位元", "停止位元是 1：valid；是 0：frame_err"],
                  SNOW_DARK, 38))

body.append(loop(DATA, R, 90, GREEN, ["每個位元寬", "在中點取 1 bit"]))

body.append(note(30, 1040, "9600 baud：1 個位元 = 5208 個時脈；其他時候留在原狀態（計數器在數）"))

write_and_render("fsm_uart_rx", svg_doc("".join(body)))
