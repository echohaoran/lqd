// Package cli 实现 lqd 的命令行接口。
package cli

import (
	"context"
	"encoding/json"
	"flag"
	"fmt"
	"os"
	"os/signal"
	"strings"
	"syscall"
	"time"

	"github.com/echohaoran/lqd/internal/event"
	"github.com/echohaoran/lqd/internal/execx"
	"github.com/echohaoran/lqd/internal/install"
	"github.com/echohaoran/lqd/internal/mirror"
	"github.com/echohaoran/lqd/internal/sysinfo"
)

// Version 由构建时注入。
var Version = "dev"

const banner = `
  ┌─────────────────────────────────────────────┐
  │  LQD · Linux Quick Deployment               │
  │  一键装好 Agent CLI 与开发环境              │
  └─────────────────────────────────────────────┘
`

// Run 是程序入口，返回退出码。
func Run(args []string) int {
	if len(args) == 0 {
		return runTUI(nil)
	}

	switch args[0] {
	case "help", "-h", "--help":
		usage()
		return 0
	case "version", "-v", "--version":
		fmt.Printf("lqd %s\n", Version)
		return 0
	case "doctor":
		return runDoctor(args[1:])
	case "detect":
		return runDetect(args[1:])
	case "mirror":
		return runMirror(args[1:])
	case "install":
		return runInstall(args[1:])
	case "list":
		return runList(args[1:])
	case "tui":
		return runTUI(args[1:])
	default:
		fmt.Fprintf(os.Stderr, "未知命令：%s\n\n", args[0])
		usage()
		return 2
	}
}

func usage() {
	fmt.Print(banner)
	fmt.Print(`
用法：
  lqd                      打开交互界面（TUI）
  lqd install <组件...>    安装组件，例如 lqd install node opencode
  lqd install --all        安装全部组件
  lqd detect               检测系统并输出 JSON
  lqd doctor               体检：系统、依赖、已装组件
  lqd mirror <源>          切换包管理器镜像源（aliyun/tuna/ustc/official…）
  lqd mirror --auto        自动测速挑选最快镜像
  lqd list                 列出可安装组件
  lqd version              显示版本

通用参数：
  --json                   输出 NDJSON，供 GUI 或脚本解析
  --dry-run                只显示计划，不实际修改
  --yes                    不询问，直接执行

示例：
  curl -fsSL https://lqd.echohaoran.top/install.sh | bash
  lqd install node python rust opencode claude
  lqd mirror --auto
`)
}

func emitter(jsonMode bool) *event.Emitter {
	return event.New(os.Stdout, jsonMode)
}

func runDetect(args []string) int {
	fs := flag.NewFlagSet("detect", flag.ContinueOnError)
	jsonOut := fs.Bool("json", false, "输出 JSON")
	if err := fs.Parse(reorderArgs(args)); err != nil {
		return 2
	}
	info, err := sysinfo.Detect(nil, nil)
	if err != nil {
		fmt.Fprintf(os.Stderr, "检测失败：%v\n", err)
		return 1
	}
	b, _ := json.MarshalIndent(info, "", "  ")
	if *jsonOut {
		fmt.Println(string(b))
		return 0
	}
	fmt.Print(banner)
	fmt.Printf("系统：%s\n", info.OSRelease)
	fmt.Printf("发行版 ID：%s（家族 %s）\n", info.ID, info.Family)
	fmt.Printf("版本：%s %s\n", info.VersionID, info.Codename)
	fmt.Printf("架构：%s   内核：%s\n", info.Arch, info.Kernel)
	fmt.Printf("包管理器：%s\n", info.PM)
	fmt.Printf("libc：%s\n", info.Libc)
	fmt.Printf("systemd：%v   当前用户 root：%v   sudo：%v\n", info.HasSystemd, info.IsRoot, info.Sudo)
	for _, w := range info.Warnings {
		fmt.Printf("提示：%s\n", w)
	}
	return 0
}

func runDoctor(args []string) int {
	fs := flag.NewFlagSet("doctor", flag.ContinueOnError)
	jsonOut := fs.Bool("json", false, "输出 JSON")
	if err := fs.Parse(reorderArgs(args)); err != nil {
		return 2
	}
	info, err := sysinfo.Detect(nil, nil)
	if err != nil {
		fmt.Fprintf(os.Stderr, "检测失败：%v\n", err)
		return 1
	}
	em := emitter(*jsonOut)
	runner := execx.New(nil)
	inst := &install.Installer{Emit: em, Run: runner, Info: info}

	report := map[string]any{
		"system":     info,
		"components": []map[string]any{},
	}
	var rows []map[string]any
	for _, c := range install.Registry {
		present, ver := inst.Detect(c)
		rows = append(rows, map[string]any{
			"key": c.Key, "name": c.Name, "kind": string(c.Kind),
			"installed": present, "version": ver,
		})
	}
	report["components"] = rows

	if *jsonOut {
		em.Result("doctor", report)
		return 0
	}

	fmt.Print(banner)
	fmt.Printf("系统：%s\n", info.Summary())
	fmt.Println()
	fmt.Println("已装组件：")
	for _, r := range rows {
		mark := "–"
		if r["installed"].(bool) {
			mark = "✓"
		}
		v, _ := r["version"].(string)
		fmt.Printf("  %s %-16s %s\n", mark, r["name"], v)
	}
	fmt.Println()
	fmt.Println("建议：")
	suggestions := suggest(info, rows)
	if len(suggestions) == 0 {
		fmt.Println("  环境已就绪")
	}
	for _, s := range suggestions {
		fmt.Printf("  · %s\n", s)
	}
	return 0
}

func suggest(info *sysinfo.Info, rows []map[string]any) []string {
	var out []string
	if info.Family == sysinfo.FamilyUnknown {
		out = append(out, "未能识别发行版，换源与系统包安装可能不可用")
	}
	if !info.IsRoot && !info.Sudo {
		out = append(out, "当前用户既不是 root 也没有 sudo，系统级安装会失败；可先装 Node 后用用户级 npm 前缀")
	}
	for _, r := range rows {
		if r["key"] == "node" && !r["installed"].(bool) {
			out = append(out, "未检测到 Node.js，四个 Agent CLI 都依赖它")
		}
	}
	return out
}

func runList(args []string) int {
	fs := flag.NewFlagSet("list", flag.ContinueOnError)
	jsonOut := fs.Bool("json", false, "输出 JSON")
	if err := fs.Parse(reorderArgs(args)); err != nil {
		return 2
	}
	if *jsonOut {
		b, _ := json.Marshal(install.Registry)
		fmt.Println(string(b))
		return 0
	}
	fmt.Print(banner)
	kindName := map[install.Kind]string{
		install.KindAgent: "AI Agent CLI",
		install.KindDev:   "开发环境",
		install.KindTool:  "基础工具",
	}
	for _, k := range []install.Kind{install.KindAgent, install.KindDev, install.KindTool} {
		fmt.Printf("\n%s\n", kindName[k])
		for _, c := range install.Registry {
			if c.Kind != k {
				continue
			}
			fmt.Printf("  %-16s %s\n", c.Key, c.Description)
		}
	}
	fmt.Println()
	return 0
}

func runMirror(args []string) int {
	fs := flag.NewFlagSet("mirror", flag.ContinueOnError)
	jsonOut := fs.Bool("json", false, "输出 JSON")
	auto := fs.Bool("auto", false, "自动测速挑选最快镜像")
	dry := fs.Bool("dry-run", false, "只显示计划")
	restore := fs.Bool("restore", false, "回滚到备份")
	if err := fs.Parse(reorderArgs(args)); err != nil {
		return 2
	}

	ctx, cancel := signalContext()
	defer cancel()

	info, err := sysinfo.Detect(nil, nil)
	if err != nil {
		fmt.Fprintf(os.Stderr, "检测失败：%v\n", err)
		return 1
	}
	em := emitter(*jsonOut)

	providerKey := "aliyun"
	if fs.NArg() > 0 {
		providerKey = fs.Arg(0)
	}

	if *restore {
		dir := backupDir()
		entries, err := os.ReadDir(dir)
		if err != nil || len(entries) == 0 {
			em.Error("没有找到备份，无法回滚")
			return 1
		}
		em.Info("回滚功能需要指定备份批次，请查看 %s", dir)
		return 1
	}

	if *auto {
		em.Step("mirror-probe", event.StatusRunning, "测速挑选最快镜像站")
		ranked := mirror.Rank(ctx, mirror.DefaultProbe)
		if len(ranked) == 0 {
			em.Step("mirror-probe", event.StatusFailed, "所有镜像站均不可达")
			return 1
		}
		providerKey = ranked[0].Key
		em.Step("mirror-probe", event.StatusDone, "最快镜像：%s", ranked[0].Name)
	}

	plan, err := mirror.Build(info, providerKey)
	if err != nil {
		em.Error("%v", err)
		return 1
	}
	if plan.Blocked != "" {
		em.Error("%s", plan.Blocked)
		return 1
	}

	if *jsonOut {
		em.Result("mirror-plan", map[string]any{
			"provider": plan.Provider,
			"files":    plan.Files,
			"commands": plan.Commands,
		})
	}
	if *dry {
		em.Info("镜像站：%s（%s）", plan.Provider.Name, plan.Provider.Host)
		for _, f := range plan.Files {
			em.Info("将写入 %s（%d 字节）", f.Path, len(f.Content))
		}
		for _, cmd := range plan.Commands {
			em.Info("将执行 %s", strings.Join(cmd, " "))
		}
		if info.NeedsPrivilege() {
			em.Warn("当前用户非 root，实际执行需要 sudo 权限")
		}
		em.Info("（演练）未做任何修改")
		return 0
	}

	em.Step("mirror-backup", event.StatusRunning, "备份现有源配置")
	backups, err := plan.Backup(backupDir())
	if err != nil {
		em.Step("mirror-backup", event.StatusFailed, "备份失败：%v", err)
		return 1
	}
	em.Step("mirror-backup", event.StatusDone, "已备份 %d 个文件到 %s", len(backups), backupDir())

	em.Step("mirror-apply", event.StatusRunning, "写入 %s 源", plan.Provider.Name)
	if err := plan.Apply(); err != nil {
		em.Step("mirror-apply", event.StatusFailed, "写入失败：%v", err)
		_ = mirror.Restore(backups)
		em.Warn("已回滚到原配置")
		return 1
	}
	em.Step("mirror-apply", event.StatusDone, "已写入")

	em.Step("mirror-verify", event.StatusRunning, "验证新源可用")
	runner := execx.New(func(line string) {
		if *jsonOut {
			em.Info("%s", line)
		}
	})
	verifyErr := plan.Verify(ctx, func(c context.Context, name string, args ...string) error {
		if name != "sudo" && info.NeedsPrivilege() && info.Sudo {
			return runner.Run(c, "sudo", append([]string{"-n", name}, args...)...)
		}
		return runner.Run(c, name, args...)
	})
	if verifyErr != nil {
		em.Step("mirror-verify", event.StatusFailed, "新源验证失败：%v", verifyErr)
		if err := mirror.Restore(backups); err != nil {
			em.Error("回滚失败：%v，请手动检查 %s", err, backupDir())
			return 1
		}
		em.Warn("已自动回滚到原配置")
		return 1
	}
	em.Step("mirror-verify", event.StatusDone, "新源可用")
	em.Success("换源完成：%s", plan.Provider.Name)
	return 0
}

func runInstall(args []string) int {
	fs := flag.NewFlagSet("install", flag.ContinueOnError)
	jsonOut := fs.Bool("json", false, "输出 NDJSON")
	dry := fs.Bool("dry-run", false, "只显示计划")
	all := fs.Bool("all", false, "安装全部组件")
	yes := fs.Bool("yes", false, "不询问")
	mirrorFirst := fs.String("mirror", "", "安装前先换源到指定镜像")
	if err := fs.Parse(reorderArgs(args)); err != nil {
		return 2
	}

	ctx, cancel := signalContext()
	defer cancel()

	info, err := sysinfo.Detect(nil, nil)
	if err != nil {
		fmt.Fprintf(os.Stderr, "检测失败：%v\n", err)
		return 1
	}
	em := emitter(*jsonOut)

	var keys []string
	if *all {
		for _, c := range install.Registry {
			keys = append(keys, c.Key)
		}
	} else {
		keys = fs.Args()
	}
	if len(keys) == 0 {
		em.Error("请指定要安装的组件，或使用 --all。可用组件：")
		for _, c := range install.Registry {
			em.Info("  %s", c.Key)
		}
		return 2
	}

	// 校验组件名
	for _, k := range keys {
		if _, ok := install.ByKey(k); !ok {
			em.Error("未知组件：%s", k)
			return 2
		}
	}

	if !*jsonOut {
		fmt.Print(banner)
		em.Info("系统：%s", info.Summary())
	}

	// 可选：先换源
	if *mirrorFirst != "" {
		plan, err := mirror.Build(info, *mirrorFirst)
		if err != nil {
			em.Error("%v", err)
			return 1
		}
		if plan.Blocked != "" {
			em.Error("%s", plan.Blocked)
			return 1
		}
		if !*dry {
			em.Step("mirror", event.StatusRunning, "换源到 %s", plan.Provider.Name)
			backups, berr := plan.Backup(backupDir())
			if berr != nil {
				em.Step("mirror", event.StatusFailed, "备份失败：%v", berr)
				return 1
			}
			if aerr := plan.Apply(); aerr != nil {
				em.Step("mirror", event.StatusFailed, "写入失败：%v", aerr)
				_ = mirror.Restore(backups)
				return 1
			}
			em.Step("mirror", event.StatusDone, "已换源到 %s", plan.Provider.Name)
		}
	}

	runner := execx.New(func(line string) {
		if *jsonOut {
			em.Info("%s", line)
		} else if line != "" {
			fmt.Printf("    %s\n", line)
		}
	})
	inst := &install.Installer{Emit: em, Run: runner, Info: info, DryRun: *dry}

	if !*yes && !*jsonOut {
		em.Info("将要安装：%s", strings.Join(keys, ", "))
	}

	start := time.Now()
	results, _ := inst.InstallMany(ctx, keys)

	if *jsonOut {
		var out []map[string]any
		for _, r := range results {
			out = append(out, map[string]any{
				"key": r.Key, "name": r.Name, "status": r.Status,
				"version": r.Version, "error": r.Error, "manual": r.Manual,
			})
		}
		em.Result("install", map[string]any{
			"results":  out,
			"duration": time.Since(start).String(),
		})
	}

	// 汇总
	var failed, installed int
	for _, r := range results {
		switch r.Status {
		case "failed":
			failed++
		case "installed":
			installed++
		}
	}
	if !*jsonOut {
		fmt.Println()
		em.Info("完成：新装 %d 个，失败 %d 个，用时 %s", installed, failed, time.Since(start).Round(time.Second))
	}
	if failed > 0 {
		return 1
	}
	return 0
}

func backupDir() string {
	home, err := os.UserHomeDir()
	if err != nil {
		return "/tmp/lqd-backups"
	}
	return home + "/.local/share/lqd/backups"
}

func signalContext() (context.Context, context.CancelFunc) {
	ctx, cancel := context.WithCancel(context.Background())
	ch := make(chan os.Signal, 1)
	signal.Notify(ch, os.Interrupt, syscall.SIGTERM)
	go func() {
		<-ch
		cancel()
	}()
	return ctx, cancel
}
