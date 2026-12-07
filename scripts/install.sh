#!/usr/bin/env bash
# 从当前检出目录或调用者指定的发布目录安装 LQD。
#
# 把 lqd 装到本机，从终端管道运行时直接打开交互界面。
# 不换源、不改系统配置、不需要 root（默认装到 ~/.local/bin）。

set -euo pipefail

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

OS_NAME="未知发行版"
[ -r /etc/os-release ] && { . /etc/os-release; OS_NAME="${PRETTY_NAME:-${NAME:-未知发行版}}"; }
say "${DIM}系统：${OFF}${OS_NAME}"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

ROOT=""
if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "${BASH_SOURCE[0]}" ]; then
  ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fi

if [ -n "${LQD_INSTALL_FILE:-}" ]; then
  cp "$LQD_INSTALL_FILE" "$TMP/lqd.sh"
elif [ -n "${LQD_DOWNLOAD_BASE_URL:-}" ]; then
  URL="${LQD_DOWNLOAD_BASE_URL%/}/lqd.sh"
  case "$URL" in https://*) ;; *) die "LQD_DOWNLOAD_BASE_URL 必须使用 HTTPS" ;; esac
  say "${DIM}下载：${OFF}${URL}"
  curl -fsSL --proto '=https' --proto-redir '=https' --connect-timeout 10 --max-time 60 \
    -o "$TMP/lqd.sh" "$URL" || die "下载 LQD 失败"
  curl -fsSL --proto '=https' --proto-redir '=https' --connect-timeout 10 --max-time 60 \
    -o "$TMP/lqd.sh.sha256" "$URL.sha256" || die "下载校验文件失败"
  EXPECT="$(awk '{print $1}' "$TMP/lqd.sh.sha256")"
  ACTUAL="$(sha256sum "$TMP/lqd.sh" | awk '{print $1}')"
  [ "$EXPECT" = "$ACTUAL" ] || die "校验失败：文件与发布的校验和不一致"
  ok "校验通过"
elif [ -n "$ROOT" ] && [ -x "$ROOT/scripts/build.sh" ] && [ -f "$ROOT/lqd" ]; then
  "$ROOT/scripts/build.sh"
  cp "$ROOT/dist/lqd.sh" "$TMP/lqd.sh"
else
  die "请在 LQD 仓库中运行脚本，或设置 LQD_DOWNLOAD_BASE_URL / LQD_INSTALL_FILE"
fi

# --- 安装 ---
bash -n "$TMP/lqd.sh" || die "LQD 脚本语法校验失败"
if [ -z "${LQD_BIN_DIR:-}" ] && [ "$(id -u)" -eq 0 ] && [ -w /usr/local/bin ]; then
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

# Bash 从管道读取安装脚本，LQD 的输入需要重新接到控制终端。
if [ -z "${BASH_SOURCE[0]:-}" ] && [ -t 1 ] && { exec 3<>/dev/tty; } 2>/dev/null; then
  rm -rf "$TMP"
  trap - EXIT
  exec "$BIN_DIR/lqd" <&3 >&3 3>&-
fi

printf '\n'
"$BIN_DIR/lqd" version || true
printf '\n'
say "下一步："
say "  lqd                                  打开交互界面"
say "  lqd install-lqd                      自动安装 LQD 桌面版"
say "  lqd install node opencode claude      安装组件"
say "  lqd uninstall <组件>                  卸载组件"
say "  lqd install orca                      安装 Orca 桌面版"
say "  lqd install magpie                    安装 Magpie CLI"
say "  lqd install komi-store               Komi应用商店-Github开源应用推荐"
say "  lqd install spark-store              星火应用商店-常见国内应用推荐"
say "  lqd mirror --test                     测试镜像延迟"
say "  lqd mirror --auto                     自动换源"
say "  lqd mirror --restore                  恢复默认源"
printf '\n'
