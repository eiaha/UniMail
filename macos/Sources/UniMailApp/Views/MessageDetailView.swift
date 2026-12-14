import SwiftUI
import AppKit
import UniMailCore
#if canImport(Translation)
import Translation
#endif

// MARK: - Message Detail Reader (Column 3 — Clean Unboxed Editorial Canvas + Full Image Rendering)

struct MessageDetailView: View {
    @Bindable var viewModel: MailViewModel
    var standaloneWindowId: UUID? = nil
    var standaloneMessage: MailMessage? = nil
    var isStandaloneLoading: Bool = false
    var standaloneThreadMessages: [MailMessage]? = nil
    var standaloneCorrespondenceMessages: [MailMessage]? = nil
    var standaloneCanGoPrev: Bool = false
    var standaloneCanGoNext: Bool = false
    var onStandalonePrev: (() -> Void)? = nil
    var onStandaloneNext: (() -> Void)? = nil
    var onSelectStandaloneMessage: ((MailMessage) -> Void)? = nil
    var onCloseStandaloneWindow: (() -> Void)? = nil
    @Environment(\.colorScheme) private var colorScheme

    private var isStandaloneWindow: Bool {
        standaloneMessage != nil || onCloseStandaloneWindow != nil
    }

    private var isInKeyWindow: Bool {
        guard let keyWindow = NSApp.keyWindow else { return false }
        if let standaloneWindowId {
            return keyWindow.identifier?.rawValue == standaloneWindowId.uuidString
        }
        return keyWindow === NSApp.mainWindow
    }

    private var activeMessage: MailMessage? {
        standaloneMessage ?? viewModel.selectedMessageDetail
    }

    private var activeIsLoading: Bool {
        isStandaloneWindow ? isStandaloneLoading : viewModel.isLoadingDetail
    }

    private var activeThreadMessages: [MailMessage] {
        standaloneThreadMessages ?? viewModel.relatedThreadMessages
    }

    private var activeCorrespondenceMessages: [MailMessage] {
        standaloneCorrespondenceMessages ?? viewModel.relatedCorrespondenceMessages
    }

    @State private var perMessageAllowRemoteImages = false
    @State private var perMessageForceLightPaper: Bool? = nil
    @State private var showRecipientDetails = false
    @State private var isHeaderCollapsed = false
    @State private var showingTechnicalInfo = false
    @State private var showingRawSource = false
    @State private var showingNoteEditor = false
    @State private var noteDraft = ""
    @State private var pendingUnsubscribe: UnsubscribeTarget? = nil
    @State private var showingSenderCard = false
    @State private var senderHistoryCount: Int? = nil
    @State private var previewingAttachment: MailAttachment? = nil
    @State private var showingInEmailFind = false
    @State private var inEmailFindText = ""
    @State private var inEmailFindTrigger = 0
    @State private var inEmailFindBackwards = false
    @FocusState private var isInEmailFindFocused: Bool
    @State private var collapseQuotedHistory = true
    @State private var showingTranslationPanel = false
    @State private var showingTranslatedView = true
    @State private var translatedLatestText: String? = nil
    @State private var isTranslatingLatest = false
    @State private var translationErrorText: String? = nil
    @State private var translationRequestToken: Int = 0
    @State private var translationTargetIsEnglish = false

    var body: some View {
        let _ = L10n.shared.resolved
        if let message = activeMessage {
            let originAccount = viewModel.account(for: message.accountId)
            let originColor = (originAccount?.color ?? .blue).swiftUIColor
            let shouldLoadImages = viewModel.autoLoadRemoteImages || perMessageAllowRemoteImages
            let smartHighlights = isStandaloneWindow ? viewModel.computeHighlights(for: message) : viewModel.selectedMessageHighlights
            let visibleAttachments = message.attachments.filter { !$0.isInline }
            let imageAttachments = visibleAttachments.filter { $0.mimeType.hasPrefix("image/") && $0.data != nil }
            let fileAttachments = visibleAttachments.filter { !($0.mimeType.hasPrefix("image/") && $0.data != nil) }
            let calendarInvite = CalendarInviteParser.extract(from: message)
            let privacyReport = message.htmlBody.map { HTMLPrivacyInspector.inspectAndSanitize($0) }
            let unsubscribeTarget = UnsubscribeDetector.extractTarget(htmlBody: message.htmlBody, textBody: message.textBody)
            let splitReply = QuotedReplySplitter.latestReplyPlainText(for: message)
            let hasHTMLBody = (message.htmlBody?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
            let hasQuotedHistory = hasHTMLBody
                ? (QuotedReplySplitter.hasHTMLQuotedHistory(message.htmlBody ?? "") || splitReply.hasQuotedHistory)
                : splitReply.hasQuotedHistory
            let effectiveHighlightQuery = viewModel.correspondenceHighlightedQuery.isEmpty
                ? viewModel.searchQuery
                : viewModel.correspondenceHighlightedQuery

            VStack(spacing: 0) {
                // Clean Reader Action Bar (Reply / Reply All / Forward | Archive / Star / Read / Delete / More / Focus)
                HStack(spacing: 8) {
                    HStack(spacing: 6) {
                        if message.folderRole == .drafts {
                            ReaderActionPill(title: L("继续编辑草稿", en: "Resume Draft", ja: "下書きを編集"), systemName: "square.and.pencil", isProminent: true) {
                                viewModel.openDraft(message)
                            }
                        } else {
                            ReaderActionPill(title: L("回复"), systemName: "arrowshape.turn.up.left") {
                                viewModel.openReply(to: message, replyAll: false)
                            }
                            ReaderActionPill(title: L("全部回复"), systemName: "arrowshape.turn.up.left.2") {
                                viewModel.openReply(to: message, replyAll: true)
                            }
                            ReaderActionPill(title: L("转发"), systemName: "arrowshape.turn.up.right") {
                                viewModel.openForward(of: message)
                            }
                        }
                    }

                    Spacer()

                    HStack(spacing: 3) {
                        if message.folderRole != .archive && message.folderRole != .trash {
                            SubtleIconButton(
                                systemName: "archivebox",
                                size: 26,
                                helpText: L("归档邮件 (E)", en: "Archive (E)", ja: "アーカイブ (E)")
                            ) {
                                Task { await viewModel.archiveMessage(message) }
                                onCloseStandaloneWindow?()
                            }
                        }

                        AnimatedStarButton(isStarred: message.isStarred, size: 26) {
                            Task { await viewModel.toggleStarred(message) }
                        }

                        SubtleIconButton(
                            systemName: message.isRead ? "envelope.badge" : "envelope.open",
                            size: 26,
                            helpText: message.isRead ? L("标为未读 (U)", en: "Mark Unread (U)", ja: "未読にする (U)") : L("标为已读 (U)", en: "Mark Read (U)", ja: "既読にする (U)")
                        ) {
                            Task { await viewModel.toggleRead(message) }
                        }

                        SubtleIconButton(
                            systemName: "trash",
                            tint: .secondary,
                            size: 26,
                            helpText: L("删除邮件 (可 ⌘Z 撤销)", en: "Delete (⌘Z to undo)", ja: "削除 (⌘Z で取消)")
                        ) {
                            Task { await viewModel.deleteMessage(message) }
                            onCloseStandaloneWindow?()
                        }

                        Menu {
                            Section(L("正文字号（当前 \(Int((viewModel.readerFontScale * 100).rounded()))%）", en: "Font Size (\(Int((viewModel.readerFontScale * 100).rounded()))%)", ja: "文字サイズ（現在 \(Int((viewModel.readerFontScale * 100).rounded()))%）")) {
                                Button {
                                    viewModel.adjustReaderFontScale(delta: 0.1)
                                } label: {
                                    Label(L("放大字号 (⌘+)", en: "Zoom In (⌘+)", ja: "文字を大きく (⌘+)"), systemImage: "textformat.size.larger")
                                }
                                Button {
                                    viewModel.adjustReaderFontScale(delta: -0.1)
                                } label: {
                                    Label(L("缩小字号 (⌘-)", en: "Zoom Out (⌘-)", ja: "文字を小さく (⌘-)"), systemImage: "textformat.size.smaller")
                                }
                                Button {
                                    viewModel.resetReaderFontScale()
                                } label: {
                                    Label(L("重置默认字号 (⌘0)", en: "Reset Size (⌘0)", ja: "デフォルトに戻す (⌘0)"), systemImage: "arrow.counterclockwise")
                                }
                            }

                            if let html = message.htmlBody {
                                let autoRich = html.localizedCaseInsensitiveContains("<table")
                                    && (html.localizedCaseInsensitiveContains("bgcolor")
                                        || html.localizedCaseInsensitiveContains("background-color")
                                        || html.localizedCaseInsensitiveContains("<style"))
                                let effectiveLightPaper = perMessageForceLightPaper ?? autoRich
                                Section(L("HTML 排版", en: "HTML Rendering", ja: "HTML 表示")) {
                                    Button {
                                        perMessageForceLightPaper = !effectiveLightPaper
                                    } label: {
                                        Label(
                                            effectiveLightPaper ? L("切换为深色自适应", en: "Switch to Adaptive Dark", ja: "ダークモード適応に切替") : L("切换为原始白底纸张", en: "Switch to Original Light Paper", ja: "元の白背景で表示"),
                                            systemImage: effectiveLightPaper ? "moon.stars" : "sun.max"
                                        )
                                    }
                                    Button {
                                        openHTMLInDefaultBrowser(message)
                                    } label: {
                                        Label(L("在浏览器中查看原 HTML", en: "View Original HTML in Browser", ja: "ブラウザで元の HTML を開く"), systemImage: "safari")
                                    }
                                }
                            }

                            Divider()

                            Menu {
                                ForEach(MailLabelColor.allCases) { label in
                                    Button {
                                        Task {
                                            await viewModel.setLabel(message.colorLabel == label ? nil : label, for: message)
                                        }
                                    } label: {
                                        Label(
                                            message.colorLabel == label ? "✓ \(label.localizedName)" : label.localizedName,
                                            systemImage: "tag.fill"
                                        )
                                    }
                                }
                                if message.colorLabel != nil {
                                    Divider()
                                    Button(L("清除颜色标签", en: "Clear Label", ja: "ラベルを解除")) {
                                        Task { await viewModel.setLabel(nil, for: message) }
                                    }
                                }
                            } label: {
                                Label(L("标记颜色标签", en: "Color Label", ja: "カラーラベル"), systemImage: "tag")
                            }

                            Menu {
                                ForEach(SnoozePreset.allCases) { preset in
                                    Button(preset.localizedTitle) {
                                        Task { await viewModel.snoozeMessage(message, until: preset.targetDate()) }
                                    }
                                }
                                if message.snoozeUntil != nil {
                                    Divider()
                                    Button(L("清除待办提醒", en: "Clear Reminder", ja: "リマインダーを解除")) {
                                        Task { await viewModel.snoozeMessage(message, until: nil) }
                                    }
                                }
                            } label: {
                                Label(L("稍后提醒 (Snooze)", en: "Snooze", ja: "スヌーズ"), systemImage: "bell.badge")
                            }

                            let moveTargets = (viewModel.foldersByAccount[message.accountId] ?? []).filter { $0.id != message.folderId }
                            if !moveTargets.isEmpty {
                                Menu {
                                    ForEach(moveTargets) { dest in
                                        Button {
                                            Task { await viewModel.moveMessage(message, to: dest) }
                                        } label: {
                                            Label(dest.displayName, systemImage: dest.role.sfSymbol)
                                        }
                                    }
                                } label: {
                                    Label(L("移动到文件夹", en: "Move to Folder", ja: "フォルダへ移動"), systemImage: "folder")
                                }
                            }

                            Button {
                                showingInEmailFind = true
                                isInEmailFindFocused = true
                            } label: {
                                Label(L("在正文中查找 (⌘⌥F)", en: "Find in Message (⌘⌥F)", ja: "本文を検索 (⌘⌥F)"), systemImage: "magnifyingglass")
                            }

                            Button {
                                noteDraft = message.privateNote ?? ""
                                showingNoteEditor = true
                            } label: {
                                Label(
                                    (message.privateNote?.isEmpty == false) ? L("编辑私人备注", en: "Edit Private Note", ja: "メモを編集") : L("添加私人备注", en: "Add Private Note", ja: "メモを追加"),
                                    systemImage: "note.text"
                                )
                            }

                            Button {
                                viewModel.openForwardAsAttachment(of: message)
                            } label: {
                                Label(L("作为 .eml 附件转发", en: "Forward as .eml Attachment", ja: ".eml 添付で転送"), systemImage: "paperclip")
                            }

                            Button {
                                viewModel.exportMessageToEML(message)
                            } label: {
                                Label(L("导出为 .eml 邮件文件", en: "Export as .eml File", ja: ".eml ファイルに書き出す"), systemImage: "square.and.arrow.down")
                            }

                            Button {
                                Task {
                                    let contact = MailContact(name: message.from.displayLabel, email: message.from.address)
                                    await viewModel.saveContact(contact)
                                }
                            } label: {
                                Label(L("将发件人存入通讯录", en: "Add Sender to Contacts", ja: "差出人を連絡先に追加"), systemImage: "person.badge.plus")
                            }

                            Button {
                                let plain = message.textBody ?? MIMEParser.stripHTML(message.htmlBody ?? message.snippet)
                                viewModel.copyToClipboard(plain, label: L("邮件正文", en: "Email Body", ja: "メール本文"))
                            } label: {
                                Label(L("复制邮件纯文本", en: "Copy Plain Text", ja: "テキストをコピー"), systemImage: "doc.on.doc")
                            }

                            Button {
                                printCurrentMessage(message)
                            } label: {
                                Label(L("打印 / 导出 PDF (⌘P)", en: "Print / Save PDF (⌘P)", ja: "印刷 / PDF 書き出し (⌘P)"), systemImage: "printer")
                            }

                            Button {
                                showingTechnicalInfo = true
                            } label: {
                                Label(L("查看邮件技术信息", en: "Message Info & Headers", ja: "技術情報・ヘッダーを見る"), systemImage: "info.circle")
                            }

                            Button {
                                showingRawSource = true
                            } label: {
                                Label(L("查看邮件原始源码 (MIME)", en: "View Raw Source (MIME)", ja: "元のソース (MIME) を表示"), systemImage: "chevron.left.forwardslash.chevron.right")
                            }

                            Divider()

                            Button {
                                viewModel.filterBySender(message.from.address)
                            } label: {
                                Label(L("筛选此发件人的全部邮件", en: "Filter All Mail from Sender", ja: "この差出人のメールを絞り込む"), systemImage: "line.3.horizontal.decrease.circle")
                            }

                            Menu {
                                Button(role: .destructive) {
                                    Task { await viewModel.blockSender(message, entireDomain: false) }
                                } label: {
                                    Label(L("拒收此发件人 (\(message.from.address))", en: "Block Sender (\(message.from.address))", ja: "この差出人を拒否 (\(message.from.address))"), systemImage: "hand.raised")
                                }
                                if let domain = message.from.address.split(separator: "@").last {
                                    Button(role: .destructive) {
                                        Task { await viewModel.blockSender(message, entireDomain: true) }
                                    } label: {
                                        Label(L("拒收整个域名 (@\(domain))", en: "Block Domain (@\(domain))", ja: "ドメイン全体を拒否 (@\(domain))"), systemImage: "nosign")
                                    }
                                }
                            } label: {
                                Label(L("拉黑 / 拒收发件人", en: "Block Sender", ja: "差出人を拒否"), systemImage: "hand.raised.slash")
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(.secondary)
                                .frame(width: 26, height: 26)
                        }
                        .menuStyle(.borderlessButton)
                        .menuIndicator(.hidden)
                        .frame(width: 26, height: 26)
                        .help(L("字号缩放、排版切换与更多操作", en: "Font size, rendering & more actions", ja: "文字サイズ・表示切替・その他"))

                        if isStandaloneWindow {
                            Divider().frame(height: 14).padding(.horizontal, 3)

                            SubtleIconButton(
                                systemName: "chevron.up",
                                size: 26,
                                helpText: L("上一封邮件 (⌘↑)", en: "Previous Message (⌘↑)", ja: "前のメール (⌘↑)")
                            ) {
                                onStandalonePrev?()
                            }
                            .disabled(!standaloneCanGoPrev)
                            .opacity(standaloneCanGoPrev ? 1 : 0.35)
                            .keyboardShortcut(.upArrow, modifiers: .command)

                            SubtleIconButton(
                                systemName: "chevron.down",
                                size: 26,
                                helpText: L("下一封邮件 (⌘↓)", en: "Next Message (⌘↓)", ja: "次のメール (⌘↓)")
                            ) {
                                onStandaloneNext?()
                            }
                            .disabled(!standaloneCanGoNext)
                            .opacity(standaloneCanGoNext ? 1 : 0.35)
                            .keyboardShortcut(.downArrow, modifiers: .command)
                        } else {
                            Divider().frame(height: 14).padding(.horizontal, 3)

                            SubtleIconButton(
                                systemName: "macwindow.badge.plus",
                                size: 26,
                                helpText: L("在独立窗口打开此邮件 (⌘⇧O)", en: "Open in New Window (⌘⇧O)", ja: "別ウィンドウで開く (⌘⇧O)")
                            ) {
                                viewModel.openMessageInStandaloneWindow(message)
                            }

                            SubtleIconButton(
                                systemName: viewModel.isZenFocusMode
                                    ? "arrow.down.right.and.arrow.up.left"
                                    : "arrow.up.left.and.arrow.down.right",
                                activeTint: originColor,
                                isActive: viewModel.isZenFocusMode,
                                size: 26,
                                helpText: viewModel.isZenFocusMode ? L("退出沉浸专注阅读 (⌘\\)", en: "Exit Focus Mode (⌘\\)", ja: "集中モードを終了 (⌘\\)") : L("进入沉浸专注阅读 (⌘\\)", en: "Enter Focus Mode (⌘\\)", ja: "集中モードに入る (⌘\\)")
                            ) {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.84)) {
                                    viewModel.isZenFocusMode.toggle()
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .background(viewModel.visualVibe.chromeFill(for: colorScheme))

                Divider()

                // Sleek In-Email Find Bar (⌘⌥F)
                if showingInEmailFind {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                        TextField(L("在当前邮件正文中查找关键词…", en: "Find inside this message…", ja: "このメール本文内を検索…"), text: $inEmailFindText)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12.5))
                            .focused($isInEmailFindFocused)
                            .onSubmit {
                                inEmailFindBackwards = false
                                inEmailFindTrigger += 1
                            }
                        Button {
                            inEmailFindBackwards = true
                            inEmailFindTrigger += 1
                        } label: {
                            Image(systemName: "chevron.up")
                                .font(.system(size: 10.5, weight: .semibold))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                        .disabled(inEmailFindText.trimmingCharacters(in: .whitespaces).isEmpty)
                        .help(L("上一个匹配", en: "Previous match", ja: "前の一致"))

                        Button {
                            inEmailFindBackwards = false
                            inEmailFindTrigger += 1
                        } label: {
                            Image(systemName: "chevron.down")
                                .font(.system(size: 10.5, weight: .semibold))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                        .disabled(inEmailFindText.trimmingCharacters(in: .whitespaces).isEmpty)
                        .help(L("下一个匹配 (Enter)", en: "Next match (Enter)", ja: "次の一致 (Enter)"))

                        Button {
                            showingInEmailFind = false
                            inEmailFindText = ""
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .keyboardShortcut(.escape, modifiers: [])
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 6)
                    .background(UniTheme.elevatedSurface)
                    Divider()
                }

                // Seamless Edge-to-Edge Editorial Canvas
                ZStack {
                    // Rich themed backdrop + distinctive ambient atmosphere
                    AmbientAuraBackdrop(vibe: viewModel.visualVibe, auraColor: originColor)
                        .allowsHitTesting(false)

                    HStack(spacing: 0) {
                        if !isStandaloneWindow && viewModel.isZenFocusMode {
                            FloatingNavChevron(
                                systemName: "chevron.left",
                                isEnabled: viewModel.canSelectPreviousMessage,
                                helpText: "上一封邮件 (⌘↑)"
                            ) {
                                Task { await viewModel.selectAdjacentMessage(offset: -1) }
                            }
                            .padding(.leading, 16)
                        }

                        VStack(spacing: 0) {
                            // Centered Generous Header (with 1-click compact collapse for small screens)
                            VStack(alignment: .leading, spacing: isHeaderCollapsed ? 0 : 12) {
                                if isHeaderCollapsed {
                                    HStack(spacing: 8) {
                                        Circle()
                                            .fill(originColor)
                                            .frame(width: 7, height: 7)
                                        Text(message.from.displayLabel)
                                            .font(.system(size: 12.5, weight: .semibold))
                                            .lineLimit(1)
                                        Text("·")
                                            .foregroundStyle(.quaternary)
                                        Text(message.subject)
                                            .font(.system(size: 12.5, weight: .medium))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                        Spacer()
                                        if !visibleAttachments.isEmpty {
                                            Label("\(visibleAttachments.count)", systemImage: "paperclip")
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                        }
                                        Text(MailDateFormatter.shortRelative(message.date))
                                            .font(.system(size: 11).monospacedDigit())
                                            .foregroundStyle(.tertiary)
                                        Button {
                                            withAnimation(.easeInOut(duration: 0.16)) {
                                                isHeaderCollapsed = false
                                            }
                                        } label: {
                                            Image(systemName: "chevron.down")
                                                .font(.system(size: 10, weight: .semibold))
                                                .foregroundStyle(.secondary)
                                                .frame(width: 22, height: 22)
                                                .background(UniTheme.subtleFill, in: Circle())
                                        }
                                        .buttonStyle(.plain)
                                        .help("展开邮件头部与附件")
                                    }
                                } else {
                                if let account = originAccount {
                                    let disambiguatedAccount = viewModel.disambiguatedLabel(for: account)
                                    HStack(spacing: 6) {
                                        Circle()
                                            .fill(originColor)
                                            .frame(width: 7, height: 7)
                                        Text(disambiguatedAccount)
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .foregroundStyle(.secondary)
                                        if disambiguatedAccount.caseInsensitiveCompare(account.emailAddress) != .orderedSame {
                                            Text("·")
                                                .foregroundStyle(.quaternary)
                                            Text(account.emailAddress)
                                                .font(.system(size: 11.5, design: viewModel.visualVibe == .cyberMono ? .monospaced : .default))
                                                .foregroundStyle(.tertiary)
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                        Text(MailDateFormatter.fullDateTime(message.date))
                                            .font(.system(size: 11.5).monospacedDigit())
                                            .foregroundStyle(.tertiary)
                                        Button {
                                            withAnimation(.easeInOut(duration: 0.16)) {
                                                isHeaderCollapsed = true
                                            }
                                        } label: {
                                            Image(systemName: "chevron.up")
                                                .font(.system(size: 10, weight: .semibold))
                                                .foregroundStyle(.tertiary)
                                                .frame(width: 20, height: 20)
                                        }
                                        .buttonStyle(.plain)
                                        .help("收起邮件头部，扩大正文阅读区域")
                                    }
                                }

                                Text(message.subject)
                                    .font(.system(size: 21, weight: .bold, design: viewModel.visualVibe.headlineFontDesign))
                                    .tracking(-0.3)
                                    .lineSpacing(3)
                                    .textSelection(.enabled)

                                if message.colorLabel != nil || message.snoozeUntil != nil {
                                    HStack(spacing: 8) {
                                        if let label = message.colorLabel {
                                            HStack(spacing: 5) {
                                                Circle()
                                                    .fill(label.swiftUIColor)
                                                    .frame(width: 7, height: 7)
                                                Text(label.localizedName)
                                                    .font(.system(size: 11.5, weight: .semibold))
                                                    .foregroundStyle(label.swiftUIColor)
                                                Button {
                                                    Task { await viewModel.setLabel(nil, for: message) }
                                                } label: {
                                                    Image(systemName: "xmark")
                                                        .font(.system(size: 8.5, weight: .bold))
                                                        .foregroundStyle(label.swiftUIColor.opacity(0.7))
                                                }
                                                .buttonStyle(.plain)
                                                .help(L("清除颜色标签", en: "Clear Label", ja: "ラベルを解除"))
                                            }
                                            .padding(.horizontal, 9)
                                            .padding(.vertical, 3.5)
                                            .background(label.swiftUIColor.opacity(0.13), in: Capsule())
                                        }

                                        if let snooze = message.snoozeUntil {
                                            HStack(spacing: 5) {
                                                Image(systemName: "bell.badge.fill")
                                                    .font(.system(size: 10.5))
                                                    .foregroundStyle(.orange)
                                                Text(L("稍后提醒：\(MailDateFormatter.fullDateTime(snooze))", en: "Snoozed: \(MailDateFormatter.fullDateTime(snooze))", ja: "スヌーズ：\(MailDateFormatter.fullDateTime(snooze))"))
                                                    .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                                                    .foregroundStyle(.orange)
                                                Button {
                                                    Task { await viewModel.snoozeMessage(message, until: nil) }
                                                } label: {
                                                    Image(systemName: "xmark")
                                                        .font(.system(size: 8.5, weight: .bold))
                                                        .foregroundStyle(Color.orange.opacity(0.75))
                                                }
                                                .buttonStyle(.plain)
                                                .help(L("清除待办提醒", en: "Clear Reminder", ja: "リマインダーを解除"))
                                            }
                                            .padding(.horizontal, 9)
                                            .padding(.vertical, 3.5)
                                            .background(Color.orange.opacity(0.12), in: Capsule())
                                        }
                                    }
                                }

                                // Private Sticky Note Card (Local-Only Email Note)
                                if showingNoteEditor {
                                    VStack(alignment: .leading, spacing: 8) {
                                        HStack {
                                            Label(L("私人邮件备注（仅本地可见）", en: "Private Note (Local Only)", ja: "プライベートメモ（ローカル専用）"), systemImage: "note.text")
                                                .font(.system(size: 11.5, weight: .semibold))
                                                .foregroundStyle(.orange)
                                            Spacer()
                                            if message.privateNote != nil {
                                                Button(L("清空"), role: .destructive) {
                                                    noteDraft = ""
                                                    showingNoteEditor = false
                                                    Task { await viewModel.saveNote(nil, for: message) }
                                                }
                                                .buttonStyle(.plain)
                                                .font(.caption)
                                                .foregroundStyle(.red)
                                            }
                                            Button(L("取消")) {
                                                showingNoteEditor = false
                                            }
                                            .buttonStyle(.plain)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            Button(L("保存备注", en: "Save Note", ja: "メモを保存")) {
                                                let textToSave = noteDraft
                                                showingNoteEditor = false
                                                Task { await viewModel.saveNote(textToSave, for: message) }
                                            }
                                            .buttonStyle(.borderedProminent)
                                            .controlSize(.mini)
                                        }
                                        TextEditor(text: $noteDraft)
                                            .font(.system(size: 12.5))
                                            .frame(height: 62)
                                            .padding(4)
                                            .background(UniTheme.paperSurface, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                                            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color.orange.opacity(0.35), lineWidth: 1))
                                    }
                                    .padding(10)
                                    .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Color.orange.opacity(0.28), lineWidth: 1))
                                } else if let existingNote = message.privateNote, !existingNote.isEmpty {
                                    HStack(alignment: .top, spacing: 8) {
                                        Image(systemName: "note.text")
                                            .font(.system(size: 12))
                                            .foregroundStyle(.orange)
                                            .padding(.top, 2)
                                        Text(existingNote)
                                            .font(.system(size: 12.5))
                                            .foregroundStyle(.primary.opacity(0.9))
                                            .textSelection(.enabled)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                        Button("编辑") {
                                            noteDraft = existingNote
                                            showingNoteEditor = true
                                        }
                                        .buttonStyle(.plain)
                                        .font(.caption)
                                        .foregroundStyle(.orange)
                                    }
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 8)
                                    .background(Color.orange.opacity(0.09), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.orange.opacity(0.25), lineWidth: 1))
                                }

                                // Smart 1-Click Copy & Correspondence Search Pills (OTP, Express Tracking, Ticket/Case, Receipt/Order, Amounts — #13)
                                if !smartHighlights.isEmpty {
                                    ScrollView(.horizontal, showsIndicators: false) {
                                        HStack(spacing: 8) {
                                            ForEach(smartHighlights) { item in
                                                SmartHighlightPill(
                                                    highlight: item,
                                                    onSearchCorrespondence: item.isSearchable ? { query in
                                                        viewModel.searchRelatedCorrespondence(for: query)
                                                    } : nil
                                                ) { val, label in
                                                    viewModel.copyToClipboard(val, label: label)
                                                }
                                            }
                                        }
                                    }
                                }

                                // Sender Row (Click avatar or name for Interactive Sender Card Popover)
                                HStack(alignment: .center, spacing: 12) {
                                    Button {
                                        showingSenderCard.toggle()
                                        Task {
                                            senderHistoryCount = await viewModel.countMessagesFromSender(message.from.address)
                                        }
                                    } label: {
                                        SenderAvatarView(
                                            address: message.from,
                                            accountColor: originColor,
                                            size: 38,
                                            showAccountDot: false,
                                            emphasize: !message.isRead
                                        )
                                    }
                                    .buttonStyle(.plain)
                                    .help("点击查看发件人名片与往来邮件")
                                    .popover(isPresented: $showingSenderCard, arrowEdge: .bottom) {
                                        let savedContact = viewModel.contact(forEmail: message.from.address)
                                        VStack(alignment: .leading, spacing: 12) {
                                            HStack(spacing: 11) {
                                                SenderAvatarView(
                                                    address: message.from,
                                                    accountColor: originColor,
                                                    size: 42,
                                                    showAccountDot: false,
                                                    emphasize: true
                                                )
                                                VStack(alignment: .leading, spacing: 2) {
                                                    HStack(spacing: 5) {
                                                        Text(message.from.displayLabel)
                                                            .font(.system(size: 14, weight: .bold))
                                                            .lineLimit(1)
                                                        if savedContact?.isVIP == true {
                                                            Text("VIP")
                                                                .font(.system(size: 9.5, weight: .bold))
                                                                .foregroundStyle(.orange)
                                                                .padding(.horizontal, 5)
                                                                .padding(.vertical, 1)
                                                                .background(Color.orange.opacity(0.14), in: Capsule())
                                                        }
                                                    }
                                                    Text(message.from.address)
                                                        .font(.system(size: 11.5, design: .monospaced))
                                                        .foregroundStyle(.secondary)
                                                        .textSelection(.enabled)
                                                    if let count = senderHistoryCount {
                                                        Text("本地共 \(count) 封往来邮件")
                                                            .font(.system(size: 11))
                                                            .foregroundStyle(.tertiary)
                                                    }
                                                }
                                            }

                                            Divider()

                                            VStack(spacing: 6) {
                                                Button {
                                                    showingSenderCard = false
                                                    viewModel.filterBySender(message.from.address)
                                                } label: {
                                                    Label("查看与 TA 的全部往来邮件", systemImage: "line.3.horizontal.decrease.circle")
                                                        .frame(maxWidth: .infinity, alignment: .leading)
                                                }
                                                .buttonStyle(.bordered)
                                                .controlSize(.small)

                                                HStack(spacing: 6) {
                                                    Button {
                                                        showingSenderCard = false
                                                        viewModel.presentCompose(ComposeContext(
                                                            defaultAccountId: message.accountId,
                                                            initialTo: message.from.formattedRFC5322,
                                                            title: "写信给 \(message.from.displayLabel)"
                                                        ))
                                                    } label: {
                                                        Label("写信", systemImage: "square.and.pencil")
                                                            .frame(maxWidth: .infinity)
                                                    }
                                                    .buttonStyle(.borderedProminent)
                                                    .controlSize(.small)

                                                    Button {
                                                        showingSenderCard = false
                                                        viewModel.copyToClipboard(message.from.address, label: "发件人邮箱")
                                                    } label: {
                                                        Label("复制", systemImage: "doc.on.doc")
                                                            .frame(maxWidth: .infinity)
                                                    }
                                                    .buttonStyle(.bordered)
                                                    .controlSize(.small)
                                                }

                                                HStack(spacing: 6) {
                                                    Button {
                                                        Task { await viewModel.toggleVIP(for: message.from) }
                                                    } label: {
                                                        Label(
                                                            savedContact?.isVIP == true ? "取消 VIP" : "设为 VIP 联系人",
                                                            systemImage: savedContact?.isVIP == true ? "star.slash" : "star.fill"
                                                        )
                                                        .frame(maxWidth: .infinity)
                                                    }
                                                    .buttonStyle(.bordered)
                                                    .controlSize(.small)

                                                    Button(role: .destructive) {
                                                        showingSenderCard = false
                                                        Task { await viewModel.blockSender(message, entireDomain: false) }
                                                    } label: {
                                                        Label("拒收", systemImage: "hand.raised")
                                                    }
                                                    .buttonStyle(.bordered)
                                                    .controlSize(.small)
                                                }
                                            }
                                        }
                                        .padding(14)
                                        .frame(width: 290)
                                    }

                                    VStack(alignment: .leading, spacing: 2.5) {
                                        HStack(spacing: 6) {
                                            Text(message.from.displayLabel)
                                                .font(.system(size: 14, weight: .semibold))
                                                .textSelection(.enabled)
                                            if viewModel.contact(forEmail: message.from.address)?.isVIP == true {
                                                Text("VIP")
                                                    .font(.system(size: 9.5, weight: .bold))
                                                    .foregroundStyle(.orange)
                                                    .padding(.horizontal, 5)
                                                    .padding(.vertical, 1)
                                                    .background(Color.orange.opacity(0.14), in: Capsule())
                                            }
                                            Text("<\(message.from.address)>")
                                                .font(.system(size: 12))
                                                .foregroundStyle(.tertiary)
                                                .textSelection(.enabled)
                                        }

                                        HStack(spacing: 6) {
                                            if !message.to.isEmpty {
                                                Text(L("收件人：\(message.to.map(\.displayLabel).joined(separator: "、"))", en: "To: \(message.to.map(\.displayLabel).joined(separator: ", "))", ja: "宛先：\(message.to.map(\.displayLabel).joined(separator: "、"))"))
                                                    .font(.system(size: 12))
                                                    .foregroundStyle(.secondary)
                                                    .lineLimit(1)
                                            }
                                            if !message.cc.isEmpty || message.to.count > 1 {
                                                Button(showRecipientDetails ? L("收起") : L("更多")) {
                                                    withAnimation(.easeInOut(duration: 0.16)) {
                                                        showRecipientDetails.toggle()
                                                    }
                                                }
                                                .buttonStyle(.link)
                                                .font(.caption)
                                            }
                                        }
                                    }

                                    Spacer()

                                    // Quiet Privacy Shield & 1-Click Unsubscribe Pills
                                    HStack(spacing: 6) {
                                        if let report = privacyReport, report.blockedCount > 0 {
                                            let domainTip = report.blockedDomains.isEmpty
                                                ? L("已自动剥离 \(report.blockedCount) 个隐藏追踪像素，正文图片正常显示", en: "Stripped \(report.blockedCount) hidden tracking pixels while keeping content images intact", ja: "隠しトラッキングピクセル \(report.blockedCount) 件を除去しました")
                                                : L("已拦截 \(report.blockedCount) 个追踪像素（\(report.blockedDomains.prefix(3).joined(separator: ", "))）", en: "Blocked \(report.blockedCount) trackers (\(report.blockedDomains.prefix(3).joined(separator: ", ")))", ja: "トラッカー \(report.blockedCount) 件を遮断（\(report.blockedDomains.prefix(3).joined(separator: ", "))）")
                                            HStack(spacing: 3.5) {
                                                Image(systemName: viewModel.stripTrackingPixels ? "checkmark.shield.fill" : "shield.slash")
                                                    .font(.system(size: 10.5))
                                                Text(viewModel.stripTrackingPixels ? L("已防追踪 (\(report.blockedCount))", en: "Protected (\(report.blockedCount))", ja: "遮断済 (\(report.blockedCount))") : L("含追踪 (\(report.blockedCount))", en: "Trackers (\(report.blockedCount))", ja: "追跡あり (\(report.blockedCount))"))
                                                    .font(.system(size: 10.5, weight: .medium))
                                            }
                                            .foregroundStyle(viewModel.stripTrackingPixels ? Color.green : Color.orange)
                                            .padding(.horizontal, 7.5)
                                            .padding(.vertical, 3.5)
                                            .background(
                                                (viewModel.stripTrackingPixels ? Color.green : Color.orange).opacity(0.11),
                                                in: Capsule()
                                            )
                                            .help(domainTip)
                                        }

                                        if let unsub = unsubscribeTarget {
                                            Button {
                                                pendingUnsubscribe = unsub
                                            } label: {
                                                Label(L("退订", en: "Unsubscribe", ja: "配信停止"), systemImage: "envelope.badge.shield.half.filled")
                                                    .font(.system(size: 11, weight: .medium))
                                                    .foregroundStyle(.secondary)
                                                    .padding(.horizontal, 8)
                                                    .padding(.vertical, 3.5)
                                                    .background(UniTheme.subtleFill, in: Capsule())
                                                    .overlay(Capsule().strokeBorder(UniTheme.hairline, lineWidth: 1))
                                            }
                                            .buttonStyle(.plain)
                                            .help(L("检测到订阅退订入口：\(unsub.hostDisplay)", en: "Unsubscribe link detected: \(unsub.hostDisplay)", ja: "配信停止リンクを検出：\(unsub.hostDisplay)"))
                                        }
                                    }
                                }

                                if showRecipientDetails {
                                    VStack(alignment: .leading, spacing: 5) {
                                        detailMetaRow(L("发件人", en: "From", ja: "差出人"), "\(message.from.displayLabel) <\(message.from.address)>")
                                        if !message.to.isEmpty {
                                            detailMetaRow(L("收件人", en: "To", ja: "宛先"), message.to.map { "\($0.displayLabel) <\($0.address)>" }.joined(separator: ", "))
                                        }
                                        if !message.cc.isEmpty {
                                            detailMetaRow(L("抄送", en: "Cc", ja: "CC"), message.cc.map { "\($0.displayLabel) <\($0.address)>" }.joined(separator: ", "))
                                        }
                                    }
                                    .padding(11)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(UniTheme.subtleFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                }

                                // Incoming Read Receipt Request Bar (Disposition-Notification-To)
                                if let receiptAddr = message.readReceiptTo, !receiptAddr.isEmpty, !message.readReceiptSent {
                                    HStack(spacing: 9) {
                                        Image(systemName: "checkmark.message.fill")
                                            .font(.system(size: 13))
                                            .foregroundStyle(Color.accentColor)
                                        Text(L("发件人请求「已读回执」（\(receiptAddr)）", en: "Sender requested a Read Receipt (\(receiptAddr))", ja: "差出人が開封確認を要求しています（\(receiptAddr)）"))
                                            .font(.system(size: 12, weight: .medium))
                                            .lineLimit(1)
                                        Spacer()
                                        Button(L("忽略")) {
                                            Task { await viewModel.dismissReadReceipt(for: message) }
                                        }
                                        .buttonStyle(.bordered)
                                        .controlSize(.mini)
                                        Button(L("发送已读回执", en: "Send Receipt", ja: "開封確認を送信")) {
                                            Task { await viewModel.sendReadReceipt(for: message) }
                                        }
                                        .buttonStyle(.borderedProminent)
                                        .controlSize(.mini)
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                                            .strokeBorder(Color.accentColor.opacity(0.24), lineWidth: 1)
                                    )
                                }

                                // Smart Calendar Invite (.ics) Card
                                if let invite = calendarInvite {
                                    CalendarInviteCard(invite: invite) {
                                        if importCalendarInviteToMacOS(invite) {
                                            viewModel.showBanner("已调用 macOS 日历打开会议邀请「\(invite.summary)」", isError: false)
                                        } else {
                                            viewModel.showBanner("无法调用 macOS 日历打开该 .ics 文件", isError: true)
                                        }
                                    }
                                }

                                // Visual Image Attachment Thumbnails (Click to preview in lightbox, hover icon to save directly!)
                                if !visibleAttachments.isEmpty {
                                    if visibleAttachments.count >= 2 {
                                        HStack {
                                            Label(L("共 \(visibleAttachments.count) 个附件", en: "\(visibleAttachments.count) Attachments", ja: "添付ファイル \(visibleAttachments.count) 件"), systemImage: "paperclip")
                                                .font(.system(size: 11.5, weight: .medium))
                                                .foregroundStyle(.secondary)
                                            Spacer()
                                            Button {
                                                saveAllAttachments(visibleAttachments)
                                            } label: {
                                                Label(L("全部保存", en: "Save All", ja: "すべて保存"), systemImage: "folder.badge.plus")
                                                    .font(.system(size: 11.5, weight: .medium))
                                            }
                                            .buttonStyle(.bordered)
                                            .controlSize(.mini)
                                        }
                                    }
                                }

                                if !imageAttachments.isEmpty {
                                    ScrollView(.horizontal, showsIndicators: false) {
                                        HStack(spacing: 10) {
                                            ForEach(imageAttachments) { att in
                                                ImageAttachmentThumb(
                                                    attachment: att,
                                                    onPreview: { previewingAttachment = att },
                                                    onSave: { saveAttachment(att) }
                                                )
                                            }
                                        }
                                    }
                                }

                                // File Attachments Strip
                                if !fileAttachments.isEmpty {
                                    ScrollView(.horizontal, showsIndicators: false) {
                                        HStack(spacing: 8) {
                                            ForEach(fileAttachments) { att in
                                                AttachmentCardButton(
                                                    attachment: att,
                                                    onSave: { saveAttachment(att) },
                                                    onOpen: { openAttachmentInDefaultApp(att) }
                                                )
                                            }
                                        }
                                    }
                                }

                                // Optional Remote Image Banner (only shown when user disabled auto-load)
                                if let html = message.htmlBody,
                                   !shouldLoadImages,
                                   html.localizedCaseInsensitiveContains("<img") {
                                    HStack(spacing: 8) {
                                        Image(systemName: "photo.badge.exclamationmark")
                                            .foregroundStyle(originColor)
                                        Text(L("已按隐私设置暂停加载外部图片。", en: "Remote images paused for privacy.", ja: "プライバシー保護のため外部画像を非表示にしています。"))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                        Spacer()
                                        Button(L("加载本封图片", en: "Load Images", ja: "画像を読み込む")) {
                                            perMessageAllowRemoteImages = true
                                        }
                                        .buttonStyle(.bordered)
                                        .controlSize(.mini)
                                    }
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 6.5)
                                    .background(originColor.opacity(0.07), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                }
                                }
                            }
                            .frame(maxWidth: 880, alignment: .leading)
                            .padding(.horizontal, 28)
                            .padding(.top, isHeaderCollapsed ? 10 : 18)
                            .padding(.bottom, isHeaderCollapsed ? 10 : 14)

                            Rectangle()
                                .fill(UniTheme.hairline)
                                .frame(height: 1)
                                .frame(maxWidth: 880)
                                .padding(.horizontal, 28)

                            // Calm Reader Utility Strip: Collapse Historical Quote, Translate Latest Reply Only (#12), Quick Correspondence Jump (#09)
                            if !activeIsLoading && (hasQuotedHistory || !splitReply.latestReply.isEmpty || activeThreadMessages.count > 1 || activeCorrespondenceMessages.count > 1) {
                                HStack(spacing: 8) {
                                    if hasQuotedHistory {
                                        Button {
                                            withAnimation(.easeInOut(duration: 0.16)) {
                                                collapseQuotedHistory.toggle()
                                            }
                                        } label: {
                                            HStack(spacing: 4) {
                                                Image(systemName: collapseQuotedHistory ? "text.append" : "rectangle.compress.vertical")
                                                    .font(.system(size: 10, weight: .semibold))
                                                Text(collapseQuotedHistory
                                                     ? L("已折叠历史引用 · 展开全部", en: "Quotes Collapsed · Show All", ja: "引用を折りたたみ中・すべて表示")
                                                     : L("收起历史引用", en: "Collapse Quotes", ja: "引用を折りたたむ"))
                                                    .font(.system(size: 11, weight: .medium))
                                            }
                                            .foregroundStyle(collapseQuotedHistory ? originColor : .secondary)
                                            .padding(.horizontal, 9)
                                            .padding(.vertical, 3.5)
                                            .background(
                                                (collapseQuotedHistory ? originColor.opacity(0.10) : UniTheme.subtleFill),
                                                in: Capsule()
                                            )
                                        }
                                        .buttonStyle(.plain)
                                        .help(L("仅聚焦最新回复或展开历史引用正文", en: "Toggle historical quoted replies", ja: "過去の引用文の表示を切り替え"))
                                    }

                                    if !splitReply.latestReply.isEmpty {
                                        Button {
                                            if showingTranslationPanel {
                                                withAnimation(.easeInOut(duration: 0.16)) {
                                                    showingTranslatedView.toggle()
                                                }
                                            } else {
                                                triggerLatestReplyTranslation(latestReply: splitReply.latestReply)
                                            }
                                        } label: {
                                            HStack(spacing: 4) {
                                                Image(systemName: "translate")
                                                    .font(.system(size: 10, weight: .semibold))
                                                Text(
                                                    showingTranslationPanel
                                                        ? (showingTranslatedView ? L("查看原文", en: "Show Original", ja: "原文を表示") : L("查看最新回复译文", en: "Show Translation", ja: "訳文を表示"))
                                                        : L("翻译最新回复", en: "Translate Latest Reply", ja: "最新返信を翻訳")
                                                )
                                                .font(.system(size: 11, weight: .medium))
                                            }
                                            .foregroundStyle(showingTranslationPanel ? Color.accentColor : .secondary)
                                            .padding(.horizontal, 9)
                                            .padding(.vertical, 3.5)
                                            .background(
                                                (showingTranslationPanel ? Color.accentColor.opacity(0.11) : UniTheme.subtleFill),
                                                in: Capsule()
                                            )
                                        }
                                        .buttonStyle(.plain)
                                        .help(L("仅翻译最新一轮回复，不包含历史引用，支持原文/译文切换", en: "Translates only the latest reply without quoted history", ja: "引用を除いた最新の返信のみを翻訳します"))
                                    }

                                    Spacer()

                                    if activeThreadMessages.count > 1 || activeCorrespondenceMessages.count > 1 {
                                        let relatedCount = activeThreadMessages.count > 1 ? activeThreadMessages.count : activeCorrespondenceMessages.count
                                        Button {
                                            viewModel.expandCorrespondenceTrigger &+= 1
                                        } label: {
                                            HStack(spacing: 4) {
                                                Image(systemName: "bubble.left.and.bubble.right")
                                                    .font(.system(size: 10, weight: .semibold))
                                                Text(L("查看本次往来 (\(relatedCount))", en: "View Thread (\(relatedCount))", ja: "やり取りを見る (\(relatedCount))"))
                                                    .font(.system(size: 11, weight: .medium))
                                            }
                                            .foregroundStyle(originColor)
                                            .padding(.horizontal, 9)
                                            .padding(.vertical, 3.5)
                                            .background(originColor.opacity(0.09), in: Capsule())
                                        }
                                        .buttonStyle(.plain)
                                        .help(L("展开底部往来记录列表", en: "Expand correspondence history drawer", ja: "やり取り履歴を展開"))
                                    }
                                }
                                .frame(maxWidth: 880, alignment: .leading)
                                .padding(.horizontal, 28)
                                .padding(.top, 8)
                                .padding(.bottom, 4)
                            }

                            // Latest-Reply-Only Translation Panel (#12)
                            if showingTranslationPanel && showingTranslatedView {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack(spacing: 8) {
                                        Label(
                                            translationTargetIsEnglish
                                                ? L("最新回复译文（译为 English）", en: "Latest Reply Translation (English)", ja: "最新返信の翻訳（English）")
                                                : L("最新回复译文（译为简体中文）", en: "Latest Reply Translation (Chinese)", ja: "最新返信の翻訳（中国語）"),
                                            systemImage: "translate"
                                        )
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(Color.accentColor)

                                        Text(L("仅译最新回复 · 历史引用保持原文", en: "Latest reply only", ja: "最新返信のみ翻訳"))
                                            .font(.system(size: 10, weight: .medium))
                                            .foregroundStyle(.secondary)
                                            .padding(.horizontal, 6.5)
                                            .padding(.vertical, 2)
                                            .background(UniTheme.subtleFill, in: Capsule())

                                        Spacer()

                                        Button(L("切换目标语言", en: "Switch Language", ja: "翻訳先を切替")) {
                                            translationTargetIsEnglish.toggle()
                                            translatedLatestText = nil
                                            translationErrorText = nil
                                            isTranslatingLatest = true
                                            translationRequestToken &+= 1
                                        }
                                        .buttonStyle(.plain)
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundStyle(.secondary)

                                        if let translated = translatedLatestText, !translated.isEmpty {
                                            Button(L("复制译文", en: "Copy", ja: "コピー")) {
                                                viewModel.copyToClipboard(translated, label: L("最新回复译文"))
                                            }
                                            .buttonStyle(.plain)
                                            .font(.system(size: 11, weight: .medium))
                                            .foregroundStyle(Color.accentColor)
                                        }

                                        Button {
                                            withAnimation(.easeInOut(duration: 0.16)) {
                                                showingTranslationPanel = false
                                                showingTranslatedView = true
                                            }
                                        } label: {
                                            Image(systemName: "xmark")
                                                .font(.system(size: 10, weight: .bold))
                                                .foregroundStyle(.secondary)
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityLabel(L("关闭译文面板"))
                                    }

                                    if isTranslatingLatest {
                                        HStack(spacing: 8) {
                                            ProgressView().controlSize(.small)
                                            Text(L("正在使用系统离线翻译引擎翻译最新回复…", en: "Translating latest reply on-device…", ja: "最新の返信を翻訳中…"))
                                                .font(.system(size: 12.5))
                                                .foregroundStyle(.secondary)
                                        }
                                        .padding(.vertical, 4)
                                    } else if let translated = translatedLatestText, !translated.isEmpty {
                                        Text(translated)
                                            .font(.system(size: 14 * viewModel.readerFontScale))
                                            .lineSpacing(6)
                                            .textSelection(.enabled)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                    } else if let err = translationErrorText {
                                        HStack(spacing: 8) {
                                            Text(err)
                                                .font(.system(size: 12))
                                                .foregroundStyle(.secondary)
                                            Spacer()
                                            Button(L("复制最新回复原文", en: "Copy Latest Reply", ja: "最新返信をコピー")) {
                                                viewModel.copyToClipboard(splitReply.latestReply, label: L("最新回复原文"))
                                            }
                                            .buttonStyle(.bordered)
                                            .controlSize(.mini)
                                        }
                                    }
                                }
                                .padding(12)
                                .background(Color.accentColor.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .strokeBorder(Color.accentColor.opacity(0.22), lineWidth: 1)
                                )
                                .frame(maxWidth: 880, alignment: .leading)
                                .padding(.horizontal, 28)
                                .padding(.top, 6)
                            }

                            // Native macOS 15+ Apple Translation Bridge (zero-UI background task)
                            NativeLatestReplyTranslationHost(
                                requestToken: translationRequestToken,
                                sourceText: splitReply.latestReply,
                                targetIsEnglish: translationTargetIsEnglish,
                                onResult: { translated in
                                    translatedLatestText = translated
                                    translationErrorText = nil
                                    isTranslatingLatest = false
                                },
                                onFailure: { errorMsg in
                                    translatedLatestText = nil
                                    translationErrorText = errorMsg
                                    isTranslatingLatest = false
                                }
                            )
                            .frame(width: 0, height: 0)

                            // Message Body (Generous vertical space, images enabled by default)
                            if activeIsLoading {
                                VStack(spacing: 12) {
                                    ProgressView()
                                    Text(L("正在从服务器拉取正文、图片与附件…", en: "Loading message body and attachments…", ja: "本文・画像・添付ファイルを読み込み中…"))
                                        .font(.callout)
                                        .foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                            } else if let html = message.htmlBody, !html.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                let renderHTML = viewModel.stripTrackingPixels ? (privacyReport?.sanitizedHTML ?? html) : html
                                HTMLMailWebView(
                                    messageKey: "\(message.id)|\(viewModel.stripTrackingPixels)",
                                    htmlContent: renderHTML,
                                    allowRemoteImages: shouldLoadImages,
                                    fontScale: viewModel.readerFontScale,
                                    forceLightPaper: perMessageForceLightPaper,
                                    colorScheme: colorScheme,
                                    collapseQuotedHistory: collapseQuotedHistory && hasQuotedHistory,
                                    findQuery: inEmailFindText,
                                    findTrigger: inEmailFindTrigger,
                                    findBackwards: inEmailFindBackwards
                                )
                                    .frame(maxWidth: 880, maxHeight: .infinity)
                                    .padding(.horizontal, 24)
                                    .padding(.top, 8)
                            } else {
                                ScrollView {
                                    VStack(alignment: .leading, spacing: 14) {
                                        Text(splitReply.latestReply.isEmpty ? (message.textBody ?? message.snippet) : splitReply.latestReply)
                                            .font(.system(size: 14.5 * viewModel.readerFontScale, design: viewModel.visualVibe == .warmPaper ? .serif : .default))
                                            .lineSpacing(7.5)
                                            .frame(maxWidth: 880, alignment: .leading)
                                            .textSelection(.enabled)

                                        if let quoted = splitReply.quotedHistory, splitReply.hasQuotedHistory {
                                            let quotedLineCount = quoted.components(separatedBy: .newlines).count
                                            VStack(alignment: .leading, spacing: 10) {
                                                Button {
                                                    withAnimation(.easeInOut(duration: 0.16)) {
                                                        collapseQuotedHistory.toggle()
                                                    }
                                                } label: {
                                                    HStack(spacing: 5) {
                                                        Image(systemName: collapseQuotedHistory ? "ellipsis" : "chevron.up")
                                                            .font(.system(size: 10, weight: .semibold))
                                                        Text(collapseQuotedHistory
                                                             ? L("展开历史引用（\(quotedLineCount) 行）", en: "Show Quoted History (\(quotedLineCount) lines)", ja: "過去の引用を表示（\(quotedLineCount) 行）")
                                                             : L("收起历史引用", en: "Hide Quoted History", ja: "引用を折りたたむ"))
                                                            .font(.system(size: 11.5, weight: .medium))
                                                    }
                                                    .foregroundStyle(.secondary)
                                                    .padding(.horizontal, 10)
                                                    .padding(.vertical, 4)
                                                    .background(UniTheme.subtleFill, in: Capsule())
                                                    .overlay(Capsule().strokeBorder(UniTheme.hairline, lineWidth: 1))
                                                }
                                                .buttonStyle(.plain)

                                                if !collapseQuotedHistory {
                                                    Text(quoted)
                                                        .font(.system(size: 13 * viewModel.readerFontScale))
                                                        .foregroundStyle(.secondary)
                                                        .lineSpacing(6)
                                                        .textSelection(.enabled)
                                                        .padding(.leading, 12)
                                                        .overlay(alignment: .leading) {
                                                            Rectangle()
                                                                .fill(UniTheme.strongHairline)
                                                                .frame(width: 2.5)
                                                        }
                                                }
                                            }
                                            .frame(maxWidth: 880, alignment: .leading)
                                        }
                                    }
                                    .padding(.horizontal, 28)
                                    .padding(.vertical, 20)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                        if !isStandaloneWindow && viewModel.isZenFocusMode {
                            FloatingNavChevron(
                                systemName: "chevron.right",
                                isEnabled: viewModel.canSelectNextMessage,
                                helpText: "下一封邮件 (⌘↓)"
                            ) {
                                Task { await viewModel.selectAdjacentMessage(offset: 1) }
                            }
                            .padding(.trailing, 16)
                        }
                    }
                }

                // Foxmail-style Collapsible Bottom Correspondence Panel (Current Subject Thread & Sender History)
                if activeThreadMessages.count > 1 || activeCorrespondenceMessages.count > 1 {
                    Divider()
                    CorrespondenceHistoryDrawer(
                        currentMessage: message,
                        threadMessages: activeThreadMessages,
                        correspondenceMessages: activeCorrespondenceMessages,
                        originColor: originColor,
                        vibe: viewModel.visualVibe,
                        defaultExpanded: isStandaloneWindow && activeThreadMessages.count > 1,
                        searchQuery: effectiveHighlightQuery,
                        expandTrigger: viewModel.expandCorrespondenceTrigger,
                        onSelectMessage: { selected in
                            if let onSelectStandaloneMessage {
                                onSelectStandaloneMessage(selected)
                            } else {
                                Task { await viewModel.selectMessage(id: selected.id, autoMarkRead: true) }
                            }
                        },
                        onOpenInNewWindow: { selected in
                            viewModel.openMessageInStandaloneWindow(selected)
                        }
                    )
                }

                Divider()

                // Isolated Inline Quick-Reply Bar (typing NEVER re-renders MessageDetailView or WebView!)
                InlineQuickReplyBar(
                    viewModel: viewModel,
                    message: message,
                    originAccount: originAccount,
                    standaloneWindowId: standaloneWindowId
                )
            }
            .onChange(of: message.id) { _, _ in
                perMessageAllowRemoteImages = false
                perMessageForceLightPaper = nil
                showRecipientDetails = false
                isHeaderCollapsed = false
                showingInEmailFind = false
                inEmailFindText = ""
                collapseQuotedHistory = true
                showingTranslationPanel = false
                showingTranslatedView = true
                translatedLatestText = nil
                isTranslatingLatest = false
                translationErrorText = nil
            }
            .onChange(of: viewModel.focusInEmailFindTrigger) { _, _ in
                guard isInKeyWindow else { return }
                showingInEmailFind = true
                isInEmailFindFocused = true
            }
            .sheet(item: $previewingAttachment) { att in
                ImageAttachmentLightboxSheet(
                    attachment: att,
                    onSave: { saveAttachment(att) },
                    onCopyImage: {
                        if let data = att.data, let img = NSImage(data: data) {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.writeObjects([img])
                            viewModel.showBanner("已复制图片「\(att.filename)」", isError: false)
                        }
                    }
                )
            }
            .sheet(isPresented: $showingTechnicalInfo) {
                MessageTechnicalInfoSheet(
                    message: message,
                    account: originAccount,
                    folder: viewModel.folder(for: message.folderId)
                )
            }
            .sheet(isPresented: $showingRawSource) {
                RawMIMECardSheet(message: message) {
                    viewModel.copyToClipboard(
                        String(decoding: MIMEBuilder.exportEML(for: message), as: UTF8.self),
                        label: "邮件原始源码"
                    )
                } onExport: {
                    viewModel.exportMessageToEML(message)
                }
            }
            .onChange(of: message.id) { _, _ in
                showingNoteEditor = false
                showingRawSource = false
                pendingUnsubscribe = nil
                showingSenderCard = false
                senderHistoryCount = nil
            }
            .alert(L("确认退订此发件人的订阅邮件？", en: "Unsubscribe from this sender?", ja: "この差出人の配信を停止しますか？"), isPresented: Binding(
                get: { pendingUnsubscribe != nil },
                set: { if !$0 { pendingUnsubscribe = nil } }
            )) {
                Button(L("前往退订", en: "Unsubscribe", ja: "配信停止へ進む"), role: .destructive) {
                    if let target = pendingUnsubscribe {
                        pendingUnsubscribe = nil
                        if target.isMailto {
                            viewModel.handleIncomingURL(target.url)
                        } else {
                            NSWorkspace.shared.open(target.url)
                        }
                    }
                }
                Button(L("取消"), role: .cancel) {
                    pendingUnsubscribe = nil
                }
            } message: {
                if let target = pendingUnsubscribe {
                    Text(target.isMailto
                         ? L("将打开退订邮件写信窗口（\(target.url.absoluteString)）。", en: "Opens an unsubscribe compose window (\(target.url.absoluteString)).", ja: "配信停止メール作成画面を開きます（\(target.url.absoluteString)）。")
                         : L("将在默认浏览器中打开退订页面：\(target.hostDisplay)", en: "Opens unsubscribe page in your browser: \(target.hostDisplay)", ja: "ブラウザで配信停止ページを開きます：\(target.hostDisplay)"))
                }
            }
        } else {
            let isTodoView = (viewModel.selection == .todoReminders)
            let isEmptySearchResult = !viewModel.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && viewModel.messages.isEmpty
            ZStack {
                AmbientAuraBackdrop(vibe: viewModel.visualVibe, auraColor: viewModel.activeAuraColor)

                VStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill((isTodoView ? Color.orange : viewModel.activeAuraColor).opacity(0.10))
                            .frame(width: 64, height: 64)
                        Image(systemName: isTodoView ? "bell.badge" : (isEmptySearchResult ? "magnifyingglass" : "envelope.open"))
                            .font(.system(size: 24, weight: .light))
                            .foregroundStyle(isTodoView ? Color.orange : viewModel.activeAuraColor)
                    }

                    VStack(spacing: 5) {
                        if isTodoView {
                            Text(L("待办提醒", en: "To-Do Reminders", ja: "ToDo リマインダー"))
                                .font(.system(size: 15.5, weight: .semibold, design: viewModel.visualVibe.headlineFontDesign))
                                .foregroundStyle(.secondary)
                            Text(L("给任意邮件设置「稍后提醒」或颜色标签后，会集中显示在这里方便跟进。", en: "Emails you Snooze or color-label appear here for focused follow-up.", ja: "スヌーズまたはカラーラベルを付けたメールがここにまとまります。"))
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 320)
                        } else if isEmptySearchResult {
                            Text(L("没有符合当前搜索的邮件", en: "No Matching Messages", ja: "一致するメールがありません"))
                                .font(.system(size: 15.5, weight: .semibold, design: viewModel.visualVibe.headlineFontDesign))
                                .foregroundStyle(.secondary)
                            Text(L("可修改搜索关键词，或点击左侧「清除搜索条件」回到完整列表。", en: "Adjust your search query or clear filters in the list pane.", ja: "検索語を変更するか、左のフィルタを解除してください。"))
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 320)
                        } else {
                            Text(L("选择一封邮件开始阅读", en: "Select a message to read", ja: "メールを選択して閲覧"))
                                .font(.system(size: 15.5, weight: .semibold, design: viewModel.visualVibe.headlineFontDesign))
                                .foregroundStyle(.secondary)
                            Text(L("点击左侧任意邮件即可查看正文、附件与往来记录。", en: "Pick any email on the left to read its content, attachments, and thread history.", ja: "左の一覧からメールを選ぶと本文・添付・やり取りを確認できます。"))
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                        }
                    }

                    if !isTodoView && !isEmptySearchResult {
                        HStack(spacing: 10) {
                            shortcutPill("⌘F", L("搜索邮件", en: "Search", ja: "検索"))
                            shortcutPill("⌘\\", L("专注阅读", en: "Focus Mode", ja: "集中モード"))
                            shortcutPill("C", L("写新邮件", en: "Compose", ja: "新規作成"))
                        }
                        .padding(.top, 4)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func triggerLatestReplyTranslation(latestReply: String) {
        let trimmed = latestReply.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        translationTargetIsEnglish = QuotedReplySplitter.isPredominantlyChinese(trimmed)
        showingTranslationPanel = true
        showingTranslatedView = true
        translatedLatestText = nil
        translationErrorText = nil
        isTranslatingLatest = true
        translationRequestToken &+= 1
    }

    private func detailMetaRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .frame(width: 44, alignment: .trailing)
            Text(value)
                .font(.caption)
                .textSelection(.enabled)
        }
    }

    private func shortcutPill(_ key: String, _ title: String) -> some View {
        HStack(spacing: 5) {
            Text(key)
                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(UniTheme.elevatedSurface, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(UniTheme.hairline, lineWidth: 1))
            Text(title)
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
    }

    private func printCurrentMessage(_ message: MailMessage) {
        let richText = NSMutableAttributedString()
        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.boldSystemFont(ofSize: 17),
            .foregroundColor: NSColor.black
        ]
        let metaLabelAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10.5, weight: .semibold),
            .foregroundColor: NSColor.darkGray
        ]
        let metaValAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10.5),
            .foregroundColor: NSColor.black
        ]
        let bodyAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12),
            .foregroundColor: NSColor.black
        ]

        richText.append(NSAttributedString(string: "\(message.subject)\n\n", attributes: titleAttrs))
        richText.append(NSAttributedString(string: "发件人：", attributes: metaLabelAttrs))
        richText.append(NSAttributedString(string: "\(message.from.displayLabel) <\(message.from.address)>\n", attributes: metaValAttrs))
        if !message.to.isEmpty {
            richText.append(NSAttributedString(string: "收件人：", attributes: metaLabelAttrs))
            richText.append(NSAttributedString(string: "\(message.to.map(\.formattedRFC5322).joined(separator: ", "))\n", attributes: metaValAttrs))
        }
        if !message.cc.isEmpty {
            richText.append(NSAttributedString(string: "抄送：", attributes: metaLabelAttrs))
            richText.append(NSAttributedString(string: "\(message.cc.map(\.formattedRFC5322).joined(separator: ", "))\n", attributes: metaValAttrs))
        }
        richText.append(NSAttributedString(string: "日期：", attributes: metaLabelAttrs))
        richText.append(NSAttributedString(string: "\(MailDateFormatter.fullDateTime(message.date))\n", attributes: metaValAttrs))
        let visibleAtts = message.attachments.filter { !$0.isInline }
        if !visibleAtts.isEmpty {
            richText.append(NSAttributedString(string: "附件：", attributes: metaLabelAttrs))
            richText.append(NSAttributedString(string: visibleAtts.map(\.filename).joined(separator: "、") + "\n", attributes: metaValAttrs))
        }
        richText.append(NSAttributedString(string: "\n────────────────────────────────────────────────────────────\n\n", attributes: metaLabelAttrs))

        if let html = message.htmlBody, !html.isEmpty {
            var printHTML = Self.sanitizeHTMLForExternalOrPrint(html)
            if viewModel.stripTrackingPixels {
                printHTML = HTMLPrivacyInspector.inspectAndSanitize(printHTML).sanitizedHTML
            }
            if !viewModel.autoLoadRemoteImages {
                printHTML = Self.stripRemoteResourcesForPrint(printHTML)
            }
            if let htmlData = printHTML.data(using: .utf8),
               let parsedHTML = try? NSAttributedString(
                   data: htmlData,
                   options: [
                       .documentType: NSAttributedString.DocumentType.html,
                       .characterEncoding: String.Encoding.utf8.rawValue
                   ],
                   documentAttributes: nil
               ) {
                richText.append(parsedHTML)
            } else {
                let plain = message.textBody ?? MIMEParser.stripHTML(message.htmlBody ?? message.snippet)
                richText.append(NSAttributedString(string: plain, attributes: bodyAttrs))
            }
        } else {
            let plain = message.textBody ?? MIMEParser.stripHTML(message.htmlBody ?? message.snippet)
            richText.append(NSAttributedString(string: plain, attributes: bodyAttrs))
        }

        let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: 520, height: 720))
        textView.textStorage?.setAttributedString(richText)
        textView.sizeToFit()
        let op = NSPrintOperation(view: textView)
        op.jobTitle = message.subject
        op.run()
    }

    private func openAttachmentInDefaultApp(_ attachment: MailAttachment) {
        guard let data = attachment.data else { return }
        let safeName = attachment.filename.replacingOccurrences(of: "/", with: "_")
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("UniMailAttachments", isDirectory: true)
        try? FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        let target = tmpDir.appendingPathComponent(safeName)
        do {
            try data.write(to: target, options: .atomic)
            NSWorkspace.shared.open(target)
        } catch {
            viewModel.showBanner("打开附件失败：\(error.localizedDescription)", isError: true)
        }
    }

    private func saveAllAttachments(_ attachments: [MailAttachment]) {
        let panel = NSOpenPanel()
        panel.title = "选择保存全部 \(attachments.count) 个附件的目录"
        panel.prompt = "保存到此目录"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let dir = panel.url {
            var savedCount = 0
            for att in attachments {
                guard let data = att.data else { continue }
                let safeName = att.filename.replacingOccurrences(of: "/", with: "_")
                let dest = dir.appendingPathComponent(safeName)
                if (try? data.write(to: dest)) != nil {
                    savedCount += 1
                }
            }
            viewModel.showBanner("已保存 \(savedCount) 个附件至「\(dir.lastPathComponent)」", isError: false)
        }
    }

    private func openHTMLInDefaultBrowser(_ message: MailMessage) {
        guard let html = message.htmlBody else { return }
        let escapedTitle = Self.escapeHTML(message.subject)
        let unwrapped = QuotedEmailHTMLBuilder.extractEmbeddableHTML(from: html)
        let sanitizedBody = Self.sanitizeHTMLForExternalOrPrint(unwrapped)
        let fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("UniMail-\(UUID().uuidString.prefix(8)).html")
        let doc = """
        <!DOCTYPE html>
        <html>
        <head>
        <meta charset="utf-8">
        <meta name="referrer" content="no-referrer">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'none'; img-src https: data:; style-src 'unsafe-inline';">
        <title>\(escapedTitle)</title>
        </head>
        <body>\(sanitizedBody)</body>
        </html>
        """
        do {
            try doc.write(to: fileURL, atomically: true, encoding: .utf8)
            NSWorkspace.shared.open(fileURL)
        } catch {
            viewModel.showBanner("打开浏览器预览失败：\(error.localizedDescription)", isError: true)
        }
    }

    private static func escapeHTML(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&#39;")
    }

    private static func sanitizeHTMLForExternalOrPrint(_ html: String) -> String {
        let patterns: [(String, String)] = [
            (#"<script\b[^>]*>[\s\S]*?</script\s*>"#, ""),
            (#"<script\b[^>]*>"#, ""),
            (#"<iframe\b[^>]*>[\s\S]*?</iframe\s*>"#, ""),
            (#"<iframe\b[^>]*>"#, ""),
            (#"<object\b[^>]*>[\s\S]*?</object\s*>"#, ""),
            (#"<embed\b[^>]*>"#, ""),
            (#"<meta\b[^>]*\bhttp-equiv\s*=\s*(?:"[^"]*refresh[^"]*"|'[^']*refresh[^']*'|refresh\b)[^>]*>"#, ""),
            (#"<base\b[^>]*>"#, ""),
            (#"\s+on[a-z]+\s*=\s*(?:"[^"]*"|'[^']*'|[^\s>]+)"#, ""),
            (#"(href|src)\s*=\s*(?:"\s*javascript:[^"]*"|'\s*javascript:[^']*')"#, "$1=\"#\"")
        ]
        var result = html
        for (pattern, replacement) in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]) {
                result = regex.stringByReplacingMatches(
                    in: result,
                    range: NSRange(result.startIndex..., in: result),
                    withTemplate: replacement
                )
            }
        }
        return result
    }

    private static func stripRemoteResourcesForPrint(_ html: String) -> String {
        let patterns: [(String, String)] = [
            (#"<img\b[^>]*\bsrc\s*=\s*(?:"(?:https?:)?//[^"]*"|'(?:https?:)?//[^']*'|(?:https?:)?//[^\s>]+)[^>]*>"#, ""),
            (#"<link\b[^>]*\bhref\s*=\s*(?:"(?:https?:)?//[^"]*"|'(?:https?:)?//[^']*'|(?:https?:)?//[^\s>]+)[^>]*>"#, ""),
            (#"url\(\s*["']?(?:https?:)?//[^)"']+["']?\s*\)"#, "none"),
            (#"\bbackground\s*=\s*(?:"(?:https?:)?//[^"]*"|'(?:https?:)?//[^']*')"#, "")
        ]
        var result = html
        for (pattern, replacement) in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]) {
                result = regex.stringByReplacingMatches(
                    in: result,
                    range: NSRange(result.startIndex..., in: result),
                    withTemplate: replacement
                )
            }
        }
        return result
    }

    private func saveAttachment(_ attachment: MailAttachment) {
        guard let data = attachment.data else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = attachment.filename
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try data.write(to: url)
                viewModel.showBanner("已保存附件「\(attachment.filename)」", isError: false)
            } catch {
                viewModel.showBanner("保存附件失败：\(error.localizedDescription)", isError: true)
            }
        }
    }
}

private struct ImageAttachmentLightboxSheet: View {
    @Environment(\.dismiss) private var dismiss
    let attachment: MailAttachment
    let onSave: () -> Void
    let onCopyImage: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "photo.fill")
                    .foregroundStyle(.purple)
                VStack(alignment: .leading, spacing: 1) {
                    Text(attachment.filename)
                        .font(.system(size: 13.5, weight: .semibold))
                        .lineLimit(1)
                    Text(attachment.formattedSize)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    onCopyImage()
                } label: {
                    Label("复制图片", systemImage: "doc.on.doc")
                        .font(.system(size: 12))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button {
                    onSave()
                } label: {
                    Label("保存到本地", systemImage: "arrow.down.circle.fill")
                        .font(.system(size: 12, weight: .medium))
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                        .background(UniTheme.subtleFill, in: Circle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(UniTheme.windowCanvas)

            Divider()

            ZStack {
                Color.black.opacity(0.04)
                if let nsImage = AttachmentImageCache.image(for: attachment) {
                    Image(nsImage: nsImage)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .padding(20)
                }
            }
            .frame(minWidth: 640, minHeight: 460)
        }
        .frame(width: 760, height: 560)
    }
}

/// Isolated Inline Quick-Reply component so typing never re-renders the HTML reader or attachment thumbnails.
private struct InlineQuickReplyBar: View {
    @Bindable var viewModel: MailViewModel
    let message: MailMessage
    let originAccount: MailAccount?
    var standaloneWindowId: UUID? = nil
    @Environment(\.colorScheme) private var colorScheme

    private var isInKeyWindow: Bool {
        guard let keyWindow = NSApp.keyWindow else { return false }
        if let standaloneWindowId {
            return keyWindow.identifier?.rawValue == standaloneWindowId.uuidString
        }
        return keyWindow === NSApp.mainWindow
    }

    @State private var quickReplyText: String = ""
    @State private var replyFromAccountId: UUID? = nil
    @State private var isSendingQuickReply: Bool = false
    @FocusState private var isQuickReplyFocused: Bool

    private var activeReplyAccount: MailAccount? {
        replyFromAccountId.flatMap { viewModel.account(for: $0) } ?? originAccount
    }

    private var replyColor: Color {
        (activeReplyAccount?.color ?? originAccount?.color ?? .blue).swiftUIColor
    }

    var body: some View {
        let _ = L10n.shared.resolved
        VStack(spacing: 7) {
            HStack(spacing: 9) {
                TextField(L("快速回复 \(message.from.displayLabel)…（⌘⇧E 聚焦 · ⌘↩ 发送）", en: "Quick reply to \(message.from.displayLabel)… (⌘⇧E focus · ⌘↩ send)", ja: "\(message.from.displayLabel) へクイック返信…（⌘⇧E フォーカス · ⌘↩ 送信）"), text: $quickReplyText, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13.5))
                    .lineLimit(1...4)
                    .focused($isQuickReplyFocused)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(UniTheme.paperSurface, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(
                                isQuickReplyFocused ? replyColor.opacity(0.6) : UniTheme.hairline,
                                lineWidth: isQuickReplyFocused ? 1.5 : 1
                            )
                    )
                    .onChange(of: quickReplyText) { _, newValue in
                        if newValue.isEmpty {
                            viewModel.quickReplyDrafts.removeValue(forKey: message.id)
                        } else {
                            viewModel.quickReplyDrafts[message.id] = newValue
                        }
                    }

                SubtleIconButton(
                    systemName: "arrow.up.left.and.arrow.down.right",
                    size: 28,
                    helpText: L("携带当前输入内容，在完整写信窗口中回复", en: "Pop out to full compose window", ja: "フル作成ウィンドウで開く")
                ) {
                    viewModel.openReply(to: message, replyAll: false, prefillText: quickReplyText)
                }

                Button {
                    Task { await sendNow() }
                } label: {
                    if isSendingQuickReply {
                        ProgressView().controlSize(.small)
                            .frame(width: 48)
                    } else {
                        HStack(spacing: 4) {
                            Image(systemName: "paperplane.fill")
                                .font(.system(size: 11))
                            Text(L("发送", en: "Send", ja: "送信"))
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(replyColor)
                .controlSize(.small)
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(quickReplyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSendingQuickReply)
            }

            HStack(spacing: 6) {
                Menu {
                    ForEach(viewModel.accounts) { acc in
                        let disambiguated = viewModel.disambiguatedLabel(for: acc)
                        let menuLabel = disambiguated.caseInsensitiveCompare(acc.emailAddress) == .orderedSame
                            ? acc.emailAddress
                            : "\(disambiguated) <\(acc.emailAddress)>"
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                replyFromAccountId = acc.id
                            }
                        } label: {
                            if acc.id == activeReplyAccount?.id {
                                Label(menuLabel, systemImage: "checkmark")
                            } else {
                                Text(menuLabel)
                            }
                        }
                    }
                } label: {
                    let replyLabel = activeReplyAccount.map { viewModel.disambiguatedLabel(for: $0) }
                        ?? L("默认邮箱", en: "Default", ja: "デフォルト")
                    HStack(spacing: 5) {
                        Circle()
                            .fill(replyColor)
                            .frame(width: 6.5, height: 6.5)
                        Text(L("发件身份：\(replyLabel)", en: "From: \(replyLabel)", ja: "送信元：\(replyLabel)"))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2.5)
                    .background(replyColor.opacity(0.09), in: Capsule())
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

                Spacer()

                Text(L("⌘↩ 发送 · E 归档 · ⌘\\ 专注阅读", en: "⌘↩ Send · E Archive · ⌘\\ Focus", ja: "⌘↩ 送信 · E アーカイブ · ⌘\\ 集中"))
                    .font(.system(size: 10.5))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(viewModel.visualVibe.chromeFill(for: colorScheme))
        .onAppear {
            quickReplyText = viewModel.quickReplyDrafts[message.id] ?? ""
            replyFromAccountId = message.accountId
        }
        .onChange(of: message.id) { _, newId in
            quickReplyText = viewModel.quickReplyDrafts[newId] ?? ""
            replyFromAccountId = message.accountId
            isQuickReplyFocused = false
        }
        .onChange(of: viewModel.focusQuickReplyTrigger) { _, _ in
            guard isInKeyWindow else { return }
            isQuickReplyFocused = true
        }
    }

    private func sendNow() async {
        let trimmed = quickReplyText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let subject = message.subject.lowercased().hasPrefix("re:") ? message.subject : "Re: \(message.subject)"
        let formattedDate = MailDateFormatter.fullDateTime(message.date)
        let quotedHTML = QuotedEmailHTMLBuilder.buildQuotedBlockHTML(
            original: message,
            style: .reply,
            formattedDate: formattedDate
        )
        let fullHTML = QuotedEmailHTMLBuilder.composeFullHTML(
            userHTML: nil,
            userPlainText: trimmed,
            quotedBlockHTML: quotedHTML
        )
        let quotedPlain = QuotedEmailHTMLBuilder.buildQuotedPlainText(
            original: message,
            style: .reply,
            formattedDate: formattedDate
        )
        let inlineAttachments = QuotedEmailHTMLBuilder.extractInlineAttachments(from: message)
        let draft = OutgoingMessage(
            fromAccountId: activeReplyAccount?.id ?? message.accountId,
            to: [message.from],
            subject: subject,
            textBody: "\(trimmed)\n\n\(quotedPlain)",
            htmlBody: fullHTML,
            inReplyTo: message.messageIdHeader,
            references: [message.references, message.messageIdHeader].compactMap { $0 }.joined(separator: " "),
            attachments: inlineAttachments
        )

        isSendingQuickReply = true
        do {
            try await viewModel.scheduleSendWithUndo(draft)
            quickReplyText = ""
            viewModel.quickReplyDrafts.removeValue(forKey: message.id)
            isQuickReplyFocused = false
        } catch {
            viewModel.showBanner("快速回复失败：\(error.localizedDescription)", isError: true)
        }
        isSendingQuickReply = false
    }
}

private struct ImageAttachmentThumb: View {
    let attachment: MailAttachment
    let onPreview: () -> Void
    let onSave: () -> Void
    @State private var isHovered = false

    var body: some View {
        if let nsImage = AttachmentImageCache.image(for: attachment) {
            ZStack(alignment: .topTrailing) {
                Button(action: onPreview) {
                    ZStack(alignment: .bottomLeading) {
                        Image(nsImage: nsImage)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: 148, height: 102)
                            .clipped()

                        HStack(spacing: 4) {
                            Text(attachment.filename)
                                .font(.system(size: 10, weight: .medium))
                                .lineLimit(1)
                            Spacer(minLength: 2)
                            Image(systemName: "eye.fill")
                                .font(.system(size: 10))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(
                            LinearGradient(colors: [.clear, .black.opacity(0.68)], startPoint: .top, endPoint: .bottom)
                        )
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(isHovered ? Color.accentColor : UniTheme.hairline, lineWidth: isHovered ? 1.5 : 1)
                    )
                }
                .buttonStyle(SpringPressButtonStyle(scale: 0.97))

                if isHovered {
                    Button(action: onSave) {
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.system(size: 16))
                            .foregroundStyle(.white)
                            .shadow(color: .black.opacity(0.45), radius: 2, y: 1)
                            .padding(6)
                    }
                    .buttonStyle(.plain)
                    .help("直接保存图片到本地")
                    .transition(.opacity)
                }
            }
            .onHover { hovering in
                withAnimation(.easeOut(duration: 0.12)) {
                    isHovered = hovering
                }
            }
            .help("点击大图预览「\(attachment.filename)」")
        }
    }
}

private struct FloatingNavChevron: View {
    let systemName: String
    let isEnabled: Bool
    let helpText: String
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(isEnabled ? (isHovered ? .primary : .secondary) : .quaternary)
                .frame(width: 34, height: 34)
                .background(.regularMaterial, in: Circle())
                .overlay(Circle().strokeBorder(UniTheme.hairline, lineWidth: 1))
                .shadow(color: .black.opacity(0.08), radius: 6, y: 2)
        }
        .buttonStyle(SpringPressButtonStyle(scale: 0.9))
        .disabled(!isEnabled)
        .onHover { hovering in isHovered = hovering }
        .help(helpText)
    }
}

private struct AttachmentCardButton: View {
    let attachment: MailAttachment
    let onSave: () -> Void
    let onOpen: () -> Void
    @State private var isHovered = false

    var body: some View {
        let style = AttachmentIconStyle.iconAndColor(for: attachment.filename, mimeType: attachment.mimeType)
        Button(action: onOpen) {
            HStack(spacing: 9) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(style.color.opacity(0.12))
                        .frame(width: 28, height: 28)
                    Image(systemName: style.symbol)
                        .font(.system(size: 12.5))
                        .foregroundStyle(style.color)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(attachment.filename)
                        .font(.system(size: 12, weight: .medium))
                        .lineLimit(1)
                    Text(attachment.formattedSize)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Button(action: onSave) {
                    Image(systemName: "arrow.down.circle")
                        .font(.system(size: 13))
                        .foregroundStyle(isHovered ? Color.accentColor : Color.secondary.opacity(0.6))
                }
                .buttonStyle(.plain)
                .help("另存为本地文件")
                .padding(.leading, 4)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6.5)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(isHovered ? UniTheme.hoverFill : UniTheme.subtleFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(isHovered ? Color.accentColor.opacity(0.35) : UniTheme.hairline, lineWidth: 1)
            )
        }
        .buttonStyle(SpringPressButtonStyle(scale: 0.96))
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHovered = hovering
            }
        }
        .contextMenu {
            Button("用默认应用打开", action: onOpen)
            Button("另存为…", action: onSave)
        }
        .help("点击直接预览打开，右侧按钮或右键另存为本地")
    }
}

private struct MessageTechnicalInfoSheet: View {
    @Environment(\.dismiss) private var dismiss
    let message: MailMessage
    let account: MailAccount?
    let folder: MailFolder?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label(L("邮件技术信息与信头", en: "Message Info & Headers", ja: "メール技術情報とヘッダー"), systemImage: "info.circle.fill")
                    .font(.system(size: 15, weight: .bold))
                Spacer()
                Button(L("关闭")) { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 13)
            .background(UniTheme.windowCanvas)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    infoRow("内部 ID", message.id)
                    infoRow("Message-ID", message.messageIdHeader ?? "（无）")
                    if let replyTo = message.inReplyTo, !replyTo.isEmpty {
                        infoRow("In-Reply-To", replyTo)
                    }
                    infoRow("所属账号", account.map { "\($0.displayName) <\($0.emailAddress)> (\($0.authMethod.displayName))" } ?? "未知")
                    infoRow("IMAP 文件夹", folder.map { "\($0.displayName) (\($0.imapName))" } ?? message.folderRole.rawValue)
                    infoRow("IMAP UID", "\(message.uid)")
                    infoRow("邮件大小", ByteCountFormatter.string(fromByteCount: Int64(message.size), countStyle: .file))
                    infoRow("正文格式", [message.htmlBody != nil ? "HTML" : nil, message.textBody != nil ? "纯文本" : nil].compactMap { $0 }.joined(separator: " + "))
                    infoRow("附件数量", "\(message.attachments.count)（内联 \(message.attachments.filter(\.isInline).count)）")
                }
                .padding(20)
            }
        }
        .frame(width: 540, height: 380)
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(label)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 96, alignment: .trailing)
            Text(value)
                .font(.system(size: 12, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Smart Calendar Invite (.ics) Card

struct CalendarInviteCard: View {
    let invite: CalendarInviteInfo
    let onImport: () -> Void

    private var formattedTimeRange: String {
        guard let start = invite.startDate else { return "时间详见日历邀请" }
        if invite.isAllDay {
            let f = DateFormatter()
            f.locale = Locale(identifier: "zh_CN")
            f.dateFormat = "yyyy年M月d日（全天）"
            return f.string(from: start)
        }
        let startStr = MailDateFormatter.fullDateTime(start)
        if let end = invite.endDate {
            let cal = Calendar.current
            if cal.isDate(start, inSameDayAs: end) {
                let tf = DateFormatter()
                tf.locale = Locale(identifier: "zh_CN")
                tf.dateFormat = "HH:mm"
                return "\(startStr) – \(tf.string(from: end))"
            } else {
                return "\(startStr) – \(MailDateFormatter.fullDateTime(end))"
            }
        }
        return startStr
    }

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            // Crisp Calendar Day Icon
            VStack(spacing: 1) {
                Text(monthAbbrev)
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 2)
                    .background(Color.red.opacity(0.88))
                Text(dayNumber)
                    .font(.system(size: 16, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(UniTheme.paperSurface)
            }
            .frame(width: 40, height: 42)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(UniTheme.strongHairline, lineWidth: 1))

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(L("日历邀请", en: "Invite", ja: "招待"))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Color.accentColor.opacity(0.12), in: Capsule())
                    Text(invite.summary)
                        .font(.system(size: 13.5, weight: .semibold))
                        .lineLimit(1)
                }

                Label(formattedTimeRange, systemImage: "clock")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                HStack(spacing: 12) {
                    if let location = invite.location, !location.isEmpty {
                        Label(location, systemImage: "mappin.and.ellipse")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    if let organizer = invite.organizer, !organizer.isEmpty {
                        Label(L("组织者：\(organizer)", en: "Organizer: \(organizer)", ja: "主催者：\(organizer)"), systemImage: "person")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }

            Spacer(minLength: 8)

            Button(action: onImport) {
                Label(L("导入 macOS 日历", en: "Add to Calendar", ja: "カレンダーに追加"), systemImage: "calendar.badge.plus")
                    .font(.system(size: 12, weight: .semibold))
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(Color.accentColor.opacity(0.06), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(Color.accentColor.opacity(0.24), lineWidth: 1)
        )
    }

    private var monthAbbrev: String {
        guard let d = invite.startDate else { return "ICS" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月"
        return f.string(from: d)
    }

    private var dayNumber: String {
        guard let d = invite.startDate else { return "📅" }
        let cal = Calendar.current
        return "\(cal.component(.day, from: d))"
    }
}

// MARK: - Local .eml File Reader Sheet

struct EMLPreviewSheet: View {
    let message: MailMessage
    @Bindable var viewModel: MailViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let calendarInvite = CalendarInviteParser.extract(from: message)
        let visibleAttachments = message.attachments.filter { !$0.isInline }

        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Label("本地邮件预览 (.eml)", systemImage: "doc.richtext")
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
                if !viewModel.accounts.isEmpty {
                    Button {
                        dismiss()
                        viewModel.openReply(to: message, replyAll: false)
                    } label: {
                        Label("回复", systemImage: "arrowshape.turn.up.left")
                            .font(.system(size: 12))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button {
                        dismiss()
                        viewModel.openForward(of: message)
                    } label: {
                        Label("转发", systemImage: "arrowshape.turn.up.right")
                            .font(.system(size: 12))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                Button("关闭") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 11)
            .background(UniTheme.windowCanvas)

            Divider()

            VStack(alignment: .leading, spacing: 10) {
                Text(message.subject)
                    .font(.system(size: 19, weight: .bold))
                    .textSelection(.enabled)

                HStack(spacing: 10) {
                    SenderAvatarView(
                        address: message.from,
                        accountColor: .accentColor,
                        size: 34,
                        showAccountDot: false,
                        emphasize: false
                    )
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(message.from.displayLabel)
                                .font(.system(size: 13.5, weight: .semibold))
                            Text("<\(message.from.address)>")
                                .font(.system(size: 12))
                                .foregroundStyle(.tertiary)
                        }
                        if !message.to.isEmpty {
                            Text("收件人：\(message.to.map(\.displayLabel).joined(separator: "、"))")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    Spacer()
                    Text(MailDateFormatter.fullDateTime(message.date))
                        .font(.system(size: 11.5).monospacedDigit())
                        .foregroundStyle(.tertiary)
                }

                if let invite = calendarInvite {
                    CalendarInviteCard(invite: invite) {
                        if importCalendarInviteToMacOS(invite) {
                            viewModel.showBanner("已调用 macOS 日历打开会议邀请「\(invite.summary)」", isError: false)
                        }
                    }
                }

                if !visibleAttachments.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(visibleAttachments) { att in
                                HStack(spacing: 6) {
                                    Image(systemName: "paperclip")
                                        .font(.system(size: 11))
                                        .foregroundStyle(.secondary)
                                    Text(att.filename)
                                        .font(.system(size: 11.5, weight: .medium))
                                        .lineLimit(1)
                                    Button("保存") {
                                        saveAttachmentLocally(att)
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.mini)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(UniTheme.subtleFill, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 14)
            .background(UniTheme.paperSurface)

            Divider()

            if let html = message.htmlBody, !html.isEmpty {
                HTMLMailWebView(
                    messageKey: message.id,
                    htmlContent: html,
                    allowRemoteImages: viewModel.autoLoadRemoteImages,
                    fontScale: viewModel.readerFontScale,
                    colorScheme: colorScheme
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    Text(message.textBody ?? message.snippet)
                        .font(.system(size: 14 * viewModel.readerFontScale))
                        .lineSpacing(5)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(22)
                }
                .background(UniTheme.paperSurface)
            }
        }
        .frame(minWidth: 740, minHeight: 580)
    }

    private func saveAttachmentLocally(_ attachment: MailAttachment) {
        guard let data = attachment.data else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = attachment.filename
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            try? data.write(to: url, options: .atomic)
            viewModel.showBanner("已保存附件「\(attachment.filename)」", isError: false)
        }
    }
}

// MARK: - Raw RFC 5322 / MIME Source Viewer Sheet

private struct RawMIMECardSheet: View {
    let message: MailMessage
    let onCopy: () -> Void
    let onExport: () -> Void
    @Environment(\.dismiss) private var dismiss

    private var rawText: String {
        let data = MIMEBuilder.exportEML(for: message)
        let full = String(decoding: data, as: UTF8.self)
        if full.count > 120_000 {
            return String(full.prefix(120_000)) + "\n\n…（已截断超长附件编码内容，完整原文请点击右上角导出 .eml）"
        }
        return full
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Label(L("邮件原始源码 (RFC 5322 / MIME)", en: "Raw Message Source (RFC 5322 / MIME)", ja: "元のメッセージソース (MIME)"), systemImage: "chevron.left.forwardslash.chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
                Button(L("复制源码", en: "Copy Source", ja: "ソースをコピー"), action: onCopy)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                Button(L("导出 .eml", en: "Export .eml", ja: ".eml 書き出し"), action: onExport)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                Button(L("关闭")) { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(UniTheme.windowCanvas)

            Divider()

            ScrollView([.vertical, .horizontal]) {
                Text(rawText)
                    .font(.system(size: 11.5, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
            }
            .background(UniTheme.paperSurface)
        }
        .frame(width: 760, height: 540)
    }
}

// MARK: - Foxmail-Style Bottom Collapsible Correspondence History Drawer

private struct CorrespondenceHistoryDrawer: View {
    enum Mode: String, CaseIterable, Identifiable {
        case subjectThread = "同主题往来"
        case senderHistory = "与此人往来"
        var id: String { rawValue }
    }

    let currentMessage: MailMessage
    let threadMessages: [MailMessage]
    let correspondenceMessages: [MailMessage]
    let originColor: Color
    let vibe: VisualVibe
    let defaultExpanded: Bool
    let searchQuery: String
    let expandTrigger: Int
    let onSelectMessage: (MailMessage) -> Void
    let onOpenInNewWindow: (MailMessage) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var isExpanded: Bool = false
    @State private var mode: Mode = .subjectThread
    @State private var hasAppliedInitialState: Bool = false

    private var displayedItems: [MailMessage] {
        switch mode {
        case .subjectThread:
            return threadMessages.isEmpty ? correspondenceMessages : threadMessages
        case .senderHistory:
            return correspondenceMessages.isEmpty ? threadMessages : correspondenceMessages
        }
    }

    private var latestItemInDisplayed: MailMessage? {
        displayedItems.max(by: { $0.date < $1.date })
    }

    private var normalizedSearchTerms: [String] {
        searchQuery
            .split(whereSeparator: { $0.isWhitespace })
            .map(String.init)
            .filter { token in
                let lower = token.lowercased()
                return !lower.isEmpty
                    && !lower.hasPrefix("has:")
                    && !lower.hasPrefix("is:")
                    && !lower.hasPrefix("from:")
                    && !lower.hasPrefix("subject:")
            }
            .map { $0.lowercased() }
    }

    private func itemMatchesSearch(_ item: MailMessage) -> Bool {
        guard !normalizedSearchTerms.isEmpty else { return false }
        let haystack = "\(item.subject) \(item.from.displayLabel) \(item.from.address) \(item.snippet)".lowercased()
        return normalizedSearchTerms.contains(where: { haystack.contains($0) })
    }

    var body: some View {
        let _ = L10n.shared.resolved
        VStack(spacing: 0) {
            // Slim Collapsible Header Strip (always visible when related messages exist)
            HStack(spacing: 10) {
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        isExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 12)
                        Image(systemName: "bubble.left.and.bubble.right.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(originColor)
                        Text(L("往来邮件", en: "History", ja: "やり取り履歴"))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.primary)
                    }
                }
                .buttonStyle(.plain)

                // Segmented Mode Tabs: Current Subject Thread vs Sender History
                HStack(spacing: 4) {
                    if threadMessages.count > 1 {
                        tabButton(title: L("同主题", en: "Same Subject", ja: "同じ件名"), count: threadMessages.count, target: .subjectThread)
                    }
                    if correspondenceMessages.count > 1 {
                        tabButton(title: L("与 \(currentMessage.from.displayLabel)", en: "With \(currentMessage.from.displayLabel)", ja: "\(currentMessage.from.displayLabel) との履歴"), count: correspondenceMessages.count, target: .senderHistory)
                    }
                }

                Spacer()

                if let latest = latestItemInDisplayed, latest.id != currentMessage.id {
                    Button {
                        onSelectMessage(latest)
                    } label: {
                        HStack(spacing: 3.5) {
                            Image(systemName: "arrow.down.to.line")
                                .font(.system(size: 9.5, weight: .semibold))
                            Text(L("跳到最新回复", en: "Jump to Latest", ja: "最新返信へ"))
                                .font(.system(size: 10.5, weight: .semibold))
                        }
                        .foregroundStyle(originColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(originColor.opacity(0.11), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .help(L("快速切换到本往来中最新的一封邮件", en: "Jump directly to the newest reply in this correspondence", ja: "このやり取りの最新メールへ移動"))
                }

                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        isExpanded.toggle()
                    }
                } label: {
                    Text(isExpanded ? L("收起列表", en: "Collapse", ja: "折りたたむ") : L("展开查看", en: "Expand", ja: "展開"))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 7.5)
            .background(vibe.chromeFill(for: colorScheme).opacity(0.85))

            if isExpanded {
                Divider()

                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(displayedItems) { item in
                            CorrespondenceHistoryRow(
                                item: item,
                                isCurrent: item.id == currentMessage.id,
                                isSearchHit: itemMatchesSearch(item),
                                searchQuery: searchQuery,
                                accentColor: originColor,
                                onSelect: { onSelectMessage(item) },
                                onOpenInNewWindow: { onOpenInNewWindow(item) }
                            )
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                }
                .frame(minHeight: 110, maxHeight: 196)
                .background(vibe.listFill(for: colorScheme).opacity(0.75))
            }
        }
        .onAppear {
            if !hasAppliedInitialState {
                hasAppliedInitialState = true
                mode = (threadMessages.count > 1) ? .subjectThread : .senderHistory
                isExpanded = defaultExpanded
            }
        }
        .onChange(of: expandTrigger) { _, _ in
            withAnimation(.easeInOut(duration: 0.18)) {
                mode = (threadMessages.count > 1) ? .subjectThread : .senderHistory
                isExpanded = true
            }
        }
        .onChange(of: threadMessages.count) { _, newCount in
            if newCount > 1 && defaultExpanded && !isExpanded {
                mode = .subjectThread
                isExpanded = true
            } else if newCount <= 1 && mode == .subjectThread && correspondenceMessages.count > 1 {
                mode = .senderHistory
            }
        }
    }

    private func tabButton(title: String, count: Int, target: Mode) -> some View {
        let isActive = (mode == target)
        return Button {
            withAnimation(.easeOut(duration: 0.15)) {
                mode = target
                if !isExpanded { isExpanded = true }
            }
        } label: {
            HStack(spacing: 4) {
                Text(title)
                    .lineLimit(1)
                Text("\(count)")
                    .font(.system(size: 10, weight: .semibold).monospacedDigit())
                    .opacity(0.8)
            }
            .font(.system(size: 11, weight: isActive ? .semibold : .regular))
            .foregroundStyle(isActive ? originColor : .secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                isActive ? originColor.opacity(0.12) : Color.clear,
                in: Capsule()
            )
        }
        .buttonStyle(.plain)
    }
}

/// Individually focusable & VoiceOver-accessible correspondence row (#14) with search-hit badge (#09) and cleaned snippet (#11).
private struct CorrespondenceHistoryRow: View {
    let item: MailMessage
    let isCurrent: Bool
    let isSearchHit: Bool
    let searchQuery: String
    let accentColor: Color
    let onSelect: () -> Void
    let onOpenInNewWindow: () -> Void

    @State private var isHovered = false

    private var isSentByMe: Bool {
        item.folderRole == .sent
    }

    private var cleanedSnippet: String {
        MIMEParser.makeSnippet(from: item.snippet)
    }

    private var accessibleSummary: String {
        let direction = isSentByMe ? L("发出", en: "Sent", ja: "送信") : L("收到", en: "Received", ja: "受信")
        let timeStr = MailDateFormatter.shortRelative(item.date)
        var parts = [direction, item.from.displayLabel, timeStr, item.subject]
        if isSearchHit {
            parts.append(L("命中搜索", en: "Search Match", ja: "検索一致"))
        }
        if isCurrent {
            parts.append(L("当前正在阅读", en: "Currently Open", ja: "現在表示中"))
        }
        return parts.joined(separator: "，")
    }

    var body: some View {
        HStack(spacing: 6) {
            Button(action: onSelect) {
                HStack(spacing: 8) {
                    // Current indicator / Unread dot
                    Circle()
                        .fill(isCurrent ? accentColor : (item.isRead ? Color.clear : accentColor.opacity(0.7)))
                        .frame(width: 6, height: 6)

                    // Direction micro-badge
                    Text(isSentByMe ? L("发", en: "S", ja: "送") : L("收", en: "R", ja: "受"))
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(isSentByMe ? Color.teal : Color.secondary)
                        .frame(width: 17, height: 17)
                        .background(
                            (isSentByMe ? Color.teal : Color.secondary).opacity(0.11),
                            in: RoundedRectangle(cornerRadius: 4, style: .continuous)
                        )

                    Text(item.from.displayLabel)
                        .font(.system(size: 12, weight: isCurrent || !item.isRead ? .semibold : .regular))
                        .foregroundStyle(.primary)
                        .frame(width: 116, alignment: .leading)
                        .lineLimit(1)

                    if isSearchHit {
                        Text(L("命中", en: "Hit", ja: "一致"))
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.orange.opacity(0.14), in: Capsule())
                    }

                    Text(searchQuery.isEmpty ? AttributedString(item.subject) : highlightedSearchText(item.subject, query: searchQuery))
                        .font(.system(size: 12, weight: isCurrent ? .semibold : .regular))
                        .foregroundStyle(isCurrent ? .primary : .secondary)
                        .lineLimit(1)

                    if !cleanedSnippet.isEmpty {
                        Text("— \(cleanedSnippet)")
                            .font(.system(size: 11))
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 6)

                    if item.hasAttachments {
                        Image(systemName: "paperclip")
                            .font(.system(size: 10))
                            .foregroundStyle(.tertiary)
                    }

                    Text(MailDateFormatter.shortRelative(item.date))
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(isCurrent ? accentColor : .secondary)
                        .frame(minWidth: 56, alignment: .trailing)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibleSummary)
            .accessibilityAddTraits(isCurrent ? [.isButton, .isSelected] : [.isButton])

            if isHovered && !isCurrent {
                Button(action: onOpenInNewWindow) {
                    Image(systemName: "macwindow.badge.plus")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
                .help(L("在新的独立窗口打开此邮件", en: "Open in Standalone Window", ja: "別ウィンドウで開く"))
                .accessibilityLabel(L("在独立窗口打开 \(item.subject)"))
                .padding(.trailing, 4)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(isCurrent ? accentColor.opacity(0.11) : (isHovered ? UniTheme.hoverFill : Color.clear))
        )
        .onHover { isHovered = $0 }
    }
}

/// Bridges native macOS 15+ Apple Translation framework cleanly while keeping `.macOS(.v14)` compatibility (#12).
private struct NativeLatestReplyTranslationHost: View {
    let requestToken: Int
    let sourceText: String
    let targetIsEnglish: Bool
    let onResult: @MainActor (String) -> Void
    let onFailure: @MainActor (String) -> Void

    var body: some View {
        #if canImport(Translation)
        if #available(macOS 15.0, *) {
            MacOS15LatestReplyTranslator(
                requestToken: requestToken,
                sourceText: sourceText,
                targetIsEnglish: targetIsEnglish,
                onResult: onResult,
                onFailure: onFailure
            )
        } else {
            Color.clear
                .onChange(of: requestToken) { _, newVal in
                    guard newVal > 0 else { return }
                    onFailure(L("当前 macOS 版本低于 15.0，暂不支持离线翻译引擎，可一键复制最新回复原文。", en: "On-device translation requires macOS 15+. You can copy the isolated latest reply instead.", ja: "オフライン翻訳は macOS 15 以降で利用できます。最新返信の原文をコピーできます。"))
                }
        }
        #else
        Color.clear
            .onChange(of: requestToken) { _, newVal in
                guard newVal > 0 else { return }
                onFailure(L("当前环境未包含系统翻译框架，可一键复制最新回复原文。", en: "System Translation framework unavailable. Copy the latest reply text instead.", ja: "システム翻訳フレームワークが利用できません。"))
            }
        #endif
    }
}

#if canImport(Translation)
@available(macOS 15.0, *)
private struct MacOS15LatestReplyTranslator: View {
    let requestToken: Int
    let sourceText: String
    let targetIsEnglish: Bool
    let onResult: @MainActor (String) -> Void
    let onFailure: @MainActor (String) -> Void

    @State private var configuration: TranslationSession.Configuration? = nil

    var body: some View {
        let textSnapshot = sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        let deliverResult = onResult
        let deliverFailure = onFailure
        Color.clear
            .onChange(of: requestToken) { _, newVal in
                guard newVal > 0 else { return }
                let targetLang = Locale.Language(identifier: targetIsEnglish ? "en" : "zh-Hans")
                if configuration == nil {
                    configuration = TranslationSession.Configuration(source: nil, target: targetLang)
                } else {
                    configuration?.target = targetLang
                    configuration?.invalidate()
                }
            }
            .translationTask(configuration) { @Sendable session in
                guard !textSnapshot.isEmpty else { return }
                do {
                    let response = try await session.translate(textSnapshot)
                    await MainActor.run {
                        deliverResult(response.targetText)
                    }
                } catch {
                    let errDesc = error.localizedDescription
                    await MainActor.run {
                        deliverFailure(L("离线翻译未完成（可能尚未下载语言包或语种相同）：\(errDesc)", en: "Translation could not complete: \(errDesc)", ja: "翻訳を完了できませんでした：\(errDesc)"))
                    }
                }
            }
    }
}
#endif
