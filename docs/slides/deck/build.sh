#!/bin/sh
# 產生 final_deck.pptx。NODE_PATH 要指到有 pptxgenjs 的 node_modules；
# APPLY_THEME（可省略）指到 pptx skill 的 scripts/apply_theme.js，把配色寫進佈景主題。
set -e
cd "$(dirname "$0")"
node build_deck.js
