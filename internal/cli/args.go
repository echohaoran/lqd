package cli

import "strings"

// boolFlags 是已知的布尔选项：出现时不消耗后面的参数。
var boolFlags = map[string]bool{
	"json": true, "dry-run": true, "yes": true, "all": true,
	"auto": true, "restore": true, "help": true, "version": true,
	"h": true, "v": true,
}

// reorderArgs 把 --flag 形式的选项移到位置参数之前。
//
// Go 的 flag 包遇到第一个非选项参数就停止解析，所以
// `lqd install node --json` 里的 --json 会被当成普通参数。
// 这个函数让 `命令 位置参数 --选项` 也能正常工作，
// 并保持带值选项与其值相邻。
func reorderArgs(args []string) []string {
	var flags, positional []string
	for i := 0; i < len(args); i++ {
		a := args[i]
		if a == "--" {
			positional = append(positional, args[i+1:]...)
			break
		}
		if !strings.HasPrefix(a, "-") || a == "-" {
			positional = append(positional, a)
			continue
		}
		flags = append(flags, a)
		name := strings.TrimLeft(a, "-")
		if strings.Contains(name, "=") || boolFlags[name] {
			continue
		}
		// 带值选项：把紧随其后的值一并移到前面。
		if i+1 < len(args) && !strings.HasPrefix(args[i+1], "-") {
			flags = append(flags, args[i+1])
			i++
		}
	}
	return append(flags, positional...)
}
