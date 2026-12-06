// Verilog 程式碼上色：把節錄切成 pptxgenjs 的文字片段（每段帶自己的顏色）。
// 只認投影片上會出現的東西：關鍵字、數字、全大寫常數（狀態名）、註解。

const KEYWORDS = new Set([
  "always", "begin", "end", "if", "else", "case", "casez", "endcase", "default", "assign",
  "posedge", "negedge", "or", "and", "not", "reg", "wire", "localparam", "parameter",
  "module", "endmodule", "input", "output", "for", "integer",
]);

// 依序比對；第一個符合的規則決定顏色
const RULES = [
  { kind: "comment", re: /^\/\/.*/ },
  { kind: "number", re: /^\d*'[sS]?[bBoOdDhH][0-9a-fA-F_xXzZ?]+/ },
  { kind: "number", re: /^\d+(\.\d+)?/ },
  { kind: "word", re: /^[A-Za-z_][A-Za-z0-9_$]*/ },
  { kind: "space", re: /^\s+/ },
  { kind: "punct", re: /^(<=|==|!=|>=|&&|\|\||<<|>>|[^\sA-Za-z0-9_])/ },
];

function classify(kind, text) {
  if (kind !== "word") return kind;
  if (KEYWORDS.has(text)) return "keyword";
  if (/^[A-Z][A-Z0-9_]*$/.test(text) && text.length > 1) return "constant";
  return "ident";
}

function tokenizeLine(line) {
  const out = [];
  let rest = line;
  while (rest.length) {
    const rule = RULES.find((r) => r.re.test(rest));
    const text = rest.match(rule.re)[0];
    out.push({ kind: classify(rule.kind, text), text });
    rest = rest.slice(text.length);
  }
  return out;
}

// colors: { keyword, number, constant, comment, ident, punct } 的 hex；相鄰同色片段合併
function highlight(code, colors) {
  const runs = [];
  const lines = code.split("\n");
  lines.forEach((line, i) => {
    const toks = tokenizeLine(line);
    const merged = [];
    for (const t of toks) {
      const kind = t.kind === "space" ? "ident" : t.kind;
      const last = merged[merged.length - 1];
      if (last && last.kind === kind) last.text += t.text;
      else merged.push({ kind, text: t.text });
    }
    if (!merged.length) merged.push({ kind: "ident", text: " " });
    merged.forEach((m, j) => {
      const opts = { color: colors[m.kind] || colors.ident };
      if (m.kind === "keyword") opts.bold = true;
      if (m.kind === "comment") opts.italic = true;
      if (j === merged.length - 1 && i < lines.length - 1) opts.breakLine = true;
      runs.push({ text: m.text, options: opts });
    });
  });
  return runs;
}

module.exports = { highlight, tokenizeLine };
