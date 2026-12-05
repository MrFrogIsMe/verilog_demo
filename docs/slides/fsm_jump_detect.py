"""State diagram of rtl/jump/jump_detect.v (NONE / CALIB / STAND / AIR).

From the code (evaluated once per good frame, ~30 fps):
  沒人 = count < 40 cells or no head row -> NONE from any state
  NONE  -> CALIB  when someone is in the frame
  CALIB -> STAND  after 16 frames (baseline = 16-frame average of head row)
  STAND -> AIR    rise >= N rows, pulses jump (N = 3 + SW4..2 - 2*SW5)
  AIR   -> STAND  rise < N/2 (landing, then 6-frame cooldown)
  AIR   -> CALIB  airborne for more than 45 frames (1.5 s)
Phase number = LEDR1..0.
"""
from slides_lib import *

R = 115
Y = 470
NONE = (250, Y)
CALIB = (720, Y)
STAND = (1210, Y)
AIR = (1680, Y)


def state(c, name, sub, color, num):
    cx, cy = c
    return (circle(cx, cy, R, WHITE, color, 8)
            + text(cx, cy - 24, name, 46, color, 700)
            + text(cx, cy + 34, f"{sub}（{num}）", 34, TEXT))


def label(x, y, s, color=TEXT, size=36, weight=600):
    return text(x, y, s, size, color, weight)


body = []
body.append(state(NONE, "NONE", "沒人", GRAY_DARK, 0))
body.append(state(CALIB, "CALIB", "校正", SNOW_DARK, 1))
body.append(state(STAND, "STAND", "站立", GREEN, 2))
body.append(state(AIR, "AIR", "跳起", RED, 3))

# NONE -> CALIB
body.append(line(NONE[0] + R + 4, Y, CALIB[0] - R - 8, Y, SNOW_DARK, 7))
body.append(label((NONE[0] + CALIB[0]) / 2, Y - 40, "有人", SNOW_DARK, 38, 700))

# CALIB -> STAND
body.append(line(CALIB[0] + R + 4, Y, STAND[0] - R - 8, Y, GREEN, 7))
body.append(label((CALIB[0] + STAND[0]) / 2, Y - 40, "滿 16 幀", GREEN, 38, 700))

# STAND -> AIR (arc above): head rises >= N rows, sends jump
x1, y1 = on_circle(*STAND, R, -45)
x2, y2 = on_circle(*AIR, R, -135)
mx = (STAND[0] + AIR[0]) / 2
body.append(path(f"M{x1:.0f},{y1:.0f} Q{mx:.0f},180 {x2 - 6:.0f},{y2 + 4:.0f}", RED, 7))
body.append(lines(mx, 175, [("頭頂上升 ≥ N 列", dict(size=38, weight=700, color=RED)),
                            ("送出 jump", dict(size=34, color=RED))]))

# AIR -> STAND (arc below): landing
x1, y1 = on_circle(*AIR, R, 135)
x2, y2 = on_circle(*STAND, R, 45)
body.append(path(f"M{x1:.0f},{y1:.0f} Q{mx:.0f},720 {x2 + 6:.0f},{y2 + 4:.0f}", GREEN, 7))
body.append(lines(mx, 700, [("上升 < N/2", dict(size=36, weight=700, color=GREEN)),
                            ("落地", dict(size=32, color=GREEN))]))

# AIR -> CALIB (big arc under everything): airborne too long
x1, y1 = on_circle(*AIR, R, 90)
x2, y2 = on_circle(*CALIB, R, 90)
body.append(path(f"M{x1:.0f},{y1 + 12:.0f} C{x1:.0f},960 {x2:.0f},960 {x2:.0f},{y2 + 14:.0f}",
                 SNOW_DARK, 7))
body.append(label((x1 + x2) / 2, 930, "在空中超過 1.5 秒", SNOW_DARK, 38, 700))

# any state -> NONE when nobody is in the frame
px, py, pw, ph = NONE[0] - 190, 140, 380, 130
body.append(box(px, py, pw, ph, WHITE, GRAY_DARK, 6, 65))
body.append(lines(NONE[0], py + ph / 2, [("沒人", dict(size=40, weight=700, color=GRAY_DARK)),
                                         ("任何狀態", dict(size=32))]))
body.append(line(NONE[0], py + ph + 4, NONE[0], NONE[1] - R - 10, GRAY_DARK, 7))

# threshold footnote
body.append(text(30, 1040, "括號內是 LEDR1..0 顯示的編號", 30, "#555", 400, "start"))
body.append(text(1890, 1040, "N = 3 + SW4..2 − 2 × SW5（1 到 10 列）", 30, "#555", 400, "end"))

write_and_render("fsm_jump_detect", svg_doc("".join(body)))
