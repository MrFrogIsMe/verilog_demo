"""State diagram of rtl/uart/hc05_at_tx.v (IDLE / LOAD / PULSE / WAIT).

Block 2 of the code:
  IDLE : send && !tx_busy        -> LOAD
  LOAD :                         -> PULSE   (tx_start = 1, tx_data = next char)
  PULSE:                         -> WAIT    (uart_tx takes the byte this clock)
  WAIT : !tx_busy, more chars    -> LOAD
         !tx_busy, last char     -> IDLE
busy = (state != IDLE).
"""
from fsm_common import *

R = 115
Y = 560
IDLE, LOAD, PULSE, WAIT = (220, Y), (670, Y), (1120, Y), (1570, Y)

body = []
body.append(state(IDLE, "IDLE", "待命", SNOW_DARK, R))
body.append(state(LOAD, "LOAD", "取一個字", GREEN, R))
body.append(state(PULSE, "PULSE", "交給 TX", SLATE, R))
body.append(state(WAIT, "WAIT", "等送完", SLATE, R))
body.append(entry(IDLE, R, 90, 100))


def straight(a, b, color, rows):
    svg, _ = arc(a, b, color, R)
    return svg + label((a[0] + b[0]) / 2, Y - 66, rows, color, 36)


svg, _ = arc(IDLE, LOAD, GREEN, R)
body.append(svg + label((IDLE[0] + LOAD[0]) / 2, Y + 66, ["收到 send", "TX 有空"], GREEN, 36))
body.append(straight(LOAD, PULSE, SLATE, ["下個時脈"]))
body.append(straight(PULSE, WAIT, SLATE, ["下個時脈"]))

# WAIT -> LOAD (below, under PULSE)
svg, (px, py) = arc(WAIT, LOAD, GREEN, R, bend=380)
body.append(svg)
body.append(label(px, py + 60, ["uart_tx 送完，還有字", "idx + 1"], GREEN, 36))

# WAIT -> IDLE (big arc on top)
svg, (px, py) = arc(WAIT, IDLE, SNOW_DARK, R, bend=-540)
body.append(svg)
body.append(label(px, py - 56, ["最後一個字送完"], SNOW_DARK, 38))

body.append(loop(WAIT, R, -45, SLATE, ["uart_tx", "還在忙"]))

body.append(note(30, 1040, "LOAD 發出 tx_start 和 tx_data；指令字串含 CR LF，例如 AT+UART?"))

write_and_render("fsm_hc05_at_tx", svg_doc("".join(body)))
