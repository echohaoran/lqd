#!/usr/bin/env bash
# RIME 前端推荐、软件包安装和用户词库部署。

_rime_recommend() {
  local module desktop="${XDG_CURRENT_DESKTOP:-}:${XDG_SESSION_DESKTOP:-}:${DESKTOP_SESSION:-}"
  case "${XMODIFIERS:-}" in
    *'@im=fcitx'*) printf 'fcitx5\n'; return ;;
    *'@im=ibus'*) printf 'ibus\n'; return ;;
  esac
  for module in "${GTK_IM_MODULE:-}" "${QT_IM_MODULE:-}"; do
    case "$module" in
      fcitx|fcitx5) printf 'fcitx5\n'; return ;;
      ibus) printf 'ibus\n'; return ;;
    esac
  done
  desktop=$(printf '%s' "$desktop" | tr '[:upper:]' '[:lower:]')
  case "$desktop" in
    *gnome*|*unity*|*cinnamon*|*budgie*) printf 'ibus\n' ;;
    *) printf 'fcitx5\n' ;;
  esac
}

_rime_label() {
  case "$1" in
    fcitx5) printf 'Fcitx 5' ;;
    ibus) printf 'IBus' ;;
    *) err "输入法框架请选择 fcitx5 或 ibus" >&2; return 2 ;;
  esac
}

_rime_data_dir() {
  case "$1" in
    fcitx5) printf '%s/fcitx5/rime\n' "${XDG_DATA_HOME:-$HOME/.local/share}" ;;
    ibus) printf '%s/ibus/rime\n' "${XDG_CONFIG_HOME:-$HOME/.config}" ;;
  esac
}

_rime_engine_installed() {
  case "$1" in
    fcitx5) has fcitx5 && [ -f /usr/share/fcitx5/inputmethod/rime.conf ] ;;
    ibus) has ibus && [ -f /usr/share/ibus/component/rime.xml ] ;;
  esac
}

_rime_installed() {
  local frontend dir
  for frontend in fcitx5 ibus; do
    dir=$(_rime_data_dir "$frontend")
    if [ -s "$dir/.lqd-rime-ice" ] && [ -s "$dir/rime_ice.schema.yaml" ] &&
       [ -s "$dir/rime_ice.dict.yaml" ] && _rime_engine_installed "$frontend"; then
      return 0
    fi
  done
  return 1
}

_rime_install_packages() {
  local frontend=$1 version
  local -a packages=("$frontend" "$frontend-rime")
  case "$LQD_PM" in
    apt)
      version=$(LC_ALL=C apt-cache policy librime1t64 librime1 2>/dev/null |
        awk '$1=="Candidate:" && $2!="(none)" && !found {print $2; found=1}')
      if [ -n "$version" ] && ! dpkg --compare-versions "$version" ge 1.8.5; then
        err "雾凇拼音需要 librime 1.8.5 或更新版本，当前 APT 候选版本为 $version"
        return 1
      fi
      packages+=(librime-plugin-lua)
      ;;
    dnf|yum|zypper) packages+=(librime-lua) ;;
    apk) packages+=(librime-plugin-lua) ;;
    pacman) ;; # Arch 的 librime 已内置 Lua 插件。
    *) err "当前包管理器暂无 RIME 安装适配"; return 1 ;;
  esac
  pm_install "${packages[@]}"
}

_rime_install_data() (
  local frontend=$1 directory tmp root base_config
  local revision=fbcc4a40e88062ec5924df7b302dc4c0e9f45359
  local sha=8c3284654196b6715a2658a74b048e45ba7186517c475c757a6b069eac6cdb98
  local url="https://github.com/iDvel/rime-ice/archive/$revision.tar.gz"
  local mirror="${LQD_GITHUB_MIRROR-https://gh-proxy.com}"
  local -a copy=(cp -n)
  if [[ "$(LC_ALL=C cp --help 2>/dev/null)" == *'--update[=UPDATE]'* ]]; then copy=(cp --update=none); fi
  if ! _rime_engine_installed "$frontend"; then err "请先安装所选的 RIME 引擎"; return 1; fi
  directory=$(_rime_data_dir "$frontend")
  tmp=$(mktemp -d) || return 1
  trap 'rm -rf -- "$tmp"' EXIT
  step "安装雾凇拼音到 $directory"
  _get_release "$tmp/rime-ice.tar.gz" rime "$revision" "$sha" \
    "${mirror:+${mirror%/}/$url}" "https://codeload.github.com/iDvel/rime-ice/tar.gz/$revision" || return 1
  step "解压雾凇拼音词库"
  tar -xzf "$tmp/rime-ice.tar.gz" -C "$tmp" || return 1

  root="$tmp/rime-ice-$revision"
  step "部署词库并检查输入法配置"
  mkdir -p "$directory" &&
    "${copy[@]}" -R -- "$root"/{cn_dicts,en_dicts,lua,opencc,*.schema.yaml,*.dict.yaml,symbols*.yaml,custom_phrase.txt} \
      "$directory/" || return 1
  if [ ! -e "$directory/default.custom.yaml" ] && [ ! -L "$directory/default.custom.yaml" ]; then
    base_config="$directory/default.yaml"
    if [ ! -e "$base_config" ] && [ -f "$directory/build/default.yaml" ]; then
      base_config="$directory/build/default.yaml"
    fi
    if [ ! -e "$base_config" ] && [ ! -L "$base_config" ] && [ ! -e "$directory/user.yaml" ]; then
      "${copy[@]}" -- "$root/default.yaml" "$directory/default.yaml" || return 1
    elif ! grep -Eq '^[[:space:]]*-[[:space:]]+schema:[[:space:]]+rime_ice([[:space:]]|$)' "$base_config" 2>/dev/null; then
      printf 'patch:\n  "schema_list/@next": {schema: rime_ice}\n' > "$tmp/default.custom.yaml" &&
        "${copy[@]}" -- "$tmp/default.custom.yaml" "$directory/default.custom.yaml" || return 1
    fi
  else
    info "已保留现有 default.custom.yaml。如方案列表没有雾凇拼音，请添加 rime_ice"
  fi
  printf '%s\n' "$revision" > "$tmp/revision" &&
    install -m 644 "$tmp/revision" "$directory/.lqd-rime-ice" || return 1
  case "$frontend" in
    fcitx5) info "在 Fcitx 5 设置中添加 Rime，打开 Rime 菜单选择重新部署" ;;
    ibus) info "在系统输入源或 IBus 设置中添加「中文 → Rime」，然后重新部署" ;;
  esac
  ok "雾凇拼音已安装，可在 Rime 方案菜单选择"
)

_rime_check_user() {
  if [ "$LQD_IS_ROOT" = 1 ] && [ -n "${SUDO_USER:-}" ] && [ "$SUDO_USER" != root ]; then
    err "请用桌面登录用户运行 LQD，LQD 会单独提权安装软件包"
    return 1
  fi
}

install_rime() {
  local frontend=${1:-$(_rime_recommend)} label answer
  label=$(_rime_label "$frontend") || return 2
  if [ "${LQD_DRY_RUN:-0}" = 1 ]; then
    info "（演练）推荐 ${label}，将安装 RIME 和雾凇拼音到 $(_rime_data_dir "$frontend")"
    return 0
  fi
  _rime_check_user || return 1
  if [ -z "${1:-}" ] && _rime_installed; then info "RIME 和雾凇拼音已安装"; return 0; fi
  if [ "${LQD_YES:-0}" != 1 ]; then
    if [ ! -t 0 ] || [ "${LQD_JSON:-0}" = 1 ]; then
      err "推荐 ${label}。非交互安装请通过 --yes 确认"
      return 2
    fi
    printf '  使用 %s 安装 RIME 和雾凇拼音？[y/N] ' "$label"
    read -r answer || answer=''
    case "$answer" in y|Y|yes|YES) ;; *) info "已取消 RIME 安装"; return 0 ;; esac
  fi
  _rime_install_packages "$frontend" && _rime_install_data "$frontend"
}

rime_command() {
  local action=${1:-} frontend=${2:-$(_rime_recommend)} label
  label=$(_rime_label "$frontend") || return 2
  if [ "$#" -gt 2 ]; then err "用法：lqd rime install [fcitx5|ibus]"; return 2; fi
  case "$action" in
    plan)
      if [ "${LQD_JSON:-0}" = 1 ]; then result rime-plan "{\"frontend\":\"$frontend\",\"label\":\"$label\"}"
      else info "推荐使用 $label 安装 RIME 和雾凇拼音"; fi
      ;;
    install) install_rime "${2:-}" ;;
    packages|data)
      if [ "$#" != 2 ] || [ "${LQD_YES:-0}" != 1 ]; then
        err "请指定输入法框架并通过 --yes 确认"
        return 2
      fi
      if [ "${LQD_DRY_RUN:-0}" = 1 ]; then info "（演练）将为 $label 执行安装阶段 $action"; return 0; fi
      if [ "$action" = packages ]; then _rime_install_packages "$frontend"
      else _rime_check_user && _rime_install_data "$frontend"; fi
      ;;
    *) err "用法：lqd rime install [fcitx5|ibus]"; return 2 ;;
  esac
}
