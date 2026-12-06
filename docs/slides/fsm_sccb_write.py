"""State diagram of rtl/camera/sccb_write.v (IDLE / START / BITS / STOP).

Transitions (HEAD version; the three-block rewrite keeps the same behaviour):
  IDLE : start                        -> START  (busy = 1, load 27 bits)
  START: 2 quarters (SIOD low, then SIOC low) -> BITS
  BITS : 4 quarters per bit, after bit 26     -> STOP
  STOP : 4 quarters (SIOD released while SIOC high) -> IDLE (busy = 0)
"""
from fsm_common import *

R = 115
Y = 560
IDLE, START, BITS, STOP = (300, Y), (760, Y), (1220, Y), (1680, Y)

body = []
body.append(state(IDLE, "IDLE", "待命", SNOW_DARK, R))
body.append(state(START, "START", "起始條件", SLATE, R))
body.append(state(BITS, "BITS", "送 27 bit", GREEN, R))
body.append(state(STOP, "STOP", "結束條件", SLATE, R))
body.append(entry(IDLE, R, 180, 110))


def straight(a, b, color, rows):
    svg, _ = arc(a, b, color, R)
    return svg + label((a[0] + b[0]) / 2, Y - 66, rows, color, 36)


body.append(straight(IDLE, START, SLATE, ["收到 start"]))
body.append(straight(START, BITS, GREEN, ["2 拍後"]))
body.append(straight(BITS, STOP, SLATE, ["送完 27 bit"]))

svg, (px, py) = arc(STOP, IDLE, SNOW_DARK, R, bend=-560)
body.append(svg)
body.append(label(px, py - 56, ["4 拍後，busy = 0"], SNOW_DARK, 38))

body.append(loop(BITS, R, 90, GREEN, ["每 4 拍送 1 bit", "SIOC 低時換 SIOD"]))
body.append(loop(IDLE, R, 90, SNOW_DARK, ["沒有 start"]))

body.append(note(30, 1000, "27 bit = 裝置 ID、暫存器位址、資料，各 8 bit 加 1 個不管的位元"))
body.append(note(30, 1045, "1 拍 = 125 個時脈（2.5 us），1 bit = 4 拍 = 10 us，約 100 kHz"))

write_and_render("fsm_sccb_write", svg_doc("".join(body)))
