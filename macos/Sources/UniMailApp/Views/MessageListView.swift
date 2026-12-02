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
        VStack(spacing: 0) {
            // Compact, Crisp List Header (Search + Bulk Actions in 1 clean row!)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    // Integrated Search Pill
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.tertiary)
                        TextField("搜索邮件… (⌘F)", text: $viewModel.searchQuery)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12.5))
                            .focused($isSearchFocused)
                            .help("支持多关键词搜索，以及 from:发件人、subject:主题、has:attachment、is:unread")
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
                            .help("将当前搜索条件保存为侧边栏「智能筛选」")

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
                    .help(viewModel.isSelectionMode ? "退出批量多选模式" : "批量多选管理邮件")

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
                    .help("列表展示与排序选项")
                    .popover(isPresented: $showingDisplayOptions, arrowEdge: .bottom) {
                        MessageListDisplayOptionsPopover(viewModel: viewModel)
                    }
                }

                // Whisper-quiet Search Operator Helper Chips (only when search field is actively focused & empty)
                if isSearchFocused && viewModel.searchQuery.isEmpty {
                    HStack(spacing: 6) {
                        ForEach([("未读", "is:unread "), ("含附件", "has:attachment "), ("星标", "is:starred ")], id: \.0) { label, token in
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
                                Text(filter.rawValue)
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

                    Menu {
                        ForEach(MessageSortOrder.allCases) { order in
                            Button {
                                withAnimation(.easeInOut(duration: 0.14)) {
                                    viewModel.sortOrder = order
                                }
                            } label: {
                                if viewModel.sortOrder == order {
                                    Label(order.rawValue, systemImage: "checkmark")
                                } else {
                                    Label(order.rawValue, systemImage: order.sfSymbol)
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "arrow.up.arrow.down")
                                .font(.system(size: 9.5, weight: .semibold))
                            if viewModel.sortOrder != .newest {
                                Text(viewModel.sortOrder.rawValue)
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
                    .help("排序方式：\(viewModel.sortOrder.rawValue)")

                    Text("\(viewModel.visibleMessages.count)")
                        .font(.system(size: 11, design: .rounded).monospacedDigit())
                        .foregroundStyle(.tertiary)
                }

                // Multi-Account Quick Filter Pills inside Unified view (minimal whisper-quiet strip)
                if viewModel.isUnifiedView && viewModel.accounts.count > 1 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 4) {
                            AccountFilterPill(
                                label: "全部",
                                color: .accentColor,
                                isSelected: viewModel.accountFilterId == nil
                            ) {
                                viewModel.accountFilterId = nil
                                Task { await viewModel.reloadMessages() }
                            }

                            ForEach(viewModel.accounts) { acc in
                                AccountFilterPill(
                                    label: acc.displayName,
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
                    Text("废纸篓共 \(viewModel.messages.count) 封邮件")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("清空废纸篓", role: .destructive) {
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
                VStack(spacing: 12) {
                    Image(systemName: viewModel.searchQuery.isEmpty ? "tray" : "magnifyingglass")
                        .font(.system(size: 30, weight: .light))
                        .foregroundStyle(.tertiary)
                    Text(viewModel.searchQuery.isEmpty ? "暂无邮件" : "没有找到匹配邮件")
                        .font(.system(size: 14, weight: .semibold, design: viewModel.visualVibe.listFontDesign))
                        .foregroundStyle(.secondary)
                    Text(viewModel.searchQuery.isEmpty ? "按 ⌘R 同步全部邮箱，或切换顶部筛选条件" : "尝试更换关键词或清除顶部账号筛选")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                    if !viewModel.searchQuery.isEmpty {
                        Button("清除搜索条件") {
                            viewModel.searchQuery = ""
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .padding(.top, 4)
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
                                            Text(section.title)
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
                                            Text("正在从服务器拉取更早邮件…")
                                        } else {
                                            Image(systemName: "clock.arrow.circlepath")
                                            Text("加载更早的历史邮件")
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
                                Text(allVisibleSelected ? "取消全选" : "全选当前 (\(viewModel.visibleMessages.count))")
                                    .font(.system(size: 11.5, weight: .medium))
                            }
                        }
                        .buttonStyle(.plain)

                        Spacer()

                        Text("已选 \(viewModel.checkedMessageIds.count) 封")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(viewModel.checkedMessageIds.isEmpty ? Color.secondary : Color.accentColor)
                    }

                    HStack(spacing: 6) {
                        BatchActionButton(title: "已读", icon: "envelope.open", tint: .accentColor) {
                            Task { await viewModel.batchMarkChecked(isRead: true) }
                        }
                        .disabled(viewModel.checkedMessageIds.isEmpty)

                        BatchActionButton(title: "未读", icon: "envelope.badge", tint: .secondary) {
                            Task { await viewModel.batchMarkChecked(isRead: false) }
                        }
                        .disabled(viewModel.checkedMessageIds.isEmpty)

                        BatchActionButton(title: "归档", icon: "archivebox", tint: .teal) {
                            Task { await viewModel.batchArchiveChecked() }
                        }
                        .disabled(viewModel.checkedMessageIds.isEmpty)

                        BatchActionButton(title: "星标", icon: "star.fill", tint: .orange) {
                            Task { await viewModel.batchStarChecked(isStarred: true) }
                        }
                        .disabled(viewModel.checkedMessageIds.isEmpty)

                        Menu {
                            ForEach(MailLabelColor.allCases) { label in
                                Button {
                                    Task { await viewModel.batchSetLabelChecked(label) }
                                } label: {
                                    Label(label.displayName, systemImage: "tag.fill")
                                }
                            }
                            Divider()
                            Button("清除颜色标签") {
                                Task { await viewModel.batchSetLabelChecked(nil) }
                            }
                        } label: {
                            VStack(spacing: 3) {
                                Image(systemName: "tag.fill")
                                    .font(.system(size: 12, weight: .medium))
                                Text("标签")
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

                        BatchActionButton(title: "导出", icon: "square.and.arrow.down", tint: .blue) {
                            viewModel.batchExportCheckedToEML()
                        }
                        .disabled(viewModel.checkedMessageIds.isEmpty)

                        BatchActionButton(title: "删除", icon: "trash", tint: .red) {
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
        .alert("确定永久清空废纸篓吗？", isPresented: $showingEmptyTrashConfirm) {
            Button("永久清空", role: .destructive) {
                Task { await viewModel.emptyTrash(folder: activeTrashOrJunkFolder) }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("将同时清除本地和邮箱服务器上的废纸篓邮件，无法撤销。")
        }
        .alert("保存为侧边栏智能筛选", isPresented: $showingSaveSearchAlert) {
            TextField("筛选名称（例如：电子发票）", text: $saveSearchNameInput)
            Button("保存") {
                let name = saveSearchNameInput
                Task { await viewModel.saveCurrentSearch(named: name) }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("搜索条件「\(viewModel.searchQuery)」将常驻左侧边栏，随时一键筛选。")
        }
    }

    @ViewBuilder
    private func makeMessageRow(msg: MailMessage, index: Int, sectionItems: [MailMessage]) -> some View {
        let acc = viewModel.account(for: msg.accountId)
        let isSelected = (viewModel.selectedMessageId == msg.id)
        let isChecked = viewModel.checkedMessageIds.contains(msg.id)
        let nextSelected = (index + 1 < sectionItems.count)
            && (viewModel.selectedMessageId == sectionItems[index + 1].id)
        let moveFolders = (viewModel.foldersByAccount[msg.accountId] ?? []).filter { $0.id != msg.folderId }

        VStack(spacing: 0) {
            MessageCardRow(
                message: msg,
                account: acc,
                primarySmartHighlight: viewModel.showListSmartHighlights ? viewModel.primaryHighlightsByMessageId[msg.id] : nil,
                searchQuery: viewModel.searchQuery,
                threadCount: viewModel.threadCountByMessageId[msg.id] ?? 1,
                isSelected: isSelected,
                isSelectionMode: viewModel.isSelectionMode,
                isChecked: isChecked,
                showAccountOrigin: viewModel.isUnifiedView && viewModel.showListAccountBadge,
                density: viewModel.listDensity,
                previewLines: viewModel.listPreviewLines,
                showAvatar: viewModel.showListAvatars,
                subjectFirst: viewModel.listSubjectFirst,
                vibe: viewModel.visualVibe,
                onSelect: {
                    if viewModel.isSelectionMode {
                        viewModel.toggleChecked(messageId: msg.id)
                    } else {
                        Task { await viewModel.selectMessage(id: msg.id, autoMarkRead: true) }
                    }
                },
                onOpenInNewWindow: {
                    viewModel.openMessageInStandaloneWindow(msg)
                },
                onToggleCheck: { viewModel.toggleChecked(messageId: msg.id) },
                onToggleRead: { Task { await viewModel.toggleRead(msg) } },
                onToggleStar: { Task { await viewModel.toggleStarred(msg) } },
                onSetLabel: { label in Task { await viewModel.setLabel(label, for: msg) } },
                onSnooze: { until in Task { await viewModel.snoozeMessage(msg, until: until) } },
                onArchive: { Task { await viewModel.archiveMessage(msg) } },
                moveTargetFolders: moveFolders,
                onMoveToFolder: { dest in Task { await viewModel.moveMessage(msg, to: dest) } },
                onDelete: { Task { await viewModel.deleteMessage(msg) } },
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
    let primarySmartHighlight: SmartHighlight?
    let searchQuery: String
    let threadCount: Int
    let isSelected: Bool
    let isSelectionMode: Bool
    let isChecked: Bool
    let showAccountOrigin: Bool
    let density: ListDensity
    let previewLines: Int
    let showAvatar: Bool
    let subjectFirst: Bool
    let vibe: VisualVibe
    let onSelect: () -> Void
    let onOpenInNewWindow: () -> Void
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

    private var providerShortBadge: String? {
        guard let account else { return nil }
        return ProviderCatalog.preset(forId: account.providerId).shortBadge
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
                    .help(message.isRead ? "标记为未读 (⌘⇧U)" : "标记为已读 (⌘⇧U)")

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
                    .help(message.isStarred ? "取消星标 (⌘⇧L)" : "添加星标 (⌘⇧L)")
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
                                    Text("编辑")
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(Color.accentColor)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1.5)
                                }
                                .buttonStyle(.plain)
                                .help("继续编辑此草稿")
                            }
                            if showAvatar {
                                AnimatedStarButton(isStarred: message.isStarred, size: 19, action: onToggleStar)
                            }
                            if message.folderRole != .archive && message.folderRole != .trash {
                                SubtleIconButton(
                                    systemName: "archivebox",
                                    size: 19,
                                    helpText: "归档邮件 (⌘E)",
                                    action: onArchive
                                )
                            }
                            if showAvatar {
                                SubtleIconButton(
                                    systemName: message.isRead ? "envelope.badge" : "envelope.open",
                                    size: 19,
                                    helpText: message.isRead ? "标为未读 (⌘⇧U)" : "标为已读 (⌘⇧U)",
                                    action: onToggleRead
                                )
                            }
                            SubtleIconButton(
                                systemName: "trash",
                                size: 19,
                                helpText: "删除邮件 (可 ⌘Z 撤销)",
                                action: onDelete
                            )
                        }
                    }
                }

                // Line 2: Secondary line + whisper-quiet unified account origin tag
                HStack(alignment: .center, spacing: 6) {
                    Text(searchQuery.isEmpty ? AttributedString(secondaryLineText) : highlightedSearchText(secondaryLineText, query: searchQuery))
                        .font(.system(size: 12, weight: message.isRead ? .regular : .medium, design: vibe.listFontDesign))
                        .foregroundStyle(Color.primary.opacity(message.isRead ? 0.68 : 0.92))
                        .lineLimit(1)

                    if showAccountOrigin, let badge = providerShortBadge {
                        Spacer(minLength: 4)
                        HStack(spacing: 3.5) {
                            Circle()
                                .fill(accountColor.opacity(0.8))
                                .frame(width: 4.5, height: 4.5)
                            Text(badge)
                                .font(.system(size: 9.5, weight: .medium, design: vibe == .cyberMono ? .monospaced : .default))
                                .foregroundStyle(.tertiary)
                        }
                    }
                }

                // Line 3: Calm preview snippet
                if previewLines > 0 && !message.snippet.isEmpty {
                    Text(searchQuery.isEmpty ? AttributedString(message.snippet) : highlightedSearchText(message.snippet, query: searchQuery))
                        .font(.system(size: 11.5, design: vibe == .cyberMono ? .monospaced : .default))
                        .foregroundStyle(.secondary.opacity(0.68))
                        .lineLimit(previewLines)
                        .lineSpacing(1.5)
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
            if isSelectionMode {
                onSelect()
                return
            }
            let now = Date()
            let clickCount = NSApp.currentEvent?.clickCount ?? 1
            if clickCount >= 2 || now.timeIntervalSince(lastTapTime) < 0.35 {
                lastTapTime = .distantPast
                onOpenInNewWindow()
            } else {
                lastTapTime = now
                onSelect()
            }
        }
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHovered = hovering
            }
        }
        .contextMenu {
            if let onResumeDraft {
                Button("继续编辑草稿", action: onResumeDraft)
                Divider()
            } else {
                Button("在独立窗口打开", action: onOpenInNewWindow)
                Divider()
            }
            Button(message.isRead ? "标记为未读" : "标记为已读", action: onToggleRead)
            Button(message.isStarred ? "取消星标" : "添加星标", action: onToggleStar)
            Menu("标记颜色标签") {
                ForEach(MailLabelColor.allCases) { label in
                    Button {
                        onSetLabel(message.colorLabel == label ? nil : label)
                    } label: {
                        Label(
                            message.colorLabel == label ? "✓ \(label.displayName)" : label.displayName,
                            systemImage: "tag.fill"
                        )
                    }
                }
                if message.colorLabel != nil {
                    Divider()
                    Button("清除颜色标签") { onSetLabel(nil) }
                }
            }
            Menu("稍后提醒 (Snooze)") {
                ForEach(SnoozePreset.allCases) { preset in
                    Button(preset.rawValue) {
                        onSnooze(preset.targetDate())
                    }
                }
                if message.snoozeUntil != nil {
                    Divider()
                    Button("清除待办提醒") { onSnooze(nil) }
                }
            }
            if message.folderRole != .archive && message.folderRole != .trash {
                Button("归档邮件", action: onArchive)
            }
            if !moveTargetFolders.isEmpty {
                Menu("移动到文件夹") {
                    ForEach(moveTargetFolders) { folder in
                        Button {
                            onMoveToFolder(folder)
                        } label: {
                            Label(folder.displayName, systemImage: folder.role.sfSymbol)
                        }
                    }
                }
            }
            Button("批量选择此邮件", action: onEnterBatchMode)
            Divider()
            Button("回复", action: onReply)
            Button("转发", action: onForward)
            Button("作为 .eml 附件转发", action: onForwardAsAttachment)
            Divider()
            Button("筛选此发件人的全部邮件", action: onFilterSender)
            Button("复制发件人邮箱", action: onCopySender)
            Button("导出为 .eml 文件", action: onExportEML)
            Divider()
            Menu("拉黑 / 拒收") {
                Button("拒收此发件人", role: .destructive, action: onBlockSender)
                Button("拒收整个发件域名", role: .destructive, action: onBlockDomain)
            }
            Button("删除邮件", role: .destructive, action: onDelete)
        }
    }
}

// MARK: - Message List Display Options Popover

private struct MessageListDisplayOptionsPopover: View {
    @Bindable var viewModel: MailViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("列表展示选项", systemImage: "slider.horizontal.3")
                    .font(.system(size: 13, weight: .bold))
                Spacer()
                Button("恢复默认") {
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
                Text("列表密度")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                Picker("列表密度", selection: $viewModel.listDensity) {
                    ForEach(ListDensity.allCases) { d in
                        Text(d.rawValue).tag(d)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
            }

            // Preview Snippet Lines
            VStack(alignment: .leading, spacing: 6) {
                Text("正文摘要行数")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                Picker("正文摘要行数", selection: $viewModel.listPreviewLines) {
                    Text("关").tag(0)
                    Text("1 行").tag(1)
                    Text("2 行").tag(2)
                    Text("3 行").tag(3)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
            }

            // Primary Headline Order
            VStack(alignment: .leading, spacing: 6) {
                Text("首行突出显示")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                Picker("首行突出显示", selection: $viewModel.listSubjectFirst) {
                    Text("发件人优先").tag(false)
                    Text("主题优先").tag(true)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
            }

            // Auto Mark Read Delay (Foxmail-style)
            VStack(alignment: .leading, spacing: 6) {
                Text("选中自动标已读")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                Picker("选中自动标已读", selection: $viewModel.autoMarkReadDelay) {
                    ForEach(AutoMarkReadDelay.allCases) { mode in
                        Text(mode.shortLabel).tag(mode)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
            }

            Divider()

            // Toggle Switches
            VStack(alignment: .leading, spacing: 9) {
                optionRow("按日期分组（今天 / 昨天）", isOn: $viewModel.groupListByDate)
                optionRow("按同主题会话折叠", isOn: $viewModel.groupByConversation)
                optionRow("显示发件人头像（关=Foxmail 双按钮）", isOn: $viewModel.showListAvatars)
                optionRow("显示验证码 / 快递快捷胶囊", isOn: $viewModel.showListSmartHighlights)
                optionRow("统一收件箱显示邮箱角标", isOn: $viewModel.showListAccountBadge)
            }

            if viewModel.unreadInCurrentList > 0 {
                Divider()
                Button {
                    Task { await viewModel.markAllVisibleUnreadAsRead() }
                } label: {
                    Label("将当前 \(viewModel.unreadInCurrentList) 封未读全部标为已读", systemImage: "envelope.open")
                        .font(.system(size: 12, weight: .medium))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding(16)
        .frame(width: 282)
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
