#!/usr/bin/env bash
# 汇总已构建的桌面安装包、CLI 和本版本的发布说明。
set -euo pipefail

cd "$(dirname "$0")/.."
artifacts=${1:-gui/dist}
tag=${2:-}
./scripts/build.sh
version=$(./dist/lqd.sh version)
version=${version#lqd }
if ! [[ "$version" =~ ^(0|[1-9][0-9]{0,8})\.(0|[1-9][0-9]{0,8})\.(0|[1-9][0-9]{0,8})$ ]] ||
   { [ -n "$tag" ] && [ "$tag" != "v$version" ]; }; then
  printf '发布标签必须与 CLI 版本匹配（v%s）。\n' "$version" >&2
  exit 1
fi

notes=$(awk -v heading="## $version" '
  /^## / { if (found) exit; found = ($0 == heading); next }
  found { print; if (NF) content = 1 }
  END { if (!content) exit 1 }
' CHANGELOG.md) || { printf 'CHANGELOG.md 缺少 %s 的版本日志。\n' "$version" >&2; exit 1; }

assets=()
for suffix in amd64.deb arm64.deb x86_64.rpm aarch64.rpm x86_64.AppImage arm64.AppImage; do
  asset="LQD_${version}_$suffix"
  (cd "$artifacts" && sha256sum -c "$asset.sha256" && test -s "$asset")
  assets+=("$artifacts/$asset" "$artifacts/$asset.sha256")
done

mkdir -p dist/release
cp "${assets[@]}" dist/lqd.sh dist/release/
(
  cd dist/release
  sha256sum lqd.sh > lqd.sh.sha256
  printf '%s\n' "$version" > version.txt
)
{
  printf '## 版本日志\n\n%s\n\n' "$notes"
  cat <<'EOF'
## 安装

- CLI：下载 `lqd.sh`，执行 `bash ./lqd.sh` 打开终端工作区。
- Debian、Ubuntu：下载对应架构的 `.deb`。
- Fedora：下载对应架构的 `.rpm`。
- 其他兼容的 Linux：下载 `.AppImage`，运行 `chmod +x LQD_*.AppImage` 后启动。

桌面包支持 x86-64 和 ARM64，CLI 与桌面包均附 SHA-256 校验文件。
EOF
} > dist/release-notes.md
