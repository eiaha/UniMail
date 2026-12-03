//go:build !windows

package main

func getWindowsAutoStart() bool       { return false }
func setWindowsAutoStart(bool) error  { return nil }
