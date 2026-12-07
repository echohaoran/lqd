package mirror

import (
	"context"
	"os"
	"strings"
	"testing"
	"time"

	"github.com/echohaoran/lqd/internal/sysinfo"
)

func ubuntuInfo() *sysinfo.Info {
	return &sysinfo.Info{
		ID: "ubuntu", IDLike: []string{"debian"}, VersionID: "24.04",
		Codename: "noble", Family: sysinfo.FamilyDebian, PM: sysinfo.PMAPT, Arch: "amd64",
	}
}

func TestBuildUbuntuAliyun(t *testing.T) {
	plan, err := Build(ubuntuInfo(), "aliyun")
	if err != nil {
		t.Fatal(err)
	}
	if plan.Provider.Key != "aliyun" {
		t.Errorf("Provider = %q", plan.Provider.Key)
	}
	if len(plan.Files) == 0 {
		t.Fatal("应生成至少一个文件")
	}
	first := plan.Files[0]
	if first.Path != "/etc/apt/sources.list" {
		t.Errorf("Path = %q", first.Path)
	}
	if !strings.Contains(first.Content, "mirrors.aliyun.com/ubuntu/") {
		t.Errorf("内容未使用阿里云：\n%s", first.Content)
	}
	if !strings.Contains(first.Content, "noble") {
		t.Errorf("内容未包含发行版代号 noble：\n%s", first.Content)
	}
	if !strings.Contains(first.Content, "noble-security") {
		t.Error("缺少 security 源")
	}
}

func TestBuildDebianOfficial(t *testing.T) {
	info := &sysinfo.Info{
		ID: "debian", VersionID: "12", Codename: "bookworm",
		Family: sysinfo.FamilyDebian, PM: sysinfo.PMAPT,
	}
	plan, err := Build(info, "official")
	if err != nil {
		t.Fatal(err)
	}
	c := plan.Files[0].Content
	if !strings.Contains(c, "deb.debian.org/debian/") {
		t.Errorf("官方源地址不对：\n%s", c)
	}
	if !strings.Contains(c, "non-free-firmware") {
		t.Error("Debian 12 应包含 non-free-firmware 组件")
	}
}

func TestBuildArch(t *testing.T) {
	info := &sysinfo.Info{ID: "arch", Family: sysinfo.FamilyArch, PM: sysinfo.PMPACMAN}
	plan, err := Build(info, "tuna")
	if err != nil {
		t.Fatal(err)
	}
	if plan.Files[0].Path != "/etc/pacman.d/mirrorlist" {
		t.Errorf("Path = %q", plan.Files[0].Path)
	}
	if !strings.Contains(plan.Files[0].Content, "mirrors.tuna.tsinghua.edu.cn/archlinux") {
		t.Errorf("内容不对：\n%s", plan.Files[0].Content)
	}
	if plan.Commands[0][0] != "pacman" {
		t.Errorf("命令 = %v", plan.Commands[0])
	}
}

func TestBuildUnknownFamily(t *testing.T) {
	info := &sysinfo.Info{ID: "gentoo", Family: sysinfo.FamilyUnknown}
	plan, err := Build(info, "aliyun")
	if err != nil {
		t.Fatal(err)
	}
	if plan.Blocked == "" {
		t.Error("未知发行版应被阻止")
	}
}

func TestBuildUnknownProvider(t *testing.T) {
	_, err := Build(ubuntuInfo(), "nope")
	if err == nil {
		t.Fatal("未知镜像站应报错")
	}
	if !strings.Contains(err.Error(), "aliyun") {
		t.Errorf("错误信息应列出可用镜像站：%v", err)
	}
}

func TestRestore(t *testing.T) {
	dir := t.TempDir()
	plan := &Plan{Files: []FileChange{{Path: dir + "/src", Content: "新内容", Mode: 0o644}}}
	// 先写旧内容
	if err := writeFile(dir+"/src", "旧内容"); err != nil {
		t.Fatal(err)
	}
	backups, err := plan.Backup(dir + "/bak")
	if err != nil {
		t.Fatal(err)
	}
	if len(backups) != 1 {
		t.Fatalf("备份数 = %d", len(backups))
	}
	if err := plan.Apply(); err != nil {
		t.Fatal(err)
	}
	if got := readFile(dir + "/src"); got != "新内容" {
		t.Errorf("Apply 后 = %q", got)
	}
	if err := Restore(backups); err != nil {
		t.Fatal(err)
	}
	if got := readFile(dir + "/src"); got != "旧内容" {
		t.Errorf("Restore 后 = %q", got)
	}
}

func TestRank(t *testing.T) {
	probe := func(ctx context.Context, host string) (time.Duration, error) {
		switch {
		case strings.Contains(host, "tuna"):
			return 300 * time.Millisecond, nil
		case strings.Contains(host, "aliyun"):
			return 50 * time.Millisecond, nil
		case strings.Contains(host, "ustc"):
			return 10 * time.Second, nil
		}
		return 0, context.DeadlineExceeded
	}
	ranked := Rank(context.Background(), probe)
	if len(ranked) == 0 {
		t.Fatal("应有可用镜像站")
	}
	if ranked[0].Key != "aliyun" {
		t.Errorf("最快应为 aliyun，实际 %q", ranked[0].Key)
	}
	if len(ranked) != 3 {
		t.Errorf("可达镜像站应为 3 个，实际 %d", len(ranked))
	}
}

func TestKeysIncludesOfficial(t *testing.T) {
	keys := Keys()
	found := false
	for _, k := range keys {
		if k == "official" {
			found = true
		}
	}
	if !found {
		t.Error("Keys 应包含 official")
	}
}

func writeFile(path, content string) error {
	return os.WriteFile(path, []byte(content), 0o644)
}

func readFile(path string) string {
	b, _ := os.ReadFile(path)
	return string(b)
}
