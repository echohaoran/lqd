#!/usr/bin/env bash
# LQD 安装模块：AI Agent CLI 与开发环境。
#
# 所有安装都先检测，已存在则跳过。npm 使用用户级前缀。

# 组件清单：key|名称|类型|说明|npm 包（可指定版本）|可执行文件|是否需要node|手动命令
# Grok 在 npmmirror 的 latest 标签仍指向早期 macOS 专用版，因此指定 Linux 兼容版本。
LQD_COMPONENTS='
opencode|OpenCode|agent|开源终端编码 Agent，支持多模型与本地模型|opencode-ai|opencode|1|npm i -g opencode-ai
pi|Pi Agent|agent|Pi 编码 Agent，可接自定义网关|@earendil-works/pi-coding-agent|pi|1|npm i -g @earendil-works/pi-coding-agent
codex|Codex CLI|agent|OpenAI Codex 命令行 Agent|@openai/codex|codex|1|npm i -g @openai/codex
claude|Claude Code|agent|Anthropic Claude Code 命令行 Agent|@anthropic-ai/claude-code|claude|1|npm i -g @anthropic-ai/claude-code
orca|Orca|agent|AI Agent 工作区与桌面终端||orca-ide|0|下载 Orca Linux AppImage
magpie|Magpie|agent|模型网关与 AI Agent 工具（CLI）||magpie|0|下载 Magpie Linux CLI
hermes-agent|Hermes Agent|agent|Nous Research 的个人 AI Agent||hermes|0|参阅 Hermes Agent 官方安装文档
openclaw|OpenClaw|agent|支持多消息平台的个人 AI 助手|openclaw|openclaw|1|npm i -g openclaw
deepseek-harness|DeepSeek Harness|agent|DeepSeek 的本地 Agent 与 Web 界面|@deepseek-ai/dsh|dsh|1|npm i -g @deepseek-ai/dsh
zcode|ZCode|agent|智谱 ZCode 桌面开发环境||zcode|0|下载 ZCode Linux AppImage
grok|Grok Build|agent|Grok 终端编码 Agent|@xai-official/grok@1.0.104|grok|1|npm i -g @xai-official/grok@1.0.104
antigravity|Google Antigravity CLI|agent|Google Antigravity 终端编码 Agent||agy|0|参阅 Google Antigravity CLI 安装文档
prime-agent|Prime Agent|agent|Prime Intellect 的终端编码 Agent||prime-agent|0|参阅 Prime Agent 官方安装文档
qwen-code|Qwen Code|agent|通义千问开源终端编码 Agent|@qwen-code/qwen-code|qwen|1|npm i -g @qwen-code/qwen-code
kimi-code|Kimi Code|agent|月之暗面的终端编码 Agent||kimi|0|参阅 Kimi Code 官方安装文档
codebuddy-code|CodeBuddy Code|agent|腾讯 CodeBuddy 终端编码 Agent|@tencent-ai/codebuddy-code|codebuddy|1|npm i -g @tencent-ai/codebuddy-code
copilot-cli|GitHub Copilot CLI|agent|GitHub Copilot 终端编码 Agent|@github/copilot|copilot|1|npm i -g @github/copilot
kiro|Kiro IDE|ide|AWS 规范驱动开发 IDE||kiro|0|下载 Kiro Linux tar.gz
qoder-cn|Qoder CN IDE|ide|Qoder 国内版 IDE，支持 APT 系统||qoder-cn-ide|0|下载 Qoder CN IDE 的 deb 包并用 APT 安装
zed|Zed|ide|支持 AI Agent 的开源桌面编辑器||zed|0|下载 Zed Linux tar.gz
komi-store|Komi应用商店-Github开源应用推荐|store|Linux amd64 AppImage||komi-store|0|下载 Komi Store Linux AppImage
spark-store|星火应用商店-常见国内应用推荐|store|APT 系统，支持 amd64、arm64||spark-store|0|从 Gitee 下载星火商店并用 APT 安装
node|Node.js LTS|dev|JavaScript 运行时，npm Agent CLI 的依赖||node|0|通过 Node.js 镜像或发行版包管理器安装
python|Python 3|dev|Python 3 与 pip、venv||python3|0|apt install python3 python3-pip python3-venv
rust|Rust|dev|Rust 工具链（rustup + cargo）||cargo|0|curl https://sh.rustup.rs -sSf | sh -s -- -y
go|Go|dev|Go 语言工具链||go|0|下载官方 tarball 解压到 ~/.local
git|Git|dev|版本控制||git|0|apt install git
docker|Docker|dev|容器运行时与 compose 插件||docker|0|按官方文档安装 docker-ce
build-essential|编译工具链|tool|gcc、make 等基础编译依赖||gcc|0|apt install build-essential
'

# 按 key 取组件字段
comp_field() {
  local key=$1 idx=$2
  printf '%s\n' "$LQD_COMPONENTS" | awk -F'|' -v k="$key" -v i="$idx" '$1==k{print $i; exit}'
}

comp_exists() {
  printf '%s\n' "$LQD_COMPONENTS" | awk -F'|' -v k="$1" '$1==k{f=1} END{exit !f}'
}

# 查询包状态和版本，避免启动 GUI 或把残留配置识别为已安装。
_deb_version() {
  has dpkg-query || return 1
  dpkg-query -W -f='${db:Status-Status}\t${Version}\n' "$1" 2>/dev/null |
    awk -F '\t' '$1 == "installed" { print $2; found = 1 } END { exit !found }'
}

comp_version() {
  local bin=$1
  case "$bin" in
    spark-store|qoder-cn-ide) _deb_version "$bin"; return ;;
    orca-ide|komi-store|zcode|kiro|zed) return 0 ;; # 版本探测不启动桌面应用。
  esac
  has "$bin" || return 1
  case "$bin" in
    node)   node --version 2>/dev/null ;;
    python3) python3 --version 2>/dev/null ;;
    go)     go version 2>/dev/null | awk '{print $3}' ;;
    *)      "$bin" --version 2>/dev/null | head -1 ;;
  esac
}

comp_installed() {
  local bin
  case "$1" in
    node) _node_ready; return ;;
    spark-store) _deb_version spark-store >/dev/null; return ;;
    qoder-cn) _deb_version qoder-cn-ide >/dev/null; return ;;
  esac
  bin=$(comp_field "$1" 6)
  [ -n "$bin" ] && { has "$bin" || [ -x "$HOME/.local/bin/$bin" ]; }
}

# ---------- 各组件安装 ----------

_download() {
  curl -fsSL --proto '=https' --proto-redir '=https' --connect-timeout 8 --max-time 600 "$@"
}

_verify_sha256() {
  local actual
  actual=$(sha256sum < "$1") || return 1
  [ "${actual%% *}" = "$2" ]
}

_get_verified() {
  local output=$1 sha=$2 source
  shift 2
  for source in "$@"; do
    [ -n "$source" ] || continue
    case "$source" in
      https://*) _download -o "$output" "$source" || continue ;;
      *) [ -f "$source" ] && cp "$source" "$output" || continue ;;
    esac
    if _verify_sha256 "$output" "$sha"; then return 0; fi
    warn "下载文件 SHA-256 校验失败，尝试下一个来源"
  done
  err "所有下载来源均未提供通过校验的文件"
  return 1
}

_get_release() {
  local output=$1 key=$2 version=$3 sha=$4
  shift 4
  local relative="$key/$version/${output##*/}"
  _get_verified "$output" "$sha" \
    "${LQD_RELEASE_DIR:+${LQD_RELEASE_DIR%/}/$relative}" \
    "${LQD_RELEASE_BASE_URL:+${LQD_RELEASE_BASE_URL%/}/$relative}" \
    "$@"
}

_install_binary() (
  local key=$1 bin=$2 version=$3 asset=$4 sha=$5 member=$6
  shift 6
  local tmp executable receipt="$HOME/.local/share/lqd/binaries"
  mkdir -p "$HOME/.local/bin" "$receipt" || return 1
  tmp=$(mktemp -d "$HOME/.local/bin/.lqd.XXXXXXXX") || return 1
  trap 'rm -rf "$tmp"' EXIT
  executable="$tmp/$asset"
  _get_release "$executable" "$key" "$version" "$sha" "$@" || return 1
  if [ -n "$member" ]; then
    tar -xOzf "$executable" "$member" > "$tmp/executable" || return 1
    executable="$tmp/executable"
  fi
  sha256sum < "$executable" > "$tmp/sha256" &&
    chmod 755 "$executable" &&
    mv -f "$tmp/sha256" "$receipt/$key.sha256" &&
    mv -f "$executable" "$HOME/.local/bin/$bin"
)

_install_release() {
  local key=$1 bin=$2 version=$3 asset=$4 sha=$5 repo=$6 upstream=${7:-} member=${8:-}
  local url="https://github.com/$repo/releases/download/$version/$asset"
  local mirror="${LQD_GITHUB_MIRROR-https://gh-proxy.com}"
  _install_binary "$key" "$bin" "$version" "$asset" "$sha" "$member" \
    "$upstream" "${mirror:+${mirror%/}/$url}" "$url"
}

# 原样安装的发布文件可直接校验，兼容还没有安装记录的旧版本。
_binary_release_sha() {
  case "$1:$LQD_ARCH" in
    orca:amd64) printf '%s\n' d3fcce252ed6c708f08bcd057f45a2e14e00b375461fab5f389b7ff20694b053 ;;
    orca:arm64) printf '%s\n' bec7273b279b51d3df6e095027e3ed1f245a90bcd149a5c55a953ad4f4a3aae0 ;;
    magpie:amd64) printf '%s\n' 03f6effec4a192a3b9c08e3c8be1ec0a89bfa618cb87c915ae4fc8240f6cd9b7 ;;
    magpie:arm64) printf '%s\n' 37456e822d6ffa6d1611c999ca75e3b8d089bc21a99888de475824bcb846b9eb ;;
    zcode:amd64) printf '%s\n' 50b4ef19ddc6dde1936a27be52810441b07c225ef3bd3c05e790ca399a5d7568 ;;
    zcode:arm64) printf '%s\n' 62630cbe10b4d3fbe4319ad2072ff9da1492af0a17dc452a710d7480f5fd05d4 ;;
    komi-store:amd64) printf '%s\n' 0244dcc248119a314d9a081ec6fcd806b6bdb4362c569c83e4aac0d77a33846b ;;
    *) return 1 ;;
  esac
}

_install_orca() {
  local asset sha
  case "$LQD_ARCH" in
    amd64) asset=orca-linux.AppImage ;;
    arm64) asset=orca-linux-arm64.AppImage ;;
    *) err "Orca 暂无适用于 $LQD_ARCH 的 Linux 产物"; return 1 ;;
  esac
  sha=$(_binary_release_sha orca)
  _install_release orca orca-ide v1.4.294 "$asset" "$sha" stablyai/orca
}

_install_magpie() {
  local sha version=v0.1.5867 asset="magpie-cli-linux-$LQD_ARCH"
  sha=$(_binary_release_sha magpie) || { err "Magpie 暂无适用于 $LQD_ARCH 的 Linux 产物"; return 1; }
  _install_release magpie magpie "$version" "$asset" "$sha" yetone/magpie-releases \
    "https://usemagpie.ai/files/$version/$asset"
}

_install_hermes_agent() (
  local version=v0.23.6 commit=a6d60eda2aa6d0bf59189a79647ca8e35600a141
  local sha=8d965a522cc93defb2690c3928591fb0a2a8b85e8ed727efe385cf868a89068a
  local url="https://raw.githubusercontent.com/NousResearch/hermes-agent/$version/scripts/install.sh"
  local mirror="${LQD_GITHUB_MIRROR-https://gh-proxy.com}"
  local repo=https://cnb.cool/hermesagent-cn/hermes-agent-cn-mirror.git
  local tmp mirror_commit
  tmp=$(mktemp -d) || return 1
  trap 'rm -rf "$tmp"' EXIT
  _get_release "$tmp/install.sh" hermes-agent "$version" "$sha" \
    "${mirror:+${mirror%/}/$url}" "$url" || return 1

  if [ -z "${HERMES_REPO_URL:-}" ] && has git; then
    mirror_commit=$(GIT_TERMINAL_PROMPT=0 git -c http.lowSpeedLimit=1 -c http.lowSpeedTime=8 \
      ls-remote "$repo" "refs/tags/$version^{}" 2>/dev/null | awk 'NR == 1 {print $1}')
    if [ "$mirror_commit" = "$commit" ]; then
      export HERMES_REPO_URL="$repo"
    fi
  fi
  HERMES_WEB_BUILD_LIGHT="${HERMES_WEB_BUILD_LIGHT:-1}" \
    bash "$tmp/install.sh" --commit "$commit" --non-interactive --skip-browser --skip-computer-use
)

_install_zcode() {
  local version=4.1.2 arch sha asset
  case "$LQD_ARCH" in
    amd64) arch=x64 ;;
    arm64) arch=arm64 ;;
    *) err "ZCode 暂无适用于 $LQD_ARCH 的 Linux AppImage"; return 1 ;;
  esac
  if [ "$LQD_LIBC" = musl ]; then
    err "ZCode 的 Linux AppImage 需要 glibc"
    return 1
  fi
  sha=$(_binary_release_sha zcode)
  asset="ZCode-$version-linux-$arch.AppImage"
  _install_binary zcode zcode "$version" "$asset" "$sha" '' \
    "https://cdn-zcode.z.ai/zcode/electron/releases/$version/linux-$arch/$asset"
}

_install_antigravity() {
  local version=1.5.25 build=4542227695927296 suffix='' platform asset sha
  if [ "$LQD_LIBC" = musl ]; then suffix=_musl; fi
  # 先按 Google 清单验证 SHA-512，再记录产物的 SHA-256。
  case "$LQD_ARCH$suffix" in
    amd64) platform=linux-x64; asset=cli_linux_x64.tar.gz
      sha=1b46028b579c9e14ddff352caa5d921a4e9c6bd81cdfa936ab4c48ec5c217210 ;;
    arm64) platform=linux-arm; asset=cli_linux_arm64.tar.gz
      sha=b0b2245872d8d1663d62567ecb8c58138c92597aca8ebaabcdfa30b03bfb9115 ;;
    amd64_musl) platform=linux-x64-musl; asset=cli_linux_x64_musl.tar.gz
      sha=e8f5894f3bc78d8139da53113110761cd3426aa85362f4e68d8c1b9991df9a9f ;;
    arm64_musl) platform=linux-arm-musl; asset=cli_linux_arm64_musl.tar.gz
      sha=85683f699b605ee5a1866b9e762e1f58bbe692e2cf46db9fcb5a0d7ae3397917 ;;
    *) err "Antigravity 暂无适用于 $LQD_ARCH 的 Linux CLI"; return 1 ;;
  esac
  _install_binary antigravity agy "$version" "$asset" "$sha" antigravity \
    "https://storage.googleapis.com/antigravity-public/antigravity-cli/$version-$build/$platform/$asset"
}

_install_prime_agent() (
  local version=0.10.7 arch sha uv_arch uv_sha uv_version=0.13.13
  local tmp asset uv_asset url mirror="${LQD_GITHUB_MIRROR-https://gh-proxy.com}"
  case "$LQD_ARCH" in
    amd64) arch=x64; uv_arch=x86_64
      sha=a14141f82aebc88c98f0bc9c78a3def758c5c9d8851acdddcacae1ea337bd600
      uv_sha=f5721ccf97321af0b405ca7d615a830a332848e3dfb293bcd93e95c829ab37a9 ;;
    arm64) arch=arm64; uv_arch=aarch64
      sha=2fdaff57954552d3d638b6ca5fc832af7b336aed1b34a680758844cf93203167
      uv_sha=0fde2c32458c8679c6abfd391a99a3c313527d777859ac2331aa9882bff0aa9e ;;
    *) err "Prime Agent 暂无适用于 $LQD_ARCH 的 Linux 产物"; return 1 ;;
  esac
  if [ "$LQD_LIBC" = musl ]; then
    err "Prime Agent 的 Linux 产物需要 glibc"
    return 1
  fi

  tmp=$(mktemp -d) || return 1
  trap 'rm -rf "$tmp"' EXIT
  asset="prime-agent-$version-linux-$arch.tar.gz"
  url="https://github.com/PrimeIntellect-ai/prime-agent/releases/download/v$version/$asset"
  _get_release "$tmp/$asset" prime-agent "v$version" "$sha" \
    "${mirror:+${mirror%/}/$url}" "$url" || return 1

  if ! uv --version >/dev/null 2>&1; then
    uv_asset="uv-$uv_arch-unknown-linux-gnu"
    _install_release uv uv "$uv_version" "$uv_asset.tar.gz" "$uv_sha" astral-sh/uv '' \
      "$uv_asset/uv" || return 1
  fi
  # 上游内核用 uv 安装 Python 和依赖。保留用户已有的镜像配置。
  export UV_DEFAULT_INDEX="${UV_DEFAULT_INDEX:-${UV_INDEX_URL:-https://mirrors.aliyun.com/pypi/simple/}}"
  if [ -z "${UV_PYTHON_INSTALL_MIRROR:-}" ] && [ -n "$mirror" ]; then
    export UV_PYTHON_INSTALL_MIRROR="${mirror%/}/https://github.com/astral-sh/python-build-standalone/releases/download"
  fi
  tar -xOzf "$tmp/$asset" install.sh > "$tmp/install.sh" &&
    PRIME_AGENT_RUST_PREFIX="$HOME/.local" sh "$tmp/install.sh" --archive "$tmp/$asset"
)

_install_kimi_code() (
  local version=2.9.0 arch sha asset
  local config="${KIMI_CODE_HOME:-$HOME/.kimi-code}"
  case "$LQD_ARCH" in
    amd64) arch=x64; sha=ceded3b294c2a7a7d2ae5d18e09020925286e96b3debb4ab3e70618261e10d92 ;;
    arm64) arch=arm64; sha=768a9ebd4cbc11cdb91a2beb396a06ebe8b68dc74b780e497a3ed06dc6d43f31 ;;
    *) err "Kimi Code 暂无适用于 $LQD_ARCH 的 Linux 产物"; return 1 ;;
  esac
  # 与 Kimi 国内安装器一致，保留已有地区选择。
  if [ ! -e "$config/region" ] && [ ! -L "$config/region" ]; then
    mkdir -p "$config" &&
      (set -o noclobber; printf '%s\n' mainland-cn > "$config/region") || return 1
  fi
  if [ "$LQD_LIBC" = musl ]; then
    _install_npm @moonshot-ai/kimi-code kimi
  else
    # 从国内分发站下载的归档已用 Kimi 官方清单校验其中的二进制。
    asset="kimi-code-linux-$arch.tar.gz"
    _install_binary kimi-code kimi "$version" "$asset" "$sha" kimi \
      "https://code.kimi.com/kimi-code/binaries/$version/$asset"
  fi
)

_install_app_tree() (
  local key=$1 version=$2 asset=$3 sha=$4 root=$5 launcher=$6 executable=$7
  shift 7
  local tmp
  local apps="$HOME/.local/share/lqd/apps"
  local bin="$HOME/.local/bin"
  local destination="$key-$version"
  mkdir -p "$apps" "$bin" || return 1
  tmp=$(mktemp -d "$apps/.$key.XXXXXXXX") || return 1
  trap 'rm -rf "$tmp"' EXIT
  _get_release "$tmp/$asset" "$key" "$version" "$sha" "$@" &&
    tar -xzf "$tmp/$asset" -C "$tmp" &&
    [ -x "$tmp/$root/$launcher" ] &&
    [ -x "$tmp/$root/$executable" ] || return 1

  # 同版本的完整目录可以复用，链接指向同一用户目录内的应用。
  if [ ! -d "$apps/$destination" ]; then
    mv "$tmp/$root" "$tmp/$destination" || return 1
    mv -n "$tmp/$destination" "$apps/" || [ -d "$apps/$destination" ] || return 1
  fi
  [ -x "$apps/$destination/$launcher" ] &&
    [ -x "$apps/$destination/$executable" ] &&
    mkdir "$tmp/bin" &&
    ln -s "../share/lqd/apps/$destination/$launcher" "$tmp/bin/$key" &&
    mv -f "$tmp/bin/$key" "$bin/"
)

_install_kiro() {
  local version=1.6.42 arch sha asset
  # AWS 发布的 tar.gz 已核对同目录签名，再记录 SHA-256。
  case "$LQD_ARCH" in
    amd64) arch=x64; sha=7e01892f0a390bf2378d2e5db437e60fb56c1a29636d819823fd8219571850af ;;
    arm64) arch=arm64; sha=95b90de19342a17c1e130a9fd3febd969853ea668c04c29bef1ef23657c38c5b ;;
    *) err "Kiro IDE 暂无适用于 $LQD_ARCH 的 Linux 产物"; return 1 ;;
  esac
  if [ "$LQD_LIBC" = musl ]; then
    err "Kiro IDE 的 Linux 产物需要 glibc"
    return 1
  fi
  asset="kiro-ide-$version-stable-linux-$arch.tar.gz"
  _install_app_tree kiro "$version" "$asset" "$sha" Kiro bin/kiro kiro \
    "https://prod.download.desktop.kiro.dev/releases/stable/linux-$arch/signed/$version/tar/$asset"
}

_install_zed() {
  local version=v1.31.0 arch sha asset url mirror="${LQD_GITHUB_MIRROR-https://gh-proxy.com}"
  case "$LQD_ARCH" in
    amd64) arch=x86_64; sha=24c3e7d00b06271e9f20d71f4b9bff9809e6a02d84f4dc28c32f9aa89c322bb7 ;;
    arm64) arch=aarch64; sha=5b211035b3f3cfa699f863bde3af0f84be53ade1be983512a9bc19247035d89a ;;
    *) err "Zed 暂无适用于 $LQD_ARCH 的 Linux 产物"; return 1 ;;
  esac
  if [ "$LQD_LIBC" = musl ]; then
    err "Zed 的 Linux 产物需要 glibc"
    return 1
  fi
  asset="zed-linux-$arch.tar.gz"
  url="https://github.com/zed-industries/zed/releases/download/$version/$asset"
  _install_app_tree zed "$version" "$asset" "$sha" zed.app bin/zed libexec/zed-editor \
    "${mirror:+${mirror%/}/$url}" "$url"
}

_install_deb() (
  local key=$1 version=$2 asset=$3 sha=$4 tmp
  shift 4
  tmp=$(mktemp -d) || return 1
  trap 'rm -rf "$tmp"' EXIT
  _get_release "$tmp/$asset" "$key" "$version" "$sha" "$@" &&
    chmod 755 "$tmp" &&
    chmod 644 "$tmp/$asset" &&
    pm_install "$tmp/$asset"
)

_install_qoder_cn() {
  if [ "$LQD_PM" != apt ]; then
    err "Qoder CN IDE 需要 APT 安装上游 deb 包"
    return 1
  fi
  local version=1.43.0 sha object asset="qoder-cn-ide_$LQD_ARCH.deb"
  # OSS 的 versionId 保留已校验的对象，latest 路径仍可由上游更新。
  case "$LQD_ARCH" in
    amd64)
      object=CAEQcBiBgMCulZL8kRoiIGU4YTUxZDkwNzg1ZjQyMGY4YWY4MGNhM2UzN2M2MWRl
      sha=4c1885938fbb357289382a5e8ef9c55c4afc6b5b503da45f9bf7227ca83f8447 ;;
    arm64)
      object=CAEQcBiBgMDW6JD8kRoiIDU3OGY2ZGRjYzBmMzRiMjM4NzdlN2EyYWI1NDM4YmRm
      sha=eea21c4d7555f42f27b834b99ab1833d7cfdbdd85d647799a4c2e0f06a4af743 ;;
    *) err "LQD 的 Qoder CN IDE 安装支持 Linux amd64 和 arm64"; return 1 ;;
  esac
  _install_deb qoder-cn "$version" "$asset" "$sha" \
    "https://qoder-ide-cn.oss-cn-hangzhou.aliyuncs.com/qoder/release/lastest/$asset?versionId=$object"
}

_install_komi_store() {
  local sha
  if ! sha=$(_binary_release_sha komi-store); then
    err "Komi 应用商店目前只发布 Linux amd64 安装包"
    return 1
  fi
  _install_release komi-store komi-store v1.9.4 Komi-Store-x86_64.AppImage \
    "$sha" komi-store/komi-store
}

_install_spark_store() {
  if [ "$LQD_PM" != apt ]; then
    err "星火应用商店需要 APT 安装上游 deb 包"
    return 1
  fi
  local sha version=5.3.6
  local asset="spark-store_${version}_${LQD_ARCH}.deb"
  # 从星火 Gitee 正式发布下载并记录的 SHA-256。
  case "$LQD_ARCH" in
    amd64) sha=44b1f755ab189930b3ac46b1ac4cc778ad0b92fc4e1ef0ef8058df7a53ab72d9 ;;
    arm64) sha=00ea0647db301721f8a46b8279a7c2eab4dc7a5099c381a18d95c8234a96acc8 ;;
    *) err "LQD 的星火应用商店安装支持 Linux amd64 和 arm64"; return 1 ;;
  esac
  _install_deb spark-store "$version" "$asset" "$sha" \
    "https://gitee.com/spark-store-project/spark-store/releases/download/$version/$asset"
}

_node_ready() {
  has npm && has node || return 1
  local major minor rest
  IFS=. read -r major minor rest <<< "$(node --version 2>/dev/null)"
  [[ ${major#v} =~ ^[0-9]+$ && $minor =~ ^[0-9]+$ ]] || return 1
  major=${major#v}
  case "${1:-}" in
    openclaw) (( (major == 24 && minor >= 16) || (major == 26 && minor >= 1) || major > 26 )) ;;
    dsh)      (( major > 24 || (major == 24 && minor >= 9) )) ;;
    *)        (( major > 22 || (major == 22 && minor >= 19) )) ;;
  esac
}

_install_node_tar() (
  local arch base tmp sums sha asset channel="${1:-latest-v24.x}"
  case "$LQD_ARCH" in
    amd64) arch=x64 ;;
    arm64) arch=arm64 ;;
    *) err "Node.js 镜像暂无适用于 $LQD_ARCH 的 Linux 产物"; return 1 ;;
  esac
  base="${LQD_NODE_MIRROR:-https://npmmirror.com/mirrors/node}"
  tmp=$(mktemp -d) || return 1
  trap 'rm -rf "$tmp"' EXIT
  sums=$(_download "${base%/}/$channel/SHASUMS256.txt") || return 1
  read -r sha asset <<< "$(printf '%s\n' "$sums" | awk -v arch="$arch" '$2 ~ ("^node-v24\\.[0-9]+\\.[0-9]+-linux-" arch "\\.tar\\.gz$") {print $1, $2; exit}')"
  [ -n "$asset" ] || { err "Node.js 镜像缺少 $arch 校验记录"; return 1; }
  local version="${asset%-linux-*}"
  _get_verified "$tmp/$asset" "$sha" "${base%/}/${version#node-}/$asset" || return 1
  tar -xzf "$tmp/$asset" -C "$tmp" &&
    mkdir -p "$HOME/.local/node" &&
    cp -Rp "$tmp/${asset%.tar.gz}/." "$HOME/.local/node/"
)

_install_node() {
  local bin="${1:-}" channel='' requirement='22.19 或更新版本'
  _node_ready "$bin" && return 0
  case "$bin" in
    # 镜像的 latest-v24.x 别名可能落后于 npm 包的 engines 要求。
    openclaw) channel=v24.23.0; requirement='24.16–24.x 或 26.1 及以上' ;;
    dsh)      channel=v24.23.0; requirement='24.9 或更新版本' ;;
  esac
  step "安装 Node.js LTS"
  if [ "$LQD_LIBC" = "musl" ] || [ "$LQD_PM" = "apk" ]; then
    pm_install nodejs npm || return 1
  else
    _install_node_tar "$channel" || return 1
    export PATH="$HOME/.local/node/bin:$PATH"
    info "Node.js 已安装到 ~/.local/node/bin，请将该目录加入 PATH"
  fi
  _node_ready "$bin" || { err "此组件需要 Node.js $requirement 以及 npm"; return 1; }
}

_install_python() {
  if has python3; then return 0; fi
  step "安装 Python 3"
  case "$LQD_PM" in
    apt)    pm_install python3 python3-pip python3-venv ;;
    dnf|yum) pm_install python3 python3-pip ;;
    pacman) pm_install python python-pip ;;
    apk)    pm_install python3 py3-pip ;;
    zypper) pm_install python3 python3-pip ;;
    *) err "包管理器不支持 Python 安装"; return 1 ;;
  esac
  has python3
}

_install_rust() {
  if has cargo; then return 0; fi
  step "安装 Rust"
  if ! has curl; then err "需要 curl"; return 1; fi
  (
    local arch libc=gnu base tmp url sha
    case "$LQD_ARCH" in
      amd64) arch=x86_64 ;;
      arm64) arch=aarch64 ;;
      *) err "Rust 暂无适用于 $LQD_ARCH 的镜像安装器"; return 1 ;;
    esac
    if [ "$LQD_LIBC" = "musl" ] || [ "$LQD_PM" = "apk" ]; then libc=musl; fi
    base="${RUSTUP_DIST_SERVER:-https://mirrors.ustc.edu.cn/rust-static}"
    url="${base%/}/rustup/dist/$arch-unknown-linux-$libc/rustup-init"
    tmp=$(mktemp -d) || return 1
    trap 'rm -rf "$tmp"' EXIT
    sha=$(_download "$url.sha256") || return 1
    _get_verified "$tmp/rustup-init" "${sha%% *}" "$url" &&
      chmod +x "$tmp/rustup-init" &&
      RUSTUP_DIST_SERVER="$base" RUSTUP_UPDATE_ROOT="${RUSTUP_UPDATE_ROOT:-${base%/}/rustup}" \
        "$tmp/rustup-init" -y --no-modify-path
  ) || return 1
  # 加入当前会话 PATH
  [ -f "$HOME/.cargo/env" ] && . "$HOME/.cargo/env"
  export PATH="$HOME/.cargo/bin:$PATH"
  info "Rust 已安装到 ~/.cargo，请把 ~/.cargo/bin 加入 PATH"
  has cargo
}

_install_go() {
  if has go; then return 0; fi
  step "安装 Go"
  local sha asset="go1.23.4.linux-${LQD_ARCH}.tar.gz"
  case "$LQD_ARCH" in
    amd64) sha=6924efde5de86fe277676e929dc9917d466efa02fb934197bc2eba35d5680971 ;;
    arm64) sha=16e5017863a7f6071363782b1b8042eb12c6ca4f4cd71528b2123f0a1275b13e ;;
    *) err "Go 暂无适用于 $LQD_ARCH 的镜像产物"; return 1 ;;
  esac
  (
    local tmp base="${LQD_GO_MIRROR:-https://mirrors.aliyun.com/golang}"
    tmp=$(mktemp -d) || return 1
    trap 'rm -rf "$tmp"' EXIT
    _get_verified "$tmp/$asset" "$sha" "${base%/}/$asset" "https://go.dev/dl/$asset" &&
      mkdir -p "$HOME/.local" &&
      tar -xzf "$tmp/$asset" -C "$HOME/.local"
  ) || return 1
  export PATH="$HOME/.local/go/bin:$PATH"
  info "Go 已解压到 ~/.local/go，请把 ~/.local/go/bin 加入 PATH"
  has go
}

_install_docker() {
  if has docker; then return 0; fi
  step "安装 Docker"
  (
    local tmp source="${LQD_DOCKER_INSTALLER:-https://get.docker.com}"
    tmp=$(mktemp -d) || return 1
    trap 'rm -rf "$tmp"' EXIT
    case "$source" in
      https://*) _download -o "$tmp/docker-install.sh" "$source" || return 1 ;;
      *) cp "$source" "$tmp/docker-install.sh" || return 1 ;;
    esac
    priv sh "$tmp/docker-install.sh" --mirror Aliyun
  ) || return 1
  has docker
}

_install_system_pkg() {
  local key=$1
  step "安装 $key"
  if [ "$key" = "build-essential" ]; then
    case "$LQD_PM" in
      dnf|yum|zypper) pm_install gcc gcc-c++ make; return ;;
      pacman) pm_install base-devel; return ;;
      apk) pm_install build-base; return ;;
    esac
  fi
  pm_install "$key"
}

_install_npm() {
  local pkg=$1 bin=$2 allow='' script_config
  local -a script_args=()
  _install_node "$bin" || return 1
  case "$bin" in
    openclaw) allow=openclaw,esbuild,protobufjs ;;
    dsh)      allow=@deepseek-ai/dsh-subprocess-local,koffi,node-pty,protobufjs ;;
    grok)     allow=@xai-official/grok ;;
    kimi)     allow=@moonshot-ai/kimi-code ;;
  esac
  # 新版 npm 需要显式允许全局安装脚本，旧版不识别该选项。
  if [ -n "$allow" ] && script_config=$(npm config get allow-scripts 2>/dev/null) &&
     [ "$script_config" != undefined ]; then
    script_args=(--allow-scripts="$allow")
  fi
  step "npm 安装 $pkg"
  local prefix="$HOME/.local"
  export npm_config_registry="${LQD_NPM_REGISTRY:-${npm_config_registry:-https://registry.npmmirror.com}}"
  npm install -g --prefix "$prefix" "${script_args[@]}" "$pkg" 2>&1 | tail -3 || return 1
  if [ -x "$prefix/bin/$bin" ]; then
    case ":$PATH:" in
      *":$prefix/bin:"*) ;;
      *) export PATH="$prefix/bin:$PATH" ;;
    esac
    info "已装到 $prefix/bin，请确认它在 PATH 中"
    return 0
  fi
  return 1
}

# 安装单个组件
install_one() {
  local key=$1
  if ! comp_exists "$key"; then
    err "未知组件：$key"
    return 1
  fi

  local name bin needs_node manual
  name=$(comp_field "$key" 2)
  bin=$(comp_field "$key" 6)
  needs_node=$(comp_field "$key" 7)
  manual=$(comp_field "$key" 8)

  if comp_installed "$key"; then
    local v
    v=$(comp_version "$bin")
    emit step skipped "$name 已安装${v:+ ($v)}"
    return 0
  fi

  if [ "${LQD_DRY_RUN:-0}" = "1" ]; then
    emit step skipped "（演练）将安装 $name"
    return 0
  fi

  emit step step "安装 $name"
  local rc=1
  case "$key" in
    node)   _install_node; rc=$? ;;
    python) _install_python; rc=$? ;;
    rust)   _install_rust; rc=$? ;;
    go)     _install_go; rc=$? ;;
    docker) _install_docker; rc=$? ;;
    orca)   _install_orca; rc=$? ;;
    magpie) _install_magpie; rc=$? ;;
    hermes-agent) _install_hermes_agent; rc=$? ;;
    zcode) _install_zcode; rc=$? ;;
    antigravity) _install_antigravity; rc=$? ;;
    prime-agent) _install_prime_agent; rc=$? ;;
    kimi-code) _install_kimi_code; rc=$? ;;
    kiro) _install_kiro; rc=$? ;;
    qoder-cn) _install_qoder_cn; rc=$? ;;
    zed) _install_zed; rc=$? ;;
    komi-store) _install_komi_store; rc=$? ;;
    spark-store) _install_spark_store; rc=$? ;;
    git|build-essential) _install_system_pkg "$key"; rc=$? ;;
    *)
      if [ "$needs_node" = "1" ]; then
        _install_npm "$(comp_field "$key" 5)" "$bin"; rc=$?
      else
        err "没有为 $key 配置安装方法"
        rc=1
      fi
      ;;
  esac

  if [ $rc -ne 0 ] || ! comp_installed "$key"; then
    err "$name 安装失败${manual:+，可手动执行：$manual}"
    return 1
  fi

  local v
  v=$(comp_version "$bin")
  ok "$name 安装完成${v:+ ($v)}"
  return 0
}

# 批量安装，汇总结果
install_many() {
  local -a keys=("$@")
  local okc=0 failc=0 k
  for k in "${keys[@]}"; do
    if install_one "$k"; then
      okc=$((okc + 1))
    else
      failc=$((failc + 1))
    fi
  done
  [ "$failc" -eq 0 ]
}
