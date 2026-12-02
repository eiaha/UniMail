//go:build !windows

package main

func startSystemTray(onOpen, onSync, onQuit func()) {}
func stopSystemTray()                               {}
