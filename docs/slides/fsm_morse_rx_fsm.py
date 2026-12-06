"""State diagram of rtl/optical/morse_rx_fsm.v (7 states), light on / off decoder.

Block 2 of the code (T = estimated unit time, updated after every symbol):
  OFF_IDLE : light                         -> ON
  ON       : dark, lit > 12T (noise)       -> OFF_IDLE
             dark otherwise                -> OFF_SYM   (record dot or dash)
  OFF_SYM  : light                         -> ON
             dark >= 2T                    -> COMMIT
  COMMIT   : valid and <= 5 symbols        -> OFF_WORD  (push)
             otherwise                     -> OFF_IDLE  (error or sync mark)
  OFF_WORD : light                         -> ON
             dark >= 5T                    -> WORD_WAIT
  WORD_WAIT: light                         -> SPACE
  SPACE    :                               -> ON        (push_space)
"""
from fsm_common import *

R = 125
TY, BY = 360, 830
OFF_IDLE, ON, OFF_SYM, COMMIT = (230, TY), (760, TY), (1280, TY), (1730, TY)
SPACE, WORD_WAIT, OFF_WORD = (520, BY), (1000, BY), (1480, BY)

body = []
body.append(state(OFF_IDLE, "OFF_IDLE", "暗，沒符號", GRAY_DARK, R, 32))
body.append(state(ON, "ON", "亮，量長度", GREEN, R, 32))
body.append(state(OFF_SYM, "OFF_SYM", "暗，字母內", SNOW_DARK, R, 32))
body.append(state(COMMIT, "COMMIT", "輸出字母", SLATE, R, 32))
body.append(state(OFF_WORD, "OFF_WORD", "暗，等單字", SNOW_DARK, R, 32))
body.append(state(WORD_WAIT, "WORD_WAIT", "等下個字母", SNOW_DARK, R, 32))
body.append(state(SPACE, "SPACE", "輸出空白", SLATE, R, 32))


def edge(a, b, color, rows, bend=0, dx=0, dy=0, size=36):
    svg, (px, py) = arc(a, b, color, R, bend=bend)
    return svg + label(px + dx, py + dy, rows, color, size)


body.append(edge(OFF_IDLE, ON, GREEN, ["亮"], 70, 0, -40))
body.append(edge(ON, OFF_IDLE, RED, ["暗，亮 > 12T", "雜訊"], 70, 0, 56))
body.append(edge(ON, OFF_SYM, SNOW_DARK, ["暗，亮 ≤ 12T", "記下點或橫"], 70, 0, -60))
body.append(edge(OFF_SYM, ON, GREEN, ["又亮"], 70, 0, 40))
body.append(edge(OFF_SYM, COMMIT, SNOW_DARK, ["暗 ≥ 2T"], 0, 0, -44))
body.append(edge(COMMIT, OFF_IDLE, RED, ["無效，或超過 5 個符號"], -400, 0, -40))
body.append(edge(COMMIT, OFF_WORD, SLATE, ["有效", "push"], 0, 90, 0))
body.append(edge(OFF_WORD, ON, GREEN, ["亮：下個字母"], 0, 0, 0))
body.append(edge(OFF_WORD, WORD_WAIT, SNOW_DARK, ["暗 ≥ 5T"], 0, 0, 44))
body.append(edge(WORD_WAIT, SPACE, GREEN, ["亮"], 0, 0, 40))
body.append(edge(SPACE, ON, SLATE, ["下個時脈"], 0, -110, 0))
body.append(entry(OFF_IDLE, R, 90, 100))

body.append(note(30, 1045, "T = 估計的單位時間（點的長度），每收到一個符號更新；其他情況留在原狀態繼續量長度"))

write_and_render("fsm_morse_rx_fsm", svg_doc("".join(body)))
