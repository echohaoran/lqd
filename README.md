# LQD · Linux Quick Deployment

一条命令装好 Linux 上的 AI Agent CLI 和开发环境。

面向两类人：不想敲命令的用图形界面，习惯终端的用 TUI 或直接命令行。

```bash
curl -fsSL https://raw.githubusercontent.com/echohaoran/lqd/main/scripts/install.sh | bash
```

然后直接运行 `lqd`。

## 能做什么

**装 Agent CLI**：OpenCode、Pi Agent、Codex CLI、Claude Code。四个都是 npm 包，会自动先装 Node.js。

**装开发环境**：Node.js LTS、Python 3（含 pip 与 venv）、Rust（rustup）、Go、Git、Docker、编译工具链。

**换包管理器镜像源**：自动识别发行版，改对应配置文件，改前备份，验证失败自动回滚。支持自动测速挑最快的站。

**系统体检**：`lqd doctor` 报告发行版、架构、包管理器、libc，以及每个组件装没装、什么版本。

## 三种用法

### 图形界面（AppImage）

从 [Releases](https://github.com/echohaoran/lqd/releases) 下载 `LQD-*.AppImage`：

```bash
chmod +x LQD-0.1.0-x86_64.AppImage
./LQD-0.1.0-x86_64.AppImage
```

勾选组件，点安装。需要管理员权限时会弹系统提权对话框。

### 终端界面（TUI）

```bash
lqd
```

方向键移动，空格勾选，回车安装。已经装好的组件会标出来。

### 命令行

```bash
lqd detect                      # 看系统被识别成什么
lqd doctor                      # 体检
lqd list                        # 列出所有组件
lqd install node python rust    # 装指定组件
lqd install --all               # 全装
lqd mirror aliyun               # 换源到阿里云
lqd mirror --auto               # 自动测速换源
lqd mirror aliyun --dry-run     # 只看会改什么，不动手
```

## 支持的发行版

| 家族 | 发行版 | 包管理器 |
|---|---|---|
| Debian | Debian、Ubuntu、Mint、Pop!\_OS、Kali、Deepin、UOS | apt |
| RHEL | RHEL、CentOS、Rocky、AlmaLinux、Fedora、openEuler、Anolis | dnf / yum |
| Arch | Arch、Manjaro、EndeavourOS | pacman |
| Alpine | Alpine | apk |
| SUSE | openSUSE、SLES | zypper |

架构支持 `x86_64` 与 `aarch64`。识别不出发行版时，会按实际可用的包管理器兜底并给出提示。

## 安全性

- **换源先备份**。写到 `~/.local/share/lqd/backups`，验证不通过自动回滚。
- **不改无关文件**。只动包管理器自己的配置文件。
- **`--dry-run` 不写盘**。可以先看它打算改什么。
- **不需要 root 也能装 Agent**。四个 CLI 走 npm 用户级前缀。
- **不收集任何数据**，不联网上报。

## 从源码构建

```bash
git clone https://github.com/echohaoran/lqd
cd lqd
go build -o lqd ./cmd/lqd

# GUI
cd gui
npm install
npx electron .
```

推送 tag 会自动构建 CLI（amd64/arm64）与 AppImage 并发到 Releases。

## 许可

MIT
