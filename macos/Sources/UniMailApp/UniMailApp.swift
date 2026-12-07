import SwiftUI
import AppKit
import UniMailCore

@main
struct UniMailApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @State private var viewModel = MailViewModel()
    private var l10n: L10n { L10n.shared }

    @MainActor
    private var isFirstResponderTextView: Bool {
        guard let responder = NSApp.keyWindow?.firstResponder else { return false }
        if responder is NSTextView || responder is NSText || responder is NSTextField {
            return true
        }
        let className = NSStringFromClass(type(of: responder))
        return className.contains("TextView") || className.contains("TextField") || className.contains("FieldEditor")
    }

    @MainActor
    private var canExecuteMainWindowMailShortcut: Bool {
        guard !viewModel.isLocked,
              viewModel.activeToolPage == nil,
              let keyWindow = NSApp.keyWindow,
              keyWindow === NSApp.mainWindow,
              keyWindow.attachedSheet == nil else {
            return false
        }
        return !isFirstResponderTextView
    }

    var body: some Scene {
        let _ = l10n.resolved
        WindowGroup("UniMail") {
            ContentView(viewModel: viewModel)
                .frame(minWidth: 1020, minHeight: 660)
                .task {
                    appDelegate.onOpenURLs = { [viewModel] urls in
                        for url in urls {
                            viewModel.handleIncomingURL(url)
                        }
                    }
                    appDelegate.onWillTerminate = { [viewModel] in
                        viewModel.flushPendingRemoteMutationSynchronously()
                    }
                    await viewModel.bootstrap()
                    appDelegate.flushPendingURLs()
                    AppUpdateService.shared.onRequestQuit = {
                        appDelegate.forceQuit = true
                        NSApplication.shared.terminate(nil)
                    }
                    AppUpdateService.shared.startAutomaticChecks()
                    if let snapshotDir = ProcessInfo.processInfo.environment["UNIMAIL_SNAPSHOT_DIR"],
                       !snapshotDir.isEmpty {
                        await runMarketingSnapshotCapture(outputDir: snapshotDir, viewModel: viewModel)
                    }
                }
                .onOpenURL { url in
                    viewModel.handleIncomingURL(url)
                }
        }
        .defaultSize(width: 1260, height: 780)
        .windowResizability(.contentMinSize)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(after: .appInfo) {
                Button {
                let target = !LaunchAtLoginService.shared.isEnabled
                switch LaunchAtLoginService.shared.setEnabled(target) {
                case .success(let nowEnabled):
                    viewModel.showBanner(
                        nowEnabled
                            ? L("已开启开机自动启动", en: "Launch at Login enabled", ja: "ログイン時の自動起動を有効にしました")
                            : L("已关闭开机自动启动", en: "Launch at Login disabled", ja: "ログイン時の自動起動を無効にしました"),
                        isError: false
                    )
                case .failure(let err):
                    viewModel.showBanner(
                        L("设置开机启动失败：\(err.localizedDescription)", en: "Failed to update Launch at Login: \(err.localizedDescription)", ja: "自動起動の設定に失敗：\(err.localizedDescription)"),
                        isError: true
                    )
                }
            } label: {
                if LaunchAtLoginService.shared.isEnabled {
                    Label(L("开机自动启动", en: "Launch at Login", ja: "ログイン時に自動起動"), systemImage: "checkmark")
                } else {
                    Text(L("开机自动启动", en: "Launch at Login", ja: "ログイン時に自動起動"))
                }
            }

            if AppUpdateService.shared.isReadyToRestart, let rel = AppUpdateService.shared.availableUpdate {
                Button {
                    Task { await AppUpdateService.shared.downloadAndInstallUpdate() }
                } label: {
                    Label(
                        L("立即重启更新 (v\(rel.version))", en: "Restart to Update (v\(rel.version))", ja: "再起動して更新 (v\(rel.version))"),
                        systemImage: "sparkles"
                    )
                }
            } else {
                Button(L("检查更新…")) {
                    Task {
                        await AppUpdateService.shared.checkForUpdates(manual: true)
                        if let msg = AppUpdateService.shared.statusMessage {
                            viewModel.showBanner(msg, isError: false)
                        }
                    }
                }
            }
            }

            CommandGroup(replacing: .newItem) {
                Button(L("新建邮件")) {
                    viewModel.openCompose()
                }
                .keyboardShortcut("n", modifiers: .command)

                Button(L("打开本地 .eml 邮件文件…")) {
                    viewModel.openLocalEMLFile()
                }
                .keyboardShortcut("o", modifiers: .command)

                Button(L("快捷命令面板…")) {
                    viewModel.showingCommandPalette.toggle()
                }
                .keyboardShortcut("k", modifiers: .command)

                Button(L("搜索邮件")) {
                    viewModel.triggerSearchFocus()
                }
                .keyboardShortcut("f", modifiers: .command)

                Button(L("在当前邮件正文中查找")) {
                    guard !viewModel.isLocked else { return }
                    viewModel.triggerInEmailFind()
                }
                .keyboardShortcut("f", modifiers: [.command, .option])
                .disabled(viewModel.selectedMessageDetail == nil && !MessageReaderWindowManager.shared.hasOpenWindows)

                Button(L("添加邮箱账号…")) {
                    viewModel.requestAddAccountFlow()
                }
                .keyboardShortcut("a", modifiers: [.command, .shift])

                Divider()

                Button(L("同步全部邮箱")) {
                    Task { await viewModel.syncAllAccounts() }
                }
                .keyboardShortcut("r", modifiers: .command)
            }

            CommandMenu(L("邮件")) {
                Button(L("回复")) {
                    guard canExecuteMainWindowMailShortcut, let msg = viewModel.selectedMessageDetail else { return }
                    viewModel.openReply(to: msg, replyAll: false)
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(viewModel.selectedMessageDetail == nil)

                Button(L("转发")) {
                    guard canExecuteMainWindowMailShortcut, let msg = viewModel.selectedMessageDetail else { return }
                    viewModel.openForward(of: msg)
                }
                .keyboardShortcut("f", modifiers: [.command, .shift])
                .disabled(viewModel.selectedMessageDetail == nil)

                Button(L("在独立窗口打开当前邮件")) {
                    guard canExecuteMainWindowMailShortcut, let msg = viewModel.selectedMessageDetail else { return }
                    viewModel.openMessageInStandaloneWindow(msg)
                }
                .keyboardShortcut("o", modifiers: [.command, .shift])
                .disabled(viewModel.selectedMessageDetail == nil)

                Divider()

                Button(L("切换已读 / 未读")) {
                    guard canExecuteMainWindowMailShortcut, let msg = viewModel.selectedMessageDetail else { return }
                    Task { await viewModel.toggleRead(msg) }
                }
                .keyboardShortcut("u", modifiers: [.command, .shift])
                .disabled(viewModel.selectedMessageDetail == nil)

                Button(L("切换星标")) {
                    guard canExecuteMainWindowMailShortcut, let msg = viewModel.selectedMessageDetail else { return }
                    Task { await viewModel.toggleStarred(msg) }
                }
                .keyboardShortcut("l", modifiers: [.command, .shift])
                .disabled(viewModel.selectedMessageDetail == nil)

                Divider()

                Button(L("归档当前邮件")) {
                    guard canExecuteMainWindowMailShortcut, let msg = viewModel.selectedMessageDetail else { return }
                    Task { await viewModel.archiveMessage(msg) }
                }
                .keyboardShortcut("e", modifiers: .command)
                .disabled(viewModel.selectedMessageDetail == nil)

                Button(L("删除当前邮件")) {
                    if canExecuteMainWindowMailShortcut {
                        if let msg = viewModel.selectedMessageDetail {
                            Task { await viewModel.deleteMessage(msg) }
                        }
                    } else if isFirstResponderTextView {
                        NSApp.sendAction(#selector(NSResponder.deleteToBeginningOfLine(_:)), to: nil, from: nil)
                    }
                }
                .keyboardShortcut(.delete, modifiers: .command)
                .disabled(viewModel.selectedMessageDetail == nil)

                Button(L("撤销删除/归档")) {
                    if canExecuteMainWindowMailShortcut {
                        Task { await viewModel.undoLastDelete() }
                    } else {
                        NSApp.sendAction(Selector(("undo:")), to: nil, from: nil)
                    }
                }
                .keyboardShortcut("z", modifiers: .command)
                .disabled(!viewModel.hasUndoableAction)

                Divider()

                Button(L("下一封邮件")) {
                    if canExecuteMainWindowMailShortcut {
                        Task { await viewModel.selectAdjacentMessage(offset: 1) }
                    } else if isFirstResponderTextView {
                        NSApp.sendAction(#selector(NSResponder.moveToEndOfDocument(_:)), to: nil, from: nil)
                    } else if !viewModel.isLocked && MessageReaderWindowManager.shared.isKeyWindowStandalone {
                        MessageReaderWindowManager.shared.navigateKeyWindow(offset: 1)
                    }
                }
                .keyboardShortcut(.downArrow, modifiers: .command)

                Button(L("上一封邮件")) {
                    if canExecuteMainWindowMailShortcut {
                        Task { await viewModel.selectAdjacentMessage(offset: -1) }
                    } else if isFirstResponderTextView {
                        NSApp.sendAction(#selector(NSResponder.moveToBeginningOfDocument(_:)), to: nil, from: nil)
                    } else if !viewModel.isLocked && MessageReaderWindowManager.shared.isKeyWindowStandalone {
                        MessageReaderWindowManager.shared.navigateKeyWindow(offset: -1)
                    }
                }
                .keyboardShortcut(.upArrow, modifiers: .command)

                Button(L("聚焦快速回复")) {
                    guard !viewModel.isLocked else { return }
                    viewModel.triggerQuickReplyFocus()
                }
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .disabled(viewModel.selectedMessageDetail == nil && !MessageReaderWindowManager.shared.hasOpenWindows)
            }

            CommandMenu(L("前往")) {
                Button(L("统一收件箱")) {
                    viewModel.navigate(to: .unifiedInbox)
                }
                .keyboardShortcut("1", modifiers: .command)

                Button(L("全部未读")) {
                    viewModel.navigate(to: .unread)
                }
                .keyboardShortcut("2", modifiers: .command)

                Button(L("星标邮件")) {
                    viewModel.navigate(to: .starred)
                }
                .keyboardShortcut("3", modifiers: .command)

                Button(L("已发送")) {
                    viewModel.navigate(to: .unifiedSent)
                }
                .keyboardShortcut("4", modifiers: .command)

                Button(L("草稿箱")) {
                    viewModel.navigate(to: .unifiedDrafts)
                }
                .keyboardShortcut("5", modifiers: .command)

                Button(L("待办提醒与颜色标签")) {
                    viewModel.navigate(to: .todoReminders)
                }
                .keyboardShortcut("6", modifiers: .command)
            }

            CommandMenu(L("视图")) {
                Button(viewModel.isZenFocusMode ? L("退出沉浸专注阅读") : L("进入沉浸专注阅读")) {
                    viewModel.isZenFocusMode.toggle()
                }
                .keyboardShortcut("\\", modifiers: .command)

                Button(L("快捷键速查指南")) {
                    viewModel.showingShortcutGuide.toggle()
                }
                .keyboardShortcut("/", modifiers: [.command, .shift])

                Button(L("立即隐私锁定")) {
                    viewModel.lockAppNow()
                }
                .keyboardShortcut("l", modifiers: [.command, .control])

                Divider()

                Button(L("放大正文字号")) {
                    viewModel.adjustReaderFontScale(delta: 0.1)
                }
                .keyboardShortcut("=", modifiers: .command)

                Button(L("缩小正文字号")) {
                    viewModel.adjustReaderFontScale(delta: -0.1)
                }
                .keyboardShortcut("-", modifiers: .command)

                Button(L("重置默认字号")) {
                    viewModel.resetReaderFontScale()
                }
                .keyboardShortcut("0", modifiers: .command)

                Divider()

                ForEach(VisualVibe.allCases) { vibe in
                    Button(L("氛围：\(vibe.localizedTitle)", en: "Theme: \(vibe.localizedTitle)", ja: "テーマ：\(vibe.localizedTitle)")) {
                        viewModel.visualVibe = vibe
                    }
                }
            }

            CommandGroup(replacing: .help) {
                Button(L("UniMail 使用帮助与指南")) {
                    viewModel.openTool(.help)
                }
                .keyboardShortcut("?", modifiers: .command)

                Button(L("主题与外观画廊")) {
                    viewModel.openTool(.themes)
                }

                Divider()

                Button(L("键盘快捷键速查")) {
                    viewModel.showingShortcutGuide.toggle()
                }
                .keyboardShortcut("/", modifiers: [.command, .shift])
            }
        }

        Settings {
            AccountsSettingsView(viewModel: viewModel)
                .frame(width: 660, height: 480)
                .preferredColorScheme(viewModel.appearance.colorScheme)
        }

        MenuBarExtra {
            let unreadCount = viewModel.totalUnread
            Text(
                unreadCount > 0
                    ? L("UniMail · \(unreadCount) 封未读邮件", en: "UniMail · \(unreadCount) Unread", ja: "UniMail · 未読 \(unreadCount) 件")
                    : L("UniMail · 后台运行中", en: "UniMail · Running in Background", ja: "UniMail · バックグラウンド実行中")
            )
                .font(.headline)

            Divider()

            Button(L("打开 UniMail 主窗口")) {
                appDelegate.showMainWindow()
            }

            Button(L("撰写新邮件")) {
                appDelegate.showMainWindow()
                viewModel.openCompose()
            }

            Button(L("立即同步全部邮箱")) {
                Task { await viewModel.syncAllAccounts() }
            }

            Menu(L("语言 / Language / 言語", en: "Language / 语言 / 言語", ja: "言語 / Language / 语言")) {
                ForEach(AppLanguage.allCases) { lang in
                    Button {
                        L10n.shared.preference = lang
                        viewModel.showBanner(
                            L("已切换语言：\(lang.displayName)", en: "Language: \(lang.displayName)", ja: "言語を変更しました：\(lang.displayName)"),
                            isError: false
                        )
                    } label: {
                        if L10n.shared.preference == lang {
                            Label(lang.displayName, systemImage: "checkmark")
                        } else {
                            Text(lang.displayName)
                        }
                    }
                }
            }

            Button {
                let target = !LaunchAtLoginService.shared.isEnabled
                switch LaunchAtLoginService.shared.setEnabled(target) {
                case .success(let nowEnabled):
                    viewModel.showBanner(
                        nowEnabled
                            ? L("已开启开机自动启动", en: "Launch at Login enabled", ja: "ログイン時の自動起動を有効にしました")
                            : L("已关闭开机自动启动", en: "Launch at Login disabled", ja: "ログイン時の自動起動を無効にしました"),
                        isError: false
                    )
                case .failure(let err):
                    viewModel.showBanner(
                        L("设置开机启动失败：\(err.localizedDescription)", en: "Failed to update Launch at Login: \(err.localizedDescription)", ja: "自動起動の設定に失敗：\(err.localizedDescription)"),
                        isError: true
                    )
                }
            } label: {
                if LaunchAtLoginService.shared.isEnabled {
                    Label(L("开机自动启动", en: "Launch at Login", ja: "ログイン時に自動起動"), systemImage: "checkmark")
                } else {
                    Text(L("开机自动启动", en: "Launch at Login", ja: "ログイン時に自動起動"))
                }
            }

            if AppUpdateService.shared.isReadyToRestart, let rel = AppUpdateService.shared.availableUpdate {
                Button {
                    Task { await AppUpdateService.shared.downloadAndInstallUpdate() }
                } label: {
                    Label(
                        L("立即重启更新 (v\(rel.version))", en: "Restart to Update (v\(rel.version))", ja: "再起動して更新 (v\(rel.version))"),
                        systemImage: "sparkles"
                    )
                }
            } else {
                Button(L("检查更新…")) {
                    appDelegate.showMainWindow()
                    Task {
                        await AppUpdateService.shared.checkForUpdates(manual: true)
                        if let msg = AppUpdateService.shared.statusMessage {
                            viewModel.showBanner(msg, isError: false)
                        }
                    }
                }
            }

            Divider()

            Button(L("退出 UniMail")) {
                appDelegate.forceQuit = true
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q", modifiers: .command)
        } label: {
            let unreadCount = viewModel.totalUnread
            let updateReady = AppUpdateService.shared.isReadyToRestart
            HStack(spacing: 3) {
                Image(systemName: updateReady ? "arrow.down.circle.fill" : (unreadCount > 0 ? "envelope.badge.fill" : "envelope.fill"))
                if unreadCount > 0 {
                    Text("\(min(unreadCount, 99))")
                        .font(.system(size: 11, weight: .semibold))
                }
            }
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    var onOpenURLs: (([URL]) -> Void)?
    var onWillTerminate: (@MainActor () -> Void)?
    var forceQuit: Bool = false
    private var pendingURLs: [URL] = []
    private weak var mainWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let startHidden = LaunchAtLoginService.shouldStartHiddenOnBoot()
        NSApplication.shared.setActivationPolicy(.regular)
        if !startHidden {
            NSApplication.shared.activate(ignoringOtherApps: true)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            self?.attachMainWindowDelegate(hideInitially: startHidden)
        }
    }

    func attachMainWindowDelegate(hideInitially: Bool = false) {
        if let win = NSApplication.shared.windows.first(where: { $0.canBecomeMain && ($0.isVisible || hideInitially) }) {
            mainWindow = win
            if win.delegate == nil {
                win.delegate = self
            }
            if hideInitially {
                win.orderOut(nil)
            }
        }
    }

    func showMainWindow() {
        NSApplication.shared.activate(ignoringOtherApps: true)
        if let win = mainWindow ?? NSApplication.shared.windows.first(where: { $0.canBecomeMain }) {
            mainWindow = win
            if win.delegate == nil {
                win.delegate = self
            }
            win.deminiaturize(nil)
            win.makeKeyAndOrderFront(nil)
        }
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if forceQuit {
            return true
        }
        // Hide main window to Menu Bar instead of destroying it so IMAP IDLE & auto-sync stay alive 24/7
        if sender === mainWindow || sender.canBecomeMain {
            mainWindow = sender
            sender.orderOut(nil)
            return false
        }
        return true
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            showMainWindow()
        }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        forceQuit = true
        onWillTerminate?()
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        if let handler = onOpenURLs {
            handler(urls)
        } else {
            pendingURLs.append(contentsOf: urls)
        }
    }

    func flushPendingURLs() {
        guard !pendingURLs.isEmpty, let handler = onOpenURLs else { return }
        let queued = pendingURLs
        pendingURLs.removeAll()
        handler(queued)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}

@MainActor
private func runMarketingSnapshotCapture(outputDir: String, viewModel: MailViewModel) async {
    let outURL = URL(fileURLWithPath: outputDir, isDirectory: true)
    try? FileManager.default.createDirectory(at: outURL, withIntermediateDirectories: true)

    // Preserve user preferences so capture never mutates normal settings
    let origAppearance = viewModel.appearance
    let origVibe = viewModel.visualVibe
    let origDensity = viewModel.listDensity
    let origPreviewLines = viewModel.listPreviewLines
    let origShowAvatars = viewModel.showListAvatars

    viewModel.isLocked = false
    viewModel.listDensity = .comfortable
    viewModel.listPreviewLines = 1
    viewModel.showListAvatars = false

    if viewModel.accounts.isEmpty {
        await viewModel.loadDemoWorkspace()
    }
    // Clear transient demo banner so screenshots look crisp and clean
    viewModel.bannerNotice = nil

    // Temporarily activate demo Pro view in-memory (no disk write) so Theme Gallery & MCP show full unlocked UI
    if viewModel.activeLicense == nil {
        viewModel.activeLicense = VerifiedLicense(
            licenseId: "DEMO0001",
            tier: .earlyBirdPro,
            issuedAt: Date(),
            updatesUntil: nil,
            maxSeats: 3,
            rawKey: "DEMO"
        )
    }

    try? await Task.sleep(for: .milliseconds(700))

    guard let window = NSApp.windows.first(where: { $0.isVisible }) ?? NSApp.mainWindow else {
        NSApp.terminate(nil)
        return
    }
    window.setContentSize(NSSize(width: 1320, height: 820))
    window.center()
    window.makeKeyAndOrderFront(nil)

    func saveWindowPNG(filename: String) async {
        viewModel.bannerNotice = nil
        try? await Task.sleep(for: .milliseconds(900))
        guard let targetView = window.contentView?.superview ?? window.contentView else { return }
        targetView.layoutSubtreeIfNeeded()
        targetView.displayIfNeeded()
        let bounds = targetView.bounds
        guard let rep = targetView.bitmapImageRepForCachingDisplay(in: bounds) else { return }
        targetView.cacheDisplay(in: bounds, to: rep)
        if let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: outURL.appendingPathComponent(filename), options: .atomic)
        }
    }

    // 1. Light Mode · Swiss Minimal Unified Inbox
    viewModel.appearance = .light
    viewModel.visualVibe = .swiss
    viewModel.selection = .unifiedInbox
    await viewModel.reloadMessages()
    if let firstMsg = viewModel.visibleMessages.first {
        await viewModel.selectMessage(id: firstMsg.id, autoMarkRead: false)
    }
    await saveWindowPNG(filename: "shot-inbox-light.png")

    // 2. Dark Mode · Aurora Dark Unified Inbox
    viewModel.appearance = .dark
    viewModel.visualVibe = .aurora
    if viewModel.visibleMessages.count > 1 {
        await viewModel.selectMessage(id: viewModel.visibleMessages[1].id, autoMarkRead: false)
    }
    await saveWindowPNG(filename: "shot-inbox-dark.png")

    // 3. Light Mode · Warm Paper Inbox
    viewModel.appearance = .light
    viewModel.visualVibe = .warmPaper
    viewModel.selection = .unifiedInbox
    if let firstMsg = viewModel.visibleMessages.first {
        await viewModel.selectMessage(id: firstMsg.id, autoMarkRead: false)
    }
    await saveWindowPNG(filename: "shot-theme-warmpaper.png")

    // 4. Light Mode · Ink Bamboo Inbox
    viewModel.appearance = .light
    viewModel.visualVibe = .inkBamboo
    if viewModel.visibleMessages.count > 2 {
        await viewModel.selectMessage(id: viewModel.visibleMessages[2].id, autoMarkRead: false)
    }
    await saveWindowPNG(filename: "shot-theme-inkbamboo.png")

    // 5. Light Mode · Sakura Cream Inbox
    viewModel.appearance = .light
    viewModel.visualVibe = .sakuraCream
    if let firstMsg = viewModel.visibleMessages.first {
        await viewModel.selectMessage(id: firstMsg.id, autoMarkRead: false)
    }
    await saveWindowPNG(filename: "shot-theme-sakura.png")

    // 6. Dark Mode · Native MCP AI Agent Page
    viewModel.appearance = .dark
    viewModel.visualVibe = .oceanMidnight
    viewModel.openTool(.mcp)
    await saveWindowPNG(filename: "shot-mcp.png")

    // Restore user's original preferences cleanly
    viewModel.appearance = origAppearance
    viewModel.visualVibe = origVibe
    viewModel.listDensity = origDensity
    viewModel.listPreviewLines = origPreviewLines
    viewModel.showListAvatars = origShowAvatars

    NSApp.terminate(nil)
}
