// Package install 负责安装 AI Agent CLI 与开发环境。
//
// 每个组件都实现 Installer，安装过程输出事件，失败时给出可复制的
// 手动命令。所有安装都先检测是否已存在，已安装则跳过或按需升级。
package install

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"runtime"
	"strings"

	"github.com/echohaoran/lqd/internal/event"
	"github.com/echohaoran/lqd/internal/sysinfo"
)

// Kind 是组件类别。
type Kind string

const (
	KindAgent Kind = "agent" // AI Agent CLI
	KindDev   Kind = "dev"   // 开发环境
	KindTool  Kind = "tool"  // 基础工具
)

// Component 是一个可安装组件。
type Component struct {
	Key         string   `json:"key"`
	Name        string   `json:"name"`
	Kind        Kind     `json:"kind"`
	Description string   `json:"description"`
	Package     string   `json:"package,omitempty"` // npm 包名或 apt 包名
	Bin         string   `json:"bin"`               // 安装后可执行的命令名
	VersionArgs []string `json:"versionArgs,omitempty"`
	Homepage    string   `json:"homepage,omitempty"`
	NeedsNode   bool     `json:"needsNode,omitempty"`
	Manual      string   `json:"manual,omitempty"` // 失败时展示的手动命令
}

// Registry 是内置组件清单。
var Registry = []Component{
	// AI Agent CLI
	{
		Key: "opencode", Name: "OpenCode", Kind: KindAgent,
		Description: "开源终端编码 Agent，支持多模型与本地模型",
		Package:     "opencode-ai", Bin: "opencode", VersionArgs: []string{"--version"},
		Homepage: "https://opencode.ai", NeedsNode: true,
		Manual: "npm i -g opencode-ai",
	},
	{
		Key: "pi", Name: "Pi Agent", Kind: KindAgent,
		Description: "Pi 编码 Agent，可接 Magpie 等自定义网关",
		Package:     "@earendil-works/pi-coding-agent", Bin: "pi", VersionArgs: []string{"--version"},
		Homepage: "https://pi.dev", NeedsNode: true,
		Manual: "npm i -g @earendil-works/pi-coding-agent",
	},
	{
		Key: "codex", Name: "Codex CLI", Kind: KindAgent,
		Description: "OpenAI Codex 命令行 Agent",
		Package:     "@openai/codex", Bin: "codex", VersionArgs: []string{"--version"},
		Homepage: "https://github.com/openai/codex", NeedsNode: true,
		Manual: "npm i -g @openai/codex",
	},
	{
		Key: "claude", Name: "Claude Code", Kind: KindAgent,
		Description: "Anthropic Claude Code 命令行 Agent",
		Package:     "@anthropic-ai/claude-code", Bin: "claude", VersionArgs: []string{"--version"},
		Homepage: "https://claude.com/claude-code", NeedsNode: true,
		Manual: "npm i -g @anthropic-ai/claude-code",
	},
	// 开发环境
	{
		Key: "node", Name: "Node.js LTS", Kind: KindDev,
		Description: "JavaScript 运行时，Agent CLI 的依赖",
		Bin:         "node", VersionArgs: []string{"--version"},
		Homepage: "https://nodejs.org", Manual: "通过 NodeSource 或 nvm 安装",
	},
	{
		Key: "python", Name: "Python 3", Kind: KindDev,
		Description: "Python 3 与 pip、venv",
		Bin:         "python3", VersionArgs: []string{"--version"},
		Homepage: "https://python.org", Manual: "apt install python3 python3-pip python3-venv",
	},
	{
		Key: "rust", Name: "Rust", Kind: KindDev,
		Description: "Rust 工具链（rustup + cargo）",
		Bin:         "cargo", VersionArgs: []string{"--version"},
		Homepage: "https://rustup.rs", Manual: "curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y",
	},
	{
		Key: "go", Name: "Go", Kind: KindDev,
		Description: "Go 语言工具链",
		Bin:         "go", VersionArgs: []string{"version"},
		Homepage: "https://go.dev", Manual: "下载官方 tarball 解压到 /usr/local",
	},
	{
		Key: "git", Name: "Git", Kind: KindDev,
		Description: "版本控制",
		Bin:         "git", VersionArgs: []string{"--version"},
		Homepage: "https://git-scm.com", Manual: "apt install git",
	},
	{
		Key: "docker", Name: "Docker", Kind: KindDev,
		Description: "容器运行时与 compose 插件",
		Bin:         "docker", VersionArgs: []string{"--version"},
		Homepage: "https://docs.docker.com/engine/install/", Manual: "按官方文档安装 docker-ce",
	},
	{
		Key: "build-essential", Name: "编译工具链", Kind: KindTool,
		Description: "gcc、make 等基础编译依赖",
		Bin:         "gcc", VersionArgs: []string{"--version"},
		Manual: "apt install build-essential",
	},
}

// ByKey 查找组件。
func ByKey(key string) (Component, bool) {
	for _, c := range Registry {
		if c.Key == key {
			return c, true
		}
	}
	return Component{}, false
}

// Runner 执行外部命令，便于测试替换。
type Runner interface {
	Run(ctx context.Context, name string, args ...string) error
	Output(ctx context.Context, name string, args ...string) (string, error)
	LookPath(name string) (string, error)
}

// Installer 执行实际安装。
type Installer struct {
	Emit   *event.Emitter
	Run    Runner
	Info   *sysinfo.Info
	DryRun bool
}

// Result 是单个组件的安装结果。
type Result struct {
	Key      string `json:"key"`
	Name     string `json:"name"`
	Status   string `json:"status"` // installed / already / failed / skipped
	Version  string `json:"version,omitempty"`
	Error    string `json:"error,omitempty"`
	Manual   string `json:"manual,omitempty"`
	Duration string `json:"duration,omitempty"`
}

// Detect 报告组件当前状态。
func (in *Installer) Detect(c Component) (present bool, version string) {
	path, err := in.Run.LookPath(c.Bin)
	if err != nil || path == "" {
		return false, ""
	}
	if len(c.VersionArgs) > 0 {
		out, err := in.Run.Output(context.Background(), c.Bin, c.VersionArgs...)
		if err == nil {
			v := strings.TrimSpace(strings.SplitN(out, "\n", 2)[0])
			if len(v) > 80 {
				v = v[:80]
			}
			return true, v
		}
	}
	return true, ""
}

// Install 安装单个组件。
func (in *Installer) Install(ctx context.Context, c Component) Result {
	res := Result{Key: c.Key, Name: c.Name}
	stepID := "install-" + c.Key

	if present, ver := in.Detect(c); present {
		res.Status = "already"
		res.Version = ver
		in.Emit.Step(stepID, event.StatusSkipped, "%s 已安装%s", c.Name, withVersion(ver))
		return res
	}

	in.Emit.Step(stepID, event.StatusRunning, "安装 %s", c.Name)
	if in.DryRun {
		res.Status = "skipped"
		in.Emit.Step(stepID, event.StatusSkipped, "（演练）将安装 %s", c.Name)
		return res
	}

	var err error
	switch c.Key {
	case "node":
		err = in.installNode(ctx)
	case "python":
		err = in.installPython(ctx)
	case "rust":
		err = in.installRust(ctx)
	case "go":
		err = in.installGo(ctx)
	case "docker":
		err = in.installDocker(ctx)
	default:
		if c.Package != "" && c.NeedsNode {
			err = in.installNpm(ctx, c)
		} else if c.Key == "git" || c.Key == "build-essential" {
			err = in.installSystemPackage(ctx, c)
		} else {
			err = fmt.Errorf("没有为 %s 配置安装方法", c.Key)
		}
	}

	if err != nil {
		res.Status = "failed"
		res.Error = err.Error()
		res.Manual = c.Manual
		in.Emit.Step(stepID, event.StatusFailed, "%s 安装失败：%v", c.Name, err)
		return res
	}

	present, ver := in.Detect(c)
	if !present {
		res.Status = "failed"
		res.Error = "安装命令返回成功，但未在 PATH 中找到可执行文件"
		res.Manual = c.Manual
		in.Emit.Step(stepID, event.StatusFailed, "%s 安装后未找到 %s 命令", c.Name, c.Bin)
		return res
	}
	res.Status = "installed"
	res.Version = ver
	in.Emit.Step(stepID, event.StatusDone, "%s 安装完成%s", c.Name, withVersion(ver))
	return res
}

func withVersion(v string) string {
	if v == "" {
		return ""
	}
	return "（" + v + "）"
}

// installNpm 用 npm 全局安装。
func (in *Installer) installNpm(ctx context.Context, c Component) error {
	if _, err := in.Run.LookPath("npm"); err != nil {
		return fmt.Errorf("需要 npm，请先安装 Node.js")
	}
	if err := in.Run.Run(ctx, "npm", "install", "-g", c.Package); err != nil {
		// 权限不足时尝试用户级前缀。
		home, herr := os.UserHomeDir()
		if herr == nil {
			prefix := filepath.Join(home, ".local")
			if err2 := in.Run.Run(ctx, "npm", "install", "-g", "--prefix", prefix, c.Package); err2 == nil {
				in.Emit.Warn("%s 安装到用户目录 %s，请确认该目录下的 bin 在 PATH 中", c.Name, filepath.Join(prefix, "bin"))
				return nil
			}
		}
		return err
	}
	return nil
}

// installSystemPackage 用系统包管理器安装。
func (in *Installer) installSystemPackage(ctx context.Context, c Component) error {
	if in.Info == nil {
		return fmt.Errorf("缺少系统信息")
	}
	args := privilegeArgs(in.Info)
	switch in.Info.PM {
	case sysinfo.PMAPT:
		return in.Run.Run(ctx, "apt-get", append(args, "install", "-y", c.Key)...)
	case sysinfo.PMDNF:
		return in.Run.Run(ctx, "dnf", append(args, "install", "-y", c.Key)...)
	case sysinfo.PMYUM:
		return in.Run.Run(ctx, "yum", append(args, "install", "-y", c.Key)...)
	case sysinfo.PMPACMAN:
		return in.Run.Run(ctx, "pacman", append(args, "-S", "--noconfirm", c.Key)...)
	case sysinfo.PMAPK:
		return in.Run.Run(ctx, "apk", append(args, "add", c.Key)...)
	}
	return fmt.Errorf("包管理器 %s 未支持", in.Info.PM)
}

// privilegeArgs 返回提权前缀参数。
func privilegeArgs(info *sysinfo.Info) []string {
	if info.IsRoot {
		return nil
	}
	return []string{"sudo", "-n"}
}

// installNode 通过 NodeSource 安装 Node.js LTS。
func (in *Installer) installNode(ctx context.Context) error {
	if in.Info == nil {
		return fmt.Errorf("缺少系统信息")
	}
	switch in.Info.PM {
	case sysinfo.PMAPT:
		script := "curl -fsSL https://deb.nodesource.com/setup_lts.x | bash -"
		if !in.Info.IsRoot {
			script = "sudo -n bash -c 'curl -fsSL https://deb.nodesource.com/setup_lts.x | bash -'"
		}
		if err := in.Run.Run(ctx, "bash", "-c", script); err != nil {
			return err
		}
		return in.Run.Run(ctx, "apt-get", append(privilegeArgs(in.Info), "install", "-y", "nodejs")...)
	case sysinfo.PMDNF, sysinfo.PMYUM:
		pm := string(in.Info.PM)
		if err := in.Run.Run(ctx, pm, append(privilegeArgs(in.Info), "install", "-y", "nodejs", "npm")...); err != nil {
			return err
		}
		return nil
	case sysinfo.PMPACMAN:
		return in.Run.Run(ctx, "pacman", append(privilegeArgs(in.Info), "-S", "--noconfirm", "nodejs", "npm")...)
	case sysinfo.PMAPK:
		return in.Run.Run(ctx, "apk", append(privilegeArgs(in.Info), "add", "nodejs", "npm")...)
	}
	return fmt.Errorf("包管理器 %s 未支持 Node.js 安装", in.Info.PM)
}

// installPython 安装 Python3 与 pip、venv。
func (in *Installer) installPython(ctx context.Context) error {
	if in.Info == nil {
		return fmt.Errorf("缺少系统信息")
	}
	args := privilegeArgs(in.Info)
	switch in.Info.PM {
	case sysinfo.PMAPT:
		return in.Run.Run(ctx, "apt-get", append(args, "install", "-y", "python3", "python3-pip", "python3-venv")...)
	case sysinfo.PMDNF, sysinfo.PMYUM:
		return in.Run.Run(ctx, string(in.Info.PM), append(args, "install", "-y", "python3", "python3-pip")...)
	case sysinfo.PMPACMAN:
		return in.Run.Run(ctx, "pacman", append(args, "-S", "--noconfirm", "python", "python-pip")...)
	case sysinfo.PMAPK:
		return in.Run.Run(ctx, "apk", append(args, "add", "python3", "py3-pip")...)
	}
	return fmt.Errorf("包管理器 %s 未支持 Python 安装", in.Info.PM)
}

// installRust 用 rustup 安装。
func (in *Installer) installRust(ctx context.Context) error {
	script := "curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --no-modify-path"
	if err := in.Run.Run(ctx, "bash", "-c", script); err != nil {
		return err
	}
	home, err := os.UserHomeDir()
	if err == nil {
		in.Emit.Info("Rust 已安装到 %s/.cargo，请把 %s/.cargo/bin 加入 PATH", home, home)
	}
	return nil
}

// installGo 下载官方 tarball 解压到 ~/.local/go。
func (in *Installer) installGo(ctx context.Context) error {
	ver := "1.23.4"
	arch := "amd64"
	if runtime.GOARCH == "arm64" {
		arch = "arm64"
	}
	url := fmt.Sprintf("https://go.dev/dl/go%s.linux-%s.tar.gz", ver, arch)
	home, err := os.UserHomeDir()
	if err != nil {
		return err
	}
	dest := filepath.Join(home, ".local")
	if err := os.MkdirAll(dest, 0o755); err != nil {
		return err
	}
	tar := filepath.Join(os.TempDir(), "lqd-go.tar.gz")
	if err := in.Run.Run(ctx, "curl", "-fsSL", "-o", tar, url); err != nil {
		return err
	}
	if err := in.Run.Run(ctx, "tar", "-xzf", tar, "-C", dest); err != nil {
		return err
	}
	_ = os.Remove(tar)
	in.Emit.Info("Go 已解压到 %s/go，请把 %s/go/bin 加入 PATH", dest, dest)
	return nil
}

// installDocker 使用官方 get.docker.com 脚本。
func (in *Installer) installDocker(ctx context.Context) error {
	script := "curl -fsSL https://get.docker.com | sh"
	if in.Info != nil && !in.Info.IsRoot {
		script = "curl -fsSL https://get.docker.com | sudo -n sh"
	}
	if err := in.Run.Run(ctx, "bash", "-c", script); err != nil {
		return err
	}
	return nil
}

// InstallMany 依次安装多个组件，汇总结果。
func (in *Installer) InstallMany(ctx context.Context, keys []string) ([]Result, error) {
	var results []Result
	for _, k := range keys {
		c, ok := ByKey(k)
		if !ok {
			in.Emit.Error("未知组件：%s", k)
			results = append(results, Result{Key: k, Status: "failed", Error: "未知组件"})
			continue
		}
		if ctx.Err() != nil {
			results = append(results, Result{Key: k, Name: c.Name, Status: "skipped", Error: "已取消"})
			continue
		}
		results = append(results, in.Install(ctx, c))
	}
	return results, nil
}

// EnsureNodeFor 安装前确保 Node 存在（Agent CLI 依赖）。
func (in *Installer) EnsureNodeFor(ctx context.Context, c Component) error {
	if !c.NeedsNode {
		return nil
	}
	if _, err := in.Run.LookPath("npm"); err == nil {
		return nil
	}
	in.Emit.Info("%s 需要 Node.js，先安装 Node.js", c.Name)
	nodeComp, _ := ByKey("node")
	res := in.Install(ctx, nodeComp)
	if res.Status == "failed" {
		return fmt.Errorf("Node.js 安装失败：%s", res.Error)
	}
	return nil
}
