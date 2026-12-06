# Testbench 總表

`make`（在 `final/` 底下）跑全部 testbench，最後再編譯一次各頂層（lint）。數字是 2026/12/06 這次跑出來的結果。
波形存在 `sim/waves/*.vcd`；投影片用的波形圖由 `docs/slides/waveforms.py` 從 VCD 畫出來。

欄位：
- 正常：一般輸入下功能正確。
- 邊界：極值、剛好在門檻上下、錯誤輸入、同時發生的事件。
- reset：testbench 在 reset 之後（或執行途中拉 reset）有檢查結果。只在開頭放開 reset、沒有檢查的不算。
- FSM 轉換：被測模組有狀態機，且有檢查狀態怎麼換（直接看狀態暫存器，或看只會在某個狀態出現的輸出）。
- 「間接」：只從其他輸出推得狀態有走完，沒有逐一檢查狀態。
- 「—」表示沒有這類檢查或不適用（例如純組合電路、ROM、只有計數器）。

| make 目標 | testbench | 檢查數 | 結果 | 正常 | 邊界 | reset | FSM 轉換 | 說明 |
|---|---|---|---|---|---|---|---|---|
| codec | tb_morse_codec | 75 | PASS | ✓ | ✓ | — | — | A–Z、0–9 編碼解碼、小寫；0-9 / A-Z 範圍旁邊的無效字元、64 個節點全掃 |
| typer | tb_morse_typer | 25 | PASS | ✓ | ✓ | ✓ | ✓ | E、T、SOS；5 個符號自動送出、無效碼報錯後自己清掉；打字途中 reset |
| vga_sync | tb_vga_sync | 12 | PASS | ✓ | ✓ | ✓ | — | 兩張完整畫面逐像素；計數範圍 800×525；畫面中途 reset 回 (0,0) |
| pixel | tb_pixel_test_gen | 61 | PASS | ✓ | ✓ | ✓ | — | 色條、邊框第 0/1、638/639 列；方塊走到右緣後回 0；reset 回 x = 0 |
| vga_top | tb_vga_test_top | 5 | PASS | ✓ | ✓ | — | — | 消隱區全黑、方塊剛好 32×32 |
| uart | tb_uart | 22 | PASS | ✓ | ✓ | ✓ | ✓ | 線上波形（起始、LSB 先、停止）；0x00、0xFF、毛刺、停止位元錯、連續兩個位元組；開機 reset 後線為高 |
| link | tb_morse_link | 14 | PASS | ✓ | ✓ | — | — | 兩塊板互傳、手機送 CR/LF 不顯示、字間空白 |
| light_filter | tb_light_filter | 13 | PASS | ✓ | ✓ | ✓ | — | 穩定 MIN−2 / MIN+6 個時脈、短毛刺與短暫掉光不算、反相；reset 清成暗 |
| optical | tb_morse_optical_rx | 31 | PASS | ✓ | ✓ | ✓ | ✓ | SOS、數字；±20% 抖動、速度從 60 到 110 ms、一直亮報錯後恢復；字母打到一半 reset |
| chess | tb_vga_chess | 5 | PASS | ✓ | ✓ | ✓ | — | 兩種格子逐像素；消隱區全黑；reset 期間座標停在 (0,0) |
| hc05_at | tb_hc05_at | 20 | PASS | ✓ | ✓ | ✓ | ✓ | AT 指令與 OK；ERROR、超長回覆只留 6 字、frame error；傳送途中 reset |
| frame_rx | tb_frame_rx | 12 | PASS | ✓ | ✓ | ✓ | ✓ | 好幀；檢查碼錯、資料 ≥ 0x40、中途又收到 0xFE、全空幀；收一半 reset |
| span_buffer | tb_span_buffer | 9 | PASS | ✓ | ✓ | ✓ | — | 等 swap_tick 才換；commit 和 swap 同一個時脈、半幀不顯示；reset 變空白 |
| silhouette | tb_silhouette_top | 12 | PASS | ✓ | ✓ | — | — | 整合：真的 UART 送幀、ACK/NAK、逐像素比對兩種格寬；壞幀不改畫面 |
| divider | tb_divider | 9 | PASS | ✓ | ✓ | ✓ | — | 和 `/` 比對 199 組；被除數 0、除數 1、整除、最大值、除以 0、忙碌時再 start；reset 清 busy |
| frame_stats | tb_frame_stats | 11 | PASS | ✓ | ✓ | — | — | 格數、Σ列號、頭頂；第 0 / 59 列、不合法邊界、雜點列、空幀、壞幀不更新 |
| jump_detect | tb_jump_detect | 27 | PASS | ✓ | ✓ | ✓ | ✓ | NONE→CALIB→STAND→AIR→STAND；上升 2 列不算 3 列算、落地遲滯、冷卻、空中太久重新校正、SW 調門檻 |
| ov7670_init | tb_ov7670_init | 10 | PASS | ✓ | ✓ | — | ✓ | SCCB 寫入順序、ID 0x42、第 9 位元放開；設定途中要求 lock 會排隊、最後一個要求為準 |
| ov7670_capture | tb_ov7670_capture | 5 | PASS | ✓ | ✓ | — | — | 2400 格縮圖平均值、人的方塊位置；y_odd = 1 取到色度 |
| cam_frontend | tb_cam_frontend | 13 | PASS | ✓ | ✓ | ✓ | 間接 | 拍 16 張背景後就緒（看 capturing / bg_ready、每張一個 good，沒直接看列處理的 state）、左右翻轉；單格雜點、低於門檻、比背景暗；reset 清背景 |
| game_rom | tb_game_rom | 12 | PASS | ✓ | ✓ | — | — | 抽查圖檔列；超出範圍、不認得的字元讀到 0 |
| dino_game | tb_dino_game | 26 | PASS | ✓ | ✓ | ✓ | ✓ | READY→RUN→OVER→RUN；跳躍高度與時間、BCD 分數、加速；OVER 1 秒內跳不理、KEY0 重來；reset 清最高分 |
| bg_capture | tb_bg_capture | 8 | PASS | ✓ | ✓ | ✓ | ✓ | 3→2→1 倒數後送一次；倒數中再按不理；reset 中斷倒數 |
| dino | tb_dino_top | 25 | PASS | ✓ | — | ✓ | ✓ | 整合：開機 reset 後在 READY；UART 送剪影、FPGA 自己判斷跳躍、遊戲進入 RUN、畫面像素、開關 |
| dino_cam | tb_dino_cam | 15 | PASS | ✓ | — | — | ✓ | 整合（鏡頭模式）：SCCB 設定、倒數拍背景、偵測校正、跳躍開始遊戲、切回藍牙不收鏡頭剪影 |

另外兩項不是 Verilog testbench：
- `web`：`node tools/test_morse_flash.js`（網頁端摩斯閃光的測試），結果 PASS（87 項）。
- `lint`：各頂層用 `iverilog -Wall` 編譯，確認編得過，結果 9 個頂層都編譯成功。

合計：25 個 Verilog testbench，477 項檢查，全部 PASS，0 個 FAIL，make 結束碼 0。

## 投影片波形圖

| 圖 | testbench | 畫了什麼 |
|---|---|---|
| `wave_dino_game.png` | tb_dino_game | 跳一下 READY→RUN；KEY0 重來；撞到 → OVER、over_t 數到 60 才能再開；reset |
| `wave_jump_detect.png` | tb_jump_detect | NONE→CALIB（16 幀）→STAND；上升 2 列不算；3 列 → AIR + jump 脈衝 → 落地、冷卻中回彈不算、再跳；reset |
| `wave_uart.png` | tb_uart | 0xA5 經 tx 接回 rx 的完整 frame；手動送 0x77 停止位元給 0 → frame_err |
| `wave_frame_rx.png` | tb_frame_rx | 0xFE 開頭與寫入位址；好幀檢查碼 → good；檢查碼錯 → bad；資料 0x41 → bad |

重畫：`python3 docs/slides/waveforms.py`（先跑 `make` 產生 VCD）。
