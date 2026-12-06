"""Data path from camera to VGA, with the return path (dashed).

Facts checked against the project:
  - web page (dino-web jump.html): 40x60 grayscale, background subtraction, left/right edge per row
  - frame on the wire = 0xFE + 120 data bytes + XOR checksum = 122 bytes (frame-core.mjs FRAME_BYTES)
  - HC-05 at 115200 baud (dino_top CLKS_PER_BIT = 434)
  - quartus/dino/dino.qsf: LINK_RX = PIN_AB5 (Arduino IO0), LINK_TX = PIN_AB6 (Arduino IO1), 3.3-V LVTTL
  - HC-05 power from JP7 = DE10-Lite Arduino power header (has 3.3V, 5V, GND);
    dino-web README wires HC-05 VCC to 5V
  - FPGA answers every frame with 1 byte (0x06 good / 0x15 bad); web keeps at most 4 frames in flight
  - KEY1 countdown done -> FPGA sends 0x42 0xBD -> web captures background
  - dino_top SW8 = 0 selects this Bluetooth source (SW8 = 1 is the OV7670 path, system_wiring_camera.py)
"""
from slides_lib import *

TOP, BH = 120, 300           # main row boxes
FWD_Y = TOP + 115            # forward arrows
RET_Y = TOP + 215            # return arrows

CAM = (30, TOP + 30, 240, BH - 60)
WEB = (350, TOP, 470, BH)
HC = (1020, TOP, 270, BH)
FPGA = (1450, TOP, 440, BH)
VGA = (1490, 640, 360, 220)

body = []
body.append(text(30, 60, "SW8 = 0：藍牙模式", 34, SLATE, 700, "start"))


def node(rect, title, subs, color, tint=WHITE, tsize=42):
    x, y, w, h = rect
    rows = [(title, dict(size=tsize, weight=700, color=color))]
    rows += [(s, dict(size=30)) for s in subs]
    return box(x, y, w, h, tint, color, 6, 26) + lines(x + w / 2, y + h / 2, rows, gap=1.35)


body.append(node(CAM, "鏡頭", ["手機或筆電"], TEXT))
body.append(node(WEB, "瀏覽器網頁", ["灰階 40×60", "減掉背景", "每列左右邊界"], SNOW_DARK, "#EAF5FB"))
body.append(node(HC, "HC-05", ["藍牙模組", "115200 baud"], SLATE))
body.append(node(FPGA, "DE10-Lite", ["收幀、判斷起跳", "跑遊戲、畫畫面"], GREEN, "#E8F4EE", 46))
body.append(node(VGA, "VGA 螢幕", ["640×480"], TEXT))


def right(r):
    return r[0] + r[2]


# forward (solid green)
body.append(line(right(CAM) + 4, CAM[1] + CAM[3] / 2, WEB[0] - 10, CAM[1] + CAM[3] / 2, GREEN, 8))
body.append(line(right(WEB) + 4, FWD_Y, HC[0] - 10, FWD_Y, GREEN, 8))
body.append(line(right(HC) + 4, FWD_Y, FPGA[0] - 10, FWD_Y, GREEN, 8))
vx = FPGA[0] + FPGA[2] / 2 - 25
body.append(line(vx + 25, TOP + BH + 4, vx + 25, VGA[1] - 10, GREEN, 8))

# return (dashed red)
body.append(line(HC[0] - 4, RET_Y, right(WEB) + 12, RET_Y, RED, 7, dash="18 14"))
body.append(line(FPGA[0] - 4, RET_Y, right(HC) + 12, RET_Y, RED, 7, dash="18 14"))

# labels on the links
mid1 = (right(WEB) + HC[0]) / 2
body.append(text(mid1, FWD_Y - 78, "122 B/幀", 30, GREEN, 700))
body.append(text(mid1, FWD_Y - 38, "30 fps", 30, GREEN, 700))
body.append(text(mid1, RET_Y + 40, "回 1 B/幀", 30, RED, 700))
mid2 = (right(HC) + FPGA[0]) / 2
body.append(text(mid2, FWD_Y - 38, "TXD→IO0", 28, GREEN, 700))
body.append(text(mid2, RET_Y + 40, "IO1→RXD", 28, RED, 700))

# bluetooth caption under the web/HC-05 gap
body.append(lines(mid1, TOP + BH + 80, [("藍牙 SPP", dict(size=34, weight=700, color=SLATE)),
                                        ("瀏覽器用 Web Serial", dict(size=30))]))

# pin box under HC-05 / DE10-Lite
bx, by, bw, bh = 930, 560, 530, 250
body.append(box(bx, by, bw, bh, WHITE, GRAY_DARK, 4, 22))
body.append(lines(bx + bw / 2, by + bh / 2,
                  [("Arduino 排針", dict(size=34, weight=700, color=SLATE)),
                   ("IO0 = LINK_RX（PIN_AB5）", dict(size=30)),
                   ("IO1 = LINK_TX（PIN_AB6）", dict(size=30)),
                   ("HC-05 電源：JP7 的 5V、GND", dict(size=30))], gap=1.4))
body.append(line(HC[0] + HC[2] / 2, TOP + BH + 4, HC[0] + HC[2] / 2, by - 4, GRAY_DARK, 4,
                 arrow=False, dash="6 8"))

# return-path legend
lx, ly, lw, lh = 30, 870, 1410, 180
body.append(box(lx, ly, lw, lh, "#FFF6F7", RED, 5, 26, dash="18 12"))
body.append(text(lx + 40, ly + 42, "虛線：FPGA 回傳給網頁", 36, RED, 700, "start"))
body.append(text(lx + 40, ly + 100, "每收一幀回 1 byte，網頁最多讓 4 幀在路上等回覆（流量控制）", 32, TEXT, 400, "start"))
body.append(text(lx + 40, ly + 148, "按 KEY1 倒數 3 秒後送 0x42 0xBD，網頁拍背景", 32, TEXT, 400, "start"))

write_and_render("system_wiring", svg_doc("".join(body)))
