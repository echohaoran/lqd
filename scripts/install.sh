#!/usr/bin/env bash
# LQD 安装脚本：curl -fsSL https://lqd.echohaoran.top/install.sh | bash
#
# 只做一件事：把 lqd 装到本机，然后交给你。
# 不换源、不改系统配置、不需要 root（默认装到 ~/.local/bin）。

set -euo pipefail

REPO="${LQD_REPO:-echohaoran/lqd}"
VERSION="${LQD_VERSION:-latest}"
BIN_DIR="${LQD_BIN_DIR:-$HOME/.local/bin}"

if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
  RED=$'\033[31m'; DIM=$'\033[2m'; BOLD=$'\033[1m'; GREEN=$'\033[32m'; OFF=$'\033[0m'
else
  RED=''; DIM=''; BOLD=''; GREEN=''; OFF=''
fi

say()  { printf '  %s\n' "$*"; }
ok()   { printf '  %s✓%s %s\n' "$GREEN" "$OFF" "$*"; }
warn() { printf '  %s!%s %s\n' "$RED" "$OFF" "$*"; }
die()  { printf '  %s✗%s %s\n' "$RED" "$OFF" "$*" >&2; exit 1; }

printf '\n%s  LQD · Linux Quick Deployment%s\n\n' "$BOLD" "$OFF"

# --- 系统检查 ---
case "$(uname -s)" in
  Linux) ;;
  *) die "LQD 只支持 Linux" ;;
esac

for c in curl; do
  command -v "$c" >/dev/null 2>&1 || die "缺少 $c，请先安装"
done

OS_NAME="未知发行版"
[ -r /etc/os-release ] && { . /etc/os-release; OS_NAME="${PRETTY_NAME:-${NAME:-未知发行版}}"; }
say "${DIM}系统：${OFF}${OS_NAME}"

# --- 下载地址 ---
if [ "$VERSION" = "latest" ]; then
  URL="https://github.com/${REPO}/releases/latest/download/lqd.sh"
else
  URL="https://github.com/${REPO}/releases/download/${VERSION}/lqd.sh"
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

say "${DIM}下载：${OFF}${URL}"
if ! curl -fsSL --connect-timeout 15 --retry 2 -o "$TMP/lqd.sh" "$URL"; then
  die "下载失败。可从 https://github.com/${REPO}/releases 手动下载 lqd.sh"
fi

# --- 校验 ---
if curl -fsSL --connect-timeout 10 -o "$TMP/lqd.sh.sha256" "${URL}.sha256" 2>/dev/null; then
  EXPECT="$(awk '{print $1}' "$TMP/lqd.sh.sha256")"
  ACTUAL="$(sha256sum "$TMP/lqd.sh" | awk '{print $1}')"
  [ "$EXPECT" = "$ACTUAL" ] || die "校验失败：文件与发布的校验和不一致"
  ok "校验通过"
else
  warn "未找到校验文件，跳过完整性校验"
fi

# --- 安装 ---
if [ "$(id -u)" -eq 0 ] && [ -w /usr/local/bin ]; then
  BIN_DIR=/usr/local/bin
fi
mkdir -p "$BIN_DIR"
install -m 755 "$TMP/lqd.sh" "$BIN_DIR/lqd"
ok "已安装到 ${BIN_DIR}/lqd"

# --- PATH ---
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
say "  lqd                                  打开交互界面"
say "  lqd install node opencode claude      安装组件"
say "  lqd mirror --auto                     自动换源"
printf '\n'
