import SwiftUI
import AppKit
import UniformTypeIdentifiers
import UniMailCore

struct ComposeSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var viewModel: MailViewModel
    let context: ComposeContext
    var onCloseWindow: (() -> Void)? = nil

    private func closeComposer() {
        if let onCloseWindow {
            onCloseWindow()
        } else {
            dismiss()
        }
    }

    @State private var selectedAccountId: UUID = UUID()
    @State private var toText: String = ""
    @State private var ccText: String = ""
    @State private var bccText: String = ""
    @State private var showCcBcc: Bool = false
    @State private var subject: String = ""
    @State private var bodyText: String = ""
    @State private var attachments: [OutgoingAttachment] = []
    @State private var isSending: Bool = false
    @State private var errorMessage: String? = nil
    @State private var showingSaveTemplatePopover: Bool = false
    @State private var newTemplateName: String = ""
    private enum RecipientField: Hashable {
        case to, cc, bcc
    }

    @State private var isDropTargeted: Bool = false
    @State private var hasInitializedAccount: Bool = false
    @State private var showingCloseGuard: Bool = false
    @State private var showingEmptySubjectAlert: Bool = false
    @State private var showingMissingAttachmentAlert: Bool = false
    @State private var missingAttachmentCue: String = ""
    @State private var showingMarkdownPreview: Bool = false
    @State private var showingSchedulePopover: Bool = false
    @State private var scheduledDate: Date = Date().addingTimeInterval(3600)
    @State private var mailPriority: MailPriority = .normal
    @State private var requestReadReceipt: Bool = false
    @State private var sendIndividually: Bool = false
    @State private var appliedSignatureBlock: String = ""
    @State private var activeDraftId: String? = nil
    @State private var lastAutoSavedAt: Date? = nil
    @State private var lastAutoSavedFingerprint: String = ""
    @State private var richController = RichTextEditorController()
    @State private var useRichTextEditor: Bool = true
    @State private var selectedFromAlias: String = ""
    @State private var showingInsertLinkPopover: Bool = false
    @State private var linkTitleInput: String = ""
    @State private var linkURLInput: String = "https://"
    @State private var includeQuotedOriginal: Bool = true
    @State private var expandQuotedPreview: Bool = true
    @FocusState private var focusedRecipientField: RecipientField?

    private var selectedAccount: MailAccount? {
        viewModel.accounts.first(where: { $0.id == selectedAccountId }) ?? viewModel.accounts.first
    }

    private var totalAttachmentBytes: Int {
        attachments.reduce(0) { $0 + $1.data.count }
    }

    private var hasUnsavedChanges: Bool {
        let bodyStripped = bodyText.replacingOccurrences(of: appliedSignatureBlock, with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return !toText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !bodyStripped.isEmpty
            || !attachments.isEmpty
    }

    private func autocompleteSuggestions(for field: RecipientField, rawText: String) -> [EmailAddress] {
        guard focusedRecipientField == field else { return [] }
        let parts = rawText
            .replacingOccurrences(of: "，", with: ",")
            .replacingOccurrences(of: ";", with: ",")
            .components(separatedBy: ",")
        let token = (parts.last ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !token.isEmpty else { return [] }
        let alreadyEntered = Set(parts.dropLast().map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
        return viewModel.recentContacts.filter { contact in
            let addr = contact.address.lowercased()
            let name = (contact.name ?? "").lowercased()
            if alreadyEntered.contains(addr) { return false }
            return addr.contains(token) || name.contains(token)
        }
        .prefix(5)
        .map { $0 }
    }

    private var canSend: Bool {
        !isSending && !toText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !viewModel.accounts.isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            // Top Window Header
            HStack(spacing: 10) {
                if let acc = selectedAccount {
                    ProviderBadgeIcon(
                        shortText: ProviderCatalog.preset(forId: acc.providerId).shortBadge,
                        color: acc.color.swiftUIColor,
                        size: 24
                    )
                }

                Text(context.title)
                    .font(.system(size: 16, weight: .bold))

                Spacer()

                // Insert Built-in or Custom Template Menu
                Menu {
                    let customTemplates = viewModel.templates.filter { !$0.isBuiltIn }
                    let builtInTemplates = viewModel.templates.filter(\.isBuiltIn)

                    if !customTemplates.isEmpty {
                        Section("自定义模板") {
                            ForEach(customTemplates) { tpl in
                                Button(tpl.name) { applyTemplate(tpl) }
                            }
                        }
                    }

                    Section("内置常用模板") {
                        ForEach(builtInTemplates) { tpl in
                            Button("\(tpl.name) · \(tpl.category)") { applyTemplate(tpl) }
                        }
                    }

                    Divider()

                    Button("管理全部模板…") {
                        viewModel.openTool(.templates)
                    }
                } label: {
                    Label("套用模板", systemImage: "doc.text.fill")
                        .font(.system(size: 12, weight: .medium))
                }
                .menuStyle(.borderedButton)
                .controlSize(.small)

                // Save current draft as a reusable custom template
                Button {
                    newTemplateName = subject.isEmpty ? "" : subject
                    showingSaveTemplatePopover = true
                } label: {
                    Label("存为模板", systemImage: "bookmark.fill")
                        .font(.system(size: 12, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(subject.isEmpty && bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .popover(isPresented: $showingSaveTemplatePopover, arrowEdge: .bottom) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("保存当前内容为自定义模板")
                            .font(.system(size: 12.5, weight: .semibold))
                        TextField("输入模板名称（如：月度汇报）", text: $newTemplateName)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 240)
                        HStack {
                            Spacer()
                            Button("取消") { showingSaveTemplatePopover = false }
                                .controlSize(.small)
                            Button("保存") {
                                let name = newTemplateName.trimmingCharacters(in: .whitespacesAndNewlines)
                                guard !name.isEmpty else { return }
                                let tpl = MailTemplate(
                                    name: name,
                                    category: "自定义",
                                    subject: subject,
                                    body: bodyText,
                                    isBuiltIn: false
                                )
                                Task { await viewModel.saveTemplate(tpl) }
                                showingSaveTemplatePopover = false
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                            .disabled(newTemplateName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                    .padding(14)
                }

                Button {
                    attemptClose()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 17))
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 13)
            .background(UniTheme.windowCanvas)

            Divider()

            // Structured Header Fields
            VStack(spacing: 0) {
                // From Account Selector + Optional Alias + Quick Multi-Signature Switcher
                HStack(spacing: 10) {
                    Text("发件人")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .frame(width: 54, alignment: .trailing)

                    Picker("发件账号", selection: $selectedAccountId) {
                        ForEach(viewModel.accounts) { acc in
                            Text("\(acc.displayName)  <\(acc.emailAddress)>")
                                .tag(acc.id)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)

                    if let acc = selectedAccount, !acc.senderAliases.isEmpty {
                        Picker("别名", selection: $selectedFromAlias) {
                            Text("主邮箱").tag("")
                            ForEach(acc.senderAliases, id: \.self) { alias in
                                Text("别名：\(alias)").tag(alias)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .frame(maxWidth: 185)
                        .help("选择发件别名地址")
                    }

                    if let acc = selectedAccount, let replyTo = acc.replyToAddress, !replyTo.isEmpty {
                        Text("回复至：\(replyTo)")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }

                    Spacer()

                    if let acc = selectedAccount {
                        AccountSignaturePopoverButton(
                            account: acc,
                            viewModel: viewModel,
                            onApplySignature: { sigContent in
                                applyCustomSignatureText(sigContent)
                            }
                        )
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 8)

                Divider().padding(.leading, 82)

                // To field (Foxmail / Apple Mail Token Chips + live email validation)
                HStack(alignment: .top, spacing: 10) {
                    Text("收件人")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .frame(width: 54, alignment: .trailing)
                        .padding(.top, 4)

                    RecipientTokenInputField(
                        rawText: $toText,
                        placeholder: "输入收件人邮箱，回车或逗号确认",
                        isFocused: focusedRecipientField == .to,
                        onFocusChange: { focused in
                            if focused { focusedRecipientField = .to }
                        }
                    )

                    Button(showCcBcc ? "隐藏抄送" : "抄送 / 密送") {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            showCcBcc.toggle()
                        }
                    }
                    .buttonStyle(.link)
                    .font(.caption)
                    .padding(.top, 4)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 7)

                recipientSuggestionsBar(for: .to, binding: $toText)

                if showCcBcc {
                    Divider().padding(.leading, 82)
                    HStack(alignment: .top, spacing: 10) {
                        Text("抄送")
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                            .frame(width: 54, alignment: .trailing)
                            .padding(.top, 4)
                        RecipientTokenInputField(
                            rawText: $ccText,
                            placeholder: "可选，输入抄送邮箱后回车或逗号确认",
                            isFocused: focusedRecipientField == .cc,
                            onFocusChange: { focused in
                                if focused { focusedRecipientField = .cc }
                            }
                        )
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 7)

                    recipientSuggestionsBar(for: .cc, binding: $ccText)

                    Divider().padding(.leading, 82)
                    HStack(alignment: .top, spacing: 10) {
                        Text("密送")
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                            .frame(width: 54, alignment: .trailing)
                            .padding(.top, 4)
                        RecipientTokenInputField(
                            rawText: $bccText,
                            placeholder: "可选，输入密送邮箱后回车或逗号确认",
                            isFocused: focusedRecipientField == .bcc,
                            onFocusChange: { focused in
                                if focused { focusedRecipientField = .bcc }
                            }
                        )
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 7)

                    recipientSuggestionsBar(for: .bcc, binding: $bccText)
                }

                Divider().padding(.leading, 82)

                // Subject field
                HStack(spacing: 10) {
                    Text("主题")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .frame(width: 54, alignment: .trailing)
                    TextField("输入邮件主题", text: $subject)
                        .textFieldStyle(.plain)
                        .font(.system(size: 14, weight: .semibold))
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
            }
            .background(UniTheme.paperSurface)

            // Attachments Strip
            if !attachments.isEmpty {
                Divider()
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(attachments) { att in
                            let style = AttachmentIconStyle.iconAndColor(for: att.filename, mimeType: att.mimeType)
                            HStack(spacing: 6) {
                                Image(systemName: style.symbol)
                                    .font(.system(size: 12))
                                    .foregroundStyle(style.color)
                                Text(att.filename)
                                    .font(.system(size: 12, weight: .medium))
                                    .lineLimit(1)
                                Text(ByteCountFormatter.string(fromByteCount: Int64(att.data.count), countStyle: .file))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                Button {
                                    attachments.removeAll { $0.id == att.id }
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 12))
                                        .foregroundStyle(.tertiary)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(UniTheme.elevatedSurface, in: Capsule())
                            .overlay(
                                Capsule().strokeBorder(UniTheme.hairline, lineWidth: 1)
                            )
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 8)
                }
                .background(UniTheme.windowCanvas)
            }

            // Inline Error Banner
            if let err = errorMessage {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                    Text(err)
                        .font(.caption)
                        .foregroundStyle(.red)
                    Spacer()
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 7)
                .background(Color.red.opacity(0.08))
            }

            Divider()

            // Rich WYSIWYG / Markdown Dual-Mode Formatting Toolbar
            HStack(spacing: 4) {
                if useRichTextEditor {
                    // Font Size Menu
                    Menu {
                        Button("小号 (12pt)") { richController.setFontSize(12) }
                        Button("标准 (14pt)") { richController.setFontSize(14) }
                        Button("较大 (17pt)") { richController.setFontSize(17) }
                        Button("大标题 (21pt)") { richController.setFontSize(21) }
                    } label: {
                        Image(systemName: "textformat.size")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 24, height: 22)
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .frame(width: 24, height: 22)
                    .help("正文字号")

                    ComposeFormatButton(icon: "bold", helpText: "粗体 (⌘B)") {
                        richController.toggleBold()
                    }
                    ComposeFormatButton(icon: "italic", helpText: "斜体 (⌘I)") {
                        richController.toggleItalic()
                    }
                    ComposeFormatButton(icon: "underline", helpText: "下划线 (⌘U)") {
                        richController.toggleUnderline()
                    }
                    ComposeFormatButton(icon: "strikethrough", helpText: "删除线") {
                        richController.toggleStrikethrough()
                    }

                    Divider().frame(height: 14).padding(.horizontal, 2)

                    // Text Color Menu
                    Menu {
                        Button("默认文字色") { richController.setTextColor(.textColor) }
                        Button("强调红") { richController.setTextColor(.systemRed) }
                        Button("商务蓝") { richController.setTextColor(.systemBlue) }
                        Button("森林绿") { richController.setTextColor(.systemGreen) }
                        Button("琥珀橙") { richController.setTextColor(.systemOrange) }
                        Button("典雅紫") { richController.setTextColor(.systemPurple) }
                        Button("柔和灰") { richController.setTextColor(.secondaryLabelColor) }
                    } label: {
                        Image(systemName: "paintpalette")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 24, height: 22)
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .frame(width: 24, height: 22)
                    .help("文字颜色")

                    // Background Highlight Menu
                    Menu {
                        Button("清除高亮") { richController.setHighlightColor(nil) }
                        Button("荧光黄高亮") { richController.setHighlightColor(NSColor.systemYellow.withAlphaComponent(0.35)) }
                        Button("浅绿高亮") { richController.setHighlightColor(NSColor.systemGreen.withAlphaComponent(0.25)) }
                        Button("浅蓝高亮") { richController.setHighlightColor(NSColor.systemBlue.withAlphaComponent(0.20)) }
                        Button("浅粉高亮") { richController.setHighlightColor(NSColor.systemPink.withAlphaComponent(0.22)) }
                    } label: {
                        Image(systemName: "highlighter")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 24, height: 22)
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .frame(width: 24, height: 22)
                    .help("文字背景高亮")

                    Divider().frame(height: 14).padding(.horizontal, 2)

                    ComposeFormatButton(icon: "text.alignleft", helpText: "左对齐") {
                        richController.setAlignment(.left)
                    }
                    ComposeFormatButton(icon: "text.aligncenter", helpText: "居中对齐") {
                        richController.setAlignment(.center)
                    }
                    ComposeFormatButton(icon: "text.alignright", helpText: "右对齐") {
                        richController.setAlignment(.right)
                    }
                    ComposeFormatButton(icon: "list.bullet", helpText: "项目符号列表") {
                        richController.insertBulletList()
                    }

                    Divider().frame(height: 14).padding(.horizontal, 2)

                    // Table Insert Menu
                    Menu {
                        Button("插入 2 × 3 表格") { richController.insertTable(rows: 2, columns: 3) }
                        Button("插入 3 × 3 表格") { richController.insertTable(rows: 3, columns: 3) }
                        Button("插入 4 × 4 表格") { richController.insertTable(rows: 4, columns: 4) }
                    } label: {
                        Image(systemName: "tablecells")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 24, height: 22)
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .frame(width: 24, height: 22)
                    .help("在正文中插入表格")

                    ComposeFormatButton(icon: "link", helpText: "插入超链接") {
                        linkTitleInput = ""
                        linkURLInput = "https://"
                        showingInsertLinkPopover = true
                    }
                    .popover(isPresented: $showingInsertLinkPopover, arrowEdge: .bottom) {
                        VStack(alignment: .leading, spacing: 9) {
                            Text("插入超链接")
                                .font(.system(size: 12.5, weight: .semibold))
                            TextField("显示文字（如：项目文档）", text: $linkTitleInput)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 240)
                            TextField("链接地址（https://...）", text: $linkURLInput)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 240)
                            HStack {
                                Spacer()
                                Button("取消") { showingInsertLinkPopover = false }
                                    .controlSize(.small)
                                Button("插入") {
                                    richController.insertLink(title: linkTitleInput, urlString: linkURLInput)
                                    showingInsertLinkPopover = false
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                                .disabled(linkTitleInput.trimmingCharacters(in: .whitespaces).isEmpty || URL(string: linkURLInput) == nil)
                            }
                        }
                        .padding(14)
                    }

                    ComposeFormatButton(icon: "photo.badge.plus", helpText: "正文内嵌图片（图文混排）") {
                        pickInlineImageForRichEditor()
                    }
                } else {
                    ComposeFormatButton(icon: "bold", helpText: "插入粗体 (**文本**)") {
                        bodyText += "**加粗内容**"
                    }
                    ComposeFormatButton(icon: "italic", helpText: "插入斜体 (*文本*)") {
                        bodyText += "*斜体内容*"
                    }
                    ComposeFormatButton(icon: "chevron.left.forwardslash.chevron.right", helpText: "插入行内代码 (`code`)") {
                        bodyText += "`代码`"
                    }
                    ComposeFormatButton(icon: "list.bullet", helpText: "插入项目列表") {
                        bodyText += (bodyText.isEmpty || bodyText.hasSuffix("\n") ? "" : "\n") + "- 列表项"
                    }
                    ComposeFormatButton(icon: "text.quote", helpText: "插入引用块") {
                        bodyText += (bodyText.isEmpty || bodyText.hasSuffix("\n") ? "" : "\n") + "> 引用内容"
                    }
                    ComposeFormatButton(icon: "link", helpText: "插入超链接") {
                        bodyText += "[链接文字](https://example.com)"
                    }
                }

                Spacer()

                if !useRichTextEditor {
                    Button {
                        withAnimation(.easeInOut(duration: 0.14)) {
                            showingMarkdownPreview.toggle()
                        }
                    } label: {
                        Label(showingMarkdownPreview ? "返回编辑" : "排版预览", systemImage: showingMarkdownPreview ? "pencil" : "eye")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }

                Button {
                    withAnimation(.easeInOut(duration: 0.14)) {
                        useRichTextEditor.toggle()
                        viewModel.preferRichTextCompose = useRichTextEditor
                        showingMarkdownPreview = false
                    }
                } label: {
                    Label(useRichTextEditor ? "富文本" : "Markdown", systemImage: useRichTextEditor ? "textformat" : "chevron.left.forwardslash.chevron.right")
                        .font(.system(size: 10.5, weight: .semibold))
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .help(useRichTextEditor ? "当前为所见即所得富文本模式（点击切换 Markdown）" : "当前为 Markdown 模式（点击切换所见即所得富文本）")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .background(UniTheme.windowCanvas)

            Divider()

            // Comfortable Writing Canvas + Live Preserved-Format Quoted Original HTML (Foxmail-style)
            if let quotedHTML = context.quotedBlockHTML {
                VSplitView {
                    composeEditorCanvas
                        .frame(minHeight: 150, maxHeight: .infinity)

                    VStack(spacing: 0) {
                        HStack(spacing: 8) {
                            Button {
                                withAnimation(.easeInOut(duration: 0.16)) {
                                    expandQuotedPreview.toggle()
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: expandQuotedPreview ? "chevron.down" : "chevron.right")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(.secondary)
                                    Image(systemName: "quote.opening")
                                        .font(.system(size: 11))
                                        .foregroundStyle(Color.accentColor)
                                    Text(context.quotedSummaryTitle ?? "原始邮件内容")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Text("原格式保留")
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .foregroundStyle(.green)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1.5)
                                        .background(Color.green.opacity(0.12), in: Capsule())
                                }
                            }
                            .buttonStyle(.plain)

                            Spacer()

                            Toggle("发送时包含原邮件", isOn: $includeQuotedOriginal)
                                .toggleStyle(.switch)
                                .controlSize(.mini)
                                .font(.system(size: 11))
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(UniTheme.windowCanvas)

                        if includeQuotedOriginal && expandQuotedPreview {
                            Divider()
                            HTMLMailWebView(
                                messageKey: "compose-quote-\(context.id.uuidString)",
                                htmlContent: quotedHTML,
                                allowRemoteImages: viewModel.autoLoadRemoteImages,
                                fontScale: viewModel.readerFontScale,
                                colorScheme: colorScheme
                            )
                            .padding(.horizontal, 12)
                            .background(UniTheme.paperSurface)
                        }
                    }
                    .frame(
                        minHeight: (includeQuotedOriginal && expandQuotedPreview) ? 140 : 34,
                        maxHeight: (includeQuotedOriginal && expandQuotedPreview) ? .infinity : 34
                    )
                }
            } else {
                composeEditorCanvas
            }

            Divider()

            // Bottom Action & Status Bar
            HStack(spacing: 8) {
                Button {
                    pickAttachments()
                } label: {
                    let sizeHint = attachments.isEmpty
                        ? "添加附件"
                        : "附件 \(attachments.count)（\(ByteCountFormatter.string(fromByteCount: Int64(totalAttachmentBytes), countStyle: .file))）"
                    Label(sizeHint, systemImage: "paperclip")
                        .font(.system(size: 12))
                }
                .buttonStyle(.bordered)
                .disabled(isSending)

                Button {
                    pasteScreenshotFromClipboard()
                } label: {
                    Label("粘贴截图", systemImage: "photo.on.rectangle.angled")
                        .font(.system(size: 12))
                }
                .buttonStyle(.bordered)
                .keyboardShortcut("v", modifiers: [.command, .shift])
                .help("将剪贴板中的截图直接附加为 PNG 图片 (⌘⇧V)")
                .disabled(isSending)

                Menu {
                    Toggle("分别发送（群发单显）", isOn: $sendIndividually)
                    Toggle("请求已读回执", isOn: $requestReadReceipt)
                    Divider()
                    Picker("邮件优先级", selection: $mailPriority) {
                        ForEach(MailPriority.allCases) { p in
                            Text(p.displayName).tag(p)
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: (sendIndividually || requestReadReceipt || mailPriority != .normal) ? "slider.horizontal.3" : "ellipsis.circle")
                            .font(.system(size: 12))
                        if sendIndividually {
                            Text("分别发送").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.accentColor)
                        } else if mailPriority == .high {
                            Text("重要").font(.system(size: 11, weight: .semibold)).foregroundStyle(.red)
                        } else if requestReadReceipt {
                            Text("已读回执").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.accentColor)
                        }
                    }
                }
                .menuStyle(.borderedButton)
                .fixedSize()
                .help("分别发送（群发单显）、邮件优先级与已读回执")
                .disabled(isSending)

                if totalAttachmentBytes > 20 * 1024 * 1024 {
                    Text("超过 20MB，部分邮局可能拒收")
                        .font(.caption2)
                        .foregroundStyle(.orange)
                } else {
                    Text("\(bodyText.count) 字")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }

                if let savedAt = lastAutoSavedAt {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark.icloud")
                            .font(.system(size: 10.5))
                        Text("草稿已自动保存 \(MailDateFormatter.shortRelative(savedAt))")
                            .font(.system(size: 11).monospacedDigit())
                    }
                    .foregroundStyle(.tertiary)
                }

                Spacer()

                Button {
                    Task { await saveDraftAndClose() }
                } label: {
                    Label("存草稿", systemImage: "tray.and.arrow.down")
                        .font(.system(size: 12))
                }
                .buttonStyle(.bordered)
                .disabled(isSending || !hasUnsavedChanges)

                Button {
                    scheduledDate = Date().addingTimeInterval(3600)
                    showingSchedulePopover = true
                } label: {
                    Label("定时", systemImage: "clock")
                        .font(.system(size: 12))
                }
                .buttonStyle(.bordered)
                .disabled(!canSend)
                .help("定时发送邮件")
                .popover(isPresented: $showingSchedulePopover, arrowEdge: .top) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("定时发送")
                            .font(.system(size: 13, weight: .bold))
                        HStack(spacing: 6) {
                            Button("1 小时后") {
                                scheduledDate = Date().addingTimeInterval(3600)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            Button("今晚 20:00") {
                                let cal = Calendar.current
                                if let tonight = cal.date(bySettingHour: 20, minute: 0, second: 0, of: Date()) {
                                    scheduledDate = tonight > Date() ? tonight : cal.date(byAdding: .day, value: 1, to: tonight) ?? tonight
                                }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            Button("明早 09:00") {
                                let cal = Calendar.current
                                if let tomorrow = cal.date(byAdding: .day, value: 1, to: Date()),
                                   let nine = cal.date(bySettingHour: 9, minute: 0, second: 0, of: tomorrow) {
                                    scheduledDate = nine
                                }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                        DatePicker("发送时间", selection: $scheduledDate, in: Date().addingTimeInterval(60)..., displayedComponents: [.date, .hourAndMinute])
                            .labelsHidden()
                        HStack {
                            Spacer()
                            Button("确认定时发送") {
                                showingSchedulePopover = false
                                Task { await scheduleSendAt(scheduledDate) }
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                    }
                    .padding(14)
                    .frame(width: 280)
                }

                Button {
                    if subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        showingEmptySubjectAlert = true
                    } else if let cue = MissingAttachmentDetector.detectMissingCue(
                        subject: subject,
                        body: bodyText,
                        hasAttachments: !attachments.isEmpty
                    ) {
                        missingAttachmentCue = cue
                        showingMissingAttachmentAlert = true
                    } else {
                        Task { await sendNow() }
                    }
                } label: {
                    if isSending {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.small)
                            Text("发送中…")
                        }
                        .padding(.horizontal, 6)
                    } else {
                        Label("发送邮件 (⌘↩)", systemImage: "paperplane.fill")
                            .fontWeight(.semibold)
                            .padding(.horizontal, 6)
                    }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(!canSend)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 11)
            .background(UniTheme.windowCanvas)
        }
        .frame(minWidth: 640, idealWidth: 780, maxWidth: .infinity, minHeight: 500, idealHeight: 620, maxHeight: .infinity)
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 2.5, dash: [7, 5]))
                    .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay {
                        VStack(spacing: 8) {
                            Image(systemName: "arrow.down.doc.fill")
                                .font(.system(size: 32))
                                .foregroundStyle(Color.accentColor)
                            Text("松开鼠标添加文件为邮件附件")
                                .font(.system(size: 14, weight: .semibold))
                        }
                    }
                    .padding(8)
                    .allowsHitTesting(false)
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            handleDroppedProviders(providers)
        }
        .onAppear {
            guard !hasInitializedAccount else { return }
            let initialAccId = context.defaultAccountId ?? viewModel.accounts.first?.id ?? UUID()
            selectedAccountId = initialAccId
            let trimmedTo = context.initialTo.trimmingCharacters(in: .whitespacesAndNewlines)
            toText = trimmedTo.isEmpty ? "" : (trimmedTo.hasSuffix(",") ? "\(trimmedTo) " : "\(trimmedTo), ")
            let trimmedCc = context.initialCc.trimmingCharacters(in: .whitespacesAndNewlines)
            ccText = trimmedCc.isEmpty ? "" : (trimmedCc.hasSuffix(",") ? "\(trimmedCc) " : "\(trimmedCc), ")
            showCcBcc = !trimmedCc.isEmpty
            subject = context.initialSubject
            bodyText = context.initialBody
            attachments = context.initialAttachments
            sendIndividually = context.initialSendIndividually
            activeDraftId = context.existingDraftId
            useRichTextEditor = viewModel.preferRichTextCompose
            selectedFromAlias = ""
            if context.existingDraftId == nil && !bodyText.contains("\n--\n") {
                applyAccountSignature(for: initialAccId)
            }
            if useRichTextEditor {
                richController.setPlainText(bodyText)
            }
            hasInitializedAccount = true
        }
        .task {
            // Silent auto-save draft protection every 25 seconds when there are unsaved edits
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(25))
                guard !Task.isCancelled, hasInitializedAccount, hasUnsavedChanges, !isSending else { continue }
                let fingerprint = "\(selectedAccountId.uuidString)|\(toText)|\(ccText)|\(bccText)|\(subject)|\(bodyText)|\(attachments.count)"
                guard fingerprint != lastAutoSavedFingerprint else { continue }
                let draft = buildOutgoingDraft(
                    toList: parseRecipients(toText),
                    ccList: parseRecipients(ccText),
                    bccList: parseRecipients(bccText)
                )
                if let savedId = await viewModel.autoSaveDraft(draft, existingDraftId: activeDraftId) {
                    activeDraftId = savedId
                    lastAutoSavedFingerprint = fingerprint
                    lastAutoSavedAt = Date()
                }
            }
        }
        .onChange(of: selectedAccountId) { _, newAccId in
            guard hasInitializedAccount else { return }
            selectedFromAlias = ""
            applyAccountSignature(for: newAccId)
        }
        .alert("是否将当前内容保存为草稿？", isPresented: $showingCloseGuard) {
            Button("保存至草稿箱") {
                Task { await saveDraftAndClose() }
            }
            Button("放弃修改", role: .destructive) {
                closeComposer()
            }
            Button("继续编辑", role: .cancel) {}
        } message: {
            Text("保存后可随时在侧边栏「草稿箱」中重新打开继续编写。")
        }
        .alert("邮件主题为空，确定直接发送吗？", isPresented: $showingEmptySubjectAlert) {
            Button("仍然发送") {
                if let cue = MissingAttachmentDetector.detectMissingCue(
                    subject: subject,
                    body: bodyText,
                    hasAttachments: !attachments.isEmpty
                ) {
                    missingAttachmentCue = cue
                    showingMissingAttachmentAlert = true
                } else {
                    Task { await sendNow() }
                }
            }
            Button("返回补充主题", role: .cancel) {}
        }
        .alert("忘记添加附件？", isPresented: $showingMissingAttachmentAlert) {
            Button("添加附件") {
                pickAttachments()
            }
            Button("仍然发送", role: .destructive) {
                Task { await sendNow() }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("邮件中提到了「\(missingAttachmentCue)」，但当前尚未添加任何附件。确定要直接发送吗？")
        }
    }

    @ViewBuilder
    private func recipientSuggestionsBar(for field: RecipientField, binding: Binding<String>) -> some View {
        let suggestions = autocompleteSuggestions(for: field, rawText: binding.wrappedValue)
        if !suggestions.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(suggestions, id: \.address) { contact in
                        Button {
                            applyAutocompleteContact(contact, to: binding)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "person.crop.circle.fill")
                                    .font(.system(size: 11))
                                    .foregroundStyle(Color.accentColor)
                                Text(contact.name?.isEmpty == false ? "\(contact.name!) <\(contact.address)>" : contact.address)
                                    .font(.system(size: 11.5))
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Color.accentColor.opacity(0.09), in: Capsule())
                            .overlay(Capsule().strokeBorder(Color.accentColor.opacity(0.24), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.leading, 82)
                .padding(.trailing, 18)
                .padding(.bottom, 8)
            }
            .transition(.opacity)
        }
    }

    private func attemptClose() {
        if hasUnsavedChanges && !isSending {
            showingCloseGuard = true
        } else {
            closeComposer()
        }
    }

    private func applyAutocompleteContact(_ contact: EmailAddress, to binding: Binding<String>) {
        var parts = binding.wrappedValue
            .replacingOccurrences(of: "，", with: ",")
            .replacingOccurrences(of: ";", with: ",")
            .components(separatedBy: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        if !parts.isEmpty {
            parts.removeLast()
        }
        let formatted = (contact.name?.isEmpty == false) ? "\(contact.name!) <\(contact.address)>" : contact.address
        parts.append(formatted)
        binding.wrappedValue = parts.joined(separator: ", ") + ", "
    }

    private func applyAccountSignature(for accountId: UUID) {
        let sig = viewModel.signature(forAccount: accountId).trimmingCharacters(in: .whitespacesAndNewlines)
        applyCustomSignatureText(sig)
    }

    private func applyCustomSignatureText(_ rawSig: String) {
        let sig = rawSig.trimmingCharacters(in: .whitespacesAndNewlines)
        let oldBlock = appliedSignatureBlock
        let newBlock = sig.isEmpty ? "" : "\n\n--\n\(sig)"

        if !oldBlock.isEmpty, let range = bodyText.range(of: oldBlock, options: .backwards) {
            bodyText.replaceSubrange(range, with: newBlock)
        } else if !newBlock.isEmpty {
            bodyText += newBlock
        }
        if useRichTextEditor {
            richController.replacePlainSubstring(oldBlock, with: newBlock)
        }
        appliedSignatureBlock = newBlock
    }

    private func pickInlineImageForRichEditor() {
        let panel = NSOpenPanel()
        panel.title = "选择要内嵌到正文的本地图片"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.image]
        guard panel.runModal() == .OK, let url = panel.url, let img = NSImage(contentsOf: url) else { return }
        richController.insertInlineImage(img, filename: url.lastPathComponent)
    }

    private func handleDroppedProviders(_ providers: [NSItemProvider]) -> Bool {
        var accepted = false
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                accepted = true
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    let url: URL?
                    if let data = item as? Data {
                        url = URL(dataRepresentation: data, relativeTo: nil)
                    } else if let u = item as? URL {
                        url = u
                    } else {
                        url = nil
                    }
                    guard let fileURL = url,
                          !fileURL.hasDirectoryPath,
                          let fileData = try? Data(contentsOf: fileURL) else { return }
                    let mime = UTType(filenameExtension: fileURL.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
                    let att = OutgoingAttachment(filename: fileURL.lastPathComponent, mimeType: mime, data: fileData)
                    DispatchQueue.main.async {
                        self.attachments.append(att)
                    }
                }
            }
        }
        return accepted
    }

    private func saveDraftAndClose() async {
        let draft = buildOutgoingDraft(
            toList: parseRecipients(toText),
            ccList: parseRecipients(ccText),
            bccList: parseRecipients(bccText)
        )
        await viewModel.saveDraft(draft, existingDraftId: activeDraftId)
        closeComposer()
    }

    private func applyTemplate(_ template: MailTemplate) {
        let senderName = selectedAccount?.displayName ?? "我"
        let recipientName = parseRecipients(toText).first?.displayLabel
        let rendered = template.rendered(senderName: senderName, recipientName: recipientName)
        if subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            subject = rendered.subject
        }
        if bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            bodyText = rendered.body
        } else {
            bodyText = rendered.body + "\n\n" + bodyText
        }
        if useRichTextEditor {
            richController.setPlainText(bodyText)
        }
    }

    private func pasteScreenshotFromClipboard() {
        let pb = NSPasteboard.general
        var pngData: Data? = pb.data(forType: .png)
        if pngData == nil, let tiff = pb.data(forType: .tiff),
           let rep = NSBitmapImageRep(data: tiff) {
            pngData = rep.representation(using: .png, properties: [:])
        }
        if pngData == nil, let img = NSImage(pasteboard: pb),
           let tiff = img.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff) {
            pngData = rep.representation(using: .png, properties: [:])
        }
        guard let data = pngData, !data.isEmpty else {
            errorMessage = "剪贴板中没有图片（可先用 ⌃⌘⇧4 截屏到剪贴板，再点「粘贴截图」）"
            return
        }
        errorMessage = nil
        let fmt = DateFormatter()
        fmt.dateFormat = "HHmmss"
        let filename = "截图-\(fmt.string(from: Date())).png"
        attachments.append(OutgoingAttachment(filename: filename, mimeType: "image/png", data: data))
    }

    private func pickAttachments() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        if panel.runModal() == .OK {
            let urls = panel.urls
            Task.detached(priority: .userInitiated) {
                var loaded: [OutgoingAttachment] = []
                for url in urls {
                    if let data = try? Data(contentsOf: url) {
                        let mime = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
                        loaded.append(OutgoingAttachment(filename: url.lastPathComponent, mimeType: mime, data: data))
                    }
                }
                await MainActor.run {
                    self.attachments.append(contentsOf: loaded)
                }
            }
        }
    }

    private func parseRecipients(_ raw: String) -> [EmailAddress] {
        let normalized = raw.replacingOccurrences(of: ";", with: ",")
            .replacingOccurrences(of: "，", with: ",")
        return MIMEParser.parseAddressList(normalized)
    }

    @ViewBuilder
    private var composeEditorCanvas: some View {
        if useRichTextEditor {
            RichTextComposeEditor(
                controller: richController,
                plainTextMirror: $bodyText,
                initialText: bodyText
            )
            .background(UniTheme.paperSurface)
        } else if showingMarkdownPreview {
            HTMLMailWebView(
                htmlContent: MarkdownEmailRenderer.renderHTML(from: bodyText),
                allowRemoteImages: true,
                fontScale: viewModel.readerFontScale,
                colorScheme: colorScheme
            )
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(UniTheme.paperSurface)
        } else {
            TextEditor(text: $bodyText)
                .font(.system(size: 14.5))
                .lineSpacing(5)
                .scrollContentBackground(.hidden)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(UniTheme.paperSurface)
        }
    }

    private func buildOutgoingDraft(toList: [EmailAddress], ccList: [EmailAddress], bccList: [EmailAddress]) -> OutgoingMessage {
        let rawUserPlainText: String
        let rawUserHTML: String?
        var finalAttachments = attachments

        if useRichTextEditor {
            let exported = richController.exportPayload()
            rawUserPlainText = exported.plainText.isEmpty ? bodyText : exported.plainText
            rawUserHTML = exported.htmlBody.isEmpty ? nil : exported.htmlBody
            finalAttachments.append(contentsOf: exported.inlineAttachments)
        } else {
            rawUserPlainText = bodyText
            rawUserHTML = MarkdownEmailRenderer.containsMarkdownFormatting(bodyText)
                ? MarkdownEmailRenderer.renderHTML(from: bodyText)
                : nil
        }

        let finalPlainText: String
        let finalHTML: String?
        if includeQuotedOriginal, let quotedHTML = context.quotedBlockHTML {
            finalHTML = QuotedEmailHTMLBuilder.composeFullHTML(
                userHTML: rawUserHTML,
                userPlainText: rawUserPlainText,
                quotedBlockHTML: quotedHTML
            )
            if let quotedPlain = context.quotedPlainTextFallback, !quotedPlain.isEmpty {
                finalPlainText = rawUserPlainText.isEmpty ? quotedPlain : "\(rawUserPlainText)\n\n\(quotedPlain)"
            } else {
                finalPlainText = rawUserPlainText
            }
            finalAttachments.append(contentsOf: context.quotedInlineAttachments)
        } else {
            finalPlainText = rawUserPlainText
            finalHTML = rawUserHTML
        }

        let configuredReplyTo: EmailAddress? = selectedAccount?.replyToAddress.flatMap { addr in
            addr.contains("@") ? EmailAddress(name: selectedAccount?.displayName, address: addr) : nil
        }

        return OutgoingMessage(
            fromAccountId: selectedAccountId,
            to: toList,
            cc: ccList,
            bcc: bccList,
            subject: subject.trimmingCharacters(in: .whitespacesAndNewlines),
            textBody: finalPlainText,
            htmlBody: finalHTML,
            inReplyTo: context.inReplyTo,
            references: context.references,
            attachments: finalAttachments,
            priority: mailPriority,
            requestReadReceipt: requestReadReceipt,
            sendIndividually: sendIndividually,
            replyTo: configuredReplyTo,
            fromAliasAddress: selectedFromAlias.isEmpty ? nil : selectedFromAlias
        )
    }

    private func sendNow() async {
        errorMessage = nil
        let invalidTokens = RecipientTokenHelper.findInvalidTokens(in: [toText, ccText, bccText])
        if let bad = invalidTokens.first {
            errorMessage = "收件人地址格式不正确：「\(bad)」，请修正后再发送"
            return
        }
        let toList = parseRecipients(toText)
        guard !toList.isEmpty else {
            errorMessage = "请输入有效的收件人邮箱地址"
            return
        }
        let ccList = parseRecipients(ccText)
        let bccList = parseRecipients(bccText)
        let draft = buildOutgoingDraft(toList: toList, ccList: ccList, bccList: bccList)

        isSending = true
        do {
            try await viewModel.scheduleSendWithUndo(draft, existingDraftId: activeDraftId)
            closeComposer()
        } catch {
            errorMessage = error.localizedDescription
        }
        isSending = false
    }

    private func scheduleSendAt(_ targetDate: Date) async {
        errorMessage = nil
        let toList = parseRecipients(toText)
        guard !toList.isEmpty else {
            errorMessage = "请输入有效的收件人邮箱地址"
            return
        }
        let ccList = parseRecipients(ccText)
        let bccList = parseRecipients(bccText)
        let draft = buildOutgoingDraft(toList: toList, ccList: ccList, bccList: bccList)
        do {
            try await viewModel.scheduleFutureSend(draft, at: targetDate, existingDraftId: activeDraftId)
            closeComposer()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - 3-Tab Settings Window (Accounts / Templates / MCP Server)

struct AccountsSettingsView: View {
    @Bindable var viewModel: MailViewModel

    var body: some View {
        TabView {
            accountsTab
                .tabItem {
                    Label("邮箱与同步", systemImage: "tray.2")
                }

            TemplateManagerView(viewModel: viewModel, showPageHeader: false)
                .tabItem {
                    Label("发送模板", systemImage: "doc.text")
                }

            StorageAndICloudView(viewModel: viewModel, showPageHeader: false)
                .tabItem {
                    Label("存储与 iCloud", systemImage: "icloud")
                }

            MCPSetupView(viewModel: viewModel, showPageHeader: false)
                .tabItem {
                    Label("MCP · AI Agent", systemImage: "cpu")
                }
        }
        .frame(minWidth: 720, minHeight: 520)
    }

    private var accountsTab: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("已接入邮箱账号")
                        .font(.system(size: 18, weight: .bold))
                    Text("集中管理全部 IMAP / SMTP 邮箱连接、颜色标识与协议兼容选项")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    viewModel.showingAddAccount = true
                } label: {
                    Label("添加邮箱", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
            }

            // Auto-Sync, Undo Send & Notification Preferences Bar
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 16) {
                    HStack {
                        Label("自动收信频率", systemImage: "arrow.triangle.2.circlepath")
                            .font(.system(size: 12.5, weight: .semibold))
                        Spacer()
                        Picker("自动收信频率", selection: $viewModel.autoSyncInterval) {
                            ForEach(AutoSyncInterval.allCases) { interval in
                                Text(interval.displayName).tag(interval)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 155)
                    }

                    Divider().frame(height: 18)

                    HStack {
                        Label("撤销发送延迟", systemImage: "arrow.uturn.backward.circle")
                            .font(.system(size: 12.5, weight: .semibold))
                        Spacer()
                        Picker("撤销发送延迟", selection: $viewModel.undoSendDelay) {
                            ForEach(UndoSendDelay.allCases) { delay in
                                Text(delay.displayName).tag(delay)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 155)
                    }
                }

                HStack(spacing: 20) {
                    Toggle("收到新邮件时发送系统通知", isOn: $viewModel.enableNewMailNotifications)
                        .font(.system(size: 12))
                    Toggle("在程序坞图标显示未读红点角标", isOn: $viewModel.showDockUnreadBadge)
                        .font(.system(size: 12))
                }
            }
            .surfaceCard(cornerRadius: 11, padding: 13)

            if viewModel.accounts.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "tray")
                        .font(.system(size: 30))
                        .foregroundStyle(.tertiary)
                    Text("尚未添加任何邮箱账号")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(viewModel.accounts) { acc in
                            let preset = ProviderCatalog.preset(forId: acc.providerId)
                            HStack(spacing: 12) {
                                ProviderBadgeIcon(
                                    shortText: preset.shortBadge,
                                    color: acc.color.swiftUIColor,
                                    size: 34
                                )

                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(acc.displayName)
                                            .font(.system(size: 13.5, weight: .semibold))
                                        if acc.authMethod == .oauth2 {
                                            Text("OAuth 2.0")
                                                .font(.system(size: 9.5, weight: .semibold))
                                                .foregroundStyle(.blue)
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 1.5)
                                                .background(Color.blue.opacity(0.12), in: Capsule())
                                        }
                                        if acc.requiresIMAPID {
                                            Text("IMAP ID")
                                                .font(.system(size: 9.5, weight: .semibold))
                                                .foregroundStyle(.green)
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 1.5)
                                                .background(Color.green.opacity(0.12), in: Capsule())
                                        }
                                        if acc.isDemo {
                                            Text("演示账号")
                                                .font(.system(size: 9.5, weight: .semibold))
                                                .foregroundStyle(.orange)
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 1.5)
                                                .background(Color.orange.opacity(0.14), in: Capsule())
                                        }
                                    }

                                    Text("\(acc.emailAddress) · IMAP \(acc.imapHost):\(acc.imapPort) · SMTP \(acc.smtpHost):\(acc.smtpPort)")
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }

                                Spacer()

                                AccountSignaturePopoverButton(account: acc, viewModel: viewModel)

                                Button("编辑") {
                                    viewModel.editingAccount = acc
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)

                                Button("移除", role: .destructive) {
                                    Task { await viewModel.deleteAccount(acc) }
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                            .surfaceCard(cornerRadius: 11, padding: 12)
                        }
                    }
                }
            }
        }
        .padding(22)
    }
}

private struct ComposeFormatButton: View {
    let icon: String
    let helpText: String
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(isHovered ? .primary : .secondary)
                .frame(width: 24, height: 22)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(isHovered ? UniTheme.hoverFill : Color.clear)
                )
        }
        .buttonStyle(.plain)
        .onHover { hovering in isHovered = hovering }
        .help(helpText)
    }
}

private struct AccountSignaturePopoverButton: View {
    let account: MailAccount
    @Bindable var viewModel: MailViewModel
    var onApplySignature: ((String) -> Void)? = nil

    @State private var showingPopover = false
    @State private var editingSignatureId: UUID? = nil
    @State private var draftName = ""
    @State private var draftContent = ""
    @State private var draftIsDefault = true

    private var accountSignatures: [MailSignature] {
        viewModel.signatures(forAccount: account.id)
    }

    var body: some View {
        Button {
            if let first = accountSignatures.first {
                loadIntoEditor(first)
            } else {
                startNewSignature()
            }
            showingPopover = true
        } label: {
            Label(
                accountSignatures.isEmpty ? "签名档" : "签名档 (\(accountSignatures.count))",
                systemImage: "signature"
            )
            .font(.system(size: 11.5))
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .popover(isPresented: $showingPopover, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("「\(account.displayName)」多签名档")
                        .font(.system(size: 12.5, weight: .bold))
                    Spacer()
                    Button {
                        startNewSignature()
                    } label: {
                        Label("新建", systemImage: "plus")
                            .font(.system(size: 11))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }

                if !accountSignatures.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(accountSignatures) { sig in
                                let isEditing = (editingSignatureId == sig.id)
                                Button {
                                    loadIntoEditor(sig)
                                } label: {
                                    HStack(spacing: 4) {
                                        if sig.isDefault {
                                            Image(systemName: "star.fill")
                                                .font(.system(size: 8.5))
                                                .foregroundStyle(.orange)
                                        }
                                        Text(sig.name)
                                            .font(.system(size: 11, weight: isEditing ? .semibold : .regular))
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3.5)
                                    .background(
                                        isEditing ? Color.accentColor.opacity(0.16) : UniTheme.subtleFill,
                                        in: Capsule()
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                            if let onApplySignature {
                                Button("不使用签名") {
                                    onApplySignature("")
                                    showingPopover = false
                                }
                                .buttonStyle(.plain)
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 6)
                            }
                        }
                    }
                }

                TextField("签名名称（如：正式商务 / 内部简短 / 英文）", text: $draftName)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12))

                TextEditor(text: $draftContent)
                    .font(.system(size: 12.5))
                    .frame(width: 320, height: 92)
                    .padding(6)
                    .background(UniTheme.paperSurface, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(UniTheme.hairline, lineWidth: 1))

                Toggle("设为该账号默认签名", isOn: $draftIsDefault)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11.5))

                HStack(spacing: 6) {
                    if let editId = editingSignatureId,
                       let existing = accountSignatures.first(where: { $0.id == editId }) {
                        Button("删除", role: .destructive) {
                            Task {
                                await viewModel.deleteSignature(existing)
                                startNewSignature()
                            }
                        }
                        .controlSize(.small)
                    } else {
                        Button("插入示例") {
                            draftName = draftName.isEmpty ? "正式商务" : draftName
                            draftContent = """
                            \(account.displayName)
                            \(account.emailAddress)
                            """
                        }
                        .controlSize(.small)
                    }

                    Spacer()

                    if let onApplySignature, !draftContent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Button("套用到本封") {
                            onApplySignature(draftContent)
                            showingPopover = false
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    Button("保存") {
                        let sig = MailSignature(
                            id: editingSignatureId ?? UUID(),
                            accountId: account.id,
                            name: draftName.isEmpty ? "默认签名" : draftName,
                            content: draftContent,
                            isDefault: draftIsDefault || accountSignatures.isEmpty
                        )
                        Task {
                            await viewModel.saveSignature(sig)
                            if let onApplySignature {
                                onApplySignature(sig.content)
                            }
                            showingPopover = false
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(draftContent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(14)
        }
    }

    private func loadIntoEditor(_ sig: MailSignature) {
        editingSignatureId = sig.id
        draftName = sig.name
        draftContent = sig.content
        draftIsDefault = sig.isDefault
    }

    private func startNewSignature() {
        editingSignatureId = nil
        draftName = ""
        draftContent = ""
        draftIsDefault = accountSignatures.isEmpty
    }
}

// MARK: - Interactive Recipient Token Chips with Live Email Validation

private enum RecipientTokenHelper {
    static func extractRawEmail(from token: String) -> String {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        if let open = trimmed.lastIndex(of: "<"),
           let close = trimmed.lastIndex(of: ">"),
           open < close {
            return String(trimmed[trimmed.index(after: open)..<close])
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return trimmed
    }

    static func isValidEmail(_ token: String) -> Bool {
        let email = extractRawEmail(from: token)
        guard !email.isEmpty, !email.contains(" ") else { return false }
        let parts = email.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2 else { return false }
        let local = parts[0]
        let domain = parts[1]
        return !local.isEmpty && domain.contains(".") && !domain.hasPrefix(".") && !domain.hasSuffix(".")
    }

    static func split(rawText: String) -> (committed: [String], draft: String) {
        let normalized = rawText
            .replacingOccurrences(of: "，", with: ",")
            .replacingOccurrences(of: ";", with: ",")
            .replacingOccurrences(of: "；", with: ",")
        let parts = normalized.components(separatedBy: ",")
        if parts.count <= 1 {
            return ([], normalized)
        }
        let committed = parts.dropLast()
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let draft = parts.last?.trimmingCharacters(in: .whitespaces) ?? ""
        return (committed, draft)
    }

    static func join(committed: [String], draft: String) -> String {
        if committed.isEmpty {
            return draft
        }
        let prefix = committed.joined(separator: ", ") + ", "
        return draft.isEmpty ? prefix : prefix + draft
    }

    static func findInvalidTokens(in fields: [String]) -> [String] {
        var invalid: [String] = []
        for field in fields {
            let (committed, draft) = split(rawText: field)
            for t in committed where !isValidEmail(t) {
                invalid.append(t)
            }
            let d = draft.trimmingCharacters(in: .whitespacesAndNewlines)
            if !d.isEmpty && !isValidEmail(d) {
                invalid.append(d)
            }
        }
        return invalid
    }
}

private struct RecipientTokenInputField: View {
    @Binding var rawText: String
    let placeholder: String
    let isFocused: Bool
    let onFocusChange: (Bool) -> Void

    @FocusState private var textFieldFocused: Bool

    private var parsed: (committed: [String], draft: String) {
        RecipientTokenHelper.split(rawText: rawText)
    }

    private var draftBinding: Binding<String> {
        Binding(
            get: { parsed.draft },
            set: { newDraft in
                let cur = parsed
                // If the user typed or pasted a comma/semicolon, automatically commit tokens into chips
                if newDraft.contains(",") || newDraft.contains("，") || newDraft.contains(";") || newDraft.contains("；") {
                    let sub = RecipientTokenHelper.split(rawText: newDraft)
                    var merged = cur.committed
                    for item in sub.committed where !merged.contains(item) {
                        merged.append(item)
                    }
                    rawText = RecipientTokenHelper.join(committed: merged, draft: sub.draft)
                } else {
                    rawText = RecipientTokenHelper.join(committed: cur.committed, draft: newDraft)
                }
            }
        )
    }

    var body: some View {
        RecipientFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
            ForEach(Array(parsed.committed.enumerated()), id: \.offset) { index, token in
                let valid = RecipientTokenHelper.isValidEmail(token)
                HStack(spacing: 4) {
                    if !valid {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 9.5))
                            .foregroundStyle(.red)
                    }
                    Text(token)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(valid ? Color.primary : Color.red)
                        .lineLimit(1)
                    Button {
                        removeToken(at: index)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(valid ? Color.secondary : Color.red.opacity(0.85))
                            .frame(width: 14, height: 14)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.leading, 8)
                .padding(.trailing, 5)
                .padding(.vertical, 3)
                .background(
                    valid ? Color.accentColor.opacity(0.11) : Color.red.opacity(0.12),
                    in: Capsule()
                )
                .overlay(
                    Capsule()
                        .strokeBorder(valid ? Color.accentColor.opacity(0.28) : Color.red.opacity(0.5), lineWidth: 0.8)
                )
                .help(valid ? token : "邮箱格式有误，请点击 × 删除后重新输入")
            }

            TextField(parsed.committed.isEmpty ? placeholder : "继续添加…", text: draftBinding)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .focused($textFieldFocused)
                .frame(minWidth: 140)
                .padding(.vertical, 2.5)
                .onSubmit {
                    commitDraftToken()
                }
                .onChange(of: textFieldFocused) { _, focused in
                    onFocusChange(focused)
                    if !focused {
                        commitDraftToken()
                    }
                }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture {
            textFieldFocused = true
        }
    }

    private func commitDraftToken() {
        let cur = parsed
        let trimmed = cur.draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var updated = cur.committed
        if !updated.contains(trimmed) {
            updated.append(trimmed)
        }
        rawText = RecipientTokenHelper.join(committed: updated, draft: "")
    }

    private func removeToken(at index: Int) {
        var cur = parsed
        guard index >= 0 && index < cur.committed.count else { return }
        cur.committed.remove(at: index)
        rawText = RecipientTokenHelper.join(committed: cur.committed, draft: cur.draft)
    }
}

/// Pure SwiftUI wrapping flow layout for recipient token chips (zero AppKit hacks).
private struct RecipientFlowLayout: Layout {
    var horizontalSpacing: CGFloat = 6
    var verticalSpacing: CGFloat = 5

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? 480
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0

        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                x = 0
                y += rowHeight + verticalSpacing
                rowHeight = 0
            }
            rowHeight = max(rowHeight, size.height)
            x += size.width + horizontalSpacing
        }
        return CGSize(width: maxWidth, height: max(22, y + rowHeight))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for (idx, view) in subviews.enumerated() {
            let isLast = (idx == subviews.count - 1)
            let intrinsic = view.sizeThatFits(.unspecified)
            if x > bounds.minX && x + intrinsic.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + verticalSpacing
                rowHeight = 0
            }
            let width = isLast ? max(intrinsic.width, bounds.maxX - x) : min(intrinsic.width, bounds.width)
            view.place(
                at: CGPoint(x: x, y: y),
                proposal: ProposedViewSize(width: width, height: intrinsic.height)
            )
            rowHeight = max(rowHeight, intrinsic.height)
            x += width + horizontalSpacing
        }
    }
}
