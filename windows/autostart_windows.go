//go:build windows

package main

import (
	"fmt"
	"os"
	"syscall"
	"unsafe"
)

var (
	advapi32            = syscall.NewLazyDLL("advapi32.dll")
	procRegOpenKeyExW   = advapi32.NewProc("RegOpenKeyExW")
	procRegSetValueExW  = advapi32.NewProc("RegSetValueExW")
	procRegDeleteValueW = advapi32.NewProc("RegDeleteValueW")
	procRegQueryValueEx = advapi32.NewProc("RegQueryValueExW")
	procRegCloseKey     = advapi32.NewProc("RegCloseKey")
)

const (
	hkeyCurrentUser = uintptr(0x80000001)
	keyQueryValue   = 0x0001
	keySetValue     = 0x0002
	regSZ           = 1
	runKeyPath      = `Software\Microsoft\Windows\CurrentVersion\Run`
	runValueName    = "UniMail"
)

func getWindowsAutoStart() bool {
	subKey, _ := syscall.UTF16PtrFromString(runKeyPath)
	valName, _ := syscall.UTF16PtrFromString(runValueName)
	var hKey uintptr
	r, _, _ := procRegOpenKeyExW.Call(hkeyCurrentUser, uintptr(unsafe.Pointer(subKey)), 0, keyQueryValue, uintptr(unsafe.Pointer(&hKey)))
	if r != 0 {
		return false
	}
	defer procRegCloseKey.Call(hKey)
	var typ, size uint32
	r2, _, _ := procRegQueryValueEx.Call(hKey, uintptr(unsafe.Pointer(valName)), 0, uintptr(unsafe.Pointer(&typ)), 0, uintptr(unsafe.Pointer(&size)))
	return r2 == 0 && size > 0
}

func setWindowsAutoStart(enabled bool) error {
	subKey, _ := syscall.UTF16PtrFromString(runKeyPath)
	valName, _ := syscall.UTF16PtrFromString(runValueName)
	var hKey uintptr
	r, _, _ := procRegOpenKeyExW.Call(hkeyCurrentUser, uintptr(unsafe.Pointer(subKey)), 0, keySetValue, uintptr(unsafe.Pointer(&hKey)))
	if r != 0 {
		return fmt.Errorf("failed to open Run registry key: %d", r)
	}
	defer procRegCloseKey.Call(hKey)

	if !enabled {
		procRegDeleteValueW.Call(hKey, uintptr(unsafe.Pointer(valName)))
		return nil
	}
	exe, err := os.Executable()
	if err != nil {
		return err
	}
	cmdStr := fmt.Sprintf(`"%s" --minimized`, exe)
	data, _ := syscall.UTF16FromString(cmdStr)
	r2, _, _ := procRegSetValueExW.Call(
		hKey,
		uintptr(unsafe.Pointer(valName)),
		0,
		regSZ,
		uintptr(unsafe.Pointer(&data[0])),
		uintptr(len(data)*2),
	)
	if r2 != 0 {
		return fmt.Errorf("failed to write Run registry value: %d", r2)
	}
	return nil
}
