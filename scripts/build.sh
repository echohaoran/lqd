#!/usr/bin/env bash
# 把 lqd 与 lib/*.sh 合并成单文件，用于 curl | bash 分发。
#
# 输出：dist/lqd.sh（自包含，只依赖 bash 与 curl）

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT_DIR="$ROOT/dist"
OUT="$OUT_DIR/lqd.sh"
TMP_LIBS="$(mktemp)"
trap 'rm -f "$TMP_LIBS"' EXIT

mkdir -p "$OUT_DIR"

# 拼接库文件（顺序有依赖：core → mirror → install → tui）
for f in core mirror install tui; do
  {
    printf '\n# ===== lib/%s.sh =====\n' "$f"
    cat "$ROOT/lib/$f.sh"
    printf '\n'
  } >> "$TMP_LIBS"
done

# 逐行读主脚本，遇到占位行就插入库内容
: > "$OUT"
while IFS= read -r line || [ -n "$line" ]; do
  if [ "$line" = "#@@LIBS@@" ]; then
    printf '# ---------- 内联库（由 build.sh 生成） ----------\n'
    cat "$TMP_LIBS"
  else
    printf '%s\n' "$line"
  fi
done < "$ROOT/lqd" >> "$OUT"

chmod +x "$OUT"

# 语法检查
if bash -n "$OUT"; then
  echo "✓ 语法检查通过"
else
  echo "✗ 语法检查失败"
  exit 1
fi

size=$(wc -c < "$OUT")
lines=$(wc -l < "$OUT")
echo "✓ 已生成 ${OUT}（${lines} 行，${size} 字节）"
