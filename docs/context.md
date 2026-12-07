# LQD 项目现状

CLI 和 GUI 声明版本均为 `0.1.0`。项目以 Bash 脚本完成安装、环境检测及换源，Electron GUI 和 TUI 复用同一份组件清单。

## 入口与发布

- [`lqd`](../lqd) 负责 CLI 调度，无子命令时进入 [`lib/tui.sh`](../lib/tui.sh)。系统检测、组件安装与换源分别由 [`lib/core.sh`](../lib/core.sh)、[`lib/install.sh`](../lib/install.sh) 和 [`lib/mirror.sh`](../lib/mirror.sh) 处理。
- [Electron 主进程](../gui/main.js) 通过 JSON 调用 CLI。GUI 将系统软件包的提权安装与当前用户的应用安装分开执行。
- [`scripts/build.sh`](../scripts/build.sh) 生成自包含的 `dist/lqd.sh`。[安装器](../scripts/install.sh) 从当前检出目录构建，也可接受本地单文件或指定 HTTPS 发布目录。[桌面构建脚本](../scripts/build-desktop.sh) 生成 `LQD_版本号_架构` 命名的 deb、rpm、AppImage 与 SHA-256 文件。匹配版本的 `v*` 标签和默认分支的手动运行会触发[发布工作流](../.github/workflows/build.yml)，由[汇总脚本](../scripts/prepare-release.sh)校验六个桌面包并从 [CHANGELOG.md](../CHANGELOG.md) 提取本版本说明。
- `lqd check-update`、终端「LQD」页签和桌面「更新」页签共用 `version.txt` 检查最新正式版。自建镜像用 `LQD_DESKTOP_BASE_URL` 指定。默认桌面安装按查到的版本固定下载标签，避免发布切换时混用校验文件与安装包。
- 从终端管道执行安装器时，通过控制终端打开刚安装的 TUI。无终端环境只执行安装，可用于 CI。
- 终端工作区的页签包括安装、卸载、换源、检测、体检、清单、帮助、LQD 和系统配置。LQD 页签调用 `lqd install-lqd` 的安装逻辑，根据包管理器选择 deb、rpm 或 AppImage。键盘和 xterm SGR 鼠标事件使用同一套列表，操作日志显示在终端滚动缓冲区，执行完可以返回工作区。
- [`lib/system-config.sh`](../lib/system-config.sh) 为 TUI 系统配置页和 `lqd system` 提供固定 IPv4、临时 DNS 修复和 `/etc/hosts` 本地回环修复。固定 IP 使用 NetworkManager 检查点或 Netplan 试用回退，Hosts 备份写入 `/var/lib/lqd/system-config`。
- 安装、卸载和清单按组件类型分组。Muse CLI 指 Meta Muse Code，使用固定版本的官方 Linux 二进制。WorkBuddy 桌面版使用腾讯官方 deb 或 rpm，并按系统包状态提供卸载。
- [`lib/uninstall.sh`](../lib/uninstall.sh) 为 CLI、TUI 和桌面界面提供卸载。用户目录中的二进制文件通过安装时记录的哈希或已知发布哈希校验。Kiro、Zed 使用 LQD 的应用目录，npm 包使用原用户前缀，Qoder CN 和星火通过 `dpkg --remove` 移除。支持范围及旧版本兼容见 [README](../README.md#卸载组件)。
- [静态首页](../site/index.html)由 [`scripts/build-pages.sh`](../scripts/build-pages.sh)打包到 `dist/pages`。[Pages 部署工作流](../.github/workflows/pages.yml)注入站点地址和最新正式版产物链接，首页同时提供同站构建的 CLI 和校验文件。
- README、首页和 favicon 共用[终端 Logo](../gui/build/icon.svg)，支持 SVG 动画的界面会让提示符缓慢变亮和变暗。修改 Logo 外观后，在仓库根目录运行 `rsvg-convert -w 512 -h 512 -o gui/build/icon.png gui/build/icon.svg`，同步桌面安装包的图标。
- 动态演示由原始 PNG 截图生成。安装 FFmpeg 后运行 `python3 ./scripts/build-demos.py` 可重新生成 GIF。替换原图后需要按新布局核对脚本中的演示区域。首页为启用了减少动态效果的访客提供静态截图。
- Orca 使用固定版本的 Linux AppImage，支持预置文件、自建镜像和上游 SHA-256 校验。 [下载来源](../README.md#下载来源)
- Magpie 使用固定版本的 Linux CLI，优先使用官方分发地址，支持预置文件、自建镜像和上游 SHA-256 校验。 [下载来源](../README.md#下载来源)
- Hermes Agent 用官方安装脚本与固定上游提交，Git 优先走同提交的 CNB 镜像。OpenClaw、DeepSeek Harness 和 Grok Build 走 npm 镜像。ZCode 和 Google Antigravity CLI 复用支持预置文件和镜像的校验下载流程。
- Prime Agent 用镜像下载的上游归档和内置安装器，uv 与 Python 运行时走 GitHub 下载镜像，Python 包走阿里云 PyPI。Qwen Code、CodeBuddy Code 和 GitHub Copilot CLI 用 npmmirror。Kimi Code 在 glibc Linux 用国内官方归档，在 Alpine 用 npmmirror。
- 编程 IDE 包含 Kiro、Qoder CN IDE 和 Zed。Kiro 与 Zed 解包到用户目录，Qoder CN IDE 用国内 OSS 固定版本的 deb 包并通过 APT 安装。预置路径见 [README](../README.md#下载来源)。
- 应用商店包含 Komi 的 amd64 AppImage 和星火的 amd64、arm64 `.deb`。Komi 安装到用户目录，星火通过 APT 安装并通过 `dpkg-query` 检测状态。两者复用预置文件、自建镜像和 SHA-256 校验。
- 浏览器包含 Microsoft Edge、Google Chrome、Chromium、Zen Browser 和 Firefox。Edge 使用官方 amd64 软件包，Chrome 同时支持 arm64，均从官方元数据发现并校验。Zen 使用可校验的上游归档，Chromium 和 Firefox 使用发行版软件仓库或 Ubuntu Snap。
- [`lib/rime.sh`](../lib/rime.sh) 根据当前输入法和桌面环境推荐 Fcitx 5 或 IBus，经确认后安装框架与 RIME 引擎。雾凇拼音从经过 SHA-256 校验的上游归档安装到当前用户的输入法目录，保留已有自定义文件。GUI 分开执行提权安装和用户目录写入。
- Shell 工具包括 Kitty、Ghostty、Alacritty、tmux、Zsh、fish、fzf 和 zoxide。Ghostty 使用官方文档列出的社区 AppImage，按发布时的 SHA-256 校验。其余工具使用发行版的软件包管理器。

## 验证与适配范围

- Shell 工具已在 Ubuntu 24.04 arm64 实测安装。Kitty 和 Ghostty 验证了命令行版本输出，Ghostty 也验证了无 FUSE 运行、卸载和 amd64 镜像校验。
- RIME 的 Fcitx 5、IBus 安装与雾凇拼音词库编译已在 Ubuntu 24.04 arm64 容器验证。终端确认取消、GUI 提权分离、镜像校验和已有配置保留均已验证。
- 系统配置已在 Ubuntu 24.04 容器的隔离网卡上验证 NetworkManager 回退、持久化固定 IP 和临时 DNS。Netplan 已验证配置生成。Hosts 冒烟测试覆盖演练、备份、保留自定义别名和重复执行。
- Chrome 和 Zen 已在 Ubuntu 24.04 arm64 容器完成安装，Edge 的 deb 和 rpm 来源已核对官方版本元数据与 SHA-256。
- LQD 桌面版的 deb 和 rpm 分别在 Ubuntu 24.04 arm64、Fedora 43 arm64 安装验证。在 Ubuntu 24.04 arm64 上，通过 Xvfb 验证 deb 和 AppImage 均能打开桌面窗口。AppImage 也验证了用户目录安装、应用菜单启动器和内置 CLI 提取。构建时会修正旧版 arm64 AppImage 运行时的 zlib 依赖名称。
- [`tests/smoke.sh`](../tests/smoke.sh) 覆盖镜像延迟排序、失败端点、APT deb822 改写、回滚和产物 SHA-256 校验。在 Ubuntu 22.04、24.04 和 Debian 12 容器中已验证构建、CLI 换源演练和安装器。Ubuntu 24.04 arm64 还实测了阿里云测速、换源及索引刷新。
- 卸载冒烟测试覆盖演练、拒绝删除被替换的二进制、用户 npm 前缀、deb 包和桌面应用目录。Ubuntu 24.04 的伪终端测试验证管道安装后直接打开 TUI、切换卸载、取消和确认。无终端环境验证只执行安装。
- Muse CLI 和 WorkBuddy 已在 Ubuntu 24.04 arm64 验证安装和卸载。两种架构的 Muse 二进制与 WorkBuddy 的四个 deb、rpm 包均通过上游 SHA-256 校验。WorkBuddy 图形启动和 rpm 系统实装待验证。
- Hermes Agent、OpenClaw、DeepSeek Harness、ZCode、Grok Build 和 Google Antigravity CLI 已在 Ubuntu 24.04 arm64 中完成安装和重复安装检查。Hermes Agent 使用上游低内存构建模式完成了终端界面与 Web 界面的构建。ZCode 的 Linux 桌面启动待验证。
- Prime Agent、Qwen Code、Kimi Code、CodeBuddy Code、GitHub Copilot CLI、Kiro IDE、Qoder CN IDE 和 Zed 已在 Ubuntu 24.04 arm64 容器完成安装。Prime Agent 验证了 Python 内核初始化，Kimi Code 另在 Alpine arm64 验证 npm 安装。测试网络出口在香港，三个 IDE 的图形启动及大陆网络部署仍待验证。
- 在 Ubuntu 24.04 arm64 容器中已完成 Node.js、Orca 和 Magpie 的实际安装。Orca 和 Magpie 的 amd64 产物也已完整下载并通过 SHA-256 校验。LQD 的 Linux x64 AppImage 已从 npmmirror 成功构建，Linux 桌面启动仍待验证。
- Komi 的 amd64 AppImage 已完成下载校验和用户目录安装。星火已在 Ubuntu 24.04 arm64 容器中完成 APT 安装，并验证 `doctor` 状态与重复安装跳过。两款商店的 Linux 桌面启动仍待验证。
- 当前测速为 HTTP 元数据延迟测试，结果受本地网络和镜像状态影响。RHEL 衍生版与 openSUSE Leap 的适配镜像作为附加仓库，保留已配置的仓库。其余换源范围见 [README](../README.md#检测与换源)。
- 换源和恢复默认源共用备份、配置写入、索引刷新和升级流程。首次修改前的源文件保存在 `/var/lib/lqd/mirror/default`，每次操作的备份也保存在该系统目录下。APT 等先刷新再升级，pacman 一次刷新并升级。
- Ubuntu 24.04 的隔离 APT 仓库验证了换源后刷新索引、升级测试包，以及恢复原配置后再次刷新。伪终端验证了管道安装后启动工作区、键盘切页、鼠标点选、滚轮和退出时恢复终端状态。
