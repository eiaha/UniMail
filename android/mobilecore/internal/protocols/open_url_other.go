package protocols

import (
	"fmt"
	"os/exec"
	"runtime"
)

func OpenSystemURL(target string) error {
	switch runtime.GOOS {
	case "darwin":
		return exec.Command("open", target).Start()
	case "android":
		return fmt.Errorf("OAuth opener callback required on Android for %s", target)
	default:
		return exec.Command("xdg-open", target).Start()
	}
}
