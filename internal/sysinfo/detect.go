// Package sysinfo 识别 Linux 发行版、版本、架构与包管理器，
// 为换源和安装计划提供事实依据。
package sysinfo

import (
	"bufio"
	"fmt"
	"os"
	"os/exec"
	"runtime"
	"strings"
)

// Family 是发行版家族，决定包管理器与换源策略。
type Family string

const (
	FamilyDebian  Family = "debian" // Debian / Ubuntu / Mint / Pop / Kali / Deepin / UOS
	FamilyRHEL    Family = "rhel"   // RHEL / CentOS / Rocky / Alma / Fedora / openEuler / Anolis
	FamilyArch    Family = "arch"   // Arch / Manjaro / EndeavourOS
	FamilyAlpine  Family = "alpine" // Alpine
	FamilySUSE    Family = "suse"   // openSUSE / SLES
	FamilyUnknown Family = "unknown"
)

// PackageManager 是包管理器标识。
type PackageManager string

const (
	PMAPT    PackageManager = "apt"
	PMDNF    PackageManager = "dnf"
	PMYUM    PackageManager = "yum"
	PMPACMAN PackageManager = "pacman"
	PMAPK    PackageManager = "apk"
	PMZYPPER PackageManager = "zypper"
)

// Info 是探测结果。
type Info struct {
	OSRelease  string            `json:"osRelease"` // PRETTY_NAME
	ID         string            `json:"id"`        // ID，例如 ubuntu
	IDLike     []string          `json:"idLike"`    // ID_LIKE
	VersionID  string            `json:"versionId"` // VERSION_ID
	Version    string            `json:"version"`   // VERSION
	Codename   string            `json:"codename"`  // VERSION_CODENAME
	Family     Family            `json:"family"`
	PM         PackageManager    `json:"packageManager"`
	PMVersion  string            `json:"pmVersion"`
	Arch       string            `json:"arch"`
	Kernel     string            `json:"kernel"`
	Libc       string            `json:"libc"`
	HasSystemd bool              `json:"hasSystemd"`
	IsRoot     bool              `json:"isRoot"`
	Sudo       bool              `json:"sudo"`
	Shell      string            `json:"shell"`
	Env        map[string]string `json:"env"`
	Warnings   []string          `json:"warnings,omitempty"`
}

// ReleaseFile 是 /etc/os-release 解析后的键值。
type ReleaseFile map[string]string

// ParseRelease 解析 os-release 格式内容。
func ParseRelease(content string) ReleaseFile {
	out := ReleaseFile{}
	sc := bufio.NewScanner(strings.NewReader(content))
	for sc.Scan() {
		line := strings.TrimSpace(sc.Text())
		if line == "" || strings.HasPrefix(line, "#") {
			continue
		}
		k, v, ok := strings.Cut(line, "=")
		if !ok {
			continue
		}
		v = strings.TrimSpace(v)
		v = strings.Trim(v, `"'`)
		out[strings.TrimSpace(k)] = v
	}
	return out
}

// FamilyFromID 由 ID / ID_LIKE 推断家族。
func FamilyFromID(id string, idLike []string) Family {
	all := append([]string{strings.ToLower(id)}, idLike...)
	has := func(names ...string) bool {
		for _, a := range all {
			for _, n := range names {
				if strings.EqualFold(strings.TrimSpace(a), n) {
					return true
				}
			}
		}
		return false
	}
	switch {
	case has("debian", "ubuntu", "linuxmint", "pop", "kali", "deepin", "uos", "raspbian", "devuan", "elementary", "zorin", "neon"):
		return FamilyDebian
	case has("rhel", "centos", "rocky", "almalinux", "fedora", "openeuler", "anolis", "amzn", "ol", "cloudlinux", "kylin"):
		return FamilyRHEL
	case has("arch", "manjaro", "endeavouros", "artix", "garuda"):
		return FamilyArch
	case has("alpine", "postmarketos"):
		return FamilyAlpine
	case has("opensuse", "opensuse-leap", "opensuse-tumbleweed", "sles", "suse"):
		return FamilySUSE
	}
	return FamilyUnknown
}

// PMFor 返回家族对应的包管理器。
func PMFor(f Family) PackageManager {
	switch f {
	case FamilyDebian:
		return PMAPT
	case FamilyRHEL:
		return PMDNF
	case FamilyArch:
		return PMPACMAN
	case FamilyAlpine:
		return PMAPK
	case FamilySUSE:
		return PMZYPPER
	}
	return ""
}

// Detect 采集当前系统信息。readFile 允许测试注入。
func Detect(readFile func(string) ([]byte, error), lookPath func(string) (string, error)) (*Info, error) {
	if readFile == nil {
		readFile = os.ReadFile
	}
	if lookPath == nil {
		lookPath = exec.LookPath
	}

	info := &Info{
		Arch: runtime.GOARCH,
		Env:  map[string]string{},
	}

	var rel ReleaseFile
	for _, p := range []string{"/etc/os-release", "/usr/lib/os-release"} {
		if b, err := readFile(p); err == nil {
			rel = ParseRelease(string(b))
			break
		}
	}
	if rel == nil {
		info.Warnings = append(info.Warnings, "未找到 /etc/os-release，无法识别发行版")
		rel = ReleaseFile{}
	}

	info.OSRelease = rel["PRETTY_NAME"]
	if info.OSRelease == "" {
		info.OSRelease = rel["NAME"]
	}
	info.ID = strings.ToLower(rel["ID"])
	if like := rel["ID_LIKE"]; like != "" {
		info.IDLike = strings.Fields(strings.ToLower(like))
	}
	info.VersionID = rel["VERSION_ID"]
	info.Version = rel["VERSION"]
	info.Codename = rel["VERSION_CODENAME"]
	if info.Codename == "" {
		info.Codename = strings.ToLower(rel["UBUNTU_CODENAME"])
	}

	info.Family = FamilyFromID(info.ID, info.IDLike)
	info.PM = PMFor(info.Family)

	// RHEL 家族里 dnf 不存在时退回 yum。
	if info.PM == PMDNF {
		if _, err := lookPath("dnf"); err != nil {
			if _, err := lookPath("yum"); err == nil {
				info.PM = PMYUM
			}
		}
	}
	// 家族未知时按可用的包管理器兜底。
	if info.PM == "" {
		for _, c := range []struct {
			bin string
			pm  PackageManager
		}{{"apt-get", PMAPT}, {"dnf", PMDNF}, {"yum", PMYUM}, {"pacman", PMPACMAN}, {"apk", PMAPK}, {"zypper", PMZYPPER}} {
			if _, err := lookPath(c.bin); err == nil {
				info.PM = c.pm
				info.Warnings = append(info.Warnings,
					fmt.Sprintf("发行版未知，按可用包管理器 %s 处理", c.pm))
				break
			}
		}
	}

	if b, err := readFile("/proc/sys/kernel/osrelease"); err == nil {
		info.Kernel = strings.TrimSpace(string(b))
	}

	// libc：glibc 优先，其次 musl。
	if out, err := exec.Command("ldd", "--version").Output(); err == nil {
		first := strings.SplitN(string(out), "\n", 2)[0]
		info.Libc = strings.TrimSpace(first)
		if strings.Contains(strings.ToLower(first), "musl") {
			info.Libc = "musl"
		}
	}

	if _, err := lookPath("systemctl"); err == nil {
		info.HasSystemd = true
	}
	info.IsRoot = os.Geteuid() == 0
	if _, err := lookPath("sudo"); err == nil {
		info.Sudo = true
	}
	info.Shell = os.Getenv("SHELL")

	// 记录会影响安装决策的环境变量，但不记录任何密钥。
	for _, k := range []string{"HOME", "PATH", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_BIN_HOME"} {
		if v := os.Getenv(k); v != "" {
			info.Env[k] = v
		}
	}

	if info.Arch != "amd64" && info.Arch != "arm64" {
		info.Warnings = append(info.Warnings,
			fmt.Sprintf("架构 %s 未在官方预编译包覆盖范围内，部分组件可能回退到源码构建", info.Arch))
	}

	return info, nil
}

// Summary 返回一行可读摘要。
func (i *Info) Summary() string {
	name := i.OSRelease
	if name == "" {
		name = i.ID
	}
	if name == "" {
		name = "未知发行版"
	}
	return fmt.Sprintf("%s · %s · %s", name, i.Arch, i.PM)
}

// NeedsPrivilege 报告换源与系统包安装是否需要提权。
func (i *Info) NeedsPrivilege() bool { return !i.IsRoot }
