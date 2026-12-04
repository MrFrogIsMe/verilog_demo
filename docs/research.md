# 類似專案調查

2026/11/23，由一個 agent 做網路搜尋後整理，約 11 次搜尋，實際開啟 4 個頁面。
標 `read` 的是真的打開讀過，標 `snippet` 的只看過搜尋摘要，沒有驗證內容。
搜尋不完整，下面的結論只代表這次找到的東西。

## 結論

- 用光敏電阻讀閃光並解摩斯碼，在 Arduino 上很常見，這個概念本身不新。
- 這次搜尋沒找到「FPGA 加 Verilog、光感測、摩斯接收」的專案，也沒找到「手機螢幕當發送端」配摩斯碼的專案。
  但搜尋並不完整，建議自己在 GitHub 搜尋 `morse` 加 `ldr` 或 `photoresistor` 加 `verilog` 再確認一次。
- 所以創意要靠執行方式與現場效果，不能靠概念本身。FPGA 端的自適應計時與同步標記，是別的專案裡少見的部分。

## 1. 光學摩斯接收的先前作品

| 來源 | 狀態 | 內容 | 和我們的差別 |
|---|---|---|---|
| projecthub.arduino.cc/shjin/476e511a-0a38-4e7d-8425-f3796574c66f | read | Arduino Uno、光敏電阻、1 ms 取樣；門檻取最大最小值的中間，每 5 秒更新；點 0.5 至 1.5 單位、橫 2 至 4、長間隔 5 以上；測過最小單位 10 ms | 判斷邏輯很接近，但是微控制器加 LED 發送端 |
| github.com/aingthawan/Signal_and_System_MiniProject_FlashingMorseDecoder | read | Arduino Uno 發送、Nano 加 GY-30 光感測接收，課程小專題 | 概念接近，不是 FPGA 也沒有手機 |
| instructables.com/Transmit-and-Receive-Morse-Code-Using-Light-With-A | snippet（頁面本文沒取回） | Arduino 加手機相機 | |
| gist.github.com/krobro/4eb81265cb09cc28a8c7 | snippet | 光感測加門檻，提到門檻要依環境光調 | |
| projecthub.arduino.cc/Dziubym/...laser-modules-c260e3、hackster.io/mdraber/...-10518b | snippet | 雷射加光敏電阻 | |
| hackster.io/sagargsangodkar/visible-light-communication-and-decoding-e02337 | snippet | 手機螢幕當發送端、光電二極體接收、TI C5515 DSP | 最接近「手機螢幕到感測器」，但不是摩斯碼也不是 FPGA |
| ece.ucf.edu/seniordesign/sp2025su2025/g01/Docs/Divide&ConquerGroup1.pdf | snippet | 摩斯碼光脈衝、光電二極體 | |

## 2. FPGA 上的摩斯碼專案（輸入都是按鍵、鍵盤或 UART，沒有光學）

| 來源 | 狀態 | 內容 |
|---|---|---|
| github.com/duytrangiale/MorseCodeRecognition | read | Verilog、Basys3。按鍵少於 3 秒是點，3 秒以上是橫；解成字母與 4 字單字，顯示在 LED 與七段。固定時間，沒有自適應 |
| fpga.mit.edu/videos/2007/team17/report.pdf | snippet | MIT 6.111，解碼人手敲的摩斯碼，著重在穩定的計時，可能是最接近的自適應計時先例 |
| digilent.com/blog/morse-keyer-project-with-arty-a7/ | snippet | 學生做的 keyer，狀態機加計數器處理時間規則 |
| github.com/skyli42/Morse-Buddy | snippet | Verilog 課程期末專題，需要鍵盤與 VGA |
| github.com/peplxx/morse-coder | snippet | Quartus 編碼與解碼，用 Python 產生 Verilog 摩斯表 |
| github.com/tahirzia-1/fpga-morse-code-encoder | snippet | Nexys 4 DDR，數字轉 LED，固定時間 |
| ijert.org/fpga-based-morse-code-communication-system-using-uart-and-7-segment-display | snippet | UART 輸入、摩斯解碼、七段 |
| hackaday.io/project/162414/instructions | snippet | 用摩斯碼控制音訊或射頻載波 |
| journeys.dartmouth.edu/luisdverdi22/?p=271 | snippet | Basys 3 上的 VHDL，按鍵轉摩斯 |
| instructables.com/VHLD-Photosensitive-Synth-Machine | snippet（只取回標題） | 感光的 VHDL 合成器，可能是 FPGA 光感測的先例，值得自己打開看 |

## 3. 其他小點子

搜尋沒有找到有趣的小專案文章，只有泛用清單。下面是 agent 自己的想法，**沒有來源**，估計工時也是它的判斷：

- 傾斜板子選字母，以 LED 閃爍的摩斯碼送出（約 1.5 週）。
- 搖晃擲骰子，用加速度計雜訊當 LFSR 種子（約 1 週）。
- 兩顆按鈕的反應時間對決，七段顯示毫秒，偵測搶按（約 1 週）。
- 用聲音感測模組做拍手或敲擊節奏鎖，比對的是節奏而不是單一聲響（約 2 週）。
- 板子當水平儀，LED 顯示濾波後的傾斜（約 1 週）。
- 自適應的敲擊節奏偵測，可重用計時估計的想法（約 1.5 週）。
- Rule 30 或 Rule 110 細胞自動機，顯示在開關、LED 與 VGA（約 1.5 週）。

加速度計相關的基礎專案（snippet）：github.com/mustaphacris/FPGA-Accelerometer-Interface、
ece.ucdavis.edu/~bbaas/180/tutorials/accelerometer.html、github.com/w3arycod3r/fpga-defender（DE10-Lite 加 VGA）、
faculty-web.msoe.edu/johnsontimoj/EE3921/files3921/partial_project_list.pdf。

## 4. 光敏電阻讀手機螢幕的注意事項

| 項目 | 內容 | 來源 |
|---|---|---|
| 反應速度 | GL5528 上升約 20 ms、衰減約 30 ms，不適合高速光訊號；其他清單給 30 ms 或 45 與 55 ms；LCSC 說數十到數百 ms | tinkered.ai/components/ldr-gl5528、radiolocman.com/datasheet/data.html?di=632245、lcsc.com 的 LDR 文章（皆 snippet） |
| 建議速度 | 單位時間至少約 200 至 300 ms；Arduino 頁面測的 10 ms 遠比這個快 | 由上面兩項推得 |
| 環境光 | 數位輸出模組的門檻由可變電阻決定，環境光會讓它偏掉；對策是暗一點的房間、螢幕貼近、紙筒圍住 | Arduino 頁面（read） |
| 類比輸出 | 接 MAX 10 的 ADC 可自適應門檻，但可能要另外核准 | agent 的建議 |
| OLED 調光閃爍 | PWM 約 50 至 500 Hz，LCD 約 1 kHz 以上；慢速 LDR 會平均掉，快速光電二極體模組才會看到 | dxomark.com/flicker-the-display-affliction/（snippet）；影響程度是 agent 的推論 |
| 螢幕更新率 | 60 至 120 Hz，網頁時間被量化成 8 至 17 ms；用 `requestAnimationFrame`，不要用 `setTimeout` | agent 的建議；我們的網頁已照做並實測 |
| 其他 | 亮度調最大並關閉自動亮度，螢幕不要休眠，螢幕比 LED 暗所以要貼近感測器 | agent 的建議 |
| 資料率 | 沒有找到 60 Hz 螢幕當資料通道的實測資料；專利約每個畫面更新 1 位元，並用前導同步 | agent 的整理，支持我們用前導 |

## 對設計的影響

- 單位時間預設從原本構想的 100 ms 改成 200 ms。
- 前導保留（8 個點，同時是同步標記）。
- 先找一顆反應快的模組（光電二極體或光電晶體管）可以把單位時間縮短，要實測後才知道。
