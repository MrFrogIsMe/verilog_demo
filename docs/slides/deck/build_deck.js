// 期末簡報產生器：node build_deck.js -> final_deck.pptx
// 圖都來自 docs/slides/*.png、sim/snap/*.png；先跑 python3 docs/slides/build_all.py 與 make snap。
// 需要 pptxgenjs（NODE_PATH 指到裝了 pptxgenjs 的 node_modules）。
const path = require("path");
const fs = require("fs");
const { execSync } = require("child_process");
const pptxgen = require("pptxgenjs");

const HERE = __dirname;
const SLIDES = path.resolve(HERE, "..");
const REPO = path.resolve(HERE, "../../..");
const OUT = path.join(HERE, "final_deck.pptx");
const APPLY_THEME = process.env.APPLY_THEME; // skill 的 apply_theme.js 路徑（可省略）

// 配色取自使用者挑的 Canva 聖誕模板
const THEME = {
  name: "Verilog Christmas",
  headFontFace: process.env.DECK_FONT || "PingFang TC",
  bodyFontFace: process.env.DECK_FONT || "PingFang TC",
  colors: {
    dk1: "2B2B2B", lt1: "FFFFFF", dk2: "3E5641", lt2: "FFF6EC",
    accent1: "3E5641", // 深綠：標題
    accent2: "B4473A", // 紅：強調
    accent3: "E3AE4E", // 芥末黃
    accent4: "8C9C74", // 灰綠
    accent5: "F1C6B5", // 粉
    accent6: "4A90B8", // 雪藍
    hlink: "4A90B8", folHlink: "8C9C74",
  },
};
const HEX = THEME.colors;
const CODE_FONT = "Courier New";

const pres = new pptxgen();
pres.layout = "LAYOUT_WIDE"; // 13.333 x 7.5 in
pres.theme = { headFontFace: THEME.headFontFace, bodyFontFace: THEME.bodyFontFace };
pres.title = "Verilog 期末專案";
const C = pres.SchemeColor;
const SW = 13.333, SH = 7.5;

// ---------- 版型 ----------
pres.defineSlideMaster({
  title: "TITLE",
  background: { color: HEX.lt2 },
  objects: [
    { placeholder: { options: { name: "title", type: "title", x: 0.8, y: 2.3, w: 6.6, h: 1.6,
      fontSize: 54, bold: true, color: C.accent1, valign: "middle" }, text: "" } },
    { placeholder: { options: { name: "body", type: "body", x: 0.8, y: 4.0, w: 6.6, h: 1.2,
      fontSize: 22, color: C.accent2, valign: "top" }, text: "" } },
  ],
});
pres.defineSlideMaster({
  title: "SECTION",
  background: { color: HEX.dk2 },
  objects: [
    { placeholder: { options: { name: "title", type: "title", x: 0.8, y: 2.6, w: 11.7, h: 1.4,
      fontSize: 54, bold: true, color: C.background1, align: "center", valign: "middle" }, text: "" } },
    { placeholder: { options: { name: "body", type: "body", x: 0.8, y: 4.1, w: 11.7, h: 0.8,
      fontSize: 24, color: C.accent3, align: "center", valign: "top" }, text: "" } },
  ],
});
pres.defineSlideMaster({
  title: "CONTENT",
  background: { color: HEX.lt2 },
  objects: [
    { placeholder: { options: { name: "title", type: "title", x: 0.6, y: 0.35, w: 12.1, h: 0.9,
      fontSize: 36, bold: true, color: C.accent1, valign: "middle" }, text: "" } },
  ],
  slideNumber: { x: 12.4, y: 7.0, w: 0.6, h: 0.3, fontSize: 11, color: "8C9C74" },
});

// ---------- 小工具 ----------
const exists = (p) => fs.existsSync(p);
const sizeCache = {};
function imgSize(p) {
  if (!sizeCache[p]) {
    const out = execSync(`sips -g pixelWidth -g pixelHeight "${p}"`).toString();
    const w = +out.match(/pixelWidth: (\d+)/)[1];
    const h = +out.match(/pixelHeight: (\d+)/)[1];
    sizeCache[p] = { w, h };
  }
  return sizeCache[p];
}

// 等比例放進 (x,y,w,h) 的框，置中；圖不存在就畫一個缺圖框
function fitImage(slide, file, x, y, w, h, opts = {}) {
  const p = path.isAbsolute(file) ? file : path.join(REPO, file);
  if (!exists(p)) {
    slide.addShape(pres.shapes.ROUNDED_RECTANGLE, { x, y, w, h, rectRadius: 0.1,
      fill: { color: "FFFFFF" }, line: { color: HEX.accent2, width: 1.5, dashType: "dash" } });
    slide.addText(`缺圖：${path.basename(p)}`, { x, y, w, h, align: "center", valign: "middle",
      fontSize: 16, color: C.accent2, isTextBox: true });
    return { x, y, w, h };
  }
  const s = imgSize(p);
  const r = Math.min(w / s.w, h / s.h);
  const iw = s.w * r, ih = s.h * r;
  const ix = x + (w - iw) / 2, iy = y + (h - ih) / 2;
  if (opts.frame) {
    slide.addShape(pres.shapes.ROUNDED_RECTANGLE, { x: ix - 0.08, y: iy - 0.08, w: iw + 0.16, h: ih + 0.16,
      rectRadius: 0.08, fill: { color: "FFFFFF" }, line: { color: HEX.dk2, width: 2 } });
  }
  slide.addImage({ path: p, x: ix, y: iy, w: iw, h: ih, altText: opts.alt || path.basename(p) });
  return { x: ix, y: iy, w: iw, h: ih };
}

const seenSections = new Set();
function useSection(name) {
  if (!seenSections.has(name)) { pres.addSection({ title: name }); seenSections.add(name); }
  return name;
}

function content(title, section, notes) {
  useSection(section);
  const s = pres.addSlide({ masterName: "CONTENT", sectionTitle: section });
  s.addText(title, { placeholder: "title" });
  if (notes) s.addNotes(notes);
  return s;
}

function bigLine(slide, text, x, y, w, h, opts = {}) {
  slide.addText(text, { x, y, w, h, fontSize: opts.size || 40, bold: opts.bold !== false,
    color: opts.color || C.accent2, align: opts.align || "left", valign: "middle", margin: 0,
    isTextBox: true });
}

function smallLine(slide, text, x, y, w, h, opts = {}) {
  slide.addText(text, { x, y, w, h, fontSize: opts.size || 20, color: opts.color || C.text1,
    align: opts.align || "left", valign: "middle", margin: 0, isTextBox: true });
}

// 圓角卡片 + 標頭 + 一行字
function card(slide, x, y, w, h, head, body, color) {
  slide.addShape(pres.shapes.ROUNDED_RECTANGLE, { x, y, w, h, rectRadius: 0.2,
    fill: { color: color }, line: { color: color } });
  slide.addText(head, { x: x + 0.3, y: y + 0.3, w: w - 0.6, h: 1.0, fontSize: 28, bold: true,
    color: "FFFFFF", margin: 0, valign: "middle", isTextBox: true });
  if (body) slide.addText(body, { x: x + 0.3, y: y + 1.35, w: w - 0.6, h: h - 1.6, fontSize: 22,
    color: "FFFFFF", margin: 0, valign: "top", isTextBox: true });
}

function section(title, sub, secName) {
  const s = pres.addSlide({ masterName: "SECTION", sectionTitle: useSection(secName || title) });
  s.addText(title, { placeholder: "title" });
  if (sub) s.addText(sub, { placeholder: "body" });
  return s;
}

// ---------- 讀 FSM 程式碼節錄 ----------
function readJson(p) { return exists(p) ? JSON.parse(fs.readFileSync(p, "utf8")) : {}; }
const SNIP = Object.assign({}, readJson(path.join(SLIDES, "fsm_snippets.json")),
  readJson(path.join(SLIDES, "fsm_snippets_camera.json")));

// 節錄的程式碼：縮排改成 2 格、行內對齊用的連續空白縮成 1 格，避免在投影片上換行
function tidyCode(t) {
  if (!t) return t;
  return t.split("\n").map((ln) => {
    const m = ln.match(/^(\s*)(.*)$/);
    const indent = " ".repeat(Math.floor(m[1].length / 2));
    return indent + m[2].replace(/(\S)\s{2,}/g, "$1 ");
  }).join("\n");
}

function codeBlock(slide, label, code, x, y, w, h, color, fs) {
  slide.addText(label, { x, y, w, h: 0.32, fontSize: 14, bold: true, color, margin: 0, isTextBox: true });
  slide.addShape(pres.shapes.ROUNDED_RECTANGLE, { x, y: y + 0.34, w, h: h - 0.34, rectRadius: 0.06,
    fill: { color: "FFFFFF" }, line: { color: "D9D2C5", width: 1 } });
  slide.addText(code || "（待補）", { x: x + 0.1, y: y + 0.4, w: w - 0.2, h: h - 0.46, fontFace: CODE_FONT,
    fontSize: fs, color: C.text1, valign: "top", margin: 0, lineSpacingMultiple: 1.0, isTextBox: true });
}

function fsmSlide(mod, title, oneLine, file, notes) {
  const s = content(title, "FSM", notes);
  smallLine(s, oneLine, 0.6, 1.25, 7.6, 0.45, { size: 20, color: C.accent2 });
  smallLine(s, file, 7.45, 1.25, 5.55, 0.45, { size: 12, color: "8C9C74", align: "right" });
  fitImage(s, `docs/slides/fsm_${mod}.png`, 0.3, 1.85, 7.0, 5.2, { alt: `${mod} 狀態圖` });
  const sn = SNIP[mod] || {};
  const b = [tidyCode(sn.block1), tidyCode(sn.block2), tidyCode(sn.block3)];
  const n = b.map((t) => (t ? t.split("\n").length : 1));
  const total = n[0] + n[1] + n[2];
  const room = 5.45 - 3 * (0.34 + 0.16) - 2 * 0.08; // 標籤、框內留白、區塊間距
  let fs = 11;
  while (fs > 9 && total * fs * 1.2 / 72 > room) fs -= 1;
  const lh = fs * 1.2 / 72;
  const x = 7.45, w = 5.55;
  let y = 1.8;
  const labels = ["Block 1 狀態暫存器", "Block 2 下一狀態邏輯", "Block 3 輸出邏輯"];
  const colors = [C.accent1, C.accent2, C.accent4];
  for (let i = 0; i < 3; i++) {
    const h = n[i] * lh + 0.34 + 0.16;
    codeBlock(s, labels[i], b[i], x, y, w, h, colors[i], fs);
    y += h + 0.08;
  }
  return s;
}

// ======================= 投影片 =======================

// 1 標題
{
  const s = pres.addSlide({ masterName: "TITLE", sectionTitle: useSection("開場") });
  s.addText("跳起來送禮物", { placeholder: "title" });
  s.addText("Verilog 期末專案｜DE10-Lite", { placeholder: "body" });
  fitImage(s, "sim/snap/hero.png", 7.6, 1.2, 5.2, 5.0, { frame: true, alt: "遊戲畫面" });
  s.addNotes("遊戲名稱暫定，可改。");
}

// ---------- 發想 ----------
{
  const s = content("題目怎麼來的", "發想", "三個想法，前兩個沒做。");
  const cols = [HEX.accent3, HEX.accent4, HEX.accent5];
  for (let i = 0; i < 3; i++) {
    const x = 0.8 + i * 4.0;
    s.addShape(pres.shapes.ROUNDED_RECTANGLE, { x, y: 2.0, w: 3.6, h: 4.2, rectRadius: 0.3,
      fill: { color: cols[i] }, line: { color: cols[i] } });
    s.addText(`0${i + 1}`, { x, y: 2.3, w: 3.6, h: 0.6, align: "center", fontSize: 24, bold: true,
      color: C.background1, isTextBox: true });
    s.addText("?", { x, y: 3.0, w: 3.6, h: 2.4, align: "center", valign: "middle", fontSize: 120,
      bold: true, color: C.background1, isTextBox: true });
  }
}
{
  const s = content("① 摩斯密碼", "發想", "最早想做摩斯碼收發，按鍵或光感測輸入、七段顯示。做出來發現太簡單。");
  fitImage(s, "docs/slides/morse_tree.png", 0.5, 1.4, 8.0, 5.7, { alt: "摩斯碼樹" });
  bigLine(s, "太簡單", 8.9, 3.2, 4.0, 1.2, { size: 66 });
}
{
  const s = content("② 手勢數字辨識", "發想", "拍手勢，用小型神經網路辨識 0 到 9。");
  fitImage(s, "docs/slides/nn_mlp.png", 0.5, 1.4, 12.3, 5.7, { alt: "MLP 示意" });
}
{
  const s = content("② 手勢數字辨識", "發想",
    "參考影片：Founders, Inc. 訪問 Config AI 創辦人。他們說手動把 PyTorch 模型轉成 Verilog 要數週到數月。" +
    "我的情況是要大量試錯、嘗試不同的量化與平行度組合，時間不夠。");
  fitImage(s, "docs/slides/deck/img/yt_nn_fpga.jpg", 0.5, 1.4, 7.6, 5.4, { frame: true, alt: "影片截圖" });
  bigLine(s, "太花時間", 8.6, 2.9, 4.4, 1.2, { size: 66 });
  smallLine(s, "Config AI：手動部署要數週到數月", 8.6, 4.2, 4.5, 0.6, { size: 16 });
}
{
  const s = content("③ Chrome 小恐龍", "發想", "最後選 Chrome 斷網小恐龍，改成用身體跳來控制。");
  fitImage(s, "docs/slides/ref/chrome_dino.png", 0.6, 1.6, 12.1, 3.2, { frame: true, alt: "Chrome 小恐龍" });
  bigLine(s, "改成用身體跳", 0.6, 5.3, 12.1, 1.1, { size: 54, align: "center" });
}

// ---------- 遊戲 ----------
section("遊戲", "跳起來送禮物");
{
  const s = content("遊戲畫面", "遊戲", "VGA 640×480 輸出。左上角小視窗是偵測到的剪影。");
  fitImage(s, "sim/snap/hero.png", 1.4, 1.4, 10.5, 5.8, { frame: true, alt: "遊戲畫面" });
}
{
  const s = content("故事", "遊戲", "聖誕夜，原創角色 doggy 要把禮物送到每一家，路上跳過障礙物。");
  fitImage(s, "sim/snap/doggy.png", 0.6, 1.5, 7.0, 5.5, { frame: true, alt: "doggy" });
  bigLine(s, "聖誕夜", 8.2, 2.6, 4.6, 1.0, { size: 48, color: C.accent1 });
  bigLine(s, "doggy 要把禮物送完", 8.2, 3.7, 4.6, 1.0, { size: 30 });
}
{
  const s = content("怎麼玩", "遊戲",
    "KEY1 倒數三秒，人先離開畫面讓網頁或鏡頭拍背景。之後站回來，跳起來角色就跳。撞到障礙物遊戲結束，等一秒再跳就重來，KEY0 隨時開新局。");
  const steps = [
    ["1 拍背景", "KEY1 倒數 3 秒", "sim/snap/countdown.png"],
    ["2 跳起來", "人跳，doggy 跳", "sim/snap/run.png"],
    ["3 撞到重來", "等 1 秒再跳", "sim/snap/over.png"],
  ];
  steps.forEach(([h, b, img], i) => {
    const x = 0.6 + i * 4.15;
    fitImage(s, img, x, 1.6, 3.9, 3.0, { frame: true });
    bigLine(s, h, x, 4.9, 3.9, 0.7, { size: 30, color: C.accent1, align: "center" });
    smallLine(s, b, x, 5.6, 3.9, 0.5, { size: 20, align: "center" });
  });
}
{
  const s = content("怎麼判定跳", "遊戲",
    "紅線：校正時 16 張畫面的站姿頭頂高度。黃線：紅線往上 N 列，N = 3 + SW4..2，SW5 再減 2。" +
    "綠線：目前頭頂，取最上面連續兩列有剪影的位置。綠線高過黃線就算跳，舉手也會觸發。");
  fitImage(s, "docs/slides/ref/jump_lines.png", 0.5, 1.4, 7.6, 5.7, { frame: true, alt: "跳躍判定示意" });
  const items = [["B4473A", "紅", "站著時的頭頂"], ["E3AE4E", "黃", "起跳門檻"], ["3E8E4F", "綠", "現在的頭頂"]];
  items.forEach(([col, name, desc], i) => {
    const y = 1.9 + i * 1.15;
    s.addShape(pres.shapes.ROUNDED_RECTANGLE, { x: 8.6, y: y + 0.2, w: 0.9, h: 0.5, rectRadius: 0.1,
      fill: { color: col }, line: { color: col } });
    smallLine(s, `${name}線　${desc}`, 9.7, y, 3.4, 0.9, { size: 24 });
  });
  bigLine(s, "綠高過黃 = 跳", 8.6, 5.6, 4.5, 1.0, { size: 34 });
}

// ---------- 系統 ----------
section("系統", "資料怎麼走");
{
  const s = content("接線：藍牙版", "系統",
    "手機或電腦開網頁，用鏡頭拍人、在網頁做背景相減，縮成 40×60 剪影，經 HC-05 藍牙送到板子。");
  fitImage(s, "docs/slides/system_wiring.png", 0.4, 1.3, 12.5, 5.9, { alt: "藍牙版接線" });
}
{
  const s = content("接線：相機版", "系統", "SW8 往上改用 OV7670 鏡頭，接在 JP1，影像處理全部在 FPGA 裡做。");
  fitImage(s, "docs/slides/system_wiring_camera.png", 0.4, 1.3, 12.5, 5.9, { alt: "相機版接線" });
}
{
  const s = content("為什麼影像處理放網頁", "系統",
    "HC-05 115200 baud 約每秒 11,520 bytes。40×60 灰階圖 2,400 bytes，一秒最多 4.8 張。" +
    "網頁先算好剪影，每列只送左右邊界，一張 122 bytes，實測 26.1 fps、0 遺失、延遲中位數 92 ms。" +
    "另一個原因是當時手邊沒有相機模組，只有藍牙模組。");
  fitImage(s, "docs/slides/bandwidth.png", 0.4, 1.3, 8.4, 5.9, { alt: "頻寬比較" });
  bigLine(s, "藍牙太慢", 9.1, 2.4, 3.9, 0.9, { size: 44 });
  smallLine(s, "送整張圖 4.8 fps", 9.1, 3.4, 3.9, 0.6, { size: 22 });
  smallLine(s, "送剪影 26 fps", 9.1, 4.0, 3.9, 0.6, { size: 22, color: C.accent1 });
  smallLine(s, "當時也還沒有相機", 9.1, 4.9, 3.9, 0.6, { size: 22 });
}
{
  const s = content("板子上的控制", "系統", "KEY0 開新局，KEY1 拍背景。SW 調角色、門檻、來源。");
  fitImage(s, "docs/slides/controls.png", 0.4, 1.3, 12.5, 5.9, { alt: "控制對照" });
}
{
  const s = content("模組架構", "系統", "頂層 dino_top 底下分成輸入、影像、遊戲、顯示幾塊。");
  fitImage(s, "docs/slides/module_tree.png", 0.4, 1.3, 12.5, 5.9, { alt: "模組樹" });
}
{
  const s = content("用到 FPGA 的地方", "系統",
    "VGA 每 40 ns 出一個像素，同時 UART 收資料、判斷跳躍、算遊戲物理，彼此不搶時間。" +
    "背景圖和角色圖放在晶片內的 ROM，剪影存在 span_buffer。");
  const cards = [
    ["同時跑", "畫面、藍牙、跳躍判定、遊戲一起動", HEX.accent1],
    ["時間固定", "每 40 ns 送出一個像素，不會掉格", HEX.accent2],
    ["晶片內記憶體", "角色、背景、剪影都放在 M9K", HEX.accent3],
    ["改了重燒", "加相機只改 Verilog，板子不用換", HEX.accent4],
  ];
  cards.forEach(([h, b, col], i) => card(s, 0.8 + (i % 2) * 6.0, 1.6 + Math.floor(i / 2) * 2.75, 5.7, 2.45, h, b, col));
}

// ---------- FSM ----------
section("有限狀態機", "課本三段式寫法", "FSM");
fsmSlide("dino_game", "FSM：遊戲流程 dino_game", "READY → RUN → OVER，每 1/60 秒更新一次",
  "rtl/game/dino_game.v", "主要的 FSM。reset 進 READY，跳一下開始，撞到進 OVER，等滿一秒再跳就重來。KEY0 任何狀態都回 RUN。");
fsmSlide("jump_detect", "FSM：跳躍判定 jump_detect", "沒人 → 校正 → 站著 ⇄ 空中",
  "rtl/jump/jump_detect.v", "畫面有人且頭頂合理就進校正，16 張後記下站姿頭頂。上升超過 N 列進空中並送出跳的脈衝。空中太久回校正。");
fsmSlide("bg_capture", "FSM：拍背景倒數 bg_capture", "按 KEY1 倒數 3 秒，再叫網頁拍背景",
  "rtl/game/bg_capture.v");
fsmSlide("frame_rx", "FSM：剪影封包接收 frame_rx", "0xFE 開頭，120 bytes 資料，XOR 檢查碼",
  "rtl/silhouette/frame_rx.v", "資料中途又收到 0xFE 就當新封包開始。資料值 0x40 以上不合法，丟掉。最後比 XOR。");
fsmSlide("uart_rx", "FSM：UART 接收 uart_rx", "起始位元 → 8 個資料位元 → 停止位元",
  "rtl/uart/uart_rx.v", "起始位元在中間點再取樣一次，是雜訊就回 IDLE。");
fsmSlide("uart_tx", "FSM：UART 傳送 uart_tx", "一次送一個 byte，忙碌時 busy = 1", "rtl/uart/uart_tx.v");
fsmSlide("hc05_at_tx", "FSM：藍牙設定 hc05_at_tx", "開機送 AT 指令設定 HC-05", "rtl/uart/hc05_at_tx.v");
fsmSlide("sccb_write", "FSM：鏡頭暫存器寫入 sccb_write", "SCCB 起始 → 送位元 → 停止", "rtl/camera/sccb_write.v");
fsmSlide("ov7670_init", "FSM：鏡頭初始化 ov7670_init", "等待 → 逐一寫入暫存器 → 待命", "rtl/camera/ov7670_init.v");
fsmSlide("cam_frontend", "FSM：鏡頭影像前處理 cam_frontend", "逐列讀 RAM，找剪影左右邊界", "rtl/camera/cam_frontend.v");
fsmSlide("morse_entry_fsm", "FSM：摩斯按鍵輸入 morse_entry_fsm", "發想 ① 留下來的", "rtl/morse/morse_entry_fsm.v");
fsmSlide("morse_rx_fsm", "FSM：光學摩斯接收 morse_rx_fsm", "發想 ① 留下來的", "rtl/optical/morse_rx_fsm.v");

// ---------- 驗證 ----------
section("驗證", "testbench 與波形");
// testbench 總表來自 docs/slides/testbench_summary.md（make 跑完後由人整理）
function readTbRows() {
  const p = path.join(SLIDES, "testbench_summary.md");
  if (!exists(p)) return [];
  return fs.readFileSync(p, "utf8").split("\n")
    .filter((l) => /^\| [a-z_0-9]+ \| tb_/.test(l))
    .map((l) => l.split("|").slice(1, -1).map((c) => c.trim()))
    .map(([target, tb, checks, result, normal, boundary, reset, fsm]) =>
      ({ target, tb, checks, result, normal, boundary, reset, fsm }));
}
const TB_ROWS = readTbRows();
const GAME_TB = ["tb_dino_game", "tb_jump_detect", "tb_bg_capture", "tb_frame_rx", "tb_uart", "tb_hc05_at",
  "tb_span_buffer", "tb_silhouette_top", "tb_frame_stats", "tb_divider", "tb_game_rom", "tb_dino_top",
  "tb_ov7670_init", "tb_ov7670_capture", "tb_cam_frontend", "tb_dino_cam"];

function tbTable(slide, rows) {
  const head = ["testbench", "檢查數", "正常", "邊界", "reset", "FSM 轉換", "結果"].map((t) => ({
    text: t, options: { bold: true, color: "FFFFFF", fill: { color: HEX.dk2 }, align: "center" } }));
  const mark = (v) => (v === "—" ? "" : v);
  const body = rows.map((r) => [r.tb, r.checks, mark(r.normal), mark(r.boundary), mark(r.reset), mark(r.fsm), r.result]
    .map((t, i) => ({ text: t, options: { align: i === 0 ? "left" : "center",
      fontFace: i === 0 ? CODE_FONT : undefined, color: i === 6 ? HEX.dk2 : undefined, bold: i === 6 } })));
  const rowH = Math.min(0.4, 5.7 / (rows.length + 1));
  slide.addTable([head, ...body], { x: 1.2, y: 1.35, w: 10.9, colW: [3.4, 1.2, 1.1, 1.1, 1.1, 1.6, 1.4],
    fontSize: 13, color: C.text1, fill: { color: "FFFFFF" }, rowH,
    border: { type: "solid", pt: 0.75, color: "D9D2C5" } });
}

{
  const s = content("testbench", "驗證", "make 一次跑完全部 testbench，再把各頂層編譯一次。");
  const total = TB_ROWS.reduce((a, r) => a + (+r.checks || 0), 0);
  const fails = TB_ROWS.filter((r) => r.result !== "PASS").length;
  const stats = [[String(TB_ROWS.length), "個 testbench"], [String(total), "項檢查"], [String(fails), "個 FAIL"]];
  stats.forEach(([n, label], i) => {
    const x = 0.9 + i * 4.0;
    bigLine(s, n, x, 2.4, 3.6, 1.6, { size: 88, color: i === 2 ? C.accent1 : C.accent2, align: "center" });
    smallLine(s, label, x, 4.0, 3.6, 0.6, { size: 26, align: "center" });
  });
  smallLine(s, "各自檢查了哪些情況，列在後面兩頁", 0.9, 5.4, 11.6, 0.6,
    { size: 20, align: "center", color: "8C9C74" });
}
{
  const s = content("testbench：遊戲用到的模組", "驗證");
  tbTable(s, GAME_TB.map((t) => TB_ROWS.find((r) => r.tb === t)).filter(Boolean));
}
{
  const s = content("testbench：其他模組", "驗證", "發想 ① 摩斯碼與 VGA 測試圖留下來的模組。");
  tbTable(s, TB_ROWS.filter((r) => !GAME_TB.includes(r.tb)));
}
[
  ["dino_game", "波形：遊戲流程", "跳 → 開始，撞到 → OVER，等 1 秒後重來"],
  ["jump_detect", "波形：跳躍判定", "沒人 → 校正 → 站著 → 空中 → 站著"],
  ["uart", "波形：UART 收送", "起始位元、8 個資料位元、停止位元"],
  ["frame_rx", "波形：剪影封包", "好封包收下，檢查碼錯的丟掉"],
].forEach(([n, t, sub]) => {
  const s = content(t, "驗證", sub);
  fitImage(s, `docs/slides/wave_${n}.png`, 0.3, 1.3, 12.7, 5.95, { alt: `${n} 波形` });
});

// ---------- 結尾 ----------
section("Demo", "現場跳給你看", "結尾");
{
  const s = pres.addSlide({ masterName: "TITLE", sectionTitle: useSection("結尾") });
  s.addText("謝謝", { placeholder: "title" });
  s.addText("Merry Christmas!", { placeholder: "body" });
  fitImage(s, "sim/snap/run_big.png", 7.6, 1.2, 5.2, 5.0, { frame: true });
}

// pptxgenjs 只寫 latin 字型，中文字會落到佈景主題的 ea／Hant（預設新細明體或空白），這裡補上
async function setEastAsianFont(file, font) {
  const JSZip = require("jszip");
  const zip = await JSZip.loadAsync(fs.readFileSync(file));
  for (const name of Object.keys(zip.files).filter((n) => /^ppt\/theme\/theme\d+\.xml$/.test(n))) {
    let xml = await zip.file(name).async("string");
    xml = xml.replace(/<a:ea typeface="[^"]*"\/>/g, `<a:ea typeface="${font}"/>`)
      .replace(/<a:font script="Hant" typeface="[^"]*"\/>/g, `<a:font script="Hant" typeface="${font}"/>`);
    zip.file(name, xml);
  }
  // 資料夾項目會讓雲端服務打不開或無法共同編輯：只把檔案複製到新的 zip
  const out = new JSZip();
  for (const [name, entry] of Object.entries(zip.files)) {
    if (!entry.dir) out.file(name, await entry.async("nodebuffer"), { createFolders: false });
  }
  fs.writeFileSync(file, await out.generateAsync({ type: "nodebuffer", compression: "DEFLATE" }));
}

(async () => {
  await pres.writeFile({ fileName: OUT });
  if (APPLY_THEME) {
    const { applyTheme } = require(APPLY_THEME);
    await applyTheme(OUT, THEME);
  }
  await setEastAsianFont(OUT, THEME.headFontFace);
  console.log("wrote", OUT);
})();
