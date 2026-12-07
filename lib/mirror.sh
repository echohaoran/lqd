#!/usr/bin/env bash
# 测速与换源使用同一份源配置计划。

LQD_BACKUP_DIR="${LQD_BACKUP_DIR:-/var/lib/lqd/mirror}"
LQD_MIRRORS='aliyun|阿里云|mirrors.aliyun.com
tuna|清华 TUNA|mirrors.tuna.tsinghua.edu.cn
ustc|中科大 USTC|mirrors.ustc.edu.cn
huawei|华为云|mirrors.huaweicloud.com
tencent|腾讯云|mirrors.cloud.tencent.com
nju|南京大学|mirrors.nju.edu.cn
official|官方源|'

mirror_targets=()
mirror_contents=()
mirror_urls=()
mirror_sources=()

# APT: 保留软件包范围、签名选项、第三方源和发行版代号。
_apt_mirror() {
  LQD_AWK_MIRRORS="$LQD_MIRRORS" awk -v host="$1" -v arch="$LQD_ARCH" -v mode="$2" '
    BEGIN {
      n = split(ENVIRON["LQD_AWK_MIRRORS"], rows, "\n")
      for (i = 1; i <= n; i++) {
        split(rows[i], fields, "|"); mirrors[fields[3]] = 1
      }
      RS = ""; FS = "\n"
    }
    function new_uri(uri, suite, parts, server, root, dest) {
      if (uri !~ /^https?:\/\//) return ""
      split(uri, parts, "/"); server = parts[3]; root = parts[4]
      if (parts[5] != "" || root == "") return ""
      if (server ~ /(^|\.)archive\.ubuntu\.com$/ || server == "security.ubuntu.com" || server == "ports.ubuntu.com" || mirrors[server]) {
        if (root == "ubuntu" || root == "ubuntu-ports") {
          if (arch == "arm64" || root == "ubuntu-ports") {
            root = "ubuntu-ports"; dest = "ports.ubuntu.com"
          } else { dest = suite ~ /-security$/ ? "security.ubuntu.com" : "archive.ubuntu.com" }
        }
      }
      if ((server == "deb.debian.org" || server == "security.debian.org" || server == "ftp.debian.org" || server ~ /^ftp\.[a-z]+\.debian\.org$/ || mirrors[server]) && (root == "debian" || root == "debian-security")) {
        dest = "deb.debian.org"
      }
      if (dest == "") return ""
      return "https://" (host == "" ? dest : host) "/" root "/"
    }
    function metadata(uri, suite) {
      if (uri != "" && suite ~ /^[A-Za-z0-9._-]+$/ && !seen[uri suite]++) print uri "dists/" suite "/InRelease"
    }
    {
      enabled = 1; suites = ""
      for (i = 1; i <= NF; i++) {
        if ($i ~ /^[Ee]nabled:[[:space:]]*[Nn][Oo][[:space:]]*$/) enabled = 0
        if ($i ~ /^[Ss]uites:[[:space:]]*/) { suites = $i; sub(/^[^:]+:[[:space:]]*/, "", suites) }
      }
      count = split(suites, suite_list, /[[:space:]]+/)
      if (NR > 1 && mode == "rewrite") print ""
      for (i = 1; i <= NF; i++) {
        line = $i
        if (enabled && line ~ /^[[:space:]]*deb(-src)?[[:space:]]+/) {
          if (match(line, /https?:\/\/[^[:space:]]+[[:space:]]+[A-Za-z0-9._-]+/)) {
            old = substr(line, RSTART, RLENGTH); split(old, words, /[[:space:]]+/)
            updated = new_uri(words[1], words[2]); start = RSTART
            if (mode == "probe") metadata(updated, words[2])
            else if (updated != "") line = substr(line, 1, start - 1) updated substr(line, start + length(words[1]))
          }
        }
        if (enabled && count && line ~ /^[Uu][Rr][Ii][Ss]:[[:space:]]*/) {
          split(line, words, /[[:space:]]+/); line = words[1]
          for (j = 2; j in words; j++) {
            updated = new_uri(words[j], suites)
            if (mode == "probe") for (k = 1; k <= count; k++) metadata(updated, suite_list[k])
            line = line " " (updated == "" ? words[j] : updated)
          }
        }
        if (mode == "rewrite") print line
      }
    }
  ' "$3"
}

mirror_plan() {
  local key=$1 host='' file urls url root version arch repo base family="${LQD_OS_FAMILY:-}"
  local apt_dir="${LQD_APT_DIR:-/etc/apt}"
  mirror_targets=(); mirror_contents=(); mirror_urls=(); mirror_sources=()
  while IFS='|' read -r id _ domain; do
    if [ "$id" = "$key" ]; then host=$domain; break; fi
  done <<< "$LQD_MIRRORS"
  [ "$key" = official ] || [ -n "$host" ] || return 1

  case "$family" in
    debian)
      for file in "$apt_dir/sources.list" "$apt_dir"/sources.list.d/*.list "$apt_dir"/sources.list.d/*.sources; do
        [ -r "$file" ] || continue
        urls=$(_apt_mirror "$host" probe "$file") || return 1
        [ -n "$urls" ] || continue
        mirror_targets+=("$file")
        mirror_contents+=("$(_apt_mirror "$host" rewrite "$file")")
        while IFS= read -r url; do
          case " ${mirror_urls[*]} " in *" $url "*) continue ;; esac
          mirror_urls+=("$url")
        done <<< "$urls"
      done
      ;;
    arch)
      case "$LQD_OS_ID" in
        arch|endeavouros) ;;
        *) return 1 ;;
      esac
      [ "$LQD_ARCH" = amd64 ] || return 1
      root="https://${host:-geo.mirror.pkgbuild.com}/archlinux"
      [ -n "$host" ] || root=https://geo.mirror.pkgbuild.com
      mirror_targets+=("/etc/pacman.d/mirrorlist")
      mirror_contents+=("Server = $root/\$repo/os/\$arch")
      mirror_urls+=("$root/core/os/x86_64/core.db")
      ;;
    alpine)
      version=$(printf '%s' "$LQD_OS_VERSION" | awk -F. 'NF >= 2 && $1 ~ /^[0-9]+$/ && $2 ~ /^[0-9]+$/ {print "v" $1 "." $2}')
      [ -n "$version" ] || return 1
      case "$LQD_ARCH" in amd64) arch=x86_64 ;; arm64) arch=aarch64 ;; *) return 1 ;; esac
      root="https://${host:-dl-cdn.alpinelinux.org}/alpine/$version"
      mirror_targets+=("/etc/apk/repositories")
      mirror_contents+=("$root/main"$'\n'"$root/community")
      mirror_urls+=("$root/main/$arch/APKINDEX.tar.gz" "$root/community/$arch/APKINDEX.tar.gz")
      ;;
    rhel)
      [ -n "$host" ] || return 1
      case "$LQD_ARCH" in amd64) arch=x86_64 ;; arm64) arch=aarch64 ;; *) return 1 ;; esac
      version="${LQD_OS_VERSION%%.*}"
      [ -n "$version" ] || return 1
      case "$LQD_OS_ID" in
        rocky|almalinux) root="$LQD_OS_ID/$version" ;;
        centos) [ "$version" -ge 9 ] || return 1; root="centos-stream/$version-stream" ;;
        fedora) root="fedora/linux/releases/$version" ;;
        *) return 1 ;;
      esac
      local content=''
      local repos=(BaseOS AppStream)
      [ "$LQD_OS_ID" != fedora ] || repos=(Everything)
      for repo in "${repos[@]}"; do
        base="https://$host/$root/$repo/$arch/os"
        mirror_urls+=("$base/repodata/repomd.xml")
        content+="[lqd-$repo]"$'\n'"name=LQD $repo"$'\n'"baseurl=$base/"$'\n'"enabled=1"$'\n'"gpgcheck=1"$'\n'"skip_if_unavailable=0"$'\n\n'
      done
      mirror_targets+=("/etc/yum.repos.d/lqd-mirror.repo")
      mirror_contents+=("$content")
      ;;
    suse)
      [ -n "$host" ] && [ "$LQD_OS_ID" = opensuse-leap ] && [ "$LQD_ARCH" = amd64 ] || return 1
      root="https://$host/distribution/leap/$LQD_OS_VERSION/repo/oss"
      mirror_urls+=("$root/repodata/repomd.xml")
      mirror_targets+=("/etc/zypp/repos.d/lqd-mirror.repo")
      mirror_contents+=("[lqd-mirror]"$'\n'"name=LQD mirror"$'\n'"enabled=1"$'\n'"autorefresh=1"$'\n'"baseurl=$root/"$'\n'"type=rpm-md")
      ;;
  esac
  [ "${#mirror_urls[@]}" -gt 0 ]
}

# 每个源的所有元数据均可达才参与比较，分数取响应最慢的端点。
mirror_latency() {
  local url seconds ms worst=0
  for url in "$@"; do
    seconds=$(LC_ALL=C curl -fsSLI -o /dev/null --proto '=https' --proto-redir '=https' \
      --connect-timeout 3 --max-time 5 -w '%{time_total}' "$url" 2>/dev/null) || return 1
    ms=$(LC_ALL=C awk -v t="$seconds" 'BEGIN {if (t !~ /^[0-9]+([.][0-9]+)?$/) exit 1; printf "%d", t * 1000 + 0.5}') || return 1
    if [ "$ms" -gt "$worst" ]; then worst=$ms; fi
  done
  printf '%s' "$worst"
}

mirror_probe() {
  local selected=${1:-} key name host ms lowest=999999 best_ms=null found=0 json='' comma=''
  LQD_MIRROR_BEST=''
  step "测速当前发行版的仓库元数据"
  while IFS='|' read -r key name host; do
    [ -z "$selected" ] || [ "$key" = "$selected" ] || continue
    found=1
    if ! mirror_plan "$key"; then
      ms=null
      info "$name：没有适配的仓库"
    elif ms=$(mirror_latency "${mirror_urls[@]}"); then
      info "$name：${ms}ms"
      if { [ "$key" != official ] || [ "$selected" = official ]; } && [ "$ms" -lt "$lowest" ]; then
        LQD_MIRROR_BEST=$key; lowest=$ms; best_ms=$ms
      fi
    else
      ms=null
      info "$name：仓库不可达"
    fi
    json+="$comma{\"key\":\"$key\",\"latencyMs\":$ms}"
    comma=,
  done <<< "$LQD_MIRRORS"
  result mirror-probe "{\"mirrors\":[$json],\"best\":\"$LQD_MIRROR_BEST\",\"latencyMs\":$best_ms}"
  if [ "$found" = 0 ]; then err "未知镜像站：$selected"; return 1; fi
  if [ -z "$LQD_MIRROR_BEST" ]; then err "没有可用的候选镜像"; return 1; fi
  ok "推荐镜像：$LQD_MIRROR_BEST (${best_ms}ms)"
}

mirror_apply() (
  local key=$1 i path backup_dir last_written=-1 baseline="$LQD_BACKUP_DIR/default"
  local lock="${LQD_MIRROR_LOCK:-/run/lock/lqd-mirror}"
  if [ "$key" = official ]; then
    _mirror_default_plan || { err "当前系统没有可恢复的默认源"; return 1; }
  else
    mirror_plan "$key" || { err "镜像 $key 未知，或当前源配置暂无适配方案"; return 1; }
  fi
  if [ "${LQD_DRY_RUN:-0}" = 1 ]; then
    for i in "${!mirror_targets[@]}"; do
      case "${mirror_sources[i]:-}" in
        -) info "将移除 ${mirror_targets[i]}" ;;
        *) info "将写入 ${mirror_targets[i]}" ;;
      esac
    done
    [ "$LQD_PM" = pacman ] || info "将刷新 $LQD_PM 软件包索引"
    info "将通过 $LQD_PM 升级已安装的软件包"
    return 0
  fi
  if [ "$key" != official ] && [ "${LQD_MIRROR_BEST:-}" != "$key" ]; then
    mirror_probe "$key" || return 1
  fi
  priv mkdir -p "$(dirname "$lock")" &&
    priv mkdir "$lock" || { err "无法获取换源锁：$lock"; return 1; }
  trap 'priv rmdir "$lock" >/dev/null' EXIT
  trap 'if [ "$last_written" -ge 0 ]; then _mirror_rollback "$backup_dir" "$last_written"; fi; exit 1' INT TERM
  if [ "$key" = official ]; then _mirror_default_plan || return 1; else mirror_plan "$key" || return 1; fi

  priv install -d -m 755 "$LQD_BACKUP_DIR" || { err "无法创建备份目录"; return 1; }
  backup_dir=$(priv mktemp -d "$LQD_BACKUP_DIR/mirror.XXXXXXXX") || return 1
  [ "$key" = official ] || priv install -d -m 755 "$baseline" || return 1
  for i in "${!mirror_targets[@]}"; do
    path=${mirror_targets[i]}
    priv mkdir "$backup_dir/$i" || return 1
    if [ -e "$path" ] || [ -L "$path" ]; then
      priv cp -a -- "$path" "$backup_dir/$i/source" || return 1
    fi
    printf '%s\n' "$path" | priv tee "$backup_dir/$i/path" >/dev/null || return 1
    if [ "$key" != official ]; then
      _mirror_save_default "$backup_dir/$i" "$path" || return 1
    fi
  done
  info "备份：$backup_dir"

  for i in "${!mirror_targets[@]}"; do
    path=${mirror_targets[i]}
    last_written=$i
    if ! _mirror_write "$path" "${mirror_sources[i]:-}" "${mirror_contents[i]:-}"; then
      err "写入 $path 失败"
      _mirror_rollback "$backup_dir" "$last_written"
      return 1
    fi
  done
  if [ "$LQD_PM" = pacman ]; then
    step "刷新软件包索引并升级"
    if ! pm_upgrade; then
      err "pacman 刷新或升级失败，请检查已安装的软件包状态"
      _mirror_rollback "$backup_dir" "$last_written"
      return 1
    fi
  else
    step "刷新软件包索引"
    if ! pm_update; then
      err "刷新软件包索引失败"
      _mirror_rollback "$backup_dir" "$last_written"
      return 1
    fi
  fi

  last_written=-1
  if [ "$key" = official ]; then
    if [ -d "$baseline" ]; then priv mv -T -- "$baseline" "$backup_dir/restored-default" || return 1; fi
    ok "已恢复默认源"
  else
    ok "镜像源已通过软件包索引验证：$key"
  fi
  if [ "$LQD_PM" != pacman ]; then
    step "升级已安装的软件包"
    if ! pm_upgrade; then
      err "软件包升级失败，已保留通过索引验证的源配置"
      return 1
    fi
  fi
  ok "软件包更新完成"
)

# 逐文件保存 LQD 第一次改动前的状态，也记录安装时不存在的配置文件。
_mirror_save_default() {
  local snapshot=$1 path=$2 hash record mode=remove
  hash=$(printf '%s' "$path" | sha256sum) || return 1
  record="$LQD_BACKUP_DIR/default/${hash%% *}"
  [ ! -d "$record" ] || return 0
  priv install -d -m 755 "$snapshot/default" || return 1
  if [ -e "$path" ] || [ -L "$path" ]; then
    mode=copy
    priv install -d -m 700 "$snapshot/default/data" &&
      priv cp -a -- "$snapshot/source" "$snapshot/default/data/source" || return 1
  fi
  # 让普通用户预览路径，实际源文件单独存为仅管理员可访问。
  printf '%s\n' "$path" "$mode" | priv tee "$snapshot/default/record" >/dev/null &&
    priv chmod 644 "$snapshot/default/record" &&
    priv mv -T -- "$snapshot/default" "$record"
}

_mirror_default_plan() {
  local record path mode
  mirror_targets=(); mirror_contents=(); mirror_urls=(); mirror_sources=()
  for record in "$LQD_BACKUP_DIR"/default/*/record; do
    [ -r "$record" ] || continue
    { IFS= read -r path && IFS= read -r mode; } < "$record" || return 1
    case "$mode" in
      copy)   mirror_sources+=("${record%/record}/data/source") ;;
      remove) mirror_sources+=("-") ;;
      *) return 1 ;;
    esac
    mirror_targets+=("$path")
  done
  [ "${#mirror_targets[@]}" -eq 0 ] || return 0

  # 兼容尚无记录的旧版换源。
  case "$LQD_OS_FAMILY" in
    rhel) mirror_targets=(/etc/yum.repos.d/lqd-mirror.repo); mirror_sources=("-") ;;
    suse) mirror_targets=(/etc/zypp/repos.d/lqd-mirror.repo); mirror_sources=("-") ;;
    *) mirror_plan official || return 1 ;;
  esac
}

# 在目标目录暂存并原子替换，避免中断时留下部分配置。
_mirror_write() (
  local path=$1 source=$2 content=$3 tmp mode=644
  if [ "$source" = - ]; then priv rm -f -- "$path"; return; fi
  tmp=$(priv mktemp -d "${path%/*}/.lqd.XXXXXXXX") || return 1
  trap 'priv rm -f -- "$tmp/source"; priv rmdir -- "$tmp"' EXIT
  if [ -n "$source" ]; then
    priv cp -a -- "$source" "$tmp/source" || return 1
  else
    if [ -f "$path" ]; then
      mode=$(priv stat -L -c '%a' "$path") || return 1
    fi
    printf '%s\n' "$content" | priv tee "$tmp/source" >/dev/null &&
      priv chmod "$mode" "$tmp/source" || return 1
  fi
  priv mv -fT -- "$tmp/source" "$path"
)

_mirror_rollback() {
  local backup_dir=$1 last=$2 i path failed=0
  for ((i = last; i >= 0; i--)); do
    path=${mirror_targets[i]}
    if priv test -e "$backup_dir/$i/source" || priv test -L "$backup_dir/$i/source"; then
      _mirror_write "$path" "$backup_dir/$i/source" "" || failed=1
    else
      _mirror_write "$path" - "" || failed=1
    fi
  done
  if [ "$failed" = 0 ]; then
    warn "已回滚源配置"
    pm_update || warn "原软件源索引刷新失败，请检查网络后重试"
  else
    err "回滚失败，请检查备份目录 $backup_dir"
  fi
}
