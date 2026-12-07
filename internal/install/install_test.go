package install

import (
	"context"
	"errors"
	"strings"
	"testing"

	"github.com/echohaoran/lqd/internal/event"
	"github.com/echohaoran/lqd/internal/sysinfo"
)

// fakeRunner 记录调用，模拟安装前后可执行文件是否存在。
type fakeRunner struct {
	present map[string]bool // 命令名 -> 是否存在
	calls   [][]string
	failOn  string // 命中该命令名时返回错误
	version string
}

func newFake(present ...string) *fakeRunner {
	m := map[string]bool{}
	for _, p := range present {
		m[p] = true
	}
	return &fakeRunner{present: m, version: "1.2.3"}
}

func (f *fakeRunner) Run(ctx context.Context, name string, args ...string) error {
	f.calls = append(f.calls, append([]string{name}, args...))
	if name == f.failOn {
		return errors.New("模拟失败")
	}
	// 模拟 npm 安装后命令可用
	if name == "npm" && len(args) >= 2 {
		pkg := args[len(args)-1]
		for _, c := range Registry {
			if c.Package == pkg {
				f.present[c.Bin] = true
			}
		}
	}
	// 模拟系统包安装
	if name == "apt-get" {
		for _, a := range args {
			for _, c := range Registry {
				if c.Key == a && c.Bin != "" {
					f.present[c.Bin] = true
				}
			}
		}
	}
	return nil
}

func (f *fakeRunner) Output(ctx context.Context, name string, args ...string) (string, error) {
	if !f.present[name] {
		return "", errors.New("not found")
	}
	return f.version, nil
}

func (f *fakeRunner) LookPath(name string) (string, error) {
	if f.present[name] {
		return "/usr/bin/" + name, nil
	}
	return "", errors.New("not found")
}

func newInstaller(r Runner, info *sysinfo.Info) *Installer {
	return &Installer{
		Emit: event.New(nil, false),
		Run:  r,
		Info: info,
	}
}

func debianInfo() *sysinfo.Info {
	return &sysinfo.Info{Family: sysinfo.FamilyDebian, PM: sysinfo.PMAPT, IsRoot: true}
}

func TestInstallNpmAgent(t *testing.T) {
	r := newFake("npm")
	in := newInstaller(r, debianInfo())

	c, _ := ByKey("opencode")
	res := in.Install(context.Background(), c)

	if res.Status != "installed" {
		t.Fatalf("Status = %q, err = %q", res.Status, res.Error)
	}
	if res.Version != "1.2.3" {
		t.Errorf("Version = %q", res.Version)
	}
	found := false
	for _, call := range r.calls {
		if call[0] == "npm" && strings.Contains(strings.Join(call, " "), "opencode-ai") {
			found = true
		}
	}
	if !found {
		t.Errorf("应调用 npm 安装 opencode-ai，实际调用：%v", r.calls)
	}
}

func TestInstallSkipsWhenPresent(t *testing.T) {
	r := newFake("codex")
	in := newInstaller(r, debianInfo())

	c, _ := ByKey("codex")
	res := in.Install(context.Background(), c)

	if res.Status != "already" {
		t.Errorf("Status = %q, want already", res.Status)
	}
	if len(r.calls) != 0 {
		t.Errorf("已安装时不应执行命令，实际：%v", r.calls)
	}
}

func TestInstallReportsFailureWithManual(t *testing.T) {
	r := newFake("npm")
	r.failOn = "npm"
	in := newInstaller(r, debianInfo())

	c, _ := ByKey("claude")
	res := in.Install(context.Background(), c)

	if res.Status != "failed" {
		t.Fatalf("Status = %q", res.Status)
	}
	if res.Manual == "" {
		t.Error("失败时应给出手动命令")
	}
}

func TestInstallDetectsSilentFailure(t *testing.T) {
	// npm 返回成功但命令没出现，必须判为失败。
	// 用不模拟“安装后出现”的 runner，才能覆盖这条路径。
	r := &silentRunner{present: map[string]bool{"npm": true}}
	in := newInstaller(r, debianInfo())

	c, _ := ByKey("pi")
	res := in.Install(context.Background(), c)

	if res.Status != "failed" {
		t.Errorf("命令未出现时应判失败，实际 %q", res.Status)
	}
	if !strings.Contains(res.Error, "未在 PATH") {
		t.Errorf("错误信息应说明未找到命令：%q", res.Error)
	}
}

// silentRunner 执行任何命令都成功，但从不把命令变成可用。
type silentRunner struct{ present map[string]bool }

func (s *silentRunner) Run(ctx context.Context, name string, args ...string) error { return nil }
func (s *silentRunner) Output(ctx context.Context, name string, args ...string) (string, error) {
	return "", errors.New("not found")
}
func (s *silentRunner) LookPath(name string) (string, error) {
	if s.present[name] {
		return "/usr/bin/" + name, nil
	}
	return "", errors.New("not found")
}

func TestDryRunDoesNotExecute(t *testing.T) {
	r := newFake("npm")
	in := newInstaller(r, debianInfo())
	in.DryRun = true

	c, _ := ByKey("opencode")
	res := in.Install(context.Background(), c)

	if res.Status != "skipped" {
		t.Errorf("Status = %q, want skipped", res.Status)
	}
	if len(r.calls) != 0 {
		t.Errorf("演练模式不应执行命令，实际：%v", r.calls)
	}
}

func TestInstallManyUnknownKey(t *testing.T) {
	r := newFake()
	in := newInstaller(r, debianInfo())

	results, _ := in.InstallMany(context.Background(), []string{"nonexistent"})
	if len(results) != 1 || results[0].Status != "failed" {
		t.Errorf("未知组件应判失败：%+v", results)
	}
}

func TestInstallManyRespectsCancellation(t *testing.T) {
	r := newFake("npm")
	in := newInstaller(r, debianInfo())

	ctx, cancel := context.WithCancel(context.Background())
	cancel() // 立即取消

	results, _ := in.InstallMany(ctx, []string{"opencode", "codex"})
	for _, res := range results {
		if res.Status != "skipped" {
			t.Errorf("%s 应被跳过，实际 %q", res.Key, res.Status)
		}
	}
}

func TestRegistryConsistency(t *testing.T) {
	seen := map[string]bool{}
	for _, c := range Registry {
		if c.Key == "" || c.Name == "" || c.Bin == "" {
			t.Errorf("组件字段不完整：%+v", c)
		}
		if seen[c.Key] {
			t.Errorf("重复的组件 key：%s", c.Key)
		}
		seen[c.Key] = true
		if c.NeedsNode && c.Package == "" {
			t.Errorf("%s 需要 Node 但没有包名", c.Key)
		}
		if c.Kind == KindAgent && c.Package == "" {
			t.Errorf("Agent %s 缺少 npm 包名", c.Key)
		}
	}
}

func TestByKey(t *testing.T) {
	for _, k := range []string{"opencode", "pi", "codex", "claude", "node", "python", "rust", "go"} {
		if _, ok := ByKey(k); !ok {
			t.Errorf("应能找到组件 %s", k)
		}
	}
	if _, ok := ByKey("not-a-thing"); ok {
		t.Error("不应找到未知组件")
	}
}
