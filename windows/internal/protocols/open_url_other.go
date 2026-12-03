//go:build !windows

package protocols

import (
	"os/exec"
	"runtime"
)

func OpenSystemURL(target string) error {
	if runtime.GOOS == "darwin" {
		return exec.Command("open", target).Start()
	}
	return exec.Command("xdg-open", target).Start()
}
