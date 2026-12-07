#!/usr/bin/env bash
# LQD 终端界面：纯 bash 实现的交互式选择器。
#
# 只用 tput / ANSI 转义，不依赖 dialog、whiptail 或任何额外程序。

TUI_CURSOR=0
TUI_SELECTED=""
TUI_KEYS=()
TUI_MODE=install

_tui_init() {
  # 读取终端尺寸
  TUI_ROWS=$(tput lines 2>/dev/null || echo 24)
  TUI_COLS=$(tput cols 2>/dev/null || echo 80)
  [ "$TUI_ROWS" -lt 15 ] && TUI_ROWS=15
}

_tui_cleanup() {
  tput cnorm 2>/dev/null || true
  tput rmcup 2>/dev/null || printf '\033[?1049l'
  stty echo 2>/dev/null || true
}

# 读一个按键，输出键名
_tui_readkey() {
  local k
  if ! IFS= read -rsn1 k; then echo q; return; fi
  if [ "$k" = $'\033' ]; then
    local k2 k3
    IFS= read -rsn1 -t 0.01 k2
    IFS= read -rsn1 -t 0.01 k3
    case "$k2$k3" in
      '[A') echo up ;;
      '[B') echo down ;;
      *)    echo esc ;;
    esac
  elif [ -z "$k" ]; then
    echo enter
  elif [ "$k" = ' ' ]; then
    echo space
  else
    echo "$k"
  fi
}

# 构建条目列表（key|名称|类型|说明|已装）
_tui_load() {
  TUI_KEYS=()
  local key name kind desc bin installed
  while IFS='|' read -r key name kind desc _pkg bin _nn _manual; do
    [ -z "$key" ] && continue
    installed=0
    if [ "$TUI_MODE" = uninstall ]; then
      uninstall_target "$key" >/dev/null || continue
    else
      comp_installed "$key" && installed=1
    fi
    TUI_KEYS+=("$key|$name|$kind|$desc|$installed")
  done <<EOF
$LQD_COMPONENTS
EOF
}

_tui_is_selected() {
  local key=$1
  case " $TUI_SELECTED " in *" $key "*) return 0 ;; esac
  return 1
}

_tui_toggle() {
  local key=$1
  if _tui_is_selected "$key"; then
    TUI_SELECTED=$(printf '%s' " $TUI_SELECTED " | sed "s/ $key / /" | tr -s ' ' | sed 's/^ //;s/ $//')
  else
    TUI_SELECTED="$TUI_SELECTED $key"
    TUI_SELECTED=$(printf '%s' "$TUI_SELECTED" | tr -s ' ' | sed 's/^ //')
  fi
}

_tui_draw() {
  local i=0 line key name kind desc installed
  local out=""
  local kind_label last_kind=""
  local action=安装 switch=卸载
  if [ "$TUI_MODE" = uninstall ]; then action=卸载; switch=安装; fi
  # 给页头、页脚和分组标题预留空间。
  local visible=$((TUI_ROWS - 11)) first=0
  if [ "$TUI_CURSOR" -ge "$visible" ]; then first=$((TUI_CURSOR - visible + 1)); fi

  out+=$'\033[H'  # 回到左上
  out+="${C_BOLD} LQD · Linux Quick Deployment${C_RESET}"$'\033[K\n'
  out+="${C_DIM} ${LQD_OS_NAME} · ${LQD_ARCH} · ${LQD_PM}${C_RESET}"$'\033[K\n'
  out+=$'\033[K\n'
  out+="${C_DIM} 空格 选择 · a 全选 · Enter ${action} · u 切换${switch} · q 退出${C_RESET}"$'\033[K\n'
  out+=$'\033[K\n'

  if [ "${#TUI_KEYS[@]}" -eq 0 ]; then
    out+=" 当前没有可卸载的组件"$'\033[K\n'
  fi
  for line in "${TUI_KEYS[@]}"; do
    if [ "$i" -lt "$first" ]; then
      i=$((i + 1))
      continue
    fi
    if [ "$i" -ge $((first + visible)) ]; then break; fi
    IFS='|' read -r key name kind desc installed <<< "$line"

    if [ "$kind" != "$last_kind" ]; then
      last_kind=$kind
      case "$kind" in
        agent) kind_label="AI AGENT" ;;
        ide)   kind_label="编程 IDE" ;;
        store) kind_label="应用商店" ;;
        dev)   kind_label="开发环境" ;;
        tool)  kind_label="基础工具" ;;
        *)     kind_label=$kind ;;
      esac
      out+=" ${C_RED}${kind_label}${C_RESET}"$'\033[K\n'
    fi

    local cursor="  " check="[ ]" namecolor=""
    [ "$i" -eq "$TUI_CURSOR" ] && cursor="${C_RED}▸ ${C_RESET}"

    if [ "$installed" = "1" ]; then
      check="${C_DIM}[已装]${C_RESET}"
    elif _tui_is_selected "$key"; then
      check="${C_RED}[✓]${C_RESET}"
    fi

    local padded
    padded=$(printf '%-18s' "$key")
    if [ "$kind" = store ]; then desc=$name; fi

    if [ "$i" -eq "$TUI_CURSOR" ]; then
      out+="${cursor}${check} ${C_BOLD}${padded}${C_RESET}${C_DIM}${desc}${C_RESET}"$'\033[K\n'
    else
      out+="${cursor}${check} ${padded}${C_DIM}${desc}${C_RESET}"$'\033[K\n'
    fi
    i=$((i + 1))
  done

  out+=$'\033[K\n'
  local count
  count=$(printf '%s' "$TUI_SELECTED" | wc -w)
  if [ "$count" -gt 0 ]; then
    out+=" ${C_RED}已选 $count 项${C_RESET}"$'\033[K'
  else
    out+="${C_DIM} 未选择${C_RESET}"$'\033[K'
  fi

  printf '%s' "$out"
  tput ed 2>/dev/null || true
}

_tui_select() {
  _tui_load
  while true; do
    _tui_draw
    local k
    k=$(_tui_readkey)
    local n=${#TUI_KEYS[@]}
    case "$k" in
      up|k)   [ "$TUI_CURSOR" -gt 0 ] && TUI_CURSOR=$((TUI_CURSOR - 1)) ;;
      down|j) [ "$TUI_CURSOR" -lt $((n - 1)) ] && TUI_CURSOR=$((TUI_CURSOR + 1)) ;;
      space|x)
        [ "$n" -gt 0 ] || continue
        local line key installed
        line=${TUI_KEYS[$TUI_CURSOR]}
        IFS='|' read -r key _ _ _ installed <<< "$line"
        [ "$installed" = "1" ] || _tui_toggle "$key"
        ;;
      a)
        local line key installed
        local all=1
        for line in "${TUI_KEYS[@]}"; do
          IFS='|' read -r key _ _ _ installed <<< "$line"
          if [ "$installed" = "0" ] && ! _tui_is_selected "$key"; then all=0; break; fi
        done
        TUI_SELECTED=""
        if [ "$all" = "0" ]; then
          for line in "${TUI_KEYS[@]}"; do
            IFS='|' read -r key _ _ _ installed <<< "$line"
            [ "$installed" = "0" ] && TUI_SELECTED="$TUI_SELECTED $key"
          done
        fi
        ;;
      enter)
        local count
        count=$(printf '%s' "$TUI_SELECTED" | wc -w)
        [ "$count" -gt 0 ] && return 0
        ;;
      u)
        if [ "$TUI_MODE" = install ]; then TUI_MODE=uninstall; else TUI_MODE=install; fi
        TUI_CURSOR=0
        TUI_SELECTED=""
        _tui_load
        ;;
      q|esc)
        return 1
        ;;
    esac
  done
}

tui_run() {
  # 非交互环境（无 TTY）不能跑 TUI，给出提示而不是卡住
  if [ ! -t 0 ] || [ ! -t 1 ]; then
    err "当前环境不是交互终端，无法打开界面"
    printf '\n  请改用命令：\n'
    printf '    lqd install node opencode claude\n'
    printf '    lqd list\n\n'
    return 2
  fi

  _tui_init
  tput smcup 2>/dev/null || printf '\033[?1049h'
  tput civis 2>/dev/null || true
  trap _tui_cleanup EXIT INT TERM

  if _tui_select; then
    _tui_cleanup
    trap - EXIT INT TERM
    local -a keys
    read -r -a keys <<< "$TUI_SELECTED"
    if [ "$TUI_MODE" = uninstall ]; then
      cmd_uninstall "${keys[@]}"
      return $?
    fi
    printf '\n'
    info "开始安装：$TUI_SELECTED"
    printf '\n'
    install_many "${keys[@]}"
    local rc=$?
    printf '\n'
    if [ $rc -eq 0 ]; then
      ok "全部完成"
    else
      warn "部分组件未成功，请查看上面的输出"
    fi
    return $rc
  fi

  _tui_cleanup
  trap - EXIT INT TERM
  return 0
}
