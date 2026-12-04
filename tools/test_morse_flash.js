// 測試 tools/morse_flash.html 裡的摩斯表與時間軸。執行：node tools/test_morse_flash.js
// 1. HTML 的摩斯表要和 rtl/morse/morse_encode.v 的二進位表、註解三方一致
// 2. 時間軸的片段長度符合 ITU 規則
// 3. 用理想門檻把時間軸解回文字，要和原文相同
const fs = require('fs');
const path = require('path');
const vm = require('vm');
const assert = require('assert');

const root = path.join(__dirname, '..');
const html = fs.readFileSync(path.join(__dirname, 'morse_flash.html'), 'utf8');
const script = html.match(/<script>([\s\S]*?)<\/script>/)[1];
const sandbox = { module: { exports: {} } };           // 沒有 document，只會載入函式
vm.runInNewContext(script, sandbox);
const { MORSE, buildTimeline } = sandbox.module.exports;

let tests = 0;
function check(cond, msg) { tests++; assert.ok(cond, msg); }

// ---- 1. 和 Verilog 編碼表對照 ----
const v = fs.readFileSync(path.join(root, 'rtl/morse/morse_encode.v'), 'utf8');
const re = /"([A-Z0-9])":\s*node\s*=\s*\d+'b([01]+);\s*\/\/\s*([.-]+)/g;
let m, found = 0;
while ((m = re.exec(v)) !== null) {
  const [, ch, bits, comment] = m;
  const fromJs = MORSE[ch];
  const nodeFromJs = '1' + Array.from(fromJs).map(s => (s === '-' ? '1' : '0')).join('');
  check(fromJs === comment, `${ch}: JS '${fromJs}' vs Verilog comment '${comment}'`);
  check(parseInt(bits, 2) === parseInt(nodeFromJs, 2), `${ch}: node bits ${bits} vs JS ${nodeFromJs}`);
  found++;
}
check(found === 36, `expected 36 entries in morse_encode.v, found ${found}`);
check(Object.keys(MORSE).length === 36, 'JS table has 36 entries');

// ---- 2. 時間軸結構（單位 100 ms，去掉開頭與結尾）----
const U = 100;
const units = tl => tl.map(s => ({ on: s.on, u: s.ms / U }));
const tl = buildTimeline('SOS', U, { lead: 0, tail: 0 });
const got = units(tl).map(s => (s.on ? '+' : '-') + s.u).join(' ');
const pre = Array(8).fill('+1 -1').join(' ').replace(/ -1$/, ' -6');       // 前導最後一個間隔合併成 6T
const S = '+1 -1 +1 -1 +1', O = '+3 -1 +3 -1 +3';
check(got === `${pre} ${S} -3 ${O} -3 ${S}`, 'SOS timeline: ' + got);

const two = units(buildTimeline('E T', U, { lead: 0, tail: 0, preamble: false })).map(s => (s.on ? '+' : '-') + s.u).join(' ');
check(two === '+1 -7 +3', 'word gap is 7T: ' + two);

// ---- 3. 邊界 ----
check(buildTimeline('', U, { lead: 0, tail: 0 }).length === 0, 'empty text -> nothing');
check(buildTimeline('!?#', U, { lead: 0, tail: 0 }).length === 0, 'unsupported chars ignored');
check(JSON.stringify(buildTimeline('  a   b ', U, { lead: 0, tail: 0, preamble: false }))
   === JSON.stringify(buildTimeline('A B', U, { lead: 0, tail: 0, preamble: false })), 'lowercase and extra spaces normalised');
check(buildTimeline('E', U).every(s => s.ms % 100 === 0), 'all durations are multiples of the unit');
check(buildTimeline('E', 200, { lead: 3000 })[0].on === false && buildTimeline('E', 200)[0].ms === 3000, 'starts dark for lead time');

// ---- 4. 用理想門檻解回來 ----
function decode(timeline, unit) {
  const rev = {};
  for (const k of Object.keys(MORSE)) rev[MORSE[k]] = k;
  let out = '', cur = '', pendingSpace = false;
  const flush = () => { if (cur) { out += (pendingSpace ? ' ' : '') + rev[cur]; cur = ''; pendingSpace = false; } };
  timeline.forEach(s => {
    const u = s.ms / unit;
    if (s.on) cur += u < 2 ? '.' : '-';
    else if (u >= 5) { flush(); pendingSpace = out.length > 0; }
    else if (u >= 2) flush();
  });
  flush();
  return out;
}
const msgs = ['HELLO', 'NCCU VERILOG', 'SOS', '0123456789', 'THE QUICK BROWN FOX 42'];
msgs.forEach(msg => {
  const t = buildTimeline(msg, 200, { preamble: false });
  check(decode(t, 200) === msg, `round trip: ${msg}`);
});
// 前導是 8 個點，解出來要超過 5 個符號（FPGA 把它當同步標記丟掉）
const pre8 = buildTimeline('E', 200, { lead: 0, tail: 0 });
check(pre8.slice(0, 15).filter(s => s.on).length === 8, 'preamble has 8 dits');

console.log(`PASS: ${tests} checks (morse_flash.html)`);
