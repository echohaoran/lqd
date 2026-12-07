# LQD 项目现状

接手基线为 `main` 上的 `1775f16`（2026-12-07），CLI 和 GUI 声明版本均为 `0.1.0`。

## 入口与发布

- [`lqd`](../lqd) 是 Bash CLI 入口。无子命令时进入 [`lib/tui.sh`](../lib/tui.sh)。系统检测、组件安装和换源分别在 [`lib/core.sh`](../lib/core.sh)、[`lib/install.sh`](../lib/install.sh) 和 [`lib/mirror.sh`](../lib/mirror.sh)。
- [Electron 主进程](../gui/main.js) 调用同一套 CLI，以 JSON 数组读取 `list`，以逐行 JSON 读取 `detect`、`doctor` 和操作日志。需要提权的操作由 `pkexec` 启动。
- [`scripts/build.sh`](../scripts/build.sh) 生成自包含的 `dist/lqd.sh`。[GitHub Actions](../.github/workflows/build.yml) 验证脚本并构建 Linux x64 AppImage，`v*` 标签触发 Release。[安装器](../scripts/install.sh) 默认从最新 Release 下载单文件。

## 验证基线

- 本机 macOS arm64 上，全部 Shell 文件通过 `bash -n`，GUI 的三个 JavaScript 文件通过 `node --check`。源码和单文件均能输出版本，单文件也能通过管道执行。`detect`、`list` 和 `doctor` 的 JSON 可解析。以 `LC_ALL=C` 运行时，`install --all --dry-run --json` 的 11 条结果均可解析。
- 本机 `/bin/bash` 为 3.2，项目声明支持 Bash 4+。在本机 UTF-8 locale 下，构建产物生成后会报 `OUT` 未绑定，部分安装演练日志含无效 UTF-8。用 `LC_ALL=C` 可在本机完成上述检查。
- GitHub 已通过 ShellCheck 和 Ubuntu 22.04、24.04 功能测试。接手时 `debian-12` 任务处于排队状态，AppImage 构建尚未运行。`debian-12` 直接用作 `runs-on` 标签，需要核对 runner 配置。最新 Release API 返回 404，README 中依赖 Release 的安装命令当前无法取得产物。[基线 CI](https://github.com/echohaoran/lqd/actions/runs/47727296362)
- 真实组件安装、实际换源和 AppImage 启动仍待端到端验证。

## 待处理问题

1. 换源回滚只记录已有文件。代码检查发现，新增源配置后如果刷新失败，文件会留在原路径，CLI 仍会报告已回滚。APT 换源当前只写 `/etc/apt/sources.list`，也需要在使用 `.sources` 的系统上验证实际效果。见 [`lib/mirror.sh`](../lib/mirror.sh)。
2. `mirror --auto --dry-run --json` 在模拟镜像可达时复现失败。`lqd` 捕获的镜像键包含测速日志，导致后续校验报未知镜像。GUI 的自动测速也使用这条命令。见 [`lqd`](../lqd)。
3. 在伪终端中运行 `./lqd --dry-run`，按空格后回车可复现 TUI 问题。菜单未正常显示，确认后菜单文本被当作组件参数，触发未知组件错误。见 [`lib/tui.sh`](../lib/tui.sh)。
