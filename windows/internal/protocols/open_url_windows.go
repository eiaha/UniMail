//go:build windows

package protocols

import (
	"fmt"
	"syscall"
	"unsafe"
)

var (
	shell32URL       = syscall.NewLazyDLL("shell32.dll")
	procShellExecute = shell32URL.NewProc("ShellExecuteW")
)

// OpenSystemURL opens arbitrarily long URLs (including 400+ char OAuth 2.0 PKCE links)
// directly via Win32 ShellExecuteW with zero shell-escaping bugs or cmd.exe truncation.
func OpenSystemURL(target string) error {
	verb, err := syscall.UTF16PtrFromString("open")
	if err != nil {
		return err
	}
	uri, err := syscall.UTF16PtrFromString(target)
	if err != nil {
		return err
	}
	const swShowNormal = 1
	r, _, _ := procShellExecute.Call(
		0,
		uintptr(unsafe.Pointer(verb)),
		uintptr(unsafe.Pointer(uri)),
		0,
		0,
		swShowNormal,
	)
	if r <= 32 {
		return fmt.Errorf("ShellExecuteW failed with code %d", r)
	}
	return nil
}
