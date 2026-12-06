// 接線頁：模組照片 + 箭頭，全部是 PowerPoint 原生圖形，之後可以直接在 PowerPoint 裡改。
// 照片在 docs/slides/deck/img/（make_photos.py 產生，來源見 img/CREDITS.md）。

const IMG = "docs/slides/deck/img/";
const CREDIT = "照片：Terasic、Components101、Adafruit（CC BY-SA）、Wikimedia Commons（CC BY-SA 4.0）";

const CARD_Y = 1.5, CARD_H = 2.35;

function makeWiring({ pres, HEX, C, fitImage }) {
  const GREEN = HEX.accent1, RED = HEX.accent2, GRAY = "8C9C74";

  function photoCard(s, x, w, file, name, desc, alt) {
    s.addShape(pres.shapes.ROUNDED_RECTANGLE, { x, y: CARD_Y, w, h: CARD_H, rectRadius: 0.12,
      fill: { color: "FFFFFF" }, line: { color: "D9D2C5", width: 1 } });
    fitImage(s, IMG + file, x + 0.12, CARD_Y + 0.12, w - 0.24, CARD_H - 0.24, { alt });
    s.addText(name, { x: x - 0.3, y: CARD_Y + CARD_H + 0.12, w: w + 0.6, h: 0.5, fontSize: 22, bold: true,
      color: C.accent1, align: "center", valign: "middle", margin: 0, isTextBox: true });
    s.addText(desc, { x: x - 0.3, y: CARD_Y + CARD_H + 0.62, w: w + 0.6, h: 0.42, fontSize: 15,
      color: C.text1, align: "center", valign: "middle", margin: 0, isTextBox: true });
  }

  // 水平箭頭；dir = 1 往右、-1 往左；label 放在線的上方或下方
  function arrow(s, x1, x2, y, { color, dash, label, below, dir = 1 }) {
    const line = { color, width: 3 };
    if (dash) line.dashType = "dash";
    if (dir > 0) line.endArrowType = "triangle"; else line.beginArrowType = "triangle";
    s.addShape(pres.shapes.LINE, { x: x1, y, w: x2 - x1, h: 0, line });
    if (label) {
      s.addText(label, { x: x1 - 0.25, y: below ? y + 0.08 : y - 0.78, w: x2 - x1 + 0.5, h: 0.7,
        fontSize: 13, bold: true, color, align: "center", valign: below ? "top" : "bottom",
        margin: 0, isTextBox: true });
    }
  }

  function footer(s, mode, pins) {
    s.addShape(pres.shapes.ROUNDED_RECTANGLE, { x: 0.6, y: 5.35, w: 12.1, h: 1.35, rectRadius: 0.12,
      fill: { color: "FFFFFF" }, line: { color: "D9D2C5", width: 1 } });
    s.addText([
      { text: mode, options: { fontSize: 22, bold: true, color: C.accent2, breakLine: true } },
      { text: pins, options: { fontSize: 16, color: C.text1 } },
    ], { x: 0.6, y: 5.35, w: 12.1, h: 1.35, align: "center", valign: "middle", margin: 0,
      paraSpaceAfter: 4, isTextBox: true });
    s.addText(CREDIT, { x: 0.6, y: 6.95, w: 11.0, h: 0.3, fontSize: 9, color: GRAY, margin: 0,
      valign: "middle", isTextBox: true });
  }

  // 卡片之間的空隙，回傳 [左, 右]
  const gap = (x, w, nextX) => [x + w + 0.08, nextX - 0.08];

  function bluetooth(s) {
    const w = 2.3, xs = [0.4, 3.8, 7.2, 10.6];
    photoCard(s, xs[0], w, "laptop_web.jpg", "筆電／手機", "網頁做背景相減", "筆電跑網頁");
    photoCard(s, xs[1], w, "hc05.jpg", "HC-05", "藍牙轉 UART", "HC-05 藍牙模組");
    photoCard(s, xs[2], w, "de10.jpg", "DE10-Lite", "判斷起跳、跑遊戲", "DE10-Lite 開發板");
    photoCard(s, xs[3], w, "monitor_game.jpg", "VGA 螢幕", "640×480", "VGA 螢幕");
    const top = CARD_Y + 0.85, bot = CARD_Y + 1.55;
    let [a, b] = gap(xs[0], w, xs[1]);
    arrow(s, a, b, top, { color: GREEN, label: "剪影\n122 B／幀" });
    arrow(s, a, b, bot, { color: RED, dash: true, dir: -1, label: "回 1 B", below: true });
    [a, b] = gap(xs[1], w, xs[2]);
    arrow(s, a, b, top, { color: GREEN, label: "TXD→IO0\n115200" });
    arrow(s, a, b, bot, { color: RED, dash: true, dir: -1, label: "IO1→RXD", below: true });
    [a, b] = gap(xs[2], w, xs[3]);
    arrow(s, a, b, top, { color: GREEN, label: "VGA" });
    footer(s, "SW8 = 0　藍牙模式",
      "HC-05 接 Arduino 排針：IO0 = LINK_RX（PIN_AB5）、IO1 = LINK_TX（PIN_AB6），電源 JP7 的 5V、GND");
  }

  function camera(s) {
    const w = 2.9, xs = [0.6, 5.2, 9.8];
    photoCard(s, xs[0], w, "ov7670.jpg", "OV7670", "640×480 YUV", "OV7670 鏡頭模組");
    photoCard(s, xs[1], w, "de10.jpg", "DE10-Lite", "收像素 → 減背景 → 判斷起跳", "DE10-Lite 開發板");
    photoCard(s, xs[2], w, "monitor_game.jpg", "VGA 螢幕", "640×480", "VGA 螢幕");
    const top = CARD_Y + 0.85, bot = CARD_Y + 1.55;
    let [a, b] = gap(xs[0], w, xs[1]);
    arrow(s, a, b, top, { color: GREEN, label: "D7..D0、PCLK\nHREF、VSYNC" });
    arrow(s, a, b, bot, { color: RED, dash: true, dir: -1, label: "XCLK 25 MHz\nSIOC、SIOD 設定", below: true });
    [a, b] = gap(xs[1], w, xs[2]);
    arrow(s, a, b, top, { color: GREEN, label: "VGA" });
    footer(s, "SW8 = 1　鏡頭模式",
      "OV7670 接 GPIO JP1，全部 3.3 V：腳 29 = 3.3 V、腳 30 = GND，不要接腳 11 的 5 V");
  }

  return { bluetooth, camera, CREDIT };
}

module.exports = { makeWiring };
