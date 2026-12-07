#!/usr/bin/env bash
# Assemble the GitHub Pages artifact in dist/pages.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/dist/pages"
PAGES_URL="${LQD_PAGES_URL:-}"
PAGES_URL="${PAGES_URL%/}"
REPO="${GITHUB_REPOSITORY:-}"
REPO_URL="${REPO:+${GITHUB_SERVER_URL:-https://github.com}/$REPO}"

if ! [[ "$PAGES_URL" =~ ^https://[A-Za-z0-9.-]+(:[0-9]+)?(/[A-Za-z0-9._~/-]*)?$ ]]; then
  echo "请将 LQD_PAGES_URL 设置为此站点的 HTTPS 地址" >&2
  exit 2
fi

mkdir -p "$OUT/assets" "$OUT/downloads"
cp "$ROOT/site/"{index.html,style.css,app.js} "$ROOT/LICENSE" "$OUT/"
cp "$ROOT/gui/build/icon.svg" "$ROOT/docs/screenshots/"{gui-mirror,terminal-tui}.{gif,png} "$OUT/assets/"
"$ROOT/scripts/build.sh"
cp "$ROOT/dist/lqd.sh" "$OUT/downloads/lqd.sh"
(
  cd "$OUT/downloads"
  sha256sum lqd.sh > lqd.sh.sha256
)

# The exact same installer also accepts an explicit mirror override.
{
  head -n 1 "$ROOT/scripts/install.sh"
  printf 'LQD_DOWNLOAD_BASE_URL=${LQD_DOWNLOAD_BASE_URL:-%s/downloads}\n' "$PAGES_URL"
  tail -n +2 "$ROOT/scripts/install.sh"
} > "$OUT/install.sh"
bash -n "$OUT/install.sh"

release='{}'
if [ -n "$REPO" ]; then
  release=$(gh release view --repo "$REPO" --json tagName,url,assets) || release='{}'
fi
config=$(jq -ce --arg pages "$PAGES_URL" --arg repository "$REPO_URL" '
  def asset($pattern):
    first(.assets[]? | select(.state == "uploaded" and (.name | test($pattern))) | .url | select(startswith("https://"))) // null;
  def desktop($arch; $format):
    asset("^LQD_\\d+\\.\\d+\\.\\d+_" + $arch + "\\." + $format + "$")
    // asset("^LQD-linux-" + $arch + "\\." + $format + "$");
  {pagesUrl: $pages, repository: $repository, release:
    (if .tagName then {
      tag: .tagName, url: .url, cli: asset("^lqd\\.sh$"),
      checksum: asset("^lqd\\.sh\\.sha256$"),
      desktop: {
        "deb-amd64": desktop("amd64"; "deb"),
        "deb-arm64": desktop("arm64"; "deb"),
        "rpm-amd64": desktop("x86_64"; "rpm"),
        "rpm-arm64": desktop("aarch64"; "rpm"),
        "appimage-amd64": desktop("(x86_64|x64|amd64)"; "AppImage"),
        "appimage-arm64": desktop("(arm64|aarch64)"; "AppImage")
      }
    } else null end)}
' <<< "$release")
printf 'window.LQD_SITE = %s;\n' "$config" > "$OUT/site-config.js"
touch "$OUT/.nojekyll"
printf 'Pages 已生成：%s\n' "$OUT"
