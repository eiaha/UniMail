import SwiftUI
import UniMailCore

// MARK: - Welcome Onboarding (Calm, High-Craft First Impression)

struct WelcomeOnboardingView: View {
    @Bindable var viewModel: MailViewModel

    private var highlights: [(icon: String, title: String, detail: String)] {
        [
            ("sparkles.rectangle.stack", L("14+ 国内外邮箱一键适配"), L("内置 QQ、163/126、阿里/腾讯/飞书企业邮、iCloud、Outlook / Gmail OAuth 2.0 一键登录")),
            ("checkmark.shield", L("专治国内邮箱协议兼容坑"), L("内置网易 RFC 2971 IMAP ID、Modified UTF-7 中文文件夹与 GB18030/GBK 防乱码")),
            ("tray.2", L("统一收件箱 + 色彩身份区分"), L("所有邮箱聚合扫读，回复自动匹配原收件账号，不再来回切换多个客户端")),
            ("lock.laptopcomputer", L("AES-256 加密库 + iCloud 云盘同步"), L("免钥匙串弹窗干扰，支持自定义保存目录迁移、iCloud 备份与原生 MCP AI Agent 接入"))
        ]
    }

    private var providerPills: [String] {
        switch L10n.shared.resolved {
        case .zhHans:
            return ["QQ", "163", "126", "腾讯企邮", "阿里企邮", "飞书", "iCloud", "Gmail", "Outlook", "自定义 IMAP"]
        case .en:
            return ["Gmail", "Outlook", "iCloud", "Fastmail", "Zoho", "QQ", "163", "126", "Enterprise", "Custom IMAP"]
        case .ja:
            return ["Gmail", "Outlook", "iCloud", "Fastmail", "Zoho", "QQ", "163", "126", "法人メール", "カスタム IMAP"]
        }
    }

    var body: some View {
        let _ = L10n.shared.resolved
        ZStack(alignment: .topTrailing) {
            RadialGradient(
                colors: [
                    Color.accentColor.opacity(0.08),
                    Color.clear
                ],
                center: .top,
                startRadius: 10,
                endRadius: 520
            )
            .ignoresSafeArea()

            VStack(spacing: 32) {
                Spacer(minLength: 20)

                VStack(spacing: 14) {
                    UniMailLogoMark(size: 76)

                    VStack(spacing: 6) {
                        Text("UniMail")
                            .font(.system(size: 32, weight: .bold, design: .rounded))
                            .tracking(-0.6)

                        Text(L("轻量、原生、高兼容的 macOS 多邮箱统一客户端"))
                            .font(.system(size: 15))
                            .foregroundStyle(.secondary)
                    }
                }

                LazyVGrid(
                    columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)],
                    spacing: 14
                ) {
                    ForEach(highlights, id: \.icon) { item in
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: item.icon)
                                .font(.system(size: 17, weight: .medium))
                                .foregroundStyle(Color.accentColor)
                                .frame(width: 32, height: 32)
                                .background(Color.accentColor.opacity(0.10), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.title)
                                    .font(.system(size: 13.5, weight: .semibold))
                                Text(item.detail)
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                                    .lineSpacing(2.5)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(16)
                        .background(UniTheme.elevatedSurface.opacity(0.9), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .strokeBorder(UniTheme.hairline, lineWidth: 1)
                        )
                    }
                }
                .frame(maxWidth: 740)
                .padding(.horizontal, 36)

                HStack(spacing: 8) {
                    ForEach(providerPills, id: \.self) { label in
                        Text(label)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(UniTheme.subtleFill, in: Capsule())
                    }
                }

                HStack(spacing: 12) {
                    Button {
                        viewModel.showingAddAccount = true
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "plus.circle.fill")
                            Text(L("添加我的第一个邮箱"))
                                .fontWeight(.semibold)
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 9)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)

                    Button {
                        Task { await viewModel.loadDemoWorkspace() }
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "sparkles")
                                .foregroundStyle(.orange)
                            Text(L("加载 4 账号演示体验"))
                                .fontWeight(.medium)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                }

                Spacer(minLength: 20)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Top-right compact language picker pill for immediate onboarding accessibility
            Menu {
                ForEach(AppLanguage.allCases) { lang in
                    Button {
                        L10n.shared.preference = lang
                    } label: {
                        if L10n.shared.preference == lang {
                            Label(lang.displayName, systemImage: "checkmark")
                        } else {
                            Text(lang.displayName)
                        }
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "globe")
                        .font(.system(size: 11.5, weight: .medium))
                    Text(L10n.shared.preference == .system ? L10n.shared.resolved.shortLabel : L10n.shared.preference.shortCode)
                        .font(.system(size: 11.5, weight: .medium))
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(UniTheme.elevatedSurface.opacity(0.92), in: Capsule())
                .overlay(Capsule().strokeBorder(UniTheme.hairline, lineWidth: 1))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .padding(.top, 18)
            .padding(.trailing, 22)
            .help(L("切换界面语言", en: "Switch Language", ja: "言語を切り替え"))
        }
    }
}

// MARK: - Pixel-Precise Custom Sidebar (Column 1 — Zero Arrow Overlap!)

struct SidebarView: View {
    @Bindable var viewModel: MailViewModel
    @Environment(\.colorScheme) private var colorScheme
    @State private var expandedAccountIds: Set<UUID> = []
    @State private var showingEmptyTrashAlert: Bool = false
    @State private var emptyTargetFolder: MailFolder? = nil
    @State private var newFolderTargetAccount: MailAccount? = nil
    @State private var newFolderNameInput: String = ""
    @State private var renameFolderTarget: (folder: MailFolder, account: MailAccount)? = nil
    @State private var renameFolderNameInput: String = ""

    private var latestSyncDate: Date? {
        viewModel.accounts.compactMap(\.lastSyncDate).max()
    }

    var body: some View {
        VStack(spacing: 0) {
            // Custom ScrollView Sidebar (Clean top breathing room — Compose & Sync live in unified toolbar!)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // Section 1: Unified Smart Mailboxes
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("统一收件"))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 10)
                            .padding(.bottom, 4)

                        SidebarNavRow(
                            title: L("统一收件箱"),
                            icon: "tray.2",
                            selectedIcon: "tray.2.fill",
                            tint: .accentColor,
                            badge: viewModel.unifiedInboxUnread,
                            emphasizeBadge: true,
                            isSelected: viewModel.selection == .unifiedInbox
                        ) {
                            select(.unifiedInbox)
                        }
                        .contextMenu {
                            Button(L("将当前收件箱全部标为已读")) {
                                Task {
                                    viewModel.selection = .unifiedInbox
                                    viewModel.accountFilterId = nil
                                    viewModel.isSelectionMode = false
                                    viewModel.checkedMessageIds.removeAll()
                                    await viewModel.reloadMessages()
                                    await viewModel.markAllVisibleUnreadAsRead()
                                }
                            }
                            Button(L("同步全部邮箱")) {
                                Task { await viewModel.syncAllAccounts() }
                            }
                        }

                        SidebarNavRow(
                            title: L("未读邮件"),
                            icon: "envelope.badge",
                            selectedIcon: "envelope.badge.fill",
                            tint: .accentColor,
                            badge: viewModel.totalUnread,
                            emphasizeBadge: false,
                            isSelected: viewModel.selection == .unread
                        ) {
                            select(.unread)
                        }
                        .contextMenu {
                            Button(L("全部标为已读")) {
                                Task {
                                    viewModel.selection = .unread
                                    viewModel.isSelectionMode = false
                                    viewModel.checkedMessageIds.removeAll()
                                    await viewModel.reloadMessages()
                                    await viewModel.markAllVisibleUnreadAsRead()
                                }
                            }
                        }

                        SidebarNavRow(
                            title: L("星标邮件"),
                            icon: "star",
                            selectedIcon: "star.fill",
                            tint: .orange,
                            badge: viewModel.totalStarred,
                            emphasizeBadge: false,
                            isSelected: viewModel.selection == .starred,
                            onDropMessages: { payload in
                                Task { await viewModel.handleDroppedMessages(payload: payload, target: .starred) }
                                return true
                            }
                        ) {
                            select(.starred)
                        }

                        SidebarNavRow(
                            title: L("待办提醒"),
                            icon: "bell.badge",
                            selectedIcon: "bell.badge.fill",
                            tint: .orange,
                            badge: viewModel.todoReminderCount,
                            emphasizeBadge: false,
                            isSelected: viewModel.selection == .todoReminders
                        ) {
                            select(.todoReminders)
                        }

                        SidebarNavRow(
                            title: L("已发送"),
                            icon: "paperplane",
                            selectedIcon: "paperplane.fill",
                            tint: .secondary,
                            badge: 0,
                            emphasizeBadge: false,
                            isSelected: viewModel.selection == .unifiedSent
                        ) {
                            select(.unifiedSent)
                        }

                        SidebarNavRow(
                            title: L("草稿箱"),
                            icon: "doc.text",
                            selectedIcon: "doc.text.fill",
                            tint: .secondary,
                            badge: 0,
                            emphasizeBadge: false,
                            isSelected: viewModel.selection == .unifiedDrafts
                        ) {
                            select(.unifiedDrafts)
                        }

                        SidebarNavRow(
                            title: L("归档"),
                            icon: "archivebox",
                            selectedIcon: "archivebox.fill",
                            tint: .secondary,
                            badge: 0,
                            emphasizeBadge: false,
                            isSelected: viewModel.selection == .unifiedArchive,
                            onDropMessages: { payload in
                                Task { await viewModel.handleDroppedMessages(payload: payload, target: .archive) }
                                return true
                            }
                        ) {
                            select(.unifiedArchive)
                        }

                        SidebarNavRow(
                            title: L("废纸篓"),
                            icon: "trash",
                            selectedIcon: "trash.fill",
                            tint: .secondary,
                            badge: 0,
                            emphasizeBadge: false,
                            isSelected: viewModel.selection == .unifiedTrash,
                            onDropMessages: { payload in
                                Task { await viewModel.handleDroppedMessages(payload: payload, target: .trash) }
                                return true
                            }
                        ) {
                            select(.unifiedTrash)
                        }
                        .contextMenu {
                            Button(L("清空全部废纸篓…"), role: .destructive) {
                                emptyTargetFolder = nil
                                showingEmptyTrashAlert = true
                            }
                        }
                    }

                    // Section 1.5: Saved Smart Searches (shown only when user has saved filters)
                    if !viewModel.savedSearches.isEmpty {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L("智能筛选"))
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.tertiary)
                                .padding(.horizontal, 10)
                                .padding(.bottom, 3)

                            ForEach(viewModel.savedSearches) { saved in
                                SidebarNavRow(
                                    title: saved.name,
                                    icon: "bookmark",
                                    selectedIcon: "bookmark.fill",
                                    tint: .indigo,
                                    badge: 0,
                                    emphasizeBadge: false,
                                    isSelected: viewModel.selection == .unifiedInbox && viewModel.searchQuery == saved.query
                                ) {
                                    viewModel.applySavedSearch(saved)
                                }
                                .contextMenu {
                                    Button(L("应用此智能筛选")) {
                                        viewModel.applySavedSearch(saved)
                                    }
                                    Divider()
                                    Button(L("删除智能筛选"), role: .destructive) {
                                        Task { await viewModel.deleteSavedSearch(saved) }
                                    }
                                }
                                .help(L("筛选条件：\(saved.query)", en: "Filter: \(saved.query)", ja: "フィルタ：\(saved.query)"))
                            }
                        }
                    }

                    // Section 2: Connected Mail Accounts (Custom chevron — zero overlap!)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(L("邮箱账号 (\(viewModel.accounts.count))", en: "Accounts (\(viewModel.accounts.count))", ja: "アカウント (\(viewModel.accounts.count))"))
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.tertiary)
                            Spacer()
                            Button {
                                viewModel.requestAddAccountFlow()
                            } label: {
                                Image(systemName: "plus")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 20, height: 20)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help(L("添加邮箱账号 (⌘⇧A)"))
                        }
                        .padding(.horizontal, 10)
                        .padding(.bottom, 3)

                        ForEach(viewModel.accounts) { account in
                            CustomAccountSidebarItem(
                                account: account,
                                disambiguatedName: viewModel.disambiguatedLabel(for: account),
                                folders: viewModel.foldersByAccount[account.id] ?? [],
                                selection: viewModel.selection,
                                isSyncing: viewModel.syncingAccountIds.contains(account.id),
                                isExpanded: expandedAccountIds.contains(account.id),
                                onToggleExpand: {
                                    withAnimation(.easeInOut(duration: 0.18)) {
                                        if expandedAccountIds.contains(account.id) {
                                            expandedAccountIds.remove(account.id)
                                        } else {
                                            expandedAccountIds.insert(account.id)
                                        }
                                    }
                                },
                                onSelectAccount: { select(.account(account.id)) },
                                onSelectFolder: { folderId in select(.folder(folderId)) },
                                onSync: { Task { await viewModel.syncAccount(account) } },
                                onMarkAllRead: { Task { await viewModel.markAccountAllRead(account) } },
                                onCreateFolder: {
                                    newFolderNameInput = ""
                                    newFolderTargetAccount = account
                                },
                                onEmptyFolder: { folder in
                                    emptyTargetFolder = folder
                                    showingEmptyTrashAlert = true
                                },
                                onRenameFolder: { folder in
                                    renameFolderNameInput = folder.displayName
                                    renameFolderTarget = (folder, account)
                                },
                                onDeleteFolder: { folder in
                                    Task { await viewModel.deleteCustomFolder(folder, account: account) }
                                },
                                onDropToFolder: { payload, folder in
                                    Task { await viewModel.handleDroppedMessages(payload: payload, target: .folder(folder)) }
                                    return true
                                },
                                onEdit: { viewModel.editingAccount = account },
                                onDelete: { Task { await viewModel.deleteAccount(account) } }
                            )
                        }
                    }

                    // Section 3: Workspace Tools (All open directly inside the right pane!)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("效率工具"))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 10)
                            .padding(.bottom, 3)

                        SidebarNavRow(
                            title: L("附件中心"),
                            icon: "paperclip",
                            selectedIcon: "paperclip.circle.fill",
                            tint: .teal,
                            badge: viewModel.totalAttachmentCount,
                            emphasizeBadge: false,
                            isSelected: viewModel.selection == .tool(.attachments)
                        ) {
                            viewModel.openTool(.attachments)
                        }

                        SidebarNavRow(
                            title: L("自动规则"),
                            icon: "line.3.horizontal.decrease.circle",
                            selectedIcon: "line.3.horizontal.decrease.circle.fill",
                            tint: .indigo,
                            badge: viewModel.rules.filter(\.isEnabled).count,
                            emphasizeBadge: false,
                            isSelected: viewModel.selection == .tool(.rules)
                        ) {
                            viewModel.openTool(.rules)
                        }

                        SidebarNavRow(
                            title: L("通讯录"),
                            icon: "person.2",
                            selectedIcon: "person.2.fill",
                            tint: .green,
                            badge: viewModel.contacts.count,
                            emphasizeBadge: false,
                            isSelected: viewModel.selection == .tool(.contacts)
                        ) {
                            viewModel.openTool(.contacts)
                        }

                        if !viewModel.scheduledSends.isEmpty {
                            SidebarNavRow(
                                title: L("定时发送"),
                                icon: "clock",
                                selectedIcon: "clock.fill",
                                tint: .blue,
                                badge: viewModel.scheduledSends.count,
                                emphasizeBadge: true,
                                isSelected: viewModel.selection == .tool(.scheduledSends)
                            ) {
                                viewModel.openTool(.scheduledSends)
                            }
                        }

                        SidebarNavRow(
                            title: L("发送模板"),
                            icon: "doc.text",
                            selectedIcon: "doc.text.fill",
                            tint: .orange,
                            badge: viewModel.templates.count,
                            emphasizeBadge: false,
                            isSelected: viewModel.selection == .tool(.templates)
                        ) {
                            viewModel.openTool(.templates)
                        }

                        SidebarNavRow(
                            title: L("主题外观"),
                            icon: "paintpalette",
                            selectedIcon: "paintpalette.fill",
                            tint: .pink,
                            badge: 0,
                            emphasizeBadge: false,
                            isSelected: viewModel.selection == .tool(.themes)
                        ) {
                            viewModel.openTool(.themes)
                        }

                        SidebarNavRow(
                            title: L("存储与 iCloud"),
                            icon: "icloud",
                            selectedIcon: "icloud.fill",
                            tint: .blue,
                            badge: 0,
                            emphasizeBadge: false,
                            isSelected: viewModel.selection == .tool(.storage)
                        ) {
                            viewModel.openTool(.storage)
                        }

                        SidebarNavRow(
                            title: L("MCP · AI Agent"),
                            icon: "cpu",
                            selectedIcon: "cpu.fill",
                            tint: .purple,
                            badge: 0,
                            emphasizeBadge: false,
                            isSelected: viewModel.selection == .tool(.mcp)
                        ) {
                            viewModel.openTool(.mcp)
                        }

                        if MailViewModel.commercialLicensingEnabled {
                            SidebarNavRow(
                                title: viewModel.isProUnlocked ? L("Pro 授权") : L("升级 Pro"),
                                icon: viewModel.isProUnlocked ? "checkmark.seal" : "crown",
                                selectedIcon: viewModel.isProUnlocked ? "checkmark.seal.fill" : "crown.fill",
                                tint: viewModel.isProUnlocked ? .green : .orange,
                                badge: 0,
                                emphasizeBadge: false,
                                isSelected: viewModel.selection == .tool(.license)
                            ) {
                                viewModel.openTool(.license)
                            }
                        }

                        SidebarNavRow(
                            title: L("使用帮助"),
                            icon: "questionmark.circle",
                            selectedIcon: "questionmark.circle.fill",
                            tint: .secondary,
                            badge: 0,
                            emphasizeBadge: false,
                            isSelected: viewModel.selection == .tool(.help)
                        ) {
                            viewModel.openTool(.help)
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.top, 10)
                .padding(.bottom, 14)
            }

            Divider()

            // Minimal Live Auto-Sync Status Footer (Clickable to change interval!)
            HStack(spacing: 7) {
                Menu {
                    Section(L("实时推送与收信频率")) {
                        Button {
                            viewModel.enableIMAPIdlePush.toggle()
                        } label: {
                            Label(
                                viewModel.enableIMAPIdlePush ? L("IMAP IDLE 实时秒推（开）") : L("IMAP IDLE 实时秒推（关）"),
                                systemImage: viewModel.enableIMAPIdlePush ? "checkmark" : "bolt.slash"
                            )
                        }
                        Divider()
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
                    Divider()
                    Button(L("立即同步全部邮箱 (⌘R)")) {
                        Task { await viewModel.syncAllAccounts() }
                    }
                } label: {
                    HStack(spacing: 6) {
                        if viewModel.isAnySyncing {
                            ProgressView()
                                .controlSize(.mini)
                            Text(L("正在收信…"))
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        } else {
                            Circle()
                                .fill(!viewModel.idleConnectedAccountIds.isEmpty ? Color.green : (viewModel.autoSyncInterval == .manual ? Color.secondary.opacity(0.5) : Color.green.opacity(0.85)))
                                .frame(width: 6, height: 6)
                            Text(
                                !viewModel.idleConnectedAccountIds.isEmpty
                                    ? L("IDLE 实时推送 · \(MailDateFormatter.relativeSyncTime(latestSyncDate))", en: "IDLE Push · \(MailDateFormatter.relativeSyncTime(latestSyncDate))", ja: "IDLE 受信中 · \(MailDateFormatter.relativeSyncTime(latestSyncDate))")
                                    : "\(MailDateFormatter.relativeSyncTime(latestSyncDate)) · \(viewModel.autoSyncInterval.localizedShortLabel)"
                            )
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }
                .menuStyle(.borderlessButton)
                .fixedSize(horizontal: false, vertical: true)
                .help(L("点击调整自动收信频率或立即同步"))

                Spacer(minLength: 4)

                if viewModel.hasDemoAccounts {
                    Button {
                        Task { await viewModel.clearDemoWorkspace() }
                    } label: {
                        Text(L("退出演示"))
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.orange)
                    }
                    .buttonStyle(.plain)
                    .help(L("清除全部演示账号与邮件"))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
        }
        .background(
            ZStack {
                viewModel.visualVibe.sidebarFill(for: colorScheme)
                if viewModel.visualVibe == .aurora {
                    LinearGradient(
                        colors: [
                            viewModel.visualVibe.accentTint(for: colorScheme).opacity(colorScheme == .dark ? 0.16 : 0.08),
                            Color.clear
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
            }
        )
        .alert(
            emptyTargetFolder == nil
                ? L("确定清空全部废纸篓吗？")
                : L("确定清空「\(emptyTargetFolder!.displayName)」吗？", en: "Empty \"\(emptyTargetFolder!.displayName)\"?", ja: "「\(emptyTargetFolder!.displayName)」を空にしますか？"),
            isPresented: $showingEmptyTrashAlert
        ) {
            Button(L("永久清空"), role: .destructive) {
                let target = emptyTargetFolder
                emptyTargetFolder = nil
                Task { await viewModel.emptyTrash(folder: target) }
            }
            Button(L("取消"), role: .cancel) {
                emptyTargetFolder = nil
            }
        } message: {
            Text(L("清空后将同时从本地和邮箱服务器永久删除这些邮件，无法撤销。"))
        }
        .alert(L("新建自定义文件夹"), isPresented: Binding(
            get: { newFolderTargetAccount != nil },
            set: { if !$0 { newFolderTargetAccount = nil } }
        )) {
            TextField(L("文件夹名称（例如：重要合同）"), text: $newFolderNameInput)
            Button(L("创建")) {
                if let acc = newFolderTargetAccount {
                    let name = newFolderNameInput
                    newFolderTargetAccount = nil
                    Task { await viewModel.createCustomFolder(name: name, forAccount: acc) }
                }
            }
            Button(L("取消"), role: .cancel) {
                newFolderTargetAccount = nil
            }
        } message: {
            if let acc = newFolderTargetAccount {
                let accLabel = viewModel.disambiguatedLabel(for: acc)
                Text(L("将在「\(accLabel)」邮箱服务器中创建新文件夹。", en: "A new folder will be created on \"\(accLabel)\".", ja: "「\(accLabel)」のサーバーに新規フォルダを作成します。"))
            }
        }
        .alert(L("重命名自定义文件夹"), isPresented: Binding(
            get: { renameFolderTarget != nil },
            set: { if !$0 { renameFolderTarget = nil } }
        )) {
            TextField(L("新文件夹名称"), text: $renameFolderNameInput)
            Button(L("确定重命名")) {
                if let target = renameFolderTarget {
                    let newName = renameFolderNameInput
                    renameFolderTarget = nil
                    Task { await viewModel.renameCustomFolder(target.folder, to: newName, account: target.account) }
                }
            }
            Button(L("取消"), role: .cancel) {
                renameFolderTarget = nil
            }
        } message: {
            if let target = renameFolderTarget {
                Text(L("将「\(target.folder.displayName)」同步重命名至邮箱服务器，文件夹内所有邮件与备注均会保留。", en: "Rename \"\(target.folder.displayName)\" on the server while keeping all messages and notes.", ja: "「\(target.folder.displayName)」をサーバー上で名前変更します。メールとメモはすべて保持されます。"))
            }
        }
    }

    private func select(_ newSel: SidebarSelection) {
        viewModel.selection = newSel
        viewModel.isSelectionMode = false
        viewModel.checkedMessageIds.removeAll()
        if !viewModel.isUnifiedView {
            viewModel.accountFilterId = nil
        }
        Task {
            await viewModel.reloadMessages()
            if case .folder(let folderId) = newSel, viewModel.messages.isEmpty {
                await viewModel.syncFolderOnDemand(folderId)
            }
        }
    }
}

// MARK: - Custom Sidebar Smart Row

private struct SidebarNavRow: View {
    let title: String
    let icon: String
    let selectedIcon: String
    let tint: Color
    let badge: Int
    let emphasizeBadge: Bool
    let isSelected: Bool
    var onDropMessages: ((String) -> Bool)? = nil
    let action: () -> Void

    @State private var isHovered = false
    @State private var isDropTargeted = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: isSelected ? selectedIcon : icon)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(isDropTargeted ? Color.accentColor : (isSelected ? tint : tint.opacity(0.85)))
                    .frame(width: 18)

                Text(title)
                    .font(.system(size: 13, weight: (isSelected || isDropTargeted) ? .semibold : .regular))
                    .foregroundStyle(Color.primary.opacity((isSelected || isDropTargeted) ? 1.0 : 0.86))
                    .lineLimit(1)

                Spacer()

                if badge > 0 {
                    Text("\(badge)")
                        .font(.system(size: 11, weight: emphasizeBadge ? .semibold : .medium, design: .rounded).monospacedDigit())
                        .foregroundStyle(emphasizeBadge ? Color.accentColor : Color.secondary)
                        .padding(.horizontal, emphasizeBadge ? 6 : 2)
                        .padding(.vertical, emphasizeBadge ? 1.5 : 0)
                        .background(
                            emphasizeBadge ? Color.accentColor.opacity(0.12) : Color.clear,
                            in: Capsule()
                        )
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6.5)
            .background(
                RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                    .fill(
                        isDropTargeted
                            ? Color.accentColor.opacity(0.16)
                            : (isSelected ? UniTheme.selectedFill : (isHovered ? UniTheme.hoverFill : Color.clear))
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                    .strokeBorder(isDropTargeted ? Color.accentColor.opacity(0.65) : Color.clear, lineWidth: 1.5)
            )
            .contentShape(RoundedRectangle(cornerRadius: 7.5, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in isHovered = hovering }
        .dropDestination(for: String.self) { items, _ in
            guard let onDropMessages,
                  let payload = items.first(where: { $0.hasPrefix(MailViewModel.dragPayloadPrefix) }) else {
                return false
            }
            return onDropMessages(payload)
        } isTargeted: { targeted in
            if onDropMessages != nil {
                isDropTargeted = targeted
            }
        }
    }
}

// MARK: - Custom Expandable Account Item (Zero Arrow Collision!)

private struct CustomAccountSidebarItem: View {
    let account: MailAccount
    let disambiguatedName: String
    let folders: [MailFolder]
    let selection: SidebarSelection
    let isSyncing: Bool
    let isExpanded: Bool
    let onToggleExpand: () -> Void
    let onSelectAccount: () -> Void
    let onSelectFolder: (String) -> Void
    let onSync: () -> Void
    let onMarkAllRead: () -> Void
    let onCreateFolder: () -> Void
    let onEmptyFolder: (MailFolder) -> Void
    let onRenameFolder: (MailFolder) -> Void
    let onDeleteFolder: (MailFolder) -> Void
    let onDropToFolder: (String, MailFolder) -> Bool
    let onEdit: () -> Void
    let onDelete: () -> Void

    @State private var isHovered = false
    @State private var showingErrorPopover = false

    private var isAccountSelected: Bool {
        selection == .account(account.id)
    }

    private var inboxUnread: Int {
        folders.first(where: { $0.role == .inbox })?.unreadCount ?? 0
    }

    private var preset: ProviderPreset {
        ProviderCatalog.preset(forId: account.providerId)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                // Dedicated Non-Overlapping Expand/Collapse Chevron Button
                Button(action: onToggleExpand) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .frame(width: 16, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(isExpanded ? L("收起文件夹") : L("展开文件夹"))

                // Account Identity Area
                HStack(spacing: 8) {
                    ProviderMonogram(
                        shortText: preset.shortBadge,
                        color: account.color.swiftUIColor,
                        size: 22
                    )

                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 4) {
                            Text(disambiguatedName)
                                .font(.system(size: 12.5, weight: isAccountSelected ? .semibold : .medium))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            if account.isDemo {
                                Text(L("演示"))
                                    .font(.system(size: 9, weight: .medium))
                                    .foregroundStyle(.orange)
                            }
                        }
                        Text(account.emailAddress)
                            .font(.system(size: 10.5))
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    if isSyncing {
                        ProgressView()
                            .controlSize(.mini)
                    } else if let err = account.lastError, !err.isEmpty {
                        Button {
                            showingErrorPopover = true
                        } label: {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                        .buttonStyle(.plain)
                        .help(L("点击查看同步错误并重试"))
                        .popover(isPresented: $showingErrorPopover, arrowEdge: .trailing) {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(spacing: 6) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .foregroundStyle(.orange)
                                    Text(L("「\(disambiguatedName)」同步异常", en: "\"\(disambiguatedName)\" Sync Error", ja: "「\(disambiguatedName)」同期エラー"))
                                        .font(.system(size: 12.5, weight: .semibold))
                                }
                                Text(err)
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(maxWidth: 280, alignment: .leading)
                                HStack(spacing: 8) {
                                    Button(L("编辑 / 重新授权")) {
                                        showingErrorPopover = false
                                        onEdit()
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                    Spacer()
                                    Button(L("立即重试")) {
                                        showingErrorPopover = false
                                        onSync()
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .controlSize(.small)
                                }
                            }
                            .padding(14)
                        }
                    } else if inboxUnread > 0 {
                        Text("\(inboxUnread)")
                            .font(.system(size: 11, weight: .medium, design: .rounded).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture(perform: onSelectAccount)
            }
            .padding(.leading, 4)
            .padding(.trailing, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                    .fill(isAccountSelected ? UniTheme.selectedFill : (isHovered ? UniTheme.hoverFill : Color.clear))
            )
            .onHover { hovering in isHovered = hovering }
            .contextMenu {
                Button(L("立即同步此邮箱"), action: onSync)
                Button(L("将该邮箱全部标为已读"), action: onMarkAllRead)
                Button(L("新建文件夹…"), action: onCreateFolder)
                Divider()
                Button(L("编辑服务器与颜色设置…"), action: onEdit)
                Divider()
                Button(L("移除账号"), role: .destructive, action: onDelete)
            }

            // Cleanly Indented Child Folders
            if isExpanded {
                VStack(alignment: .leading, spacing: 1) {
                    ForEach(folders) { folder in
                        SidebarFolderRow(
                            folder: folder,
                            isSelected: selection == .folder(folder.id),
                            onEmpty: (folder.role == .trash || folder.role == .junk) ? { onEmptyFolder(folder) } : nil,
                            onRename: folder.role == .custom ? { onRenameFolder(folder) } : nil,
                            onDelete: folder.role == .custom ? { onDeleteFolder(folder) } : nil,
                            onDropMessages: { payload in onDropToFolder(payload, folder) }
                        ) {
                            onSelectFolder(folder.id)
                        }
                    }
                }
                .padding(.leading, 24)
                .transition(.opacity)
            }
        }
    }
}

private struct SidebarFolderRow: View {
    let folder: MailFolder
    let isSelected: Bool
    var onEmpty: (() -> Void)? = nil
    var onRename: (() -> Void)? = nil
    var onDelete: (() -> Void)? = nil
    var onDropMessages: ((String) -> Bool)? = nil
    let action: () -> Void
    @State private var isHovered = false
    @State private var isDropTargeted = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: folder.role.sfSymbol)
                    .font(.system(size: 11))
                    .foregroundStyle((isSelected || isDropTargeted) ? Color.accentColor : .secondary)
                    .frame(width: 15)
                Text(folder.displayName)
                    .font(.system(size: 12, weight: (isSelected || isDropTargeted) ? .semibold : .regular))
                    .foregroundStyle((isSelected || isDropTargeted) ? .primary : .secondary)
                    .lineLimit(1)
                Spacer()
                if folder.unreadCount > 0 {
                    Text("\(folder.unreadCount)")
                        .font(.system(size: 10.5, weight: .medium, design: .rounded).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                    .fill(
                        isDropTargeted
                            ? Color.accentColor.opacity(0.16)
                            : (isSelected ? UniTheme.selectedFill : (isHovered ? UniTheme.hoverFill : Color.clear))
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                    .strokeBorder(isDropTargeted ? Color.accentColor.opacity(0.65) : Color.clear, lineWidth: 1.5)
            )
            .contentShape(RoundedRectangle(cornerRadius: 6.5, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in isHovered = hovering }
        .dropDestination(for: String.self) { items, _ in
            guard let onDropMessages,
                  let payload = items.first(where: { $0.hasPrefix(MailViewModel.dragPayloadPrefix) }) else {
                return false
            }
            return onDropMessages(payload)
        } isTargeted: { targeted in
            if onDropMessages != nil {
                isDropTargeted = targeted
            }
        }
        .contextMenu {
            if let onEmpty {
                Button(L("清空「\(folder.displayName)」…", en: "Empty \"\(folder.displayName)\"…", ja: "「\(folder.displayName)」を空にする…"), role: .destructive, action: onEmpty)
            }
            if let onRename {
                Button(L("重命名文件夹…"), action: onRename)
            }
            if let onDelete {
                Button(L("删除自定义文件夹"), role: .destructive, action: onDelete)
            }
        }
    }
}
