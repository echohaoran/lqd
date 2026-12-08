#!/usr/bin/env bash
# LQD 安装模块：AI Agent CLI 与开发环境。
#
# 所有安装都先检测，已存在则跳过。npm 使用用户级前缀。

# 组件清单：key|名称|类型|说明|npm 包（可指定版本）|可执行文件|是否需要node|手动命令
# Grok 在 npmmirror 的 latest 标签仍指向早期 macOS 专用版，因此指定 Linux 兼容版本。
LQD_COMPONENTS='
opencode|OpenCode|agent|开源终端编程助手，支持本地模型|opencode-ai|opencode|1|npm i -g opencode-ai
pi|Pi Agent|agent|轻量终端编程助手，可接自定义网关|@earendil-works/pi-coding-agent|pi|1|npm i -g @earendil-works/pi-coding-agent
codex|Codex CLI|agent|用 OpenAI 模型读写代码、运行测试|@openai/codex|codex|1|npm i -g @openai/codex
claude|Claude Code|agent|在终端用 Claude 理解和修改代码|@anthropic-ai/claude-code|claude|1|npm i -g @anthropic-ai/claude-code
orca|Orca|agent|在桌面集中管理终端和多个编程 Agent||orca-ide|0|下载 Orca Linux AppImage
magpie|Magpie|agent|统一接入多家模型，并在命令行调用||magpie|0|下载 Magpie Linux CLI
hermes-agent|Hermes Agent|agent|带记忆的个人助手，可复用任务技能||hermes|0|参阅 Hermes Agent 官方安装文档
openclaw|OpenClaw|agent|通过聊天平台调用自托管个人助手|openclaw|openclaw|1|npm i -g openclaw
deepseek-harness|DeepSeek Harness|agent|在本地网页或终端使用 DeepSeek 助手|@deepseek-ai/dsh|dsh|1|npm i -g @deepseek-ai/dsh
grok|Grok Build|agent|用 Grok 在终端写代码和调试|@xai-official/grok@1.0.104|grok|1|npm i -g @xai-official/grok@1.0.104
antigravity|Google Antigravity CLI|agent|在终端用 Google 的 AI 开发助手||agy|0|参阅 Google Antigravity CLI 安装文档
prime-agent|Prime Agent|agent|在终端使用 Prime Intellect 的编程助手||prime-agent|0|参阅 Prime Agent 官方安装文档
qwen-code|Qwen Code|agent|用通义千问在终端编写和调试代码|@qwen-code/qwen-code|qwen|1|npm i -g @qwen-code/qwen-code
kimi-code|Kimi Code|agent|用 Kimi 在终端阅读代码库和修改文件||kimi|0|参阅 Kimi Code 官方安装文档
codebuddy-code|CodeBuddy Code|agent|腾讯的终端编程助手，可生成和修改代码|@tencent-ai/codebuddy-code|codebuddy|1|npm i -g @tencent-ai/codebuddy-code
copilot-cli|GitHub Copilot CLI|agent|在终端向 Copilot 提问并协作改代码|@github/copilot|copilot|1|npm i -g @github/copilot
muse-cli|Muse CLI|agent|用 Meta Muse 在终端编写代码和运行测试||muse|0|参阅 Meta Muse Code 官方安装文档
zcode|ZCode|ide|智谱桌面开发环境，集成 AI 编程助手||zcode|0|下载 ZCode Linux AppImage
kiro|Kiro IDE|ide|把需求拆成设计文档和开发任务||kiro|0|下载 Kiro Linux tar.gz
qoder-cn|Qoder CN IDE|ide|面向国内用户的 AI 编程 IDE||qoder-cn-ide|0|下载 Qoder CN IDE 的 deb 包并用 APT 安装
zed|Zed|ide|开源代码编辑器，支持 AI 辅助和多人协作||zed|0|下载 Zed Linux tar.gz
workbuddy|WorkBuddy|office|腾讯桌面助手，可整理文件和执行办公任务||workbuddy|0|下载腾讯官方 WorkBuddy Linux 软件包
komi-store|Komi应用商店-Github开源应用推荐|store|浏览和安装精选 GitHub 开源应用||komi-store|0|下载 Komi Store Linux AppImage
spark-store|星火应用商店-常见国内应用推荐|store|查找和安装常见国产及 Linux 应用||spark-store|0|从 Gitee 下载星火商店并用 APT 安装
edge|Microsoft Edge|browser|支持微软账号同步、垂直标签和侧栏||microsoft-edge-stable|0|参阅 Microsoft Edge 官方下载页
chrome|Google Chrome|browser|支持 Google 账号同步和 Chrome 扩展||google-chrome-stable|0|参阅 Google Chrome 官方下载页
chromium|Chromium|browser|开源 Chromium 浏览器，支持 Chrome 扩展||chromium|0|使用发行版软件仓库
zen|Zen Browser|browser|基于 Firefox，提供工作区和分屏浏览||zen|0|参阅 Zen Browser 官方下载页
firefox|Mozilla Firefox|browser|开源浏览器，支持扩展和跟踪保护||firefox|0|使用发行版软件仓库
rime|RIME 中文输入法|input|按桌面推荐输入法框架，自动安装雾凇拼音||rime|0|lqd rime install
kitty|Kitty|shell|GPU 加速终端，支持标签页、分屏和图像||kitty|0|使用发行版软件仓库
ghostty|Ghostty|shell|原生界面的 GPU 加速终端，支持标签页和分屏||ghostty|0|下载 Ghostty Linux AppImage
alacritty|Alacritty|shell|轻量 GPU 加速终端，支持自定义快捷键||alacritty|0|使用发行版软件仓库
tmux|tmux|shell|在终端管理多个会话、窗口和窗格||tmux|0|使用发行版软件仓库
zsh|Zsh|shell|支持高级补全、主题和插件的命令行 Shell||zsh|0|使用发行版软件仓库
fish|fish|shell|提供自动建议、语法高亮和补全的 Shell||fish|0|使用发行版软件仓库
fzf|fzf|shell|模糊查找文件、命令历史和其他条目||fzf|0|使用发行版软件仓库
zoxide|zoxide|shell|根据访问历史快速跳转常用目录||zoxide|0|使用发行版软件仓库
node|Node.js LTS|dev|运行 JavaScript 和 npm 命令行工具||node|0|通过 Node.js 镜像或发行版包管理器安装
python|Python 3|dev|运行 Python 脚本，支持 pip 和虚拟环境||python3|0|apt install python3 python3-pip python3-venv
rust|Rust|dev|用 rustup 管理工具链，用 Cargo 构建||cargo|0|curl https://sh.rustup.rs -sSf | sh -s -- -y
go|Go|dev|编译和运行 Go 程序||go|0|下载官方 tarball 解压到 ~/.local
git|Git|dev|跟踪代码变更并协作管理版本||git|0|apt install git
docker|Docker|dev|构建和运行容器，支持 Compose||docker|0|按官方文档安装 docker-ce
build-essential|编译工具链|tool|提供 GCC、Make 等基础编译工具||gcc|0|apt install build-essential
'

# 按 key 取组件字段
comp_field() {
  local key=$1 idx=$2
  printf '%s\n' "$LQD_COMPONENTS" | awk -F'|' -v k="$key" -v i="$idx" '$1==k{print $i; exit}'
}

comp_exists() {
  printf '%s\n' "$LQD_COMPONENTS" | awk -F'|' -v k="$1" '$1==k{f=1} END{exit !f}'
}

comp_kind_label() {
  case "$1" in
    agent)  printf 'AI Agent' ;;
    ide)    printf '编程 IDE' ;;
    office) printf '办公助手' ;;
    store)  printf '应用商店' ;;
    browser) printf '浏览器' ;;
    input) printf '输入法' ;;
    shell) printf 'Shell 工具' ;;
    dev)    printf '开发环境' ;;
    tool)   printf '基础工具' ;;
    *)      printf '%s' "$1" ;;
  esac
}

# 查询包状态和版本，避免启动 GUI 或把残留配置识别为已安装。
_deb_version() {
  has dpkg-query || return 1
  dpkg-query -W -f='${db:Status-Status}\t${Version}\n' "$1" 2>/dev/null |
    awk -F '\t' '$1 == "installed" { print $2; found = 1 } END { exit !found }'
}

_rpm_version() {
  has rpm && rpm -q --qf '%{VERSION}\n' "$1" 2>/dev/null
}

_system_package_version() {
  local pkg=$1
  case "$LQD_PM" in
    apt) _deb_version "$pkg" ;;
    dnf|yum|zypper) _rpm_version "$pkg" ;;
    pacman) pacman -Q "$pkg" 2>/dev/null | awk 'NF == 2 {print $2; found=1} END {exit !found}' ;;
    apk) apk info -e "$pkg" >/dev/null 2>&1 ;;
    *) return 1 ;;
  esac
}

comp_version() {
  local bin=$1
  case "$bin" in
    spark-store|qoder-cn-ide) _deb_version "$bin"; return ;;
    workbuddy)
      case "$LQD_PM" in
        apt) _deb_version workbuddy ;;
        dnf|yum|zypper) _rpm_version workbuddy ;;
        *) return 1 ;;
      esac
      return
      ;;
    microsoft-edge-stable|google-chrome-stable|chromium|firefox)
      _browser_installed "$bin"
      return
      ;;
    kitty|alacritty|tmux|zsh|fish|fzf|zoxide) _system_package_version "$bin"; return ;;
    orca-ide|komi-store|zcode|kiro|zed|zen|ghostty) return 0 ;; # 版本探测不启动桌面应用。
    rime) return 0 ;;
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
    workbuddy) comp_version workbuddy >/dev/null; return ;;
    rime) _rime_installed; return ;;
    edge|chrome|chromium|firefox)
      _browser_installed "$1" >/dev/null && return 0
      case "$1" in
        chromium) [ "$(_browser_package chromium)" != snap ] && has chromium-browser && return 0 ;;
        firefox) has firefox-esr && return 0 ;;
      esac
      [ "$(_browser_package "$1")" != snap ] || return 1
      ;;
  esac
  bin=$(comp_field "$1" 6)
  [ -n "$bin" ] && { has "$bin" || [ -x "$HOME/.local/bin/$bin" ]; }
}

# ---------- 各组件安装 ----------

_download() {
  local arg
  local -a progress=(-sS)
  # curl 的进度写到 stderr。保留命令替换、自动化和 GUI 的输出格式。
  if [ "${LQD_LIVE_PROGRESS:-0}" = 1 ] || { [ -t 2 ] && [ "$LQD_JSON" != 1 ]; }; then
    for arg in "$@"; do
      if [ "$arg" = -o ]; then
        progress=(--no-silent)
        break
      fi
    done
  fi
  curl -fL "${progress[@]}" --proto '=https' --proto-redir '=https' \
    --connect-timeout 8 --max-time 600 --speed-limit 1 --speed-time 30 "$@"
}

_verify_sha256() {
  local actual
  actual=$(sha256sum < "$1") || return 1
  [ "${actual%% *}" = "$2" ]
}

_get_verified() {
  local output=$1 sha=$2 source host
  shift 2
  for source in "$@"; do
    [ -n "$source" ] || continue
    case "$source" in
      https://*)
        host=${source#https://}
        host=${host%%[/?#]*}
        host=${host##*@}
        step "下载 ${output##*/}（${host}）"
        # 大包在慢速镜像上可能需要超过十分钟，等待期间由低速超时负责退出。
        if ! _download --max-time 0 -o "$output" "$source"; then
          warn "$host 下载失败"
          continue
        fi
        ;;
      *)
        [ -f "$source" ] || continue
        step "读取本地安装包 ${source##*/}"
        cp "$source" "$output" || continue
        ;;
    esac
    step "校验 ${output##*/} 的 SHA-256"
    if _verify_sha256 "$output" "$sha"; then return 0; fi
    warn "SHA-256 校验失败"
  done
  err "未能从任何来源获取完整且通过校验的 ${output##*/}"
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
    step "解压 $asset"
    tar -xOzf "$executable" "$member" > "$tmp/executable" || return 1
    executable="$tmp/executable"
  fi
  step "写入 $HOME/.local/bin/$bin"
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
    ghostty:amd64) printf '%s\n' 50ad4f8b54a01e7d41426e7d12ffae9c88aa1c516ac140755e2bca596e1d2ae6 ;;
    ghostty:arm64) printf '%s\n' 932e21c671c215e6140633027acb4e8705cef3377d335202211c32d88b5bf506 ;;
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

_install_ghostty() {
  local arch sha version=1.4.0
  case "$LQD_ARCH" in
    amd64) arch=x86_64 ;;
    arm64) arch=aarch64 ;;
    *) err "Ghostty AppImage 暂不支持 $LQD_ARCH"; return 1 ;;
  esac
  sha=$(_binary_release_sha ghostty) || return 1
  _install_release ghostty ghostty "v$version" "Ghostty-$version-$arch.AppImage" "$sha" pkgforge-dev/ghostty-appimage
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
    step "检查 Hermes Agent 的 Git 镜像版本"
    mirror_commit=$(GIT_TERMINAL_PROMPT=0 git -c http.lowSpeedLimit=1 -c http.lowSpeedTime=8 \
      ls-remote "$repo" "refs/tags/$version^{}" 2>/dev/null | awk 'NR == 1 {print $1}')
    if [ "$mirror_commit" = "$commit" ]; then
      export HERMES_REPO_URL="$repo"
    fi
  fi
  step "运行 Hermes Agent 安装器"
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
  step "运行 Prime Agent 安装器并处理依赖"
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
  _get_release "$tmp/$asset" "$key" "$version" "$sha" "$@" || return 1
  step "解压 $asset"
  tar -xf "$tmp/$asset" -C "$tmp" &&
    [ -x "$tmp/$root/$launcher" ] &&
    [ -x "$tmp/$root/$executable" ] || return 1

  # 同版本的完整目录可以复用，链接指向同一用户目录内的应用。
  step "部署 $key 并写入启动命令"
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

_install_muse_cli() {
  local version=1.4.25-R9361.1 asset sha
  # SHA-256 取自 Meta muse-stable 的对应版本清单。
  case "$LQD_ARCH" in
    amd64) asset=muse-x86-linux; sha=c1b728fb9732503c5e1869e3ad2f2c9bdb5b2638fb4cf398d6e2c46aa6d8f94a ;;
    arm64) asset=muse-aarch64-linux; sha=8fe089115ef137879fca46986d55edf18d5d3ab9cfdb6441c67e9d1807b4108a ;;
    *) err "Muse CLI 暂无适用于 $LQD_ARCH 的 Linux 产物"; return 1 ;;
  esac
  if [ "$LQD_LIBC" = musl ]; then
    err "Muse CLI 的 Linux 产物需要 glibc"
    return 1
  fi
  _install_binary muse-cli muse "$version" "$asset" "$sha" '' \
    "https://lookaside.facebook.com/lookaside/muse/download/?channel=muse&version=$version&file=$asset"
}

_install_package_file() (
  local key=$1 version=$2 asset=$3 sha=$4 tmp
  shift 4
  tmp=$(mktemp -d) || return 1
  trap 'rm -rf "$tmp"' EXIT
  _get_release "$tmp/$asset" "$key" "$version" "$sha" "$@" &&
    chmod 755 "$tmp" &&
    chmod 644 "$tmp/$asset" || return 1
  pm_install "$tmp/$asset"
)

_browser_package() {
  case "$1:$LQD_PM:$LQD_OS_ID" in
    edge:*) printf microsoft-edge-stable ;;
    chrome:*) printf google-chrome-stable ;;
    chromium:apt:ubuntu|firefox:apt:ubuntu) printf snap ;;
    firefox:apt:debian|firefox:apt:kali|firefox:apt:raspbian) printf firefox-esr ;;
    firefox:zypper:*) printf MozillaFirefox ;;
    *) printf '%s' "$1" ;;
  esac
}

_browser_installed() {
  local pkg
  pkg=$(_browser_package "$1")
  if [ "$pkg" = snap ]; then
    has snap && snap list "$1" 2>/dev/null | awk 'NR == 2 {print $2; found=1} END {exit !found}'
    return
  fi
  _system_package_version "$pkg"
}

_chrome_package() (
  local format=$1 tmp base rpm_arch=x86_64
  tmp=$(mktemp -d) || return 1
  trap 'rm -rf "$tmp"' EXIT
  if [ "$format" = deb ]; then
    base=https://dl.google.com/linux/chrome/deb
    _download -o "$tmp/index.gz" "$base/dists/stable/main/binary-$LQD_ARCH/Packages.gz" || return 1
    gzip -dc "$tmp/index.gz" | awk -v RS='' -v FS='\n' -v base="$base" '
      /^Package: google-chrome-stable\n/ {
        for (i=2; i<=NF; i++) {
          if ($i ~ /^Version: /) version=substr($i, 10)
          if ($i ~ /^Filename: /) path=substr($i, 11)
          if ($i ~ /^SHA256: /) sha=substr($i, 9)
        }
        print version, sha, base "/" path
        exit
      }'
  else
    [ "$LQD_ARCH" != arm64 ] || rpm_arch=aarch64
    base="https://dl.google.com/linux/chrome/rpm/stable/$rpm_arch"
    _download -o "$tmp/index.gz" "$base/repodata/primary.xml.gz" || return 1
    gzip -dc "$tmp/index.gz" | awk -v RS='</package>' -v base="$base" -v arch="$rpm_arch" '
      /<name>google-chrome-stable<\/name>/ {
        if (!match($0, /<checksum type="sha256"[^>]*>[a-f0-9]+</)) exit 1
        sha=substr($0,RSTART,RLENGTH); sub(/^[^>]*>/,"",sha); sub(/<$/,"",sha)
        if (!match($0, /<location href="google-chrome-stable-[^"]+\.rpm"/)) exit 1
        path=substr($0,RSTART+16,RLENGTH-17)
        version=path; sub(/^google-chrome-stable-/,"",version); sub("\\." arch "\\.rpm$","",version)
        print version, sha, base "/" path
        exit
      }'
  fi
)

_edge_package() {
  local format=$1
  has jq || pm_install jq || return 1
  _download 'https://edgeupdates.microsoft.com/api/products?view=enterprise' |
    jq -er --arg format "$format" '
      first(.[] | select(.Product == "Stable") | .Releases
        | map(select(.Platform == "Linux" and .Architecture == "x64"))
        | sort_by(.PublishedTime) | reverse | .[]
        | .ProductVersion as $version
        | .Artifacts[] | select(.ArtifactName == $format and .HashAlgorithm == "SHA256")
        | [$version, .Hash, .Location] | join(" "))'
}

_install_browser() {
  local key=$1 pkg format metadata version sha url asset arch
  case "$key" in
    chromium|firefox)
      pkg=$(_browser_package "$key")
      if [ "$pkg" = snap ]; then
        has snap || pm_install snapd || return 1
        priv snap install "$key"
      else
        pm_install "$pkg"
      fi
      ;;
    chrome|edge)
      case "$key:$LQD_ARCH" in
        chrome:amd64|chrome:arm64|edge:amd64) ;;
        *) err "当前官方 Linux 软件包不支持 $LQD_ARCH"; return 1 ;;
      esac
      case "$LQD_PM" in
        apt) format=deb ;;
        dnf|yum|zypper) format=rpm ;;
        *) err "安装此浏览器需使用支持 deb 或 rpm 的发行版"; return 1 ;;
      esac
      if [ "$key" = chrome ]; then metadata=$(_chrome_package "$format") || return 1
      else metadata=$(_edge_package "$format") || return 1; fi
      read -r version sha url <<< "$metadata"
      asset=${url##*/}
      if ! [[ "$version" =~ ^[0-9][0-9.-]*$ && "$sha" =~ ^[a-fA-F0-9]{64}$ &&
        "$url" = https://* && "$asset" =~ ^[a-zA-Z0-9._-]+\.$format$ ]]; then
        err "官方浏览器软件包的版本或校验信息无效"
        return 1
      fi
      _install_package_file "$key" "$version" "$asset" "${sha,,}" "$url"
      ;;
    zen)
      local mirror="${LQD_GITHUB_MIRROR-https://gh-proxy.com}"
      [ "$LQD_LIBC" != musl ] || { err "Zen Browser 的 Linux 发布包需要 glibc"; return 1; }
      case "$LQD_ARCH" in
        amd64) arch=x86_64; sha=366cc544f6b4b041815e7f4752edc2b491e6a8b0a943d2bcb04fe7cd945aff29 ;;
        arm64) arch=aarch64; sha=d2b81cc229a29a61d7873d9ac36b3279a5440a9a81cfcc475356b23d0e3d6c0b ;;
        *) err "Zen Browser 暂无适用于 $LQD_ARCH 的 Linux 发布包"; return 1 ;;
      esac
      if ! has xz; then
        pkg=xz
        [ "$LQD_PM" != apt ] || pkg=xz-utils
        pm_install "$pkg" || return 1
      fi
      version=1.25.1b
      asset="zen.linux-$arch.tar.xz"
      url="https://github.com/zen-browser/desktop/releases/download/$version/$asset"
      _install_app_tree zen "$version" "$asset" "$sha" zen zen zen-bin \
        "${mirror:+${mirror%/}/$url}" "$url"
      ;;
  esac
}

LQD_RELEASES_URL='https://github.com/echohaoran/lqd/releases'

_valid_lqd_version() {
  [[ "$1" =~ ^(0|[1-9][0-9]{0,8})\.(0|[1-9][0-9]{0,8})\.(0|[1-9][0-9]{0,8})$ ]]
}

_lqd_release_version() {
  local origin=$1 proxy=${2:-} url version
  for url in "${proxy:+${proxy%/}/$origin/version.txt}" "$origin/version.txt"; do
    [ -n "$url" ] || continue
    version=$(_download --max-time 12 --max-filesize 128 "$url" 2>/dev/null) || continue
    if _valid_lqd_version "$version"; then
      printf '%s\n' "$version"
      return 0
    fi
  done
  return 1
}

check_lqd_update() {
  local origin="${LQD_DESKTOP_BASE_URL:-$LQD_RELEASES_URL/latest/download}"
  local proxy='' latest url status=current i
  local -a installed_parts latest_parts
  origin=${origin%/}
  case "$origin" in https://*) ;; *) err "LQD_DESKTOP_BASE_URL 必须使用 HTTPS"; return 1 ;; esac
  if [ "$origin" = "$LQD_RELEASES_URL/latest/download" ]; then
    proxy="${LQD_GITHUB_MIRROR-https://gh-proxy.com}"
  fi
  latest=$(_lqd_release_version "$origin" "$proxy") ||
    { err "无法读取正式版版本信息，请检查网络或镜像的 version.txt"; return 1; }
  _valid_lqd_version "$LQD_VERSION" || { err "当前 LQD 版本格式无效"; return 1; }

  IFS=. read -ra installed_parts <<< "$LQD_VERSION"
  IFS=. read -ra latest_parts <<< "$latest"
  for i in 0 1 2; do
    if (( 10#${latest_parts[i]} > 10#${installed_parts[i]} )); then status=available; break; fi
    if (( 10#${latest_parts[i]} < 10#${installed_parts[i]} )); then status=ahead; break; fi
  done
  url=$origin
  if [ "$origin" = "$LQD_RELEASES_URL/latest/download" ]; then url="$LQD_RELEASES_URL/tag/v$latest"; fi
  if [ "$LQD_JSON" = 1 ]; then
    result update "{\"current\":\"$LQD_VERSION\",\"latest\":\"$latest\",\"status\":\"$status\",\"url\":\"$(_json_escape "$url")\"}"
    return 0
  fi
  case "$status" in
    available) info "当前版本 $LQD_VERSION，发现新版本 $latest"; info "下载：$url" ;;
    ahead) info "当前版本 $LQD_VERSION 高于最新正式版 $latest" ;;
    current) ok "LQD $LQD_VERSION 已是最新正式版" ;;
  esac
}

_install_lqd_appimage() (
  local image=$1 bin="$HOME/.local/bin" tmp
  local menu="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
  mkdir -p "$bin" "$menu" || return 1
  tmp=$(mktemp -d "$bin/.lqd-gui.XXXXXXXX") || return 1
  trap 'rm -rf "$tmp"' EXIT
  install -m 755 "$image" "$tmp/lqd-gui" &&
    mv -fT -- "$tmp/lqd-gui" "$bin/lqd-gui" || return 1
  cat > "$tmp/lqd-gui.desktop" <<'EOF' || return 1
[Desktop Entry]
Type=Application
Name=LQD
Comment=Linux Quick Deployment
Exec=sh -c "exec \\"\\$HOME/.local/bin/lqd-gui\\""
Terminal=false
Categories=Development;
EOF
  install -m 644 "$tmp/lqd-gui.desktop" "$menu/lqd-gui.desktop"
)

install_lqd() (
  local ext arch="$LQD_ARCH" asset legacy sha tmp origin url proxy='' version
  local default_origin="$LQD_RELEASES_URL/latest/download"
  local directory="${LQD_DESKTOP_DIR:-}" base="${LQD_DESKTOP_BASE_URL:-}"
  case "$LQD_PM" in
    apt) ext=deb ;;
    dnf|yum|zypper) ext=rpm ;;
    *) ext=AppImage ;;
  esac
  case "$arch:$ext" in
    amd64:deb|arm64:deb|arm64:AppImage) ;;
    amd64:*) arch=x86_64 ;;
    arm64:rpm) arch=aarch64 ;;
    *) err "LQD 桌面版目前支持 amd64 和 arm64"; return 1 ;;
  esac
  asset="LQD_${LQD_VERSION}_${arch}.$ext"
  legacy="LQD-linux-$arch.$ext"
  if [ "${LQD_DRY_RUN:-0}" = 1 ]; then
    info "（演练）将安装 $asset"
    return 0
  fi
  if [ "$(uname -s)" != Linux ]; then err "LQD 桌面版仅支持 Linux"; return 1; fi

  if [ -z "$directory" ] && [ -z "$base" ] && [ -n "${LQD_ROOT:-}" ]; then
    if [ -f "$LQD_ROOT/gui/dist/$asset" ] || [ -f "$LQD_ROOT/gui/dist/$legacy" ] ||
       [ -f "$LQD_ROOT/gui/dist/version.txt" ]; then
      directory="$LQD_ROOT/gui/dist"
    fi
  fi
  tmp=$(mktemp -d) || return 1
  trap 'rm -rf "$tmp"' EXIT
  if [ -n "$directory" ]; then
    if [ -f "${directory%/}/version.txt" ]; then
      version=$(cat "${directory%/}/version.txt") && _valid_lqd_version "$version" ||
        { err "本地 version.txt 无效"; return 1; }
      asset="LQD_${version}_${arch}.$ext"
    elif [ ! -f "${directory%/}/$asset" ]; then
      asset=$legacy
    fi
    url="${directory%/}/$asset"
    cp -- "$url.sha256" "$tmp/checksum" || { err "未找到 $asset 的校验文件"; return 1; }
  else
    origin="${base:-$default_origin}"
    origin=${origin%/}
    case "$origin" in https://*) ;; *) err "LQD_DESKTOP_BASE_URL 必须使用 HTTPS"; return 1 ;; esac
    if [ "$origin" = "$default_origin" ]; then
      proxy="${LQD_GITHUB_MIRROR-https://gh-proxy.com}"
    fi
    step "查询 LQD 桌面版的发布版本"
    if version=$(_lqd_release_version "$origin" "$proxy"); then
      asset="LQD_${version}_${arch}.$ext"
      if [ "$origin" = "$default_origin" ]; then origin="$LQD_RELEASES_URL/download/v$version"; fi
    elif ! _download --max-time 12 -o "$tmp/checksum" "$origin/$asset.sha256" 2>/dev/null; then
      asset=$legacy
    fi
    url="$origin/$asset"
    if [ ! -s "$tmp/checksum" ] || [ "$asset" = "$legacy" ]; then
      _download --max-time 12 -o "$tmp/checksum" "$url.sha256" ||
        { err "无法下载 $asset 的校验文件，请检查 Release 或镜像地址"; return 1; }
    fi
  fi
  sha=$(awk 'NR == 1 {print $1; exit}' "$tmp/checksum")
  [[ "$sha" =~ ^[a-fA-F0-9]{64}$ ]] || { err "LQD 桌面版的 SHA-256 无效"; return 1; }
  _get_verified "$tmp/$asset" "${sha,,}" "${proxy:+${proxy%/}/$url}" "$url" || return 1
  if [ "$ext" = AppImage ]; then
    step "写入 $HOME/.local/bin/lqd-gui"
    _install_lqd_appimage "$tmp/$asset" || return 1
    ok "LQD 已安装，可从应用菜单或 ~/.local/bin/lqd-gui 启动"
    if [ "$LQD_LIBC" = musl ]; then warn "当前系统使用 musl，运行此 AppImage 需要兼容的 glibc 环境"; fi
  else
    chmod 755 "$tmp" && chmod 644 "$tmp/$asset" && pm_install "$tmp/$asset" || return 1
    ok "LQD 已安装，可从应用菜单或 lqd-gui 启动"
  fi
)

_install_workbuddy() {
  local version=5.11.8.45417984 build=2cb2a2cb type arch asset sha
  case "$LQD_PM" in
    apt) type=deb ;;
    dnf|yum|zypper) type=rpm ;;
    *) err "WorkBuddy 需要支持 deb 或 rpm 软件包的发行版"; return 1 ;;
  esac
  # 腾讯更新接口提供的校验值已与 CDN 上的四个 Linux 文件核对。
  case "$LQD_ARCH:$type" in
    amd64:deb) arch=x64; sha=916d1a8e08f33b0b6376d6fe99d30fe3e15ba680a03f7ebe50237ee8d7576a22 ;;
    arm64:deb) arch=arm64; sha=1981b6665fcc1d1a356c438c54236c1d0e4559b40f5430da48da166e74113e3a ;;
    amd64:rpm) arch=x64; sha=476eed93a1db87ce70096e8ae80e4c0189ebd8ab75a331cb07b3dccaf6e01b4b ;;
    arm64:rpm) arch=arm64; sha=cbaaa42c0dd7c437c73607a22a73f9723615287fb0c2eb839027673c9951eae0 ;;
    *) err "WorkBuddy 暂无适用于 $LQD_ARCH 的 Linux 产物"; return 1 ;;
  esac
  asset="WorkBuddy-linux-$arch-$type-$version-$build.$type"
  _install_package_file workbuddy "$version" "$asset" "$sha" \
    "https://download.codebuddy.cn/workbuddy/saas/linux-$arch-$type/$asset"
}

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
  _install_package_file qoder-cn "$version" "$asset" "$sha" \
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
  _install_package_file spark-store "$version" "$asset" "$sha" \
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
  step "解压并部署 Node.js"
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
      chmod +x "$tmp/rustup-init" || return 1
    step "运行 rustup 并下载工具链"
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
    _get_verified "$tmp/$asset" "$sha" "${base%/}/$asset" "https://go.dev/dl/$asset" || return 1
    step "解压并部署 Go"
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
      https://*)
        step "下载 Docker 安装脚本"
        _download -o "$tmp/docker-install.sh" "$source" || return 1
        ;;
      *) cp "$source" "$tmp/docker-install.sh" || return 1 ;;
    esac
    step "运行 Docker 安装器并配置软件源"
    priv sh "$tmp/docker-install.sh" --mirror Aliyun
  ) || return 1
  has docker
}

_install_system_pkg() {
  local key=$1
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
  if [ "${LQD_LIVE_PROGRESS:-0}" = 1 ] || { [ -t 1 ] && [ -t 2 ] && [ "$LQD_JSON" != 1 ]; }; then
    script_args+=(--loglevel=http --foreground-scripts)
  fi
  npm install -g --prefix "$prefix" "${script_args[@]}" "$pkg" >&2 || return $?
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
  local key=$1 index=${2:-}
  if ! comp_exists "$key"; then
    err "未知组件：$key"
    return 1
  fi
  if [ "$key" = rime ]; then
    step "${index:+[$index] }安装 RIME 中文输入法"
    install_rime
    return
  fi

  local name bin needs_node manual title
  name=$(comp_field "$key" 2)
  title="${index:+[$index] }$name"
  bin=$(comp_field "$key" 6)
  needs_node=$(comp_field "$key" 7)
  manual=$(comp_field "$key" 8)

  if comp_installed "$key"; then
    local v
    v=$(comp_version "$bin")
    emit step skipped "$title 已安装${v:+ ($v)}"
    return 0
  fi

  if [ "${LQD_DRY_RUN:-0}" = "1" ]; then
    emit step skipped "（演练）将安装 $title"
    return 0
  fi

  step "安装 $title"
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
    muse-cli) _install_muse_cli; rc=$? ;;
    zcode) _install_zcode; rc=$? ;;
    antigravity) _install_antigravity; rc=$? ;;
    prime-agent) _install_prime_agent; rc=$? ;;
    kimi-code) _install_kimi_code; rc=$? ;;
    kiro) _install_kiro; rc=$? ;;
    qoder-cn) _install_qoder_cn; rc=$? ;;
    zed) _install_zed; rc=$? ;;
    workbuddy) _install_workbuddy; rc=$? ;;
    komi-store) _install_komi_store; rc=$? ;;
    spark-store) _install_spark_store; rc=$? ;;
    edge|chrome|chromium|zen|firefox) _install_browser "$key"; rc=$? ;;
    ghostty) _install_ghostty; rc=$? ;;
    git|build-essential|kitty|alacritty|tmux|zsh|fish|fzf|zoxide) _install_system_pkg "$key"; rc=$? ;;
    *)
      if [ "$needs_node" = "1" ]; then
        _install_npm "$(comp_field "$key" 5)" "$bin"; rc=$?
      else
        err "没有为 $key 配置安装方法"
        rc=1
      fi
      ;;
  esac

  if [ "$rc" -ne 0 ] || ! comp_installed "$key"; then
    local reason="退出码 $rc"
    if [ "$rc" -eq 0 ]; then reason='未检测到安装后的命令或软件包'; fi
    err "$name 安装失败（$reason）${manual:+，可手动执行：$manual}"
    return 1
  fi

  local v
  v=$(comp_version "$bin")
  ok "$name 安装完成${v:+ ($v)}"
  return 0
}

# 批量安装，汇总结果
install_many() {
  local current=0 total=$# rc=0 key
  for key; do
    current=$((current + 1))
    install_one "$key" "$current/$total" || rc=1
  done
  return "$rc"
}
