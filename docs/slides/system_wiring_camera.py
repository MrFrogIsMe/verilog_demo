"""Camera path (SW8 = 1): OV7670 on GPIO header JP1 -> FPGA does what the web page did -> VGA.

Facts checked against the project:
  - rtl/top/dino_top.v: XCLK = 50 MHz / 2 = 25 MHz, RESET held 1, PWDN held 0, SIOD open drain
  - ov7670_init: YUV VGA 640x480 over SCCB (100 kHz), COM8 unlock when KEY1 countdown starts, lock when it ends
  - ov7670_capture (PCLK domain): centre 320x480 -> 40x60 luma cells (8x8) into dual_clock_ram
  - cam_frontend (50 MHz): background = 16-frame average, |diff| > 30 is a person, lone cells dropped,
    left/right edge per row (mirrored), same write signals as frame_rx so frame_stats onward is shared
  - quartus/dino/dino.qsf + docs/design.md section 11 (JP1 pins vs DE10-Lite manual Table 3-7):
    SIOC pin 1 (V10), SIOD pin 2 (W10), VSYNC 3, HREF 4, PCLK 5, XCLK 6, D7..D4 pins 7..10,
    D3..D0 pins 13..16, RESET 17, PWDN 18, 3.3 V pin 29, GND pin 30; pin 11 is 5 V (do not use)
  - docs/design.md: one camera frame about 32 ms, silhouette ready within 0.1 ms, no 45-90 ms Bluetooth hop
"""
from slides_lib import *

CAM = (30, 160, 240, 300)
FPGA = (560, 60, 1330, 520)
CAP = (600, 170, 300, 230)
FE = (960, 170, 300, 230)
GAME = (1320, 170, 530, 230)
INIT = (600, 445, 560, 110)
VGA = (1490, 640, 360, 220)

body = []


def node(rect, title, subs, color, tint=WHITE, tsize=42, ssize=30):
    x, y, w, h = rect
    rows = [(title, dict(size=tsize, weight=700, color=color))]
    rows += [(s, dict(size=ssize)) for s in subs]
    return box(x, y, w, h, tint, color, 6, 26) + lines(x + w / 2, y + h / 2, rows, gap=1.35)


def right(r):
    return r[0] + r[2]


body.append(text(30, 60, "SW8 = 1：鏡頭模式", 34, SLATE, 700, "start"))

# FPGA container with the three steps inside
fx, fy, fw, fh = FPGA
body.append(box(fx, fy, fw, fh, "#E8F4EE", GREEN, 6, 30))
body.append(text(fx + 30, fy + 50, "DE10-Lite", 44, GREEN, 700, "start"))
body.append(text(fx + 270, fy + 52, "網頁做的事搬進 FPGA", 30, TEXT, 400, "start"))

body.append(node(CAM, "OV7670", ["鏡頭模組", "640×480", "YUV"], TEXT, tsize=40))
body.append(node(CAP, "收像素", ["取中間 320×480", "縮成 40×60", "存進雙時脈 RAM"], SNOW_DARK, WHITE, 36, 28))
body.append(node(FE, "減背景", ["16 張平均當背景", "差 > 30 算人", "每列左右邊界"], SNOW_DARK, WHITE, 36, 28))
body.append(node(GAME, "判斷起跳、跑遊戲", ["frame_stats 以後", "和藍牙版共用"], GREEN, WHITE, 36, 30))
ix, iy, iw, ih = INIT
body.append(box(ix, iy, iw, ih, WHITE, RED, 5, 22))
body.append(lines(ix + iw / 2, iy + ih / 2, [("設定鏡頭（SCCB）", dict(size=34, weight=700, color=RED)),
                                             ("開機寫暫存器、鎖曝光", dict(size=28))], gap=1.35))
body.append(node(VGA, "VGA 螢幕", ["640×480"], TEXT))

# forward (solid green)
fwd_y = 250
body.append(line(right(CAM) + 4, fwd_y, CAP[0] - 10, fwd_y, GREEN, 8))
body.append(line(right(CAP) + 4, fwd_y + 35, FE[0] - 10, fwd_y + 35, GREEN, 8))
body.append(line(right(FE) + 4, fwd_y + 35, GAME[0] - 10, fwd_y + 35, GREEN, 8))
vx = VGA[0] + VGA[2] / 2
body.append(line(vx, GAME[1] + GAME[3] + 4, vx, VGA[1] - 10, GREEN, 8))
lx = (right(CAM) + fx) / 2
body.append(lines(lx, 160, [("D7..D0", dict(size=28, weight=700, color=GREEN)),
                            ("PCLK", dict(size=28, weight=700, color=GREEN)),
                            ("HREF、VSYNC", dict(size=28, weight=700, color=GREEN))], gap=1.3))

# FPGA -> camera (dashed red): XCLK and SCCB
xclk_y = 385
body.append(line(fx - 4, xclk_y, right(CAM) + 12, xclk_y, RED, 7, dash="18 14"))
body.append(text(lx, xclk_y + 38, "XCLK 25 MHz", 28, RED, 700))
cam_cx = CAM[0] + CAM[2] / 2
sccb_y = iy + ih / 2
body.append(path(f"M{ix - 4},{sccb_y} H{cam_cx} V{CAM[1] + CAM[3] + 12}", RED, 7, dash="18 14"))
body.append(text(lx, sccb_y + 38, "SIOC、SIOD", 28, RED, 700))

# pin box: GPIO header JP1
bx, by, bw, bh = 30, 610, 880, 260
body.append(box(bx, by, bw, bh, WHITE, GRAY_DARK, 4, 22))
body.append(lines(bx + bw / 2, by + bh / 2,
                  [("GPIO 排針 JP1（全部 3.3 V）", dict(size=34, weight=700, color=SLATE)),
                   ("SIOC、SIOD：腳 1、2（PIN_V10、W10）", dict(size=28)),
                   ("VSYNC、HREF、PCLK、XCLK：腳 3–6", dict(size=28)),
                   ("D7..D0：腳 7–10、13–16；RESET、PWDN：腳 17、18", dict(size=28)),
                   ("電源：腳 29 = 3.3 V、腳 30 = GND（不要接腳 11 的 5 V）", dict(size=28))], gap=1.4))

# latency note
nx, ny, nw, nh = 940, 640, 500, 200
body.append(box(nx, ny, nw, nh, WHITE, GREEN, 4, 22))
body.append(lines(nx + nw / 2, ny + nh / 2,
                  [("延遲", dict(size=34, weight=700, color=GREEN)),
                   ("鏡頭一張約 32 ms", dict(size=28)),
                   ("收完 0.1 ms 內就有剪影", dict(size=28)),
                   ("少了藍牙那段 45–90 ms", dict(size=28))], gap=1.35))

# FPGA -> camera legend
lx0, ly, lw, lh = 30, 895, 1410, 160
body.append(box(lx0, ly, lw, lh, "#FFF6F7", RED, 5, 26, dash="18 12"))
body.append(text(lx0 + 40, ly + 40, "虛線：FPGA 送給鏡頭", 36, RED, 700, "start"))
body.append(text(lx0 + 40, ly + 92, "開機用 SCCB（100 kHz）寫暫存器，設成 YUV、640×480", 30, TEXT, 400, "start"))
body.append(text(lx0 + 40, ly + 134, "按 KEY1：倒數時放開自動曝光，倒數完鎖住，再拍 16 張當背景", 30, TEXT, 400, "start"))

write_and_render("system_wiring_camera", svg_doc("".join(body)))
