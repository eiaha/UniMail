import SwiftUI
import AppKit
import UniMailCore

// MARK: - Message List (Column 2 — Integrated Search + Batch Actions + Zero Jitter)

struct MessageListView: View {
    @Bindable var viewModel: MailViewModel
    @Environment(\.colorScheme) private var colorScheme
    @Namespace private var filterUnderlineNS
    @FocusState private var isSearchFocused: Bool
    @State private var showingEmptyTrashConfirm: Bool = false
    @State private var showingSaveSearchAlert: Bool = false
    @State private var saveSearchNameInput: String = ""
    @State private var showingDisplayOptions: Bool = false

    private var activeTrashOrJunkFolder: MailFolder? {
        if case .folder(let fid) = viewModel.selection,
           let f = viewModel.folder(for: fid),
           (f.role == .trash || f.role == .junk) {
            return f
        }
        return nil
    }

    private var isViewingTrashOrJunk: Bool {
        viewModel.selection == .unifiedTrash || activeTrashOrJunkFolder != nil
    }

    private var isUnreadEmptyCelebration: Bool {
        viewModel.messages.isEmpty
            && viewModel.searchQuery.isEmpty
            && (viewModel.quickFilter == .unread || viewModel.selection == .unread)
    }

    private var allVisibleSelected: Bool {
        !viewModel.visibleMessages.isEmpty && viewModel.checkedMessageIds.count == viewModel.visibleMessages.count
    }

    var body: some View {
        let _ = L10n.shared.resolved
        VStack(spacing: 0) {
            // Compact, Crisp List Header (Search + Bulk Actions in 1 clean row!)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    // Integrated Search Pill
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.tertiary)
                        TextField(L("搜索邮件… (⌘F)", en: "Search mail… (⌘F)", ja: "メールを検索… (⌘F)"), text: $viewModel.searchQuery)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12.5))
                            .focused($isSearchFocused)
                            .help(L("支持多关键词搜索，以及 from:发件人、subject:主题、has:attachment、is:unread", en: "Supports keywords and operators: from:, subject:, has:attachment, is:unread", ja: "キーワードや from: / subject: / has:attachment / is:unread に対応"))
                        if !viewModel.searchQuery.isEmpty {
                            Button {
                                saveSearchNameInput = viewModel.searchQuery
                                showingSaveSearchAlert = true
                            } label: {
                                Image(systemName: "bookmark.badge.plus")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(Color.accentColor)
                            }
                            .buttonStyle(.plain)
                            .help(L("将当前搜索条件保存为侧边栏「智能筛选」", en: "Save search as a sidebar Smart Filter", ja: "この検索条件をスマートフィルタとして保存"))

                            Button {
                                viewModel.searchQuery = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.tertiary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(UniTheme.subtleFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(isSearchFocused ? Color.accentColor.opacity(0.5) : UniTheme.hairline, lineWidth: 1)
                    )

                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            viewModel.toggleSelectionMode()
                        }
                    } label: {
                        Image(systemName: viewModel.isSelectionMode ? "checkmark.circle.fill" : "checklist")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(viewModel.isSelectionMode ? .white : .secondary)
                            .frame(width: 26, height: 26)
                            .background(
                                viewModel.isSelectionMode ? Color.accentColor : UniTheme.subtleFill,
                                in: RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                            )
                    }
                    .buttonStyle(SpringPressButtonStyle(scale: 0.92))
                    .help(viewModel.isSelectionMode ? L("退出批量多选模式", en: "Exit multi-select", ja: "複数選択を終了") : L("批量多选管理邮件", en: "Multi-select messages", ja: "複数選択モード"))

                    Button {
                        showingDisplayOptions.toggle()
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(showingDisplayOptions ? .white : .secondary)
                            .frame(width: 26, height: 26)
                            .background(
                                showingDisplayOptions ? Color.accentColor : UniTheme.subtleFill,
                                in: RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                            )
                    }
                    .buttonStyle(SpringPressButtonStyle(scale: 0.92))
                    .help(L("列表展示与排序选项", en: "List display & sort options", ja: "一覧の表示・並び替え設定"))
                    .popover(isPresented: $showingDisplayOptions, arrowEdge: .bottom) {
                        MessageListDisplayOptionsPopover(viewModel: viewModel)
                    }
                }

                // Whisper-quiet Search Operator Helper Chips (only when search field is actively focused & empty)
                if isSearchFocused && viewModel.searchQuery.isEmpty {
                    HStack(spacing: 6) {
                        ForEach([(L("未读", en: "Unread", ja: "未読"), "is:unread "), (L("含附件", en: "Attachment", ja: "添付あり"), "has:attachment "), (L("星标", en: "Starred", ja: "スター"), "is:starred ")], id: \.1) { label, token in
                            Button {
                                viewModel.searchQuery = token
                            } label: {
                                Text(label)
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(UniTheme.subtleFill, in: Capsule())
                                    .overlay(Capsule().strokeBorder(UniTheme.hairline, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                        Spacer()
                        Text("from: / subject:")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.quaternary)
                    }
                    .transition(.opacity)
                }

                // Clean Underline Filter Tabs + Count
                HStack(spacing: 14) {
                    ForEach(MessageQuickFilter.allCases) { filter in
                        let isSelected = (viewModel.quickFilter == filter)
                        Button {
                            withAnimation(.spring(response: 0.24, dampingFraction: 0.84)) {
                                viewModel.quickFilter = filter
                            }
                            Task { await viewModel.reloadMessages() }
                        } label: {
                            VStack(spacing: 4) {
                                Text(filter.localizedTitle)
                                    .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                                    .foregroundStyle(isSelected ? .primary : .secondary)

                                ZStack {
                                    Rectangle()
                                        .fill(Color.clear)
                                        .frame(height: 2)
                                    if isSelected {
                                        Capsule()
                                            .fill(viewModel.activeAuraColor)
                                            .frame(height: 2)
                                            .matchedGeometryEffect(id: "FilterUnderline", in: filterUnderlineNS)
                                    }
                                }
                            }
                            .fixedSize(horizontal: true, vertical: false)
                        }
                        .buttonStyle(.plain)
                    }

                    Spacer()

                    if viewModel.visibleMessages.contains(where: { !$0.isRead }) {
                        Button {
                            Task { await viewModel.markAllVisibleUnreadAsRead() }
                        } label: {
                            Image(systemName: "envelope.open")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(Color.secondary.opacity(0.8))
                                .padding(.horizontal, 4)
                                .padding(.vertical, 2)
                        }
                        .buttonStyle(.plain)
                        .help(L("当前列表全部标为已读", en: "Mark all visible as read", ja: "表示中をすべて既読にする"))
                    }

                    Menu {
                        ForEach(MessageSortOrder.allCases) { order in
                            Button {
                                withAnimation(.easeInOut(duration: 0.14)) {
                                    viewModel.sortOrder = order
                                }
                            } label: {
                                if viewModel.sortOrder == order {
                                    Label(order.localizedTitle, systemImage: "checkmark")
                                } else {
                                    Label(order.localizedTitle, systemImage: order.sfSymbol)
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "arrow.up.arrow.down")
                                .font(.system(size: 9.5, weight: .semibold))
                            if viewModel.sortOrder != .newest {
                                Text(viewModel.sortOrder.localizedTitle)
                                    .font(.system(size: 10, weight: .medium))
                            }
                        }
                        .foregroundStyle(viewModel.sortOrder == .newest ? Color.secondary.opacity(0.75) : Color.accentColor)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(
                            viewModel.sortOrder == .newest ? Color.clear : Color.accentColor.opacity(0.11),
                            in: Capsule()
                        )
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help(L("排序方式：\(viewModel.sortOrder.localizedTitle)", en: "Sort: \(viewModel.sortOrder.localizedTitle)", ja: "並び順：\(viewModel.sortOrder.localizedTitle)"))

                    Text("\(viewModel.visibleMessages.count)")
                        .font(.system(size: 11, design: .rounded).monospacedDigit())
                        .foregroundStyle(.tertiary)
                }

                // Return-to-Attachment-Center Context Bar (#04)
                if viewModel.attachmentReturnContext != nil {
                    HStack(spacing: 6) {
                        Image(systemName: "paperclip")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.teal)
                        Text(L("来自附件中心 · 搜索含附件邮件", en: "From Attachments · Searching mail with attachments", ja: "添付センターから検索中"))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Spacer()
                        Button {
                            viewModel.returnToAttachmentsFromSearch()
                        } label: {
                            Text(L("返回附件中心", en: "Back to Attachments", ja: "添付へ戻る"))
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(.teal)
                        }
                        .buttonStyle(.plain)
                        Button {
                            viewModel.attachmentReturnContext = nil
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(L("关闭返回提示"))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color.teal.opacity(0.09), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .transition(.opacity)
                }

                // Active Search / Filter Match Indicator with 1-Click Reset
                if !viewModel.searchQuery.isEmpty || viewModel.quickFilter != .all || viewModel.accountFilterId != nil {
                    HStack(spacing: 6) {
                        Image(systemName: "line.3.horizontal.decrease.circle")
                            .font(.system(size: 10.5))
                            .foregroundStyle(Color.accentColor)
                        Text(L("已筛选出 \(viewModel.visibleMessages.count) 封匹配邮件", en: "\(viewModel.visibleMessages.count) matching messages", ja: "\(viewModel.visibleMessages.count) 件が一致"))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button {
                            withAnimation(.easeInOut(duration: 0.16)) {
                                viewModel.searchQuery = ""
                                viewModel.quickFilter = .all
                                viewModel.accountFilterId = nil
                            }
                            Task { await viewModel.reloadMessages() }
                        } label: {
                            Text(L("重置筛选", en: "Reset", ja: "リセット"))
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(Color.accentColor)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .transition(.opacity)
                }

                // Multi-Account Quick Filter Pills inside Unified view (minimal whisper-quiet strip)
                if viewModel.isUnifiedView && viewModel.accounts.count > 1 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 4) {
                            AccountFilterPill(
                                label: L("全部"),
                                color: .accentColor,
                                isSelected: viewModel.accountFilterId == nil
                            ) {
                                viewModel.accountFilterId = nil
                                Task { await viewModel.reloadMessages() }
                            }

                            ForEach(viewModel.accounts) { acc in
                                AccountFilterPill(
                                    label: viewModel.disambiguatedLabel(for: acc),
                                    color: acc.color.swiftUIColor,
                                    isSelected: viewModel.accountFilterId == acc.id
                                ) {
                                    viewModel.accountFilterId = (viewModel.accountFilterId == acc.id) ? nil : acc.id
                                    Task { await viewModel.reloadMessages() }
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)
            .padding(.bottom, 8)
            .background(viewModel.visualVibe.listFill(for: colorScheme))

            Divider()

            // One-click Empty Trash / Junk Banner
            if isViewingTrashOrJunk && !viewModel.messages.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "trash")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                    Text(L("废纸篓共 \(viewModel.messages.count) 封邮件", en: "\(viewModel.messages.count) messages in Trash", ja: "ゴミ箱に \(viewModel.messages.count) 件"))
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button(L("清空废纸篓", en: "Empty Trash", ja: "ゴミ箱を空にする"), role: .destructive) {
                        showingEmptyTrashConfirm = true
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color.red.opacity(0.06))

                Divider()
            }

            // Message List Body
            if isUnreadEmptyCelebration {
                InboxZeroCelebrationView(auraColor: viewModel.activeAuraColor) {
                    viewModel.quickFilter = .all
                    if viewModel.selection == .unread {
                        viewModel.selection = .unifiedInbox
                    }
                    Task { await viewModel.reloadMessages() }
                }
                .background(viewModel.visualVibe.listFill(for: colorScheme))
            } else if viewModel.messages.isEmpty {
                let isTodoView = (viewModel.selection == .todoReminders)
                let hasActiveSearchOrFilter = !viewModel.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    || viewModel.quickFilter != .all
                    || viewModel.accountFilterId != nil
                VStack(spacing: 12) {
                    Image(systemName: isTodoView ? (hasActiveSearchOrFilter ? "magnifyingglass" : "bell.badge") : (viewModel.searchQuery.isEmpty ? "tray" : "magnifyingglass"))
                        .font(.system(size: 30, weight: .light))
                        .foregroundStyle(isTodoView && !hasActiveSearchOrFilter ? Color.orange.opacity(0.75) : Color.secondary.opacity(0.55))

                    if isTodoView && hasActiveSearchOrFilter {
                        Text(L("待办中没有符合当前搜索的邮件", en: "No To-Do items match your current filter", ja: "現在の検索条件に一致する ToDo はありません"))
                            .font(.system(size: 14, weight: .semibold, design: viewModel.visualVibe.listFontDesign))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                        Text(
                            viewModel.todoReminderCount > 0
                                ? L("你共有 \(viewModel.todoReminderCount) 条待办提醒，只是不匹配当前搜索或筛选条件。", en: "You have \(viewModel.todoReminderCount) reminders, none matching the active search.", ja: "\(viewModel.todoReminderCount) 件の ToDo がありますが、現在の検索条件に一致しません。")
                                : L("当前搜索或筛选条件下没有待办提醒。", en: "No reminders match the active search or filter.", ja: "現在の条件に一致する ToDo がありません。")
                        )
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 18)
                        Button(L("查看全部待办", en: "View All To-Dos", ja: "すべての ToDo を表示")) {
                            viewModel.searchQuery = ""
                            viewModel.quickFilter = .all
                            viewModel.accountFilterId = nil
                            Task { await viewModel.reloadMessages() }
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .padding(.top, 4)
                    } else if isTodoView {
                        Text(L("暂无待办提醒", en: "No To-Do Reminders", ja: "ToDo リマインダーはありません"))
                            .font(.system(size: 14, weight: .semibold, design: viewModel.visualVibe.listFontDesign))
                            .foregroundStyle(.secondary)
                        Text(L("在任意邮件上右键选择「稍后提醒」或添加颜色标签，即可加入这里统一跟进。", en: "Right-click any email to Snooze or add a color label to track it here.", ja: "メールを右クリックしてスヌーズやカラーラベルを付けるとここに表示されます。"))
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 20)
                    } else {
                        Text(viewModel.searchQuery.isEmpty ? L("暂无邮件", en: "No Messages", ja: "メールがありません") : L("没有找到匹配邮件", en: "No Matching Messages", ja: "一致するメールがありません"))
                            .font(.system(size: 14, weight: .semibold, design: viewModel.visualVibe.listFontDesign))
                            .foregroundStyle(.secondary)
                        Text(viewModel.searchQuery.isEmpty ? L("按 ⌘R 同步全部邮箱，或切换顶部筛选条件", en: "Press ⌘R to sync all accounts or switch filters", ja: "⌘R で全アカウントを同期するか、フィルタを変更してください") : L("尝试更换关键词或清除顶部账号筛选", en: "Try another keyword or clear active filters", ja: "別のキーワードを試すかフィルタをクリアしてください"))
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                        if !viewModel.searchQuery.isEmpty {
                            Button(L("清除搜索条件", en: "Clear Search", ja: "検索をクリア")) {
                                viewModel.searchQuery = ""
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .padding(.top, 4)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(viewModel.visualVibe.listFill(for: colorScheme))
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                            if viewModel.groupListByDate {
                                ForEach(viewModel.groupedMessages, id: \.title) { section in
                                    Section {
                                        ForEach(Array(section.items.enumerated()), id: \.element.id) { index, msg in
                                            makeMessageRow(msg: msg, index: index, sectionItems: section.items)
                                        }
                                    } header: {
                                        HStack {
                                            Text(viewModel.localizedSectionTitle(for: section.title, count: section.items.count))
                                                .font(.system(size: 10.5, weight: .semibold, design: viewModel.visualVibe.listFontDesign))
                                                .foregroundStyle(.tertiary)
                                            Spacer()
                                        }
                                        .padding(.horizontal, 14)
                                        .padding(.top, 8)
                                        .padding(.bottom, 3)
                                        .background(viewModel.visualVibe.listFill(for: colorScheme).opacity(0.96))
                                    }
                                }
                            } else {
                                ForEach(Array(viewModel.visibleMessages.enumerated()), id: \.element.id) { index, msg in
                                    makeMessageRow(msg: msg, index: index, sectionItems: viewModel.visibleMessages)
                                }
                            }
                            if viewModel.activeFolderForPagination != nil && viewModel.searchQuery.isEmpty && viewModel.quickFilter == .all {
                                Button {
                                    Task { await viewModel.loadOlderMessagesInCurrentFolder() }
                                } label: {
                                    HStack(spacing: 6) {
                                        if viewModel.isLoadingOlderMessages {
                                            ProgressView().controlSize(.small)
                                            Text(L("正在从服务器拉取更早邮件…", en: "Loading older messages…", ja: "過去のメールを読み込み中…"))
                                        } else {
                                            Image(systemName: "clock.arrow.circlepath")
                                            Text(L("加载更早的历史邮件", en: "Load Older Messages", ja: "さらに古いメールを読み込む"))
                                        }
                                    }
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 9)
                                    .background(UniTheme.subtleFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                }
                                .buttonStyle(.plain)
                                .disabled(viewModel.isLoadingOlderMessages)
                                .padding(.horizontal, 8)
                                .padding(.top, 10)
                            }
                        }
                        .padding(.horizontal, 6)
                        .padding(.bottom, 12)
                    }
                    .background(viewModel.visualVibe.listFill(for: colorScheme))
                    .onChange(of: viewModel.keyboardScrollTrigger) { _, _ in
                        if let currentId = viewModel.selectedMessageId {
                            withAnimation(.easeOut(duration: 0.18)) {
                                proxy.scrollTo(currentId)
                            }
                        }
                    }
                }
            }

            // Docked Multi-Select Batch Action Bar
            if viewModel.isSelectionMode {
                Divider()
                VStack(spacing: 8) {
                    HStack {
                        Button {
                            if allVisibleSelected {
                                viewModel.clearCheckedMessages()
                            } else {
                                viewModel.selectAllVisibleMessages()
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: allVisibleSelected ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(allVisibleSelected ? Color.accentColor : .secondary)
                                Text(allVisibleSelected ? L("取消全选", en: "Deselect All", ja: "選択解除") : L("全选当前 (\(viewModel.visibleMessages.count))", en: "Select All (\(viewModel.visibleMessages.count))", ja: "すべて選択 (\(viewModel.visibleMessages.count))"))
                                    .font(.system(size: 11.5, weight: .medium))
                            }
                        }
                        .buttonStyle(.plain)

                        Spacer()

                        Text(L("已选 \(viewModel.checkedMessageIds.count) 封", en: "\(viewModel.checkedMessageIds.count) selected", ja: "\(viewModel.checkedMessageIds.count) 件選択"))
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(viewModel.checkedMessageIds.isEmpty ? Color.secondary : Color.accentColor)
                    }

                    HStack(spacing: 6) {
                        BatchActionButton(title: L("已读", en: "Read", ja: "既読"), icon: "envelope.open", tint: .accentColor) {
                            Task { await viewModel.batchMarkChecked(isRead: true) }
                        }
                        .disabled(viewModel.checkedMessageIds.isEmpty)

                        BatchActionButton(title: L("未读", en: "Unread", ja: "未読"), icon: "envelope.badge", tint: .secondary) {
                            Task { await viewModel.batchMarkChecked(isRead: false) }
                        }
                        .disabled(viewModel.checkedMessageIds.isEmpty)

                        BatchActionButton(title: L("归档", en: "Archive", ja: "アーカイブ"), icon: "archivebox", tint: .teal) {
                            Task { await viewModel.batchArchiveChecked() }
                        }
                        .disabled(viewModel.checkedMessageIds.isEmpty)

                        BatchActionButton(title: L("星标", en: "Star", ja: "スター"), icon: "star.fill", tint: .orange) {
                            Task { await viewModel.batchStarChecked(isStarred: true) }
                        }
                        .disabled(viewModel.checkedMessageIds.isEmpty)

                        Menu {
                            ForEach(MailLabelColor.allCases) { label in
                                Button {
                                    Task { await viewModel.batchSetLabelChecked(label) }
                                } label: {
                                    Label(label.localizedName, systemImage: "tag.fill")
                                }
                            }
                            Divider()
                            Button(L("清除颜色标签", en: "Clear Label", ja: "ラベルを解除")) {
                                Task { await viewModel.batchSetLabelChecked(nil) }
                            }
                        } label: {
                            VStack(spacing: 3) {
                                Image(systemName: "tag.fill")
                                    .font(.system(size: 12, weight: .medium))
                                Text(L("标签", en: "Label", ja: "ラベル"))
                                    .font(.system(size: 10.5, weight: .medium))
                            }
                            .foregroundStyle(viewModel.checkedMessageIds.isEmpty ? Color.secondary.opacity(0.4) : Color.purple)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(viewModel.checkedMessageIds.isEmpty ? UniTheme.subtleFill : Color.purple.opacity(0.10))
                            )
                        }
                        .menuStyle(.borderlessButton)
                        .menuIndicator(.hidden)
                        .disabled(viewModel.checkedMessageIds.isEmpty)

                        BatchActionButton(title: L("导出", en: "Export", ja: "書出"), icon: "square.and.arrow.down", tint: .blue) {
                            viewModel.batchExportCheckedToEML()
                        }
                        .disabled(viewModel.checkedMessageIds.isEmpty)

                        BatchActionButton(title: L("删除"), icon: "trash", tint: .red) {
                            Task { await viewModel.batchDeleteChecked() }
                        }
                        .disabled(viewModel.checkedMessageIds.isEmpty)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(.regularMaterial)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.16), value: viewModel.isSelectionMode)
        .onChange(of: viewModel.focusSearchTrigger) { _, _ in
            isSearchFocused = true
        }
        .alert(L("确定永久清空废纸篓吗？", en: "Permanently empty Trash?", ja: "ゴミ箱を完全に空にしますか？"), isPresented: $showingEmptyTrashConfirm) {
            Button(L("永久清空", en: "Empty Permanently", ja: "完全に削除"), role: .destructive) {
                Task { await viewModel.emptyTrash(folder: activeTrashOrJunkFolder) }
            }
            Button(L("取消"), role: .cancel) {}
        } message: {
            Text(L("将同时清除本地和邮箱服务器上的废纸篓邮件，无法撤销。", en: "Messages will be permanently deleted both locally and on the mail server. This cannot be undone.", ja: "ローカルおよびサーバー上のゴミ箱のメールが完全に削除されます。元に戻せません。"))
        }
        .alert(L("保存为侧边栏智能筛选", en: "Save as Smart Filter", ja: "スマートフィルタとして保存"), isPresented: $showingSaveSearchAlert) {
            TextField(L("筛选名称（例如：电子发票）", en: "Filter name (e.g. Invoices)", ja: "フィルタ名（例：請求書）"), text: $saveSearchNameInput)
            Button(L("保存")) {
                let name = saveSearchNameInput
                Task { await viewModel.saveCurrentSearch(named: name) }
            }
            Button(L("取消"), role: .cancel) {}
        } message: {
            Text(L("搜索条件「\(viewModel.searchQuery)」将常驻左侧边栏，随时一键筛选。", en: "Search query “\(viewModel.searchQuery)” will be pinned in the sidebar for one-click access.", ja: "検索条件「\(viewModel.searchQuery)」をサイドバーに常駐させます。"))
        }
    }

    @ViewBuilder
    private func makeMessageRow(msg: MailMessage, index: Int, sectionItems: [MailMessage]) -> some View {
        let acc = viewModel.account(for: msg.accountId)
        let isSelected = (viewModel.selectedMessageId == msg.id)
        let isChecked = viewModel.checkedMessageIds.contains(msg.id)
        let bulkSelectedCount = (viewModel.isSelectionMode && isChecked && viewModel.checkedMessageIds.count > 1)
            ? viewModel.checkedMessageIds.count
            : 0
        let nextSelected = (index + 1 < sectionItems.count)
            && (viewModel.selectedMessageId == sectionItems[index + 1].id)
        let moveFolders = (viewModel.foldersByAccount[msg.accountId] ?? []).filter { $0.id != msg.folderId }

        VStack(spacing: 0) {
            MessageCardRow(
                message: msg,
                account: acc,
                accountBadgeLabel: acc.map { viewModel.disambiguatedLabel(for: $0) },
                primarySmartHighlight: viewModel.showListSmartHighlights ? viewModel.primaryHighlightsByMessageId[msg.id] : nil,
                searchQuery: viewModel.searchQuery,
                threadCount: viewModel.threadCountByMessageId[msg.id] ?? 1,
                isSelected: isSelected,
                isSelectionMode: viewModel.isSelectionMode,
                isChecked: isChecked,
                bulkSelectedCount: bulkSelectedCount,
                showAccountOrigin: viewModel.isUnifiedView && viewModel.showListAccountBadge,
                density: viewModel.listDensity,
                previewLines: viewModel.listPreviewLines,
                showAvatar: viewModel.showListAvatars,
                subjectFirst: viewModel.listSubjectFirst,
                vibe: viewModel.visualVibe,
                onSelect: { modifiers in
                    viewModel.handleMessageClick(msg, modifiers: modifiers)
                },
                onOpenInNewWindow: {
                    viewModel.openMessageInStandaloneWindow(msg)
                },
                onOpenCorrespondence: {
                    viewModel.openCorrespondence(for: msg)
                },
                onToggleCheck: {
                    let mods = NSApp.currentEvent?.modifierFlags ?? []
                    if mods.contains(.shift) {
                        viewModel.handleMessageClick(msg, modifiers: mods)
                    } else {
                        viewModel.toggleChecked(messageId: msg.id)
                    }
                },
                onToggleRead: {
                    if bulkSelectedCount > 1 {
                        Task { await viewModel.batchMarkChecked(isRead: !msg.isRead) }
                    } else {
                        Task { await viewModel.toggleRead(msg) }
                    }
                },
                onToggleStar: {
                    if bulkSelectedCount > 1 {
                        Task { await viewModel.batchStarChecked(isStarred: !msg.isStarred) }
                    } else {
                        Task { await viewModel.toggleStarred(msg) }
                    }
                },
                onSetLabel: { label in Task { await viewModel.setLabel(label, for: msg) } },
                onSnooze: { until in Task { await viewModel.snoozeMessage(msg, until: until) } },
                onArchive: {
                    if bulkSelectedCount > 1 {
                        Task { await viewModel.batchArchiveChecked() }
                    } else {
                        Task { await viewModel.archiveMessage(msg) }
                    }
                },
                moveTargetFolders: moveFolders,
                onMoveToFolder: { dest in Task { await viewModel.moveMessage(msg, to: dest) } },
                onDelete: {
                    if bulkSelectedCount > 1 {
                        Task { await viewModel.batchDeleteChecked() }
                    } else {
                        Task { await viewModel.deleteMessage(msg) }
                    }
                },
                onReply: { viewModel.openReply(to: msg, replyAll: false) },
                onForward: { viewModel.openForward(of: msg) },
                onForwardAsAttachment: { viewModel.openForwardAsAttachment(of: msg) },
                onFilterSender: { viewModel.filterBySender(msg.from.address) },
                onCopySender: { viewModel.copyToClipboard(msg.from.address, label: "发件人邮箱") },
                onExportEML: { viewModel.exportMessageToEML(msg) },
                onBlockSender: { Task { await viewModel.blockSender(msg, entireDomain: false) } },
                onBlockDomain: { Task { await viewModel.blockSender(msg, entireDomain: true) } },
                onResumeDraft: msg.folderRole == .drafts ? { viewModel.openDraft(msg) } : nil,
                onEnterBatchMode: {
                    viewModel.isSelectionMode = true
                    viewModel.checkedMessageIds.insert(msg.id)
                },
                onQuickCopy: { val, label in viewModel.copyToClipboard(val, label: label) },
                dragPayload: MailViewModel.encodeDragPayload(
                    ids: (viewModel.isSelectionMode && isChecked && viewModel.checkedMessageIds.count > 1)
                        ? Array(viewModel.checkedMessageIds)
                        : [msg.id]
                ),
                dragBadgeCount: (viewModel.isSelectionMode && isChecked && viewModel.checkedMessageIds.count > 1)
                    ? viewModel.checkedMessageIds.count
                    : 1
            )
            .id(msg.id)

            if index < sectionItems.count - 1 {
                Rectangle()
                    .fill(UniTheme.hairline.opacity(0.7))
                    .frame(height: 0.5)
                    .opacity((isSelected || nextSelected) ? 0 : 1)
                    .padding(.leading, viewModel.showListAvatars ? 54 : 34)
                    .padding(.trailing, 12)
            }
        }
    }
}

private struct BatchActionButton: View {
    let title: String
    let icon: String
    let tint: Color
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .medium))
                Text(title)
                    .font(.system(size: 10.5, weight: .medium))
            }
            .foregroundStyle(isEnabled ? tint : .secondary.opacity(0.4))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isEnabled ? tint.opacity(0.10) : UniTheme.subtleFill)
            )
        }
        .buttonStyle(SpringPressButtonStyle(scale: 0.95))
    }
}

private struct AccountFilterPill: View {
    let label: String
    let color: Color
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4.5) {
                Circle()
                    .fill(color.opacity(isSelected ? 1 : 0.72))
                    .frame(width: 5.5, height: 5.5)
                Text(label)
                    .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? .primary : .secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(
                isSelected ? color.opacity(0.13) : Color.clear,
                in: Capsule()
            )
        }
        .buttonStyle(SpringPressButtonStyle(scale: 0.94))
    }
}

private struct MessageCardRow: View {
    let message: MailMessage
    let account: MailAccount?
    let accountBadgeLabel: String?
    let primarySmartHighlight: SmartHighlight?
    let searchQuery: String
    let threadCount: Int
    let isSelected: Bool
    let isSelectionMode: Bool
    let isChecked: Bool
    let bulkSelectedCount: Int
    let showAccountOrigin: Bool
    let density: ListDensity
    let previewLines: Int
    let showAvatar: Bool
    let subjectFirst: Bool
    let vibe: VisualVibe
    let onSelect: (NSEvent.ModifierFlags) -> Void
    let onOpenInNewWindow: () -> Void
    let onOpenCorrespondence: () -> Void
    let onToggleCheck: () -> Void
    let onToggleRead: () -> Void
    let onToggleStar: () -> Void
    let onSetLabel: (MailLabelColor?) -> Void
    let onSnooze: (Date?) -> Void
    let onArchive: () -> Void
    let moveTargetFolders: [MailFolder]
    let onMoveToFolder: (MailFolder) -> Void
    let onDelete: () -> Void
    let onReply: () -> Void
    let onForward: () -> Void
    let onForwardAsAttachment: () -> Void
    let onFilterSender: () -> Void
    let onCopySender: () -> Void
    let onExportEML: () -> Void
    let onBlockSender: () -> Void
    let onBlockDomain: () -> Void
    let onResumeDraft: (() -> Void)?
    let onEnterBatchMode: () -> Void
    let onQuickCopy: (String, String) -> Void
    let dragPayload: String
    let dragBadgeCount: Int

    @State private var isHovered = false
    @State private var lastTapTime: Date = .distantPast

    private var accountColor: Color {
        (account?.color ?? .blue).swiftUIColor
    }

    private var displayAccountBadge: String? {
        if let accountBadgeLabel, !accountBadgeLabel.isEmpty {
            return accountBadgeLabel
        }
        guard let account else { return nil }
        return ProviderCatalog.preset(forId: account.providerId).shortBadge
    }

    private var cleanedSnippet: String {
        MIMEParser.makeSnippet(from: message.snippet)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            if isSelectionMode {
                Button(action: onToggleCheck) {
                    Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 16))
                        .foregroundStyle(isChecked ? Color.accentColor : .secondary.opacity(0.65))
                        .frame(width: 22, height: 34)
                }
                .buttonStyle(.plain)
            } else if showAvatar {
                HStack(spacing: 5) {
                    Button(action: onToggleRead) {
                        Circle()
                            .fill(message.isRead ? Color.clear : accountColor)
                            .frame(width: 6.5, height: 6.5)
                            .frame(width: 10, height: 18)
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 7)

                    SenderAvatarView(
                        address: message.from,
                        accountColor: accountColor,
                        size: 32,
                        showAccountDot: showAccountOrigin,
                        emphasize: !message.isRead
                    )
                    .padding(.top, 1)
                }
            } else {
                // Foxmail-style 2-button left gutter: whisper-quiet at rest, crisp controls on hover
                VStack(spacing: density == .comfortable ? 4 : 2) {
                    Button(action: onToggleRead) {
                        ZStack {
                            if !message.isRead {
                                Circle()
                                    .fill(accountColor)
                                    .frame(width: 7.5, height: 7.5)
                            } else if isHovered {
                                Circle()
                                    .strokeBorder(Color.secondary.opacity(0.5), lineWidth: 1.2)
                                    .frame(width: 7.5, height: 7.5)
                            }
                        }
                        .frame(width: 18, height: 17)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(SpringPressButtonStyle(scale: 0.84))
                    .help(message.isRead ? L("标记为未读 (U)", en: "Mark as Unread (U)", ja: "未読にする (U)") : L("标记为已读 (U)", en: "Mark as Read (U)", ja: "既読にする (U)"))

                    Button(action: onToggleStar) {
                        Group {
                            if message.isStarred {
                                Image(systemName: "star.fill")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(Color.orange)
                            } else if isHovered {
                                Image(systemName: "star")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(Color.secondary.opacity(0.55))
                            } else {
                                Color.clear
                            }
                        }
                        .frame(width: 18, height: 17)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(SpringPressButtonStyle(scale: 0.84))
                    .help(message.isStarred ? L("取消星标 (S)", en: "Remove Star (S)", ja: "スターを解除 (S)") : L("添加星标 (S)", en: "Add Star (S)", ja: "スターを付ける (S)"))
                }
                .frame(width: 18)
                .padding(.top, 1)
            }

            VStack(alignment: .leading, spacing: density == .comfortable ? 3 : 2) {
                let primaryLineText = subjectFirst ? message.subject : message.from.displayLabel
                let secondaryLineText = subjectFirst ? message.from.displayLabel : message.subject

                // Line 1: Primary identity + quiet metadata / inline hover actions
                HStack(alignment: .center, spacing: 5) {
                    Text(searchQuery.isEmpty ? AttributedString(primaryLineText) : highlightedSearchText(primaryLineText, query: searchQuery))
                        .font(.system(size: 13, weight: message.isRead ? .medium : .semibold, design: vibe.listFontDesign))
                        .foregroundStyle(message.isRead ? Color.primary.opacity(0.86) : Color.primary)
                        .lineLimit(1)

                    if threadCount > 1 {
                        Text("\(threadCount)")
                            .font(.system(size: 9.5, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 4.5)
                            .padding(.vertical, 0.5)
                            .background(UniTheme.subtleFill, in: Capsule())
                    }

                    Spacer(minLength: 4)

                    HStack(spacing: 4.5) {
                        if let label = message.colorLabel {
                            Circle()
                                .fill(label.swiftUIColor)
                                .frame(width: 6, height: 6)
                                .help("标签：\(label.displayName)")
                        }
                        if message.snoozeUntil != nil {
                            Image(systemName: "bell.fill")
                                .font(.system(size: 9))
                                .foregroundStyle(.orange)
                                .help("已设待办提醒")
                        }
                        if let note = message.privateNote, !note.isEmpty {
                            Image(systemName: "note.text")
                                .font(.system(size: 9.5))
                                .foregroundStyle(.secondary)
                                .help("含私人备忘")
                        }
                        if message.hasAttachments {
                            Image(systemName: "paperclip")
                                .font(.system(size: 10))
                                .foregroundStyle(.tertiary)
                        }
                        if showAvatar && message.isStarred {
                            Image(systemName: "star.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(.orange)
                        }
                        Text(MailDateFormatter.shortRelative(message.date))
                            .font(.system(size: 10.5).monospacedDigit())
                            .foregroundStyle(message.isRead ? Color.secondary.opacity(0.68) : accountColor)
                    }
                    .opacity((isHovered && !isSelectionMode) ? 0 : 1)
                }
                .frame(height: 18)
                .overlay(alignment: .trailing) {
                    if isHovered && !isSelectionMode {
                        HStack(spacing: 2) {
                            if let onResumeDraft {
                                Button(action: onResumeDraft) {
                                    Text(L("编辑"))
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(Color.accentColor)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1.5)
                                }
                                .buttonStyle(.plain)
                                .help(L("继续编辑此草稿", en: "Resume editing draft", ja: "下書きを編集"))
                            }
                            if showAvatar {
                                AnimatedStarButton(isStarred: message.isStarred, size: 19, action: onToggleStar)
                            }
                            if message.folderRole != .archive && message.folderRole != .trash {
                                SubtleIconButton(
                                    systemName: "archivebox",
                                    size: 19,
                                    helpText: L("归档邮件 (E)", en: "Archive (E)", ja: "アーカイブ (E)"),
                                    action: onArchive
                                )
                            }
                            if showAvatar {
                                SubtleIconButton(
                                    systemName: message.isRead ? "envelope.badge" : "envelope.open",
                                    size: 19,
                                    helpText: message.isRead ? L("标为未读 (U)", en: "Mark Unread (U)", ja: "未読にする (U)") : L("标为已读 (U)", en: "Mark Read (U)", ja: "既読にする (U)"),
                                    action: onToggleRead
                                )
                            }
                            SubtleIconButton(
                                systemName: "trash",
                                size: 19,
                                helpText: L("删除邮件 (可 ⌘Z 撤销)", en: "Delete (⌘Z to undo)", ja: "削除 (⌘Z で取消)"),
                                action: onDelete
                            )
                        }
                    }
                }

                // Line 2: Secondary line + whisper-quiet unified account origin tag (#10 disambiguated)
                HStack(alignment: .center, spacing: 6) {
                    Text(searchQuery.isEmpty ? AttributedString(secondaryLineText) : highlightedSearchText(secondaryLineText, query: searchQuery))
                        .font(.system(size: 12, weight: message.isRead ? .regular : .medium, design: vibe.listFontDesign))
                        .foregroundStyle(Color.primary.opacity(message.isRead ? 0.68 : 0.92))
                        .lineLimit(1)

                    if showAccountOrigin, let badge = displayAccountBadge {
                        Spacer(minLength: 4)
                        HStack(spacing: 3.5) {
                            Circle()
                                .fill(accountColor.opacity(0.85))
                                .frame(width: 4.5, height: 4.5)
                            Text(badge)
                                .font(.system(size: 9.5, weight: .medium, design: vibe == .cyberMono ? .monospaced : .default))
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        .frame(maxWidth: 132, alignment: .trailing)
                    }
                }

                // Line 3: Calm preview snippet (cleaned on display so cached HTML/entity/URL noise vanishes immediately, #11)
                if previewLines > 0 && !cleanedSnippet.isEmpty {
                    Text(searchQuery.isEmpty ? AttributedString(cleanedSnippet) : highlightedSearchText(cleanedSnippet, query: searchQuery))
                        .font(.system(size: 11.5, design: vibe == .cyberMono ? .monospaced : .default))
                        .foregroundStyle(.secondary.opacity(0.68))
                        .lineLimit(previewLines)
                        .lineSpacing(1.5)
                }

                // Direct "查看本次往来" entry right next to search results (#09)
                if !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isSelectionMode {
                    HStack(spacing: 6) {
                        Button(action: onOpenCorrespondence) {
                            HStack(spacing: 4) {
                                Image(systemName: "bubble.left.and.bubble.right")
                                    .font(.system(size: 9.5, weight: .semibold))
                                Text(threadCount > 1
                                     ? L("查看本次往来 (\(threadCount))", en: "View Thread (\(threadCount))", ja: "このやり取りを見る (\(threadCount))")
                                     : L("查看本次往来", en: "View Correspondence", ja: "やり取りを見る"))
                                    .font(.system(size: 10.5, weight: .medium))
                            }
                            .foregroundStyle(Color.accentColor)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(Color.accentColor.opacity(0.10), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .help(L("直接展开该邮件所属的往来记录，并保留当前搜索命中标记", en: "Open the correspondence thread for this result while keeping search match highlights", ja: "検索一致を維持したままこのメールのやり取りを開きます"))
                        Spacer()
                    }
                    .padding(.top, 2)
                }

                // Optional Smart Highlight chip (off by default for clean list)
                if let highlight = primarySmartHighlight {
                    SmartHighlightPill(highlight: highlight, compact: true, onCopy: onQuickCopy)
                        .padding(.top, 2)
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, density == .comfortable ? 9 : 6)
        .background(
            RoundedRectangle(cornerRadius: min(vibe.cardCornerRadius, 9), style: .continuous)
                .fill(
                    (isChecked || (!isSelectionMode && isSelected))
                        ? accountColor.opacity(vibe == .swiss ? 0.11 : 0.14)
                        : (isHovered ? UniTheme.hoverFill.opacity(0.75) : Color.clear)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: min(vibe.cardCornerRadius, 9), style: .continuous)
                .strokeBorder(
                    (isChecked || (!isSelectionMode && isSelected))
                        ? accountColor.opacity(0.28)
                        : Color.clear,
                    lineWidth: 0.75
                )
        )
        .contentShape(RoundedRectangle(cornerRadius: min(vibe.cardCornerRadius, 9), style: .continuous))
        .draggable(dragPayload) {
            HStack(spacing: 6) {
                Image(systemName: dragBadgeCount > 1 ? "tray.full.fill" : "envelope.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.accentColor)
                Text(dragBadgeCount > 1 ? "移动 \(dragBadgeCount) 封邮件" : message.subject)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                    .frame(maxWidth: 220, alignment: .leading)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.accentColor.opacity(0.45), lineWidth: 1))
        }
        .onTapGesture {
            let modifiers = NSApp.currentEvent?.modifierFlags ?? []
            if modifiers.contains(.shift) || modifiers.contains(.command) {
                lastTapTime = .distantPast
                onSelect(modifiers)
                return
            }
            if isSelectionMode {
                onSelect(modifiers)
                return
            }
            let now = Date()
            let clickCount = NSApp.currentEvent?.clickCount ?? 1
            if clickCount >= 2 || now.timeIntervalSince(lastTapTime) < 0.35 {
                lastTapTime = .distantPast
                onOpenInNewWindow()
            } else {
                lastTapTime = now
                onSelect(modifiers)
            }
        }
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHovered = hovering
            }
        }
        .contextMenu {
            if let onResumeDraft {
                Button(L("继续编辑草稿", en: "Resume Draft", ja: "下書きを編集"), action: onResumeDraft)
                Divider()
            } else {
                Button(L("在独立窗口打开", en: "Open in New Window", ja: "別ウィンドウで開く"), action: onOpenInNewWindow)
                Divider()
            }
            Button(message.isRead ? L("标记为未读", en: "Mark as Unread", ja: "未読にする") : L("标记为已读", en: "Mark as Read", ja: "既読にする"), action: onToggleRead)
            Button(message.isStarred ? L("取消星标", en: "Remove Star", ja: "スターを解除") : L("添加星标", en: "Add Star", ja: "スターを付ける"), action: onToggleStar)
            Menu(L("标记颜色标签", en: "Color Label", ja: "カラーラベル")) {
                ForEach(MailLabelColor.allCases) { label in
                    Button {
                        onSetLabel(message.colorLabel == label ? nil : label)
                    } label: {
                        Label(
                            message.colorLabel == label ? "✓ \(label.localizedName)" : label.localizedName,
                            systemImage: "tag.fill"
                        )
                    }
                }
                if message.colorLabel != nil {
                    Divider()
                    Button(L("清除颜色标签", en: "Clear Label", ja: "ラベルを解除")) { onSetLabel(nil) }
                }
            }
            Menu(L("稍后提醒 (Snooze)", en: "Snooze", ja: "スヌーズ")) {
                ForEach(SnoozePreset.allCases) { preset in
                    Button(preset.localizedTitle) {
                        onSnooze(preset.targetDate())
                    }
                }
                if message.snoozeUntil != nil {
                    Divider()
                    Button(L("清除待办提醒", en: "Clear Reminder", ja: "リマインダーを解除")) { onSnooze(nil) }
                }
            }
            if message.folderRole != .archive && message.folderRole != .trash {
                Button(L("归档邮件", en: "Archive", ja: "アーカイブ"), action: onArchive)
            }
            if !moveTargetFolders.isEmpty {
                Menu(L("移动到文件夹", en: "Move to Folder", ja: "フォルダへ移動")) {
                    ForEach(moveTargetFolders) { folder in
                        Button {
                            onMoveToFolder(folder)
                        } label: {
                            Label(folder.displayName, systemImage: folder.role.sfSymbol)
                        }
                    }
                }
            }
            Button(L("批量选择此邮件", en: "Select for Batch Actions", ja: "複数選択に追加"), action: onEnterBatchMode)
            Divider()
            Button(L("回复"), action: onReply)
            Button(L("转发"), action: onForward)
            Button(L("作为 .eml 附件转发", en: "Forward as .eml Attachment", ja: ".eml 添付で転送"), action: onForwardAsAttachment)
            Divider()
            Button(L("查看本次往来", en: "View Correspondence", ja: "やり取りを見る"), action: onOpenCorrespondence)
            Button(L("筛选此发件人的全部邮件", en: "Filter by This Sender", ja: "この差出人で絞り込む"), action: onFilterSender)
            Button(L("复制发件人邮箱", en: "Copy Sender Address", ja: "差出人アドレスをコピー"), action: onCopySender)
            Button(L("导出为 .eml 文件", en: "Export as .eml", ja: ".eml として書き出す"), action: onExportEML)
            Divider()
            Menu(L("拉黑 / 拒收", en: "Block Sender", ja: "ブロック / 拒否")) {
                Button(L("拒收此发件人", en: "Block This Sender", ja: "この差出人を拒否"), role: .destructive, action: onBlockSender)
                Button(L("拒收整个发件域名", en: "Block Entire Domain", ja: "ドメイン全体を拒否"), role: .destructive, action: onBlockDomain)
            }
            Button(
                bulkSelectedCount > 1
                    ? L("删除已选 \(bulkSelectedCount) 封邮件", en: "Delete \(bulkSelectedCount) Selected", ja: "選択した \(bulkSelectedCount) 件を削除")
                    : L("删除邮件", en: "Delete Message", ja: "メールを削除"),
                role: .destructive,
                action: onDelete
            )
        }
    }
}

// MARK: - Message List Display Options Popover

private struct MessageListDisplayOptionsPopover: View {
    @Bindable var viewModel: MailViewModel

    var body: some View {
        let _ = L10n.shared.resolved
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(L("列表展示选项", en: "List Display Options", ja: "一覧の表示設定"), systemImage: "slider.horizontal.3")
                    .font(.system(size: 13, weight: .bold))
                Spacer()
                Button(L("恢复默认")) {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        viewModel.resetListDisplayOptions()
                    }
                }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color.accentColor)
            }

            Divider()

            // List Density
            VStack(alignment: .leading, spacing: 6) {
                Text(L("列表密度"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                Picker(L("列表密度"), selection: $viewModel.listDensity) {
                    ForEach(ListDensity.allCases) { d in
                        Text(d.localizedTitle).tag(d)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
            }

            // Preview Snippet Lines
            VStack(alignment: .leading, spacing: 6) {
                Text(L("正文摘要行数", en: "Preview Lines", ja: "本文プレビュー行数"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                Picker(L("正文摘要行数", en: "Preview Lines", ja: "本文プレビュー行数"), selection: $viewModel.listPreviewLines) {
                    Text(L("关", en: "Off", ja: "オフ")).tag(0)
                    Text(L("1 行", en: "1", ja: "1行")).tag(1)
                    Text(L("2 行", en: "2", ja: "2行")).tag(2)
                    Text(L("3 行", en: "3", ja: "3行")).tag(3)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
            }

            // Primary Headline Order
            VStack(alignment: .leading, spacing: 6) {
                Text(L("首行突出显示", en: "Primary Line", ja: "1 行目の表示"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                Picker(L("首行突出显示", en: "Primary Line", ja: "1 行目の表示"), selection: $viewModel.listSubjectFirst) {
                    Text(L("发件人优先", en: "Sender First", ja: "差出人優先")).tag(false)
                    Text(L("主题优先", en: "Subject First", ja: "件名優先")).tag(true)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
            }

            // Auto Mark Read Delay
            VStack(alignment: .leading, spacing: 6) {
                Text(L("选中自动标已读", en: "Auto Mark as Read", ja: "選択時に自動で既読"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                Picker(L("选中自动标已读", en: "Auto Mark as Read", ja: "選択時に自動で既読"), selection: $viewModel.autoMarkReadDelay) {
                    ForEach(AutoMarkReadDelay.allCases) { mode in
                        Text(mode.localizedShortLabel).tag(mode)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
            }

            Divider()

            // Toggle Switches
            VStack(alignment: .leading, spacing: 9) {
                optionRow(L("按日期分组（今天 / 昨天）", en: "Group by Date (Today / Yesterday)", ja: "日付でグループ化（今日 / 昨日）"), isOn: $viewModel.groupListByDate)
                optionRow(L("按同主题会话折叠", en: "Fold Conversation Threads", ja: "スレッドでまとめる"), isOn: $viewModel.groupByConversation)
                optionRow(L("显示发件人头像（关=双按钮左槽）", en: "Show Sender Avatars", ja: "差出人アバターを表示"), isOn: $viewModel.showListAvatars)
                optionRow(L("显示验证码 / 快递快捷胶囊", en: "Show Smart OTP / Tracking Pills", ja: "認証コード・追跡番号チップを表示"), isOn: $viewModel.showListSmartHighlights)
                optionRow(L("统一收件箱显示邮箱角标", en: "Show Account Badge in Unified View", ja: "統合受信箱でアカウント名を表示"), isOn: $viewModel.showListAccountBadge)
            }

            if viewModel.unreadInCurrentList > 0 {
                Divider()
                Button {
                    Task { await viewModel.markAllVisibleUnreadAsRead() }
                } label: {
                    Label(L("将当前 \(viewModel.unreadInCurrentList) 封未读全部标为已读", en: "Mark All \(viewModel.unreadInCurrentList) Unread as Read", ja: "未読 \(viewModel.unreadInCurrentList) 件をすべて既読にする"), systemImage: "envelope.open")
                        .font(.system(size: 12, weight: .medium))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding(16)
        .frame(width: 288)
    }

    private func optionRow(_ title: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 12))
                .foregroundStyle(.primary)
            Spacer(minLength: 6)
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
        }
    }
}
