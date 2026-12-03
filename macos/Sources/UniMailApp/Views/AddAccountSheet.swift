import SwiftUI
import AppKit
import UniMailCore

/// Refined, calm macOS 2-column Add / Edit Mailbox modal.
/// Supports BOTH Password/Auth-Code AND native OAuth 2.0 (PKCE + XOAUTH2) browser sign-in
/// for Microsoft Outlook / Office 365, Google Gmail, and custom OAuth 2.0 mail servers.
struct AddAccountSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var viewModel: MailViewModel
    let editingAccount: MailAccount?

    @State private var selectedPresetId: String = "qq"
    @State private var authMethod: AuthMethod = .password
    @State private var emailAddress: String = ""
    @State private var password: String = ""
    @State private var displayName: String = ""
    @State private var username: String = ""
    @State private var imapHost: String = "imap.qq.com"
    @State private var imapPort: Int = 993
    @State private var imapSecurity: SecurityMode = .implicitTLS
    @State private var smtpHost: String = "smtp.qq.com"
    @State private var smtpPort: Int = 465
    @State private var smtpSecurity: SecurityMode = .implicitTLS
    @State private var requiresIMAPID: Bool = false
    @State private var color: AccountColor = .blue
    @State private var replyToAddress: String = ""
    @State private var senderAliasesText: String = ""

    // OAuth 2.0 state
    @State private var useCustomOAuthClient: Bool = false
    @State private var oauthClientId: String = ""
    @State private var oauthClientSecret: String = ""
    @State private var customAuthEndpoint: String = ""
    @State private var customTokenEndpoint: String = ""
    @State private var customScopes: String = "offline_access"
    @State private var oauthTokenBundle: OAuthTokenBundle? = nil
    @State private var isAuthorizingOAuth: Bool = false
    @State private var oauthError: String? = nil

    @State private var showAdvancedServer: Bool = false
    @State private var showAuthGuide: Bool = false
    @State private var isTesting: Bool = false
    @State private var testResult: ConnectionTestResult? = nil
    @State private var isSaving: Bool = false
    @State private var manualPresetOverride: Bool = false

    private var activePreset: ProviderPreset {
        ProviderCatalog.preset(forId: selectedPresetId)
    }

    private var activeOAuthSpec: OAuthProviderSpec {
        let base = OAuthProviderCatalog.spec(forProviderId: selectedPresetId)
        if base.id == "custom" {
            return OAuthProviderSpec(
                id: "custom",
                name: base.name,
                authorizationEndpoint: customAuthEndpoint.trimmingCharacters(in: .whitespacesAndNewlines),
                tokenEndpoint: customTokenEndpoint.trimmingCharacters(in: .whitespacesAndNewlines),
                scopes: customScopes.split(whereSeparator: \.isWhitespace).map(String.init),
                redirectHost: "127.0.0.1",
                supportsClientSecret: true,
                setupGuideTitle: base.setupGuideTitle,
                setupGuideSteps: base.setupGuideSteps
            )
        }
        return base
    }

    private var usingBuiltInOAuthClient: Bool {
        activeOAuthSpec.hasBuiltInClient && !useCustomOAuthClient
    }

    private var effectiveOAuthClientId: String {
        if usingBuiltInOAuthClient {
            return activeOAuthSpec.builtInClientId ?? ""
        }
        return oauthClientId.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var effectiveOAuthClientSecret: String {
        if usingBuiltInOAuthClient {
            return activeOAuthSpec.builtInClientSecret ?? ""
        }
        return oauthClientSecret.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var providerGroups: [(title: String, ids: [String])] {
        [
            (L("国内邮箱"), ["qq", "netease-163", "netease-126", "sina", "sohu"]),
            (L("企业邮"), ["aliyun-enterprise", "tencent-exmail", "feishu"]),
            (L("海外邮箱"), ["outlook", "gmail", "icloud", "fastmail", "zoho"]),
            (L("其他"), ["custom"])
        ]
    }

    private var hasValidSecretForSubmit: Bool {
        if authMethod == .oauth2 {
            return oauthTokenBundle != nil || (editingAccount?.authMethod == .oauth2)
        }
        return editingAccount != nil || !password.isEmpty
    }

    private var hasValidSecretForTest: Bool {
        if authMethod == .oauth2 {
            return oauthTokenBundle != nil || (editingAccount?.authMethod == .oauth2)
        }
        return !password.isEmpty || (editingAccount != nil)
    }

    private var canSubmit: Bool {
        let emailOK = emailAddress.contains("@") && emailAddress.contains(".")
        let hostsOK = !imapHost.isEmpty && !smtpHost.isEmpty
        return emailOK && hostsOK && hasValidSecretForSubmit
    }

    var body: some View {
        let _ = L10n.shared.resolved
        HStack(spacing: 0) {
            // Left Pane: Calm Provider Navigation Rail
            VStack(alignment: .leading, spacing: 0) {
                Text(editingAccount == nil ? L("添加邮箱账号") : L("编辑邮箱"))
                    .font(.system(size: 14, weight: .bold))
                    .padding(.horizontal, 16)
                    .padding(.top, 18)
                    .padding(.bottom, 12)

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(providerGroups, id: \.title) { group in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(group.title)
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(.tertiary)
                                    .padding(.horizontal, 10)
                                    .padding(.bottom, 3)

                                ForEach(group.ids, id: \.self) { id in
                                    let preset = ProviderCatalog.preset(forId: id)
                                    let isSelected = (selectedPresetId == preset.id)
                                    Button {
                                        manualPresetOverride = true
                                        withAnimation(.easeOut(duration: 0.14)) {
                                            applyPreset(preset, overrideHosts: true)
                                        }
                                    } label: {
                                        HStack(spacing: 8) {
                                            Circle()
                                                .fill(preset.defaultColor.swiftUIColor.opacity(isSelected ? 1.0 : 0.72))
                                                .frame(width: 7.5, height: 7.5)
                                            Text(preset.name)
                                                .font(.system(size: 12.5, weight: isSelected ? .semibold : .regular))
                                                .foregroundStyle(isSelected ? .primary : .secondary)
                                                .lineLimit(1)
                                            Spacer(minLength: 0)
                                            if preset.id == "outlook" || preset.id == "gmail" {
                                                Text("OAuth")
                                                    .font(.system(size: 8.5, weight: .semibold))
                                                    .foregroundStyle(.secondary.opacity(0.8))
                                                    .padding(.horizontal, 4)
                                                    .padding(.vertical, 1)
                                                    .background(UniTheme.subtleFill, in: Capsule())
                                            }
                                        }
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6.5)
                                        .background(
                                            RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                                                .fill(isSelected ? UniTheme.selectedFill : Color.clear)
                                        )
                                        .contentShape(RoundedRectangle(cornerRadius: 7.5, style: .continuous))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.bottom, 16)
                }
            }
            .frame(width: 204)
            .background(.ultraThinMaterial)

            Divider()

            // Right Pane: Spacious Modern Form
            VStack(spacing: 0) {
                // Clean Hero Header
                HStack(spacing: 13) {
                    ProviderBadgeIcon(
                        shortText: activePreset.shortBadge,
                        color: color.swiftUIColor,
                        size: 40
                    )

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 8) {
                            Text(activePreset.name)
                                .font(.system(size: 16.5, weight: .bold))

                            if authMethod == .oauth2 {
                                Label("OAuth 2.0", systemImage: "lock.shield.fill")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(.blue)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Color.blue.opacity(0.12), in: Capsule())
                            } else if requiresIMAPID {
                                Label(L("IMAP ID 兼容"), systemImage: "checkmark.shield.fill")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(.green)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Color.green.opacity(0.12), in: Capsule())
                            }
                        }

                        Text(imapHost.isEmpty ? L("支持任意 IMAP / SMTP 或 OAuth 2.0 邮局") : "\(imapHost):\(imapPort)  ·  \(smtpHost):\(smtpPort)")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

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
                .padding(.horizontal, 24)
                .padding(.top, 20)
                .padding(.bottom, 16)

                Divider()

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        // Clean Auth Method Switcher (shown for OAuth-capable providers: Outlook, Gmail, Custom)
                        if OAuthProviderCatalog.supportsOAuth(providerId: selectedPresetId) {
                            HStack(spacing: 4) {
                                ForEach(AuthMethod.allCases) { method in
                                    let active = (authMethod == method)
                                    Button {
                                        withAnimation(.easeInOut(duration: 0.16)) {
                                            authMethod = method
                                        }
                                    } label: {
                                        HStack(spacing: 6) {
                                            Image(systemName: method == .oauth2 ? "safari.fill" : "key.fill")
                                                .font(.system(size: 11))
                                            Text(method.localizedName)
                                                .font(.system(size: 12, weight: active ? .semibold : .regular))
                                        }
                                        .foregroundStyle(active ? .primary : .secondary)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 7)
                                        .background(
                                            RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                                                .fill(active ? UniTheme.paperSurface : Color.clear)
                                                .shadow(color: active ? .black.opacity(0.06) : .clear, radius: 2, y: 1)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(3)
                            .background(UniTheme.subtleFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }

                        // Email Address
                        VStack(alignment: .leading, spacing: 6) {
                            Text(L("邮箱地址"))
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.secondary)
                            ModernInputField(
                                icon: "envelope",
                                placeholder: authMethod == .oauth2
                                    ? L("例如：name@outlook.com、name@gmail.com")
                                    : L("例如：name@qq.com、name@163.com、work@company.com"),
                                text: $emailAddress
                            )
                            .onChange(of: emailAddress) { oldValue, newValue in
                                handleEmailChange(oldEmail: oldValue, newEmail: newValue)
                            }
                        }

                        // Auth Credentials Section (Branches cleanly between OAuth 2.0 and Password)
                        if authMethod == .oauth2 {
                            oauthCredentialsBlock
                        } else {
                            passwordCredentialsBlock
                        }

                        // Display Name & Color Swatch
                        VStack(alignment: .leading, spacing: 12) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(L("账号名称（可选）"))
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(.secondary)
                                ModernInputField(
                                    icon: "tag",
                                    placeholder: L("例如：主力 QQ、Outlook 个人、公司企业邮"),
                                    text: $displayName
                                )
                            }

                            HStack {
                                Text(L("账号识别色"))
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                HStack(spacing: 9) {
                                    ForEach(AccountColor.allCases) { c in
                                        Button {
                                            withAnimation(.spring(response: 0.22, dampingFraction: 0.72)) {
                                                color = c
                                            }
                                        } label: {
                                            ZStack {
                                                Circle()
                                                    .fill(c.swiftUIColor)
                                                    .frame(width: 19, height: 19)
                                                if color == c {
                                                    Image(systemName: "checkmark")
                                                        .font(.system(size: 9, weight: .bold))
                                                        .foregroundStyle(.white)
                                                }
                                            }
                                            .scaleEffect(color == c ? 1.12 : 1.0)
                                        }
                                        .buttonStyle(.plain)
                                        .help(c.localizedName)
                                    }
                                }
                            }
                        }

                        // Tailored Setup Guide Accordion (hidden cleanly when provider already ships with a built-in OAuth Client ID)
                        if !(authMethod == .oauth2 && usingBuiltInOAuthClient) {
                            CleanAccordionCard(
                                title: authMethod == .oauth2 ? activeOAuthSpec.setupGuideTitle : activePreset.authGuideTitle,
                                subtitle: showAuthGuide ? nil : L("点击展开分步获取指引"),
                                icon: "info.circle",
                                iconTint: .accentColor,
                                isExpanded: $showAuthGuide
                            ) {
                                let steps = authMethod == .oauth2 ? activeOAuthSpec.setupGuideSteps : activePreset.authGuideSteps
                                VStack(alignment: .leading, spacing: 8) {
                                    ForEach(Array(steps.enumerated()), id: \.offset) { idx, step in
                                        HStack(alignment: .top, spacing: 9) {
                                            Text("\(idx + 1)")
                                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                                .foregroundStyle(Color.accentColor)
                                                .frame(width: 17, height: 17)
                                                .background(Color.accentColor.opacity(0.12), in: Circle())
                                            Text(step)
                                                .font(.system(size: 12))
                                                .foregroundStyle(.secondary)
                                                .fixedSize(horizontal: false, vertical: true)
                                        }
                                    }
                                    if authMethod == .password, let notes = activePreset.notes {
                                        Text(L("提示：\(notes)", en: "Tip: \(notes)", ja: "ヒント：\(notes)"))
                                            .font(.caption)
                                            .foregroundStyle(.orange)
                                            .padding(.top, 4)
                                    }
                                }
                            }
                        }

                        // Advanced Server Settings Accordion
                        let unsetHost = L("未填", en: "Not set", ja: "未設定")
                        CleanAccordionCard(
                            title: L("高级服务器与加密设置"),
                            subtitle: showAdvancedServer ? nil : "IMAP \(imapHost.isEmpty ? unsetHost : imapHost):\(imapPort) · SMTP \(smtpHost.isEmpty ? unsetHost : smtpHost):\(smtpPort)",
                            icon: "server.rack",
                            iconTint: .secondary,
                            isExpanded: $showAdvancedServer
                        ) {
                            VStack(alignment: .leading, spacing: 11) {
                                Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 9) {
                                    GridRow {
                                        Text(L("登录名")).font(.caption).foregroundStyle(.secondary)
                                        TextField(L("默认同邮箱地址"), text: $username)
                                            .textFieldStyle(.roundedBorder)
                                            .gridCellColumns(3)
                                    }
                                    GridRow {
                                        Text("IMAP").font(.caption).foregroundStyle(.secondary)
                                        TextField("imap.example.com", text: $imapHost)
                                            .textFieldStyle(.roundedBorder)
                                        TextField(L("端口"), value: $imapPort, format: .number)
                                            .textFieldStyle(.roundedBorder)
                                            .frame(width: 62)
                                        Picker("", selection: $imapSecurity) {
                                            ForEach(SecurityMode.allCases) { m in
                                                Text(m.localizedName).tag(m)
                                            }
                                        }
                                        .labelsHidden()
                                        .frame(width: 132)
                                    }
                                    GridRow {
                                        Text("SMTP").font(.caption).foregroundStyle(.secondary)
                                        TextField("smtp.example.com", text: $smtpHost)
                                            .textFieldStyle(.roundedBorder)
                                        TextField(L("端口"), value: $smtpPort, format: .number)
                                            .textFieldStyle(.roundedBorder)
                                            .frame(width: 62)
                                        Picker("", selection: $smtpSecurity) {
                                            ForEach(SecurityMode.allCases) { m in
                                                Text(m.localizedName).tag(m)
                                            }
                                        }
                                        .labelsHidden()
                                        .frame(width: 132)
                                    }
                                }

                                Toggle(isOn: $requiresIMAPID) {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(L("发送 RFC 2971 IMAP ID 身份声明"))
                                            .font(.system(size: 12, weight: .medium))
                                        Text(L("解决网易 163 / 126 / Yeah 等邮局报 Unsafe Login 拦截"))
                                            .font(.caption2)
                                            .foregroundStyle(.tertiary)
                                    }
                                }
                                .toggleStyle(.switch)
                                .controlSize(.small)
                                .padding(.top, 2)

                                Divider().padding(.vertical, 4)

                                VStack(alignment: .leading, spacing: 6) {
                                    Text(L("自定义回复地址 (Reply-To，可选)"))
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundStyle(.secondary)
                                    TextField(L("例如：support@company.com（对方点回复时自动发往此地址）"), text: $replyToAddress)
                                        .textFieldStyle(.roundedBorder)
                                }

                                VStack(alignment: .leading, spacing: 6) {
                                    Text(L("发件别名列表（可选，逗号分隔）"))
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundStyle(.secondary)
                                    TextField(L("例如：sales@company.com, billing@company.com"), text: $senderAliasesText)
                                        .textFieldStyle(.roundedBorder)
                                }
                            }
                        }

                        // Live Dual-Protocol Connection Diagnostics
                        if let result = testResult {
                            VStack(alignment: .leading, spacing: 8) {
                                diagnosticRow(label: L("IMAP 收信"), ok: result.imapSuccess, detail: result.imapDetail)
                                Divider()
                                diagnosticRow(label: L("SMTP 发信"), ok: result.smtpSuccess, detail: result.smtpDetail)
                            }
                            .padding(13)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                (result.allPassed ? Color.green : Color.red).opacity(0.07),
                                in: RoundedRectangle(cornerRadius: 11, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .strokeBorder((result.allPassed ? Color.green : Color.red).opacity(0.22), lineWidth: 1)
                            )
                        }
                    }
                    .padding(24)
                }

                Divider()

                // Balanced Minimal Footer
                HStack(spacing: 10) {
                    Button {
                        Task { await runConnectionTest() }
                    } label: {
                        if isTesting {
                            HStack(spacing: 6) {
                                ProgressView().controlSize(.small)
                                Text(L("检测中…"))
                            }
                        } else {
                            Label(L("测试连通性"), systemImage: "antenna.radiowaves.left.and.right")
                        }
                    }
                    .buttonStyle(.bordered)
                    .disabled(!canSubmit || isTesting || !hasValidSecretForTest)

                    Spacer()

                    Button(L("取消")) { dismiss() }
                        .buttonStyle(.bordered)

                    Button {
                        Task { await saveAndDismiss() }
                    } label: {
                        if isSaving {
                            ProgressView().controlSize(.small)
                        } else {
                            Text(L("保存并同步"))
                                .fontWeight(.semibold)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSubmit || isSaving)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 14)
                .background(UniTheme.windowCanvas)
            }
        }
        .frame(width: 756, height: 615)
        .onAppear {
            loadInitialState()
        }
    }

    // MARK: - Password Credentials Block

    private var passwordCredentialsBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(activePreset.requiresAppPassword ? L("授权码 / 专用密码") : L("邮箱密码"))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                if activePreset.requiresAppPassword {
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            showAuthGuide.toggle()
                        }
                    } label: {
                        Text(showAuthGuide ? L("收起指引") : L("如何获取授权码？"))
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(Color.accentColor)
                    }
                    .buttonStyle(.plain)
                }
            }
            ModernInputField(
                icon: "key",
                placeholder: editingAccount != nil
                    ? L("留空则继续沿用当前加密凭据库中的密码")
                    : (activePreset.requiresAppPassword ? L("粘贴邮箱网页端生成的客户端授权码") : L("请输入邮箱登录密码")),
                text: $password,
                isSecure: true
            )
        }
    }

    // MARK: - OAuth 2.0 Browser Sign-In Block

    private var oauthCredentialsBlock: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !usingBuiltInOAuthClient {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(L("OAuth Client ID（自动记住以便下次复用）"))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                        Spacer()
                        if activeOAuthSpec.hasBuiltInClient {
                            Button {
                                withAnimation(.easeInOut(duration: 0.16)) {
                                    useCustomOAuthClient = false
                                }
                            } label: {
                                Text(L("使用内置应用"))
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(Color.accentColor)
                            }
                            .buttonStyle(.plain)
                        } else {
                            Button {
                                withAnimation(.easeInOut(duration: 0.18)) {
                                    showAuthGuide.toggle()
                                }
                            } label: {
                                Text(showAuthGuide ? L("收起申请步骤") : L("免费获取 Client ID"))
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(Color.accentColor)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    ModernInputField(
                        icon: "person.badge.key",
                        placeholder: selectedPresetId == "outlook"
                            ? L("粘贴微软 Entra ID 应用的 Client ID（如 3a4b5c...）")
                            : L("粘贴 OAuth 桌面应用的 Client ID"),
                        text: $oauthClientId
                    )
                }

                if activeOAuthSpec.supportsClientSecret {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L("Client Secret（Google 桌面端必填 / 其他可选）"))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                        ModernInputField(
                            icon: "lock",
                            placeholder: L("粘贴 OAuth Client Secret（如 GOCSPX-...）"),
                            text: $oauthClientSecret,
                            isSecure: true
                        )
                    }
                }

                if activeOAuthSpec.id == "custom" {
                    VStack(alignment: .leading, spacing: 8) {
                        ModernInputField(icon: "link", placeholder: "Authorization Endpoint (https://.../authorize)", text: $customAuthEndpoint)
                        ModernInputField(icon: "arrow.triangle.2.circlepath", placeholder: "Token Endpoint (https://.../token)", text: $customTokenEndpoint)
                        ModernInputField(
                            icon: "list.bullet",
                            placeholder: L("Scopes（空格分隔，如 offline_access mail）", en: "Scopes (space-separated, e.g. offline_access mail)", ja: "Scopes（スペース区切り、例：offline_access mail）"),
                            text: $customScopes
                        )
                    }
                }
            }

            // OAuth Authorization Status & Trigger Button
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    if let bundle = oauthTokenBundle {
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark.seal.fill")
                                .foregroundStyle(.green)
                                .font(.system(size: 15))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(L("已通过浏览器完成 OAuth 2.0 授权"))
                                    .font(.system(size: 12.5, weight: .semibold))
                                Text(bundle.refreshToken != nil ? L("已获得长期 Refresh Token，过期自动静默刷新") : L("已获取 Access Token"))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Button(L("重新授权")) {
                            Task { await startOAuthBrowserSignIn() }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(isAuthorizingOAuth)
                    } else {
                        Button {
                            Task { await startOAuthBrowserSignIn() }
                        } label: {
                            HStack(spacing: 8) {
                                if isAuthorizingOAuth {
                                    ProgressView().controlSize(.small)
                                    Text(L("等待浏览器授权回调中…"))
                                } else {
                                    Image(systemName: "safari.fill")
                                    Text(selectedPresetId == "outlook"
                                         ? L("前往微软浏览器一键授权登录")
                                         : (selectedPresetId == "gmail"
                                            ? L("前往 Google 浏览器一键授权登录")
                                            : L("打开浏览器完成 OAuth 2.0 登录")))
                                        .fontWeight(.semibold)
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isAuthorizingOAuth || effectiveOAuthClientId.isEmpty)
                    }
                }

                if usingBuiltInOAuthClient {
                    HStack {
                        Label(L("已内置官方 OAuth 2.0 授权配置，登录后自动填入邮箱并静默续期"), systemImage: "checkmark.shield")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 6)
                        Button(L("自定义 Client ID")) {
                            withAnimation(.easeInOut(duration: 0.16)) {
                                useCustomOAuthClient = true
                            }
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                    }
                }
            }
            .padding(12)
            .background(
                (oauthTokenBundle != nil ? Color.green : Color.accentColor).opacity(0.065),
                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder((oauthTokenBundle != nil ? Color.green : Color.accentColor).opacity(0.2), lineWidth: 1)
            )

            if let oauthError {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                        .font(.caption)
                    Text(oauthError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }
        }
    }

    private func diagnosticRow(label: String, ok: Bool, detail: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: ok ? "checkmark.circle.fill" : "xmark.octagon.fill")
                .foregroundStyle(ok ? .green : .red)
                .font(.system(size: 13.5))
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.system(size: 12, weight: .semibold))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func savedClientIdKey(for presetId: String) -> String {
        "unimail.oauth.clientId.\(OAuthProviderCatalog.spec(forProviderId: presetId).id)"
    }

    private func savedClientSecretKey(for presetId: String) -> String {
        "unimail.oauth.clientSecret.\(OAuthProviderCatalog.spec(forProviderId: presetId).id)"
    }

    private func loadRememberedOAuthClient(for presetId: String) {
        let savedId = UserDefaults.standard.string(forKey: savedClientIdKey(for: presetId)) ?? ""
        if !savedId.isEmpty { oauthClientId = savedId }
        let savedSec = UserDefaults.standard.string(forKey: savedClientSecretKey(for: presetId)) ?? ""
        if !savedSec.isEmpty { oauthClientSecret = savedSec }
    }

    private func loadInitialState() {
        if let acc = editingAccount {
            selectedPresetId = acc.providerId
            authMethod = acc.authMethod
            emailAddress = acc.emailAddress
            displayName = acc.displayName
            username = acc.username
            imapHost = acc.imapHost
            imapPort = acc.imapPort
            imapSecurity = acc.imapSecurity
            smtpHost = acc.smtpHost
            smtpPort = acc.smtpPort
            smtpSecurity = acc.smtpSecurity
            requiresIMAPID = acc.requiresIMAPID
            color = acc.color
            replyToAddress = acc.replyToAddress ?? ""
            senderAliasesText = acc.senderAliases.joined(separator: ", ")
            oauthClientId = acc.oauthClientId ?? ""
            let spec = OAuthProviderCatalog.spec(forProviderId: acc.providerId)
            if let builtIn = spec.builtInClientId, let accClient = acc.oauthClientId, !accClient.isEmpty, accClient != builtIn {
                useCustomOAuthClient = true
            } else {
                useCustomOAuthClient = false
            }
            if oauthClientId.isEmpty {
                loadRememberedOAuthClient(for: acc.providerId)
            }
            showAdvancedServer = true
            showAuthGuide = false
            manualPresetOverride = true
        }
    }

    private func handleEmailChange(oldEmail: String, newEmail: String) {
        if username.isEmpty || username == oldEmail {
            username = newEmail
        }
        guard !manualPresetOverride, newEmail.contains("@") else { return }
        let detected = ProviderCatalog.detect(forEmail: newEmail)
        selectedPresetId = detected.preset.id
        imapHost = detected.imapHost
        imapPort = detected.preset.imapPort
        imapSecurity = detected.preset.imapSecurity
        smtpHost = detected.smtpHost
        smtpPort = detected.preset.smtpPort
        smtpSecurity = detected.preset.smtpSecurity
        requiresIMAPID = detected.preset.requiresIMAPID
        color = detected.preset.defaultColor
        // Outlook & Gmail default to built-in OAuth 2.0 browser sign-in automatically
        authMethod = (detected.preset.id == "outlook" || detected.preset.id == "gmail") ? .oauth2 : .password
        useCustomOAuthClient = false
        loadRememberedOAuthClient(for: detected.preset.id)
        if displayName.isEmpty {
            displayName = detected.preset.name
        }
        if detected.preset.id == "custom" {
            showAdvancedServer = true
        }
    }

    private func applyPreset(_ preset: ProviderPreset, overrideHosts: Bool) {
        selectedPresetId = preset.id
        if overrideHosts {
            if !preset.imapHost.isEmpty { imapHost = preset.imapHost }
            if !preset.smtpHost.isEmpty { smtpHost = preset.smtpHost }
        }
        imapPort = preset.imapPort
        imapSecurity = preset.imapSecurity
        smtpPort = preset.smtpPort
        smtpSecurity = preset.smtpSecurity
        requiresIMAPID = preset.requiresIMAPID
        color = preset.defaultColor
        authMethod = (preset.id == "outlook" || preset.id == "gmail") ? .oauth2 : .password
        useCustomOAuthClient = false
        oauthTokenBundle = nil
        oauthError = nil
        loadRememberedOAuthClient(for: preset.id)
        if displayName.isEmpty {
            displayName = preset.name
        }
        if preset.id == "custom" {
            showAdvancedServer = true
        }
    }

    private func startOAuthBrowserSignIn() async {
        oauthError = nil
        isAuthorizingOAuth = true
        defer { isAuthorizingOAuth = false }

        let trimmedId = effectiveOAuthClientId
        let trimmedSecret = effectiveOAuthClientSecret
        if !usingBuiltInOAuthClient {
            UserDefaults.standard.set(trimmedId, forKey: savedClientIdKey(for: selectedPresetId))
            if !trimmedSecret.isEmpty {
                UserDefaults.standard.set(trimmedSecret, forKey: savedClientSecretKey(for: selectedPresetId))
            }
        }

        do {
            let bundle = try await OAuthService.authorizeInBrowser(
                spec: activeOAuthSpec,
                clientId: trimmedId,
                clientSecret: trimmedSecret.isEmpty ? nil : trimmedSecret,
                loginHint: emailAddress.trimmingCharacters(in: .whitespacesAndNewlines)
            ) { url in
                DispatchQueue.main.async {
                    NSWorkspace.shared.open(url)
                }
            }
            self.oauthTokenBundle = bundle
            if let discoveredEmail = bundle.userEmail, discoveredEmail.contains("@") {
                let currentEmail = emailAddress.trimmingCharacters(in: .whitespacesAndNewlines)
                if currentEmail.isEmpty || currentEmail.caseInsensitiveCompare(discoveredEmail) != .orderedSame {
                    self.emailAddress = discoveredEmail
                    self.username = discoveredEmail
                } else if self.username.isEmpty || !self.username.contains("@") {
                    self.username = discoveredEmail
                }
            }
            if displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               let discoveredName = bundle.userDisplayName,
               !discoveredName.isEmpty {
                self.displayName = discoveredName
            }
        } catch {
            self.oauthError = error.localizedDescription
        }
    }

    private func buildAccountModel() -> MailAccount {
        let trimmedEmail = emailAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedUser = username.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedUser: String
        if authMethod == .oauth2 {
            resolvedUser = trimmedUser.contains("@") ? trimmedUser : trimmedEmail
        } else {
            resolvedUser = trimmedUser.isEmpty ? trimmedEmail : trimmedUser
        }
        let finalName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)

        return MailAccount(
            id: editingAccount?.id ?? UUID(),
            displayName: finalName.isEmpty ? activePreset.name : finalName,
            emailAddress: trimmedEmail,
            username: resolvedUser,
            providerId: selectedPresetId,
            authMethod: authMethod,
            oauthProviderId: authMethod == .oauth2 ? activeOAuthSpec.id : nil,
            oauthClientId: authMethod == .oauth2 ? effectiveOAuthClientId : nil,
            imapHost: imapHost.trimmingCharacters(in: .whitespacesAndNewlines),
            imapPort: imapPort,
            imapSecurity: imapSecurity,
            smtpHost: smtpHost.trimmingCharacters(in: .whitespacesAndNewlines),
            smtpPort: smtpPort,
            smtpSecurity: smtpSecurity,
            requiresIMAPID: requiresIMAPID,
            color: color,
            isEnabled: true,
            isDemo: editingAccount?.isDemo ?? false,
            lastSyncDate: editingAccount?.lastSyncDate,
            lastError: nil,
            replyToAddress: replyToAddress,
            senderAliases: senderAliasesText
                .replacingOccurrences(of: "，", with: ",")
                .replacingOccurrences(of: ";", with: ",")
                .split(separator: ",")
                .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { $0.contains("@") },
            createdAt: editingAccount?.createdAt ?? Date()
        )
    }

    private func serializedSecretToSave() -> String? {
        if authMethod == .oauth2 {
            return try? oauthTokenBundle?.encodedString()
        }
        return password.isEmpty ? nil : password
    }

    private func runConnectionTest() async {
        isTesting = true
        testResult = nil
        let model = buildAccountModel()
        let secret = serializedSecretToSave() ?? ""
        let result = await viewModel.testConnection(account: model, password: secret)
        testResult = result
        isTesting = false
    }

    private func saveAndDismiss() async {
        isSaving = true
        let model = buildAccountModel()
        await viewModel.saveAccount(model, password: serializedSecretToSave())
        isSaving = false
        dismiss()
    }
}
