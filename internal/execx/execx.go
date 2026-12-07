// Package execx 提供 install.Runner 的实现。
package execx

import (
	"bufio"
	"context"
	"fmt"
	"os"
	"os/exec"
	"strings"
	"sync"
)

// Runner 是 install.Runner 的默认实现。
type Runner struct {
	onLine func(string)
}

// New 创建 Runner。onLine 可为 nil。
func New(onLine func(string)) *Runner {
	return &Runner{onLine: onLine}
}

// Run 执行命令，把输出逐行回调。
func (r *Runner) Run(ctx context.Context, name string, args ...string) error {
	cmd := exec.CommandContext(ctx, name, args...)
	cmd.Env = os.Environ()

	stdout, err := cmd.StdoutPipe()
	if err != nil {
		return err
	}
	stderr, err := cmd.StderrPipe()
	if err != nil {
		return err
	}
	if err := cmd.Start(); err != nil {
		return err
	}

	var wg sync.WaitGroup
	wg.Add(2)
	scan := func(sc *bufio.Scanner) {
		defer wg.Done()
		for sc.Scan() {
			if r.onLine != nil {
				r.onLine(sc.Text())
			}
		}
	}
	go scan(bufio.NewScanner(stdout))
	go scan(bufio.NewScanner(stderr))
	wg.Wait()

	if err := cmd.Wait(); err != nil {
		return fmt.Errorf("%s %s: %w", name, strings.Join(args, " "), err)
	}
	return nil
}

// Output 执行命令并返回合并输出。
func (r *Runner) Output(ctx context.Context, name string, args ...string) (string, error) {
	cmd := exec.CommandContext(ctx, name, args...)
	out, err := cmd.CombinedOutput()
	return string(out), err
}

// LookPath 查找可执行文件。
func (r *Runner) LookPath(name string) (string, error) {
	return exec.LookPath(name)
}
