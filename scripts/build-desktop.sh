#!/usr/bin/env bash
# 构建 LQD 桌面安装包及其发布校验文件。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
if ! command -v fpm >/dev/null 2>&1; then
  printf '%s\n' '构建 deb、rpm 和 AppImage 前请安装 FPM，见 README。' >&2
  exit 1
fi
# Electron Builder 内置的旧版 FPM 在 arm64 Linux 上无法运行。
export USE_SYSTEM_FPM=true
"$ROOT/scripts/build.sh"
install -m 755 "$ROOT/dist/lqd.sh" "$ROOT/gui/build/lqd.sh"

cd "$ROOT/gui"
version=$(node -p 'require("./package.json").version')
if ! [[ "$version" =~ ^(0|[1-9][0-9]{0,8})\.(0|[1-9][0-9]{0,8})\.(0|[1-9][0-9]{0,8})$ ]] ||
   [ "$("$ROOT/dist/lqd.sh" version)" != "lqd $version" ]; then
  printf '%s\n' 'CLI 和 GUI 必须使用相同的三段式正式版本号。' >&2
  exit 1
fi
npm run dist -- "$@"
cd dist

appimage_offset() {
  LC_ALL=C readelf -h "$1" | awk -F: '
    /Start of section headers/ {start = $2 + 0}
    /Size of section headers/ {size = $2 + 0}
    /Number of section headers/ {count = $2 + 0}
    END {if (!start || !size || !count) exit 1; printf "%d\n", start + size * count}
  '
}

fix_arm64_appimage() (
  local image=$1 offset tmp needed
  needed=$(patchelf --print-needed "$image") || return 1
  grep -Fxq 'libz.so' <<< "$needed" || return 0
  offset=$(appimage_offset "$image") || return 1
  # 只修补运行时 ELF。SquashFS 必须紧跟在修补后的 ELF 之后。
  [ "$(od -An -tx1 -j "$offset" -N 4 "$image" | tr -d ' \n')" = 68737173 ] || return 1
  tmp=$(mktemp -d .lqd-appimage.XXXXXXXX) || return 1
  trap 'rm -rf "$tmp"' EXIT
  head -c "$offset" "$image" > "$tmp/runtime" &&
    patchelf --replace-needed libz.so libz.so.1 "$tmp/runtime" &&
    [ "$(appimage_offset "$tmp/runtime")" -eq "$(wc -c < "$tmp/runtime")" ] || return 1
  { cat "$tmp/runtime" && tail -c "+$((offset + 1))" "$image"; } > "$tmp/image" &&
    chmod 755 "$tmp/image" &&
    mv -f -- "$tmp/image" "$image"
)

arm_image="LQD_${version}_arm64.AppImage"
if [ -f "$arm_image" ]; then
  fix_arm64_appimage "$arm_image" ||
    { printf '%s\n' 'arm64 AppImage 的运行时修补失败，请检查 patchelf。' >&2; exit 1; }
fi
for asset in "LQD_${version}_"*.{deb,rpm,AppImage}; do
  [ -f "$asset" ] || continue
  sha256sum "$asset" > "$asset.sha256"
done
