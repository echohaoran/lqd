#!/usr/bin/env bash
set -eo pipefail

cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export LQD_APT_DIR="$tmp/apt" LQD_BACKUP_DIR="$tmp/backups"
export LQD_MIRROR_LOCK="$tmp/lock"
mkdir -p "$LQD_APT_DIR/sources.list.d"
fixture="$LQD_APT_DIR/sources.list.d/ubuntu.sources"
cat > "$fixture" <<'EOF'
Types: deb
URIs: http://archive.ubuntu.com/ubuntu
Suites: noble noble-updates
Components: main restricted
Signed-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg

Types: deb
URIs: http://security.ubuntu.com/ubuntu
Suites: noble-security
Components: main

Types: deb
URIs: https://example.com/packages
Suites: stable
Components: main
EOF
cp "$fixture" "$tmp/original"

. ./lib/core.sh
. ./lib/mirror.sh
. ./lib/system-config.sh
. ./lib/install.sh
. ./lib/rime.sh
. ./lib/uninstall.sh
LQD_OS_ID=ubuntu
LQD_OS_FAMILY=debian
LQD_PM=apt
LQD_ARCH=amd64
LQD_JSON=1

curl() {
  case "${!#}" in
    https://mirrors.aliyun.com/ubuntu/dists/noble*/InRelease) printf '0.018' ;;
    https://mirrors.tuna.tsinghua.edu.cn/ubuntu/dists/noble*/InRelease) printf '0.045' ;;
    https://archive.ubuntu.com/ubuntu/dists/noble*/InRelease|https://security.ubuntu.com/ubuntu/dists/noble-security/InRelease) printf '0.009' ;;
    *) return 22 ;;
  esac
}
mirror_probe > "$tmp/probe"
test "$LQD_MIRROR_BEST" = aliyun
grep -q '"key":"aliyun","latencyMs":18' "$tmp/probe"
grep -q '"key":"official","latencyMs":9' "$tmp/probe"
grep -q '"key":"nju","latencyMs":null' "$tmp/probe"
grep -q '"id":"mirror-probe"' "$tmp/probe"
cmp "$fixture" "$tmp/original"
test ! -e "$LQD_BACKUP_DIR"

mirror_plan aliyun
test "${#mirror_targets[@]}" = 1
test "${#mirror_urls[@]}" = 3
printf '%s\n' "${mirror_contents[0]}" | grep -q 'URIs: https://mirrors.aliyun.com/ubuntu/'
printf '%s\n' "${mirror_contents[0]}" | grep -q 'URIs: https://example.com/packages'
printf '%s\n' "${mirror_contents[0]}" | grep -q 'Signed-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg'

# 模拟权限和刷新失败，所有写入限定在临时目录。
priv() { "$@"; }
pm_update() { printf '%s\n' refresh >> "$tmp/pm-actions"; return 1; }
pm_upgrade() { printf '%s\n' upgrade >> "$tmp/pm-actions"; }
if mirror_apply aliyun > "$tmp/rollback"; then exit 1; fi
grep -q '已回滚源配置' "$tmp/rollback"
cmp "$fixture" "$tmp/original"
test "$(cat "$tmp/pm-actions")" = $'refresh\nrefresh'
test ! -e "$LQD_MIRROR_LOCK"

(
  mirror_plan() {
    mirror_targets=("$tmp/new.repo")
    mirror_contents=('[lqd-mirror]')
    mirror_sources=()
  }
  if mirror_apply aliyun > "$tmp/rollback-new"; then exit 1; fi
  test ! -e "$tmp/new.repo"
)

pm_update() { printf '%s\n' refresh >> "$tmp/pm-actions"; }
: > "$tmp/pm-actions"
mirror_apply aliyun > "$tmp/change"
test "$(cat "$tmp/pm-actions")" = $'refresh\nupgrade'
grep -q 'URIs: https://mirrors.aliyun.com/ubuntu/' "$fixture"
grep -q 'URIs: https://example.com/packages' "$fixture"
mirror_plan official
printf '%s\n' "${mirror_contents[0]}" | grep -q 'URIs: https://security.ubuntu.com/ubuntu/'

(
  pm_upgrade() { return 1; }
  if mirror_apply tuna > "$tmp/upgrade-failed"; then exit 1; fi
  grep -q '已保留通过索引验证的源配置' "$tmp/upgrade-failed"
  grep -q 'mirrors.tuna.tsinghua.edu.cn' "$fixture"
)
: > "$tmp/pm-actions"
LQD_DRY_RUN=1 mirror_apply official > "$tmp/restore-plan"
grep -q '将通过 apt 升级' "$tmp/restore-plan"
test ! -s "$tmp/pm-actions"
grep -q 'mirrors.tuna.tsinghua.edu.cn' "$fixture"
(
  pm_update() { grep -q 'mirrors.tuna.tsinghua.edu.cn' "$fixture"; }
  if mirror_apply official > "$tmp/restore-failed"; then exit 1; fi
  grep -q '已回滚源配置' "$tmp/restore-failed"
  grep -q 'mirrors.tuna.tsinghua.edu.cn' "$fixture"
  test -d "$LQD_BACKUP_DIR/default"
)
mirror_apply official > "$tmp/restore"
test "$(cat "$tmp/pm-actions")" = $'refresh\nupgrade'
cmp "$fixture" "$tmp/original"
test ! -d "$LQD_BACKUP_DIR/default"

(
  # 旧版换源没有首次快照，按系统的官方路径恢复。
  _apt_mirror mirrors.aliyun.com rewrite "$fixture" > "$tmp/legacy-mirror"
  cp "$tmp/legacy-mirror" "$fixture"
  LQD_DRY_RUN=1 mirror_apply official > "$tmp/restore-legacy"
  grep -Fq "将写入 $fixture" "$tmp/restore-legacy"
  cmp "$fixture" "$tmp/legacy-mirror"
  mirror_apply official > "$tmp/restore-legacy-real"
  grep -q 'URIs: https://security.ubuntu.com/ubuntu/' "$fixture"
)

(
  LQD_PM=pacman
  LQD_MIRROR_BEST=aliyun
  mirror_plan() {
    mirror_targets=("$tmp/arch-extra.repo")
    mirror_contents=('[lqd-mirror]')
    mirror_sources=()
  }
  : > "$tmp/pm-actions"
  mirror_apply aliyun > "$tmp/arch-change"
  test "$(cat "$tmp/pm-actions")" = upgrade
  test -f "$tmp/arch-extra.repo"
  mirror_apply official > "$tmp/arch-restore"
  test "$(cat "$tmp/pm-actions")" = $'upgrade\nupgrade'
  test ! -e "$tmp/arch-extra.repo"
)
(
  . ./lib/core.sh
  priv() { printf '%s\n' "$*"; }
  test "$(LQD_PM=apt pm_upgrade)" = 'env DEBIAN_FRONTEND=noninteractive apt-get upgrade -y'
  test "$(LQD_PM=dnf pm_upgrade)" = 'dnf upgrade -y'
  test "$(LQD_PM=yum pm_upgrade)" = 'yum update -y'
  test "$(LQD_PM=pacman pm_upgrade)" = 'pacman -Syyu --noconfirm'
  test "$(LQD_PM=apk pm_upgrade)" = 'apk upgrade'
  test "$(LQD_PM=zypper pm_upgrade)" = 'zypper --non-interactive update'
)

test "$(comp_field orca 6)" = orca-ide
test "$(comp_field magpie 6)" = magpie
test "$(comp_field komi-store 2)" = 'Komi应用商店-Github开源应用推荐'
test "$(comp_field spark-store 2)" = '星火应用商店-常见国内应用推荐'
for entry in hermes-agent:hermes openclaw:openclaw deepseek-harness:dsh zcode:zcode grok:grok antigravity:agy; do
  test "$(comp_field "${entry%:*}" 6)" = "${entry#*:}"
done
for key in prime-agent qwen-code kimi-code codebuddy-code copilot-cli; do
  test "$(comp_field "$key" 3)" = agent
done
for key in kiro qoder-cn zed; do
  test "$(comp_field "$key" 3)" = ide
done
test "$(comp_field zcode 3)" = ide
test "$(comp_field muse-cli 6)" = muse
test "$(comp_field workbuddy 3)" = office
(
  export HOME="$tmp/desktop-home" XDG_DATA_HOME="$tmp/desktop-data" LQD_DESKTOP_DIR="$tmp/desktop-assets"
  LQD_VERSION=0.1.0
  mkdir -p "$LQD_DESKTOP_DIR"
  LQD_DRY_RUN=1 LQD_PM=apt LQD_ARCH=amd64 install_lqd | grep -Fq 'LQD_0.1.0_amd64.deb'
  LQD_DRY_RUN=1 LQD_PM=dnf LQD_ARCH=arm64 install_lqd | grep -Fq 'LQD_0.1.0_aarch64.rpm'
  LQD_DRY_RUN=1 LQD_PM=apk LQD_ARCH=arm64 install_lqd | grep -Fq 'LQD_0.1.0_arm64.AppImage'
  test ! -d "$HOME"

  for asset in LQD-linux-amd64.deb LQD-linux-aarch64.rpm LQD-linux-x86_64.AppImage; do
    printf '#!/bin/sh\nexit 0\n' > "$LQD_DESKTOP_DIR/$asset"
    sha256sum < "$LQD_DESKTOP_DIR/$asset" > "$LQD_DESKTOP_DIR/$asset.sha256"
  done
  native_record="$tmp/native-install"
  pm_install() {
    printf '%s\n' "${1##*/}" >> "$native_record"
    cmp "$1" "$LQD_DESKTOP_DIR/${1##*/}"
  }
  LQD_PM=apt LQD_ARCH=amd64 install_lqd
  LQD_PM=dnf LQD_ARCH=arm64 install_lqd
  test "$(cat "$native_record")" = $'LQD-linux-amd64.deb\nLQD-linux-aarch64.rpm'
  LQD_PM=pacman LQD_ARCH=amd64 install_lqd
  "$HOME/.local/bin/lqd-gui"
  grep -q '^Exec=' "$XDG_DATA_HOME/applications/lqd-gui.desktop"

  desktop_assets=$LQD_DESKTOP_DIR
  mirror_version=''
  _download() {
    local url="${!#}"
    case "$url" in
      https://mirror.example.com/lqd/version.txt) printf '%s\n' "$mirror_version" ;;
      https://mirror.example.com/lqd/LQD_0.10.0_x86_64.AppImage*|https://mirror.example.com/lqd/LQD-linux-x86_64.AppImage*)
        cp "$desktop_assets/${url##*/}" "${@: -2:1}" ;;
      "$LQD_RELEASES_URL/latest/download/version.txt") printf '%s\n' "$mirror_version" ;;
      "$LQD_RELEASES_URL/download/v0.10.0/LQD_0.10.0_x86_64.AppImage.sha256")
        cp "$desktop_assets/${url##*/}" "${@: -2:1}" ;;
      "https://proxy.example.com/$LQD_RELEASES_URL/download/v0.10.0/LQD_0.10.0_x86_64.AppImage")
        cp "$desktop_assets/${url##*/}" "${@: -2:1}" ;;
      *) return 1 ;;
    esac
  }
  LQD_DESKTOP_DIR= LQD_DESKTOP_BASE_URL=https://mirror.example.com/lqd \
    LQD_PM=pacman LQD_ARCH=amd64 install_lqd
  printf '#!/bin/sh\nexit 1\n' > "$LQD_DESKTOP_DIR/LQD-linux-x86_64.AppImage"
  if LQD_PM=pacman LQD_ARCH=amd64 install_lqd > "$tmp/unchecked-desktop"; then exit 1; fi
  "$HOME/.local/bin/lqd-gui"

  mirror_version=0.10.0
  asset=LQD_0.10.0_x86_64.AppImage
  printf '#!/bin/sh\nprintf "updated\\n"\n' > "$desktop_assets/$asset"
  sha256sum < "$desktop_assets/$asset" > "$desktop_assets/$asset.sha256"
  export LQD_DESKTOP_BASE_URL=https://mirror.example.com/lqd LQD_JSON=1
  check_lqd_update | grep -Fq '"latest":"0.10.0","status":"available"'
  LQD_VERSION=0.10.0 check_lqd_update | grep -Fq '"status":"current"'
  LQD_VERSION=0.11.0 check_lqd_update | grep -Fq '"status":"ahead"'
  if mirror_version='../0.10.0' check_lqd_update > "$tmp/invalid-release"; then exit 1; fi
  LQD_DESKTOP_DIR= LQD_PM=pacman LQD_ARCH=amd64 install_lqd
  test "$("$HOME/.local/bin/lqd-gui")" = updated
  LQD_DESKTOP_DIR= LQD_DESKTOP_BASE_URL= LQD_GITHUB_MIRROR=https://proxy.example.com \
    LQD_PM=pacman LQD_ARCH=amd64 install_lqd
  printf '%s\n' "$mirror_version" > "$desktop_assets/version.txt"
  LQD_PM=pacman LQD_ARCH=amd64 install_lqd
)
(
  LQD_ARCH=arm64
  LQD_LIBC=glibc
  _install_binary() {
    test "$1:$2:$4" = muse-cli:muse:muse-aarch64-linux
  }
  _install_muse_cli
  _install_package_file() {
    case "$LQD_PM:$3" in
      apt:WorkBuddy-linux-arm64-deb-*.deb|dnf:WorkBuddy-linux-arm64-rpm-*.rpm) ;;
      *) return 1 ;;
    esac
    [[ "$5" = "https://download.codebuddy.cn/workbuddy/saas/"*"/$3" ]]
  }
  LQD_PM=apt _install_workbuddy
  LQD_PM=dnf _install_workbuddy
  rpm() {
    case "$*" in
      '-q --qf %{VERSION}\n workbuddy') printf '5.11.8\n' ;;
      '-e workbuddy') touch "$tmp/removed-workbuddy" ;;
      *) return 1 ;;
    esac
  }
  LQD_PM=dnf
  test "$(uninstall_target workbuddy)" = 'rpm|workbuddy'
  LQD_YES=1 uninstall_many workbuddy
  test -f "$tmp/removed-workbuddy"
)
(
  npm() { :; }
  node() { printf '%s\n' "$node_version"; }
  node_version=v22.19.0
  _node_ready
  if _node_ready openclaw || _node_ready dsh; then exit 1; fi
  node_version=v24.9.0
  _node_ready dsh
  if _node_ready openclaw; then exit 1; fi
  node_version=v24.16.0
  _node_ready openclaw
  node_version=v25.0.0
  if _node_ready openclaw; then exit 1; fi
  node_version=v26.1.0
  _node_ready openclaw
)
(
  export HOME="$tmp/home" LQD_RELEASE_DIR="$tmp/releases"
  mkdir -p "$LQD_RELEASE_DIR/antigravity/test"
  printf '#!/bin/sh\nexit 0\n' > "$tmp/antigravity"
  tar -czf "$LQD_RELEASE_DIR/antigravity/test/agy.tar.gz" -C "$tmp" antigravity
  sha=$(sha256sum "$LQD_RELEASE_DIR/antigravity/test/agy.tar.gz" | awk '{print $1}')
  _install_binary antigravity agy test agy.tar.gz "$sha" antigravity
  cmp "$tmp/antigravity" "$HOME/.local/bin/agy"
  "$HOME/.local/bin/agy"
  LQD_DRY_RUN=1 uninstall_many antigravity > "$tmp/uninstall-plan"
  grep -q '将卸载' "$tmp/uninstall-plan"
  test -x "$HOME/.local/bin/agy"
  if uninstall_many antigravity </dev/null > "$tmp/uninstall-no-confirmation"; then exit 1; fi
  test -x "$HOME/.local/bin/agy"

  printf '#!/bin/sh\nexit 42\n' > "$HOME/.local/bin/agy"
  if LQD_YES=1 uninstall_many antigravity > "$tmp/uninstall-modified"; then exit 1; fi
  test -x "$HOME/.local/bin/agy"
  cp "$tmp/antigravity" "$HOME/.local/bin/agy"
  mkdir -p "$HOME/.config/antigravity"
  touch "$HOME/.config/antigravity/settings"
  LQD_YES=1 uninstall_many antigravity
  LQD_YES=1 uninstall_many antigravity
  test ! -e "$HOME/.local/bin/agy"
  test ! -e "$HOME/.local/share/lqd/binaries/antigravity.sha256"
  test -f "$HOME/.config/antigravity/settings"
)
(
  export HOME="$tmp/npm-home"
  mkdir -p "$HOME/.local/lib/node_modules/@xai-official/grok"
  touch "$HOME/.local/lib/node_modules/@xai-official/grok/package.json"
  npm() {
    test "$*" = "uninstall --global --prefix $HOME/.local --ignore-scripts @xai-official/grok"
  }
  LQD_YES=1 uninstall_many grok
)
(
  export HOME="$tmp/legacy-home"
  mkdir -p "$HOME/.local/bin"
  cp "$tmp/antigravity" "$HOME/.local/bin/orca-ide"
  cp "$tmp/antigravity" "$HOME/.local/bin/magpie"
  release_sha=$(sha256sum < "$tmp/antigravity")
  _binary_release_sha() { printf '%s\n' "${release_sha%% *}"; }
  LQD_YES=1 uninstall_many orca
  test ! -e "$HOME/.local/bin/orca-ide"
  test -f "$HOME/.local/bin/magpie"
  LQD_YES=1 uninstall_many magpie
  test ! -e "$HOME/.local/bin/magpie"
)
(
  dpkg-query() {
    case "${!#}" in
      spark-store) printf 'installed\t5.3.6\n' ;;
      qoder-cn-ide) printf '%s\t1.43.0\n' "$qoder_status" ;;
    esac
  }
  comp_installed spark-store
  test "$(comp_version spark-store)" = 5.3.6
  qoder_status=config-files
  if comp_installed qoder-cn; then exit 1; fi
  qoder_status=installed
  comp_installed qoder-cn
  test "$(comp_version qoder-cn-ide)" = 1.43.0
  priv() {
    test "$*" = 'dpkg --remove qoder-cn-ide' && qoder_status=config-files
  }
  LQD_YES=1 uninstall_many qoder-cn
  if comp_installed qoder-cn; then exit 1; fi
)
(
  export HOME="$tmp/ide-home" LQD_RELEASE_DIR="$tmp/releases"
  local_asset="$LQD_RELEASE_DIR/kiro/test/kiro.tar.gz"
  mkdir -p "$tmp/Kiro/bin" "${local_asset%/*}"
  printf '#!/bin/sh\nexit 0\n' > "$tmp/Kiro/kiro"
  cp "$tmp/Kiro/kiro" "$tmp/Kiro/bin/kiro"
  chmod +x "$tmp/Kiro/kiro" "$tmp/Kiro/bin/kiro"
  tar -czf "$local_asset" -C "$tmp" Kiro
  sha=$(sha256sum "$local_asset" | awk '{print $1}')
  if _install_app_tree kiro test kiro.tar.gz wrong Kiro bin/kiro kiro > "$tmp/rejected-ide"; then exit 1; fi
  test ! -L "$HOME/.local/bin/kiro"
  _install_app_tree kiro test kiro.tar.gz "$sha" Kiro bin/kiro kiro
  _install_app_tree kiro test kiro.tar.gz "$sha" Kiro bin/kiro kiro
  test "$(readlink "$HOME/.local/bin/kiro")" = ../share/lqd/apps/kiro-test/bin/kiro
  "$HOME/.local/bin/kiro"
  ln -s "$tmp/Kiro/bin/kiro" "$HOME/.local/bin/zed"
  if LQD_YES=1 uninstall_many zed > "$tmp/uninstall-foreign-tree"; then exit 1; fi
  test -L "$HOME/.local/bin/zed"
  test -x "$tmp/Kiro/bin/kiro"
  LQD_YES=1 uninstall_many kiro
  test ! -L "$HOME/.local/bin/kiro"
  test ! -d "$HOME/.local/share/lqd/apps/kiro-test"
)
(
  _get_release() {
    test "$2" = spark-store && test "$3" = 5.3.6 &&
      test "$5" = "https://gitee.com/spark-store-project/spark-store/releases/download/5.3.6/spark-store_5.3.6_arm64.deb" &&
      touch "$1"
  }
  pm_install() {
    test -f "$1" && test "${1##*/}" = spark-store_5.3.6_arm64.deb
  }
  LQD_ARCH=arm64
  _install_spark_store
  if _install_komi_store > "$tmp/komi-unsupported"; then exit 1; fi
  LQD_PM=dnf
  if _install_spark_store > "$tmp/spark-unsupported"; then exit 1; fi
)
(
  ip() { test "$*" = 'link show dev eth0'; }
  LQD_DRY_RUN=1 system_config static-ip eth0 192.0.2.5/24 192.0.2.1 |
    grep -q '192.0.2.5/24'
  if LQD_DRY_RUN=1 system_config static-ip eth0 192.0.2.256/24 - >/dev/null; then exit 1; fi
  if LQD_DRY_RUN=1 system_config repair-dns eth0 '223.5.5.5,' >/dev/null; then exit 1; fi

  priv() { "$@"; }
  hosts="$tmp/hosts"
  backups="$tmp/hosts-backups"
  printf '# keep\n192.0.2.7 localhost app.local # custom\n192.0.2.9 other.local\n' > "$hosts"
  cp "$hosts" "$tmp/original-hosts"
  LQD_DRY_RUN=1 _config_repair_hosts "$hosts" "$backups" >/dev/null
  test ! -e "$backups"
  LQD_YES=1 _config_repair_hosts "$hosts" "$backups"
  cmp "$tmp/original-hosts" "$backups"/hosts.*/hosts
  printf '# keep\n192.0.2.7\tapp.local\t# custom\n192.0.2.9 other.local\n127.0.0.1\tlocalhost\n::1\tlocalhost\n' > "$tmp/expected-hosts"
  cmp "$tmp/expected-hosts" "$hosts"
  LQD_YES=1 _config_repair_hosts "$hosts" "$backups"
  cmp "$tmp/expected-hosts" "$hosts"
  test "$(find "$backups" -name hosts -type f | wc -l)" -eq 1
)
(
  for key in edge chrome chromium zen firefox; do
    test "$(comp_field "$key" 3)" = browser
  done
  pm_install() { test "$*" = firefox-esr; }
  LQD_PM=apt LQD_OS_ID=debian _install_browser firefox
  snap() { :; }
  priv() { test "$*" = 'snap install chromium'; }
  LQD_PM=apt LQD_OS_ID=ubuntu _install_browser chromium
  _edge_package() {
    test "$1" = rpm || return 1
    printf '%s %064X %s\n' 1.2 255 https://example.test/microsoft-edge-stable-1.2.x86_64.rpm
  }
  _install_package_file() {
    test "$1:$2:$3" = edge:1.2:microsoft-edge-stable-1.2.x86_64.rpm &&
      test "$4" = "$(printf '%064x' 255)"
  }
  LQD_PM=dnf LQD_ARCH=amd64 _install_browser edge
)
(
  export HOME="$tmp/rime-user" XDG_DATA_HOME="$tmp/rime-data" XDG_CONFIG_HOME="$tmp/rime-config"
  unset XMODIFIERS GTK_IM_MODULE QT_IM_MODULE XDG_CURRENT_DESKTOP XDG_SESSION_DESKTOP DESKTOP_SESSION
  test "$(comp_field rime 3)" = input
  test "$(XDG_CURRENT_DESKTOP=ubuntu:GNOME _rime_recommend)" = ibus
  test "$(XDG_CURRENT_DESKTOP=KDE _rime_recommend)" = fcitx5
  test "$(XDG_CURRENT_DESKTOP=KDE XMODIFIERS=@im=ibus _rime_recommend)" = ibus
  test "$(XDG_CURRENT_DESKTOP=GNOME QT_IM_MODULE=fcitx _rime_recommend)" = fcitx5
  test "$(_rime_data_dir ibus)" = "$XDG_CONFIG_HOME/ibus/rime"
  test "$(_rime_data_dir fcitx5)" = "$XDG_DATA_HOME/fcitx5/rime"

  pm_install() { test "$*" = 'ibus ibus-rime librime-plugin-lua'; }
  apt-cache() { printf '  Candidate: 1.10.0\n'; }
  LQD_PM=apt _rime_install_packages ibus
  apt-cache() { printf '  Candidate: 1.7.3\n'; }
  if LQD_PM=apt _rime_install_packages ibus >/dev/null; then exit 1; fi
  if install_rime ibus </dev/null >/dev/null; then exit 1; fi
  test ! -d "$XDG_CONFIG_HOME"

  _rime_engine_installed() { return 0; }
  fixture_dir="$tmp/rime-archive"
  mkdir -p "$fixture_dir"
  _get_release() {
    local output=$1 revision=$3 fixture="$fixture_dir/rime-ice-$3"
    test "$2" = rime
    mkdir -p "$fixture"/{cn_dicts,en_dicts,lua,opencc}
    printf 'schema_list:\n  - schema: rime_ice\n' > "$fixture/default.yaml"
    printf 'fixture\n' > "$fixture/rime_ice.schema.yaml"
    cp "$fixture/rime_ice.schema.yaml" "$fixture/rime_ice.dict.yaml"
    cp "$fixture/rime_ice.schema.yaml" "$fixture/symbols_v.yaml"
    cp "$fixture/rime_ice.schema.yaml" "$fixture/custom_phrase.txt"
    tar -czf "$output" -C "$fixture_dir" "rime-ice-$revision"
  }
  ibus_dir=$(_rime_data_dir ibus)
  mkdir -p "$ibus_dir"
  printf 'patch: {}\n' > "$ibus_dir/default.custom.yaml"
  printf 'my phrases\n' > "$ibus_dir/custom_phrase.txt"
  _rime_install_data ibus
  grep -Fx 'patch: {}' "$ibus_dir/default.custom.yaml"
  grep -Fx 'my phrases' "$ibus_dir/custom_phrase.txt"
  test ! -f "$ibus_dir/default.yaml"
  comp_installed rime
  _rime_install_data fcitx5
  grep -F 'schema: rime_ice' "$(_rime_data_dir fcitx5)/default.yaml"

  export XDG_DATA_HOME="$tmp/rime-existing"
  fcitx_dir=$(_rime_data_dir fcitx5)
  mkdir -p "$fcitx_dir/build"
  printf 'schema_list:\n  - schema: luna_pinyin\n' > "$fcitx_dir/build/default.yaml"
  _rime_install_data fcitx5
  grep -Fx '  "schema_list/@next": {schema: rime_ice}' "$fcitx_dir/default.custom.yaml"
  grep -F 'schema: luna_pinyin' "$fcitx_dir/build/default.yaml"
  test ! -f "$fcitx_dir/default.yaml"
)
(
  for key in kitty ghostty alacritty tmux zsh fish fzf zoxide; do
    test "$(comp_field "$key" 3)" = shell
  done
  pm_install() { test "$*" = kitty; }
  _install_system_pkg kitty
  _deb_version() { test "$1" = kitty && printf '0.32.2\n'; }
  test "$(LQD_PM=apt uninstall_target kitty)" = 'deb|kitty'
  _install_release() {
    test "$1:$2:$3:$4:$6" = "ghostty:ghostty:v1.4.0:$asset:pkgforge-dev/ghostty-appimage"
    test "$5" = "$expected_sha"
  }
  asset=Ghostty-1.4.0-x86_64.AppImage
  expected_sha=50ad4f8b54a01e7d41426e7d12ffae9c88aa1c516ac140755e2bca596e1d2ae6
  LQD_ARCH=amd64 _install_ghostty
  asset=Ghostty-1.4.0-aarch64.AppImage
  expected_sha=932e21c671c215e6140633027acb4e8705cef3377d335202211c32d88b5bf506
  LQD_ARCH=arm64 _install_ghostty
)
printf 'damaged\n' > "$tmp/bad"
printf 'verified\n' > "$tmp/good"
sha=$(sha256sum "$tmp/good" | awk '{print $1}')
_get_verified "$tmp/asset" "$sha" "$tmp/bad" "$tmp/good" > "$tmp/download"
cmp "$tmp/asset" "$tmp/good"
if _get_verified "$tmp/asset" "$sha" "$tmp/bad" > "$tmp/rejected"; then exit 1; fi
(
  curl() {
    local args=" $* "
    [[ "$args" = *' -sS '* && "$args" = *' --speed-limit 1 --speed-time 30 --max-time 0 '* ]] || return 1
    case "${!#}" in
      https://mirror.example.com/*) return 28 ;;
      https://github.example.com/*) cp "$tmp/good" "${@: -2:1}" ;;
      *) return 1 ;;
    esac
  }
  _get_verified "$tmp/progress-asset" "$sha" \
    'https://mirror.example.com/file?signature=private' \
    'https://github.example.com/file' > "$tmp/progress-log"
  cmp "$tmp/progress-asset" "$tmp/good"
  grep -Fq '下载 progress-asset（mirror.example.com）' "$tmp/progress-log"
  grep -Fq 'mirror.example.com 下载失败' "$tmp/progress-log"
  grep -Fq '下载 progress-asset（github.example.com）' "$tmp/progress-log"
  grep -Fq '校验 progress-asset 的 SHA-256' "$tmp/progress-log"
  if grep -Fq 'signature=' "$tmp/progress-log"; then exit 1; fi
)
(
  curl() {
    case "${!#}" in
      */package) [[ " $* " = *' --no-silent '* ]] ;;
      */manifest) [[ " $* " = *' -sS '* ]] ;;
    esac
  }
  LQD_LIVE_PROGRESS=1 _download -o "$tmp/unused" https://example.com/package
  LQD_LIVE_PROGRESS=1 _download https://example.com/manifest

  comp_installed() { return 1; }
  LQD_DRY_RUN=1 install_many orca magpie > "$tmp/batch-log"
  grep -Fq '[1/2] Orca' "$tmp/batch-log"
  grep -Fq '[2/2] Magpie' "$tmp/batch-log"
)
(
  export HOME="$tmp/live-npm"
  _install_node() { :; }
  npm() {
    [[ " $* " = *' --loglevel=http --foreground-scripts '* ]] || return 1
    printf '%s\n' 'fetch package metadata' 'download package' 'start postinstall' 'finish postinstall'
    mkdir -p "$HOME/.local/bin"
    printf '#!/bin/sh\nexit 0\n' > "$HOME/.local/bin/example"
    chmod +x "$HOME/.local/bin/example"
  }
  LQD_LIVE_PROGRESS=1 _install_npm example example 2> "$tmp/npm-progress"
  grep -Fq 'fetch package metadata' "$tmp/npm-progress"
  grep -Fq 'finish postinstall' "$tmp/npm-progress"
)
printf '%s\n' 'LQD smoke tests passed'
