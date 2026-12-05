"""Simplified DE10-Lite with the controls used by dino_top (rtl/top/dino_top.v header).

  KEY0 new game; KEY1 3-second countdown then background capture (jump when SW9 = 1)
  SW0 character (0 doggy, 1 snowman); SW1 hide silhouette window; SW4..SW2 jump threshold 3 + value rows
  SW5 yellow line 2 rows lower; SW9 KEY1 acts as jump
  HEX4..HEX0 high score (HEX5 blank); LEDR1..0 detector phase; LEDR2 toggles per good frame
  LEDR8 stop-bit error seen; LEDR9 on ~0.2 s after a jump
Unused (gray): SW8..SW6, LEDR7..LEDR3, HEX5.
"""
from slides_lib import *

BX, BY, BW, BH = 330, 40, 1260, 570
SW_X0, SW_DX = 450, 88
LED_Y, SW_Y = 392, 468
USED_SW = {9, 5, 4, 3, 2, 1, 0}
USED_LED = {9, 8, 2, 1, 0}
KEY1, KEY0 = (1390, 510), (1505, 510)
LIT = RED


def sw_x(n):               # SW9 is leftmost
    return SW_X0 + (9 - n) * SW_DX


def seven_seg(x, y, w, h, color):
    t = 9
    g = 6
    segs = [
        (x + g, y, x + w - g, y), (x + w, y + g, x + w, y + h / 2 - g),
        (x + w, y + h / 2 + g, x + w, y + h - g), (x + g, y + h, x + w - g, y + h),
        (x, y + h / 2 + g, x, y + h - g), (x, y + g, x, y + h / 2 - g),
        (x + g, y + h / 2, x + w - g, y + h / 2)]
    return "".join(line(a, b, c, d, color, t, arrow=False) for a, b, c, d in segs)


def callout(cx, cy, title, desc, color=RED, anchor="middle", size=30):
    return (text(cx, cy - 22, title, 32, color, 700, anchor)
            + text(cx, cy + 22, desc, size, TEXT, 400, anchor))


body = []
body.append(box(BX, BY, BW, BH, "#EAF5FB", SLATE, 6, 30))

# VGA port
body.append(f'<path d="M370,75 H560 L540,150 H390 Z" fill="{SNOW_DARK}" stroke="{SLATE}" stroke-width="4"/>')
body.append(text(465, 112, "VGA", 32, WHITE, 700))

# Arduino header: 16 pins, IO0 / IO1 at the right end
for i in range(16):
    px = 830 + i * 42
    c = RED if i >= 14 else GRAY
    body.append(f'<rect x="{px}" y="62" width="30" height="30" rx="5" fill="{c}"/>')
body.append(text(1325, 128, "Arduino 排針：IO1、IO0 接 HC-05", 28, TEXT, 600))

# seven-segment displays HEX5..HEX0
for i in range(6):
    hx = 720 + i * 95
    used = i != 0
    body.append(box(hx - 14, 168, 82, 136, "#26313A", "#26313A", 2, 10))
    body.append(seven_seg(hx + 6, 182, 42, 106, LIT if used else "#4A5660"))

# LEDs and switches
for n in range(10):
    x = sw_x(n)
    led_c = LIT if n in USED_LED else GRAY
    body.append(f'<rect x="{x - 18}" y="{LED_Y - 12}" width="36" height="24" rx="6" fill="{led_c}"/>')
    sw_c = GREEN if n in USED_SW else GRAY
    body.append(box(x - 22, SW_Y, 44, 84, WHITE, sw_c, 5, 8))
    body.append(f'<rect x="{x - 14}" y="{SW_Y + 44}" width="28" height="32" rx="5" fill="{sw_c}"/>')

# keys
for (kx, ky), name in ((KEY1, "KEY1"), (KEY0, "KEY0")):
    body.append(circle(kx, ky, 42, WHITE, SLATE, 6))
    body.append(circle(kx, ky, 24, SNOW_DARK, SNOW_DARK, 1))
    body.append(text(kx, ky + 72, name, 28, TEXT, 700))

# ---- bottom callouts (switches and keys) ----
slots = [177, 445, 713, 981, 1249, 1517, 1785]
items = [
    (sw_x(9), "SW9", "KEY1 當跳", GREEN),
    (sw_x(5), "SW5", "黃線下移 2 列", GREEN),
    ((sw_x(4) + sw_x(2)) / 2, "SW4..SW2", "起跳門檻 3+值 列", GREEN),
    (sw_x(1), "SW1", "關剪影小視窗", GREEN),
    (sw_x(0), "SW0 角色", "doggy／雪人", GREEN),
    (KEY1[0], "KEY1", "倒數 3 秒拍背景", SNOW_DARK),
    (KEY0[0], "KEY0", "開新局", SNOW_DARK),
]
body.append(line(sw_x(4) - 22, SW_Y + 98, sw_x(2) + 22, SW_Y + 98, GREEN, 5, arrow=False))
for (ax, title, desc, color), cx in zip(items, slots):
    is_key = title.startswith("KEY")
    y0 = KEY1[1] + 92 if is_key else SW_Y + (98 if title == "SW4..SW2" else 90)
    body.append(polyline([(ax, y0), (ax, 645), (cx, 672)], color, 4))
    body.append(box(cx - 128, 672, 256, 128, WHITE, color, 4, 18))
    body.append(callout(cx, 736, title, desc, color, size=28 if len(desc) > 8 else 30))

# ---- left callouts (LEDR9, LEDR8) ----
x9, x8 = sw_x(9), sw_x(8)
body.append(polyline([(x9 - 20, LED_Y), (300, LED_Y)], RED, 4))
body.append(callout(290, LED_Y, "LEDR9", "跳躍亮 0.2 秒", RED, "end"))
body.append(polyline([(x8, LED_Y - 14), (x8, 262), (300, 262)], RED, 4))
body.append(callout(290, 262, "LEDR8", "停止位元錯誤", RED, "end"))

# ---- right callouts (HEX, LEDR2, LEDR1..0) ----
RX = 1630
body.append(polyline([(1260, 236), (1620, 236)], RED, 4))
body.append(callout(RX, 226, "HEX4..HEX0", "最高分", RED, "start"))
x2 = sw_x(2)
body.append(polyline([(x2, LED_Y - 14), (x2, 340), (1620, 340)], RED, 4))
body.append(callout(RX, 340, "LEDR2", "收到好幀就閃", RED, "start"))
body.append(line(sw_x(1) - 20, LED_Y + 22, sw_x(0) + 20, LED_Y + 22, RED, 4, arrow=False))
body.append(polyline([(sw_x(0) + 20, LED_Y + 22), (1620, LED_Y + 22), (1620, 468)], RED, 4))
body.append(text(RX + 4, 468, "LEDR1..0", 32, RED, 700, "start"))
body.append(text(RX + 4, 512, "0 沒人、1 校正", 30, TEXT, 400, "start"))
body.append(text(RX + 4, 552, "2 站立、3 跳起", 30, TEXT, 400, "start"))

# legend
body.append(f'<rect x="40" y="1000" width="36" height="24" rx="6" fill="{GRAY}"/>')
body.append(text(92, 1012, "灰色：這個專案沒用到", 30, "#555", 400, "start"))

write_and_render("controls", svg_doc("".join(body)))
