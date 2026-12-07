package sysinfo

import (
	"errors"
	"testing"
)

func TestParseRelease(t *testing.T) {
	content := `NAME="Ubuntu"
VERSION="24.04.5 LTS (Noble Numbat)"
ID=ubuntu
ID_LIKE=debian
VERSION_ID="24.04"
VERSION_CODENAME=noble
PRETTY_NAME="Ubuntu 24.04.5 LTS"
# 注释行
HOME_URL="https://www.ubuntu.com/"
`
	r := ParseRelease(content)
	cases := map[string]string{
		"NAME": "Ubuntu", "ID": "ubuntu", "ID_LIKE": "debian",
		"VERSION_ID": "24.04", "VERSION_CODENAME": "noble",
		"PRETTY_NAME": "Ubuntu 24.04.5 LTS",
		"HOME_URL":    "https://www.ubuntu.com/",
	}
	for k, want := range cases {
		if got := r[k]; got != want {
			t.Errorf("%s = %q, want %q", k, got, want)
		}
	}
}

func TestFamilyFromID(t *testing.T) {
	cases := []struct {
		id     string
		idLike []string
		want   Family
	}{
		{"ubuntu", nil, FamilyDebian},
		{"debian", nil, FamilyDebian},
		{"linuxmint", []string{"ubuntu", "debian"}, FamilyDebian},
		{"rocky", []string{"rhel", "centos"}, FamilyRHEL},
		{"centos", nil, FamilyRHEL},
		{"fedora", nil, FamilyRHEL},
		{"openeuler", nil, FamilyRHEL},
		{"arch", nil, FamilyArch},
		{"manjaro", []string{"arch"}, FamilyArch},
		{"alpine", nil, FamilyAlpine},
		{"opensuse-leap", []string{"suse"}, FamilySUSE},
		{"gentoo", nil, FamilyUnknown},
		{"", nil, FamilyUnknown},
	}
	for _, c := range cases {
		if got := FamilyFromID(c.id, c.idLike); got != c.want {
			t.Errorf("FamilyFromID(%q, %v) = %q, want %q", c.id, c.idLike, got, c.want)
		}
	}
}

func TestPMFor(t *testing.T) {
	cases := map[Family]PackageManager{
		FamilyDebian:  PMAPT,
		FamilyRHEL:    PMDNF,
		FamilyArch:    PMPACMAN,
		FamilyAlpine:  PMAPK,
		FamilySUSE:    PMZYPPER,
		FamilyUnknown: "",
	}
	for f, want := range cases {
		if got := PMFor(f); got != want {
			t.Errorf("PMFor(%q) = %q, want %q", f, got, want)
		}
	}
}

func fakeFS(files map[string]string, bins []string) (func(string) ([]byte, error), func(string) (string, error)) {
	read := func(p string) ([]byte, error) {
		if c, ok := files[p]; ok {
			return []byte(c), nil
		}
		return nil, errors.New("not found")
	}
	look := func(name string) (string, error) {
		for _, b := range bins {
			if b == name {
				return "/usr/bin/" + name, nil
			}
		}
		return "", errors.New("not found")
	}
	return read, look
}

func TestDetectUbuntu(t *testing.T) {
	read, look := fakeFS(map[string]string{
		"/etc/os-release": `PRETTY_NAME="Ubuntu 24.04.5 LTS"
ID=ubuntu
ID_LIKE=debian
VERSION_ID="24.04"
VERSION_CODENAME=noble
`,
		"/proc/sys/kernel/osrelease": "6.8.0-generic\n",
	}, []string{"apt-get", "systemctl", "sudo"})

	info, err := Detect(read, look)
	if err != nil {
		t.Fatal(err)
	}
	if info.Family != FamilyDebian {
		t.Errorf("Family = %q", info.Family)
	}
	if info.PM != PMAPT {
		t.Errorf("PM = %q", info.PM)
	}
	if info.Codename != "noble" {
		t.Errorf("Codename = %q", info.Codename)
	}
	if !info.HasSystemd {
		t.Error("HasSystemd 应为 true")
	}
	if !info.Sudo {
		t.Error("Sudo 应为 true")
	}
}

func TestDetectMissingRelease(t *testing.T) {
	read, look := fakeFS(map[string]string{}, []string{"pacman"})
	info, err := Detect(read, look)
	if err != nil {
		t.Fatal(err)
	}
	if info.Family != FamilyUnknown {
		t.Errorf("Family = %q, want unknown", info.Family)
	}
	if info.PM != PMPACMAN {
		t.Errorf("PM = %q, want pacman（应回退到可用包管理器）", info.PM)
	}
	if len(info.Warnings) == 0 {
		t.Error("应记录警告")
	}
}

func TestDetectRHELFallsBackToYum(t *testing.T) {
	read, look := fakeFS(map[string]string{
		"/etc/os-release": "ID=centos\nVERSION_ID=\"7\"\n",
	}, []string{"yum"})
	info, err := Detect(read, look)
	if err != nil {
		t.Fatal(err)
	}
	if info.Family != FamilyRHEL {
		t.Errorf("Family = %q", info.Family)
	}
	if info.PM != PMYUM {
		t.Errorf("PM = %q, want yum", info.PM)
	}
}
