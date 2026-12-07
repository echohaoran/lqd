package main

import (
	"os"

	"github.com/echohaoran/lqd/internal/cli"
)

func main() {
	os.Exit(cli.Run(os.Args[1:]))
}
