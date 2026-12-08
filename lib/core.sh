#!/usr/bin/env bash
# LQD 核心库：输出、检测、包管理器抽象。
#
# 只依赖 bash 4+ 与常见基础命令（awk/sed/grep/curl/tar），
# 不需要 Go、Node、Python 或任何编译环境。

# ---------- 输出 ----------

if [ -t 1 ] && [ -z "${LQD_NO_COLOR:-}" ]; then
  C_RESET=$'\033[0m'; C_DIM=$'\033[2m'; C_BOLD=$'\033[1m'
  C_RED=$'\033[31m'; C_GREEN=$'\033[32m'; C_YELLOW=$'\033[33m'; C_CYAN=$'\033[36m'
else
  C_RESET=''; C_DIM=''; C_BOLD=''; C_RED=''; C_GREEN=''; C_YELLOW=''; C_CYAN=''
fi

# JSON 模式：每行输出一个 JSON 对象，供 GUI 解析
LQD_JSON="${LQD_JSON:-0}"

_json_escape() {
  local s=$1
  s=${s//\\/\\\\}
  s=${s//\"/\\\"}
  s=${s//$'\n'/\\n}
  s=${s//$'\t'/\\t}
  s=${s//$'\r'/}
  printf '%s' "$s"
}

# emit TYPE LEVEL MESSAGE [EXTRA_JSON]
emit() {
  local type=$1 level=$2 msg=$3 extra=${4:-}
  if [ "$LQD_JSON" = "1" ]; then
    printf '{"type":"%s","level":"%s","message":"%s"%s}\n' \
      "$type" "$level" "$(_json_escape "$msg")" "${extra:+,$extra}"
  else
    local prefix='  '
    case "$level" in
      error)   prefix="  ${C_RED}✗${C_RESET} " ;;
      warn)    prefix="  ${C_YELLOW}!${C_RESET} " ;;
      success) prefix="  ${C_GREEN}✓${C_RESET} " ;;
      step)    prefix="  ${C_CYAN}›${C_RESET} " ;;
    esac
    printf '%s%s\n' "$prefix" "$msg"
  fi
}

info()    { emit log info "$*"; }
ok()      { emit log success "$*"; }
warn()    { emit log warn "$*"; }
err()     { emit log error "$*"; }
step()    { emit step step "$*"; }

# 结构化结果
result() {
  local id=$1 json=$2
  if [ "$LQD_JSON" = "1" ]; then
    printf '{"type":"result","id":"%s","data":%s}\n' "$id" "$json"
  fi
}

die() {
  err "$*"
  exit 1
}

# ---------- 环境检测 ----------

LQD_OS_ID=""
LQD_OS_NAME=""
LQD_OS_VERSION=""
LQD_OS_CODENAME=""
LQD_OS_FAMILY=""
LQD_PM=""
LQD_ARCH=""
LQD_IS_ROOT=0
LQD_HAS_SUDO=0
LQD_HAS_SYSTEMD=0
LQD_LIBC=""

detect_system() {
  LQD_ARCH=$(uname -m)
  case "$LQD_ARCH" in
    x86_64|amd64)  LQD_ARCH=amd64 ;;
    aarch64|arm64) LQD_ARCH=arm64 ;;
  esac

  # 解析 /etc/os-release（优先），退回 /usr/lib/os-release
  local rel=""
  for f in /etc/os-release /usr/lib/os-release; do
    [ -r "$f" ] && { rel=$f; break; }
  done

  if [ -n "$rel" ]; then
    # shellcheck disable=SC1090
    . "$rel"
    LQD_OS_ID="${ID:-}"
    LQD_OS_NAME="${PRETTY_NAME:-${NAME:-}}"
    LQD_OS_VERSION="${VERSION_ID:-}"
    LQD_OS_CODENAME="${VERSION_CODENAME:-${UBUNTU_CODENAME:-}}"
    LQD_ID_LIKE="${ID_LIKE:-}"
  else
    LQD_OS_ID=""
    LQD_OS_NAME="未知发行版"
    LQD_ID_LIKE=""
  fi

  # 判定家族
  local probe=" $LQD_OS_ID $LQD_ID_LIKE "
  probe=$(printf '%s' "$probe" | tr '[:upper:]' '[:lower:]')
  case "$probe" in
    *" debian "*|*" ubuntu "*|*" linuxmint "*|*" pop "*|*" kali "*|*" deepin "*|*" uos "*|*" raspbian "*|*" elementary "*)
      LQD_OS_FAMILY=debian ;;
    *" rhel "*|*" centos "*|*" rocky "*|*" almalinux "*|*" fedora "*|*" openeuler "*|*" anolis "*|*" amzn "*|*" kylin "*)
      LQD_OS_FAMILY=rhel ;;
    *" arch "*|*" manjaro "*|*" endeavouros "*|*" artix "*)
      LQD_OS_FAMILY=arch ;;
    *" alpine "*)
      LQD_OS_FAMILY=alpine ;;
    *" opensuse "*|*" suse "*|*" sles "*)
      LQD_OS_FAMILY=suse ;;
    *)
      LQD_OS_FAMILY=unknown ;;
  esac

  # 包管理器
  case "$LQD_OS_FAMILY" in
    debian) LQD_PM=apt ;;
    rhel)   if command -v dnf >/dev/null 2>&1; then LQD_PM=dnf; else LQD_PM=yum; fi ;;
    arch)   LQD_PM=pacman ;;
    alpine) LQD_PM=apk ;;
    suse)   LQD_PM=zypper ;;
    *)
      # 家族未知时按可用命令兜底
      for pair in "apt-get:apt" "dnf:dnf" "yum:yum" "pacman:pacman" "apk:apk" "zypper:zypper"; do
        cmd=${pair%%:*}; pm=${pair##*:}
        if command -v "$cmd" >/dev/null 2>&1; then
          LQD_PM=$pm
          LQD_OS_FAMILY=unknown
          break
        fi
      done
      ;;
  esac

  [ "$(id -u)" -eq 0 ] && LQD_IS_ROOT=1
  command -v sudo >/dev/null 2>&1 && LQD_HAS_SUDO=1
  command -v systemctl >/dev/null 2>&1 && LQD_HAS_SYSTEMD=1
  if command -v ldd >/dev/null 2>&1; then
    LQD_LIBC=$(ldd --version 2>&1 | head -1)
    case "$LQD_LIBC" in *musl*) LQD_LIBC=musl ;; esac
  fi
}

# 输出系统信息 JSON
system_json() {
  local warnings=""
  if [ "$LQD_OS_FAMILY" = "unknown" ]; then
    warnings='"未识别发行版，换源与系统包安装可能不可用"'
  fi
  if [ -z "$LQD_PM" ]; then
    warnings="${warnings:+$warnings,}\"未找到可用的包管理器\""
  fi
  cat <<EOF
{"osRelease":"$(_json_escape "$LQD_OS_NAME")","id":"$LQD_OS_ID","versionId":"$LQD_OS_VERSION","codename":"$LQD_OS_CODENAME","family":"$LQD_OS_FAMILY","packageManager":"$LQD_PM","arch":"$LQD_ARCH","libc":"$(_json_escape "$LQD_LIBC")","isRoot":$([ "$LQD_IS_ROOT" = 1 ] && echo true || echo false),"sudo":$([ "$LQD_HAS_SUDO" = 1 ] && echo true || echo false),"hasSystemd":$([ "$LQD_HAS_SYSTEMD" = 1 ] && echo true || echo false),"warnings":[${warnings}]}
EOF
}

# 执行需要特权的命令
# 用法：priv apt-get install -y git
priv() {
  if [ "$LQD_IS_ROOT" = "1" ]; then
    "$@"
  elif [ "$LQD_HAS_SUDO" = "1" ]; then
    sudo "$@"
  else
    err "需要管理员权限，但当前用户既不是 root 也没有 sudo"
    return 1
  fi
}

# 包管理器统一封装
pm_update() {
  case "$LQD_PM" in
    apt)    priv apt-get -o APT::Update::Error-Mode=any update -qq ;;
    dnf)    priv dnf --refresh makecache -q ;;
    yum)    priv yum makecache -q ;;
    pacman) priv pacman -Syy --noconfirm ;;
    apk)    priv apk update -q ;;
    zypper) priv zypper --non-interactive refresh --force ;;
    *) return 1 ;;
  esac
}

pm_upgrade() {
  case "$LQD_PM" in
    apt)    priv env DEBIAN_FRONTEND=noninteractive apt-get upgrade -y ;;
    dnf)    priv dnf upgrade -y ;;
    yum)    priv yum update -y ;;
    pacman) priv pacman -Syyu --noconfirm ;;
    apk)    priv apk upgrade ;;
    zypper) priv zypper --non-interactive update ;;
    *) return 1 ;;
  esac
}

pm_install() {
  local package
  local -a names=()
  for package in "$@"; do names+=("${package##*/}"); done
  step "使用 ${LQD_PM:-包管理器} 安装 ${names[*]}"
  case "$LQD_PM" in
    apt)    priv env DEBIAN_FRONTEND=noninteractive apt-get install -y "$@" ;;
    dnf)    priv dnf install -y "$@" ;;
    yum)    priv yum install -y "$@" ;;
    pacman) priv pacman -S --noconfirm --needed "$@" ;;
    apk)    priv apk add "$@" ;;
    zypper) priv zypper --non-interactive install -y "$@" ;;
    *) return 1 ;;
  esac
}

# 是否已安装某命令
has() { command -v "$1" >/dev/null 2>&1; }
