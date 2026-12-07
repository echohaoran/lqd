package cli

import (
	"context"
	"fmt"
	"strings"
	"time"

	"github.com/charmbracelet/bubbles/spinner"
	tea "github.com/charmbracelet/bubbletea"
	"github.com/charmbracelet/lipgloss"

	"github.com/echohaoran/lqd/internal/event"
	"github.com/echohaoran/lqd/internal/execx"
	"github.com/echohaoran/lqd/internal/install"
	"github.com/echohaoran/lqd/internal/sysinfo"
)

// 配色沿用黑白灰＋红。
var (
	colInk    = lipgloss.Color("#F1F1F1")
	colMuted  = lipgloss.Color("#8A8A8A")
	colAccent = lipgloss.Color("#FF4747")
	colLine   = lipgloss.Color("#3A3A3A")
	colOK     = lipgloss.Color("#D8D8D8")

	styleTitle = lipgloss.NewStyle().Bold(true).Foreground(colInk)
	styleDim   = lipgloss.NewStyle().Foreground(colMuted)
	styleAcc   = lipgloss.NewStyle().Foreground(colAccent)
	styleOK    = lipgloss.NewStyle().Foreground(colOK)
	styleBox   = lipgloss.NewStyle().Border(lipgloss.RoundedBorder()).BorderForeground(colLine).Padding(0, 2)
)

type item struct {
	comp      install.Component
	installed bool
	version   string
	selected  bool
	status    string
}

type logLine struct {
	text  string
	level event.Level
	at    time.Time
}

type stage int

const (
	stageSelect stage = iota
	stageRunning
	stageDone
)

type model struct {
	info    *sysinfo.Info
	items   []item
	cursor  int
	width   int
	height  int
	stage   stage
	logs    []logLine
	spin    spinner.Model
	results []install.Result
	cancel  context.CancelFunc
	scroll  int
	program *tea.Program
}

type tickMsg time.Time

type logMsg logLine
type doneMsg []install.Result

func newModel(info *sysinfo.Info) *model {
	sp := spinner.New()
	sp.Spinner = spinner.Dot
	sp.Style = styleAcc

	runner := execx.New(nil)
	probe := &install.Installer{Emit: event.New(nil, true), Run: runner, Info: info}

	var items []item
	for _, c := range install.Registry {
		present, ver := probe.Detect(c)
		items = append(items, item{comp: c, installed: present, version: ver})
	}
	return &model{info: info, items: items, spin: sp}
}

func (m *model) Init() tea.Cmd {
	return m.spin.Tick
}

func (m *model) Update(msg tea.Msg) (tea.Model, tea.Cmd) {
	switch msg := msg.(type) {
	case tea.WindowSizeMsg:
		m.width, m.height = msg.Width, msg.Height
		return m, nil

	case spinner.TickMsg:
		var cmd tea.Cmd
		m.spin, cmd = m.spin.Update(msg)
		return m, cmd

	case logMsg:
		m.logs = append(m.logs, logLine(msg))
		if len(m.logs) > 500 {
			m.logs = m.logs[len(m.logs)-500:]
		}
		return m, nil

	case doneMsg:
		m.results = msg
		m.stage = stageDone
		return m, nil

	case tea.KeyMsg:
		switch msg.String() {
		case "ctrl+c", "q":
			if m.stage == stageRunning && m.cancel != nil {
				m.cancel()
				return m, nil
			}
			return m, tea.Quit
		case "esc":
			if m.stage == stageRunning && m.cancel != nil {
				m.cancel()
				return m, nil
			}
			if m.stage == stageDone {
				m.stage = stageSelect
				m.logs = nil
				return m, nil
			}
			return m, tea.Quit
		}

		if m.stage == stageSelect {
			switch msg.String() {
			case "up", "k":
				if m.cursor > 0 {
					m.cursor--
				}
			case "down", "j":
				if m.cursor < len(m.items)-1 {
					m.cursor++
				}
			case " ", "x":
				if m.items[m.cursor].installed {
					return m, nil
				}
				m.items[m.cursor].selected = !m.items[m.cursor].selected
			case "a":
				all := true
				for _, it := range m.items {
					if !it.selected && !it.installed {
						all = false
					}
				}
				for i := range m.items {
					m.items[i].selected = !all && !m.items[i].installed
				}
			case "enter":
				var keys []string
				for _, it := range m.items {
					if it.selected && !it.installed {
						keys = append(keys, it.comp.Key)
					}
				}
				if len(keys) == 0 {
					return m, nil
				}
				m.stage = stageRunning
				m.logs = nil
				ctx, cancel := context.WithCancel(context.Background())
				m.cancel = cancel
				return m, tea.Batch(m.spin.Tick, m.startInstall(ctx, keys))
			}
		}
		if m.stage == stageRunning || m.stage == stageDone {
			switch msg.String() {
			case "up", "k":
				m.scroll++
			case "down", "j":
				if m.scroll > 0 {
					m.scroll--
				}
			}
		}
	}
	return m, nil
}

func (m *model) startInstall(ctx context.Context, keys []string) tea.Cmd {
	ch := make(chan logLine, 256)
	em := event.New(&teaWriter{ch: ch}, false)

	// 后台读取日志并转成 tea.Msg，让界面边装边显示。
	go func() {
		for l := range ch {
			l := l
			if m.program != nil {
				m.program.Send(logMsg(l))
			}
		}
	}()

	return func() tea.Msg {
		runner := execx.New(nil)
		inst := &install.Installer{Emit: em, Run: runner, Info: m.info}
		results, _ := inst.InstallMany(ctx, keys)
		close(ch)
		return doneMsg(results)
	}
}

// teaWriter 把 Emitter 的输出按行送到 channel。
type teaWriter struct {
	buf strings.Builder
	ch  chan<- logLine
}

func (w *teaWriter) Write(p []byte) (int, error) {
	w.buf.Write(p)
	s := w.buf.String()
	for {
		i := strings.IndexByte(s, '\n')
		if i < 0 {
			break
		}
		line := s[:i]
		s = s[i+1:]
		if strings.TrimSpace(line) != "" && w.ch != nil {
			w.ch <- logLine{text: line, level: event.LevelInfo, at: time.Now()}
		}
	}
	w.buf.Reset()
	w.buf.WriteString(s)
	return len(p), nil
}

func (m *model) View() string {
	var b strings.Builder

	b.WriteString(styleTitle.Render(" LQD · Linux Quick Deployment"))
	b.WriteString("\n")
	if m.info != nil {
		b.WriteString(styleDim.Render(" " + m.info.Summary()))
	}
	b.WriteString("\n\n")

	switch m.stage {
	case stageSelect:
		b.WriteString(m.viewSelect())
	case stageRunning, stageDone:
		b.WriteString(m.viewRun())
	}

	b.WriteString("\n")
	b.WriteString(styleDim.Render(m.helpLine()))
	return b.String()
}

func (m *model) viewSelect() string {
	var b strings.Builder
	b.WriteString(styleDim.Render(" 空格 选择 · a 全选 · Enter 开始安装 · q 退出"))
	b.WriteString("\n\n")

	kindName := map[install.Kind]string{
		install.KindAgent: "AI Agent CLI",
		install.KindDev:   "开发环境",
		install.KindTool:  "基础工具",
	}
	last := install.Kind("")
	for i, it := range m.items {
		if it.comp.Kind != last {
			last = it.comp.Kind
			b.WriteString(styleAcc.Render(" " + kindName[it.comp.Kind]))
			b.WriteString("\n")
		}
		cursor := "  "
		if i == m.cursor {
			cursor = styleAcc.Render("▸ ")
		}
		check := "[ ]"
		if it.installed {
			check = styleDim.Render("[已装]")
		} else if it.selected {
			check = styleAcc.Render("[✓]")
		}
		name := it.comp.Key
		if len(name) < 14 {
			name += strings.Repeat(" ", 14-len(name))
		}
		line := fmt.Sprintf("%s%s %s %s", cursor, check, styleTitle.Render(name), styleDim.Render(it.comp.Description))
		if i == m.cursor {
			line = lipgloss.NewStyle().Background(lipgloss.Color("#241414")).Render(line)
		}
		b.WriteString(line + "\n")
	}
	return b.String()
}

func (m *model) viewRun() string {
	var b strings.Builder
	head := styleDim.Render(" 安装日志")
	if m.stage == stageRunning {
		head = m.spin.View() + styleDim.Render(" 安装中…  Esc 取消")
	}
	b.WriteString(head + "\n")
	b.WriteString(styleDim.Render(strings.Repeat("─", min(64, max(20, m.width-4)))) + "\n")

	lines := m.logs
	if m.height > 0 {
		limit := m.height - 12
		if limit < 6 {
			limit = 6
		}
		if len(lines) > limit {
			lines = lines[len(lines)-limit:]
		}
	}
	for _, l := range lines {
		s := l.text
		switch {
		case strings.Contains(s, "✓"):
			b.WriteString(styleOK.Render(s) + "\n")
		case strings.Contains(s, "✗"):
			b.WriteString(styleAcc.Render(s) + "\n")
		default:
			b.WriteString(s + "\n")
		}
	}

	if m.stage == stageDone {
		b.WriteString("\n")
		var ok, bad int
		for _, r := range m.results {
			switch r.Status {
			case "failed":
				bad++
			case "installed":
				ok++
			}
		}
		b.WriteString(styleTitle.Render(fmt.Sprintf(" 完成：新装 %d 个，失败 %d 个", ok, bad)) + "\n")
		for _, r := range m.results {
			if r.Status == "failed" {
				b.WriteString(styleAcc.Render(fmt.Sprintf("   ✗ %s：%s", r.Name, r.Error)) + "\n")
				if r.Manual != "" {
					b.WriteString(styleDim.Render(fmt.Sprintf("     手动命令：%s", r.Manual)) + "\n")
				}
			}
		}
	}
	return b.String()
}

func (m *model) helpLine() string {
	switch m.stage {
	case stageSelect:
		return " ↑↓ 移动 · 空格 选择 · a 全选 · Enter 安装 · q 退出"
	case stageRunning:
		return " Esc 取消安装"
	default:
		return " Esc 返回 · q 退出"
	}
}

func min(a, b int) int {
	if a < b {
		return a
	}
	return b
}

func max(a, b int) int {
	if a > b {
		return a
	}
	return b
}

func tuiRun(args []string) int {
	info, err := sysinfo.Detect(nil, nil)
	if err != nil {
		fmt.Printf("检测失败：%v\n", err)
		return 1
	}
	m := newModel(info)
	p := tea.NewProgram(m, tea.WithAltScreen())
	m.program = p
	if _, err := p.Run(); err != nil {
		fmt.Printf("界面启动失败：%v\n", err)
		return 1
	}
	return 0
}
