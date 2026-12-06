"""State diagram of rtl/uart/uart_tx.v (IDLE / START / DATA / STOP), 8N1, LSB first.

Block 2 of the code:
  IDLE : start                          -> START
  START: one bit time                   -> DATA
  DATA : one bit time and bit_idx == 7  -> STOP
  STOP : one bit time                   -> IDLE
busy = (state != IDLE).
"""
from fsm_common import *

R = 115
Y = 560
IDLE, START, DATA, STOP = (300, Y), (760, Y), (1220, Y), (1680, Y)

body = []
body.append(state(IDLE, "IDLE", "tx = 1", SNOW_DARK, R))
body.append(state(START, "START", "tx = 0", SLATE, R))
body.append(state(DATA, "DATA", "送 8 bit", GREEN, R))
body.append(state(STOP, "STOP", "tx = 1", SLATE, R))
body.append(entry(IDLE, R, 180, 110))


def straight(a, b, color, rows):
    svg, _ = arc(a, b, color, R)
    return svg + label((a[0] + b[0]) / 2, Y - 66, rows, color, 36)


body.append(straight(IDLE, START, SLATE, ["收到 start"]))
body.append(straight(START, DATA, GREEN, ["1 個位元後"]))
body.append(straight(DATA, STOP, SLATE, ["送完 8 bit"]))

# STOP -> IDLE (big arc on top)
svg, (px, py) = arc(STOP, IDLE, SNOW_DARK, R, bend=-560)
body.append(svg)
body.append(label(px, py - 56, ["1 個位元後，送完"], SNOW_DARK, 38))

body.append(loop(DATA, R, 90, GREEN, ["每個位元寬", "換下一個 bit"]))
body.append(loop(IDLE, R, 90, SNOW_DARK, ["沒有 start"]))

body.append(note(30, 1040, "busy = 不在 IDLE（Moore）；START、STOP 各停 1 個位元寬（5208 個時脈）"))

write_and_render("fsm_uart_tx", svg_doc("".join(body)))
