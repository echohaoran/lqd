#!/usr/bin/env bash
# 单窗口终端工作区，使用备用屏幕和 xterm SGR 鼠标事件。

TUI_TABS=(安装 卸载 换源 检测 体检 清单 帮助 LQD 系统配置)
TUI_MODES=(install uninstall mirror detect doctor list help desktop system)
TUI_TAB=0
TUI_CURSOR=0
TUI_FIRST=0
TUI_ROWS=()
# 分类标题占屏幕行，光标和勾选仍然按组件索引计算。
TUI_ITEM_LINES=()
TUI_LINE_ITEMS=()
TUI_LINE_GROUPS=()
TUI_TAB_ENDS=()
TUI_REDRAW=1

_tui_open() {
  TUI_STTY=$(stty -g) || return 1
  trap _tui_close EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  trap 'TUI_REDRAW=1' WINCH
  stty -echo -icanon min 1 time 0 || return 1
  printf '\033[?1049h\033[?25l\033[?7l\033[?1000h\033[?1006h'
  TUI_REDRAW=1
}

_tui_close() {
  printf '\033[?2026l\033[?1006l\033[?1000l\033[?7h\033[?25h\033[?1049l'
  stty "$TUI_STTY" 2>/dev/null || true
  TUI_STTY=''
  trap - EXIT INT TERM WINCH
}

_tui_read() {
  local key tail='' char
  TUI_EVENT=''
  if IFS= read -rsn1 -t 1 key; then
    case "$key" in
      '') TUI_EVENT=enter ;;
      ' ') TUI_EVENT=space ;;
      $'\t') TUI_EVENT=tab ;;
      $'\033')
        while [ "${#tail}" -lt 24 ] && IFS= read -rsn1 -t 0.05 char; do
          tail+=$char
          if [ "${#tail}" -gt 1 ] && [[ "$char" =~ [a-zA-Z~] ]]; then break; fi
        done
        case "$tail" in
          '[A'|'OA') TUI_EVENT=up ;;
          '[B'|'OB') TUI_EVENT=down ;;
          '[C'|'OC') TUI_EVENT=right ;;
          '[D'|'OD') TUI_EVENT=left ;;
          '[H'|'OH'|'[1~'|'[7~') TUI_EVENT=home ;;
          '[F'|'OF'|'[4~'|'[8~') TUI_EVENT=end ;;
          '[5~') TUI_EVENT=pageup ;;
          '[6~') TUI_EVENT=pagedown ;;
          '[Z') TUI_EVENT=backtab ;;
          '') TUI_EVENT=esc ;;
          '[<'*)
            if [[ "$tail" =~ ^\[\<([0-9]{1,3})\;([1-9][0-9]{0,4})\;([1-9][0-9]{0,4})M$ ]]; then
              TUI_MOUSE_X=${BASH_REMATCH[2]} TUI_MOUSE_Y=${BASH_REMATCH[3]}
              case "${BASH_REMATCH[1]}" in
                0) TUI_EVENT=click ;;
                64) TUI_EVENT=wheelup ;;
                65) TUI_EVENT=wheeldown ;;
              esac
            fi
            ;;
        esac
        ;;
      *) TUI_EVENT=$key ;;
    esac
  elif [ "$?" -le 128 ]; then
    TUI_EVENT=q
  fi
}

_tui_load() {
  local key name kind desc status last_kind='' line=0
  TUI_ROWS=()
  TUI_ITEM_LINES=()
  TUI_LINE_ITEMS=()
  TUI_LINE_GROUPS=()
  case "${TUI_MODES[TUI_TAB]}" in
    install|uninstall|list)
      while IFS='|' read -r key name kind desc _; do
        [ -n "$key" ] || continue
        status=''
        case "${TUI_MODES[TUI_TAB]}" in
          uninstall) uninstall_target "$key" >/dev/null || continue ;;
          *) if comp_installed "$key"; then status=已安装; fi ;;
        esac
        if [ "$kind" != "$last_kind" ]; then
          TUI_LINE_GROUPS[line]=$kind
          line=$((line + 1))
          last_kind=$kind
        fi
        TUI_ITEM_LINES+=("$line")
        TUI_LINE_ITEMS[line]=${#TUI_ROWS[@]}
        TUI_ROWS+=("$key|$name|$kind|$desc|$status")
        line=$((line + 1))
      done <<< "$LQD_COMPONENTS"
      ;;
    mirror)
      TUI_ROWS=(
        'test|测试全部镜像|测速|检查各镜像的软件仓库响应时间。'
        'auto|自动选择最快镜像|换源|测速并切到最快的可用镜像，然后更新软件包。'
        'official|恢复默认源|恢复|恢复首次换源前的配置，然后更新软件包。'
      )
      while IFS='|' read -r key name host; do
        [ "$key" = official ] || TUI_ROWS+=("$key|$name|镜像|$host")
      done <<< "$LQD_MIRRORS"
      ;;
    detect) TUI_ROWS=('detect|检测系统|系统|查看发行版、架构、libc 和包管理器。') ;;
    doctor) TUI_ROWS=('doctor|运行环境体检|系统|查看组件安装状态、版本和环境建议。') ;;
    desktop)
      TUI_ROWS=(
        'install-lqd|安装 LQD 桌面版|安装|按系统自动选择 deb、rpm 或 AppImage。'
        'check-update|检查更新|版本|查看最新正式版及下载地址。'
      )
      ;;
    system)
      TUI_ROWS=(
        'static-ip|配置固定 IP|网络|设置 IPv4 地址、网关和 DNS，确认后保存。'
        'repair-dns|修复 DNS|解析|为所选网卡临时设置 DNS 并检查域名解析。'
        'repair-hosts|修复 Hosts|解析|备份并修复 localhost 映射，保留自定义条目。'
      )
      ;;
    help)
      TUI_ROWS=(
        'help|命令行帮助|帮助|查看所有命令和参数。'
        'version|显示 LQD 版本|版本|查看当前运行的 LQD 版本。'
      )
      ;;
  esac
}

_tui_switch() {
  [ "$TUI_TAB" -ne "$1" ] || return 0
  TUI_TAB=$1 TUI_CURSOR=0 TUI_FIRST=0
  TUI_SELECTED=()
  _tui_load
}

_tui_toggle() {
  local key=$1 status=$2
  [ -z "$status" ] || return 0
  if [ -n "${TUI_SELECTED[$key]:-}" ]; then
    unset 'TUI_SELECTED[$key]'
  else
    TUI_SELECTED[$key]=1
  fi
}

_tui_draw() {
  local row='' col='' tab_end=0 i key name kind desc status marker y label title line
  local border shortcuts mode=${TUI_MODES[TUI_TAB]} count=${#TUI_ROWS[@]}
  local cursor_line=${TUI_ITEM_LINES[TUI_CURSOR]:-$TUI_CURSOR} lines=$count
  if [ "$count" -gt 0 ]; then lines=$((${TUI_ITEM_LINES[count-1]:-$((count - 1))} + 1)); fi
  local reverse=$'\033[7m' normal=$'\033[0m'
  read -r row col <<< "$(stty size 2>/dev/null)"
  TUI_HEIGHT=${row:-24} TUI_WIDTH=${col:-80}
  [ "$TUI_HEIGHT" -gt 0 ] || TUI_HEIGHT=24
  [ "$TUI_WIDTH" -gt 0 ] || TUI_WIDTH=80
  TUI_VISIBLE=$((TUI_HEIGHT - 9))
  printf '\033[?2026h\033[H\033[J'
  if [ "$TUI_VISIBLE" -lt 1 ] || [ "$TUI_WIDTH" -lt 28 ]; then
    printf 'LQD  请放大终端 · q 退出\033[?2026l'
    return
  fi

  if [ "$cursor_line" -lt "$TUI_FIRST" ]; then TUI_FIRST=$cursor_line; fi
  if [ "$cursor_line" -ge $((TUI_FIRST + TUI_VISIBLE)) ]; then
    TUI_FIRST=$((cursor_line - TUI_VISIBLE + 1))
  fi
  if [ "$TUI_FIRST" -gt "$((lines - TUI_VISIBLE))" ]; then
    TUI_FIRST=$((lines > TUI_VISIBLE ? lines - TUI_VISIBLE : 0))
  fi
  printf -v border '%*s' "$TUI_WIDTH" ''
  border=${border// /─}
  printf '%s > LQD %s  %s%s\n' "$C_BOLD" "$C_RESET" "$LQD_OS_NAME · $LQD_ARCH · ${LQD_PM:-无包管理器}" "$C_RESET"
  printf '%s\n' "$C_DIM$border$C_RESET"
  TUI_TAB_ENDS=()
  for i in "${!TUI_TABS[@]}"; do
    label=" $((i + 1)) ${TUI_TABS[i]} "
    col=8
    case "${TUI_MODES[i]}" in desktop) label+=" " ;; system) col=12 ;; esac
    if [ "$TUI_WIDTH" -lt 76 ]; then label=" $((i + 1)) "; col=3; fi
    if [ "$i" -eq "$TUI_TAB" ]; then printf '%s%s%s' "$reverse" "$label" "$normal"; else printf '%s' "$label"; fi
    tab_end=$((tab_end + col))
    TUI_TAB_ENDS+=("$tab_end")
  done
  if [ "$TUI_FIRST" -gt 0 ] && [ -n "${TUI_LINE_ITEMS[TUI_FIRST]:-}" ]; then
    i=${TUI_LINE_ITEMS[TUI_FIRST]}
    IFS='|' read -r _ _ kind _ <<< "${TUI_ROWS[i]}"
    printf '\n%s  %s  %s%s\n' "$C_DIM$C_RED" "$(comp_kind_label "$kind")" "$border" "$C_RESET"
  else
    printf '\n%s\n' "$C_DIM$border$C_RESET"
  fi
  if [ "$count" -eq 0 ]; then printf '  当前没有可卸载的组件'; fi
  for ((line = TUI_FIRST, y = 5; line < lines && y < TUI_HEIGHT - 4; line++, y++)); do
    printf '\033[%d;1H' "$y"
    if [ -n "${TUI_LINE_GROUPS[line]:-}" ]; then
      printf '  %s%s%s' "$C_RED$C_BOLD" "$(comp_kind_label "${TUI_LINE_GROUPS[line]}")" "$C_RESET"
      continue
    fi
    i=${TUI_LINE_ITEMS[line]:-$line}
    IFS='|' read -r key name kind desc status <<< "${TUI_ROWS[i]}"
    marker='   '
    case "$mode" in
      install|uninstall)
        marker='[ ]'
        [ -z "$status" ] || marker='[·]'
        [ -z "${TUI_SELECTED[$key]:-}" ] || marker='[✓]'
        ;;
    esac
    case "$mode" in
      install|uninstall|list) title="$name · $desc" ;;
      *) printf -v title '%-18s %s' "$key" "$name" ;;
    esac
    if [ "$i" -eq "$TUI_CURSOR" ]; then
      printf '%s ▸ %s %s%s' "$reverse" "$marker" "$title" "$normal"
    else
      printf '   %s %s' "$marker" "$title"
    fi
  done

  printf '\033[%d;1H%s' "$((TUI_HEIGHT - 4))" "$C_DIM$border$C_RESET"
  if [ "$count" -gt 0 ]; then
    IFS='|' read -r key name kind desc status <<< "${TUI_ROWS[TUI_CURSOR]}"
    case "$mode" in install|uninstall|list) status="$key${status:+ · $status}" ;; esac
    printf '\033[%d;1H  %s%s %s%s' "$((TUI_HEIGHT - 3))" "$C_BOLD" "$(comp_kind_label "$kind")" "${status:+· $status}" "$C_RESET"
    printf '\033[%d;1H  %s' "$((TUI_HEIGHT - 2))" "$desc"
  fi
  case "$mode" in
    install|uninstall)
      label="执行${TUI_TABS[TUI_TAB]} · 已选 ${#TUI_SELECTED[@]} 项"
      shortcuts='Space 勾选  a 全选'
      ;;
    mirror) label='运行所选操作'; shortcuts='t 测所选' ;;
    desktop) label='安装 LQD 桌面版' ;;
    list) label="组件清单 · $count 项" ;;
    *) label='运行所选操作' ;;
  esac
  printf '\033[%d;1H' "$((TUI_HEIGHT - 1))"
  if [ "$mode" = list ]; then printf '  %s' "$label"; else printf '%s Enter %s %s' "$reverse" "$label" "$normal"; fi
  if [ "$TUI_WIDTH" -lt 56 ]; then
    printf '\033[%d;1H %s · Tab 切页 · q 退出' "$TUI_HEIGHT" "${TUI_TABS[TUI_TAB]}"
  else
    printf '\033[%d;1H ↑↓ 移动  Tab 切页  q 退出  %s' "$TUI_HEIGHT" "${shortcuts:-}"
  fi
  printf '\033[?2026l'
}

_tui_click() {
  local i line row=$TUI_MOUSE_Y
  if [ "$TUI_VISIBLE" -lt 1 ] || [ "$TUI_WIDTH" -lt 28 ]; then return 0; fi
  if [ "$row" -eq 3 ]; then
    for i in "${!TUI_TAB_ENDS[@]}"; do
      if [ "$TUI_MOUSE_X" -le "${TUI_TAB_ENDS[i]}" ]; then _tui_switch "$i"; break; fi
    done
  elif [ "$row" -ge 5 ] && [ "$row" -lt "$((TUI_HEIGHT - 4))" ]; then
    line=$((TUI_FIRST + row - 5))
    [ -z "${TUI_LINE_GROUPS[line]:-}" ] || return 0
    i=${TUI_LINE_ITEMS[line]:-$line}
    if [ "$i" -lt "${#TUI_ROWS[@]}" ]; then
      TUI_CURSOR=$i
      case "${TUI_MODES[TUI_TAB]}" in install|uninstall) TUI_EVENT=space ;; esac
    fi
  elif [ "$row" -eq "$((TUI_HEIGHT - 1))" ] && [ "$TUI_MOUSE_X" -le 28 ]; then
    TUI_EVENT=enter
  fi
}

_tui_mirror_action() {
  local key=$1 answer
  case "$key" in
    test) mirror_probe; return ;;
  esac
  if [ "${LQD_DRY_RUN:-0}" != 1 ] && [ "${LQD_YES:-0}" != 1 ]; then
    if [ "$key" = official ]; then info '恢复会覆盖 LQD 管理的源文件中后续的手动编辑。'; fi
    printf '  应用此源配置并运行软件包升级？[y/N] '
    read -r answer || return 0
    case "$answer" in y|Y|yes|YES) ;; *) info '已取消'; return 0 ;; esac
  fi
  LQD_MIRROR_BEST=''
  if [ "$key" = auto ]; then mirror_probe || return 1; key=$LQD_MIRROR_BEST; fi
  mirror_apply "$key"
}

_tui_system_action() {
  local action=$1 iface default_iface address gateway dns
  if [ "$action" = repair-hosts ]; then system_config "$action"; return; fi
  default_iface=$(_config_default_iface)
  printf '  网卡名称%s：' "${default_iface:+ [$default_iface]}"
  read -r iface || return 1
  iface=${iface:-$default_iface}
  if [ "$action" = static-ip ]; then
    printf '  固定 IPv4/CIDR（例如 192.168.1.20/24）：'
    read -r address || return 1
    printf '  IPv4 网关（留空表示无默认网关）：'
    read -r gateway || return 1
  fi
  printf '  DNS 地址，多个用逗号分隔 [%s]：' "$LQD_DNS_DEFAULT"
  read -r dns || return 1
  if [ "$action" = static-ip ]; then
    system_config "$action" "$iface" "$address" "${gateway:--}" "$dns"
  else
    system_config "$action" "$iface" "$dns"
  fi
}

_tui_execute() {
  local action=${1:-} mode=${TUI_MODES[TUI_TAB]} key='' item rc=0
  local -a keys=()
  [ "${#TUI_ROWS[@]}" -gt 0 ] || return 0
  IFS='|' read -r key _ <<< "${TUI_ROWS[TUI_CURSOR]}"
  if [ "$action" = test ] && [ "$mode" != mirror ]; then return 0; fi
  case "$mode" in
    list) return 0 ;;
    install|uninstall)
      for item in "${TUI_ROWS[@]}"; do
        item=${item%%|*}
        [ -z "${TUI_SELECTED[$item]:-}" ] || keys+=("$item")
      done
      [ "${#keys[@]}" -gt 0 ] || return 0
      ;;
  esac

  _tui_close
  printf '\n%s%s%s\n\n' "$C_BOLD" "LQD · ${TUI_TABS[TUI_TAB]}" "$C_RESET"
  case "$mode" in
    install) LQD_ARGS=("${keys[@]}"); cmd_install || rc=$? ;;
    uninstall) cmd_uninstall "${keys[@]}" || rc=$? ;;
    mirror)
      if [ "$action" = test ]; then
        case "$key" in test|auto) mirror_probe || rc=$? ;; *) mirror_probe "$key" || rc=$? ;; esac
      else
        _tui_mirror_action "$key" || rc=$?
      fi
      ;;
    detect) cmd_detect || rc=$? ;;
    doctor) cmd_doctor || rc=$? ;;
    system) _tui_system_action "$key" || rc=$? ;;
    desktop)
      if [ "$key" = check-update ]; then
        check_lqd_update || rc=$?
      elif [ "${LQD_DRY_RUN:-0}" = 1 ] || [ "${LQD_YES:-0}" = 1 ]; then
        install_lqd || rc=$?
      else
        printf '  安装 LQD 桌面版？[y/N] '
        read -r item || item=''
        case "$item" in y|Y|yes|YES) install_lqd || rc=$? ;; *) info '已取消' ;; esac
      fi
      ;;
    help) if [ "$key" = version ]; then printf 'lqd %s\n' "$LQD_VERSION"; else usage; fi ;;
  esac
  [ "$rc" -eq 0 ] || warn "操作未完成（退出码 $rc）"
  printf '\n  按 Enter 返回工作区 · 输入 q 退出 '
  if ! read -r item || [ "$item" = q ]; then return 1; fi
  _tui_open || return 1
  TUI_SELECTED=()
  _tui_load
  TUI_CURSOR=0 TUI_FIRST=0
}

tui_run() {
  if [ ! -t 0 ] || [ ! -t 1 ]; then
    err "当前环境需要交互终端。可运行 lqd help 查看命令。"
    return 2
  fi
  local key status line last all
  local -A TUI_SELECTED=()
  _tui_load
  _tui_open || return 1
  while true; do
    if [ "$TUI_REDRAW" = 1 ]; then TUI_REDRAW=0; _tui_draw; fi
    _tui_read
    [ -n "$TUI_EVENT" ] || continue
    if [ "$TUI_EVENT" = click ]; then _tui_click; fi
    last=$((${#TUI_ROWS[@]} - 1))
    [ "$last" -ge 0 ] || last=0
    case "$TUI_EVENT" in
      q|esc) break ;;
      tab|right) _tui_switch "$(((TUI_TAB + 1) % ${#TUI_TABS[@]}))" ;;
      backtab|left) _tui_switch "$(((TUI_TAB + ${#TUI_TABS[@]} - 1) % ${#TUI_TABS[@]}))" ;;
      [1-9]) _tui_switch "$((TUI_EVENT - 1))" ;;
      u) if [ "$TUI_TAB" = 1 ]; then _tui_switch 0; else _tui_switch 1; fi ;;
      m) _tui_switch 2 ;;
      up|k) TUI_CURSOR=$((TUI_CURSOR - 1)) ;;
      down|j) TUI_CURSOR=$((TUI_CURSOR + 1)) ;;
      home) TUI_CURSOR=0 ;;
      end) TUI_CURSOR=$last ;;
      wheelup) TUI_CURSOR=$((TUI_CURSOR - 3)) ;;
      wheeldown) TUI_CURSOR=$((TUI_CURSOR + 3)) ;;
      pageup) TUI_CURSOR=$((TUI_CURSOR - TUI_VISIBLE)) ;;
      pagedown) TUI_CURSOR=$((TUI_CURSOR + TUI_VISIBLE)) ;;
      space|x)
        case "${TUI_MODES[TUI_TAB]}" in
          install|uninstall)
            line=${TUI_ROWS[TUI_CURSOR]:-}
            if [ -n "$line" ]; then IFS='|' read -r key _ _ _ status <<< "$line"; _tui_toggle "$key" "$status"; fi
            ;;
        esac
        ;;
      a)
        case "${TUI_MODES[TUI_TAB]}" in
          install|uninstall)
            all=1
            for line in "${TUI_ROWS[@]}"; do
              IFS='|' read -r key _ _ _ status <<< "$line"
              [ -z "$status" ] || continue
              [ -n "${TUI_SELECTED[$key]:-}" ] || all=0
              TUI_SELECTED[$key]=1
            done
            if [ "$all" = 1 ]; then TUI_SELECTED=(); fi
            ;;
        esac
        ;;
      enter) _tui_execute || break ;;
      t) _tui_execute test || break ;;
    esac
    if [ "$TUI_CURSOR" -lt 0 ]; then TUI_CURSOR=0; fi
    if [ "$TUI_CURSOR" -gt "$last" ]; then TUI_CURSOR=$last; fi
    TUI_REDRAW=1
  done
  if [ -n "${TUI_STTY:-}" ]; then _tui_close; fi
  return 0
}
