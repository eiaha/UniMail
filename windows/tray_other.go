//go:build !windows

package main

func SetTrayLanguage(lang string)                                  {}
func startSystemTray(onOpen, onSync, onCheckUpdate, onQuit func()) {}
func stopSystemTray()                                              {}
