#!/usr/bin/env bash
# LQD 安装脚本：curl -fsSL https://lqd.echohaoran.top/install.sh | bash
#
# 只做一件事：把 lqd 装到本机，然后交给你。
# 不换源、不改系统配置、不需要 root（可选装到系统目录）。
set -euo pipefail

REPO="${LQD_REPO:-echohaoran/lqd}"
VERSION="${LQD_VERSION:-latest}"
BIN_DIR="${LQD_BIN_DIR:-$HOME/.local/bin}"

# 颜色只在终端里用
if [ -t 1 ]; then
  RED=$'\033[31m'; DIM=$'\033[2m'; BOLD=$'\033[1m'; OFF=$'\033[0m'
else
  RED=''; DIM=''; BOLD=''; OFF=''
fi

say()  { printf '  %s\n' "$*"; }
ok()   { printf '  %s✓%s %s\n' "$DIM" "$OFF" "$*"; }
warn() { printf '  %s!%s %s\n' "$RED" "$OFF" "$*"; }
die()  { printf '  %s✗%s %s\n' "$RED" "$OFF" "$*" >&2; exit 1; }

printf '\n%sLQD · Linux Quick Deployment%s\n\n' "$BOLD" "$OFF"

# --- 架构检测 ---
case "$(uname -m)" in
  x86_64|amd64)  ARCH=amd64 ;;
  aarch64|arm64) ARCH=arm64 ;;
  *) die "不支持的架构：$(uname -m)" ;;
esac

# --- 系统检测 ---
OS_NAME="未知发行版"
if [ -r /etc/os-release ]; then
  # shellcheck disable=SC1091
  . /etc/os-release
  OS_NAME="${PRETTY_NAME:-${NAME:-未知发行版}}"
fi
say "${DIM}系统：${OFF}${OS_NAME}"
say "${DIM}架构：${OFF}${ARCH}"

# --- 依赖 ---
for c in curl tar; do
  command -v "$c" >/dev/null 2>&1 || die "缺少 $c，请先安装"
done

# --- 下载地址 ---
if [ "$VERSION" = "latest" ]; then
  URL="https://github.com/${REPO}/releases/latest/download/lqd-linux-${ARCH}"
else
  URL="https://github.com/${REPO}/releases/download/${VERSION}/lqd-linux-${ARCH}"
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

say "${DIM}下载：${OFF}${URL}"
if ! curl -fsSL --connect-timeout 15 --retry 2 -o "$TMP/lqd" "$URL"; then
  die "下载失败。请检查网络，或从 https://github.com/${REPO}/releases 手动下载"
fi

# --- 校验（若发布了 sha256 文件）---
if curl -fsSL --connect-timeout 10 -o "$TMP/lqd.sha256" "${URL}.sha256" 2>/dev/null; then
  EXPECT="$(awk '{print $1}' "$TMP/lqd.sha256")"
  ACTUAL="$(sha256sum "$TMP/lqd" | awk '{print $1}')"
  if [ "$EXPECT" != "$ACTUAL" ]; then
    die "校验失败：下载的文件与发布校验和不一致"
  fi
  ok "校验通过"
else
  warn "未找到校验文件，跳过完整性校验"
fi

chmod +x "$TMP/lqd"

# --- 安装位置 ---
if [ "$(id -u)" -eq 0 ] && [ -w /usr/local/bin ]; then
  BIN_DIR=/usr/local/bin
fi
mkdir -p "$BIN_DIR"
mv "$TMP/lqd" "$BIN_DIR/lqd"
ok "已安装到 ${BIN_DIR}/lqd"

# --- PATH 提示 ---
case ":$PATH:" in
  *":$BIN_DIR:"*) ;;
  *)
    warn "${BIN_DIR} 不在 PATH 中"
    say "请把下面这行加入 ~/.bashrc 或 ~/.zshrc："
    say "  export PATH=\"${BIN_DIR}:\$PATH\""
    ;;
esac

printf '\n'
"$BIN_DIR/lqd" version || true
printf '\n'
say "下一步："
say "  lqd              打开交互界面"
say "  lqd install node opencode claude    安装组件"
say "  lqd mirror --auto                   自动换源"
printf '\n'
