#!/usr/bin/env bash
# 配置网络与修复本机解析，沿用系统自己的网络管理工具。

LQD_DNS_DEFAULT=223.5.5.5,119.29.29.29

_config_ipv4() {
  local octet
  local -a octets
  [[ "$1" =~ ^(0|[1-9][0-9]{0,2})(\.(0|[1-9][0-9]{0,2})){3}$ ]] || return 1
  IFS=. read -r -a octets <<< "$1"
  for octet in "${octets[@]}"; do
    [ "$octet" -le 255 ] || return 1
  done
}

_config_dns_list() {
  local server
  local -a servers
  [[ "$1" =~ ^[0-9.]+(,[0-9.]+)*$ ]] || return 1
  IFS=, read -r -a servers <<< "$1"
  for server in "${servers[@]}"; do
    _config_ipv4 "$server" || return 1
  done
}

_config_default_iface() {
  ip -4 route show default 2>/dev/null | awk '
    !found {for (i=1; i<NF; i++) if ($i == "dev") {print $(i+1); found=1; break}}'
}

_config_nm_uuid() {
  has nmcli || return 1
  nmcli -t -f UUID,DEVICE connection show --active 2>/dev/null | awk -F: -v iface="$1" '
    $2 == iface && !found {print $1; found=1}
    END {exit !found}'
}

_config_confirm() {
  local answer
  [ "${LQD_YES:-0}" != 1 ] || return 0
  if [ ! -t 0 ] || [ "${LQD_JSON:-0}" = 1 ]; then
    err "非交互系统修复需要 --yes 确认"
    return 2
  fi
  printf '  %s？[y/N] ' "$1"
  read -r answer || answer=''
  case "$answer" in y|Y|yes|YES) return 0 ;; esac
  info "已取消"
  return 1
}

_config_nm_checkpoint() {
  priv busctl --system call org.freedesktop.NetworkManager /org/freedesktop/NetworkManager \
    org.freedesktop.NetworkManager "$@"
}

_config_static_nm() (
  local iface=$1 address=$2 gateway=$3 dns=$4 uuid=$5 device kind checkpoint answer
  has busctl || { err "当前环境缺少用于 NetworkManager 回滚的 busctl"; return 1; }
  kind=$(LC_ALL=C nmcli -g GENERAL.TYPE device show "$iface") || return 1
  case "$kind" in ethernet|wifi) ;; *) err "固定 IP 支持 NetworkManager 管理的以太网和 Wi-Fi"; return 1 ;; esac
  device=$(nmcli -g GENERAL.DBUS-PATH device show "$iface") || return 1
  [[ "$device" =~ ^/org/freedesktop/NetworkManager/Devices/[0-9]+$ ]] || return 1
  checkpoint=$(_config_nm_checkpoint CheckpointCreate aouu 1 "$device" 60 0) || return 1
  checkpoint=${checkpoint#o \"}
  checkpoint=${checkpoint%\"}
  [[ "$checkpoint" =~ ^/org/freedesktop/NetworkManager/Checkpoint/[0-9]+$ ]] || return 1
  trap 'if [ -n "$checkpoint" ]; then _config_nm_checkpoint CheckpointRollback o "$checkpoint" >/dev/null || warn "即时回滚失败，NetworkManager 将在检查点超时后重试"; fi' EXIT
  trap 'exit 1' INT TERM HUP
  [ "$gateway" != '-' ] || gateway=''
  priv nmcli connection modify uuid "$uuid" ipv4.method manual ipv4.addresses "$address" \
    ipv4.gateway "$gateway" ipv4.dns "$dns" &&
    priv nmcli --wait 20 connection up uuid "$uuid" ifname "$iface" || return 1
  printf '  已临时应用固定 IP，连接正常后输入 y 保存（25 秒内）？[y/N] '
  read -rt 25 answer || answer=''
  case "$answer" in
    y|Y|yes|YES)
      _config_nm_checkpoint CheckpointDestroy o "$checkpoint" >/dev/null || return 1
      checkpoint=''
      ok "已保存 $iface 的固定 IP $address"
      ;;
    *) info "已取消，正在恢复原网络配置" ;;
  esac
)

_config_static_netplan() (
  local iface=$1 address=$2 gateway=$3 dns=$4 field current tmp config
  if ! has netplan || ! systemctl is-active --quiet systemd-networkd ||
    [ "$(priv netplan get "ethernets.$iface.dhcp4")" != true ]; then
    err "此网卡暂无可用的固定 IP 配置后端"
    return 1
  fi
  # Netplan 合并列表，只为现有的简单 DHCP 配置添加静态配置。
  for field in addresses routes gateway4 nameservers.addresses; do
    current=$(priv netplan get "ethernets.$iface.$field") || return 1
    case "$current" in ''|null|'[]') ;; *) err "此 Netplan 网卡已包含自定义地址、路由或 DNS 配置"; return 1 ;; esac
  done
  tmp=$(mktemp -d) || return 1
  trap 'rm -rf -- "$tmp"' EXIT
  config="$tmp/99-z-lqd-$iface.yaml"
  umask 077
  {
    printf 'network:\n  version: 2\n  ethernets:\n    "%s":\n      dhcp4: false\n' "$iface"
    printf '      addresses: [%s]\n      nameservers:\n        addresses: [%s]\n' "$address" "${dns//,/, }"
    if [ "$gateway" != '-' ]; then printf '      routes:\n        - to: default\n          via: %s\n' "$gateway"; fi
  } > "$config" || return 1
  info "Netplan 将试用新配置。确认网络可用后保存，超时会回退"
  priv netplan try --config-file "$config" --timeout 60
)

_config_static_ip() {
  local iface=$1 address=$2 gateway=$3 dns=$4 uuid
  if ! [[ "$address" =~ ^([^/]+)/([1-9]|[12][0-9]|3[0-2])$ ]] || ! _config_ipv4 "${address%/*}"; then
    err "请输入有效的 IPv4/CIDR，例如 192.168.1.20/24"
    return 2
  fi
  if [ "$gateway" != '-' ] && ! _config_ipv4 "$gateway"; then err "请输入有效的 IPv4 网关或 -"; return 2; fi
  if ! _config_dns_list "$dns"; then err "请输入有效的 IPv4 DNS 列表"; return 2; fi
  if [ "${LQD_DRY_RUN:-0}" = 1 ]; then
    info "（演练）$iface 使用固定 IP $address，网关 $gateway，DNS $dns"
    return 0
  fi
  [ -t 0 ] || { err "固定 IP 需要在终端内确认试用结果，以便断线后回退"; return 2; }
  if uuid=$(_config_nm_uuid "$iface"); then
    _config_static_nm "$iface" "$address" "$gateway" "$dns" "$uuid"
  else
    _config_static_netplan "$iface" "$address" "$gateway" "$dns"
  fi
}

_config_repair_dns() {
  local iface=$1 dns=$2 rc=0
  local -a servers
  if ! _config_dns_list "$dns"; then err "请输入有效的 IPv4 DNS 列表"; return 2; fi
  if [ "${LQD_DRY_RUN:-0}" = 1 ]; then info "（演练）为 $iface 临时设置 DNS $dns"; return 0; fi
  _config_confirm "为 $iface 临时设置 DNS $dns" || rc=$?
  case "$rc" in 1) return 0 ;; 2) return 2 ;; esac
  if has resolvectl && resolvectl status "$iface" >/dev/null 2>&1; then
    IFS=, read -r -a servers <<< "$dns"
    priv resolvectl dns "$iface" "${servers[@]}" && priv resolvectl flush-caches || return 1
  elif _config_nm_uuid "$iface" >/dev/null; then
    priv nmcli device modify "$iface" ipv4.ignore-auto-dns yes ipv4.dns "$dns" || return 1
  else
    err "当前接口未由 systemd-resolved 或 NetworkManager 管理"
    return 1
  fi
  if timeout 10 getent ahostsv4 www.baidu.com >/dev/null; then
    ok "DNS 已应用，域名解析验证通过"
  else
    err "DNS 已临时应用，但域名解析验证失败"
    return 1
  fi
}

_config_repair_hosts() (
  local path=$1 backups=$2 rc=0 tmp backup
  if [ "${LQD_DRY_RUN:-0}" = 1 ]; then info "（演练）备份 $path 并修复 localhost 映射"; return 0; fi
  _config_confirm "备份 $path 并修复 localhost 映射" || rc=$?
  case "$rc" in 1) return 0 ;; 2) return 2 ;; esac
  [ -f "$path" ] && [ ! -L "$path" ] || { err "$path 需要是普通文件"; return 1; }
  tmp=$(mktemp -d) || return 1
  trap 'rm -rf -- "$tmp"' EXIT
  cp -- "$path" "$tmp/original" || return 1
  awk '
    {
      comment=""; data=$0
      if (match(data, /#/)) {comment=substr(data,RSTART); data=substr(data,1,RSTART-1)}
      sub(/^[ \t]+/,"",data)
      count=split(data,fields,/[ \t]+/)
      ip=fields[1]; line=ip; aliases=0; changed=0
      for (i=2; i<=count; i++) {
        if (!length(fields[i])) continue
        if (tolower(fields[i]) ~ /^localhost\.?$/) {
          if (ip == "127.0.0.1" || ip == "::1") {
            found[ip]=1
          } else {changed=1; continue}
        }
        line=line "\t" fields[i]; aliases++
      }
      if (!changed) print $0
      else if (aliases) print line (comment ? "\t" comment : "")
      else if (comment) print comment
    }
    END {
      if (!found["127.0.0.1"]) print "127.0.0.1\tlocalhost"
      if (!found["::1"]) print "::1\tlocalhost"
    }' "$tmp/original" > "$tmp/hosts" || return 1
  if cmp -s "$tmp/original" "$tmp/hosts"; then info "localhost 映射已正确"; return 0; fi

  priv install -d -m 700 "$backups" &&
    backup=$(priv mktemp -d "$backups/hosts.XXXXXXXX") &&
    priv bash -c '
      set -e
      target=$1; original=$2; backup=$3
      [ -f "$target" ] && [ ! -L "$target" ] && cmp -s -- "$target" "$original"
      cp -a -- "$target" "$backup/hosts"
      replacement=$(mktemp "$(dirname "$target")/.lqd-hosts.XXXXXXXX")
      trap '\''rm -f -- "$replacement"'\'' EXIT
      cp -a -- "$target" "$replacement"
      cat > "$replacement"
      [ ! -L "$target" ] && cmp -s -- "$target" "$original"
      mv -fT -- "$replacement" "$target"
    ' bash "$path" "$tmp/original" "$backup" < "$tmp/hosts" ||
    { err "写入 $path 失败，请检查文件是否被挂载或同时修改"; return 1; }
  ok "已修复 localhost 映射，备份：$backup/hosts"
)

system_config() {
  local action=${1:-} iface=${2:-} dns
  if [ "$(uname -s)" != Linux ]; then err "系统配置仅支持 Linux"; return 1; fi
  case "$action" in
    static-ip) [ "$#" -ge 4 ] && [ "$#" -le 5 ] || { err "用法：lqd system static-ip <网卡> <IPv4/CIDR> <网关或 -> [DNS,DNS]"; return 2; } ;;
    repair-dns) [ "$#" -le 3 ] || { err "用法：lqd system repair-dns [网卡] [DNS,DNS]"; return 2; } ;;
    repair-hosts)
      [ "$#" = 1 ] || { err "用法：lqd system repair-hosts"; return 2; }
      _config_repair_hosts /etc/hosts /var/lib/lqd/system-config
      return
      ;;
    *) err "请选择 static-ip、repair-dns 或 repair-hosts"; return 2 ;;
  esac
  iface=${iface:-$(_config_default_iface)}
  if ! [[ "$iface" =~ ^[A-Za-z0-9_][A-Za-z0-9_.-]{0,14}$ ]] ||
     ! ip link show dev "$iface" >/dev/null 2>&1 || [ "$iface" = lo ]; then
    err "找不到可用网卡，请通过 ip link 查看接口名"
    return 2
  fi
  if [ "$action" = static-ip ]; then
    _config_static_ip "$iface" "$3" "$4" "${5:-$LQD_DNS_DEFAULT}"
  else
    dns=${3:-$LQD_DNS_DEFAULT}
    _config_repair_dns "$iface" "$dns"
  fi
}
