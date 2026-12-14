import SwiftUI
import AppKit
import UniformTypeIdentifiers
import UniMailCore

// MARK: - Attachment Center (Unified Cross-Account Attachment Explorer)

struct AttachmentCenterView: View {
    @Bindable var viewModel: MailViewModel
    var dismissAction: (() -> Void)? = nil

    @Environment(\.colorScheme) private var colorScheme
    @State private var searchText: String = ""
    @State private var selectedCategory: AttachmentCategory = .all
    @State private var selectedAccountId: UUID? = nil
    @State private var items: [AttachmentCatalogItem] = []
    @State private var totalCachedInAccount: Int = 0
    @State private var groupByContent: Bool = true
    @State private var expandedFingerprints: Set<String> = []
    @State private var isLoading: Bool = true
    @State private var searchTask: Task<Void, Never>? = nil

    private struct AttachmentContentGroup: Identifiable {
        let id: String
        let primary: AttachmentCatalogItem
        let items: [AttachmentCatalogItem]
    }

    private var contentGroups: [AttachmentContentGroup] {
        var order: [String] = []
        var grouped: [String: [AttachmentCatalogItem]] = [:]
        for item in items {
            let key = item.contentFingerprint
            if grouped[key] == nil {
                order.append(key)
            }
            grouped[key, default: []].append(item)
        }
        return order.compactMap { key in
            guard let list = grouped[key], let first = list.first else { return nil }
            return AttachmentContentGroup(id: key, primary: first, items: list)
        }
    }

    private var accentColor: Color {
        viewModel.visualVibe.accentTint(for: colorScheme)
    }

    private var totalCachedSizeText: String {
        let totalBytes = items.reduce(Int64(0)) { $0 + Int64($1.size) }
        guard totalBytes > 0 else { return "0 KB" }
        return ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .file)
    }

    var body: some View {
        let _ = L10n.shared.resolved
        VStack(spacing: 0) {
            WorkspacePageHeader(
                title: L("附件中心（已缓存）", en: "Attachment Center (Cached)", ja: "添付ファイルセンター（キャッシュ済み）"),
                subtitle: L(
                    "仅检索本地已缓存附件 · 当前显示 \(items.count) 个 / 共缓存 \(totalCachedInAccount) 个（\(totalCachedSizeText)）",
                    en: "Locally cached attachments only · Showing \(items.count) of \(totalCachedInAccount) cached (\(totalCachedSizeText))",
                    ja: "ローカルキャッシュ済みのみ表示 · \(items.count) / 全 \(totalCachedInAccount) 件（\(totalCachedSizeText)）"
                ),
                icon: "paperclip",
                iconTint: accentColor,
                vibe: viewModel.visualVibe
            ) {
                HStack(spacing: 10) {
                    if viewModel.accounts.count > 1 {
                        Picker(L("邮箱"), selection: $selectedAccountId) {
                            Text(L("全部邮箱")).tag(UUID?.none)
                            ForEach(viewModel.accounts) { acc in
                                Text(viewModel.disambiguatedLabel(for: acc)).tag(UUID?.some(acc.id))
                            }
                        }
                        .labelsHidden()
                        .frame(width: 175)
                    }

                    Button {
                        dismissAction?()
                        viewModel.searchMessagesWithAttachments(
                            category: selectedCategory,
                            search: searchText,
                            accountId: selectedAccountId
                        )
                    } label: {
                        Label(L("搜索含附件的邮件", en: "Search Emails with Attachments", ja: "添付付きメールを検索"), systemImage: "magnifyingglass")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button {
                        reload()
                    } label: {
                        Label(L("刷新"), systemImage: "arrow.clockwise")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    if let dismissAction {
                        Button(L("关闭"), action: dismissAction)
                            .keyboardShortcut(.cancelAction)
                    }
                }
            }

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // Search & Category Filter Card
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 13))
                                .foregroundStyle(.tertiary)
                            TextField(L("搜索文件名、邮件主题或发件人…"), text: $searchText)
                                .textFieldStyle(.plain)
                                .font(.system(size: 13))
                            if !searchText.isEmpty {
                                Button {
                                    searchText = ""
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 12))
                                        .foregroundStyle(.tertiary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8.5)
                        .background(UniTheme.paperSurface.opacity(0.8), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(UniTheme.hairline, lineWidth: 1)
                        )

                        HStack(spacing: 8) {
                            ForEach(AttachmentCategory.allCases) { cat in
                                let isSel = (selectedCategory == cat)
                                Button {
                                    withAnimation(.easeOut(duration: 0.14)) {
                                        selectedCategory = cat
                                    }
                                    reload()
                                } label: {
                                    Label(cat.localizedName, systemImage: cat.systemImage)
                                        .font(.system(size: 12, weight: isSel ? .semibold : .medium))
                                        .foregroundStyle(isSel ? .white : .secondary)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 5.5)
                                        .background(
                                            isSel ? accentColor : UniTheme.subtleFill,
                                            in: Capsule()
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                            Spacer()

                            Toggle(isOn: $groupByContent) {
                                Text(L("按相同内容分组", en: "Group Identical Content", ja: "同一内容をグループ化"))
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(.secondary)
                            }
                            .toggleStyle(.checkbox)
                            .controlSize(.small)
                            .help(L("仅合并内容哈希完全一致的文件，同名不同内容的文件会分别保留", en: "Groups only byte-identical files; same-named files with different content stay separate", ja: "内容ハッシュが完全一致するファイルのみまとめます"))
                        }
                    }
                    .padding(16)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .strokeBorder(UniTheme.hairline, lineWidth: 1)
                    )

                    // Attachment Content Area
                    if isLoading {
                        VStack(spacing: 12) {
                            ProgressView()
                                .controlSize(.regular)
                            Text(L("正在检索本地已缓存附件…"))
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 64)
                    } else if items.isEmpty {
                        let emptyTitle: String = {
                            if !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                return L("没有找到匹配「\(searchText)」的已缓存附件", en: "No cached attachments matching \"\(searchText)\"", ja: "「\(searchText)」に一致するキャッシュ済み添付はありません")
                            }
                            if selectedCategory != .all && totalCachedInAccount > 0 {
                                return L("当前没有已缓存的\(selectedCategory.localizedName)", en: "No cached \(selectedCategory.localizedName) yet", ja: "キャッシュ済みの\(selectedCategory.localizedName)はありません")
                            }
                            return L("暂无本地已缓存附件", en: "No locally cached attachments yet", ja: "キャッシュ済みの添付ファイルはありません")
                        }()
                        let emptySubtitle: String = {
                            if selectedCategory != .all && totalCachedInAccount > 0 {
                                return L("当前筛选条件下有 0 个结果，但共有 \(totalCachedInAccount) 个已缓存附件；未打开过的邮件附件需先搜索对应邮件后查看。", en: "0 items match this category filter, while \(totalCachedInAccount) cached attachments exist in total.", ja: "このカテゴリには一致しませんが、全体では \(totalCachedInAccount) 件のキャッシュ済み添付があります。")
                            }
                            return L("附件中心仅列出已打开邮件缓存到本地的文件；想找更早的未缓存附件，可直接搜索含附件的邮件。", en: "Only attachments from opened emails are cached locally. Search emails with attachments to locate uncached files.", ja: "開いたメールの添付のみローカル保存されます。未キャッシュの添付は「添付付きメールを検索」から探せます。")
                        }()
                        VStack(spacing: 14) {
                            WorkspaceEmptyCard(
                                icon: "paperclip",
                                tint: accentColor,
                                title: emptyTitle,
                                subtitle: emptySubtitle
                            )
                            HStack(spacing: 10) {
                                if (selectedCategory != .all || !searchText.isEmpty) && totalCachedInAccount > 0 {
                                    Button {
                                        selectedCategory = .all
                                        searchText = ""
                                        reload()
                                    } label: {
                                        Label(
                                            L("查看全部 \(totalCachedInAccount) 个已缓存附件", en: "View All \(totalCachedInAccount) Cached Attachments", ja: "全 \(totalCachedInAccount) 件を表示"),
                                            systemImage: "arrow.counterclockwise"
                                        )
                                        .font(.system(size: 12.5, weight: .semibold))
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .controlSize(.regular)
                                }
                                Button {
                                    dismissAction?()
                                    viewModel.searchMessagesWithAttachments(
                                        category: selectedCategory,
                                        search: searchText,
                                        accountId: selectedAccountId
                                    )
                                } label: {
                                    Label(L("搜索含附件的邮件", en: "Search Emails with Attachments", ja: "添付付きメールを検索"), systemImage: "magnifyingglass")
                                        .font(.system(size: 12.5, weight: .medium))
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.regular)
                            }
                        }
                    } else if groupByContent {
                        LazyVStack(spacing: 8) {
                            ForEach(contentGroups) { group in
                                if group.items.count == 1 {
                                    AttachmentCatalogRow(
                                        item: group.primary,
                                        account: viewModel.account(for: group.primary.accountId),
                                        accountLabel: viewModel.disambiguatedLabel(forAccountId: group.primary.accountId),
                                        onOpen: { openAttachment(group.primary) },
                                        onSave: { saveAttachment(group.primary) },
                                        onJumpToMessage: {
                                            dismissAction?()
                                            Task { await viewModel.jumpToMessage(id: group.primary.messageId) }
                                        }
                                    )
                                } else {
                                    let isExpanded = expandedFingerprints.contains(group.id)
                                    VStack(alignment: .leading, spacing: 0) {
                                        AttachmentCatalogRow(
                                            item: group.primary,
                                            account: viewModel.account(for: group.primary.accountId),
                                            accountLabel: viewModel.disambiguatedLabel(forAccountId: group.primary.accountId),
                                            duplicateCount: group.items.count,
                                            isGroupExpanded: isExpanded,
                                            onToggleGroup: {
                                                withAnimation(.easeOut(duration: 0.16)) {
                                                    if isExpanded {
                                                        expandedFingerprints.remove(group.id)
                                                    } else {
                                                        expandedFingerprints.insert(group.id)
                                                    }
                                                }
                                            },
                                            onOpen: { openAttachment(group.primary) },
                                            onSave: { saveAttachment(group.primary) },
                                            onJumpToMessage: {
                                                dismissAction?()
                                                Task { await viewModel.jumpToMessage(id: group.primary.messageId) }
                                            }
                                        )
                                        if isExpanded {
                                            VStack(alignment: .leading, spacing: 6) {
                                                ForEach(group.items) { srcItem in
                                                    let srcAcc = viewModel.account(for: srcItem.accountId)
                                                    let srcLabel = viewModel.disambiguatedLabel(forAccountId: srcItem.accountId)
                                                    HStack(spacing: 8) {
                                                        if let srcAcc {
                                                            Circle()
                                                                .fill(srcAcc.color.swiftUIColor)
                                                                .frame(width: 6, height: 6)
                                                        }
                                                        if !srcLabel.isEmpty {
                                                            Text(srcLabel)
                                                                .font(.system(size: 11, weight: .semibold))
                                                                .foregroundStyle(.secondary)
                                                                .padding(.horizontal, 6)
                                                                .padding(.vertical, 1.5)
                                                                .background(UniTheme.subtleFill, in: Capsule())
                                                        }
                                                        Text(srcItem.senderName.isEmpty ? srcItem.senderAddress : srcItem.senderName)
                                                            .font(.system(size: 11.5, weight: .medium))
                                                            .foregroundStyle(.secondary)
                                                            .lineLimit(1)
                                                        Text("·")
                                                            .foregroundStyle(.quaternary)
                                                        Text(srcItem.messageSubject)
                                                            .font(.system(size: 11.5))
                                                            .foregroundStyle(.primary)
                                                            .lineLimit(1)
                                                        Spacer()
                                                        Text(MailDateFormatter.shortRelative(srcItem.messageDate))
                                                            .font(.system(size: 10.5).monospacedDigit())
                                                            .foregroundStyle(.tertiary)
                                                        Button(L("打开原邮件", en: "Open Email", ja: "元のメールを開く")) {
                                                            dismissAction?()
                                                            Task { await viewModel.jumpToMessage(id: srcItem.messageId) }
                                                        }
                                                        .buttonStyle(.bordered)
                                                        .controlSize(.mini)
                                                    }
                                                    .padding(.horizontal, 14)
                                                    .padding(.vertical, 6)
                                                }
                                            }
                                            .padding(.vertical, 6)
                                            .padding(.leading, 32)
                                            .background(UniTheme.subtleFill.opacity(0.45), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                            .padding(.top, 4)
                                        }
                                    }
                                }
                            }
                        }
                    } else {
                        LazyVStack(spacing: 8) {
                            ForEach(items) { item in
                                AttachmentCatalogRow(
                                    item: item,
                                    account: viewModel.account(for: item.accountId),
                                    accountLabel: viewModel.disambiguatedLabel(forAccountId: item.accountId),
                                    onOpen: { openAttachment(item) },
                                    onSave: { saveAttachment(item) },
                                    onJumpToMessage: {
                                        dismissAction?()
                                        Task { await viewModel.jumpToMessage(id: item.messageId) }
                                    }
                                )
                            }
                        }
                    }
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 22)
                .frame(maxWidth: 960, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
        }
        .background(
            AmbientAuraBackdrop(
                vibe: viewModel.visualVibe,
                auraColor: accentColor
            )
            .allowsHitTesting(false)
        )
        .onAppear {
            if let restored = viewModel.restoredAttachmentFilter {
                selectedCategory = restored.category
                searchText = restored.search
                selectedAccountId = restored.accountId
                viewModel.restoredAttachmentFilter = nil
            }
            reload()
        }
        .onChange(of: selectedAccountId) { _, _ in reload() }
        .onChange(of: searchText) { _, _ in
            searchTask?.cancel()
            searchTask = Task {
                try? await Task.sleep(for: .milliseconds(160))
                guard !Task.isCancelled else { return }
                reload()
            }
        }
    }

    private func reload() {
        let q = searchText
        let cat = selectedCategory
        let accId = selectedAccountId
        Task {
            isLoading = true
            async let filteredTask = viewModel.fetchCatalogAttachments(search: q, category: cat, accountId: accId)
            async let totalTask = viewModel.fetchCatalogAttachments(search: "", category: .all, accountId: accId)
            let (filtered, allInScope) = await (filteredTask, totalTask)
            items = filtered
            totalCachedInAccount = allInScope.count
            isLoading = false
        }
    }

    private func openAttachment(_ item: AttachmentCatalogItem) {
        Task {
            guard let att = await viewModel.loadAttachmentBlob(id: item.id), let data = att.data else {
                viewModel.showBanner(L("无法读取附件数据"), isError: true)
                return
            }
            let safeName = att.filename.replacingOccurrences(of: "/", with: "_")
            let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("UniMailAttachments", isDirectory: true)
            try? FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
            let dest = tmpDir.appendingPathComponent(safeName)
            do {
                try data.write(to: dest, options: .atomic)
                NSWorkspace.shared.open(dest)
            } catch {
                viewModel.showBanner(
                    L("打开附件失败：\(error.localizedDescription)", en: "Failed to open attachment: \(error.localizedDescription)", ja: "添付ファイルを開けませんでした：\(error.localizedDescription)"),
                    isError: true
                )
            }
        }
    }

    private func saveAttachment(_ item: AttachmentCatalogItem) {
        Task {
            guard let att = await viewModel.loadAttachmentBlob(id: item.id), let data = att.data else {
                viewModel.showBanner(L("无法读取附件数据"), isError: true)
                return
            }
            let panel = NSSavePanel()
            panel.nameFieldStringValue = att.filename
            panel.canCreateDirectories = true
            if panel.runModal() == .OK, let url = panel.url {
                do {
                    try data.write(to: url)
                    viewModel.showBanner(
                        L("已保存附件「\(att.filename)」", en: "Saved attachment \"\(att.filename)\"", ja: "添付ファイル「\(att.filename)」を保存しました"),
                        isError: false
                    )
                } catch {
                    viewModel.showBanner(
                        L("保存失败：\(error.localizedDescription)", en: "Save failed: \(error.localizedDescription)", ja: "保存に失敗しました：\(error.localizedDescription)"),
                        isError: true
                    )
                }
            }
        }
    }
}

private struct AttachmentCatalogRow: View {
    let item: AttachmentCatalogItem
    let account: MailAccount?
    var accountLabel: String = ""
    var duplicateCount: Int = 1
    var isGroupExpanded: Bool = false
    var onToggleGroup: (() -> Void)? = nil
    let onOpen: () -> Void
    let onSave: () -> Void
    let onJumpToMessage: () -> Void

    @State private var isHovered = false

    private var iconTint: Color {
        switch item.category {
        case .images: return .purple
        case .documents: return .blue
        case .archives: return .orange
        case .other, .all: return .secondary
        }
    }

    var body: some View {
        let _ = L10n.shared.resolved
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(iconTint.opacity(0.13))
                    .frame(width: 42, height: 42)
                Image(systemName: item.category.systemImage)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(iconTint)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 7) {
                    Text(item.filename)
                        .font(.system(size: 13.5, weight: .semibold))
                        .lineLimit(1)
                    Text(item.formattedSize)
                        .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(UniTheme.subtleFill, in: Capsule())
                    if duplicateCount > 1, let onToggleGroup {
                        Button(action: onToggleGroup) {
                            HStack(spacing: 3) {
                                Text(L("同内容 \(duplicateCount) 封来源", en: "\(duplicateCount) sources", ja: "同一内容 \(duplicateCount) 件"))
                                Image(systemName: isGroupExpanded ? "chevron.up" : "chevron.down")
                                    .font(.system(size: 9, weight: .bold))
                            }
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(Color.accentColor)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Color.accentColor.opacity(0.12), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(L("展开全部 \(duplicateCount) 封来源邮件"))
                    }
                }

                HStack(spacing: 6) {
                    if let account {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(account.color.swiftUIColor)
                                .frame(width: 6.5, height: 6.5)
                            Text(accountLabel.isEmpty ? account.displayName : accountLabel)
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(account.color.swiftUIColor.opacity(0.1), in: Capsule())
                    }
                    Text(item.senderName.isEmpty ? item.senderAddress : item.senderName)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Text("·")
                        .foregroundStyle(.quaternary)
                    Text(item.messageSubject)
                        .font(.system(size: 12))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                    Spacer()
                    Text(MailDateFormatter.shortRelative(item.messageDate))
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(.tertiary)
                }
            }

            HStack(spacing: 6) {
                Button(L("打开"), action: onOpen)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                Button(L("另存为"), action: onSave)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                Button {
                    onJumpToMessage()
                } label: {
                    Image(systemName: "arrow.uturn.right.circle")
                        .font(.system(size: 14))
                        .frame(width: 26, height: 26)
                        .background(isHovered ? UniTheme.subtleFill : Color.clear, in: Circle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .accessibilityLabel(L("打开原邮件", en: "Open Original Email", ja: "元のメールを開く"))
                .help(L("打开原邮件", en: "Open Original Email", ja: "元のメールを開く"))
            }
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(isHovered ? Color.accentColor.opacity(0.32) : UniTheme.hairline, lineWidth: 1)
        )
        .onHover { isHovered = $0 }
    }
}

// MARK: - Email Auto-Rules Manager (Automatic Inbox Filter Rules)

struct MailRulesManagerView: View {
    @Bindable var viewModel: MailViewModel
    var dismissAction: (() -> Void)? = nil

    @Environment(\.colorScheme) private var colorScheme
    @State private var ruleName: String = ""
    @State private var accountId: UUID? = nil
    @State private var matchField: MailRuleField = .any
    @State private var matchMode: MailRuleMatchMode = .any
    @State private var matchKeyword: String = ""
    @State private var action: MailRuleAction = .markRead
    @State private var targetFolderId: String? = nil
    @State private var isRunningNow: Bool = false
    @State private var previewResult: MailRulePreviewResult? = nil
    @State private var previewTask: Task<Void, Never>? = nil

    private var availableFolders: [MailFolder] {
        if let accountId {
            return viewModel.foldersByAccount[accountId] ?? []
        }
        return viewModel.accounts.flatMap { viewModel.foldersByAccount[$0.id] ?? [] }
    }

    var body: some View {
        let _ = L10n.shared.resolved
        VStack(spacing: 0) {
            WorkspacePageHeader(
                title: L("邮件自动规则"),
                subtitle: L("新邮件同步到达时按条件自动标记已读、加星标或归档至指定文件夹"),
                icon: "line.3.horizontal.decrease.circle.fill",
                iconTint: .indigo,
                vibe: viewModel.visualVibe
            ) {
                HStack(spacing: 8) {
                    Button {
                        Task {
                            isRunningNow = true
                            await viewModel.runRulesNow()
                            isRunningNow = false
                        }
                    } label: {
                        Label(isRunningNow ? L("执行中…") : L("立即对收件箱执行"), systemImage: "play.fill")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(isRunningNow || viewModel.rules.filter(\.isEnabled).isEmpty)

                    if let dismissAction {
                        Button(L("关闭"), action: dismissAction)
                            .keyboardShortcut(.cancelAction)
                    }
                }
            }

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    // Add New Rule Card
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 8) {
                            Image(systemName: "plus.circle.fill")
                                .font(.system(size: 14))
                                .foregroundStyle(.indigo)
                            Text(L("新建自动规则"))
                                .font(.system(size: 14, weight: .bold))
                            Spacer()
                            Text(L("支持逗号分隔多个关键词"))
                                .font(.system(size: 11))
                                .foregroundStyle(.tertiary)
                        }

                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(L("规则名称"))
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(.secondary)
                                TextField(L("例如：账单自动归档"), text: $ruleName)
                                    .textFieldStyle(.roundedBorder)
                            }

                            VStack(alignment: .leading, spacing: 5) {
                                Text(L("适用邮箱"))
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(.secondary)
                                Picker(L("适用邮箱"), selection: $accountId) {
                                    Text(L("全部邮箱")).tag(UUID?.none)
                                    ForEach(viewModel.accounts) { acc in
                                        Text(viewModel.disambiguatedLabel(for: acc)).tag(UUID?.some(acc.id))
                                    }
                                }
                                .labelsHidden()
                                .frame(width: 195)
                            }
                        }

                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(L("匹配字段"))
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(.secondary)
                                Picker(L("匹配字段"), selection: $matchField) {
                                    ForEach(MailRuleField.allCases) { f in
                                        Text(f.localizedName).tag(f)
                                    }
                                }
                                .labelsHidden()
                                .frame(width: 170)
                            }

                            VStack(alignment: .leading, spacing: 5) {
                                Text(L("多词逻辑", en: "Match Mode", ja: "一致条件"))
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(.secondary)
                                Picker(L("多词逻辑"), selection: $matchMode) {
                                    ForEach(MailRuleMatchMode.allCases) { m in
                                        Text(L(m.displayName, en: m == .any ? "Match Any" : "Match All", ja: m == .any ? "いずれかに一致" : "すべてに一致")).tag(m)
                                    }
                                }
                                .labelsHidden()
                                .frame(width: 140)
                            }

                            VStack(alignment: .leading, spacing: 5) {
                                Text(L("包含关键词"))
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(.secondary)
                                TextField(L("如：发票, 账单, newsletter"), text: $matchKeyword)
                                    .textFieldStyle(.roundedBorder)
                            }
                        }

                        // Live Read-Only Dry-Run Preview Card (#01)
                        if let preview = previewResult, !preview.keywords.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(spacing: 8) {
                                    Image(systemName: preview.matchCount > 0 ? "eye.fill" : "eye.slash")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(preview.matchCount > 0 ? Color.indigo : Color.secondary)
                                    Text(L(
                                        "命中预览：当前收件箱命中 \(preview.matchCount) 封（\(preview.matchMode == .any ? "匹配任一" : "匹配全部")：\(preview.keywords.joined(separator: " / "))）",
                                        en: "Dry-Run Preview: \(preview.matchCount) inbox email(s) matched (\(preview.matchMode == .any ? "ANY" : "ALL"): \(preview.keywords.joined(separator: " / ")))",
                                        ja: "一致プレビュー：受信トレイで \(preview.matchCount) 件一致"
                                    ))
                                    .font(.system(size: 12, weight: .semibold))
                                    Spacer()
                                    Text(L("仅预览，邮件状态保持原样", en: "Read-only preview", ja: "プレビューのみ"))
                                        .font(.system(size: 10.5, weight: .medium))
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(UniTheme.subtleFill, in: Capsule())
                                }

                                let scopeLabel: String = {
                                    if let aid = accountId {
                                        return viewModel.disambiguatedLabel(forAccountId: aid)
                                    }
                                    if preview.matchedAccountIds.isEmpty {
                                        return L("全部邮箱（当前无命中）")
                                    }
                                    return preview.matchedAccountIds.map { viewModel.disambiguatedLabel(forAccountId: $0) }.joined(separator: "、")
                                }()
                                Text(L("涉及账号：\(scopeLabel)", en: "Affected accounts: \(scopeLabel)", ja: "対象アカウント：\(scopeLabel)"))
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)

                                if !preview.sampleMessages.isEmpty {
                                    VStack(alignment: .leading, spacing: 4) {
                                        ForEach(preview.sampleMessages) { sample in
                                            HStack(spacing: 6) {
                                                Text("•")
                                                    .foregroundStyle(.indigo)
                                                Text(viewModel.disambiguatedLabel(forAccountId: sample.accountId))
                                                    .font(.system(size: 10.5, weight: .semibold))
                                                    .foregroundStyle(.secondary)
                                                    .padding(.horizontal, 5)
                                                    .padding(.vertical, 1)
                                                    .background(UniTheme.subtleFill, in: Capsule())
                                                Text(sample.subject)
                                                    .font(.system(size: 11.5))
                                                    .lineLimit(1)
                                                Spacer()
                                                Text(sample.from.displayLabel)
                                                    .font(.system(size: 11))
                                                    .foregroundStyle(.tertiary)
                                                    .lineLimit(1)
                                            }
                                        }
                                    }
                                    .padding(.top, 2)
                                }
                            }
                            .padding(12)
                            .background(Color.indigo.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(Color.indigo.opacity(0.22), lineWidth: 1)
                            )
                        }

                        HStack(alignment: .bottom, spacing: 12) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(L("触发动作"))
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(.secondary)
                                Picker(L("触发动作"), selection: $action) {
                                    ForEach(MailRuleAction.allCases) { a in
                                        Label(a.localizedName, systemImage: a.systemImage).tag(a)
                                    }
                                }
                                .labelsHidden()
                                .frame(width: 205)
                            }

                            if action == .moveToFolder {
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(L("目标文件夹"))
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundStyle(.secondary)
                                    Picker(L("目标文件夹"), selection: $targetFolderId) {
                                        Text(L("请选择目标文件夹")).tag(String?.none)
                                        ForEach(availableFolders) { folder in
                                            let accName = viewModel.disambiguatedLabel(forAccountId: folder.accountId)
                                            Text(accountId == nil ? "\(accName) / \(folder.displayName)" : folder.displayName)
                                                .tag(String?.some(folder.id))
                                        }
                                    }
                                    .labelsHidden()
                                }
                            }

                            Spacer()

                            Button {
                                addRule()
                            } label: {
                                Label(L("添加规则"), systemImage: "plus.circle.fill")
                                    .font(.system(size: 12.5, weight: .semibold))
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.regular)
                            .disabled(
                                matchKeyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                    || (action == .moveToFolder && targetFolderId == nil)
                            )
                        }
                    }
                    .padding(20)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .strokeBorder(UniTheme.hairline, lineWidth: 1)
                    )

                    // Existing Rules List
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(L("已配置的规则"))
                                .font(.system(size: 13.5, weight: .bold))
                            Text("\(viewModel.rules.count)")
                                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(UniTheme.subtleFill, in: Capsule())
                            Spacer()
                        }

                        if viewModel.rules.isEmpty {
                            WorkspaceEmptyCard(
                                icon: "sparkles",
                                tint: .indigo,
                                title: L("尚未配置自动规则"),
                                subtitle: L("可创建规则自动将推广邮件标为已读、给重要客户邮件加星标，或按关键词自动归档。")
                            )
                        } else {
                            VStack(spacing: 8) {
                                ForEach(viewModel.rules) { rule in
                                    HStack(spacing: 14) {
                                        Toggle("", isOn: Binding(
                                            get: { rule.isEnabled },
                                            set: { _ in Task { await viewModel.toggleRule(rule) } }
                                        ))
                                        .labelsHidden()
                                        .toggleStyle(.switch)
                                        .controlSize(.small)

                                        VStack(alignment: .leading, spacing: 4) {
                                            HStack(spacing: 7) {
                                                Text(rule.name)
                                                    .font(.system(size: 13.5, weight: .semibold))
                                                    .foregroundStyle(rule.isEnabled ? .primary : .secondary)
                                                if let accId = rule.accountId, let acc = viewModel.account(for: accId) {
                                                    Text(viewModel.disambiguatedLabel(for: acc))
                                                        .font(.system(size: 10.5, weight: .medium))
                                                        .foregroundStyle(acc.color.swiftUIColor)
                                                        .padding(.horizontal, 7)
                                                        .padding(.vertical, 2)
                                                        .background(acc.color.swiftUIColor.opacity(0.12), in: Capsule())
                                                }
                                            }
                                            HStack(spacing: 6) {
                                                Text(L(
                                                    "当「\(rule.matchField.localizedName)」\(rule.matchMode == .all ? "包含全部" : "包含任一")「\(rule.matchKeyword)」",
                                                    en: "When \(rule.matchField.localizedName) contains \(rule.matchMode == .all ? "ALL" : "ANY") of \"\(rule.matchKeyword)\"",
                                                    ja: "「\(rule.matchField.localizedName)」に「\(rule.matchKeyword)」を\(rule.matchMode == .all ? "すべて" : "いずれか")含むとき"
                                                ))
                                                    .foregroundStyle(.secondary)
                                                Image(systemName: "arrow.right")
                                                    .font(.system(size: 10, weight: .semibold))
                                                    .foregroundStyle(.tertiary)
                                                Label(actionDescription(for: rule), systemImage: rule.action.systemImage)
                                                    .foregroundStyle(Color.accentColor)
                                            }
                                            .font(.system(size: 12))
                                        }

                                        Spacer()

                                        Button(role: .destructive) {
                                            Task { await viewModel.deleteRule(rule) }
                                        } label: {
                                            Image(systemName: "trash")
                                                .font(.system(size: 13))
                                                .foregroundStyle(.secondary)
                                                .frame(width: 28, height: 28)
                                                .background(UniTheme.subtleFill, in: Circle())
                                        }
                                        .buttonStyle(.plain)
                                        .help(L("删除规则"))
                                    }
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 13)
                                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .strokeBorder(UniTheme.hairline, lineWidth: 1)
                                    )
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 22)
                .frame(maxWidth: 960, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
        }
        .background(
            AmbientAuraBackdrop(
                vibe: viewModel.visualVibe,
                auraColor: viewModel.visualVibe.accentTint(for: colorScheme)
            )
            .allowsHitTesting(false)
        )
        .onChange(of: matchKeyword) { _, _ in scheduleRulePreview() }
        .onChange(of: matchField) { _, _ in scheduleRulePreview() }
        .onChange(of: matchMode) { _, _ in scheduleRulePreview() }
        .onChange(of: accountId) { _, _ in scheduleRulePreview() }
    }

    private func scheduleRulePreview() {
        previewTask?.cancel()
        let keyword = matchKeyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else {
            previewResult = nil
            return
        }
        let draft = MailRule(
            name: ruleName,
            isEnabled: true,
            accountId: accountId,
            matchField: matchField,
            matchMode: matchMode,
            matchKeyword: keyword,
            action: action,
            targetFolderId: targetFolderId
        )
        previewTask = Task {
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled else { return }
            let result = await viewModel.previewRule(draft)
            guard !Task.isCancelled else { return }
            previewResult = result
        }
    }

    private func actionDescription(for rule: MailRule) -> String {
        if rule.action == .moveToFolder,
           let fid = rule.targetFolderId,
           let folder = viewModel.folder(for: fid) {
            return L("移动到「\(folder.displayName)」", en: "Move to \"\(folder.displayName)\"", ja: "「\(folder.displayName)」へ移動")
        }
        return rule.action.localizedName
    }

    private func addRule() {
        let keyword = matchKeyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return }
        let trimmedName = ruleName.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = trimmedName.isEmpty
            ? L("\(action.localizedName)：\(keyword)", en: "\(action.localizedName): \(keyword)", ja: "\(action.localizedName)：\(keyword)")
            : trimmedName
        let resolvedAccountId: UUID?
        if action == .moveToFolder, let fid = targetFolderId, let folder = viewModel.folder(for: fid) {
            resolvedAccountId = folder.accountId
        } else {
            resolvedAccountId = accountId
        }
        let newRule = MailRule(
            name: finalName,
            isEnabled: true,
            accountId: resolvedAccountId,
            matchField: matchField,
            matchMode: matchMode,
            matchKeyword: keyword,
            action: action,
            targetFolderId: action == .moveToFolder ? targetFolderId : nil
        )
        Task {
            await viewModel.saveRule(newRule)
            ruleName = ""
            matchKeyword = ""
            targetFolderId = nil
        }
    }
}

// MARK: - Contacts Manager (Address Book, Groups, VIP & vCard/CSV Import-Export)

struct ContactsManagerView: View {
    @Bindable var viewModel: MailViewModel
    var dismissAction: (() -> Void)? = nil

    @Environment(\.colorScheme) private var colorScheme
    @State private var searchText: String = ""
    @State private var selectedGroup: String = "全部"
    @State private var editName: String = ""
    @State private var editEmail: String = ""
    @State private var editGroup: String = ""
    @State private var editNote: String = ""
    @State private var editVIP: Bool = false

    private var accentColor: Color {
        viewModel.visualVibe.accentTint(for: colorScheme)
    }

    private var allGroups: [String] {
        let custom = Set(viewModel.contacts.map(\.groupName)).sorted()
        return ["全部", "VIP"] + custom
    }

    private var filteredContacts: [MailContact] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return viewModel.contacts.filter { c in
            let matchesGroup: Bool
            if selectedGroup == "全部" {
                matchesGroup = true
            } else if selectedGroup == "VIP" {
                matchesGroup = c.isVIP
            } else {
                matchesGroup = (c.groupName == selectedGroup)
            }
            guard matchesGroup else { return false }
            if q.isEmpty { return true }
            return c.name.localizedCaseInsensitiveContains(q)
                || c.email.localizedCaseInsensitiveContains(q)
                || c.groupName.localizedCaseInsensitiveContains(q)
                || c.note.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        let _ = L10n.shared.resolved
        VStack(spacing: 0) {
            WorkspacePageHeader(
                title: L("通讯录"),
                subtitle: L(
                    "共 \(viewModel.contacts.count) 位联系人 · 支持分组管理、VIP 标记、vCard/CSV 导入导出与群发单显",
                    en: "\(viewModel.contacts.count) contacts · Groups, VIP tags, vCard/CSV import & export, and individual send",
                    ja: "全 \(viewModel.contacts.count) 件の連絡先 · グループ管理・VIP・vCard/CSV 入出力・個別送信に対応"
                ),
                icon: "person.2.fill",
                iconTint: .teal,
                vibe: viewModel.visualVibe
            ) {
                HStack(spacing: 8) {
                    if !viewModel.recentContacts.isEmpty {
                        Button {
                            Task { await importRecentContacts() }
                        } label: {
                            Label(L("导入历史往来"), systemImage: "arrow.down.circle")
                                .font(.system(size: 12))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    Button {
                        importVCardOrCSVFile()
                    } label: {
                        Label(L("导入 vCard/CSV"), systemImage: "square.and.arrow.down")
                            .font(.system(size: 12))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    if !viewModel.contacts.isEmpty {
                        Button {
                            exportVCardFile()
                        } label: {
                            Label(L("导出 vCard"), systemImage: "square.and.arrow.up")
                                .font(.system(size: 12))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    if let dismissAction {
                        Button(L("关闭"), action: dismissAction)
                            .keyboardShortcut(.cancelAction)
                    }
                }
            }

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Quick Add Contact Card
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 7) {
                            Image(systemName: "person.badge.plus")
                                .font(.system(size: 13.5))
                                .foregroundStyle(.teal)
                            Text(L("新增 / 更新联系人"))
                                .font(.system(size: 13.5, weight: .bold))
                            Spacer()
                        }

                        HStack(spacing: 10) {
                            TextField(L("姓名 / 称呼"), text: $editName)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 165)
                            TextField(L("邮箱地址 *"), text: $editEmail)
                                .textFieldStyle(.roundedBorder)
                            TextField(L("分组（如：同事、客户）"), text: $editGroup)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 170)
                        }

                        HStack(spacing: 12) {
                            TextField(L("备注（选填）"), text: $editNote)
                                .textFieldStyle(.roundedBorder)
                            Toggle(L("VIP 联系人"), isOn: $editVIP)
                                .toggleStyle(.checkbox)
                                .font(.system(size: 12.5))
                            Button {
                                saveNewContact()
                            } label: {
                                Label(L("保存联系人"), systemImage: "plus.circle.fill")
                                    .font(.system(size: 12.5, weight: .semibold))
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.regular)
                            .disabled(!editEmail.contains("@"))
                        }
                    }
                    .padding(18)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .strokeBorder(UniTheme.hairline, lineWidth: 1)
                    )

                    // Group Filter + Search + Group Send
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 10) {
                            HStack(spacing: 7) {
                                Image(systemName: "magnifyingglass")
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(.tertiary)
                                TextField(L("搜索姓名、邮箱、分组或备注…"), text: $searchText)
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 12.5))
                                if !searchText.isEmpty {
                                    Button {
                                        searchText = ""
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.system(size: 11.5))
                                            .foregroundStyle(.tertiary)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7.5)
                            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .strokeBorder(UniTheme.hairline, lineWidth: 1)
                            )

                            if filteredContacts.count >= 2 {
                                Button {
                                    dismissAction?()
                                    viewModel.openCompose(toContacts: filteredContacts, sendIndividually: true)
                                } label: {
                                    Label(
                                        L("给当前 \(filteredContacts.count) 人分别发送", en: "Send Individually to \(filteredContacts.count)", ja: "現在の \(filteredContacts.count) 人へ個別送信"),
                                        systemImage: "paperplane.circle.fill"
                                    )
                                        .font(.system(size: 12, weight: .semibold))
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                                .help(L("群发单显：每人仅看到自己的邮箱地址"))
                            }
                        }

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 7) {
                                ForEach(allGroups, id: \.self) { g in
                                    let isSel = (selectedGroup == g)
                                    Button {
                                        withAnimation(.easeOut(duration: 0.14)) {
                                            selectedGroup = g
                                        }
                                    } label: {
                                        Text(L(g))
                                            .font(.system(size: 12, weight: isSel ? .semibold : .medium))
                                            .foregroundStyle(isSel ? .white : .secondary)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 5)
                                            .background(isSel ? accentColor : UniTheme.subtleFill, in: Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    // Contacts List
                    if filteredContacts.isEmpty {
                        WorkspaceEmptyCard(
                            icon: "person.crop.circle.badge.plus",
                            tint: .teal,
                            title: searchText.isEmpty
                                ? L("暂无联系人")
                                : L("未找到匹配「\(searchText)」的联系人", en: "No contacts matching \"\(searchText)\"", ja: "「\(searchText)」に一致する連絡先はありません"),
                            subtitle: L("可在上方手动添加，或点击右上角「导入历史往来」 / 「导入 vCard/CSV」一键批量建立通讯录。")
                        )
                    } else {
                        LazyVStack(spacing: 8) {
                            ForEach(filteredContacts) { contact in
                                HStack(spacing: 12) {
                                    SenderAvatarView(
                                        address: contact.asEmailAddress,
                                        accountColor: contact.isVIP ? .orange : accentColor,
                                        size: 36,
                                        showAccountDot: false,
                                        emphasize: contact.isVIP
                                    )

                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(spacing: 7) {
                                            Text(contact.name.isEmpty ? contact.email : contact.name)
                                                .font(.system(size: 13.5, weight: .semibold))
                                            if contact.isVIP {
                                                Text("VIP")
                                                    .font(.system(size: 10, weight: .bold))
                                                    .foregroundStyle(.orange)
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 1.5)
                                                    .background(Color.orange.opacity(0.14), in: Capsule())
                                            }
                                            Text(L(contact.groupName))
                                                .font(.system(size: 10.5, weight: .medium))
                                                .foregroundStyle(.secondary)
                                                .padding(.horizontal, 7)
                                                .padding(.vertical, 1.5)
                                                .background(UniTheme.subtleFill, in: Capsule())
                                        }
                                        HStack(spacing: 6) {
                                            Text(contact.email)
                                                .font(.system(size: 12))
                                                .foregroundStyle(.secondary)
                                            if !contact.note.isEmpty {
                                                Text("· \(contact.note)")
                                                    .font(.system(size: 11.5))
                                                    .foregroundStyle(.tertiary)
                                                    .lineLimit(1)
                                            }
                                        }
                                    }

                                    Spacer()

                                    Button {
                                        dismissAction?()
                                        viewModel.openCompose(toContacts: [contact], sendIndividually: false)
                                    } label: {
                                        Label(L("写信"), systemImage: "square.and.pencil")
                                            .font(.system(size: 12))
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)

                                    Button(role: .destructive) {
                                        Task { await viewModel.deleteContact(contact) }
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.system(size: 12.5))
                                            .foregroundStyle(.secondary)
                                            .frame(width: 28, height: 28)
                                            .background(UniTheme.subtleFill, in: Circle())
                                    }
                                    .buttonStyle(.plain)
                                    .help(L("删除联系人"))
                                }
                                .padding(.horizontal, 15)
                                .padding(.vertical, 11)
                                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(UniTheme.hairline, lineWidth: 1)
                                )
                            }
                        }
                    }
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 22)
                .frame(maxWidth: 960, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
        }
        .background(
            AmbientAuraBackdrop(
                vibe: viewModel.visualVibe,
                auraColor: accentColor
            )
            .allowsHitTesting(false)
        )
    }

    private func saveNewContact() {
        let email = editEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        guard email.contains("@") else { return }
        let trimmedGroup = editGroup.trimmingCharacters(in: .whitespacesAndNewlines)
        let contact = MailContact(
            name: editName.isEmpty ? (email.split(separator: "@").first.map(String.init) ?? email) : editName,
            email: email,
            groupName: trimmedGroup.isEmpty ? L("常用联系人") : trimmedGroup,
            note: editNote,
            isVIP: editVIP
        )
        Task {
            await viewModel.saveContact(contact)
            editName = ""
            editEmail = ""
            editNote = ""
            editVIP = false
        }
    }

    private func importRecentContacts() async {
        let existing = Set(viewModel.contacts.map { $0.email.lowercased() })
        var imported = 0
        for addr in viewModel.recentContacts.prefix(40) {
            let key = addr.address.lowercased()
            if !existing.contains(key) {
                let c = MailContact(name: addr.displayLabel, email: addr.address, groupName: L("历史往来"))
                await viewModel.saveContact(c)
                imported += 1
            }
        }
        viewModel.showBanner(
            imported > 0
                ? L("已导入 \(imported) 位历史往来联系人", en: "Imported \(imported) recent contacts", ja: "履歴から \(imported) 件の連絡先をインポートしました")
                : L("历史联系人已全部在通讯录中"),
            isError: false
        )
    }

    private func importVCardOrCSVFile() {
        let panel = NSOpenPanel()
        panel.title = L("导入通讯录 (.vcf / .csv)")
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        var allowed: [UTType] = [.vCard, .commaSeparatedText]
        if let vcf = UTType(filenameExtension: "vcf") { allowed.append(vcf) }
        if let csv = UTType(filenameExtension: "csv") { allowed.append(csv) }
        panel.allowedContentTypes = allowed
        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            let data = try Data(contentsOf: url)
            let text = String(data: data, encoding: .utf8)
                ?? String(data: data, encoding: .utf16)
                ?? String(data: data, encoding: .isoLatin1)
                ?? ""
            let ext = url.pathExtension.lowercased()
            let parsed = (ext == "vcf" || text.contains("BEGIN:VCARD"))
                ? MailContact.importVCard(text)
                : MailContact.importCSV(text)
            guard !parsed.isEmpty else {
                viewModel.showBanner(L("未在文件中识别到有效的联系人邮箱"), isError: true)
                return
            }
            Task {
                let added = await viewModel.importContacts(parsed)
                if added > 0 {
                    viewModel.showBanner(
                        L("已成功导入 \(added) 位新联系人（共识别 \(parsed.count) 条）", en: "Imported \(added) new contacts (\(parsed.count) found)", ja: "\(added) 件の新しい連絡先をインポートしました（全 \(parsed.count) 件検出）"),
                        isError: false
                    )
                } else {
                    viewModel.showBanner(
                        L("识别到的 \(parsed.count) 位联系人均已存在通讯录中", en: "All \(parsed.count) found contacts already exist", ja: "検出された \(parsed.count) 件の連絡先はすべて登録済みです"),
                        isError: false
                    )
                }
            }
        } catch {
            viewModel.showBanner(
                L("读取通讯录文件失败：\(error.localizedDescription)", en: "Failed to read contacts file: \(error.localizedDescription)", ja: "連絡先ファイルの読み込みに失敗しました：\(error.localizedDescription)"),
                isError: true
            )
        }
    }

    private func exportVCardFile() {
        let vcf = MailContact.exportVCard(contacts: viewModel.contacts)
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "UniMail-Contacts.vcf"
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try vcf.write(to: url, atomically: true, encoding: .utf8)
                viewModel.showBanner(
                    L("已导出 \(viewModel.contacts.count) 位联系人至 vCard 文件", en: "Exported \(viewModel.contacts.count) contacts to vCard", ja: "\(viewModel.contacts.count) 件の連絡先を vCard に書き出しました"),
                    isError: false
                )
            } catch {
                viewModel.showBanner(
                    L("导出失败：\(error.localizedDescription)", en: "Export failed: \(error.localizedDescription)", ja: "書き出しに失敗しました：\(error.localizedDescription)"),
                    isError: true
                )
            }
        }
    }
}

// MARK: - Persistent Scheduled Send Queue View

struct ScheduledSendsView: View {
    @Bindable var viewModel: MailViewModel
    var dismissAction: (() -> Void)? = nil

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let _ = L10n.shared.resolved
        VStack(spacing: 0) {
            WorkspacePageHeader(
                title: L("定时发送队列"),
                subtitle: L(
                    "共 \(viewModel.scheduledSends.count) 封待发送邮件 · 已持久化保存，重启应用不丢失",
                    en: "\(viewModel.scheduledSends.count) scheduled messages · Persisted safely across app restarts",
                    ja: "全 \(viewModel.scheduledSends.count) 件の予約メール · 永続保存されアプリ再起動後も失われません"
                ),
                icon: "clock.badge.checkmark.fill",
                iconTint: .orange,
                vibe: viewModel.visualVibe
            ) {
                HStack(spacing: 8) {
                    Button {
                        viewModel.openCompose()
                    } label: {
                        Label(L("新建定时邮件"), systemImage: "square.and.pencil")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)

                    if let dismissAction {
                        Button(L("关闭"), action: dismissAction)
                            .keyboardShortcut(.cancelAction)
                    }
                }
            }

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if viewModel.scheduledSends.isEmpty {
                        WorkspaceEmptyCard(
                            icon: "clock.badge.checkmark",
                            tint: .orange,
                            title: L("当前没有待发送的定时邮件"),
                            subtitle: L("在写信窗口点击右下角「定时」按钮，即可预约未来任意时间自动发出，支持群发单显与随时撤回修改。")
                        )
                    } else {
                        VStack(spacing: 10) {
                            ForEach(viewModel.scheduledSends) { job in
                                HStack(spacing: 14) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(Color.orange.opacity(0.13))
                                            .frame(width: 42, height: 42)
                                        Image(systemName: "clock.fill")
                                            .font(.system(size: 17))
                                            .foregroundStyle(.orange)
                                    }

                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack(spacing: 7) {
                                            Text(job.subject)
                                                .font(.system(size: 14, weight: .semibold))
                                            if job.draft.sendIndividually && job.draft.to.count > 1 {
                                                Text(L("群发单显"))
                                                    .font(.system(size: 10, weight: .semibold))
                                                    .foregroundStyle(Color.accentColor)
                                                    .padding(.horizontal, 7)
                                                    .padding(.vertical, 2)
                                                    .background(Color.accentColor.opacity(0.12), in: Capsule())
                                            }
                                        }
                                        Text(L("收件人：\(job.recipientSummary)", en: "To: \(job.recipientSummary)", ja: "宛先：\(job.recipientSummary)"))
                                            .font(.system(size: 12))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                        Label(
                                            L("计划发送：\(MailDateFormatter.fullDateTime(job.scheduledAt))", en: "Scheduled: \(MailDateFormatter.fullDateTime(job.scheduledAt))", ja: "送信予定：\(MailDateFormatter.fullDateTime(job.scheduledAt))"),
                                            systemImage: "calendar.badge.clock"
                                        )
                                            .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                                            .foregroundStyle(.orange)
                                    }

                                    Spacer()

                                    Button(L("立即发送")) {
                                        Task { await viewModel.sendScheduledNow(job) }
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .controlSize(.small)

                                    Button(L("取消并编辑")) {
                                        dismissAction?()
                                        Task { await viewModel.cancelScheduledSend(job) }
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                }
                                .padding(16)
                                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                                        .strokeBorder(UniTheme.hairline, lineWidth: 1)
                                )
                            }
                        }
                    }
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 22)
                .frame(maxWidth: 960, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
        }
        .background(
            AmbientAuraBackdrop(
                vibe: viewModel.visualVibe,
                auraColor: viewModel.visualVibe.accentTint(for: colorScheme)
            )
            .allowsHitTesting(false)
        )
    }
}

// MARK: - Shared Refined Empty State Card for Right-Pane Tool Pages

struct WorkspaceEmptyCard: View {
    let icon: String
    let tint: Color
    let title: String
    let subtitle: String

    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(tint.opacity(0.12))
                    .frame(width: 56, height: 56)
                Image(systemName: icon)
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(tint)
            }

            Text(title)
                .font(.system(size: 15, weight: .semibold))

            Text(subtitle)
                .font(.system(size: 12.5))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
                .lineSpacing(3)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 48)
        .padding(.horizontal, 24)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(UniTheme.hairline, lineWidth: 1)
        )
    }
}
