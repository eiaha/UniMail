//go:build !windows

package main

func startSystemTray(onOpen, onCompose, onSync, onCheckUpdate, onApplyUpdate, onQuit func()) {}
func stopSystemTray()                                                                         {}
func SetTrayLanguage(lang string)                                                             {}
func UpdateTrayUnread(unread int)                                                             {}
func SetTrayUpdateReady(version string)                                                       {}
func ShowTrayNotification(title, body string)                                                 {}
