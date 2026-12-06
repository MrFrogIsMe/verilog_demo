"""Module hierarchy under rtl/top/dino_top.v, grouped by job.

Instances in dino_top: button_cond x2, uart_rx, frame_rx, frame_stats, jump_detect, vga_sync,
bg_capture, ov7670_init, ov7670_capture, dual_clock_ram x2, cam_frontend, uart_tx, dino_game,
bg_rom, span_buffer, dino_render, seg7_char x6.
One level below: dino_render -> game_rom, ov7670_init -> sccb_write. The others have no sub-instances.
"""
from slides_lib import *

GROUPS = [
    ("按鍵與 UART", SNOW_DARK, "#EAF5FB", [
        ("button_cond ×2", "按鍵去彈跳", 0),
        ("uart_rx", "藍牙收資料", 0),
        ("frame_rx", "組出一幀", 0),
        ("uart_tx", "回傳給網頁", 0),
    ]),
    ("鏡頭 OV7670", SLATE, "#E9EEF1", [
        ("ov7670_init", "設定鏡頭", 0),
        ("sccb_write", "寫暫存器", 1),
        ("ov7670_capture", "收像素縮圖", 0),
        ("dual_clock_ram", "跨時脈暫存 ×2", 0),
        ("cam_frontend", "減背景找邊界", 0),
    ]),
    ("影像與跳躍判斷", GREEN, "#E8F4EE", [
        ("span_buffer", "剪影緩衝", 0),
        ("frame_stats", "找頭頂位置", 0),
        ("jump_detect", "判斷起跳", 0),
    ]),
    ("遊戲", RED, "#FBEAEC", [
        ("dino_game", "遊戲狀態機", 0),
        ("bg_capture", "倒數拍背景", 0),
    ]),
    ("VGA 與七段", GRAY_DARK, "#EEF0F1", [
        ("vga_sync", "VGA 時序", 0),
        ("dino_render", "算像素顏色", 0),
        ("game_rom", "角色與字型", 1),
        ("bg_rom", "背景圖", 0),
        ("seg7_char ×6", "七段顯示分數", 0),
    ]),
]

MONO = "Menlo, monospace"
PW, GAP, X0 = 352, 24, 30
TOP_Y, TOP_H = 30, 110
PANEL_Y = 230
HEAD_H = 76
BOX_H, BOX_GAP = 112, 18

body = []
tx = W / 2
body.append(box(tx - 230, TOP_Y, 460, TOP_H, TEXT, TEXT, 5, 26))
body.append(text(tx, TOP_Y + TOP_H / 2, "dino_top", 50, WHITE, 700, family=MONO))

# trunk: dino_top -> bus -> each panel
bus_y = 185
body.append(line(tx, TOP_Y + TOP_H, tx, bus_y, TEXT, 6, arrow=False))
centers = [X0 + i * (PW + GAP) + PW / 2 for i in range(len(GROUPS))]
body.append(line(centers[0], bus_y, centers[-1], bus_y, TEXT, 6, arrow=False))

for i, (title, color, tint, mods) in enumerate(GROUPS):
    px = X0 + i * (PW + GAP)
    n = len(mods)
    ph = HEAD_H + 24 + n * (BOX_H + BOX_GAP)
    body.append(line(centers[i], bus_y, centers[i], PANEL_Y - 4, TEXT, 6))
    body.append(box(px, PANEL_Y, PW, ph, tint, color, 5, 26))
    body.append(f'<path d="M{px},{PANEL_Y + HEAD_H} V{PANEL_Y + 26} a26,26 0 0 1 26,-26 '
                f'H{px + PW - 26} a26,26 0 0 1 26,26 V{PANEL_Y + HEAD_H} z" fill="{color}"/>')
    body.append(text(px + PW / 2, PANEL_Y + HEAD_H / 2 + 2, title, 34, WHITE, 700))
    y = PANEL_Y + HEAD_H + 22
    for name, desc, depth in mods:
        indent = 56 * depth
        bx, bw = px + 20 + indent, PW - 40 - indent
        if depth:
            # elbow from parent box
            ex = px + 44
            body.append(polyline([(ex, y - BOX_GAP), (ex, y + BOX_H / 2), (bx - 4, y + BOX_H / 2)],
                                 color, 5, arrow=True))
        body.append(box(bx, y, bw, BOX_H, WHITE, color, 4, 18))
        body.append(text(bx + bw / 2, y + 36, name, 30, TEXT, 700, family=MONO))
        body.append(text(bx + bw / 2, y + 80, desc, 30, TEXT))
        y += BOX_H + BOX_GAP

write_and_render("module_tree", svg_doc("".join(body)))
