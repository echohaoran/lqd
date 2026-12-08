<p align="center">
  <img src="./gui/build/icon.svg" width="96" height="96" alt="&gt;LQD 终端图标">
</p>

<h1 align="center">LQD · Linux Quick Deployment</h1>

<p align="center">
  <strong>Linux安装后你需要的第一个 <code>软件/脚本</code></strong>
</p>

<p align="center">
  🪞 国内镜像优先 &nbsp;·&nbsp; 🖥️ 命令行 / 终端选单 / 图形界面
</p>

<p align="center">
  <a href="#快速安装">🚀 快速安装</a> &nbsp;·&nbsp;
  <a href="#组件与上游友链">📦 组件与友链</a> &nbsp;·&nbsp;
  <a href="#卸载组件">🗑️ 卸载组件</a> &nbsp;·&nbsp;
  <a href="#系统配置">⚙️ 系统配置</a> &nbsp;·&nbsp;
  <a href="#检测与换源">⚡ 检测与换源</a> &nbsp;·&nbsp;
  <a href="#功能截图">🎞️ 动态演示</a> &nbsp;·&nbsp;
  <a href="#github-pages-首页">🌐 项目首页</a> &nbsp;·&nbsp;
  <a href="#开发与构建">🛠️ 开发与构建</a>
</p>

本仓库只提供镜像快速安装、环境检测和换源脚本。许可说明见 [Licence](#licence)。

## 快速安装

从当前托管平台获取仓库并进入目录。直接运行已有脚本即可使用，也可以安装到 PATH 中。

```bash
./lqd install orca                   # 安装 Orca 桌面版
./lqd install magpie                 # 安装 Magpie CLI
./lqd install komi-store spark-store # 安装 Komi 与星火应用商店
./lqd install opencode codex         # 安装 npm 分发的 Agent CLI
./lqd install hermes-agent openclaw deepseek-harness zcode grok antigravity
./lqd install prime-agent qwen-code kimi-code codebuddy-code copilot-cli
./lqd install kiro qoder-cn zed       # 安装三款桌面 IDE
bash ./scripts/install.sh            # 将 LQD 装到 ~/.local/bin
```

- **Orca 桌面版**。运行 `orca-ide` 启动，需要 Linux 图形桌面。缺少 FUSE 时可运行 `APPIMAGE_EXTRACT_AND_RUN=1 orca-ide`。
- **Magpie CLI**。运行 `magpie` 启动。

若终端找不到命令，可将用户目录加入 PATH。

```bash
export PATH="$HOME/.local/bin:$HOME/.local/node/bin:$PATH"
```

Komi 的 Linux AppImage 当前支持 amd64，安装后运行 `komi-store`。缺少 FUSE 时，可用 `APPIMAGE_EXTRACT_AND_RUN=1 komi-store` 启动。星火通过 APT 安装上游 `.deb`，支持 amd64 和 arm64，可从桌面应用菜单启动。部分旧版发行版需要先按上游文档安装依赖。 [星火安装说明](https://gitee.com/spark-store-project/spark-store)

星火的上游安装包会安装仓库密钥并启用更新检查服务。在 amd64 上还会启用 `i386` 多架构支持。

### 发布文件

从**当前托管平台**的发布页可以下载单文件 CLI 和 amd64、arm64 的桌面安装包。

| 平台 | x86-64 安装包示例 | ARM64 安装包示例 |
| --- | --- | --- |
| Debian、Ubuntu | `LQD_0.1.0_amd64.deb` | `LQD_0.1.0_arm64.deb` |
| Fedora | `LQD_0.1.0_x86_64.rpm` | `LQD_0.1.0_aarch64.rpm` |
| 其他兼容的 Linux | `LQD_0.1.0_x86_64.AppImage` | `LQD_0.1.0_arm64.AppImage` |

```bash
bash ./lqd.sh install orca
bash ./lqd.sh install magpie
```

### 自动安装 LQD 桌面版

在终端工作区按 `8` 或点击「LQD」，选择「安装 LQD 桌面版」。APT 系统使用 deb，DNF、YUM、Zypper 系统使用 rpm，其余 Linux 系统使用 AppImage。

```bash
lqd install-lqd --dry-run   # 预览当前系统选择的安装包
lqd install-lqd             # 安装 LQD 桌面版
```

安装后可从应用菜单启动 LQD，或执行 `lqd-gui`。AppImage 安装在 `~/.local/bin/lqd-gui`，需要兼容 Electron 的 glibc 环境和图形桌面。缺少 FUSE 时可运行 `APPIMAGE_EXTRACT_AND_RUN=1 ~/.local/bin/lqd-gui`。

桌面安装包和同名 `.sha256` 需来自同一份发布。默认从 GitHub 最新正式 Release 获取版本号并校验下载文件。也可用 `LQD_DESKTOP_DIR=./assets` 指向本地发布文件，或用 `LQD_DESKTOP_BASE_URL=https://mirror.example.com/lqd` 改用可信 HTTPS 镜像。镜像应将整套发布文件和 `version.txt` 放在同一目录。

### 检查更新

运行 `lqd check-update`，在终端工作区的「LQD」页签选择「检查更新」，或在桌面版打开「更新」页签。发现新版本时会显示下载入口。检查会读取最新正式 Release 的 `version.txt`，也支持 `LQD_DESKTOP_BASE_URL` 指定的镜像。

### 安装单文件 CLI

也可以通过安装器安装已下载的单文件，或让安装器从指定的 HTTPS 目录下载 `lqd.sh` 与 `lqd.sh.sha256`。

```bash
LQD_INSTALL_FILE=./lqd.sh bash ./scripts/install.sh
LQD_DOWNLOAD_BASE_URL=https://mirror.example.com/lqd/v0.1.0 bash ./scripts/install.sh
```

将示例域名和路径替换为实际发布目录。迁移到 CNB、Gitee 等托管平台时，可原样使用仓库文件和构建脚本。将 `lqd.sh` 与 `lqd.sh.sha256` 一同上传到所选平台的发布目录即可复用下载入口。

从项目首页复制 `curl` 安装命令，在 Linux 终端执行后会直接打开 LQD 交互界面。CI 等无交互终端的环境会完成安装并退出。

## 卸载组件

运行 `lqd` 后按 `u` 切换到卸载，空格选中组件，回车后输入 `y` 确认。桌面 AppImage 也可用「切换到卸载」进入同一操作。

```bash
lqd uninstall orca --dry-run    # 预览要卸载的组件
lqd uninstall orca              # 确认后卸载 Orca
lqd uninstall magpie            # 确认后卸载 Magpie
lqd uninstall qwen-code --yes   # 在自动化脚本中确认卸载
```

LQD 支持卸载用户目录内可校验的单文件应用、Kiro、Zed、Zen、`~/.local` 下的 npm 组件，以及由包管理器或 Snap 安装且能识别的应用。卸载保留用户配置、项目文件和共享依赖。LQD 会检查二进制文件的校验和，自更新或替换过的二进制需要按原安装方式移除。

Hermes Agent、Prime Agent、开发环境和基础工具由上游安装器或系统包管理器管理。先前版本安装的 Antigravity 或 Kimi Code 单文件若缺少校验记录，也需按原安装方式移除。

## 组件与上游友链

### 🤖 AI Agent

| 组件 | 安装内容 | 用途 | 上游项目 |
|---|---|---|---|
| `opencode` | OpenCode CLI | 开源终端编程助手，支持本地模型 | [anomalyco/opencode](https://github.com/anomalyco/opencode) |
| `pi` | Pi Agent CLI | 轻量终端编程助手，可接自定义网关 | [earendil-works/pi](https://github.com/earendil-works/pi) |
| `codex` | Codex CLI | 用 OpenAI 模型读写代码、运行测试 | [openai/codex](https://github.com/openai/codex) |
| `claude` | Claude Code CLI | 在终端用 Claude 理解和修改代码 | [anthropics/claude-code](https://github.com/anthropics/claude-code) |
| `orca` | Orca Linux AppImage | 在桌面集中管理终端和多个编程 Agent | [stablyai/orca](https://github.com/stablyai/orca) |
| `magpie` | Magpie Linux CLI | 统一接入多家模型，并在命令行调用 | [yetone/magpie](https://github.com/yetone/magpie) · [发布仓库](https://github.com/yetone/magpie-releases) |
| `hermes-agent` | Hermes Agent，运行 `hermes` | 带记忆的个人助手，可复用任务技能 | [NousResearch/hermes-agent](https://github.com/NousResearch/hermes-agent) |
| `openclaw` | OpenClaw CLI，运行 `openclaw onboard` 配置 | 通过聊天平台调用自托管个人助手 | [openclaw/openclaw](https://github.com/openclaw/openclaw) |
| `deepseek-harness` | DeepSeek Harness，运行 `dsh web` 打开本地界面 | 在本地网页或终端使用 DeepSeek 助手 | [deepseek-ai/deepseek-harness](https://github.com/deepseek-ai/deepseek-harness) |
| `grok` | Grok Build CLI，运行 `grok` | 用 Grok 在终端写代码和调试 | [xai-org/grok-build](https://github.com/xai-org/grok-build) |
| `antigravity` | Google Antigravity CLI，运行 `agy` | 在终端用 Google 的 AI 开发助手 | [Google Antigravity CLI](https://antigravity.google/docs/cli/getting-started) |
| `prime-agent` | Prime Intellect 终端编码 Agent，运行 `prime-agent` | 在终端使用 Prime Intellect 的编程助手 | [PrimeIntellect-ai/prime-agent](https://github.com/PrimeIntellect-ai/prime-agent) |
| `qwen-code` | 通义千问开源编码 Agent，运行 `qwen` | 用通义千问在终端编写和调试代码 | [QwenLM/qwen-code](https://github.com/QwenLM/qwen-code) |
| `kimi-code` | 月之暗面 Kimi Code，运行 `kimi` | 用 Kimi 在终端阅读代码库和修改文件 | [Kimi Code](https://code.kimi.com/) |
| `codebuddy-code` | 腾讯 CodeBuddy 终端版，运行 `codebuddy` | 腾讯的终端编程助手，可生成和修改代码 | [CodeBuddy](https://www.codebuddy.cn/) |
| `copilot-cli` | GitHub Copilot CLI，运行 `copilot` | 在终端向 Copilot 提问并协作改代码 | [github/copilot-cli](https://github.com/github/copilot-cli) |
| `muse-cli` | Meta Muse Code，运行 `muse` | 用 Meta Muse 在终端编写代码和运行测试 | [Meta Muse Code](https://dev.meta.ai/docs/muse-code) |

LQD 会为 npm 分发的 Agent 准备兼容的 Node.js 和 npm。OpenClaw 需要 Node.js 24.16–24.x 或 26.1 及以上，DeepSeek Harness 需要 Node.js 24.9 或更新版本。在 glibc Linux 上，缺少兼容版本时会从镜像安装 Node.js 24 LTS。

Hermes Agent 安装完成后运行 `hermes setup` 配置模型。Grok 与 Antigravity 的登录、订阅及服务可用性以各自上游为准。ZCode AppImage 支持 amd64 和 arm64，需要 glibc 和 Linux 图形桌面。缺少 FUSE 时，可运行 `APPIMAGE_EXTRACT_AND_RUN=1 zcode`。

### 💻 Vibe Coding IDE

| 组件 | 安装内容 | 用途 | 上游项目 |
|---|---|---|---|
| `zcode` | 智谱 ZCode 桌面版，运行 `zcode` | 智谱桌面开发环境，集成 AI 编程助手 | [ZCode 官方下载](https://zcode.z.ai/cn/docs/install) |
| `kiro` | Kiro IDE，glibc Linux amd64 / arm64，安装到用户目录后运行 `kiro` | 把需求拆成设计文档和开发任务 | [Kiro](https://kiro.dev/downloads/) |
| `qoder-cn` | Qoder CN IDE，APT 系统 amd64 / arm64，从桌面应用菜单启动 | 面向国内用户的 AI 编程 IDE | [Qoder 国内版](https://qoder.cn/download) |
| `zed` | Zed 编辑器，glibc Linux amd64 / arm64，安装到用户目录后运行 `zed` | 开源代码编辑器，支持 AI 辅助和多人协作 | [Zed Linux](https://zed.dev/docs/linux) |

### 🗂️ 办公助手

| 组件 | 安装内容 | 用途 | 上游项目 |
|---|---|---|---|
| `workbuddy` | 腾讯 WorkBuddy 桌面版，支持 amd64 和 arm64 | 腾讯桌面助手，可整理文件和执行办公任务 | [WorkBuddy](https://www.workbuddy.cn/) |

### 🛍️ 应用商店

| 组件 | 安装内容 | 用途 | 上游项目 |
|---|---|---|---|
| `komi-store` | Komi应用商店-Github开源应用推荐 | 浏览和安装精选 GitHub 开源应用 | [komi-store/komi-store](https://github.com/komi-store/komi-store) |
| `spark-store` | 星火应用商店-常见国内应用推荐 | 查找和安装常见国产及 Linux 应用 | [spark-store-project/spark-store](https://github.com/spark-store-project/spark-store) · [Gitee 发布](https://gitee.com/spark-store-project/spark-store/releases) |

### 🌐 浏览器

| 组件 | 安装方式 | 用途 | 上游项目 |
|---|---|---|---|
| `edge` | amd64 官方 deb、rpm | 支持微软账号同步、垂直标签和侧栏 | [Microsoft Edge](https://www.microsoft.com/edge/download) |
| `chrome` | amd64、arm64 官方 deb、rpm | 支持 Google 账号同步和 Chrome 扩展 | [Google Chrome](https://www.google.com/chrome/) |
| `chromium` | 发行版仓库，Ubuntu 使用 Snap | 开源 Chromium 浏览器，支持 Chrome 扩展 | [Chromium](https://www.chromium.org/) |
| `zen` | glibc Linux amd64、arm64，解包后运行 `zen` | 基于 Firefox，提供工作区和分屏浏览 | [Zen Browser](https://zen-browser.app/) |
| `firefox` | 发行版仓库，Debian 使用 Firefox ESR，Ubuntu 使用 Snap | 开源浏览器，支持扩展和跟踪保护 | [Mozilla Firefox](https://www.mozilla.org/firefox/) |

Chromium 和 Firefox 优先使用当前发行版配置的仓库，Ubuntu 的 Snap 版本需要可用的 `snapd` 和 Snap Store。Zen 优先使用预置包、自建镜像和 GitHub 下载镜像。Edge、Chrome 从官方元数据读取稳定版的版本与 SHA-256，包文件可通过 `LQD_RELEASE_DIR` 或 `LQD_RELEASE_BASE_URL` 加速，目录为 `<edge 或 chrome>/<上游元数据中的版本>/<官方文件名>`。运行时仍需访问官方元数据。

### ⌨️ 输入法

| 组件 | 安装内容 | 用途 | 上游项目 |
|---|---|---|---|
| `rime` | Fcitx 5 或 IBus、RIME 引擎和雾凇拼音 | 根据桌面推荐输入法，提供全拼、双拼和离线词库 | [Rime](https://rime.im/) · [雾凇拼音](https://github.com/iDvel/rime-ice) |

在「安装 → 输入法」选中 RIME，确认推荐后安装。LQD 优先识别当前会话的输入法，GNOME 等桌面默认推荐 IBus，KDE 等桌面默认推荐 Fcitx 5。也可从命令行指定框架。

```bash
lqd install rime
lqd rime install fcitx5
lqd rime install ibus
```

安装后在 Fcitx 5 设置或系统的 IBus 输入源中添加 Rime，再从 Rime 菜单重新部署并选择「雾凇拼音」。词库安装到当前用户的 Fcitx 5 或 IBus 数据目录。已有自定义文件会保留。如果自定义方案列表未包含雾凇拼音，添加 `rime_ice` 后重新部署。

框架与 Lua 插件通过发行版的软件源安装。雾凇拼音需要 librime 1.8.5 或更新版本，Ubuntu 22.04 的默认软件源版本较旧。词库支持 `LQD_RELEASE_DIR`、`LQD_RELEASE_BASE_URL` 和 GitHub 下载镜像，下载后按固定上游提交的 SHA-256 校验。自建镜像路径为 `rime/fbcc4a40e88062ec5924df7b302dc4c0e9f45359/rime-ice.tar.gz`。

### 🖥️ Shell 工具

| 组件 | 用途 | 上游项目 |
|---|---|---|
| `kitty` | GPU 加速终端，支持标签页、分屏和图像 | [Kitty](https://sw.kovidgoyal.net/kitty/) |
| `ghostty` | 原生界面的 GPU 加速终端，支持标签页和分屏 | [Ghostty](https://ghostty.org/) |
| `alacritty` | 轻量 GPU 加速终端，支持自定义快捷键 | [Alacritty](https://alacritty.org/) |
| `tmux` | 在终端管理多个会话、窗口和窗格 | [tmux](https://github.com/tmux/tmux) |
| `zsh` | 支持高级补全、主题和插件的命令行 Shell | [Zsh](https://www.zsh.org/) |
| `fish` | 提供自动建议、语法高亮和补全的 Shell | [fish](https://fishshell.com/) |
| `fzf` | 模糊查找文件、命令历史和其他条目 | [fzf](https://github.com/junegunn/fzf) |
| `zoxide` | 根据访问历史快速跳转常用目录 | [zoxide](https://github.com/ajeetdsouza/zoxide) |

在「安装 → Shell 工具」勾选，也可运行 `lqd install kitty ghostty`。Ghostty 使用官方文档列出的社区 AppImage，支持 amd64 和 arm64，优先使用预置包、自建镜像和 GitHub 下载镜像，并校验 SHA-256。镜像相对路径为 `ghostty/v1.4.0/Ghostty-1.4.0-{x86_64,aarch64}.AppImage`。安装后运行 `ghostty`。缺少 FUSE 时可用 `APPIMAGE_EXTRACT_AND_RUN=1 ghostty`。其余 Shell 工具使用当前发行版的软件源，包可用性由发行版决定。 [Ghostty 社区 AppImage](https://github.com/pkgforge-dev/ghostty-appimage)

### 🧰 开发环境与基础工具

| 组件 | 安装内容 | 用途 |
|---|---|---|
| `node` | Node.js LTS | 运行 JavaScript 和 npm 命令行工具 |
| `python` | Python 3 | 运行 Python 脚本，支持 pip 和虚拟环境 |
| `rust` | Rust | 用 rustup 管理工具链，用 Cargo 构建 |
| `go` | Go | 编译和运行 Go 程序 |
| `git` | Git | 跟踪代码变更并协作管理版本 |
| `docker` | Docker | 构建和运行容器，支持 Compose |
| `build-essential` | 编译工具链 | 提供 GCC、Make 等基础编译工具 |

### 下载来源

终端选单和图形界面都实时显示安装阶段、下载来源、传输进度、SHA-256 校验及包管理器和上游安装器的日志。图形界面在「组件日志」页固定显示当前步骤，下方可滚动查看命令输出和报错。安装包下载持续传输时可超过 10 分钟。连接失败或速率持续 30 秒低于 1 字节/秒时，LQD 会尝试其余可用来源。

- npm Agent CLI 默认使用 npmmirror。glibc Linux 上的 Node.js 默认从 npmmirror 获取，Alpine 通过 apk 安装。
- Qwen Code、CodeBuddy Code 和 GitHub Copilot CLI 使用 npmmirror。Kimi Code 在 glibc Linux 上从 Kimi 国内分发站下载官方归档，Alpine 上使用 npmmirror。
- Prime Agent、uv 和 Zed 优先走 GitHub 下载镜像。安装 Prime Agent 时，Python 运行时通过同一镜像获取，Python 包默认走阿里云 PyPI 镜像。可分别用 `UV_PYTHON_INSTALL_MIRROR` 和 `UV_DEFAULT_INDEX` 覆盖。
- Qoder CN IDE 使用阿里云 OSS 的固定对象版本，依赖由当前 APT 源提供。Kiro IDE 优先使用预置包或自建镜像，其余下载走 AWS 官方 CDN。
- WorkBuddy 从腾讯中国站 CDN 下载校验过的 deb 或 rpm，并用 APT、DNF、YUM 或 Zypper 安装。Muse CLI 使用 Meta 官方 glibc Linux 产物。若 Meta 的下载站访问受限，可用 `LQD_RELEASE_DIR` 或 `LQD_RELEASE_BASE_URL` 指定自己的镜像，路径为 `muse-cli/1.4.25-R9361.1/muse-{x86,aarch64}-linux`，文件仍需通过官方清单的 SHA-256 校验。
- Hermes Agent 使用经过 SHA-256 校验的官方安装脚本，并优先使用包含同一上游版本提交的中文社区 CNB 镜像。可以用 `HERMES_REPO_URL` 指定 Git 镜像。上游安装过程还会下载运行时依赖，浏览器与桌面操作组件在 LQD 安装时跳过。
- ZCode 从官方 CDN 下载。Antigravity CLI 从 Google 官方分发地址下载，支持 amd64、arm64 的 glibc 和 musl 产物。两者都优先使用预置文件或自建镜像，并校验 SHA-256。Google 下载地址在部分网络下可能访问失败，可把对应产物放在下述镜像目录中。
- Rust 工具链默认使用中科大镜像，Go 安装包优先从阿里云镜像下载。Docker 使用上游安装器，软件包与仓库走阿里云。可用 `LQD_DOCKER_INSTALLER` 指定自备的安装器路径或 HTTPS URL。
- Orca 使用固定版本的 Linux AppImage，支持 amd64 与 arm64。先尝试自建镜像，再尝试 `gh-proxy.com` 和上游地址，按上游 SHA-256 校验。
- Magpie 使用固定版本的 Linux CLI，支持 amd64 与 arm64。先尝试自建镜像，再尝试 `usemagpie.ai` 的官方分发地址、GitHub 下载镜像和上游地址，按上游 SHA-256 校验。
- Komi 默认通过 GitHub 下载代理获取 AppImage，并按 GitHub 发布的 SHA-256 校验。星火默认从项目的 Gitee 发布页下载 `.deb`，以 LQD 记录的官方发布包 SHA-256 校验。两个组件都优先使用预置文件或自建镜像。
- 本地预置用 `LQD_RELEASE_DIR=./assets`，HTTPS 镜像用 `LQD_RELEASE_BASE_URL`。保留以下目录层级。`LQD_GITHUB_MIRROR` 可替换 GitHub 下载代理，设为空串可跳过代理。

```text
assets/
├── orca/v1.4.294/
│   ├── orca-linux.AppImage
│   └── orca-linux-arm64.AppImage
├── magpie/v0.1.5867/
│   ├── magpie-cli-linux-amd64
│   └── magpie-cli-linux-arm64
├── komi-store/v1.9.4/
│   └── Komi-Store-x86_64.AppImage
└── spark-store/5.3.6/
    ├── spark-store_5.3.6_amd64.deb
    └── spark-store_5.3.6_arm64.deb
```

```bash
LQD_RELEASE_DIR=./assets ./lqd install orca
LQD_RELEASE_DIR=./assets ./lqd install magpie
```

其他组件使用同一目录规则。Hermes Agent 安装脚本放在 `hermes-agent/v0.23.6/install.sh`，ZCode 放在 `zcode/4.1.2/ZCode-4.1.2-linux-{x64,arm64}.AppImage`，Antigravity 放在 `antigravity/1.5.25/cli_linux_{x64,arm64}{,_musl}.tar.gz`。花括号表示按架构和 libc 选择对应文件名。

新增组件的镜像路径如下。`{x64,arm64}` 等花括号表示二选一。

| 组件 | 相对下载路径 |
|---|---|
| Prime Agent | `prime-agent/v0.10.7/prime-agent-0.10.7-linux-{x64,arm64}.tar.gz` |
| Prime Agent 的 uv 依赖 | `uv/0.13.13/uv-{x86_64,aarch64}-unknown-linux-gnu.tar.gz` |
| Kimi Code | `kimi-code/2.9.0/kimi-code-linux-{x64,arm64}.tar.gz` |
| Kiro IDE | `kiro/1.6.42/kiro-ide-1.6.42-stable-linux-{x64,arm64}.tar.gz` |
| Qoder CN IDE | `qoder-cn/1.43.0/qoder-cn-ide_{amd64,arm64}.deb` |
| Zed | `zed/v1.31.0/zed-linux-{x86_64,aarch64}.tar.gz` |

若 AWS CDN 在当前网络下访问不稳定，可先把对应的 Kiro 安装包放到上表路径，再运行 `LQD_RELEASE_DIR=./assets ./lqd install kiro`。安装后能否登录和调用模型取决于上游服务。

npm、Node.js、Rust 和 Go 的镜像可分别通过 `LQD_NPM_REGISTRY`、`LQD_NODE_MIRROR`、`RUSTUP_DIST_SERVER` 与 `RUSTUP_UPDATE_ROOT`、`LQD_GO_MIRROR` 覆盖。LQD 优先使用国内镜像，具体可达性取决于当地网络与镜像状态。

## 检测与换源

```bash
./lqd                            # 打开终端工作区
./lqd detect                     # 查看发行版、架构和包管理器
./lqd doctor                     # 查看组件安装状态
./lqd list                       # 列出组件
./lqd mirror --test              # 测试各源的实际仓库响应延迟
./lqd mirror aliyun --test       # 只测阿里云
./lqd mirror --auto --dry-run    # 测速后预览换源路径
./lqd mirror --auto              # 选择最快可用镜像并换源
./lqd mirror aliyun              # 测试指定镜像后换源
./lqd mirror --restore --dry-run # 预览恢复和软件包更新
./lqd mirror --restore           # 恢复默认源并更新软件包
```

测速请求当前发行版的仓库元数据，按每个候选源中响应最慢的端点排序。超时或 HTTP 失败的镜像会标为不可用。官方源参与测速对照。`--test` 和 `--dry-run` 均可使用 `--json`，GUI 也会展示每个镜像的延迟并选中最快可用候选。

换源和恢复前会备份到 `/var/lib/lqd/mirror`，随后刷新软件包索引并升级已安装的软件包。Arch 使用 `pacman -Syyu` 一次完成刷新和升级。索引刷新失败时，LQD 会恢复本次操作前的源配置并尝试刷新原索引。使用独立刷新命令的系统若在升级阶段失败，会保留已通过索引验证的源配置。已升级的软件包版本由包管理器管理。

`lqd mirror --restore` 优先恢复 LQD 首次修改前的源文件，也会移除 LQD 当时新增的仓库文件。恢复会覆盖这些源文件后续的手动编辑。旧版本留下的换源没有记录时，LQD 使用已知的发行版官方源，或移除 LQD 添加的附加仓库。APT 换源保留第三方源和签名设置。

| 发行版或家族 | 包管理器 | 换源范围 |
|---|---|---|
| Debian、Ubuntu 及衍生版本 | apt | 当前配置中的 Debian / Ubuntu 基础仓库 |
| Rocky、AlmaLinux、CentOS Stream 9+、Fedora | dnf / yum | 适配镜像的附加仓库，保留现有仓库配置 |
| Arch Linux、EndeavourOS | pacman | x86_64 的基础镜像列表 |
| Alpine | apk | 当前稳定版本的 `main` 与 `community` |
| openSUSE Leap | zypper | x86_64 的 OSS 附加仓库 |

系统检测也识别其他同家族发行版。系统软件包的可用性由发行版和已配置的软件源决定。

## 系统配置

运行 `lqd` 后按 `9` 或点击「系统配置」。也可通过命令行执行同样的操作。

```bash
lqd system static-ip enp3s0 192.168.1.20/24 192.168.1.1 223.5.5.5,119.29.29.29
lqd system repair-dns enp3s0
lqd system repair-hosts
```

- **固定 IP** 支持 NetworkManager 管理的活动以太网和 Wi-Fi 连接，以及由 Netplan 和 systemd-networkd 管理的简单 DHCP 以太网。先试用新配置，确认后保存，超时会启动回退。使用 `-` 可省略 IPv4 默认网关。
- **修复 DNS** 通过 systemd-resolved 或 NetworkManager 临时应用指定 IPv4 DNS 并检查域名解析。省略网卡时选用默认路由接口。省略 DNS 时使用 `223.5.5.5` 和 `119.29.29.29`。
- **修复 Hosts** 备份 `/etc/hosts` 并修复 IPv4 和 IPv6 的 `localhost` 映射，保留已有的自定义域名。备份位于 `/var/lib/lqd/system-config/`。

三项操作都可加 `--dry-run` 查看计划。固定 IP 需要交互终端确认试用结果，DNS 和 Hosts 可用 `--yes` 进行非交互确认。

## 功能截图

循环动图根据 Ubuntu 24.04 arm64 实拍截图制作，依次呈现操作和结果。镜像延迟为截图时的实测结果。

### 图形界面 · 组件安装

左侧选择组件，右侧查看安装进度和结果。

![LQD 图形界面的组件勾选与安装日志](./docs/screenshots/gui-install.gif)

### 图形界面 · 镜像测速与换源

镜像卡片显示实测延迟，下方日志记录所选镜像的应用结果。

![LQD 图形界面的镜像延迟与换源结果](./docs/screenshots/gui-mirror.gif)

### 图形界面 · 环境体检

查看发行版、架构、libc 和组件的安装状态与版本。

![LQD 图形界面的系统信息与组件状态](./docs/screenshots/gui-doctor.gif)

### 终端工作区 · 键盘和鼠标

顶部有安装、卸载、换源、检测、体检、清单、帮助、LQD 和系统配置九个页签。安装、卸载和清单按 AI Agent、编程 IDE、办公助手、应用商店、浏览器、输入法、Shell 工具、开发环境和基础工具分组。可点击页签和列表并滚轮翻页，也可用 `Tab`、`Shift+Tab` 或 `1`–`9` 切页，方向键移动，`Home` / `End` 跳到首尾，`Page Up` / `Page Down` 翻页。安装和卸载用空格勾选，`a` 全选或清空。换源页按 `t` 测所选镜像，回车执行所选操作。`u` 快速切换安装和卸载，`m` 打开换源，`q` 退出。

![LQD 早期终端选单中的组件勾选演示](./docs/screenshots/terminal-tui.gif)

### 命令行 · 系统检测与组件列表

![终端中执行 lqd detect 和 lqd list 的输出](./docs/screenshots/terminal-overview.gif)

### 命令行 · 安装与换源演练

使用 `--dry-run` 预览待安装组件和换源目标文件。

![终端中安装演练、镜像测速与换源计划的输出](./docs/screenshots/terminal-preview.gif)

### 命令行 · 单文件构建与本地安装

![终端中生成并验证 lqd.sh 后，运行 LQD 安装器的输出](./docs/screenshots/terminal-portable.gif)

## GitHub Pages 首页

[静态首页源码](./site/index.html)提供 Release 下载和可复制的终端安装命令。GitHub 仓库的 **Settings → Pages → Source** 选择 **GitHub Actions** 后，[部署工作流](./.github/workflows/pages.yml)会在更新 `main` 或发布 Release 后更新首页。

站点同时发布校验后的 CLI 单文件，首个 Release 发布前也可下载安装。首页的桌面版卡片提供最新正式 Release 中 `.deb`、`.rpm` 和 `.AppImage` 的 x86-64、ARM64 直链。

```bash
LQD_PAGES_URL=https://example.github.io/lqd bash ./scripts/build-pages.sh
python3 -m http.server --bind 127.0.0.1 --directory ./dist/pages 8000
```

`LQD_PAGES_URL` 使用实际部署的 HTTPS 地址，构建脚本会将它写入可复制命令和安装脚本。GitHub Actions 自动读取站点地址。

## 开发与构建

```bash
./scripts/build.sh               # 生成 dist/lqd.sh
bash ./tests/smoke.sh             # 验证测速、回滚与下载校验
```

在 Linux 上安装 Ruby、`binutils`、`patchelf`、`rpm`、`xz-utils` 和原生 FPM，再构建桌面版。脚本会内置 CLI，并为 deb、rpm 和 AppImage 生成校验文件。

```bash
export ELECTRON_MIRROR=https://npmmirror.com/mirrors/electron/
export ELECTRON_BUILDER_BINARIES_MIRROR=https://npmmirror.com/mirrors/electron-builder-binaries/
gem install fpm --version 1.18.0 --no-document
npm --prefix ./gui ci --registry=https://registry.npmmirror.com
bash ./scripts/build-desktop.sh  # 构建当前架构的安装包和校验文件
npm --prefix ./gui start         # 开发调试
```

[GitHub Actions 工作流](./.github/workflows/build.yml) 在 Ubuntu 22.04、24.04 和 Debian 12 容器中测试 CLI，并分别构建和校验 amd64、arm64 的 deb、rpm 和 AppImage。

发布前，将 `lqd`、`gui/package.json` 和 `gui/package-lock.json` 中的版本更新为同一个三段式版本号，并在 [CHANGELOG.md](./CHANGELOG.md) 添加对应的 `## 版本号` 小节。推送匹配的标签（例如 `v0.1.0`），或在 GitHub Actions 的 `build` 工作流中从默认分支点击 **Run workflow**，即可自动发布。Release 标题为 `LQD_版本号`，附六个桌面包、单文件 CLI、各自的 SHA-256 文件、`version.txt` 和本版本日志。

其他托管平台可复用相对路径构建命令，汇总两种架构的产物后运行 `bash ./scripts/prepare-release.sh`。上传 `dist/release/` 中的文件，并使用 `dist/release-notes.md` 作为发布说明。

## Licence

LQD 自身的脚本与界面代码采用 MIT License。复制或分发代码时，请保留版权声明和许可声明。 [完整许可证](./LICENSE)

通过 LQD 安装的第三方软件，其版权、许可证和使用条款以各自的上游项目为准。 [组件与上游友链](#组件与上游友链)
