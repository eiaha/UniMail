//go:build windows

package main

import (
	"fmt"
	"runtime"
	"strings"
	"sync"
	"syscall"
	"unsafe"
)

var (
	user32                       = syscall.NewLazyDLL("user32.dll")
	shell32                      = syscall.NewLazyDLL("shell32.dll")
	kernel32                     = syscall.NewLazyDLL("kernel32.dll")
	procRegisterClassExW         = user32.NewProc("RegisterClassExW")
	procCreateWindowExW          = user32.NewProc("CreateWindowExW")
	procDefWindowProcW           = user32.NewProc("DefWindowProcW")
	procGetMessageW              = user32.NewProc("GetMessageW")
	procTranslateMessage         = user32.NewProc("TranslateMessage")
	procDispatchMessageW         = user32.NewProc("DispatchMessageW")
	procPostMessageW             = user32.NewProc("PostMessageW")
	procPostQuitMessage          = user32.NewProc("PostQuitMessage")
	procLoadIconW                = user32.NewProc("LoadIconW")
	procLoadImageW               = user32.NewProc("LoadImageW")
	procCreatePopupMenu          = user32.NewProc("CreatePopupMenu")
	procAppendMenuW              = user32.NewProc("AppendMenuW")
	procTrackPopupMenu           = user32.NewProc("TrackPopupMenu")
	procDestroyMenu              = user32.NewProc("DestroyMenu")
	procGetCursorPos             = user32.NewProc("GetCursorPos")
	procSetForegroundWnd         = user32.NewProc("SetForegroundWindow")
	procShellNotifyIconW         = shell32.NewProc("Shell_NotifyIconW")
	procGetModuleHandleW         = kernel32.NewProc("GetModuleHandleW")
	procGetUserDefaultUILanguage = kernel32.NewProc("GetUserDefaultUILanguage")
)

const (
	wmNull         = 0x0000
	wmDestroy      = 0x0002
	wmUser         = 0x0400
	wmTrayIcon     = wmUser + 1
	wmLButtonUp    = 0x0202
	wmLButtonDbl   = 0x0203
	wmRButtonUp    = 0x0205
	nimAdd         = 0x00000000
	nimModify      = 0x00000001
	nimDelete      = 0x00000002
	nifMessage     = 0x00000001
	nifIcon        = 0x00000002
	nifTip         = 0x00000004
	nifInfo        = 0x00000010
	niifInfo       = 0x00000001
	mfString       = 0x00000000
	mfSeparator    = 0x00000800
	tpmBottomAlign = 0x0020
	tpmLeftAlign   = 0x0000
	tpmReturnCmd   = 0x0100
	idiApplication = 32512
	imageIcon      = 1
	lrDefaultColor = 0x00000000

	menuIDOpen        = 1001
	menuIDCompose     = 1005
	menuIDSync        = 1002
	menuIDUpdate      = 1004
	menuIDApplyUpdate = 1006
	menuIDQuit        = 1003
)

type wndClassExW struct {
	cbSize        uint32
	style         uint32
	lpfnWndProc   uintptr
	cbClsExtra    int32
	cbWndExtra    int32
	hInstance     uintptr
	hIcon         uintptr
	hCursor       uintptr
	hbrBackground uintptr
	lpszMenuName  *uint16
	lpszClassName *uint16
	hIconSm       uintptr
}

type winPoint struct {
	X int32
	Y int32
}

type winMsg struct {
	Hwnd    uintptr
	Message uint32
	WParam  uintptr
	LParam  uintptr
	Time    uint32
	Pt      winPoint
}

type notifyIconDataW struct {
	cbSize           uint32
	hWnd             uintptr
	uID              uint32
	uFlags           uint32
	uCallbackMessage uint32
	hIcon            uintptr
	szTip            [128]uint16
	dwState          uint32
	dwStateMask      uint32
	szInfo           [256]uint16
	uVersion         uint32
	szInfoTitle      [64]uint16
	dwInfoFlags      uint32
}

type trayCallbacks struct {
	onOpen        func()
	onCompose     func()
	onSync        func()
	onCheckUpdate func()
	onApplyUpdate func()
	onQuit        func()
}

type trayStrings struct {
	tooltip       string
	tooltipUnread string
	open          string
	compose       string
	sync          string
	update        string
	applyUpdate   string
	quit          string
}

var (
	trayMu        sync.Mutex
	trayHwnd      uintptr
	trayCB        trayCallbacks
	trayLang      = "system"
	trayUnread    = 0
	trayUpdateVer = ""
)

func detectWindowsSystemLang() string {
	ret, _, _ := procGetUserDefaultUILanguage.Call()
	primary := uint16(ret) & 0x3ff
	switch primary {
	case 0x04: // LANG_CHINESE
		return "zh-Hans"
	case 0x11: // LANG_JAPANESE
		return "ja"
	default:
		return "en"
	}
}

func resolveTrayLang(pref string) string {
	norm := strings.TrimSpace(pref)
	lower := strings.ToLower(norm)
	switch {
	case lower == "" || lower == "system":
		return detectWindowsSystemLang()
	case strings.HasPrefix(lower, "zh"):
		return "zh-Hans"
	case strings.HasPrefix(lower, "ja"):
		return "ja"
	default:
		return "en"
	}
}

func getTrayStrings(lang string) trayStrings {
	switch resolveTrayLang(lang) {
	case "zh-Hans":
		return trayStrings{
			tooltip:       "UniMail — 后台收信中（点击打开）",
			tooltipUnread: "UniMail · %d 封未读邮件",
			open:          "打开 UniMail",
			compose:       "撰写新邮件",
			sync:          "立即同步全部邮箱",
			update:        "检查更新…",
			applyUpdate:   "★ 立即重启更新 (v%s)",
			quit:          "退出 UniMail",
		}
	case "ja":
		return trayStrings{
			tooltip:       "UniMail — バックグラウンド受信中",
			tooltipUnread: "UniMail · 未読 %d 件",
			open:          "UniMail を開く",
			compose:       "新規メールを作成",
			sync:          "すべて同期",
			update:        "アップデートを確認…",
			applyUpdate:   "★ 再起動して更新 (v%s)",
			quit:          "UniMail を終了",
		}
	default:
		return trayStrings{
			tooltip:       "UniMail — Running in background",
			tooltipUnread: "UniMail · %d unread",
			open:          "Open UniMail",
			compose:       "Compose New Email",
			sync:          "Sync All Accounts",
			update:        "Check for Updates…",
			applyUpdate:   "★ Restart to Update (v%s)",
			quit:          "Quit UniMail",
		}
	}
}

func formatTrayTooltip(lang string, unread int) string {
	s := getTrayStrings(lang)
	if unread > 0 {
		return fmt.Sprintf(s.tooltipUnread, unread)
	}
	return s.tooltip
}

func updateTrayTipLocked(hwnd uintptr, lang string, unread int) {
	if hwnd == 0 {
		return
	}
	var nid notifyIconDataW
	nid.cbSize = uint32(unsafe.Sizeof(nid))
	nid.hWnd = hwnd
	nid.uID = 1
	nid.uFlags = nifTip
	tip, _ := syscall.UTF16FromString(formatTrayTooltip(lang, unread))
	copy(nid.szTip[:], tip)
	procShellNotifyIconW.Call(nimModify, uintptr(unsafe.Pointer(&nid)))
}

// SetTrayLanguage updates the Win32 system tray language ("system", "zh-Hans", "en", "ja").
func SetTrayLanguage(lang string) {
	trayMu.Lock()
	trayLang = lang
	hwnd := trayHwnd
	unread := trayUnread
	trayMu.Unlock()
	updateTrayTipLocked(hwnd, lang, unread)
}

// UpdateTrayUnread updates the tray tooltip with the live unread count.
func UpdateTrayUnread(unread int) {
	trayMu.Lock()
	trayUnread = unread
	hwnd := trayHwnd
	lang := trayLang
	trayMu.Unlock()
	updateTrayTipLocked(hwnd, lang, unread)
}

// SetTrayUpdateReady marks a staged update version so the tray menu offers 1-click Restart to Update.
func SetTrayUpdateReady(version string) {
	trayMu.Lock()
	trayUpdateVer = strings.TrimSpace(version)
	trayMu.Unlock()
}

// ShowTrayNotification pops a native Windows notification banner from the system tray icon.
func ShowTrayNotification(title, body string) {
	trayMu.Lock()
	hwnd := trayHwnd
	trayMu.Unlock()
	if hwnd == 0 {
		return
	}
	var nid notifyIconDataW
	nid.cbSize = uint32(unsafe.Sizeof(nid))
	nid.hWnd = hwnd
	nid.uID = 1
	nid.uFlags = nifInfo
	nid.dwInfoFlags = niifInfo
	t16, _ := syscall.UTF16FromString(title)
	b16, _ := syscall.UTF16FromString(body)
	copy(nid.szInfoTitle[:], t16)
	copy(nid.szInfo[:], b16)
	procShellNotifyIconW.Call(nimModify, uintptr(unsafe.Pointer(&nid)))
}

func startSystemTray(onOpen, onCompose, onSync, onCheckUpdate, onApplyUpdate, onQuit func()) {
	trayMu.Lock()
	trayCB = trayCallbacks{
		onOpen:        onOpen,
		onCompose:     onCompose,
		onSync:        onSync,
		onCheckUpdate: onCheckUpdate,
		onApplyUpdate: onApplyUpdate,
		onQuit:        onQuit,
	}
	curLang := trayLang
	curUnread := trayUnread
	trayMu.Unlock()

	go func() {
		runtime.LockOSThread()
		defer runtime.UnlockOSThread()

		hInst, _, _ := procGetModuleHandleW.Call(0)
		className, _ := syscall.UTF16PtrFromString("UniMailTrayWindowClass")
		wndProc := syscall.NewCallback(trayWndProc)

		// Load crisp 16x16 tray icon from Wails embedded resource (ID 3 or 1)
		hIcon, _, _ := procLoadImageW.Call(hInst, uintptr(3), imageIcon, 16, 16, lrDefaultColor)
		if hIcon == 0 {
			hIcon, _, _ = procLoadImageW.Call(hInst, uintptr(1), imageIcon, 16, 16, lrDefaultColor)
		}
		if hIcon == 0 {
			hIcon, _, _ = procLoadIconW.Call(hInst, uintptr(3))
		}
		if hIcon == 0 {
			hIcon, _, _ = procLoadIconW.Call(0, uintptr(idiApplication))
		}

		wc := wndClassExW{
			cbSize:        uint32(unsafe.Sizeof(wndClassExW{})),
			lpfnWndProc:   wndProc,
			hInstance:     hInst,
			hIcon:         hIcon,
			lpszClassName: className,
		}
		procRegisterClassExW.Call(uintptr(unsafe.Pointer(&wc)))

		title, _ := syscall.UTF16PtrFromString("UniMailTray")
		hwnd, _, _ := procCreateWindowExW.Call(
			0,
			uintptr(unsafe.Pointer(className)),
			uintptr(unsafe.Pointer(title)),
			0, 0, 0, 0, 0, 0, 0, hInst, 0,
		)
		if hwnd == 0 {
			return
		}

		trayMu.Lock()
		trayHwnd = hwnd
		trayMu.Unlock()

		var nid notifyIconDataW
		nid.cbSize = uint32(unsafe.Sizeof(nid))
		nid.hWnd = hwnd
		nid.uID = 1
		nid.uFlags = nifMessage | nifIcon | nifTip
		nid.uCallbackMessage = wmTrayIcon
		nid.hIcon = hIcon
		tip, _ := syscall.UTF16FromString(formatTrayTooltip(curLang, curUnread))
		copy(nid.szTip[:], tip)

		procShellNotifyIconW.Call(nimAdd, uintptr(unsafe.Pointer(&nid)))

		var m winMsg
		for {
			ret, _, _ := procGetMessageW.Call(uintptr(unsafe.Pointer(&m)), 0, 0, 0)
			if int32(ret) <= 0 {
				break
			}
			procTranslateMessage.Call(uintptr(unsafe.Pointer(&m)))
			procDispatchMessageW.Call(uintptr(unsafe.Pointer(&m)))
		}

		procShellNotifyIconW.Call(nimDelete, uintptr(unsafe.Pointer(&nid)))
	}()
}

func stopSystemTray() {
	trayMu.Lock()
	hwnd := trayHwnd
	trayHwnd = 0
	trayMu.Unlock()
	if hwnd != 0 {
		procPostMessageW.Call(hwnd, wmDestroy, 0, 0)
	}
}

func trayWndProc(hwnd uintptr, msg uint32, wParam, lParam uintptr) uintptr {
	switch msg {
	case wmTrayIcon:
		switch uint32(lParam) {
		case wmLButtonUp, wmLButtonDbl:
			trayMu.Lock()
			fn := trayCB.onOpen
			trayMu.Unlock()
			if fn != nil {
				go fn()
			}
		case wmRButtonUp:
			showTrayMenu(hwnd)
		}
		return 0
	case wmDestroy:
		procPostQuitMessage.Call(0)
		return 0
	}
	ret, _, _ := procDefWindowProcW.Call(hwnd, uintptr(msg), wParam, lParam)
	return ret
}

func showTrayMenu(hwnd uintptr) {
	menu, _, _ := procCreatePopupMenu.Call()
	if menu == 0 {
		return
	}
	defer procDestroyMenu.Call(menu)

	trayMu.Lock()
	lang := trayLang
	updateVer := trayUpdateVer
	trayMu.Unlock()
	s := getTrayStrings(lang)

	sOpen, _ := syscall.UTF16PtrFromString(s.open)
	sCompose, _ := syscall.UTF16PtrFromString(s.compose)
	sSync, _ := syscall.UTF16PtrFromString(s.sync)
	sUpdate, _ := syscall.UTF16PtrFromString(s.update)
	sQuit, _ := syscall.UTF16PtrFromString(s.quit)

	if updateVer != "" {
		sApply, _ := syscall.UTF16PtrFromString(fmt.Sprintf(s.applyUpdate, updateVer))
		procAppendMenuW.Call(menu, mfString, menuIDApplyUpdate, uintptr(unsafe.Pointer(sApply)))
		procAppendMenuW.Call(menu, mfSeparator, 0, 0)
	}
	procAppendMenuW.Call(menu, mfString, menuIDOpen, uintptr(unsafe.Pointer(sOpen)))
	procAppendMenuW.Call(menu, mfString, menuIDCompose, uintptr(unsafe.Pointer(sCompose)))
	procAppendMenuW.Call(menu, mfString, menuIDSync, uintptr(unsafe.Pointer(sSync)))
	if updateVer == "" {
		procAppendMenuW.Call(menu, mfString, menuIDUpdate, uintptr(unsafe.Pointer(sUpdate)))
	}
	procAppendMenuW.Call(menu, mfSeparator, 0, 0)
	procAppendMenuW.Call(menu, mfString, menuIDQuit, uintptr(unsafe.Pointer(sQuit)))

	var pt winPoint
	procGetCursorPos.Call(uintptr(unsafe.Pointer(&pt)))
	procSetForegroundWnd.Call(hwnd)
	cmd, _, _ := procTrackPopupMenu.Call(
		menu,
		tpmLeftAlign|tpmBottomAlign|tpmReturnCmd,
		uintptr(pt.X),
		uintptr(pt.Y),
		0,
		hwnd,
		0,
	)
	// MSDN requirement: post WM_NULL so clicking outside the popup cleanly dismisses it next time
	procPostMessageW.Call(hwnd, wmNull, 0, 0)

	trayMu.Lock()
	cb := trayCB
	trayMu.Unlock()

	switch cmd {
	case menuIDOpen:
		if cb.onOpen != nil {
			go cb.onOpen()
		}
	case menuIDCompose:
		if cb.onCompose != nil {
			go cb.onCompose()
		}
	case menuIDSync:
		if cb.onSync != nil {
			go cb.onSync()
		}
	case menuIDUpdate:
		if cb.onCheckUpdate != nil {
			go cb.onCheckUpdate()
		}
	case menuIDApplyUpdate:
		if cb.onApplyUpdate != nil {
			go cb.onApplyUpdate()
		}
	case menuIDQuit:
		if cb.onQuit != nil {
			go cb.onQuit()
		}
	}
}
