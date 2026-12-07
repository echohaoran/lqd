#!/usr/bin/env bash
# 只移除已知安装位置中的组件，配置、工作区和共享依赖由上游或用户管理。

_system_uninstall_target() {
  local pkg=$1
  case "$LQD_PM" in
    apt) printf 'deb|%s\n' "$pkg" ;;
    dnf|yum|zypper) printf 'rpm|%s\n' "$pkg" ;;
    pacman|apk) printf '%s|%s\n' "$LQD_PM" "$pkg" ;;
    *) return 1 ;;
  esac
}

# 输出 安装方式|目标；同名程序出现在 PATH 中并不代表可以卸载。
uninstall_target() {
  local key=$1 bin pkg target version prefix="$HOME/.local"
  case "$key" in
    spark-store|qoder-cn)
      pkg=spark-store
      [ "$key" = qoder-cn ] && pkg=qoder-cn-ide
      _deb_version "$pkg" >/dev/null || return 1
      printf 'deb|%s\n' "$pkg"
      return 0
      ;;
    workbuddy)
      case "$LQD_PM" in
        apt) _deb_version workbuddy >/dev/null && printf 'deb|workbuddy\n' ;;
        dnf|yum|zypper) _rpm_version workbuddy >/dev/null && printf 'rpm|workbuddy\n' ;;
        *) return 1 ;;
      esac
      return
      ;;
    edge|chrome|chromium|firefox)
      _browser_installed "$key" >/dev/null || return 1
      pkg=$(_browser_package "$key")
      if [ "$pkg" = snap ]; then printf 'snap|%s\n' "$key"; return; fi
      _system_uninstall_target "$pkg"
      return
      ;;
    kitty|alacritty|tmux|zsh|fish|fzf|zoxide)
      _system_package_version "$key" >/dev/null || return 1
      _system_uninstall_target "$key"
      return
      ;;
    kiro|zed|zen)
      target=$(readlink "$prefix/bin/$key") || return 1
      version=${target#"../share/lqd/apps/$key-"}
      if [ "$key" = zen ]; then bin=zen; else bin="bin/$key"; fi
      version=${version%"/$bin"}
      [[ "$version" =~ ^[a-zA-Z0-9][a-zA-Z0-9._-]*$ ]] &&
        [ "$target" = "../share/lqd/apps/$key-$version/$bin" ] || return 1
      printf 'tree|%s\n' "$key-$version"
      return 0
      ;;
    orca|magpie|zcode|antigravity|komi-store|kimi-code|muse-cli|ghostty)
      bin=$(comp_field "$key" 6)
      if [ -f "$prefix/bin/$bin" ] && [ ! -L "$prefix/bin/$bin" ] &&
         { [ -f "$prefix/share/lqd/binaries/$key.sha256" ] || _binary_release_sha "$key" >/dev/null; }; then
        printf 'binary|%s\n' "$bin"
        return 0
      fi
      ;;
  esac

  pkg=$(comp_field "$key" 5)
  [ "$key" = kimi-code ] && pkg=@moonshot-ai/kimi-code
  [ -n "$pkg" ] || return 1
  case "${pkg#@}" in *@*) pkg=${pkg%@*} ;; esac
  [ -f "$prefix/lib/node_modules/$pkg/package.json" ] || return 1
  printf 'npm|%s\n' "$pkg"
}

uninstall_one() {
  local key=$1 name target method value receipt sha=""
  local prefix="$HOME/.local"
  name=$(comp_field "$key" 2)

  if ! target=$(uninstall_target "$key"); then
    if comp_installed "$key"; then
      err "$name 的安装位置无法由 LQD 卸载，请按原安装方式处理"
      return 1
    fi
    warn "$name 未安装，已跳过"
    return 0
  fi
  IFS='|' read -r method value <<< "$target"

  if [ "$method" = binary ]; then
    receipt="$prefix/share/lqd/binaries/$key.sha256"
    if [ -f "$receipt" ]; then
      read -r sha _ < "$receipt"
    else
      sha=$(_binary_release_sha "$key")
    fi
    if ! _verify_sha256 "$prefix/bin/$value" "$sha"; then
      err "$name 的文件与安装记录不符，已保留 $prefix/bin/$value"
      return 1
    fi
  fi

  if [ "${LQD_DRY_RUN:-0}" = 1 ]; then
    info "（演练）将卸载 $name（$value）"
    return 0
  fi

  step "卸载 $name"
  local rc=0
  case "$method" in
    binary)
      rm -f -- "$prefix/bin/$value" && rm -f -- "$receipt" || rc=$?
      ;;
    tree)
      rm -rf -- "$prefix/share/lqd/apps/$value" &&
        rm -f -- "$prefix/bin/$key" || rc=$?
      ;;
    npm)
      if ! has npm; then
        err "找不到 npm，请恢复 npm 后再卸载 $name"
        return 1
      fi
      npm uninstall --global --prefix "$prefix" --ignore-scripts "$value" >&2 || rc=$?
      ;;
    deb)
      # dpkg 在有反向依赖时拒绝卸载，保留配置文件。
      priv dpkg --remove "$value" >&2 || rc=$?
      ;;
    rpm)
      priv rpm -e "$value" >&2 || rc=$?
      ;;
    pacman) priv pacman -R --noconfirm "$value" >&2 || rc=$? ;;
    apk) priv apk del "$value" >&2 || rc=$? ;;
    snap) priv snap remove "$value" >&2 || rc=$? ;;
  esac
  if [ "$rc" -ne 0 ]; then
    err "$name 卸载失败"
    return 1
  fi
  ok "$name 已卸载"
}

uninstall_many() {
  local key answer rc=0
  if [ "${LQD_DRY_RUN:-0}" != 1 ] && [ "${LQD_YES:-0}" != 1 ]; then
    if [ ! -t 0 ] || [ "${LQD_JSON:-0}" = 1 ]; then
      err "非交互卸载需要 --yes 确认，也可先使用 --dry-run"
      return 2
    fi
    printf '  卸载 %s？保留用户配置和共享依赖。[y/N] ' "$*"
    read -r answer || answer=""
    case "$answer" in
      y|Y|yes|YES) ;;
      *) info "已取消卸载"; return 0 ;;
    esac
  fi
  for key in "$@"; do
    uninstall_one "$key" || rc=1
  done
  return "$rc"
}
