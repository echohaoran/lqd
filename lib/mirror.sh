#!/usr/bin/env bash
# LQD 换源模块：按发行版切换包管理器镜像。
#
# 原则：
#  1. 只改包管理器自己的配置文件。
#  2. 写入前备份，验证失败自动回滚。
#  3. 默认不启用，用户显式选择。

LQD_BACKUP_DIR="${LQD_BACKUP_DIR:-$HOME/.local/share/lqd/backups}"

# 镜像站列表：key|名称|域名
LQD_MIRRORS='
aliyun|阿里云|mirrors.aliyun.com
tuna|清华 TUNA|mirrors.tuna.tsinghua.edu.cn
ustc|中科大 USTC|mirrors.ustc.edu.cn
huawei|华为云|mirrors.huaweicloud.com
tencent|腾讯云|mirrors.cloud.tencent.com
nju|南京大学|mirrors.nju.edu.cn
official|官方源|
'

mirror_host() {
  local key=$1
  printf '%s\n' "$LQD_MIRRORS" | while IFS='|' read -r k _ h; do
    [ "$k" = "$key" ] && { printf '%s' "$h"; return 0; }
  done
}

mirror_name() {
  local key=$1
  printf '%s\n' "$LQD_MIRRORS" | while IFS='|' read -r k n _; do
    [ "$k" = "$key" ] && { printf '%s' "$n"; return 0; }
  done
}

mirror_exists() {
  local key=$1
  printf '%s\n' "$LQD_MIRRORS" | awk -F'|' -v k="$key" '$1==k{f=1} END{exit !f}'
}

# 测速：返回毫秒数，不可达返回空
mirror_latency() {
  local host=$1
  [ -z "$host" ] && { echo ""; return; }
  local t
  t=$(curl -sS -o /dev/null --max-time 5 -w '%{time_total}' "https://${host}/" 2>/dev/null) || { echo ""; return; }
  awk -v t="$t" 'BEGIN{printf "%d", t*1000}'
}

# 自动挑选最快镜像
mirror_auto() {
  step "测速挑选最快镜像站"
  local best_key="" best_ms=999999 k n h ms
  while IFS='|' read -r k n h; do
    [ -z "$k" ] && continue
    [ "$k" = "official" ] && continue
    ms=$(mirror_latency "$h")
    if [ -z "$ms" ]; then
      info "$n：不可达"
      continue
    fi
    info "$n：${ms}ms"
    if [ "$ms" -lt "$best_ms" ]; then
      best_ms=$ms
      best_key=$k
    fi
  done <<EOF
$LQD_MIRRORS
EOF

  if [ -z "$best_key" ]; then
    err "所有镜像站均不可达"
    return 1
  fi
  ok "最快镜像：$(mirror_name "$best_key")（${best_ms}ms）"
  printf '%s' "$best_key"
}

# 生成 apt sources 内容
_apt_sources() {
  local host=$1 proto=$2 suite=$3 ubuntu_like=$4
  if [ "$ubuntu_like" = "1" ]; then
    printf 'deb %s://%s/ubuntu/ %s main restricted universe multiverse\n' "$proto" "$host" "$suite"
    printf 'deb %s://%s/ubuntu/ %s-updates main restricted universe multiverse\n' "$proto" "$host" "$suite"
    printf 'deb %s://%s/ubuntu/ %s-backports main restricted universe multiverse\n' "$proto" "$host" "$suite"
    printf 'deb %s://%s/ubuntu/ %s-security main restricted universe multiverse\n' "$proto" "$host" "$suite"
  else
    printf 'deb %s://%s/debian/ %s main contrib non-free non-free-firmware\n' "$proto" "$host" "$suite"
    printf 'deb %s://%s/debian/ %s-updates main contrib non-free non-free-firmware\n' "$proto" "$host" "$suite"
    printf 'deb %s://%s/debian-security/ %s-security main contrib non-free non-free-firmware\n' "$proto" "$host" "$suite"
  fi
}

# 应用换源。返回 0 成功。
mirror_apply() {
  local key=$1
  mirror_exists "$key" || { err "未知镜像站：$key"; return 1; }

  local host
  host=$(mirror_host "$key")
  local proto=https

  # official 用发行版默认地址
  if [ "$key" = "official" ]; then
    case "$LQD_OS_FAMILY" in
      debian)
        case " $LQD_OS_ID " in
          *" ubuntu "*|*" linuxmint "*|*" pop "*) host=archive.ubuntu.com ;;
          *) host=deb.debian.org ;;
        esac ;;
      *) host="" ;;
    esac
  fi

  local name
  name=$(mirror_name "$key")

  local -a targets=()
  local -a contents=()

  case "$LQD_OS_FAMILY" in
    debian)
      local ubuntu_like=0 suite="$LQD_OS_CODENAME"
      case " $LQD_OS_ID $LQD_ID_LIKE " in
        *" ubuntu "*|*" linuxmint "*|*" pop "*|*" elementary "*|*" zorin "*|*" neon "*) ubuntu_like=1 ;;
      esac
      [ -z "$suite" ] && { [ "$ubuntu_like" = 1 ] && suite=noble || suite=bookworm; }

      targets+=("/etc/apt/sources.list")
      contents+=("$(_apt_sources "$host" "$proto" "$suite" "$ubuntu_like")")
      ;;

    rhel)
      local ver="${LQD_OS_VERSION:-9}"
      local content=""
      for repo in BaseOS AppStream extras; do
        content+="[$(printf '%s' "$repo" | tr '[:upper:]' '[:lower:]')]
name=$repo
baseurl=${proto}://${host}/${LQD_OS_ID}/${ver}/os/\$basearch/
enabled=1
gpgcheck=1

"
      done
      targets+=("/etc/yum.repos.d/lqd-mirror.repo")
      contents+=("$content")
      ;;

    arch)
      targets+=("/etc/pacman.d/mirrorlist")
      contents+=("Server = ${proto}://${host}/archlinux/\$repo/os/\$arch
")
      ;;

    alpine)
      targets+=("/etc/apk/repositories")
      contents+=("${proto}://${host}/alpine/v3.20/main
${proto}://${host}/alpine/v3.20/community
")
      ;;

    suse)
      targets+=("/etc/zypp/repos.d/lqd-mirror.repo")
      contents+=("[lqd-mirror]
name=lqd mirror
enabled=1
autorefresh=1
baseurl=${proto}://${host}/distribution/leap/\$releasever/repo/oss/
type=rpm-md
")
      ;;

    *)
      err "无法识别发行版，未做任何修改"
      return 1 ;;
  esac

  # dry-run 只显示
  if [ "${LQD_DRY_RUN:-0}" = "1" ]; then
    info "镜像站：$name（${host:-发行版默认}）"
    local i=0
    while [ $i -lt ${#targets[@]} ]; do
      info "将写入 ${targets[$i]}"
      i=$((i + 1))
    done
    info "（演练）未做任何修改"
    return 0
  fi

  # 备份
  step "备份现有源配置"
  mkdir -p "$LQD_BACKUP_DIR" || { err "无法创建备份目录"; return 1; }
  local stamp
  stamp=$(date +%Y%m%d-%H%M%S)
  local -a backups=()
  local i=0
  while [ $i -lt ${#targets[@]} ]; do
    local t=${targets[$i]}
    if [ -r "$t" ]; then
      local b="$LQD_BACKUP_DIR/${stamp}-$(printf '%s' "$t" | tr '/' '_')"
      if cp -p "$t" "$b" 2>/dev/null || priv cp -p "$t" "$b"; then
        backups+=("$t:$b")
      else
        err "备份 $t 失败"
        return 1
      fi
    fi
    i=$((i + 1))
  done
  ok "已备份 ${#backups[@]} 个文件"

  # 写入
  step "写入 $name 源"
  i=0
  while [ $i -lt ${#targets[@]} ]; do
    local t=${targets[$i]} c=${contents[$i]}
    local dir
    dir=$(dirname "$t")
    if [ ! -d "$dir" ]; then
      priv mkdir -p "$dir" || { err "创建 $dir 失败"; _restore "${backups[@]}"; return 1; }
    fi
    if printf '%s' "$c" > "$t" 2>/dev/null || printf '%s' "$c" | priv tee "$t" >/dev/null; then
      :
    else
      err "写入 $t 失败"
      _restore "${backups[@]}"
      return 1
    fi
    i=$((i + 1))
  done
  ok "已写入"

  # 验证
  step "验证新源可用"
  if ! pm_update; then
    err "新源验证失败，正在回滚"
    _restore "${backups[@]}"
    warn "已回滚到原配置"
    return 1
  fi
  ok "新源可用"
  ok "换源完成：$name"
  return 0
}

_restore() {
  local entry path bak
  for entry in "$@"; do
    path=${entry%%:*}
    bak=${entry#*:}
    if [ -r "$bak" ]; then
      cp -p "$bak" "$path" 2>/dev/null || priv cp -p "$bak" "$path" || err "恢复 $path 失败"
    fi
  done
}
