import SwiftUI
import AppKit
import UniMailCore

@main
struct UniMailApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @State private var viewModel = MailViewModel()

    var body: some Scene {
        WindowGroup("UniMail") {
            ContentView(viewModel: viewModel)
                .frame(minWidth: 1020, minHeight: 660)
                .task {
                    appDelegate.onOpenURLs = { [viewModel] urls in
                        for url in urls {
                            viewModel.handleIncomingURL(url)
                        }
                    }
                    await viewModel.bootstrap()
                    appDelegate.flushPendingURLs()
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
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(after: .appInfo) {
                Button("检查更新…") {
                    Task {
                        await AppUpdateService.shared.checkForUpdates(manual: true)
                        if let msg = AppUpdateService.shared.statusMessage {
                            viewModel.showBanner(msg, isError: false)
                        }
                    }
                }
            }

            CommandGroup(replacing: .newItem) {
                Button("新建邮件") {
                    viewModel.openCompose()
                }
                .keyboardShortcut("n", modifiers: .command)

                Button("打开本地 .eml 邮件文件…") {
                    viewModel.openLocalEMLFile()
                }
                .keyboardShortcut("o", modifiers: .command)

                Button("快捷命令面板…") {
                    viewModel.showingCommandPalette.toggle()
                }
                .keyboardShortcut("k", modifiers: .command)

                Button("搜索邮件") {
                    viewModel.triggerSearchFocus()
                }
                .keyboardShortcut("f", modifiers: .command)

                Button("在当前邮件正文中查找") {
                    viewModel.triggerInEmailFind()
                }
                .keyboardShortcut("f", modifiers: [.command, .option])
                .disabled(viewModel.selectedMessageDetail == nil)

                Button("添加邮箱账号…") {
                    viewModel.requestAddAccountFlow()
                }
                .keyboardShortcut("a", modifiers: [.command, .shift])

                Divider()

                Button("同步全部邮箱") {
                    Task { await viewModel.syncAllAccounts() }
                }
                .keyboardShortcut("r", modifiers: .command)
            }

            CommandMenu("邮件") {
                Button("回复") {
                    if let msg = viewModel.selectedMessageDetail {
                        viewModel.openReply(to: msg, replyAll: false)
                    }
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(viewModel.selectedMessageDetail == nil)

                Button("转发") {
                    if let msg = viewModel.selectedMessageDetail {
                        viewModel.openForward(of: msg)
                    }
                }
                .keyboardShortcut("f", modifiers: [.command, .shift])
                .disabled(viewModel.selectedMessageDetail == nil)

                Button("在独立窗口打开当前邮件") {
                    if let msg = viewModel.selectedMessageDetail {
                        viewModel.openMessageInStandaloneWindow(msg)
                    }
                }
                .keyboardShortcut("o", modifiers: [.command, .shift])
                .disabled(viewModel.selectedMessageDetail == nil)

                Divider()

                Button("切换已读 / 未读") {
                    if let msg = viewModel.selectedMessageDetail {
                        Task { await viewModel.toggleRead(msg) }
                    }
                }
                .keyboardShortcut("u", modifiers: [.command, .shift])
                .disabled(viewModel.selectedMessageDetail == nil)

                Button("切换星标") {
                    if let msg = viewModel.selectedMessageDetail {
                        Task { await viewModel.toggleStarred(msg) }
                    }
                }
                .keyboardShortcut("l", modifiers: [.command, .shift])
                .disabled(viewModel.selectedMessageDetail == nil)

                Divider()

                Button("归档当前邮件") {
                    if let msg = viewModel.selectedMessageDetail {
                        Task { await viewModel.archiveMessage(msg) }
                    }
                }
                .keyboardShortcut("e", modifiers: .command)
                .disabled(viewModel.selectedMessageDetail == nil)

                Button("删除当前邮件") {
                    if let msg = viewModel.selectedMessageDetail {
                        Task { await viewModel.deleteMessage(msg) }
                    }
                }
                .keyboardShortcut(.delete, modifiers: .command)
                .disabled(viewModel.selectedMessageDetail == nil)

                Button("撤销删除/归档") {
                    Task { await viewModel.undoLastDelete() }
                }
                .keyboardShortcut("z", modifiers: .command)
                .disabled(!viewModel.hasUndoableAction)

                Divider()

                Button("下一封邮件") {
                    Task { await viewModel.selectAdjacentMessage(offset: 1) }
                }
                .keyboardShortcut(.downArrow, modifiers: .command)

                Button("上一封邮件") {
                    Task { await viewModel.selectAdjacentMessage(offset: -1) }
                }
                .keyboardShortcut(.upArrow, modifiers: .command)

                Button("聚焦快速回复") {
                    viewModel.triggerQuickReplyFocus()
                }
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .disabled(viewModel.selectedMessageDetail == nil)
            }

            CommandMenu("前往") {
                Button("统一收件箱") {
                    viewModel.navigate(to: .unifiedInbox)
                }
                .keyboardShortcut("1", modifiers: .command)

                Button("全部未读") {
                    viewModel.navigate(to: .unread)
                }
                .keyboardShortcut("2", modifiers: .command)

                Button("星标邮件") {
                    viewModel.navigate(to: .starred)
                }
                .keyboardShortcut("3", modifiers: .command)

                Button("已发送") {
                    viewModel.navigate(to: .unifiedSent)
                }
                .keyboardShortcut("4", modifiers: .command)

                Button("草稿箱") {
                    viewModel.navigate(to: .unifiedDrafts)
                }
                .keyboardShortcut("5", modifiers: .command)

                Button("待办提醒与颜色标签") {
                    viewModel.navigate(to: .todoReminders)
                }
                .keyboardShortcut("6", modifiers: .command)
            }

            CommandMenu("视图") {
                Button(viewModel.isZenFocusMode ? "退出沉浸专注阅读" : "进入沉浸专注阅读") {
                    viewModel.isZenFocusMode.toggle()
                }
                .keyboardShortcut("\\", modifiers: .command)

                Button("快捷键速查指南") {
                    viewModel.showingShortcutGuide.toggle()
                }
                .keyboardShortcut("/", modifiers: [.command, .shift])

                Button("立即隐私锁定") {
                    viewModel.lockAppNow()
                }
                .keyboardShortcut("l", modifiers: [.command, .control])

                Divider()

                Button("放大正文字号") {
                    viewModel.adjustReaderFontScale(delta: 0.1)
                }
                .keyboardShortcut("=", modifiers: .command)

                Button("缩小正文字号") {
                    viewModel.adjustReaderFontScale(delta: -0.1)
                }
                .keyboardShortcut("-", modifiers: .command)

                Button("重置默认字号") {
                    viewModel.resetReaderFontScale()
                }
                .keyboardShortcut("0", modifiers: .command)

                Divider()

                ForEach(VisualVibe.allCases) { vibe in
                    Button("氛围：\(vibe.rawValue)") {
                        viewModel.visualVibe = vibe
                    }
                }
            }

            CommandGroup(replacing: .help) {
                Button("UniMail 使用帮助与指南") {
                    viewModel.openTool(.help)
                }
                .keyboardShortcut("?", modifiers: .command)

                Button("主题与外观画廊") {
                    viewModel.openTool(.themes)
                }

                Divider()

                Button("键盘快捷键速查") {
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
            Text(unreadCount > 0 ? "UniMail · \(unreadCount) 封未读邮件" : "UniMail · 后台运行中")
                .font(.headline)

            Divider()

            Button("打开 UniMail 主窗口") {
                appDelegate.showMainWindow()
            }

            Button("撰写新邮件") {
                appDelegate.showMainWindow()
                viewModel.openCompose()
            }

            Button("立即同步全部邮箱") {
                Task { await viewModel.syncAllAccounts() }
            }

            Button("检查更新…") {
                appDelegate.showMainWindow()
                Task {
                    await AppUpdateService.shared.checkForUpdates(manual: true)
                    if let msg = AppUpdateService.shared.statusMessage {
                        viewModel.showBanner(msg, isError: false)
                    }
                }
            }

            Divider()

            Button("退出 UniMail") {
                appDelegate.forceQuit = true
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q", modifiers: .command)
        } label: {
            let unreadCount = viewModel.totalUnread
            HStack(spacing: 3) {
                Image(systemName: unreadCount > 0 ? "envelope.badge.fill" : "envelope.fill")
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
    var forceQuit: Bool = false
    private var pendingURLs: [URL] = []
    private weak var mainWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            self?.attachMainWindowDelegate()
        }
    }

    func attachMainWindowDelegate() {
        if let win = NSApplication.shared.windows.first(where: { $0.canBecomeMain && $0.isVisible }) {
            mainWindow = win
            if win.delegate == nil {
                win.delegate = self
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
