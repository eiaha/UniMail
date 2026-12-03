//go:build !windows

package main

func startSystemTray(onOpen, onCompose, onSync, onCheckUpdate, onQuit func()) {}
func stopSystemTray()                                                          {}
func SetTrayLanguage(lang string)                                              {}
func UpdateTrayUnread(unread int)                                              {}
func ShowTrayNotification(title, body string)                                  {}
