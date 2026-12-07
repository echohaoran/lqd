#!/usr/bin/env bash
# LQD 安装模块：AI Agent CLI 与开发环境。
#
# 所有安装都先检测，已存在则跳过。npm 装失败时退回用户级前缀。

# 组件清单：key|名称|类型|说明|包名|可执行文件|是否需要node|手动命令
LQD_COMPONENTS='
opencode|OpenCode|agent|开源终端编码 Agent，支持多模型与本地模型|opencode-ai|opencode|1|npm i -g opencode-ai
pi|Pi Agent|agent|Pi 编码 Agent，可接自定义网关|@earendil-works/pi-coding-agent|pi|1|npm i -g @earendil-works/pi-coding-agent
codex|Codex CLI|agent|OpenAI Codex 命令行 Agent|@openai/codex|codex|1|npm i -g @openai/codex
claude|Claude Code|agent|Anthropic Claude Code 命令行 Agent|@anthropic-ai/claude-code|claude|1|npm i -g @anthropic-ai/claude-code
node|Node.js LTS|dev|JavaScript 运行时，Agent CLI 的依赖||node|0|通过 NodeSource 或 nvm 安装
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

# 组件是否已安装，返回版本号或空
comp_version() {
  local bin=$1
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
  bin=$(comp_field "$1" 6)
  [ -n "$bin" ] && has "$bin"
}

# ---------- 各组件安装 ----------

_install_node() {
  if has node; then return 0; fi
  step "安装 Node.js LTS"
  case "$LQD_PM" in
    apt)
      # NodeSource 脚本需要 root
      if [ "$LQD_IS_ROOT" = "1" ]; then
        curl -fsSL https://deb.nodesource.com/setup_lts.x | bash - || return 1
      else
        curl -fsSL https://deb.nodesource.com/setup_lts.x | priv bash - || return 1
      fi
      pm_install nodejs || return 1
      ;;
    dnf|yum) pm_install nodejs npm || return 1 ;;
    pacman)  pm_install nodejs npm || return 1 ;;
    apk)     pm_install nodejs npm || return 1 ;;
    zypper)  pm_install nodejs npm || return 1 ;;
    *) err "包管理器不支持 Node.js 安装"; return 1 ;;
  esac
  has node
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
  curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | \
    sh -s -- -y --no-modify-path || return 1
  # 加入当前会话 PATH
  [ -f "$HOME/.cargo/env" ] && . "$HOME/.cargo/env"
  export PATH="$HOME/.cargo/bin:$PATH"
  info "Rust 已安装到 ~/.cargo，请把 ~/.cargo/bin 加入 PATH"
  has cargo
}

_install_go() {
  if has go; then return 0; fi
  step "安装 Go"
  local ver=1.23.4 arch=amd64
  [ "$LQD_ARCH" = "arm64" ] && arch=arm64
  local url="https://go.dev/dl/go${ver}.linux-${arch}.tar.gz"
  local tmp
  tmp=$(mktemp -d) || return 1
  curl -fsSL -o "$tmp/go.tgz" "$url" || { rm -rf "$tmp"; return 1; }
  mkdir -p "$HOME/.local" || { rm -rf "$tmp"; return 1; }
  tar -xzf "$tmp/go.tgz" -C "$HOME/.local" || { rm -rf "$tmp"; return 1; }
  rm -rf "$tmp"
  export PATH="$HOME/.local/go/bin:$PATH"
  info "Go 已解压到 ~/.local/go，请把 ~/.local/go/bin 加入 PATH"
  has go
}

_install_docker() {
  if has docker; then return 0; fi
  step "安装 Docker"
  local script='curl -fsSL https://get.docker.com | sh'
  if [ "$LQD_IS_ROOT" = "1" ]; then
    bash -c "$script" || return 1
  else
    priv bash -c "$script" || return 1
  fi
  has docker
}

_install_system_pkg() {
  local key=$1
  step "安装 $key"
  case "$LQD_PM" in
    apt) pm_install "$key" ;;
    dnf|yum) pm_install "$key" ;;
    pacman) pm_install "$key" ;;
    apk) pm_install "$key" ;;
    zypper) pm_install "$key" ;;
    *) return 1 ;;
  esac
}

_install_npm() {
  local pkg=$1 bin=$2
  if ! has npm; then
    _install_node || { err "npm 不可用，无法安装 $bin"; return 1; }
  fi
  step "npm 安装 $pkg"
  if npm install -g "$pkg" 2>&1 | tail -3; then
    has "$bin" && return 0
  fi
  # 权限不足时退回用户级前缀
  local prefix="$HOME/.local"
  warn "全局安装失败，尝试用户级安装到 $prefix"
  npm install -g --prefix "$prefix" "$pkg" 2>&1 | tail -3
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
    emit step skipped "$name 已安装${v:+（$v）}"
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
  ok "$name 安装完成${v:+（$v）}"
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
