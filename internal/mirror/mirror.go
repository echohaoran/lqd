// Package mirror 负责按发行版把系统包管理器切换到可用镜像源。
//
// 设计原则：
//  1. 只改包管理器自己的配置文件，不碰用户其它文件。
//  2. 任何写入前先备份，并用时间戳命名，可完整回滚。
//  3. 换源后必须验证：更新索引成功才算完成，否则自动回滚。
//  4. 默认不启用，由用户显式选择；--mirror auto 才自动挑最快的。
package mirror

import (
	"context"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"sort"
	"strings"
	"time"

	"github.com/echohaoran/lqd/internal/sysinfo"
)

// Provider 是一个镜像站。
type Provider struct {
	Key      string `json:"key"`
	Name     string `json:"name"`
	Host     string `json:"host"`
	Protocol string `json:"protocol"`
}

// 常用镜像站。国内站优先，海外站兜底。
var Providers = []Provider{
	{Key: "tuna", Name: "清华 TUNA", Host: "mirrors.tuna.tsinghua.edu.cn", Protocol: "https"},
	{Key: "aliyun", Name: "阿里云", Host: "mirrors.aliyun.com", Protocol: "https"},
	{Key: "ustc", Name: "中科大 USTC", Host: "mirrors.ustc.edu.cn", Protocol: "https"},
	{Key: "huawei", Name: "华为云", Host: "mirrors.huaweicloud.com", Protocol: "https"},
	{Key: "tencent", Name: "腾讯云", Host: "mirrors.cloud.tencent.com", Protocol: "https"},
	{Key: "nju", Name: "南京大学", Host: "mirrors.nju.edu.cn", Protocol: "https"},
	{Key: "official", Name: "官方源", Host: "", Protocol: "https"},
}

// ProviderByKey 按 key 查找镜像站。
func ProviderByKey(key string) (Provider, bool) {
	for _, p := range Providers {
		if p.Key == key {
			return p, true
		}
	}
	return Provider{}, false
}

// Plan 描述一次换源动作。
type Plan struct {
	Family   sysinfo.Family         `json:"family"`
	PM       sysinfo.PackageManager `json:"pm"`
	Provider Provider               `json:"provider"`
	Files    []FileChange           `json:"files"`
	Commands [][]string             `json:"commands"`
	Notes    []string               `json:"notes,omitempty"`
	Blocked  string                 `json:"blocked,omitempty"`
}

// FileChange 是一个待写入的文件。
type FileChange struct {
	Path    string `json:"path"`
	Content string `json:"content"`
	Mode    uint32 `json:"mode"`
}

// Build 为给定系统生成换源计划。
func Build(info *sysinfo.Info, providerKey string) (*Plan, error) {
	p, ok := ProviderByKey(providerKey)
	if !ok {
		return nil, fmt.Errorf("未知镜像站 %q，可用：%s", providerKey, strings.Join(Keys(), ", "))
	}

	plan := &Plan{Family: info.Family, PM: info.PM, Provider: p}

	switch info.Family {
	case sysinfo.FamilyDebian:
		plan.Files = append(plan.Files, debianSources(info, p)...)
		plan.Commands = [][]string{{"apt-get", "update"}}
	case sysinfo.FamilyRHEL:
		plan.Files = append(plan.Files, rhelRepos(info, p)...)
		pm := string(info.PM)
		plan.Commands = [][]string{{pm, "makecache"}}
	case sysinfo.FamilyArch:
		plan.Files = append(plan.Files, FileChange{
			Path:    "/etc/pacman.d/mirrorlist",
			Content: pacmanMirrorlist(p),
			Mode:    0o644,
		})
		plan.Commands = [][]string{{"pacman", "-Sy"}}
	case sysinfo.FamilyAlpine:
		plan.Files = append(plan.Files, alpineRepos(p)...)
		plan.Commands = [][]string{{"apk", "update"}}
	case sysinfo.FamilySUSE:
		plan.Files = append(plan.Files, FileChange{
			Path:    "/etc/zypp/repos.d/lqd-mirror.repo",
			Content: zypperRepo(info, p),
			Mode:    0o644,
		})
		plan.Commands = [][]string{{"zypper", "--non-interactive", "refresh"}}
	default:
		plan.Blocked = "无法识别发行版，未生成换源计划"
	}

	if p.Key == "official" {
		plan.Notes = append(plan.Notes, "已选择官方源，将把配置文件恢复为发行版默认地址")
	}
	return plan, nil
}

// Keys 返回全部镜像站 key。
func Keys() []string {
	out := make([]string, 0, len(Providers))
	for _, p := range Providers {
		out = append(out, p.Key)
	}
	return out
}

// 官方源地址，用于 official 选项。
var officialDebian = map[string]string{
	"debian": "deb.debian.org",
	"ubuntu": "archive.ubuntu.com",
}

func debianSources(info *sysinfo.Info, p Provider) []FileChange {
	id := info.ID
	if id == "" {
		id = "debian"
	}
	// Ubuntu 系（含 mint/pop 等衍生版）用 ubuntu 池，其余按 debian 池。
	ubuntuLike := map[string]bool{
		"ubuntu": true, "linuxmint": true, "pop": true, "elementary": true,
		"zorin": true, "neon": true, "kali": false,
	}
	useUbuntu := ubuntuLike[id]
	if !useUbuntu && len(info.IDLike) > 0 {
		for _, l := range info.IDLike {
			if l == "ubuntu" {
				useUbuntu = true
				break
			}
		}
	}

	host := p.Host
	if host == "" {
		if useUbuntu {
			host = officialDebian["ubuntu"]
		} else {
			host = officialDebian["debian"]
		}
	}

	var b strings.Builder
	suite := info.Codename
	if useUbuntu {
		if suite == "" {
			suite = "noble"
		}
		fmt.Fprintf(&b, "deb %s://%s/ubuntu/ %s main restricted universe multiverse\n", p.Protocol, host, suite)
		fmt.Fprintf(&b, "deb %s://%s/ubuntu/ %s-updates main restricted universe multiverse\n", p.Protocol, host, suite)
		fmt.Fprintf(&b, "deb %s://%s/ubuntu/ %s-backports main restricted universe multiverse\n", p.Protocol, host, suite)
		fmt.Fprintf(&b, "deb %s://%s/ubuntu/ %s-security main restricted universe multiverse\n", p.Protocol, host, suite)
	} else {
		if suite == "" {
			suite = "bookworm"
		}
		fmt.Fprintf(&b, "deb %s://%s/debian/ %s main contrib non-free non-free-firmware\n", p.Protocol, host, suite)
		fmt.Fprintf(&b, "deb %s://%s/debian/ %s-updates main contrib non-free non-free-firmware\n", p.Protocol, host, suite)
		fmt.Fprintf(&b, "deb %s://%s/debian-security/ %s-security main contrib non-free non-free-firmware\n", p.Protocol, host, suite)
	}

	files := []FileChange{{
		Path:    "/etc/apt/sources.list",
		Content: b.String(),
		Mode:    0o644,
	}}

	// 新版 Debian/Ubuntu 用 deb822 分片文件，一并改写，避免旧文件继续生效。
	if info.Family == sysinfo.FamilyDebian {
		component := "main restricted universe multiverse"
		path := "/ubuntu/"
		if !useUbuntu {
			component = "main contrib non-free non-free-firmware"
			path = "/debian/"
		}
		deb822 := fmt.Sprintf(`Types: deb
URIs: %s://%s%s
Suites: %s %s-updates %s-security
Components: %s
Signed-By: /usr/share/keyrings/%s-archive-keyring.gpg
`, p.Protocol, host, path, suite, suite, suite, component, map[bool]string{true: "ubuntu", false: "debian"}[useUbuntu])
		files = append(files, FileChange{
			Path:    "/etc/apt/sources.list.d/lqd-mirror.sources",
			Content: deb822,
			Mode:    0o644,
		})
	}
	return files
}

func rhelRepos(info *sysinfo.Info, p Provider) []FileChange {
	host := p.Host
	if host == "" {
		host = "mirrorlist.centos.org"
	}
	ver := info.VersionID
	if ver == "" {
		ver = "9"
	}
	var b strings.Builder
	for _, repo := range []string{"BaseOS", "AppStream", "extras"} {
		fmt.Fprintf(&b, "[%s]\nname=%s\nbaseurl=%s://%s/%s/%s/os/$basearch/\nenabled=1\ngpgcheck=1\n\n",
			strings.ToLower(repo), repo, p.Protocol, host, info.ID, ver)
	}
	return []FileChange{{
		Path:    "/etc/yum.repos.d/lqd-mirror.repo",
		Content: b.String(),
		Mode:    0o644,
	}}
}

func pacmanMirrorlist(p Provider) string {
	host := p.Host
	if host == "" {
		return "Server = https://mirror.rackspace.com/archlinux/$repo/os/$arch\n"
	}
	var b strings.Builder
	b.WriteString("# 由 lqd 生成\n")
	fmt.Fprintf(&b, "Server = %s://%s/archlinux/$repo/os/$arch\n", p.Protocol, host)
	return b.String()
}

func alpineRepos(p Provider) []FileChange {
	host := p.Host
	if host == "" {
		host = "dl-cdn.alpinelinux.org"
	}
	content := fmt.Sprintf("%s://%s/alpine/v3.20/main\n%s://%s/alpine/v3.20/community\n",
		p.Protocol, host, p.Protocol, host)
	return []FileChange{{
		Path:    "/etc/apk/repositories",
		Content: content,
		Mode:    0o644,
	}}
}

func zypperRepo(info *sysinfo.Info, p Provider) string {
	host := p.Host
	if host == "" {
		host = "download.opensuse.org"
	}
	return fmt.Sprintf("[lqd-mirror]\nname=lqd mirror\nenabled=1\nautorefresh=1\nbaseurl=%s://%s/distribution/leap/$releasever/repo/oss/\ntype=rpm-md\n",
		p.Protocol, host)
}

// Backup 把即将修改的文件备份到 dir，返回可回滚的映射。
func (p *Plan) Backup(dir string) (map[string]string, error) {
	if err := os.MkdirAll(dir, 0o755); err != nil {
		return nil, err
	}
	stamp := time.Now().Format("20060102-150405")
	backups := map[string]string{}
	for _, f := range p.Files {
		b, err := os.ReadFile(f.Path)
		if err != nil {
			continue // 文件原本不存在，回滚时删除即可
		}
		dst := filepath.Join(dir, stamp+"-"+strings.ReplaceAll(strings.TrimPrefix(f.Path, "/"), "/", "_"))
		if err := os.WriteFile(dst, b, 0o644); err != nil {
			return backups, err
		}
		backups[f.Path] = dst
	}
	return backups, nil
}

// Apply 写入所有文件。需要写权限。
func (p *Plan) Apply() error {
	for _, f := range p.Files {
		if err := os.MkdirAll(filepath.Dir(f.Path), 0o755); err != nil {
			return fmt.Errorf("创建目录 %s: %w", filepath.Dir(f.Path), err)
		}
		if err := os.WriteFile(f.Path, []byte(f.Content), os.FileMode(f.Mode)); err != nil {
			return fmt.Errorf("写入 %s: %w", f.Path, err)
		}
	}
	return nil
}

// Restore 用备份回滚。
func Restore(backups map[string]string) error {
	var errs []string
	for path, bak := range backups {
		b, err := os.ReadFile(bak)
		if err != nil {
			errs = append(errs, fmt.Sprintf("读取备份 %s: %v", bak, err))
			continue
		}
		if err := os.WriteFile(path, b, 0o644); err != nil {
			errs = append(errs, fmt.Sprintf("恢复 %s: %v", path, err))
		}
	}
	if len(errs) > 0 {
		return fmt.Errorf("%s", strings.Join(errs, "; "))
	}
	return nil
}

// Verify 执行更新索引命令，确认换源可用。
func (p *Plan) Verify(ctx context.Context, run func(ctx context.Context, name string, args ...string) error) error {
	for _, cmd := range p.Commands {
		if len(cmd) == 0 {
			continue
		}
		if err := run(ctx, cmd[0], cmd[1:]...); err != nil {
			return fmt.Errorf("%s 失败: %w", strings.Join(cmd, " "), err)
		}
	}
	return nil
}

// Rank 按延迟给镜像站排序，供 auto 选择。probe 由调用方注入以方便测试。
func Rank(ctx context.Context, probe func(ctx context.Context, host string) (time.Duration, error)) []Provider {
	type scored struct {
		p   Provider
		dur time.Duration
	}
	var out []scored
	for _, p := range Providers {
		if p.Key == "official" {
			continue
		}
		d, err := probe(ctx, p.Host)
		if err != nil {
			continue
		}
		out = append(out, scored{p, d})
	}
	sort.Slice(out, func(i, j int) bool { return out[i].dur < out[j].dur })
	res := make([]Provider, 0, len(out))
	for _, s := range out {
		res = append(res, s.p)
	}
	return res
}

// DefaultProbe 用 curl 测镜像站首页耗时。
func DefaultProbe(ctx context.Context, host string) (time.Duration, error) {
	start := time.Now()
	cctx, cancel := context.WithTimeout(ctx, 6*time.Second)
	defer cancel()
	cmd := exec.CommandContext(cctx, "curl", "-sS", "-o", "/dev/null",
		"--max-time", "5", fmt.Sprintf("https://%s/", host))
	if err := cmd.Run(); err != nil {
		return 0, err
	}
	return time.Since(start), nil
}
