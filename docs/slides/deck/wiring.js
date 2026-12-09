// 接線頁：使用者拍的實機照 + 原生圖形標註，之後可以直接在 PowerPoint 裡改。
// 照片 img/board_cam.jpg 由 make_photos.py 從 img/src/board_photo.jpg 裁出（已去 EXIF）。

const IMG = "docs/slides/deck/img/";

function makeWiring({ pres, HEX, C, fitImage }) {
  const RED = HEX.accent2;

  // 實機接線照 + 標註 + 控制說明。照片座標系是 board_cam.jpg 的像素（1584 x 1584）。
  const PH = 1584;
  const PX = (box, px) => box.x + px[0] * box.w / PH;
  const PY = (box, px) => box.y + px[1] * box.h / PH;

  function leader(s, x1, y1, x2, y2) {
    const flipV = (x2 - x1) * (y2 - y1) < 0;
    s.addShape(pres.shapes.LINE, { x: Math.min(x1, x2), y: Math.min(y1, y2), w: Math.abs(x2 - x1),
      h: Math.abs(y2 - y1), flipV, line: { color: RED, width: 2.25 } });
    s.addShape(pres.shapes.OVAL, { x: x2 - 0.07, y: y2 - 0.07, w: 0.14, h: 0.14,
      fill: { color: RED }, line: { color: "FFFFFF", width: 1 } });
  }

  function callout(s, x, y, w, name, desc, align) {
    s.addText([
      { text: name, options: { fontSize: 24, bold: true, color: C.accent1, breakLine: true } },
      { text: desc, options: { fontSize: 16, color: C.text1 } },
    ], { x, y, w, h: 0.95, align, valign: "middle", margin: 0, paraSpaceAfter: 2, isTextBox: true });
  }

  const CONTROLS = [
    ["KEY0", "開新的一局"], ["KEY1", "倒數 3 秒拍背景"], ["SW0", "角色 doggy／雪人"],
    ["SW1", "關剪影小視窗"], ["SW4..2", "起跳門檻"], ["SW5", "門檻再低 2 列"],
    ["SW6", "小視窗看鏡頭原圖"], ["SW7", "原圖改取奇數 byte"], ["SW8", "剪影：藍牙／鏡頭"],
    ["SW9", "KEY1 改當跳躍鍵"], ["HEX", "最高分"],
  ];

  function board(s) {
    const box = fitImage(s, IMG + "board_cam.jpg", 3.85, 1.35, 5.85, 5.85, { alt: "DE10-Lite 接 OV7670 和 HC-05" });
    const at = (px, py) => [PX(box, [px, py]), PY(box, [px, py])];
    const LX = 0.3, LW = 3.3, RX = 9.9, RW = 3.1;

    // 左上：鏡頭和排針
    callout(s, LX, 1.4, LW, "OV7670 鏡頭", "16 條杜邦線接 GPIO JP1", "right");
    let [tx, ty] = at(215, 330);
    leader(s, LX + LW + 0.05, 1.9, tx, ty);
    [tx, ty] = at(330, 940);
    callout(s, LX, 2.55, LW, "JP1 排針", "腳 1–10、13–18、29、30", "right");
    leader(s, LX + LW + 0.05, 3.05, tx, ty);

    // 左下：控制
    s.addShape(pres.shapes.ROUNDED_RECTANGLE, { x: LX, y: 3.5, w: LW + 0.1, h: 3.75, rectRadius: 0.12,
      fill: { color: "FFFFFF" }, line: { color: "D9D2C5", width: 1 } });
    const runs = [{ text: "控制", options: { fontSize: 20, bold: true, color: C.accent2, breakLine: true } }];
    CONTROLS.forEach(([k, v], i) => {
      runs.push({ text: k + "　", options: { fontSize: 15, bold: true, color: C.accent1 } });
      runs.push({ text: v, options: { fontSize: 15, color: C.text1, breakLine: i < CONTROLS.length - 1 } });
    });
    s.addText(runs, { x: LX + 0.2, y: 3.55, w: LW - 0.1, h: 3.65, align: "left", valign: "middle",
      margin: 0, paraSpaceAfter: 2, isTextBox: true });
    [tx, ty] = at(560, 1500);
    leader(s, LX + LW + 0.1, 6.2, tx, ty);

    // 右：VGA 和藍牙
    callout(s, RX, 3.55, RW, "VGA 螢幕", "640×480，遊戲畫面", "left");
    [tx, ty] = at(1100, 1090);
    leader(s, RX - 0.05, 4.05, tx, ty);
    callout(s, RX, 5.5, RW, "HC-05 藍牙", "連到網頁（webcam）", "left");
    [tx, ty] = at(1300, 1450);
    leader(s, RX - 0.05, 6.0, tx, ty);
    callout(s, RX, 1.9, RW, "IO0、IO1", "接 HC-05 的 TXD、RXD", "left");
    [tx, ty] = at(675, 985);
    leader(s, RX - 0.05, 2.4, tx, ty);
  }

  return { board };
}

module.exports = { makeWiring };
