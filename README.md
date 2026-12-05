# Verilog 期末專案（光學摩斯碼接收機）

DE10-Lite（MAX 10）。課程 703864001 / 753867001，2026/12/18 demo。
題目方向暫定為光學摩斯碼接收機：手機螢幕黑白閃爍送出摩斯碼，板子用光感測模組讀取、自己估計速度並解碼，
顯示在七段。**題目尚待老師核准**（含光感測模組這個外接硬體）。
目前全部只在模擬與瀏覽器裡驗證過，尚未上板。細節見 `docs/`。

## 資料夾

```
final/
├── rtl/                     可合成的設計檔（全部 Verilog-2001，副檔名 .v）
│   ├── morse/               摩斯碼核心
│   │   ├── morse_encode.v     ASCII -> 摩斯樹節點編號
│   │   ├── morse_decode.v     節點編號 -> ASCII
│   │   └── morse_entry_fsm.v  按鍵輸入狀態機
│   ├── optical/             光學接收機
│   │   ├── light_filter.v     光感測輸出的同步與毛刺過濾
│   │   ├── ms_tick.v          每毫秒一個脈衝
│   │   └── morse_rx_fsm.v     量亮暗長度、估計速度、判斷點橫與間隔
│   ├── input/
│   │   └── button_cond.v      同步、去彈跳、單脈衝
│   ├── display/
│   │   ├── seg7_char.v        ASCII -> 七段
│   │   └── text_buffer.v      最近 5 個字元的移位暫存器
│   ├── uart/
│   │   ├── uart_tx.v
│   │   └── uart_rx.v
│   ├── vga/
│   │   ├── vga_sync.v         640x480@60 時序
│   │   └── pixel_test_gen.v   測試圖案
│   └── top/                 頂層（Quartus 的 Top-level entity 從這裡選）
├── tb/                      testbench，檔名 tb_<模組>.v
├── tools/
│   ├── morse_flash.html     手機端網頁：讓螢幕閃爍送出摩斯碼
│   └── test_morse_flash.js  網頁的測試（Node）
├── sim/
│   ├── build/               編譯產物與 log（make 產生，可刪）
│   └── waves/               .vcd 波形（make 產生，用 GTKWave 開）
├── docs/
│   ├── design.md            設計說明與驗證對照
│   ├── research.md          網路上類似專案的調查結果
│   └── progress.md          進度紀錄與待辦
└── Makefile
```

## 跑測試

需要 Icarus Verilog 與 Node。在 repo 根目錄：

```
make            全部 testbench、網頁測試、頂層編譯檢查
make optical    只跑一個（codec typer vga_sync pixel vga_top uart link light_filter optical chess web）
make lint       只檢查各頂層編譯
make clean
```

## 頂層

| Top-level entity | 檔案 | 用途 |
|---|---|---|
| `morse_optical_rx_top` | rtl/top/morse_optical_rx_top.v | **主題目**：光學摩斯碼接收機 |
| `morse_typer_top` | rtl/top/morse_typer_top.v | 單板：兩顆鍵打摩斯，七段顯示 |
| `morse_bt_top` | rtl/top/morse_bt_top.v | 藍牙模組（9600 baud）與手機互傳 |
| `morse_wire_top` | rtl/top/morse_wire_top.v | 兩塊板子跳線互傳（115200 baud），兩塊燒同一個檔 |
| `vga_test_top` | rtl/top/vga_test_top.v | VGA 時序與座標測試圖案 |
| `vga_chess_top` | rtl/top/vga_chess_top.v | VGA 滿版棋盤，Quartus 專案在 `quartus/vga_chess/`（腳位已填） |
| `dino_top` | rtl/top/dino_top.v | 真人跳躍控制的雪地跑酷：收剪影、FPGA 判斷起跳、遊戲畫面、KEY1 倒數拍背景，Quartus 專案在 `quartus/dino/`（腳位已填） |
| `silhouette_top` | rtl/top/silhouette_top.v | 經 HC-05 收網頁送來的剪影，VGA 畫出來，Quartus 專案在 `quartus/silhouette/`（腳位已填） |
| `hc05_at_top` | rtl/top/hc05_at_top.v | 用板子送 AT 指令設定 HC-05 的 baud，Quartus 專案在 `quartus/hc05_at/`（腳位已填） |

`morse_bt_top` 與 `morse_wire_top` 都是 `morse_link_top` 加一個 baud 參數的外殼。

### 光學接收機的使用方式

1. 光感測模組（要有數位輸出）的輸出接到 GPIO 排針，Pin Planner 指定給 `LIGHT_IN`。
2. 手機開 `tools/morse_flash.html`（可用 AirDrop、雲端硬碟或任何靜態網頁空間），亮度調到最大、關自動亮度。
3. 手機螢幕貼住感測器（建議用紙筒圍住擋環境光），按開始。有 3 秒貼上去，接著 8 個點的前導讓板子抓速度，再送出文字。
4. SW1 反相：看 LEDR[0]，要讓它在螢幕亮的時候點亮。模組上的可變電阻調亮暗門檻。
5. SW9 往上撥，HEX2~HEX0 顯示板子目前估計的單位時間（毫秒，十六進位）。

光敏電阻反應慢（資料表約 20 至 55 ms），單位時間預設 200 ms，約每 10 秒傳 5 個字元。

## 課程要求對照

| 要求 | 對應 |
|---|---|
| 至少 3 個 module | 21 個 module（14 個子模組加 7 個頂層） |
| 至少 1 個 FSM | `morse_rx_fsm`（7 個狀態）、`morse_entry_fsm`、`uart_rx`、`uart_tx` |
| 階層 instantiation | 各頂層呼叫子模組，見 `docs/design.md` |
| 同步設計、`<=` | 所有時序邏輯皆用 `<=`；25 MHz 像素時脈用致能脈衝，不另做時脈域 |
| 實體輸入與輸出 | 光感測模組、KEY、SW、七段、LEDR、VGA |
| 外接硬體要事先核准 | 光感測模組（必要）、藍牙模組、VGA 螢幕或轉接器、跳線（選用） |
| testbench：一般、邊界、reset、FSM 轉移、波形 | 10 個 testbench，263 項檢查，波形在 `sim/waves/`；網頁另有 87 項 |

## 上板前

除了 `quartus/vga_chess/`、`quartus/hc05_at/`、`quartus/silhouette/`、`quartus/dino/` 以外，腳位沒有填。HEX、KEY、SW、LEDR、VGA 沿用 Terasic 範例專案的 `.qsf`；
`LIGHT_IN`、`LINK_RX`、`LINK_TX` 自己在 Pin Planner 指到 GPIO 排針（3.3V）。
光感測模組的實際反應速度與輸出極性還沒有實測。
