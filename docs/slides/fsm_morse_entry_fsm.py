"""State diagram of rtl/morse/morse_entry_fsm.v (IDLE / ENTER / COMMIT / ERROR).

Block 2 of the code:
  IDLE  : dot or dash                       -> ENTER
  ENTER : key again, already 4 symbols      -> COMMIT (this is the 5th)
          key again                         -> ENTER  (timer restarts)
          no key for TIMEOUT_CYCLES (1 s)   -> COMMIT
  COMMIT: node_valid ? IDLE (push) : ERROR
  ERROR : after ERROR_CYCLES (0.5 s)        -> IDLE
"""
from fsm_common import *

R = 125
IDLE = (500, 330)
ENTER = (1420, 330)
COMMIT = (1420, 790)
ERROR = (500, 790)

body = []
body.append(state(IDLE, "IDLE", "等按鍵", SNOW_DARK, R))
body.append(state(ENTER, "ENTER", "輸入中", GREEN, R))
body.append(state(COMMIT, "COMMIT", "確定字母", SLATE, R))
body.append(state(ERROR, "ERROR", "顯示錯誤", RED, R))
body.append(entry(IDLE, R, 180, 140))

svg, (px, py) = arc(IDLE, ENTER, GREEN, R)
body.append(svg)
body.append(label(px, py - 50, ["按點或橫"], GREEN, 38))

svg, (px, py) = arc(ENTER, COMMIT, SLATE, R)
body.append(svg)
body.append(label(px + 30, py, ["停 1 秒沒按", "或按了第 5 個符號"], SLATE, 38), )

svg, (px, py) = arc(COMMIT, IDLE, GREEN, R)
body.append(svg)
body.append(label(px, py, ["有效字母", "push，寫進文字區"], GREEN, 38))

svg, (px, py) = arc(COMMIT, ERROR, RED, R)
body.append(svg)
body.append(label(px, py + 50, ["不是有效字母"], RED, 38))

svg, (px, py) = arc(ERROR, IDLE, SNOW_DARK, R)
body.append(svg)
body.append(label(px, py, ["0.5 秒後"], SNOW_DARK, 38))

body.append(loop(ENTER, R, -45, GREEN, ["再按：記下符號", "重新計時"]))

body.append(note(30, 1040, "COMMIT 只停 1 個時脈；push 和 error 只看狀態（Moore）"))

write_and_render("fsm_morse_entry_fsm", svg_doc("".join(body)))
