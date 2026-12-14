import SwiftUI
import AppKit
import UniMailCore

// MARK: - Bespoke In-App App Icon Mark (Loads the bundled artwork seamlessly)

struct UniMailLogoMark: View {
    var size: CGFloat = 76

    private static let cachedBundledIcon: NSImage? = {
        if let url = Bundle.main.url(forResource: "AppIconPreview", withExtension: "png"),
           let img = NSImage(contentsOf: url) {
            return img
        }
        return nil
    }()

    private var bundledIconImage: NSImage? {
        Self.cachedBundledIcon ?? NSApplication.shared.applicationIconImage
    }

    var body: some View {
        if let img = bundledIconImage {
            Image(nsImage: img)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: size * 1.15, height: size * 1.15)
        } else {
            RoundedRectangle(cornerRadius: size * 0.23, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(red: 0.14, green: 0.48, blue: 0.98), Color(red: 0.22, green: 0.72, blue: 0.96)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: size, height: size)
        }
    }
}

// MARK: - Template Manager View (Built-in + Custom Email Templates)

struct TemplateManagerView: View {
    @Bindable var viewModel: MailViewModel
    var dismissAction: (() -> Void)? = nil
    var showPageHeader: Bool = true

    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedTemplateId: UUID? = nil
    @State private var editName: String = ""
    @State private var editCategory: String = "自定义"
    @State private var editSubject: String = ""
    @State private var editBody: String = ""
    @State private var editDefaultAccountId: UUID? = nil
    @State private var editDefaultSenderName: String = ""
    @State private var isCreatingNew: Bool = false
    @State private var isEditingTemplate: Bool = false
    @State private var previewSampleRecipient: String = "张总"
    @State private var previewSampleProject: String = "Q4 战略合作项目"

    private var selectedTemplate: MailTemplate? {
        viewModel.templates.first(where: { $0.id == selectedTemplateId })
    }

    private var accentColor: Color {
        viewModel.visualVibe.accentTint(for: colorScheme)
    }

    var body: some View {
        let _ = L10n.shared.resolved
        VStack(spacing: 0) {
            if showPageHeader {
                WorkspacePageHeader(
                    title: L("邮件发送模板"),
                    subtitle: L("内置与自定义模板库 · 支持 {{日期}}、{{发件人}}、{{收件人}} 等动态变量自动替换"),
                    icon: "doc.text.fill",
                    iconTint: .blue,
                    vibe: viewModel.visualVibe
                ) {
                    HStack(spacing: 8) {
                        Button {
                            startNewTemplate()
                        } label: {
                            Label(L("新建模板"), systemImage: "plus")
                                .font(.system(size: 12, weight: .semibold))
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
            }

            HStack(spacing: 0) {
                // Left Template List
                VStack(spacing: 0) {
                    HStack {
                        Text(L("模板库"))
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Text("\(viewModel.templates.count)")
                            .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(UniTheme.subtleFill, in: Capsule())
                        Spacer()
                        if !showPageHeader {
                            Button {
                                startNewTemplate()
                            } label: {
                                Label(L("新建"), systemImage: "plus")
                                    .font(.system(size: 11.5, weight: .medium))
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)

                    Divider()

                    ScrollView {
                        VStack(alignment: .leading, spacing: 5) {
                            ForEach(viewModel.templates) { tpl in
                                let isSel = (!isCreatingNew && selectedTemplateId == tpl.id)
                                Button {
                                    isCreatingNew = false
                                    isEditingTemplate = false
                                    loadIntoEditor(tpl)
                                } label: {
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack(spacing: 6) {
                                            Text(tpl.name)
                                                .font(.system(size: 13, weight: isSel ? .semibold : .medium))
                                                .lineLimit(1)
                                            Spacer()
                                            Text(tpl.isBuiltIn ? L("内置") : L(tpl.category))
                                                .font(.system(size: 9.5, weight: .semibold))
                                                .foregroundStyle(tpl.isBuiltIn ? accentColor : .orange)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 1.5)
                                                .background(
                                                    (tpl.isBuiltIn ? accentColor : .orange).opacity(0.12),
                                                    in: Capsule()
                                                )
                                        }
                                        Text(tpl.subject.isEmpty ? L("（无默认主题）") : tpl.subject)
                                            .font(.system(size: 11.5))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 9.5)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(isSel ? accentColor.opacity(colorScheme == .dark ? 0.20 : 0.12) : Color.clear)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .strokeBorder(isSel ? accentColor.opacity(0.32) : Color.clear, lineWidth: 1)
                                    )
                                    .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(10)
                    }
                }
                .frame(width: 268)
                .background(viewModel.visualVibe.listFill(for: colorScheme).opacity(0.55))

                Divider()

                // Right Panel: Read-Only Sample Preview (#06) OR Edit Mode
                VStack(alignment: .leading, spacing: 14) {
                    if !isCreatingNew && !isEditingTemplate, let tpl = selectedTemplate {
                        let previewAccount = tpl.defaultAccountId.flatMap { viewModel.account(for: $0) } ?? viewModel.accounts.first
                        let previewSenderName = tpl.defaultSenderName ?? previewAccount?.preferredSignOffName ?? L("我", en: "Me", ja: "自分")
                        let renderedPreview = tpl.rendered(
                            senderName: previewSenderName,
                            recipientName: previewSampleRecipient.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "张总" : previewSampleRecipient,
                            extraVariables: [
                                "项目名": previewSampleProject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Q4 战略合作项目" : previewSampleProject,
                                "project": previewSampleProject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Q4 Partnership" : previewSampleProject
                            ]
                        )
                        let templateVars = MailTemplate.extractPlaceholders(in: [tpl.subject, tpl.body])

                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 8) {
                                    Text(tpl.name)
                                        .font(.system(size: 17, weight: .bold))
                                    Text(tpl.isBuiltIn ? L("内置模板 · 只读预览", en: "Built-in · Preview", ja: "内蔵 · プレビュー") : L("自定义 · 预览模式", en: "Custom · Preview", ja: "カスタム · プレビュー"))
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(tpl.isBuiltIn ? accentColor : .orange)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 2.5)
                                        .background((tpl.isBuiltIn ? accentColor : .orange).opacity(0.12), in: Capsule())
                                }
                                Text(L("先用示例变量核对发出效果，内置模板不会被意外改动或删除", en: "Preview rendered output with sample variables; built-in templates stay untouched", ja: "サンプル変数で送信イメージを確認できます（内蔵テンプレートは保護されます）"))
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()

                            HStack(spacing: 8) {
                                Button {
                                    dismissAction?()
                                    viewModel.openCompose(using: tpl)
                                } label: {
                                    Label(L("用此模板写信", en: "Use Template", ja: "このテンプレートで作成"), systemImage: "square.and.pencil")
                                        .font(.system(size: 12, weight: .semibold))
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.regular)

                                if tpl.isBuiltIn {
                                    Button {
                                        startEditingCopy(of: tpl)
                                    } label: {
                                        Label(L("编辑副本", en: "Edit Copy", ja: "コピーを編集"), systemImage: "doc.on.doc")
                                            .font(.system(size: 12, weight: .medium))
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.regular)
                                } else {
                                    Button {
                                        loadIntoEditor(tpl)
                                        isEditingTemplate = true
                                    } label: {
                                        Label(L("编辑", en: "Edit", ja: "編集"), systemImage: "pencil")
                                            .font(.system(size: 12, weight: .medium))
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.regular)
                                }
                            }
                        }

                        // Sample preview inputs + detected variables
                        HStack(spacing: 10) {
                            Text(L("示例变量：", en: "Sample:", ja: "サンプル："))
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(.secondary)
                            TextField(L("收件人"), text: $previewSampleRecipient)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 110)
                            TextField(L("项目名"), text: $previewSampleProject)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 170)
                            Spacer()
                            if let acc = previewAccount {
                                Text(L("默认身份：\(viewModel.disambiguatedLabel(for: acc)) · 落款「\(previewSenderName)」"))
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }

                        if !templateVars.isEmpty {
                            HStack(spacing: 6) {
                                Text(L("包含变量：", en: "Variables:", ja: "変数："))
                                    .font(.system(size: 11))
                                    .foregroundStyle(.tertiary)
                                ForEach(templateVars, id: \.self) { v in
                                    Text("{{\(v)}}")
                                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                        .foregroundStyle(accentColor)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(accentColor.opacity(0.1), in: Capsule())
                                }
                                Spacer()
                            }
                        }

                        // Rendered Preview Card
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 6) {
                                Text(L("主题", en: "Subject", ja: "件名"))
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(.secondary)
                                Text(renderedPreview.subject.isEmpty ? L("（无默认主题）") : renderedPreview.subject)
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .textSelection(.enabled)
                            }
                            Divider()
                            ScrollView {
                                Text(renderedPreview.body)
                                    .font(.system(size: 13.5))
                                    .lineSpacing(5)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .textSelection(.enabled)
                            }
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .background(viewModel.visualVibe.paperFill(for: colorScheme), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .strokeBorder(UniTheme.hairline, lineWidth: 1)
                        )

                        if !tpl.isBuiltIn {
                            HStack {
                                Button(L("删除模板"), role: .destructive) {
                                    Task {
                                        await viewModel.deleteTemplate(tpl)
                                        if let first = viewModel.templates.first {
                                            loadIntoEditor(first)
                                        } else {
                                            startNewTemplate()
                                        }
                                    }
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                Spacer()
                            }
                        }
                    } else {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(isCreatingNew ? L("新建自定义模板") : L("编辑模板：\(editName)", en: "Edit Template: \(editName)", ja: "テンプレート編集：\(editName)"))
                                    .font(.system(size: 16, weight: .bold))
                                Text(L("保存后可在写信窗口与 MCP 工具中直接套用"))
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()

                            if selectedTemplate != nil {
                                Button(L("返回预览", en: "Back to Preview", ja: "プレビューへ戻る")) {
                                    isCreatingNew = false
                                    isEditingTemplate = false
                                    if let tpl = selectedTemplate {
                                        loadIntoEditor(tpl)
                                    }
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                        }

                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(L("模板名称"))
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(.secondary)
                                TextField(L("例如：项目进度同步"), text: $editName)
                                    .textFieldStyle(.roundedBorder)
                            }
                            VStack(alignment: .leading, spacing: 5) {
                                Text(L("分类标签"))
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(.secondary)
                                TextField(L("工作沟通 / 商务 / 自定义"), text: $editCategory)
                                    .textFieldStyle(.roundedBorder)
                                    .frame(width: 150)
                            }
                        }

                        // Optional Default Sender Account & Sign-Off Name (#08)
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(L("默认发件账号（可选）", en: "Default Sender Account (Optional)", ja: "デフォルト送信アカウント（任意）"))
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(.secondary)
                                Picker(L("默认发件账号"), selection: $editDefaultAccountId) {
                                    Text(L("跟随当前选中邮箱")).tag(UUID?.none)
                                    ForEach(viewModel.accounts) { acc in
                                        Text("\(viewModel.disambiguatedLabel(for: acc)) · \(acc.emailAddress)")
                                            .tag(UUID?.some(acc.id))
                                    }
                                }
                                .labelsHidden()
                            }

                            VStack(alignment: .leading, spacing: 5) {
                                Text(L("默认落款姓名（可选）", en: "Default Sign-Off Name (Optional)", ja: "デフォルト署名（任意）"))
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(.secondary)
                                TextField(L("留空自动使用账号昵称，不填完整邮箱"), text: $editDefaultSenderName)
                                    .textFieldStyle(.roundedBorder)
                                    .frame(width: 220)
                            }
                        }

                        VStack(alignment: .leading, spacing: 5) {
                            Text(L("默认主题"))
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(.secondary)
                            TextField(L("支持变量：{{日期}}、{{发件人}}、{{收件人}}、{{项目名}}"), text: $editSubject)
                                .textFieldStyle(.roundedBorder)
                        }

                        // One-click placeholder chips
                        HStack(spacing: 7) {
                            Text(L("快速插入变量："))
                                .font(.system(size: 11.5))
                                .foregroundStyle(.tertiary)
                            ForEach(["{{日期}}", "{{发件人}}", "{{收件人}}", "{{项目名}}"], id: \.self) { token in
                                Button(token) {
                                    editBody += token
                                }
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                .buttonStyle(.bordered)
                                .controlSize(.mini)
                            }
                        }

                        TextEditor(text: $editBody)
                            .font(.system(size: 13.5))
                            .lineSpacing(5)
                            .padding(10)
                            .background(viewModel.visualVibe.paperFill(for: colorScheme), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .strokeBorder(UniTheme.hairline, lineWidth: 1)
                            )

                        HStack {
                            Spacer()

                            Button {
                                Task { await saveCurrentEditor() }
                            } label: {
                                Label(isCreatingNew ? L("保存新模板") : L("更新模板"), systemImage: "checkmark.circle.fill")
                                    .font(.system(size: 12.5, weight: .semibold))
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.regular)
                            .disabled(editName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                }
                .padding(24)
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
            if let first = viewModel.templates.first {
                loadIntoEditor(first)
            } else {
                startNewTemplate()
            }
        }
    }

    private func loadIntoEditor(_ tpl: MailTemplate) {
        selectedTemplateId = tpl.id
        editName = tpl.name
        editCategory = tpl.category
        editSubject = tpl.subject
        editBody = tpl.body
        editDefaultAccountId = tpl.defaultAccountId
        editDefaultSenderName = tpl.defaultSenderName ?? ""
    }

    private func startEditingCopy(of tpl: MailTemplate) {
        isCreatingNew = true
        isEditingTemplate = true
        editName = L("\(tpl.name)（副本）", en: "\(tpl.name) (Copy)", ja: "\(tpl.name)（コピー）")
        editCategory = tpl.category
        editSubject = tpl.subject
        editBody = tpl.body
        editDefaultAccountId = tpl.defaultAccountId
        editDefaultSenderName = tpl.defaultSenderName ?? ""
    }

    private func startNewTemplate() {
        isCreatingNew = true
        isEditingTemplate = true
        selectedTemplateId = nil
        editName = ""
        editCategory = L("自定义")
        editSubject = ""
        editDefaultAccountId = nil
        editDefaultSenderName = ""
        editBody = L(
            "您好：\n\n\n\n此致\n{{发件人}}",
            en: "Hello,\n\n\n\nBest regards,\n{{发件人}}",
            ja: "お世話になっております。\n\n\n\nよろしくお願いいたします。\n{{发件人}}"
        )
    }

    private func saveCurrentEditor() async {
        let trimmedName = editName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return }
        let targetId = isCreatingNew ? UUID() : (selectedTemplateId ?? UUID())
        let isBuiltIn = isCreatingNew ? false : (selectedTemplate?.isBuiltIn ?? false)

        let tpl = MailTemplate(
            id: targetId,
            name: trimmedName,
            category: editCategory.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? L("自定义") : editCategory,
            subject: editSubject,
            body: editBody,
            isBuiltIn: isBuiltIn,
            defaultAccountId: editDefaultAccountId,
            defaultSenderName: editDefaultSenderName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : editDefaultSenderName,
            createdAt: isCreatingNew ? Date() : (selectedTemplate?.createdAt ?? Date()),
            updatedAt: Date()
        )
        await viewModel.saveTemplate(tpl)
        isCreatingNew = false
        isEditingTemplate = false
        selectedTemplateId = tpl.id
    }
}

// MARK: - MCP Server Integration Panel (For AI Agents)

struct MCPSetupView: View {
    @Bindable var viewModel: MailViewModel
    var dismissAction: (() -> Void)? = nil
    var showPageHeader: Bool = true

    @Environment(\.colorScheme) private var colorScheme
    @State private var copiedConfig = false
    @State private var testStatus: String? = nil

    private var accentColor: Color {
        viewModel.visualVibe.accentTint(for: colorScheme)
    }

    /// Resolves the bundled `unimail-mcp` binary path (inside .app or SwiftPM build dir).
    private var mcpBinaryPath: String {
        if ProcessInfo.processInfo.environment["UNIMAIL_SNAPSHOT_DIR"] != nil {
            return "/Applications/UniMail.app/Contents/MacOS/unimail-mcp"
        }
        let bundled = Bundle.main.bundleURL
            .appendingPathComponent("Contents/MacOS/unimail-mcp").path
        if FileManager.default.isExecutableFile(atPath: bundled) {
            return bundled
        }
        if let sibling = Bundle.main.executableURL?
            .deletingLastPathComponent()
            .appendingPathComponent("unimail-mcp").path,
           FileManager.default.isExecutableFile(atPath: sibling) {
            return sibling
        }
        return bundled
    }

    private var mcpConfigJSON: String {
        """
        {
          "mcpServers": {
            "unimail": {
              "command": "\(mcpBinaryPath)",
              "args": []
            }
          }
        }
        """
    }

    private var exposedTools: [(name: String, desc: String)] {
        [
            ("list_accounts", L("列出全部已接入邮箱、服务商与未读数", en: "List all connected accounts, providers, and unread counts", ja: "接続済みアカウント・プロバイダー・未読数を一覧表示")),
            ("list_messages", L("查询统一收件箱或指定账号/文件夹邮件", en: "Query messages in Unified Inbox or a specific account/folder", ja: "統合受信トレイまたは指定アカウント／フォルダのメールを取得")),
            ("search_messages", L("跨所有邮箱全文检索主题、发件人与正文", en: "Full-text search subjects, senders, and bodies across all accounts", ja: "全アカウント横断で件名・差出人・本文を全文検索")),
            ("read_message", L("读取完整正文、附件，并自动提取验证码与快递单号", en: "Read full body & attachments, auto-extracting OTP codes and tracking numbers", ja: "本文・添付ファイルを取得し、認証コードや追跡番号を自動抽出")),
            ("sync_accounts", L("触发真实 IMAP 增量同步拉取新邮件", en: "Trigger live incremental IMAP sync to fetch new messages", ja: "IMAP 差分同期を実行して新着メールを取得")),
            ("send_email", L("通过任意邮箱发信，支持套用内置/自定义模板", en: "Send emails from any account with optional built-in/custom templates", ja: "任意のアカウントから送信（テンプレート適用に対応）")),
            ("mark_messages", L("批量标记已读/未读或星标，并同步至服务器", en: "Batch mark messages read/unread or starred and sync to server", ja: "既読／未読・スターを一括更新しサーバーと同期")),
            ("list_templates", L("获取全部内置与自定义邮件发送模板", en: "List all built-in and custom email templates", ja: "組み込み・カスタムメールテンプレートをすべて取得")),
            ("save_template", L("新增或修改自定义发送模板", en: "Create or update a custom email template", ja: "カスタムテンプレートを作成または更新")),
            ("delete_template", L("删除指定的自定义模板", en: "Delete a specified custom template", ja: "指定したカスタムテンプレートを削除")),
            ("set_email_label", L("为邮件打上红/橙/绿/蓝/紫 5 色标签或清除标签", en: "Apply or clear 5-color labels (red/orange/green/blue/purple) on a message", ja: "5色のカラーラベルを設定または解除")),
            ("set_email_snooze", L("设置邮件待办提醒时间（推迟稍后处理）", en: "Set a snooze / reminder time to handle a message later", ja: "メールのスヌーズ・リマインダー日時を設定")),
            ("set_email_note", L("为邮件写入或更新仅本地可见的私人备忘录", en: "Write or update a local-only private note on a message", ja: "ローカル専用のプライベートメモを作成・更新")),
            ("list_todo_emails", L("获取当前所有待办提醒与到期邮件清单", en: "List all snoozed reminders and due messages", ja: "リマインダー設定済みおよび期限到来のメール一覧を取得"))
        ]
    }

    var body: some View {
        let _ = L10n.shared.resolved
        VStack(spacing: 0) {
            if showPageHeader {
                WorkspacePageHeader(
                    title: L("MCP · AI Agent 接入"),
                    subtitle: L("内置原生 stdio MCP Server（JSON-RPC 2.0）· 开放 14 个邮件自动化工具"),
                    icon: "cpu.fill",
                    iconTint: .purple,
                    vibe: viewModel.visualVibe
                ) {
                    HStack(spacing: 8) {
                        Button {
                            runQuickMCPHandshakeTest()
                        } label: {
                            Label(L("自检握手"), systemImage: "checkmark.seal")
                                .font(.system(size: 12))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Button {
                            copyConfig()
                        } label: {
                            Label(copiedConfig ? L("已复制 JSON") : L("一键复制配置"), systemImage: copiedConfig ? "checkmark" : "doc.on.doc")
                                .font(.system(size: 12, weight: .semibold))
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
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if !viewModel.isProUnlocked {
                        HStack(spacing: 12) {
                            Image(systemName: "crown.fill")
                                .font(.system(size: 18))
                                .foregroundStyle(.orange)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(L("原生 MCP Server 属于 UniMail Pro 专业权益"))
                                    .font(.system(size: 13, weight: .bold))
                                Text(L("一次性买断 Pro 后即可长期稳定使用全部 14 个 AI Agent 工具，当前可先预览接入配置。"))
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button(L("升级 / 激活 Pro")) {
                                viewModel.openTool(.license)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.orange)
                            .controlSize(.small)
                        }
                        .padding(14)
                        .background(Color.orange.opacity(0.09), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(Color.orange.opacity(0.32), lineWidth: 1)
                        )
                    }

                    // Status Hero Card
                    HStack(spacing: 14) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.purple.opacity(colorScheme == .dark ? 0.22 : 0.13))
                                .frame(width: 48, height: 48)
                            Image(systemName: "bolt.horizontal.circle.fill")
                                .font(.system(size: 24))
                                .foregroundStyle(.purple)
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 8) {
                                Text(L("原生 stdio MCP Server（JSON-RPC 2.0）"))
                                    .font(.system(size: 14.5, weight: .bold))
                                Text("v\(UniMailVersion.current)")
                                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(.purple)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Color.purple.opacity(0.12), in: Capsule())
                            }
                            Text(L("可直接接入 Antigravity、Claude Desktop、Cursor、Codex 等 AI Agent，共享 UniMail 本地数据库与加密凭据库，零弹窗安全调用。"))
                                .font(.system(size: 12.5))
                                .foregroundStyle(.secondary)
                                .lineSpacing(2.5)
                        }
                        Spacer()
                    }
                    .padding(18)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .strokeBorder(UniTheme.hairline, lineWidth: 1)
                    )

                    // JSON Config Card
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text(L("客户端 MCP 配置（复制粘贴到 Agent 配置即可接入）"))
                                .font(.system(size: 13.5, weight: .bold))
                            Spacer()
                            if !showPageHeader {
                                Button {
                                    copyConfig()
                                } label: {
                                    Label(copiedConfig ? L("已复制") : L("一键复制配置"), systemImage: copiedConfig ? "checkmark" : "doc.on.doc")
                                        .font(.system(size: 11.5, weight: .medium))
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                            }
                        }

                        Text(mcpConfigJSON)
                            .font(.system(size: 12, design: .monospaced))
                            .textSelection(.enabled)
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(viewModel.visualVibe.paperFill(for: colorScheme), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(UniTheme.hairline, lineWidth: 1)
                            )

                        HStack(spacing: 10) {
                            Button {
                                runQuickMCPHandshakeTest()
                            } label: {
                                Label(L("运行 MCP 握手自检"), systemImage: "checkmark.seal")
                                    .font(.system(size: 12))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)

                            if let testStatus {
                                Text(testStatus)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(testStatus.hasPrefix("✓") ? .green : .orange)
                            }
                        }
                    }
                    .padding(18)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .strokeBorder(UniTheme.hairline, lineWidth: 1)
                    )

                    // Exposed Tools Grid
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text(L(
                                "已开放的 \(exposedTools.count) 个 AI Agent 工具",
                                en: "\(exposedTools.count) Exposed AI Agent Tools",
                                ja: "公開中の \(exposedTools.count) 個の AI Agent ツール"
                            ))
                                .font(.system(size: 13.5, weight: .bold))
                            Spacer()
                            Text(L("全部本地执行 · 隐私零外泄"))
                                .font(.system(size: 11))
                                .foregroundStyle(.tertiary)
                        }

                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 10) {
                            ForEach(exposedTools, id: \.name) { tool in
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(tool.name)
                                        .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(accentColor)
                                    Text(tool.desc)
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(UniTheme.subtleFill.opacity(0.75), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .strokeBorder(UniTheme.hairline, lineWidth: 0.8)
                                )
                            }
                        }
                    }
                    .padding(18)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .strokeBorder(UniTheme.hairline, lineWidth: 1)
                    )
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

    private func copyConfig() {
        viewModel.copyToClipboard(mcpConfigJSON, label: L("MCP 配置 JSON"))
        copiedConfig = true
        Task {
            try? await Task.sleep(for: .seconds(1.8))
            copiedConfig = false
        }
    }

    private func runQuickMCPHandshakeTest() {
        let path = mcpBinaryPath
        guard FileManager.default.isExecutableFile(atPath: path) else {
            testStatus = L("未找到可执行文件：\(path)", en: "Executable not found: \(path)", ja: "実行ファイルが見つかりません：\(path)")
            return
        }
        testStatus = L("正在握手检测…")
        enum HandshakeOutcome: Sendable {
            case ok
            case badResponse(String)
            case launchFailed(String)
        }
        Task.detached(priority: .userInitiated) {
            let outcome: HandshakeOutcome
            let process = Process()
            process.executableURL = URL(fileURLWithPath: path)
            let inPipe = Pipe()
            let outPipe = Pipe()
            process.standardInput = inPipe
            process.standardOutput = outPipe
            do {
                try process.run()
                let initReq = #"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}"# + "\n"
                inPipe.fileHandleForWriting.write(Data(initReq.utf8))
                inPipe.fileHandleForWriting.closeFile()
                process.waitUntilExit()
                let output = String(data: outPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                if output.contains("unimail-mcp") && output.contains("protocolVersion") {
                    outcome = .ok
                } else {
                    outcome = .badResponse(String(output.prefix(80)))
                }
            } catch {
                outcome = .launchFailed(error.localizedDescription)
            }
            await MainActor.run {
                switch outcome {
                case .ok:
                    self.testStatus = L(
                        "✓ MCP 握手成功（unimail-mcp v\(UniMailVersion.current) 就绪）",
                        en: "✓ MCP handshake succeeded (unimail-mcp v\(UniMailVersion.current) ready)",
                        ja: "✓ MCP ハンドシェイク成功（unimail-mcp v\(UniMailVersion.current) 準備完了）"
                    )
                case .badResponse(let snippet):
                    self.testStatus = L("响应异常：\(snippet)", en: "Unexpected response: \(snippet)", ja: "応答エラー：\(snippet)")
                case .launchFailed(let message):
                    self.testStatus = L("启动失败：\(message)", en: "Launch failed: \(message)", ja: "起動失敗：\(message)")
                }
            }
        }
    }
}
