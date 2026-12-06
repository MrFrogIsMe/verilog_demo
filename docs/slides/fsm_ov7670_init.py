"""State diagram of rtl/camera/ov7670_init.v (S_WAIT0 / S_SEND / S_BUSY / S_WAIT1 / S_IDLE).

Transitions (HEAD version; the three-block rewrite keeps the same behaviour):
  S_WAIT0: WAIT clocks (50 ms)                 -> S_SEND
  S_SEND : (start one sccb_write)              -> S_BUSY
  S_BUSY : writer done and ...
             extra (lock / unlock write)       -> S_IDLE
             idx == 0 (soft reset)             -> S_WAIT1
             idx == last                       -> S_IDLE  (done = 1)
             otherwise                         -> S_SEND  (idx + 1)
  S_WAIT1: WAIT clocks (50 ms)                 -> S_SEND
  S_IDLE : pending lock or unlock              -> S_BUSY  (write COM8)
"""
from fsm_common import *

R = 120
Y = 380
WAIT0, SEND, BUSY, IDLE = (210, Y), (680, Y), (1180, Y), (1710, Y)
WAIT1 = (930, 790)

body = []
body.append(state(WAIT0, "S_WAIT0", "開機等待", SNOW_DARK, R))
body.append(state(SEND, "S_SEND", "送一筆", GREEN, R))
body.append(state(BUSY, "S_BUSY", "等寫完", SLATE, R))
body.append(state(IDLE, "S_IDLE", "待命", SNOW_DARK, R))
body.append(state(WAIT1, "S_WAIT1", "重置後等待", SNOW_DARK, R))
body.append(entry(WAIT0, R, 90, 110))


def edge(a, b, color, rows, bend=0, dx=0, dy=0, size=36):
    svg, (px, py) = arc(a, b, color, R, bend=bend)
    return svg + label(px + dx, py + dy, rows, color, size)


body.append(edge(WAIT0, SEND, GREEN, ["等 50 ms"], 0, 0, -44))
body.append(edge(SEND, BUSY, SLATE, ["發 start"], 70, 0, -44))
body.append(edge(BUSY, SEND, GREEN, ["寫完", "還有下一筆"], 70, 0, 66))
body.append(edge(BUSY, WAIT1, SNOW_DARK, ["寫完第 0 筆", "軟體重置"], 0, 150, 0))
body.append(edge(WAIT1, SEND, GREEN, ["等 50 ms"], 0, -100, 0))
body.append(edge(BUSY, IDLE, SNOW_DARK, ["寫完最後一筆", "或鎖／放開寫完"], 90, 0, -64))
body.append(edge(IDLE, BUSY, SLATE, ["收到 lock", "或 unlock"], 90, 0, 64))

body.append(note(30, 1000, "暫存器表共 9 筆，第 0 筆是軟體重置；寫完全部時 done = 1"))
body.append(note(30, 1045, "lock 寫 COM8 = 0xE0 鎖住曝光，unlock 寫 0xE7 放開；等待中的狀態都留在原地"))

write_and_render("fsm_ov7670_init", svg_doc("".join(body)))
