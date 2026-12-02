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
                title: "写新邮件",
                subtitle: "打开多身份写信窗口",
                icon: "square.and.pencil",
                tint: .accentColor,
                shortcut: "⌘N"
            ) {
                viewModel.openCompose()
            },
            CommandPaletteItem(
                id: "sync",
                title: "同步全部邮箱",
                subtitle: "立即拉取所有已接入账号的最新邮件（当前：\(viewModel.autoSyncInterval.shortLabel)）",
                icon: "arrow.triangle.2.circlepath",
                tint: .blue,
                shortcut: "⌘R"
            ) {
                Task { await viewModel.syncAllAccounts() }
            },
            CommandPaletteItem(
                id: "autosync-cycle",
                title: "切换自动收信频率（当前：\(viewModel.autoSyncInterval.shortLabel)）",
                subtitle: "在 每1分钟 / 每3分钟 / 每5分钟 / 每15分钟 / 仅手动 间切换",
                icon: "clock.arrow.2.circlepath",
                tint: .teal,
                shortcut: nil
            ) {
                let all = AutoSyncInterval.allCases
                if let idx = all.firstIndex(of: viewModel.autoSyncInterval) {
                    viewModel.autoSyncInterval = all[(idx + 1) % all.count]
                    viewModel.showBanner("自动收信已切换为：\(viewModel.autoSyncInterval.displayName)", isError: false)
                }
            },
            CommandPaletteItem(
                id: "add-account",
                title: "添加新邮箱账号",
                subtitle: "支持 QQ、163、企业邮、iCloud、Gmail 与自定义 IMAP",
                icon: "plus.circle",
                tint: .green,
                shortcut: "⌘⇧A"
            ) {
                viewModel.requestAddAccountFlow()
            },
            CommandPaletteItem(
                id: "attachment-center",
                title: "打开附件中心",
                subtitle: "跨所有邮箱集中检索历史图片、PDF 文档与压缩包附件",
                icon: "paperclip.circle.fill",
                tint: .teal,
                shortcut: nil
            ) {
                viewModel.openTool(.attachments)
            },
            CommandPaletteItem(
                id: "mail-rules",
                title: "管理邮件自动规则",
                subtitle: "按发件人/主题/关键词自动标已读、星标、归档或移动文件夹",
                icon: "line.3.horizontal.decrease.circle.fill",
                tint: .indigo,
                shortcut: nil
            ) {
                viewModel.openTool(.rules)
            },
            CommandPaletteItem(
                id: "contacts-mgr",
                title: "打开通讯录与联系人分组",
                subtitle: "管理 VIP / 分组联系人、一键分别发送、导入导出 vCard/CSV",
                icon: "person.2.fill",
                tint: .green,
                shortcut: nil
            ) {
                viewModel.openTool(.contacts)
            },
            CommandPaletteItem(
                id: "scheduled-sends",
                title: "查看定时发送队列 (\(viewModel.scheduledSends.count))",
                subtitle: "管理已排期的定时邮件，支持立即发送或取消编辑",
                icon: "clock.badge.checkmark.fill",
                tint: .blue,
                shortcut: nil
            ) {
                viewModel.openTool(.scheduledSends)
            },
            CommandPaletteItem(
                id: "theme-gallery",
                title: "打开主题与外观画廊（8 套主题预览）",
                subtitle: "实时预览并切换极简瑞士、流光暗夜、暖纸手账、松烟墨韵、樱花奶霜等主题",
                icon: "paintpalette.fill",
                tint: .pink,
                shortcut: nil
            ) {
                viewModel.openTool(.themes)
            },
            CommandPaletteItem(
                id: "help-center",
                title: "打开 UniMail 使用帮助与快捷键指南",
                subtitle: "查看多邮箱配置教程、效率功能介绍与完整键盘快捷键",
                icon: "questionmark.circle.fill",
                tint: .blue,
                shortcut: "⌘?"
            ) {
                viewModel.openTool(.help)
            },
            CommandPaletteItem(
                id: "open-local-eml",
                title: "打开本地 .eml 邮件文件",
                subtitle: "直接阅读本地保存或归档的 RFC 5322 标准 .eml 邮件",
                icon: "doc.richtext",
                tint: .teal,
                shortcut: "⌘O"
            ) {
                viewModel.openLocalEMLFile()
            },
            CommandPaletteItem(
                id: "toggle-conversation-group",
                title: viewModel.groupByConversation ? "关闭会话折叠列表模式" : "开启会话折叠列表模式",
                subtitle: "将同主题往来邮件合并为单条会话行并显示往来条数徽章",
                icon: "bubble.left.and.bubble.right.fill",
                tint: .indigo,
                shortcut: nil
            ) {
                viewModel.groupByConversation.toggle()
            },
            CommandPaletteItem(
                id: "goto-todo-reminders",
                title: "查看待办提醒与颜色标签 (\(viewModel.todoReminderCount))",
                subtitle: "集中查看已设稍后提醒或彩色分类标签的邮件",
                icon: "bell.badge.fill",
                tint: .orange,
                shortcut: "⌘6"
            ) {
                viewModel.navigate(to: .todoReminders)
            },
            CommandPaletteItem(
                id: "privacy-lock-now",
                title: "立即隐私锁定 UniMail",
                subtitle: "隐藏全部邮件内容，需要 \(PrivacyLockService.biometryLabel) 或密码解锁",
                icon: "lock.shield.fill",
                tint: .red,
                shortcut: "⌘⌃L"
            ) {
                viewModel.lockAppNow()
            },
            CommandPaletteItem(
                id: "toggle-imap-idle",
                title: viewModel.enableIMAPIdlePush ? "关闭 IMAP IDLE 实时秒推" : "开启 IMAP IDLE 实时秒推",
                subtitle: "保持轻量长连接，新邮件 1~2 秒内即时推送到达",
                icon: "bolt.horizontal.circle.fill",
                tint: .green,
                shortcut: nil
            ) {
                viewModel.enableIMAPIdlePush.toggle()
            },
            CommandPaletteItem(
                id: "templates-mgr",
                title: "管理邮件发送模板",
                subtitle: "查看内置模板或创建自定义发送模板（支持变量自动填充）",
                icon: "doc.text.fill",
                tint: .orange,
                shortcut: nil
            ) {
                viewModel.openTool(.templates)
            },
            CommandPaletteItem(
                id: "storage-icloud",
                title: "自定义保存目录与 iCloud 云盘同步",
                subtitle: "修改邮件存储位置（支持迁移）或备份/恢复全部邮箱与数据至 iCloud",
                icon: "icloud.fill",
                tint: .blue,
                shortcut: nil
            ) {
                viewModel.openTool(.storage)
            },
            CommandPaletteItem(
                id: "mcp-setup",
                title: "MCP 服务与 AI Agent 接入配置",
                subtitle: "一键复制 unimail-mcp 配置并自检 14 个 AI 工具",
                icon: "cpu.fill",
                tint: .purple,
                shortcut: nil
            ) {
                viewModel.openTool(.mcp)
            },
            CommandPaletteItem(
                id: "mark-all-read",
                title: "将当前列表全部标为已读",
                subtitle: "一键清空当前视图中的所有未读标记",
                icon: "envelope.open.fill",
                tint: .green,
                shortcut: nil
            ) {
                Task { await viewModel.markAllVisibleUnreadAsRead() }
            },
            CommandPaletteItem(
                id: "batch-mode",
                title: viewModel.isSelectionMode ? "退出批量多选模式" : "开启批量多选管理",
                subtitle: "批量勾选邮件执行已读、未读、星标或删除",
                icon: "checklist",
                tint: .blue,
                shortcut: nil
            ) {
                viewModel.toggleSelectionMode()
            },
            CommandPaletteItem(
                id: "focus-search",
                title: "搜索邮件（支持 from: / subject: / has:attachment）",
                subtitle: "立即聚焦邮件列表搜索框并过滤邮件",
                icon: "magnifyingglass",
                tint: .blue,
                shortcut: "⌘F"
            ) {
                viewModel.triggerSearchFocus()
            },
            CommandPaletteItem(
                id: "archive-current",
                title: "归档当前邮件",
                subtitle: "将当前阅读邮件移至归档文件夹",
                icon: "archivebox",
                tint: .teal,
                shortcut: "⌘E"
            ) {
                if let msg = viewModel.selectedMessageDetail {
                    Task { await viewModel.archiveMessage(msg) }
                }
            },
            CommandPaletteItem(
                id: "zen-focus",
                title: viewModel.isZenFocusMode ? "退出沉浸专注阅读" : "进入沉浸专注阅读模式",
                subtitle: "隐藏侧边栏与列表，全心聚焦当前邮件与快速回复",
                icon: "arrow.up.left.and.arrow.down.right",
                tint: .indigo,
                shortcut: "⌘\\"
            ) {
                viewModel.isZenFocusMode.toggle()
            },
            CommandPaletteItem(
                id: "shortcut-guide",
                title: "查看键盘流快捷键指南",
                subtitle: "浏览全部导航、快速回复与撤销快捷键",
                icon: "keyboard",
                tint: .secondary,
                shortcut: "⌘⇧/"
            ) {
                viewModel.showingShortcutGuide = true
            },
            CommandPaletteItem(
                id: "density",
                title: viewModel.listDensity == .comfortable ? "切换为紧凑列表密度" : "切换为舒适列表密度",
                subtitle: "调整中间栏邮件列表的信息密度",
                icon: "list.bullet",
                tint: .secondary,
                shortcut: nil
            ) {
                viewModel.listDensity = (viewModel.listDensity == .comfortable) ? .compact : .comfortable
            },
            CommandPaletteItem(
                id: "theme-cycle",
                title: "切换明暗外观（当前：\(viewModel.appearance.rawValue)）",
                subtitle: "在跟随系统 / 浅色 / 深色模式之间循环切换",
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
                title: "前往：统一收件箱",
                subtitle: "查看全部邮箱收件箱聚合视图",
                icon: "tray.2",
                tint: .accentColor,
                shortcut: nil
            ) {
                viewModel.selection = .unifiedInbox
                viewModel.accountFilterId = nil
                Task { await viewModel.reloadMessages() }
            },
            CommandPaletteItem(
                id: "nav-unread",
                title: "前往：未读邮件",
                subtitle: "集中处理所有未读邮件",
                icon: "envelope.badge",
                tint: .blue,
                shortcut: nil
            ) {
                viewModel.selection = .unread
                Task { await viewModel.reloadMessages() }
            },
            CommandPaletteItem(
                id: "nav-starred",
                title: "前往：星标邮件",
                subtitle: "查看全部已标星的重要邮件",
                icon: "star",
                tint: .orange,
                shortcut: nil
            ) {
                viewModel.selection = .starred
                Task { await viewModel.reloadMessages() }
            }
        ]

        // Visual Vibe Presets
        for vibe in VisualVibe.allCases {
            items.append(CommandPaletteItem(
                id: "vibe-\(vibe.id)",
                title: "切换氛围：\(vibe.rawValue)",
                subtitle: vibe.subtitle + (viewModel.visualVibe == vibe ? "（当前使用中）" : ""),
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
                title: "切换账号：\(acc.displayName)",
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
                    subtitle: "邮件 · \(msg.from.displayLabel) · \(MailDateFormatter.shortRelative(msg.date))",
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
        ZStack {
            Color.black.opacity(0.24)
                .ignoresSafeArea()
                .onTapGesture { close() }

            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.secondary)

                    TextField("输入命令、邮件关键词或切换邮箱…（↑↓ 选择，↩ 执行）", text: $query)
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
                                Text("没有匹配的快捷指令或邮件")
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
