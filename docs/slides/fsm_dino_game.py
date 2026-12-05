"""State diagram of rtl/game/dino_game.v (READY / RUN / OVER).

Conditions from the code (state updates once per VGA frame tick, 60 Hz):
  starting = restart || (READY && jump) || (OVER && jump && over_t >= 60)
  starting or RUN: hit -> OVER, else RUN
  over_t counts ticks in OVER, so 60 ticks = 1 s
"""
from slides_lib import *

R = 130
READY = (360, 500)
RUN = (960, 500)
OVER = (1560, 500)


def state(c, name, sub, color):
    cx, cy = c
    return (circle(cx, cy, R, WHITE, color, 8)
            + text(cx, cy - 26, name, 50, color, 700)
            + text(cx, cy + 36, sub, 34, TEXT))


def label(x, y, s, color=TEXT, size=36, weight=600):
    return text(x, y, s, size, color, weight)


body = []
body.append(state(READY, "READY", "等待開始", SNOW_DARK))
body.append(state(RUN, "RUN", "遊戲中", GREEN))
body.append(state(OVER, "OVER", "撞到了", RED))

# reset -> READY
body.append(line(40, READY[1], READY[0] - R - 8, READY[1], TEXT, 7))
body.append(label(120, READY[1] - 40, "reset", TEXT, 34))

# READY -> RUN : jump
body.append(line(READY[0] + R + 4, READY[1], RUN[0] - R - 8, RUN[1], GREEN, 7))
body.append(label((READY[0] + RUN[0]) / 2, READY[1] - 40, "跳", GREEN, 40, 700))

# RUN -> OVER : hit (arc above)
x1, y1 = on_circle(*RUN, R, -40)
x2, y2 = on_circle(*OVER, R, -150)
body.append(path(f"M{x1:.0f},{y1:.0f} Q1260,230 {x2 - 6:.0f},{y2 + 4:.0f}", RED, 7))
body.append(label(1260, 290, "撞到障礙物", RED, 38, 700))

# OVER -> RUN : wait 1 s then jump (arc below)
x1, y1 = on_circle(*OVER, R, 140)
x2, y2 = on_circle(*RUN, R, 40)
body.append(path(f"M{x1:.0f},{y1:.0f} Q1260,770 {x2 + 6:.0f},{y2 + 4:.0f}", GREEN, 7))
body.append(label(1260, 720, "等滿 1 秒後跳", GREEN, 38, 700))

# self loops
body.append(self_loop(*READY, R, -90, SNOW_DARK, 6))
body.append(label(READY[0], READY[1] - R - 150, "沒跳", SNOW_DARK, 36))
body.append(self_loop(*RUN, R, -90, GREEN, 6))
body.append(label(RUN[0], RUN[1] - R - 150, "沒撞到", GREEN, 36))
body.append(self_loop(*OVER, R, -80, RED, 6))
body.append(label(OVER[0] + 30, OVER[1] - R - 150, "未滿 1 秒", RED, 36))

# KEY0 restart from any state -> RUN (new game)
kx, ky, kw, kh = RUN[0] - 210, 850, 420, 150
body.append(box(kx, ky, kw, kh, "#FFF4F5", RED, 6, 75))
body.append(lines(RUN[0], ky + kh / 2, [("KEY0 開新局", dict(size=40, weight=700, color=RED)),
                                        ("任何狀態都可以", dict(size=32))]))
body.append(line(RUN[0], ky - 4, RUN[0], RUN[1] + R + 10, RED, 7))

write_and_render("fsm_dino_game", svg_doc("".join(body)))
