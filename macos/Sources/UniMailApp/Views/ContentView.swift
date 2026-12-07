import SwiftUI
import AppKit
import UniMailCore

struct ContentView: View {
    @Bindable var viewModel: MailViewModel
    @State private var showSidebar: Bool = true
    @State private var hasAppliedInitialRatio: Bool = false
    @Environment(\.colorScheme) private var systemColorScheme

    private var effectiveColorScheme: ColorScheme {
        viewModel.appearance.colorScheme ?? systemColorScheme
    }

    var body: some View {
        let _ = L10n.shared.resolved
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                // Single razor-slim 34pt native top bar (traffic lights left, compact small icons far right)
                TopChromeBar(
                    viewModel: viewModel,
                    showSidebar: $showSidebar
                )

                Divider()

                if let release = AppUpdateService.shared.availableUpdate,
                   !AppUpdateService.shared.dismissedBanner {
                    let updater = AppUpdateService.shared
                    let ready = updater.isReadyToRestart
                    VStack(spacing: 0) {
                        HStack(spacing: 10) {
                            Image(systemName: ready ? "sparkles" : "arrow.down.circle.fill")
                                .foregroundStyle(ready ? Color.green : Color.accentColor)
                            Text(
                                ready
                                    ? L("UniMail v\(release.version) 已下载就绪，重启即可生效", en: "UniMail v\(release.version) ready — restart to update", ja: "UniMail v\(release.version) 準備完了（再起動で適用）")
                                    : updater.isDownloading
                                        ? L("正在下载 UniMail v\(release.version) · \(updater.formattedProgressDetail)", en: "Downloading UniMail v\(release.version) · \(updater.formattedProgressDetail)", ja: "UniMail v\(release.version) をダウンロード中 · \(updater.formattedProgressDetail)")
                                        : L("发现新版本 UniMail v\(release.version)", en: "New version available: UniMail v\(release.version)", ja: "新バージョン UniMail v\(release.version) が利用可能")
                            )
                                .font(.system(size: 12.5, weight: .semibold))
                                .monospacedDigit()
                            if updater.isDownloading {
                                ProgressView(value: updater.downloadProgress, total: 1.0)
                                    .progressViewStyle(.linear)
                                    .frame(width: 110)
                                    .tint(Color.accentColor)
                            } else if let notes = release.notes, !notes.isEmpty {
                                Text(notes)
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Button {
                                Task { await updater.downloadAndInstallUpdate() }
                            } label: {
                                Text(
                                    updater.isApplyingUpdate
                                        ? L("正在重启更新…", en: "Restarting…", ja: "再起動中…")
                                        : updater.isDownloading
                                            ? "\(updater.progressPercent)%"
                                            : ready
                                                ? L("立即重启更新", en: "Restart to Update", ja: "再起動して更新")
                                                : L("更新并重启", en: "Update & Restart", ja: "更新して再起動")
                                )
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .monospacedDigit()
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 4)
                                    .background(ready ? Color.green : Color.accentColor, in: Capsule())
                                    .foregroundStyle(.white)
                            }
                            .buttonStyle(.plain)
                            .disabled(updater.isDownloading || updater.isApplyingUpdate)

                            Button {
                                updater.dismissedBanner = true
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)

                        if updater.isDownloading {
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Rectangle().fill(Color.accentColor.opacity(0.15))
                                    Rectangle()
                                        .fill(Color.accentColor)
                                        .frame(width: max(4, geo.size.width * updater.downloadProgress))
                                        .animation(.easeOut(duration: 0.15), value: updater.downloadProgress)
                                }
                            }
                            .frame(height: 2.5)
                        }
                    }
                    .background((ready ? Color.green : Color.accentColor).opacity(0.09))
                    Divider()
                }

                if !viewModel.hasBootstrapped {
                    UniTheme.windowCanvas
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if viewModel.accounts.isEmpty {
                    WelcomeOnboardingView(viewModel: viewModel)
                } else {
                    // Pure macOS HSplitView:
                    // - In Mail mode: 3 columns at 1:1.5:3.5 (Sidebar | MessageList | MessageDetail)
                    // - In Workspace Tool mode: 2 columns (Sidebar | Full-Bleed Spacious Tool Page)
                    HSplitView {
                        if showSidebar && !viewModel.isZenFocusMode {
                            SidebarView(viewModel: viewModel)
                                .frame(minWidth: 180, maxWidth: 340)
                        }

                        if let toolPage = viewModel.activeToolPage {
                            WorkspaceToolRouterView(page: toolPage, viewModel: viewModel)
                                .frame(minWidth: 680, maxWidth: .infinity, maxHeight: .infinity)
                        } else {
                            if !viewModel.isZenFocusMode {
                                MessageListView(viewModel: viewModel)
                                    .frame(minWidth: 260, maxWidth: 640)
                            }

                            MessageDetailView(viewModel: viewModel)
                                .frame(minWidth: 420, maxWidth: .infinity, maxHeight: .infinity)
                                .background(
                                    SplitViewInitialRatioApplier(
                                        sidebarVisible: showSidebar && !viewModel.isZenFocusMode,
                                        listVisible: !viewModel.isZenFocusMode,
                                        hasAppliedInitialRatio: $hasAppliedInitialRatio
                                    )
                                )
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .onChange(of: viewModel.searchQuery) { _, _ in
                        viewModel.scheduleSearchReload()
                    }
                }
            }
            .ignoresSafeArea(.container, edges: .top)

            // Floating Undo-Send Countdown Pill OR Translucent Toast Notification
            if let pending = viewModel.pendingSend {
                HStack(spacing: 11) {
                    Image(systemName: "paperplane.fill")
                        .font(.system(size: 12.5))
                        .foregroundStyle(Color.accentColor)

                    Text(
                        L(
                            "正在通过「\(pending.accountName)」发送给 \(pending.recipientSummary)（\(pending.remainingSeconds)s）…",
                            en: "Sending to \(pending.recipientSummary) via \(pending.accountName) (\(pending.remainingSeconds)s)…",
                            ja: "「\(pending.accountName)」から \(pending.recipientSummary) へ送信中（\(pending.remainingSeconds)秒）…"
                        )
                    )
                        .font(.system(size: 12.5, weight: .medium))
                        .monospacedDigit()
                        .lineLimit(1)

                    Button {
                        viewModel.sendPendingImmediately()
                    } label: {
                        Text(L("立即发送"))
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)

                    Button {
                        viewModel.cancelPendingSendAndReopen()
                    } label: {
                        Text(L("撤销发送"))
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Color.red.opacity(0.9), in: Capsule())
                    }
                    .buttonStyle(SpringPressButtonStyle(scale: 0.94))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .background(.regularMaterial, in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(Color.accentColor.opacity(0.35), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.18), radius: 16, y: 6)
                .padding(.bottom, 18)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if let notice = viewModel.bannerNotice {
                HStack(spacing: 10) {
                    Image(systemName: notice.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .font(.system(size: 13.5))
                        .foregroundStyle(notice.isError ? .red : .green)

                    Text(notice.message)
                        .font(.system(size: 12.5, weight: .medium))
                        .lineLimit(2)

                    if notice.canUndoDelete {
                        Button {
                            Task { await viewModel.undoLastDelete() }
                        } label: {
                            Text(L("撤销 ⌘Z"))
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 3.5)
                                .background(Color.accentColor, in: Capsule())
                        }
                        .buttonStyle(SpringPressButtonStyle(scale: 0.94))
                    }

                    Button {
                        viewModel.bannerNotice = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 15)
                .padding(.vertical, 9)
                .background(.regularMaterial, in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(UniTheme.strongHairline, lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.15), radius: 14, y: 6)
                .padding(.bottom, 18)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            // ⌘K Command Palette Overlay
            if viewModel.showingCommandPalette {
                CommandPaletteOverlay(viewModel: viewModel)
                    .transition(.opacity)
            }

            // Keyboard Shortcut Guide Overlay
            if viewModel.showingShortcutGuide {
                ShortcutGuideOverlay {
                    viewModel.showingShortcutGuide = false
                }
                .transition(.opacity)
            }

            // Touch ID / System Password Privacy Lock Veil
            if viewModel.isLocked {
                PrivacyLockOverlay(viewModel: viewModel)
                    .transition(.opacity)
            }
        }
        .background(KeyboardListMonitor(viewModel: viewModel))
        .preferredColorScheme(viewModel.appearance.colorScheme)
        .tint(viewModel.visualVibe.accentTint(for: effectiveColorScheme))
        .animation(.easeInOut(duration: 0.26), value: viewModel.visualVibe)
        .animation(.spring(response: 0.25, dampingFraction: 0.86), value: viewModel.bannerNotice)
        .animation(.spring(response: 0.25, dampingFraction: 0.86), value: viewModel.pendingSend)
        .animation(.easeOut(duration: 0.14), value: viewModel.showingCommandPalette)
        .animation(.easeOut(duration: 0.14), value: viewModel.showingShortcutGuide)
        .animation(.easeInOut(duration: 0.2), value: viewModel.isLocked)
        .sheet(isPresented: $viewModel.showingAddAccount) {
            AddAccountSheet(viewModel: viewModel, editingAccount: nil)
        }
        .sheet(item: $viewModel.editingAccount) { acc in
            AddAccountSheet(viewModel: viewModel, editingAccount: acc)
        }
        .sheet(item: $viewModel.previewingEMLMessage) { emlMessage in
            EMLPreviewSheet(message: emlMessage, viewModel: viewModel)
                .frame(width: 820, height: 640)
        }
    }
}

/// Renders all standalone workspace tools seamlessly inside the right-hand pane instead of modal popups.
private struct WorkspaceToolRouterView: View {
    let page: WorkspaceToolPage
    @Bindable var viewModel: MailViewModel

    var body: some View {
        switch page {
        case .attachments:
            AttachmentCenterView(viewModel: viewModel)
        case .rules:
            MailRulesManagerView(viewModel: viewModel)
        case .contacts:
            ContactsManagerView(viewModel: viewModel)
        case .scheduledSends:
            ScheduledSendsView(viewModel: viewModel)
        case .templates:
            TemplateManagerView(viewModel: viewModel)
        case .themes:
            ThemeGalleryView(viewModel: viewModel)
        case .storage:
            StorageAndICloudView(viewModel: viewModel)
        case .mcp:
            MCPSetupView(viewModel: viewModel)
        case .license:
            LicenseActivationView(viewModel: viewModel)
        case .help:
            HelpCenterView(viewModel: viewModel)
        }
    }
}

// MARK: - Ultra-Slim Right-Aligned Small-Icon Top Chrome Bar

private struct TopChromeBar: View {
    @Bindable var viewModel: MailViewModel
    @Binding var showSidebar: Bool
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            // Draggable window area across empty space
            WindowDragSurface()

            HStack(spacing: 4) {
                // Exact macOS traffic-light clearance
                Color.clear.frame(width: 74, height: 1)

                if !viewModel.accounts.isEmpty {
                    CompactTopIconButton(
                        systemName: "sidebar.left",
                        helpText: showSidebar ? L("收起侧边栏") : L("展开侧边栏")
                    ) {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            if viewModel.isZenFocusMode {
                                viewModel.isZenFocusMode = false
                                showSidebar = true
                            } else {
                                showSidebar.toggle()
                            }
                        }
                    }
                }

                Spacer()

                // Compact small-icon menu strictly aligned to the FAR RIGHT
                if !viewModel.accounts.isEmpty {
                    HStack(spacing: 3) {
                        Button {
                            Task { await viewModel.syncAllAccounts() }
                        } label: {
                            Group {
                                if viewModel.isAnySyncing {
                                    ProgressView()
                                        .controlSize(.mini)
                                        .scaleEffect(0.75)
                                } else {
                                    Image(systemName: "arrow.triangle.2.circlepath")
                                        .font(.system(size: 11.5, weight: .medium))
                                }
                            }
                            .foregroundStyle(.secondary)
                            .frame(width: 24, height: 24)
                        }
                        .buttonStyle(CompactTopHoverStyle())
                        .help(L("同步全部邮箱 (⌘R)"))

                        CompactTopIconButton(
                            systemName: "square.and.pencil",
                            helpText: L("新建邮件 (⌘N)")
                        ) {
                            viewModel.openCompose()
                        }

                        CompactTopIconButton(
                            systemName: "command",
                            helpText: L("快捷命令面板 (⌘K)")
                        ) {
                            viewModel.showingCommandPalette = true
                        }

                        CompactTopIconButton(
                            systemName: "plus",
                            helpText: L("添加邮箱账号 (⌘⇧A)")
                        ) {
                            viewModel.requestAddAccountFlow()
                        }

                        // Compact Display & Preferences Menu
                        Menu {
                            Section(L("主题与外观")) {
                                Button {
                                    viewModel.openTool(.themes)
                                } label: {
                                    Label(L("打开主题与外观画廊（8 套预览）…"), systemImage: "paintpalette.fill")
                                }
                                Menu(L("快速切换：\(viewModel.visualVibe.localizedTitle)", en: "Theme: \(viewModel.visualVibe.localizedTitle)", ja: "テーマ：\(viewModel.visualVibe.localizedTitle)")) {
                                    ForEach(VisualVibe.allCases) { vibe in
                                        Button {
                                            withAnimation(.easeInOut(duration: 0.26)) {
                                                viewModel.visualVibe = vibe
                                            }
                                            viewModel.showBanner(
                                                L("已切换主题风格：\(vibe.localizedTitle)（\(vibe.localizedSubtitle)）", en: "Theme switched to \(vibe.localizedTitle)", ja: "テーマを変更しました：\(vibe.localizedTitle)"),
                                                isError: false
                                            )
                                        } label: {
                                            if viewModel.visualVibe == vibe {
                                                Label("\(vibe.localizedTitle) · \(vibe.localizedSubtitle)", systemImage: "checkmark")
                                            } else {
                                                Label("\(vibe.localizedTitle) · \(vibe.localizedSubtitle)", systemImage: vibe.symbol)
                                            }
                                        }
                                    }
                                }
                                Menu {
                                    ForEach(AppLanguage.allCases) { lang in
                                        Button {
                                            L10n.shared.preference = lang
                                            viewModel.showBanner(
                                                L("已切换界面语言：\(lang.displayName)", en: "Language set to \(lang.displayName)", ja: "表示言語を変更しました：\(lang.displayName)"),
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
                                } label: {
                                    Label(L("语言 / Language / 言語", en: "Language / 语言 / 言語", ja: "言語 / Language / 语言"), systemImage: "globe")
                                }
                            }
                            Section(L("明暗外观与密度")) {
                                Menu(L("外观：\(viewModel.appearance.localizedTitle)", en: "Appearance: \(viewModel.appearance.localizedTitle)", ja: "外観：\(viewModel.appearance.localizedTitle)")) {
                                    ForEach(AppAppearance.allCases) { mode in
                                        Button {
                                            viewModel.appearance = mode
                                        } label: {
                                            if viewModel.appearance == mode {
                                                Label(mode.localizedTitle, systemImage: "checkmark")
                                            } else {
                                                Text(mode.localizedTitle)
                                            }
                                        }
                                    }
                                }
                                Menu(L("列表密度：\(viewModel.listDensity.localizedTitle)", en: "Density: \(viewModel.listDensity.localizedTitle)", ja: "密度：\(viewModel.listDensity.localizedTitle)")) {
                                    ForEach(ListDensity.allCases) { d in
                                        Button {
                                            viewModel.listDensity = d
                                        } label: {
                                            if viewModel.listDensity == d {
                                                Label(d.localizedTitle, systemImage: "checkmark")
                                            } else {
                                                Text(d.localizedTitle)
                                            }
                                        }
                                    }
                                }
                                Button {
                                    viewModel.groupByConversation.toggle()
                                } label: {
                                    Label(
                                        viewModel.groupByConversation ? L("按同主题会话折叠（开）") : L("按同主题会话折叠（关）"),
                                        systemImage: viewModel.groupByConversation ? "checkmark" : "bubble.left.and.bubble.right"
                                    )
                                }
                            }
                            Section(L("自动收信与提醒")) {
                                Menu(L("收信频率：\(viewModel.autoSyncInterval.localizedShortLabel)", en: "Sync: \(viewModel.autoSyncInterval.localizedShortLabel)", ja: "同期：\(viewModel.autoSyncInterval.localizedShortLabel)")) {
                                    ForEach(AutoSyncInterval.allCases) { interval in
                                        Button {
                                            viewModel.autoSyncInterval = interval
                                        } label: {
                                            if viewModel.autoSyncInterval == interval {
                                                Label(interval.localizedDisplayName, systemImage: "checkmark")
                                            } else {
                                                Text(interval.localizedDisplayName)
                                            }
                                        }
                                    }
                                }
                                Button {
                                    viewModel.enableIMAPIdlePush.toggle()
                                } label: {
                                    Label(
                                        viewModel.enableIMAPIdlePush ? L("IMAP IDLE 实时推送（开）") : L("IMAP IDLE 实时推送（关）"),
                                        systemImage: viewModel.enableIMAPIdlePush ? "checkmark" : "bolt.slash"
                                    )
                                }
                                Button {
                                    viewModel.enableNewMailNotifications.toggle()
                                } label: {
                                    Label(
                                        viewModel.enableNewMailNotifications ? L("新邮件系统通知（开）") : L("新邮件系统通知（关）"),
                                        systemImage: viewModel.enableNewMailNotifications ? "checkmark" : "bell.slash"
                                    )
                                }
                                Button {
                                    viewModel.showDockUnreadBadge.toggle()
                                } label: {
                                    Label(
                                        viewModel.showDockUnreadBadge ? L("Dock 未读角标（开）") : L("Dock 未读角标（关）"),
                                        systemImage: viewModel.showDockUnreadBadge ? "checkmark" : "app.badge"
                                    )
                                }
                                Button {
                                    viewModel.autoLoadRemoteImages.toggle()
                                } label: {
                                    Label(
                                        viewModel.autoLoadRemoteImages ? L("自动加载邮件图片（开）") : L("自动加载邮件图片（关）"),
                                        systemImage: viewModel.autoLoadRemoteImages ? "checkmark" : "eye.slash"
                                    )
                                }
                                Button {
                                    viewModel.stripTrackingPixels.toggle()
                                } label: {
                                    Label(
                                        viewModel.stripTrackingPixels ? L("屏蔽隐藏追踪像素（开）") : L("屏蔽隐藏追踪像素（关）"),
                                        systemImage: viewModel.stripTrackingPixels ? "checkmark" : "shield.slash"
                                    )
                                }
                                Menu(L("撤销发送延迟：\(viewModel.undoSendDelay.localizedShortLabel)", en: "Undo Send: \(viewModel.undoSendDelay.localizedShortLabel)", ja: "送信取消：\(viewModel.undoSendDelay.localizedShortLabel)")) {
                                    ForEach(UndoSendDelay.allCases) { delay in
                                        Button {
                                            viewModel.undoSendDelay = delay
                                        } label: {
                                            if viewModel.undoSendDelay == delay {
                                                Label(delay.localizedDisplayName, systemImage: "checkmark")
                                            } else {
                                                Text(delay.localizedDisplayName)
                                            }
                                        }
                                    }
                                }
                                Menu(L("自动标为已读：\(viewModel.autoMarkReadDelay.localizedShortLabel)", en: "Auto Mark Read: \(viewModel.autoMarkReadDelay.localizedShortLabel)", ja: "自動既読：\(viewModel.autoMarkReadDelay.localizedShortLabel)")) {
                                    ForEach(AutoMarkReadDelay.allCases) { mode in
                                        Button {
                                            viewModel.autoMarkReadDelay = mode
                                        } label: {
                                            if viewModel.autoMarkReadDelay == mode {
                                                Label(mode.localizedDisplayName, systemImage: "checkmark")
                                            } else {
                                                Text(mode.localizedDisplayName)
                                            }
                                        }
                                    }
                                }
                            }
                            Divider()
                            Button {
                                viewModel.lockAppNow()
                            } label: {
                                Label(L("立即锁定 UniMail (⌘⌃L)"), systemImage: "lock.fill")
                            }
                            Button {
                                if !viewModel.isAppLockEnabled {
                                    Task {
                                        await viewModel.toggleAppLockEnabled()
                                        if viewModel.isAppLockEnabled {
                                            viewModel.lockOnLaunch = true
                                        }
                                    }
                                } else {
                                    viewModel.lockOnLaunch.toggle()
                                }
                            } label: {
                                Label(
                                    (viewModel.isAppLockEnabled && viewModel.lockOnLaunch)
                                        ? L("启动时自动锁定（开）")
                                        : L("启动时自动锁定（关）"),
                                    systemImage: (viewModel.isAppLockEnabled && viewModel.lockOnLaunch) ? "lock.shield.fill" : "lock.open"
                                )
                            }
                            Divider()
                            if MailViewModel.commercialLicensingEnabled {
                                Button {
                                    viewModel.openTool(.license)
                                } label: {
                                    Label(
                                        viewModel.isProUnlocked ? L("UniMail Pro 已激活") : L("升级 / 激活 UniMail Pro…"),
                                        systemImage: viewModel.isProUnlocked ? "checkmark.seal.fill" : "crown.fill"
                                    )
                                }
                            }
                            Button {
                                viewModel.openLocalEMLFile()
                            } label: {
                                Label(L("打开本地 .eml 邮件文件… (⌘O)"), systemImage: "doc.richtext")
                            }
                            Button {
                                viewModel.openTool(.help)
                            } label: {
                                Label(L("UniMail 使用帮助与指南 (⌘?)"), systemImage: "questionmark.circle")
                            }
                            Button {
                                viewModel.showingShortcutGuide = true
                            } label: {
                                Label(L("键盘快捷键速查 (⌘⇧/)"), systemImage: "keyboard")
                            }
                        } label: {
                            Image(systemName: "slider.horizontal.3")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(.secondary)
                                .frame(width: 24, height: 24)
                        }
                        .menuStyle(.borderlessButton)
                        .menuIndicator(.hidden)
                        .frame(width: 24, height: 24)
                        .help(L("外观氛围、自动收信与偏好设置"))
                    }
                    .padding(.trailing, 10)
                }
            }
        }
        .frame(height: 34)
        .background(viewModel.visualVibe.chromeFill(for: colorScheme))
    }
}

private struct PrivacyLockOverlay: View {
    @Bindable var viewModel: MailViewModel

    var body: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .ignoresSafeArea()

            VStack(spacing: 18) {
                ZStack {
                    Circle()
                        .fill(Color.accentColor.opacity(0.14))
                        .frame(width: 72, height: 72)
                    Image(systemName: "lock.shield.fill")
                        .font(.system(size: 32, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                }

                VStack(spacing: 5) {
                    Text(L("UniMail 已隐私锁定"))
                        .font(.system(size: 19, weight: .bold))
                    Text(
                        L(
                            "请通过 \(PrivacyLockService.biometryLabel) 或系统密码解锁以查看邮件",
                            en: "Unlock with \(PrivacyLockService.biometryLabel) or password to view your emails",
                            ja: "\(PrivacyLockService.biometryLabel) またはパスワードでロック解除してください"
                        )
                    )
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }

                if let err = viewModel.lockErrorMessage {
                    Text(err)
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                Button {
                    Task { await viewModel.unlockAppWithBiometrics() }
                } label: {
                    Label(
                        L("使用 \(PrivacyLockService.biometryLabel) 解锁", en: "Unlock with \(PrivacyLockService.biometryLabel)", ja: "\(PrivacyLockService.biometryLabel) でロック解除"),
                        systemImage: "touchid"
                    )
                        .font(.system(size: 13.5, weight: .semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
            }
            .padding(32)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(UniTheme.strongHairline, lineWidth: 1))
            .shadow(color: .black.opacity(0.22), radius: 28, y: 10)
        }
    }
}

private struct CompactTopIconButton: View {
    let systemName: String
    let helpText: String
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(isHovered ? .primary : .secondary)
                .frame(width: 24, height: 24)
                .background(
                    RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                        .fill(isHovered ? UniTheme.hoverFill : Color.clear)
                )
        }
        .buttonStyle(.plain)
        .onHover { hovering in isHovered = hovering }
        .help(helpText)
    }
}

private struct CompactTopHoverStyle: ButtonStyle {
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                    .fill(isHovered || configuration.isPressed ? UniTheme.hoverFill : Color.clear)
            )
            .onHover { hovering in isHovered = hovering }
    }
}

private struct WindowDragSurface: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        DragNSView()
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class DragNSView: NSView {
        private var lastClickTimestamp: TimeInterval = 0
        private var lastClickPoint: NSPoint = .zero

        override var mouseDownCanMoveWindow: Bool { true }

        override func mouseDown(with event: NSEvent) {
            let now = event.timestamp
            let loc = event.locationInWindow
            let dt = now - lastClickTimestamp
            let dist = hypot(loc.x - lastClickPoint.x, loc.y - lastClickPoint.y)
            let isDoubleClick = (event.clickCount == 2)
                || (dt > 0 && dt <= NSEvent.doubleClickInterval && dist <= 6.0)

            if isDoubleClick {
                lastClickTimestamp = 0
                handleTitlebarDoubleClick()
                return
            }

            lastClickTimestamp = now
            lastClickPoint = loc
            window?.performDrag(with: event)
        }

        private func handleTitlebarDoubleClick() {
            guard let window, !window.styleMask.contains(.fullScreen) else { return }
            let action = UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick") ?? "Maximize"
            switch action {
            case "Minimize":
                window.miniaturize(nil)
            case "None":
                break
            default:
                // "Maximize" / "Fill" (macOS standard titlebar double-click zoom)
                window.zoom(nil)
            }
        }
    }
}

/// Applies exact 1:1.5:3.5 default column divider positions (1/6 : 1.5/6 : 3.5/6) on initial mount
/// without causing a post-render visual jump when columns already match the ratio.
private struct SplitViewInitialRatioApplier: NSViewRepresentable {
    let sidebarVisible: Bool
    let listVisible: Bool
    @Binding var hasAppliedInitialRatio: Bool

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> RatioAnchorView {
        let v = RatioAnchorView()
        v.onAttach = { [weak coordinator = context.coordinator] view in
            coordinator?.applyIfNeeded(from: view, alreadyApplied: hasAppliedInitialRatio) {
                DispatchQueue.main.async {
                    hasAppliedInitialRatio = true
                }
            }
        }
        return v
    }

    func updateNSView(_ nsView: RatioAnchorView, context: Context) {
        guard sidebarVisible && listVisible, !hasAppliedInitialRatio else { return }
        context.coordinator.applyIfNeeded(from: nsView, alreadyApplied: hasAppliedInitialRatio) {
            DispatchQueue.main.async {
                hasAppliedInitialRatio = true
            }
        }
    }

    final class RatioAnchorView: NSView {
        var onAttach: ((NSView) -> Void)?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window != nil {
                onAttach?(self)
            }
        }
        override func layout() {
            super.layout()
            onAttach?(self)
        }
    }

    @MainActor
    final class Coordinator {
        private var appliedLocally = false

        func applyIfNeeded(from nsView: NSView, alreadyApplied: Bool, onApplied: () -> Void) {
            guard !appliedLocally && !alreadyApplied else { return }
            var current: NSView? = nsView
            while let view = current {
                if let splitView = view as? NSSplitView, splitView.arrangedSubviews.count == 3 {
                    let totalWidth = splitView.bounds.width
                    if totalWidth > 300 {
                        let dividerThickness = splitView.dividerThickness
                        let usable = totalWidth - dividerThickness * 2
                        let col1 = floor(usable * (1.0 / 6.0))
                        let col2 = floor(usable * (1.5 / 6.0))
                        let targetPos0 = col1
                        let targetPos1 = col1 + dividerThickness + col2
                        let cur0 = splitView.arrangedSubviews[0].frame.width
                        let cur1 = cur0 + dividerThickness + splitView.arrangedSubviews[1].frame.width
                        if abs(cur0 - targetPos0) > 6 || abs(cur1 - targetPos1) > 6 {
                            splitView.setPosition(targetPos0, ofDividerAt: 0)
                            splitView.setPosition(targetPos1, ofDividerAt: 1)
                        }
                        appliedLocally = true
                        onApplied()
                    }
                    break
                }
                current = view.superview
            }
        }
    }
}

/// Safe native macOS keyboard monitor for single-key mail list navigation (`↑` / `↓` / `↩` / `⌫`)
/// when focus is NOT inside a text input, search field, or WKWebView.
private struct KeyboardListMonitor: NSViewRepresentable {
    let viewModel: MailViewModel

    func makeCoordinator() -> Coordinator {
        Coordinator(viewModel: viewModel)
    }

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        context.coordinator.installIfNeeded()
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.viewModel = viewModel
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.uninstall()
    }

    @MainActor
    final class Coordinator {
        var viewModel: MailViewModel
        private var monitor: Any?

        init(viewModel: MailViewModel) {
            self.viewModel = viewModel
        }

        func installIfNeeded() {
            guard monitor == nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self else { return event }
                return self.handleKeyDown(event)
            }
        }

        func uninstall() {
            if let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
        }

        private func handleKeyDown(_ event: NSEvent) -> NSEvent? {
            let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])

            // Only act when the main UniMail window is active, has no sheet, and is showing the mail 3-column workspace
            guard let keyWindow = NSApp.keyWindow,
                  keyWindow === NSApp.mainWindow,
                  keyWindow.attachedSheet == nil,
                  !viewModel.isLocked,
                  !viewModel.showingCommandPalette,
                  !viewModel.showingShortcutGuide,
                  !viewModel.showingAddAccount,
                  viewModel.editingAccount == nil,
                  viewModel.previewingEMLMessage == nil,
                  viewModel.activeToolPage == nil,
                  !viewModel.accounts.isEmpty else {
                return event
            }

            // Never hijack typing inside TextField / TextEditor / NSTextView / NSSearchField / WKWebView
            if let responder = keyWindow.firstResponder {
                let className = NSStringFromClass(type(of: responder))
                if responder is NSText
                    || responder is NSTextField
                    || responder is NSTextView
                    || responder is NSSearchField
                    || className.contains("WK")
                    || className.contains("TextField")
                    || className.contains("TextView")
                    || className.contains("Editor") {
                    return event
                }
            }

            // ⌘A selects all visible emails in the list
            if flags == .command, event.charactersIgnoringModifiers?.lowercased() == "a" {
                viewModel.selectAllVisibleMessages()
                return nil
            }

            // Never act when Command/Option/Control is held beyond ⌘A above
            let nonShiftFlags = event.modifierFlags.intersection([.command, .option, .control])
            guard nonShiftFlags.isEmpty else { return event }

            // `?` (which naturally carries Shift on most keyboard layouts) opens Keyboard Shortcut Guide
            if event.characters == "?" {
                viewModel.showingShortcutGuide = true
                return nil
            }

            // Shift + ArrowUp / ArrowDown extends contiguous multi-selection range
            if event.modifierFlags.contains(.shift) {
                switch event.keyCode {
                case 125: // Shift + Down arrow
                    viewModel.extendSelectionByKeyboard(offset: 1)
                    return nil
                case 126: // Shift + Up arrow
                    viewModel.extendSelectionByKeyboard(offset: -1)
                    return nil
                default:
                    return event
                }
            }

            switch event.keyCode {
            case 53: // Escape -> clear multi-selection
                if viewModel.isSelectionMode || !viewModel.checkedMessageIds.isEmpty {
                    viewModel.clearCheckedMessages()
                    return nil
                }
                return event
            case 125: // Down arrow
                Task { @MainActor in
                    await self.viewModel.selectAdjacentMessage(offset: 1)
                }
                return nil
            case 126: // Up arrow
                Task { @MainActor in
                    await self.viewModel.selectAdjacentMessage(offset: -1)
                }
                return nil
            case 36: // Return -> open selected email in standalone window
                if let msg = viewModel.selectedMessageDetail {
                    viewModel.openMessageInStandaloneWindow(msg)
                    return nil
                }
                return event
            case 51, 117: // Backspace / Forward Delete -> batch delete if multi-selected, else delete selected
                if viewModel.isSelectionMode && !viewModel.checkedMessageIds.isEmpty {
                    Task { @MainActor in
                        await self.viewModel.batchDeleteChecked()
                    }
                    return nil
                }
                if let msg = viewModel.selectedMessageDetail {
                    Task { @MainActor in
                        await self.viewModel.deleteMessage(msg)
                    }
                    return nil
                }
                return event
            default:
                break
            }

            // Power-user single-key navigation & triage shortcuts (Gmail / Superhuman style)
            guard let chars = event.charactersIgnoringModifiers?.lowercased(), chars.count == 1 else {
                return event
            }

            switch chars {
            case "j":
                Task { @MainActor in
                    await self.viewModel.selectAdjacentMessage(offset: 1)
                }
                return nil
            case "k":
                Task { @MainActor in
                    await self.viewModel.selectAdjacentMessage(offset: -1)
                }
                return nil
            case "e":
                if viewModel.isSelectionMode && !viewModel.checkedMessageIds.isEmpty {
                    Task { @MainActor in
                        await self.viewModel.batchArchiveChecked()
                    }
                    return nil
                }
                if let msg = viewModel.selectedMessageDetail {
                    Task { @MainActor in
                        await self.viewModel.archiveMessage(msg)
                    }
                    return nil
                }
                return event
            case "s":
                if viewModel.isSelectionMode && !viewModel.checkedMessageIds.isEmpty {
                    Task { @MainActor in
                        await self.viewModel.batchStarChecked(isStarred: true)
                    }
                    return nil
                }
                if let msg = viewModel.selectedMessageDetail {
                    Task { @MainActor in
                        await self.viewModel.toggleStarred(msg)
                    }
                    return nil
                }
                return event
            case "u":
                if let msg = viewModel.selectedMessageDetail {
                    Task { @MainActor in
                        await self.viewModel.toggleRead(msg)
                    }
                    return nil
                }
                return event
            case "r":
                if let msg = viewModel.selectedMessageDetail {
                    viewModel.openReply(to: msg, replyAll: false)
                    return nil
                }
                return event
            case "a":
                if let msg = viewModel.selectedMessageDetail {
                    viewModel.openReply(to: msg, replyAll: true)
                    return nil
                }
                return event
            case "f":
                if let msg = viewModel.selectedMessageDetail {
                    viewModel.openForward(of: msg)
                    return nil
                }
                return event
            case "c":
                viewModel.openCompose()
                return nil
            case "/":
                viewModel.triggerSearchFocus()
                return nil
            default:
                return event
            }
        }
    }
}
