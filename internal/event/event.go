// Package event 定义 lqd 与前端（TUI / GUI）之间的流式事件协议。
//
// 所有命令都通过 Emitter 输出。默认输出人类可读文本；带 --json 时输出
// NDJSON，每行一个 JSON 对象，GUI 逐行解析。
package event

import (
	"encoding/json"
	"fmt"
	"io"
	"sync"
)

// Level 表示一条事件的语义级别。
type Level string

const (
	LevelInfo    Level = "info"
	LevelStep    Level = "step"
	LevelWarn    Level = "warn"
	LevelError   Level = "error"
	LevelSuccess Level = "success"
	LevelResult  Level = "result"
)

// Status 是步骤状态。
type Status string

const (
	StatusRunning Status = "running"
	StatusDone    Status = "done"
	StatusFailed  Status = "failed"
	StatusSkipped Status = "skipped"
)

// Event 是一条事件。字段按需填，JSON 省略空值。
type Event struct {
	Type    string         `json:"type"`
	Level   Level          `json:"level,omitempty"`
	ID      string         `json:"id,omitempty"`
	Status  Status         `json:"status,omitempty"`
	Message string         `json:"message,omitempty"`
	Data    map[string]any `json:"data,omitempty"`
}

// Emitter 串行化输出，避免并发写乱序。
type Emitter struct {
	mu   sync.Mutex
	w    io.Writer
	json bool
}

// New 创建一个 Emitter。jsonMode 为 true 时输出 NDJSON。
// w 为 nil 时输出被丢弃，方便测试与静默模式。
func New(w io.Writer, jsonMode bool) *Emitter {
	if w == nil {
		w = io.Discard
	}
	return &Emitter{w: w, json: jsonMode}
}

func (e *Emitter) emit(ev Event) {
	e.mu.Lock()
	defer e.mu.Unlock()
	if e.json {
		enc := json.NewEncoder(e.w)
		enc.SetEscapeHTML(false)
		_ = enc.Encode(ev)
		return
	}
	prefix := "  "
	switch ev.Level {
	case LevelError:
		prefix = "  ✗ "
	case LevelWarn:
		prefix = "  ! "
	case LevelSuccess:
		prefix = "  ✓ "
	case LevelStep:
		switch ev.Status {
		case StatusRunning:
			prefix = "  › "
		case StatusDone:
			prefix = "  ✓ "
		case StatusFailed:
			prefix = "  ✗ "
		case StatusSkipped:
			prefix = "  – "
		default:
			prefix = "  · "
		}
	}
	if ev.Message != "" {
		fmt.Fprintf(e.w, "%s%s\n", prefix, ev.Message)
	}
}

// Info 输出一条普通信息。
func (e *Emitter) Info(msg string, args ...any) {
	e.emit(Event{Type: "log", Level: LevelInfo, Message: fmt.Sprintf(msg, args...)})
}

// Warn 输出警告。
func (e *Emitter) Warn(msg string, args ...any) {
	e.emit(Event{Type: "log", Level: LevelWarn, Message: fmt.Sprintf(msg, args...)})
}

// Error 输出错误。
func (e *Emitter) Error(msg string, args ...any) {
	e.emit(Event{Type: "log", Level: LevelError, Message: fmt.Sprintf(msg, args...)})
}

// Success 输出成功。
func (e *Emitter) Success(msg string, args ...any) {
	e.emit(Event{Type: "log", Level: LevelSuccess, Message: fmt.Sprintf(msg, args...)})
}

// Step 标记一个步骤的状态变化。
func (e *Emitter) Step(id string, status Status, msg string, args ...any) {
	e.emit(Event{Type: "step", Level: LevelStep, ID: id, Status: status, Message: fmt.Sprintf(msg, args...)})
}

// Result 输出结构化结果。
func (e *Emitter) Result(id string, data map[string]any) {
	e.emit(Event{Type: "result", Level: LevelResult, ID: id, Data: data})
}

// Progress 输出一个数值进度（0-100）。
func (e *Emitter) Progress(id string, percent int, msg string) {
	e.emit(Event{
		Type:    "progress",
		ID:      id,
		Message: msg,
		Data:    map[string]any{"percent": percent},
	})
}
