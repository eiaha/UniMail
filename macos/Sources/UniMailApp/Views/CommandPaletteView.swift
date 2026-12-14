import SwiftUI
import UniMailCore

// MARK: - Spotlight / Linear-style ⌘K Quick Command Palette

struct CommandPaletteItem: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let icon: String
    let tint: Color
    let shortcut: String?
    let action: () -> Void
}

struct CommandPaletteOverlay: View {
    @Bindable var viewModel: MailViewModel
    @State private var query: String = ""
    @State private var selectedIndex: Int = 0
    @FocusState private var isSearchFocused: Bool

    private var allItems: [CommandPaletteItem] {
        var items: [CommandPaletteItem] = [
            CommandPaletteItem(
                id: "compose",
                title: L("写新邮件", en: "Compose New Message", ja: "新規メールを作成"),
                subtitle: L("打开多身份写信窗口", en: "Open multi-account compose window", ja: "マルチアカウント作成ウィンドウを開く"),
                icon: "square.and.pencil",
                tint: .accentColor,
                shortcut: "⌘N"
            ) {
                viewModel.openCompose()
            },
            CommandPaletteItem(
                id: "sync",
                title: L("同步全部邮箱"),
                subtitle: L(
                    "立即拉取所有已接入账号的最新邮件（当前：\(viewModel.autoSyncInterval.localizedShortLabel)）",
                    en: "Fetch new mail across all accounts (Current: \(viewModel.autoSyncInterval.localizedShortLabel))",
                    ja: "全アカウントの新着メールを今すぐ取得（現在：\(viewModel.autoSyncInterval.localizedShortLabel)）"
                ),
                icon: "arrow.triangle.2.circlepath",
                tint: .blue,
                shortcut: "⌘R"
            ) {
                Task { await viewModel.syncAllAccounts() }
            },
            CommandPaletteItem(
                id: "autosync-cycle",
                title: L(
                    "切换自动收信频率（当前：\(viewModel.autoSyncInterval.localizedShortLabel)）",
                    en: "Cycle Auto-Sync Interval (Current: \(viewModel.autoSyncInterval.localizedShortLabel))",
                    ja: "自動同期頻度を切替（現在：\(viewModel.autoSyncInterval.localizedShortLabel)）"
                ),
                subtitle: L("在 1/3/5/15 分钟与仅手动间切换", en: "Switch between 1m / 3m / 5m / 15m / Manual", ja: "1分 / 3分 / 5分 / 15分 / 手動を切り替え"),
                icon: "clock.arrow.2.circlepath",
                tint: .teal,
                shortcut: nil
            ) {
                let all = AutoSyncInterval.allCases
                if let idx = all.firstIndex(of: viewModel.autoSyncInterval) {
                    viewModel.autoSyncInterval = all[(idx + 1) % all.count]
                    viewModel.showBanner(
                        L("自动收信已切换为：\(viewModel.autoSyncInterval.localizedDisplayName)", en: "Auto-sync: \(viewModel.autoSyncInterval.localizedDisplayName)", ja: "自動同期：\(viewModel.autoSyncInterval.localizedDisplayName)"),
                        isError: false
                    )
                }
            },
            CommandPaletteItem(
                id: "add-account",
                title: L("添加邮箱账号"),
                subtitle: L("支持 QQ、163、企业邮、iCloud、Gmail、Outlook 与自定义 IMAP", en: "Gmail, Outlook OAuth 2.0, iCloud, QQ, 163, and Custom IMAP", ja: "Gmail、Outlook OAuth 2.0、iCloud、各種 IMAP に対応"),
                icon: "plus.circle",
                tint: .green,
                shortcut: "⌘⇧A"
            ) {
                viewModel.requestAddAccountFlow()
            },
            CommandPaletteItem(
                id: "attachment-center",
                title: L("打开附件中心（已缓存）", en: "Open Attachment Center (Cached)", ja: "添付ファイルセンターを開く（キャッシュ済み）"),
                subtitle: L("跨所有邮箱集中检索本地已缓存的图片、PDF 文档与压缩包附件", en: "Browse locally cached images, documents, and archives across accounts", ja: "ローカルにキャッシュ済みの画像・書類・圧縮ファイルを一括検索"),
                icon: "paperclip.circle.fill",
                tint: .teal,
                shortcut: nil
            ) {
                viewModel.openTool(.attachments)
            },
            CommandPaletteItem(
                id: "mail-rules",
                title: L("管理邮件自动规则", en: "Manage Automatic Mail Rules", ja: "メール自動ルールを管理"),
                subtitle: L("按发件人/主题/关键词自动标已读、星标、归档或移动文件夹", en: "Auto-mark read, star, archive, or move incoming messages", ja: "条件に応じて自動既読・スター・アーカイブ・移動"),
                icon: "line.3.horizontal.decrease.circle.fill",
                tint: .indigo,
                shortcut: nil
            ) {
                viewModel.openTool(.rules)
            },
            CommandPaletteItem(
                id: "contacts-mgr",
                title: L("打开通讯录与联系人分组", en: "Open Contacts & Groups", ja: "連絡先とグループを開く"),
                subtitle: L("管理 VIP / 分组联系人、一键分别发送、导入导出 vCard/CSV", en: "Manage VIPs, groups, individual sends, and vCard/CSV", ja: "VIP・グループ管理、個別送信、vCard/CSV 入出力"),
                icon: "person.2.fill",
                tint: .green,
                shortcut: nil
            ) {
                viewModel.openTool(.contacts)
            },
            CommandPaletteItem(
                id: "scheduled-sends",
                title: L("查看定时发送队列 (\(viewModel.scheduledSends.count))", en: "Scheduled Sends (\(viewModel.scheduledSends.count))", ja: "予約送信キュー (\(viewModel.scheduledSends.count))"),
                subtitle: L("管理已排期的定时邮件，支持立即发送或取消编辑", en: "Manage scheduled emails — send now or cancel to edit", ja: "予約済みメールの管理・即時送信・編集キャンセル"),
                icon: "clock.badge.checkmark.fill",
                tint: .blue,
                shortcut: nil
            ) {
                viewModel.openTool(.scheduledSends)
            },
            CommandPaletteItem(
                id: "theme-gallery",
                title: L("打开主题与外观画廊（8 套主题预览）", en: "Open Theme & Appearance Gallery (8 Themes)", ja: "テーマ＆外観ギャラリーを開く（8種類）"),
                subtitle: L("实时预览并切换 8 套精致主题与语言设置", en: "Preview and switch 8 crafted themes & display settings", ja: "8種類のテーマと言語・表示設定をリアルタイム切替"),
                icon: "paintpalette.fill",
                tint: .pink,
                shortcut: nil
            ) {
                viewModel.openTool(.themes)
            },
            CommandPaletteItem(
                id: "help-center",
                title: L("UniMail 使用帮助与指南"),
                subtitle: L("查看多邮箱配置教程、效率功能介绍与完整键盘快捷键", en: "Setup guides, productivity tips, and full shortcuts", ja: "設定ガイド・機能紹介・ショートカット一覧"),
                icon: "questionmark.circle.fill",
                tint: .blue,
                shortcut: "⌘?"
            ) {
                viewModel.openTool(.help)
            },
            CommandPaletteItem(
                id: "open-local-eml",
                title: L("打开本地 .eml 邮件文件…"),
                subtitle: L("直接阅读本地保存或归档的 RFC 5322 标准 .eml 邮件", en: "Open and preview local RFC 5322 .eml files", ja: "ローカル保存された .eml ファイルを直接閲覧"),
                icon: "doc.richtext",
                tint: .teal,
                shortcut: "⌘O"
            ) {
                viewModel.openLocalEMLFile()
            },
            CommandPaletteItem(
                id: "toggle-conversation-group",
                title: viewModel.groupByConversation ? L("关闭会话折叠列表模式", en: "Disable Conversation Grouping", ja: "スレッド表示をオフにする") : L("开启会话折叠列表模式", en: "Enable Conversation Grouping", ja: "スレッド表示をオンにする"),
                subtitle: L("将同主题往来邮件合并为单条会话行并显示往来条数徽章", en: "Group messages sharing the same subject into a single thread row", ja: "同じ件名のメールを1行のスレッドにまとめます"),
                icon: "bubble.left.and.bubble.right.fill",
                tint: .indigo,
                shortcut: nil
            ) {
                viewModel.groupByConversation.toggle()
            },
            CommandPaletteItem(
                id: "goto-todo-reminders",
                title: L("查看待办提醒与颜色标签 (\(viewModel.todoReminderCount))", en: "Reminders & Labels (\(viewModel.todoReminderCount))", ja: "リマインダーとラベル (\(viewModel.todoReminderCount))"),
                subtitle: L("集中查看已设稍后提醒或彩色分类标签的邮件", en: "View snoozed emails, reminders, and color-labeled messages", ja: "スヌーズ・カラーラベル付きメールを一覧表示"),
                icon: "bell.badge.fill",
                tint: .orange,
                shortcut: "⌘6"
            ) {
                viewModel.navigate(to: .todoReminders)
            },
            CommandPaletteItem(
                id: "privacy-lock-now",
                title: L("立即隐私锁定"),
                subtitle: L("隐藏全部邮件内容，需要 \(PrivacyLockService.biometryLabel) 或密码解锁", en: "Hide all mail — requires \(PrivacyLockService.biometryLabel) or password", ja: "メールを非表示にし \(PrivacyLockService.biometryLabel) 等でロック"),
                icon: "lock.shield.fill",
                tint: .red,
                shortcut: "⌘⌃L"
            ) {
                viewModel.lockAppNow()
            },
            CommandPaletteItem(
                id: "toggle-imap-idle",
                title: viewModel.enableIMAPIdlePush ? L("关闭 IMAP IDLE 实时秒推", en: "Disable IMAP IDLE Push", ja: "IMAP IDLE リアルタイム通知をオフ") : L("开启 IMAP IDLE 实时秒推", en: "Enable IMAP IDLE Push", ja: "IMAP IDLE リアルタイム通知をオン"),
                subtitle: L("保持轻量长连接，新邮件 1~2 秒内即时推送到达", en: "Lightweight persistent connection for instant mail delivery", ja: "軽量な常時接続で新着メールを数秒以内に受信"),
                icon: "bolt.horizontal.circle.fill",
                tint: .green,
                shortcut: nil
            ) {
                viewModel.enableIMAPIdlePush.toggle()
            },
            CommandPaletteItem(
                id: "templates-mgr",
                title: L("管理邮件发送模板", en: "Manage Email Templates", ja: "メールテンプレートを管理"),
                subtitle: L("查看内置模板或创建自定义发送模板（支持变量自动填充）", en: "Create & edit reusable templates with dynamic placeholders", ja: "組み込み・カスタムテンプレートと動的変数を管理"),
                icon: "doc.text.fill",
                tint: .orange,
                shortcut: nil
            ) {
                viewModel.openTool(.templates)
            },
            CommandPaletteItem(
                id: "storage-icloud",
                title: L("存储与 iCloud 同步"),
                subtitle: L("修改邮件存储位置（支持迁移）或备份/恢复全部邮箱与数据至 iCloud", en: "Change storage folder or back up/restore via iCloud Drive", ja: "保存先の変更・移行、iCloud Drive バックアップと復元"),
                icon: "icloud.fill",
                tint: .blue,
                shortcut: nil
            ) {
                viewModel.openTool(.storage)
            },
            CommandPaletteItem(
                id: "mcp-setup",
                title: L("MCP · AI Agent 接入"),
                subtitle: L("一键复制 unimail-mcp 配置并自检 14 个 AI 工具", en: "Copy unimail-mcp JSON config & test 14 AI tools", ja: "unimail-mcp 設定コピーと14個の AI ツール診断"),
                icon: "cpu.fill",
                tint: .purple,
                shortcut: nil
            ) {
                viewModel.openTool(.mcp)
            },
            CommandPaletteItem(
                id: "mark-all-read",
                title: L("将当前列表全部标为已读", en: "Mark All Visible as Read", ja: "表示中のメールをすべて既読に"),
                subtitle: L("一键清空当前视图中的所有未读标记", en: "Clear unread status for every message in this view", ja: "現在のリストの未読マークを一括解除"),
                icon: "envelope.open.fill",
                tint: .green,
                shortcut: nil
            ) {
                Task { await viewModel.markAllVisibleUnreadAsRead() }
            },
            CommandPaletteItem(
                id: "batch-mode",
                title: viewModel.isSelectionMode ? L("退出批量多选模式") : L("批量多选管理邮件"),
                subtitle: L("批量勾选邮件执行已读、未读、星标或删除", en: "Select multiple messages to mark read, archive, or delete", ja: "複数のメールを選択して一括既読・アーカイブ・削除"),
                icon: "checklist",
                tint: .blue,
                shortcut: nil
            ) {
                viewModel.toggleSelectionMode()
            },
            CommandPaletteItem(
                id: "focus-search",
                title: L("搜索邮件"),
                subtitle: L("立即聚焦邮件列表搜索框并过滤邮件", en: "Focus search bar (supports from:, subject:, has:attachment)", ja: "検索ボックスにフォーカス（from:/has:attachment 対応）"),
                icon: "magnifyingglass",
                tint: .blue,
                shortcut: "/"
            ) {
                viewModel.triggerSearchFocus()
            },
            CommandPaletteItem(
                id: "archive-current",
                title: L("归档当前邮件"),
                subtitle: L("将当前阅读邮件移至归档文件夹", en: "Archive the currently selected message", ja: "選択中のメールをアーカイブフォルダに移動"),
                icon: "archivebox",
                tint: .teal,
                shortcut: "E"
            ) {
                if let msg = viewModel.selectedMessageDetail {
                    Task { await viewModel.archiveMessage(msg) }
                }
            },
            CommandPaletteItem(
                id: "zen-focus",
                title: viewModel.isZenFocusMode ? L("退出沉浸专注阅读") : L("进入沉浸专注阅读"),
                subtitle: L("隐藏侧边栏与列表，全心聚焦当前邮件与快速回复", en: "Hide sidebar and list for distraction-free reading", ja: "サイドバーとリストを隠して本文に集中"),
                icon: "arrow.up.left.and.arrow.down.right",
                tint: .indigo,
                shortcut: "⌘\\"
            ) {
                viewModel.isZenFocusMode.toggle()
            },
            CommandPaletteItem(
                id: "shortcut-guide",
                title: L("快捷键速查指南"),
                subtitle: L("浏览全部单键操作、导航、快速回复与撤销快捷键", en: "Browse single-key & modifier shortcuts", ja: "単キー操作・ナビゲーション・返信ショートカット一覧"),
                icon: "keyboard",
                tint: .secondary,
                shortcut: "?"
            ) {
                viewModel.showingShortcutGuide = true
            },
            CommandPaletteItem(
                id: "density",
                title: viewModel.listDensity == .comfortable ? L("切换为紧凑列表密度", en: "Switch to Compact Density", ja: "コンパクト表示に切替") : L("切换为舒适列表密度", en: "Switch to Comfortable Density", ja: "ゆったり表示に切替"),
                subtitle: L("调整中间栏邮件列表的信息密度", en: "Adjust message list row spacing", ja: "メールリストの行間密度を調整"),
                icon: "list.bullet",
                tint: .secondary,
                shortcut: nil
            ) {
                viewModel.listDensity = (viewModel.listDensity == .comfortable) ? .compact : .comfortable
            },
            CommandPaletteItem(
                id: "theme-cycle",
                title: L("切换明暗外观（当前：\(viewModel.appearance.localizedTitle)）", en: "Cycle Appearance (Current: \(viewModel.appearance.localizedTitle))", ja: "外観モードを切替（現在：\(viewModel.appearance.localizedTitle)）"),
                subtitle: L("在跟随系统 / 浅色 / 深色模式之间循环切换", en: "Switch between System / Light / Dark", ja: "システム / ライト / ダークを切り替え"),
                icon: "circle.lefthalf.filled",
                tint: .purple,
                shortcut: nil
            ) {
                let all = AppAppearance.allCases
                if let idx = all.firstIndex(of: viewModel.appearance) {
                    viewModel.appearance = all[(idx + 1) % all.count]
                }
            },
            CommandPaletteItem(
                id: "nav-inbox",
                title: L("前往：统一收件箱", en: "Go to Unified Inbox", ja: "移動：統合受信トレイ"),
                subtitle: L("查看全部邮箱收件箱聚合视图", en: "All incoming messages across accounts", ja: "全アカウントの受信メールを一括表示"),
                icon: "tray.2",
                tint: .accentColor,
                shortcut: "⌘1"
            ) {
                viewModel.selection = .unifiedInbox
                viewModel.accountFilterId = nil
                Task { await viewModel.reloadMessages() }
            },
            CommandPaletteItem(
                id: "nav-unread",
                title: L("前往：未读邮件", en: "Go to Unread", ja: "移動：未読メール"),
                subtitle: L("集中处理所有未读邮件", en: "Focus on all unread messages", ja: "未読メールをまとめて処理"),
                icon: "envelope.badge",
                tint: .blue,
                shortcut: "⌘2"
            ) {
                viewModel.selection = .unread
                Task { await viewModel.reloadMessages() }
            },
            CommandPaletteItem(
                id: "nav-starred",
                title: L("前往：星标邮件", en: "Go to Starred", ja: "移動：スター付き"),
                subtitle: L("查看全部已标星的重要邮件", en: "All starred important messages", ja: "スターを付けた重要メールを表示"),
                icon: "star",
                tint: .orange,
                shortcut: "⌘3"
            ) {
                viewModel.selection = .starred
                Task { await viewModel.reloadMessages() }
            }
        ]

        // Quick Language Switch Commands (searchable in ZH / EN / JA simultaneously!)
        for lang in AppLanguage.allCases {
            let activeMark = L10n.shared.preference == lang ? L("（当前使用中）", en: " (Active)", ja: "（使用中）") : ""
            items.append(CommandPaletteItem(
                id: "lang-\(lang.rawValue)",
                title: L("语言：\(lang.displayName)", en: "Language: \(lang.displayName)", ja: "言語：\(lang.displayName)"),
                subtitle: "\(lang.nativeMenuLabel)\(activeMark)",
                icon: "globe",
                tint: .blue,
                shortcut: nil
            ) {
                L10n.shared.preference = lang
                viewModel.showBanner(
                    L("已切换界面语言：\(lang.displayName)", en: "Language set to \(lang.displayName)", ja: "表示言語を変更しました：\(lang.displayName)"),
                    isError: false
                )
            })
        }

        // Visual Vibe Presets
        for vibe in VisualVibe.allCases {
            let activeTag = viewModel.visualVibe == vibe ? L("（当前使用中）", en: " (Active)", ja: "（使用中）") : ""
            items.append(CommandPaletteItem(
                id: "vibe-\(vibe.id)",
                title: L("切换氛围：\(vibe.localizedTitle)", en: "Theme: \(vibe.localizedTitle)", ja: "テーマ：\(vibe.localizedTitle)"),
                subtitle: vibe.localizedSubtitle + activeTag,
                icon: vibe.symbol,
                tint: viewModel.activeAuraColor,
                shortcut: nil
            ) {
                viewModel.visualVibe = vibe
            })
        }

        // Quick jump to each connected account
        for acc in viewModel.accounts {
            items.append(CommandPaletteItem(
                id: "acc-\(acc.id.uuidString)",
                title: L("切换账号：\(acc.displayName)", en: "Switch Account: \(acc.displayName)", ja: "アカウント切替：\(acc.displayName)"),
                subtitle: acc.emailAddress,
                icon: "tray.fill",
                tint: acc.color.swiftUIColor,
                shortcut: nil
            ) {
                viewModel.selection = .account(acc.id)
                viewModel.accountFilterId = nil
                Task { await viewModel.reloadMessages() }
            })
        }

        return items
    }

    private var filteredItems: [CommandPaletteItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return allItems }
        var matched = allItems.filter {
            $0.title.lowercased().contains(q) || $0.subtitle.lowercased().contains(q)
        }
        // Also surface direct email matches from currently loaded messages for instant jump
        if q.count >= 2 {
            let mailHits = viewModel.messages.filter {
                $0.subject.lowercased().contains(q)
                    || $0.from.displayLabel.lowercased().contains(q)
                    || $0.from.address.lowercased().contains(q)
                    || $0.snippet.lowercased().contains(q)
            }.prefix(5)

            for msg in mailHits {
                let accColor = (viewModel.account(for: msg.accountId)?.color ?? .blue).swiftUIColor
                matched.append(CommandPaletteItem(
                    id: "mail-\(msg.id)",
                    title: msg.subject,
                    subtitle: "\(L("邮件")) · \(msg.from.displayLabel) · \(MailDateFormatter.shortRelative(msg.date))",
                    icon: msg.isRead ? "envelope.open" : "envelope.badge.fill",
                    tint: accColor,
                    shortcut: nil
                ) {
                    Task { await viewModel.selectMessage(id: msg.id, autoMarkRead: true) }
                })
            }
        }
        return matched
    }

    var body: some View {
        let _ = L10n.shared.resolved
        ZStack {
            Color.black.opacity(0.24)
                .ignoresSafeArea()
                .onTapGesture { close() }

            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.secondary)

                    TextField(L("输入命令、邮件关键词或切换邮箱…（↑↓ 选择，↩ 执行）"), text: $query)
                        .textFieldStyle(.plain)
                        .font(.system(size: 14.5))
                        .focused($isSearchFocused)
                        .onSubmit {
                            if filteredItems.indices.contains(selectedIndex) {
                                execute(filteredItems[selectedIndex])
                            } else if let first = filteredItems.first {
                                execute(first)
                            }
                        }
                        .onChange(of: query) { _, _ in
                            selectedIndex = 0
                        }

                    Text("ESC")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(UniTheme.subtleFill, in: RoundedRectangle(cornerRadius: 4))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)

                Divider()

                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            if filteredItems.isEmpty {
                                Text(L("没有匹配的快捷指令或邮件"))
                                    .font(.callout)
                                    .foregroundStyle(.tertiary)
                                    .padding(.vertical, 28)
                            } else {
                                ForEach(Array(filteredItems.enumerated()), id: \.element.id) { idx, item in
                                    CommandPaletteRow(item: item, isHighlighted: idx == selectedIndex) {
                                        execute(item)
                                    }
                                    .id(item.id)
                                }
                            }
                        }
                        .padding(8)
                    }
                    .frame(maxHeight: 360)
                    .onChange(of: selectedIndex) { _, newIdx in
                        if filteredItems.indices.contains(newIdx) {
                            withAnimation(.easeOut(duration: 0.1)) {
                                proxy.scrollTo(filteredItems[newIdx].id, anchor: .center)
                            }
                        }
                    }
                }
            }
            .frame(width: 540)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(UniTheme.strongHairline, lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.25), radius: 30, y: 12)
            .padding(.bottom, 80)
        }
        .onAppear {
            selectedIndex = 0
            isSearchFocused = true
        }
        .onKeyPress(.downArrow) {
            guard !filteredItems.isEmpty else { return .ignored }
            selectedIndex = (selectedIndex + 1) % filteredItems.count
            return .handled
        }
        .onKeyPress(.upArrow) {
            guard !filteredItems.isEmpty else { return .ignored }
            selectedIndex = (selectedIndex - 1 + filteredItems.count) % filteredItems.count
            return .handled
        }
        .onExitCommand {
            close()
        }
    }

    private func execute(_ item: CommandPaletteItem) {
        close()
        item.action()
    }

    private func close() {
        viewModel.showingCommandPalette = false
    }
}

private struct CommandPaletteRow: View {
    let item: CommandPaletteItem
    let isHighlighted: Bool
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 11) {
                Image(systemName: item.icon)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(item.tint)
                    .frame(width: 24, height: 24)
                    .background(item.tint.opacity(0.11), in: RoundedRectangle(cornerRadius: 6, style: .continuous))

                VStack(alignment: .leading, spacing: 1.5) {
                    Text(item.title)
                        .font(.system(size: 13, weight: isHighlighted ? .semibold : .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(item.subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                if let shortcut = item.shortcut {
                    Text(shortcut)
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(UniTheme.subtleFill, in: RoundedRectangle(cornerRadius: 5))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill((isHighlighted || isHovered) ? UniTheme.selectedFill : Color.clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovered = hovering
        }
    }
}
