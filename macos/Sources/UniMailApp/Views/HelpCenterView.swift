import SwiftUI
import UniMailCore

/// Native in-app Help Center & Keyboard Shortcut Reference page.
struct HelpCenterView: View {
    @Bindable var viewModel: MailViewModel
    @Environment(\.colorScheme) private var colorScheme
    @State private var searchQuery: String = ""

    private struct HelpTopic: Identifiable {
        let id: String
        let icon: String
        let tint: Color
        let title: String
        let summary: String
        let steps: [String]
    }

    private var topics: [HelpTopic] {
        [
            HelpTopic(
                id: "accounts",
                icon: "person.crop.circle.badge.plus",
                tint: .blue,
                title: L("接入多邮箱账号（国内授权码 & 海外 OAuth 2.0）", en: "Connect Multiple Accounts (OAuth 2.0 & IMAP/SMTP)", ja: "複数メールアカウントの連携（OAuth 2.0 & IMAP/SMTP）"),
                summary: L("支持 QQ、163/126、阿里/腾讯企业邮、Gmail、Outlook、iCloud 及任意自定义 IMAP/SMTP。", en: "Supports Gmail, Outlook, iCloud, QQ, NetEase 163/126, Alibaba/Tencent Exmail, and custom IMAP/SMTP.", ja: "Gmail・Outlook・iCloud・QQ・163/126・各種企業メールや独自 IMAP/SMTP に対応。"),
                steps: [
                    L("点击右上角 + 或按 ⌘⇧A 打开添加账号向导，输入邮箱即可自动识别服务器配置。", en: "Click + in the top bar or press ⌘⇧A to add an account; server settings are auto-detected.", ja: "右上の + または ⌘⇧A で追加ウィザードを開くと、サーバー設定を自動検出します。"),
                    L("QQ / 163 / 126 邮箱请先在网页端开启 IMAP 服务，并填入 16 位授权码（非登录密码）。", en: "For QQ / 163 / 126 / iCloud, enable IMAP and enter your app-specific password or authorization code.", ja: "QQ / 163 / iCloud などでは IMAP を有効にし、アプリ専用パスワード／認証コードを入力してください。"),
                    L("Gmail 与 Outlook 支持标准 OAuth 2.0 浏览器一键授权，无需明文密码。", en: "Gmail and Outlook support standard OAuth 2.0 browser sign-in without storing plain passwords.", ja: "Gmail と Outlook は安全な OAuth 2.0 ブラウザ認証に対応しています。"),
                    L("在账号高级设置中可配置自定义回复地址 (Reply-To) 及多个发件别名。", en: "Configure custom Reply-To addresses, sender aliases, and signatures in Account Settings.", ja: "詳細設定から Reply-To アドレス・送信エイリアス・署名を構成できます。")
                ]
            ),
            HelpTopic(
                id: "compose",
                icon: "pencil.and.outline",
                tint: .purple,
                title: L("高效写信：富文本、多签名档、定时与分别发送", en: "Fast Composing: Rich Text, Signatures, Scheduling & Individual Send", ja: "快適な作成：リッチテキスト・複数署名・予約送信・個別送信"),
                summary: L("支持独立多窗口写信、所见即所得排版与 Markdown 双模式自由切换。", en: "Standalone compose windows, WYSIWYG rich text & Markdown toggle, and faithful HTML quoting.", ja: "独立ウィンドウでの作成、リッチテキスト / Markdown 切替、HTML 完全保持引用に対応。"),
                steps: [
                    L("按 ⌘N 或单键 C 打开独立写信窗口，可同时撰写多封邮件不阻塞主窗口阅读。", en: "Press ⌘N or C to open a standalone compose window without blocking your inbox.", ja: "⌘N または C キーで独立した作成ウィンドウを開き、受信箱を見ながら作成できます。"),
                    L("富文本工具栏支持字号、文字色、背景高亮、商务表格、超链接与正文内嵌图片；右侧可一键切换 Markdown。", en: "Insert tables, links, inline images, and colors in rich text, or switch to Markdown with live preview.", ja: "文字サイズ・色・表・リンク・インライン画像に対応し、ワンクリックで Markdown へ切替可能。"),
                    L("支持每账号管理多套签名档、定时发送、分别发送（群发单显）、防漏附件提醒与每 25 秒自动存草稿。", en: "Includes per-account signatures, scheduled send, individual recipients, missing-attachment guard, and auto-draft.", ja: "アカウント別署名・予約送信・個別送信・添付忘れ防止・自動下書き保存を備えています。")
                ]
            ),
            HelpTopic(
                id: "triage",
                icon: "tray.full.fill",
                tint: .orange,
                title: L("收件箱整理：悬停快操、单键键盘流、标签与智能筛选", en: "Inbox Triage: Hover Actions, Single-Key Flow, Labels & Smart Searches", ja: "受信箱整理：ホバー操作・単キー操作・ラベル・スマート検索"),
                summary: L("像专业桌面客户端一样高效清空收件箱，不错过任何待办。", en: "Reach Inbox Zero effortlessly with J/K navigation, hover buttons, snooze, and saved filters.", ja: "J/K 移動・ホバーボタン・スヌーズ・保存検索で効率よくメールを整理。"),
                steps: [
                    L("鼠标悬停任意邮件行即可一键切换已读、星标、归档或删除；也可直接按 J/K/E/S/U/R/F/C 单键极速处理。", en: "Hover over any message row for 1-click Read/Star/Archive/Delete, or use J/K/E/S/U/R/F/C shortcuts.", ja: "メール行にカーソルを合わせるだけで既読・スター・アーカイブ・削除ができ、J/K/E/S/U/R/F/C にも対応。"),
                    L("右键任意邮件或点正文右上角 ⋯ 可打上 5 色分类标签、设定稍后提醒 (Snooze) 或写入私人备注。", en: "Right-click any message to apply color labels, snooze reminders, or private local notes.", ja: "右クリックからカラーラベル・スヌーズ通知・ローカルメモを設定できます。"),
                    L("在列表搜索框输入条件（如 from: / subject: / has:attachment / is:unread）后点书签图标，可保存为永久「智能筛选」。", en: "Save complex search queries (from:, subject:, has:attachment, is:unread) to the sidebar with the bookmark icon.", ja: "検索条件（from: / subject: / has:attachment / is:unread）をブックマークしてサイドバーに保存できます。")
                ]
            ),
            HelpTopic(
                id: "privacy",
                icon: "lock.shield.fill",
                tint: .green,
                title: L("隐私防护、后台常驻收信与自动更新", en: "Privacy, Background Sync & Auto-Updates", ja: "プライバシー保護・常駐受信・自動アップデート"),
                summary: L("全本地加密存储、防追踪像素屏蔽、Touch ID 应用锁与 iCloud 同步。", en: "100% local AES-256-GCM encryption, tracker blocking, Touch ID lock, Menu Bar sync, and iCloud backup.", ja: "ローカル AES-256-GCM 暗号化、トラッカー遮断、Touch ID ロック、メニューバー常駐・iCloud 同期。"),
                steps: [
                    L("关闭主窗口后自动在顶部菜单栏常驻并保持 IMAP IDLE 实时秒推与防追踪像素屏蔽。", en: "Closing the main window keeps UniMail alive in the Menu Bar with live IMAP IDLE push and tracker blocking.", ja: "ウィンドウを閉じてもメニューバーに常駐し、IMAP IDLE 即時受信とトラッカー遮断を継続します。"),
                    L("按 ⌘⌃L 可立即隐私锁定窗口，点击解锁按钮后通过 Touch ID 或系统密码解锁。", en: "Press ⌘⌃L anytime to lock UniMail behind Touch ID or your macOS password.", ja: "⌘⌃L で即座に画面をロックし、Touch ID またはシステムパスワードで解除できます。"),
                    L("支持中/英/日三语默认跟随系统，并在启动及每 6 小时自动检测官网新版本。", en: "Automatically follows your system language (EN / JA / ZH) and checks for verified updates every 6 hours.", ja: "日本語・英語・中国語は OS 設定に自動追従し、起動時および 6 時間ごとに自動更新を確認します。")
                ]
            ),
            HelpTopic(
                id: "mcp",
                icon: "cpu.fill",
                tint: .indigo,
                title: L("AI Agent 接入（unimail-mcp 14 个工具）", en: "AI Agent Integration (14 Native MCP Tools)", ja: "AI エージェント連携（14 個のネイティブ MCP ツール）"),
                summary: L("让 Antigravity、Claude Desktop、Cursor 等 AI 助手安全读写和整理你的邮箱。", en: "Connect Antigravity, Claude Desktop, Cursor, or Codex CLI directly to your local inbox.", ja: "Antigravity・Claude Desktop・Cursor・Codex CLI をローカル受信箱へ安全に接続。"),
                steps: [
                    L("在左侧「效率工具 → MCP · AI Agent」页面一键复制标准 JSON 配置。", en: "Open Tools → MCP · AI Agent in the sidebar to copy the ready-to-use JSON snippet.", ja: "サイドバーの「MCP · AI Agent」から設定 JSON をワンクリックコピーできます。"),
                    L("支持查询账号、检索与阅读邮件、提取验证码、发送邮件、套用模板，以及打标签、设稍后提醒与写入备注。", en: "Supports listing accounts, searching & reading mail, extracting OTP codes, sending/templates, labels, snooze, and notes.", ja: "アカウント一覧、検索・閲覧、認証コード抽出、送信・テンプレート、ラベル・スヌーズ・メモに対応。")
                ]
            )
        ]
    }

    private var shortcuts: [(keys: String, title: String)] {
        [
            ("J / K / ↓ / ↑", L("下一封 / 上一封邮件", en: "Next / Previous Message", ja: "次 / 前のメッセージ")),
            ("C / ⌘ N", L("撰写新邮件", en: "Compose New Email", ja: "新規メール作成")),
            ("R / A / F", L("回复 / 全部回复 / 转发", en: "Reply / Reply All / Forward", ja: "返信 / 全員に返信 / 転送")),
            ("E / ⌘ E", L("归档当前邮件（可 ⌘Z 撤销）", en: "Archive Message (⌘Z to Undo)", ja: "アーカイブ（⌘Z で取消）")),
            ("S / ⌘ ⇧ L", L("切换星标", en: "Toggle Star", ja: "スターを切り替え")),
            ("U / ⌘ ⇧ U", L("切换已读 / 未读", en: "Toggle Read / Unread", ja: "既読 / 未読を切り替え")),
            ("/  /  ⌘ F", L("聚焦搜索邮件列表", en: "Focus Search Bar", ja: "検索欄へフォーカス")),
            ("?  /  ⌘ ⇧ /", L("打开快捷键速查面板", en: "Keyboard Shortcut Guide", ja: "ショートカット一覧を表示")),
            ("⌘ 1 ~ 6", L("收件箱 / 未读 / 星标 / 已发送 / 草稿 / 待办提醒", en: "Inbox / Unread / Starred / Sent / Drafts / To-Do", ja: "受信箱 / 未読 / スター / 送信済 / 下書き / ToDo")),
            ("⌘ R", L("立即同步全部邮箱", en: "Sync All Accounts", ja: "全アカウントを同期")),
            ("⌘ K", L("唤出快捷命令面板", en: "Open Command Palette", ja: "コマンドパレットを開く")),
            ("⌘ ⌥ F", L("在当前邮件正文中查找", en: "Find Inside Current Email", ja: "本文内を検索")),
            ("⌘ Z", L("撤销刚刚的删除或归档", en: "Undo Delete / Archive", ja: "削除・アーカイブを取り消す")),
            ("⌘ \\", L("进入 / 退出沉浸专注阅读", en: "Toggle Zen Focus Mode", ja: "集中モード切替")),
            ("⌘ ⌃ L", L("立即隐私锁定 UniMail", en: "Lock UniMail Now", ja: "プライバシーロック")),
            ("⌘ + / - / 0", L("放大 / 缩小 / 重置正文字号", en: "Zoom In / Out / Reset Font", ja: "文字サイズ拡大 / 縮小 / リセット"))
        ]
    }

    private var filteredTopics: [HelpTopic] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return topics }
        return topics.filter {
            $0.title.localizedCaseInsensitiveContains(q)
                || $0.summary.localizedCaseInsensitiveContains(q)
                || $0.steps.contains { $0.localizedCaseInsensitiveContains(q) }
        }
    }

    private var filteredShortcuts: [(keys: String, title: String)] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return shortcuts }
        return shortcuts.filter {
            $0.keys.localizedCaseInsensitiveContains(q) || $0.title.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        let _ = L10n.shared.resolved
        VStack(spacing: 0) {
            WorkspacePageHeader(
                title: L("UniMail 使用帮助与指南"),
                subtitle: L(
                    "版本 v\(UniMailVersion.current) (Build \(UniMailVersion.build)) · 原生 macOS 多账号高效邮件客户端",
                    en: "v\(UniMailVersion.current) (Build \(UniMailVersion.build)) · Native macOS Local-First Email Client",
                    ja: "v\(UniMailVersion.current) (Build \(UniMailVersion.build)) · ネイティブ macOS メールクライアント"
                ),
                icon: "questionmark.circle.fill",
                iconTint: viewModel.visualVibe.accentTint(for: colorScheme),
                vibe: viewModel.visualVibe
            ) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.tertiary)
                    TextField(L("搜索帮助主题或快捷键…", en: "Search topics or shortcuts…", ja: "ヘルプやショートカットを検索…"), text: $searchQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .frame(width: 190)
                    if !searchQuery.isEmpty {
                        Button { searchQuery = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(UniTheme.subtleFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(UniTheme.hairline, lineWidth: 1))
            }

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    // Quick Actions Banner
                    HStack(spacing: 14) {
                        UniMailLogoMark(size: 46)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(L("欢迎使用 UniMail \(UniMailVersion.current)", en: "Welcome to UniMail \(UniMailVersion.current)", ja: "UniMail \(UniMailVersion.current) へようこそ"))
                                .font(.system(size: 15.5, weight: .bold, design: viewModel.visualVibe.headlineFontDesign))
                            Text(L("所有独立工具均直接在右侧工作区展开，随时点击左侧收件箱返回邮件浏览。", en: "All workspace tools open inline on the right. Click any mailbox on the left to return to mail.", ja: "すべてのツールは右ペインに開きます。左の受信箱をクリックするとメール一覧へ戻ります。"))
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Menu {
                            ForEach(AppLanguage.allCases) { lang in
                                Button {
                                    L10n.shared.preference = lang
                                } label: {
                                    if L10n.shared.preference == lang {
                                        Label(lang.nativeMenuLabel, systemImage: "checkmark")
                                    } else {
                                        Text(lang.nativeMenuLabel)
                                    }
                                }
                            }
                        } label: {
                            Label(L10n.shared.preference.shortCode, systemImage: "globe")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .menuStyle(.borderedButton)
                        .controlSize(.small)

                        Button {
                            viewModel.openTool(.themes)
                        } label: {
                            Label(L("主题外观"), systemImage: "paintpalette")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Button {
                            viewModel.showingAddAccount = true
                        } label: {
                            Label(L("添加邮箱", en: "Add Account", ja: "アカウント追加"), systemImage: "plus")
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                    .padding(18)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(UniTheme.hairline, lineWidth: 1))

                    // Help Guide Cards
                    if !filteredTopics.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(L("功能使用指南", en: "Feature Guide", ja: "機能ガイド"))
                                .font(.system(size: 13.5, weight: .bold))

                            ForEach(filteredTopics) { topic in
                                VStack(alignment: .leading, spacing: 10) {
                                    HStack(spacing: 10) {
                                        Image(systemName: topic.icon)
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundStyle(topic.tint)
                                            .frame(width: 28, height: 28)
                                            .background(topic.tint.opacity(0.13), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                                        VStack(alignment: .leading, spacing: 1.5) {
                                            Text(topic.title)
                                                .font(.system(size: 14, weight: .bold))
                                            Text(topic.summary)
                                                .font(.system(size: 11.5))
                                                .foregroundStyle(.secondary)
                                        }
                                    }

                                    VStack(alignment: .leading, spacing: 6) {
                                        ForEach(Array(topic.steps.enumerated()), id: \.offset) { idx, step in
                                            HStack(alignment: .top, spacing: 8) {
                                                Text("\(idx + 1).")
                                                    .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                                                    .foregroundStyle(topic.tint)
                                                    .frame(width: 16, alignment: .trailing)
                                                Text(step)
                                                    .font(.system(size: 12.5))
                                                    .foregroundStyle(.primary.opacity(0.88))
                                                    .fixedSize(horizontal: false, vertical: true)
                                            }
                                        }
                                    }
                                    .padding(.leading, 4)
                                }
                                .padding(16)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(UniTheme.hairline, lineWidth: 1))
                            }
                        }
                    }

                    // Full Keyboard Shortcuts Grid
                    if !filteredShortcuts.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(L("键盘快捷键速查表", en: "Keyboard Shortcuts", ja: "キーボードショートカット一覧"))
                                .font(.system(size: 13.5, weight: .bold))

                            LazyVGrid(
                                columns: [
                                    GridItem(.flexible(minimum: 240), spacing: 12),
                                    GridItem(.flexible(minimum: 240), spacing: 12)
                                ],
                                spacing: 10
                            ) {
                                ForEach(filteredShortcuts, id: \.keys) { item in
                                    HStack(spacing: 10) {
                                        Text(item.title)
                                            .font(.system(size: 12.5))
                                            .foregroundStyle(.primary.opacity(0.9))
                                            .lineLimit(1)
                                        Spacer()
                                        Text(item.keys)
                                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                            .foregroundStyle(viewModel.visualVibe.accentTint(for: colorScheme))
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 3.5)
                                            .background(
                                                viewModel.visualVibe.accentTint(for: colorScheme).opacity(0.12),
                                                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            )
                                    }
                                    .padding(.horizontal, 13)
                                    .padding(.vertical, 9)
                                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(UniTheme.hairline, lineWidth: 1))
                                }
                            }
                        }
                    }

                    // Auto-Update Status Card
                    let updater = AppUpdateService.shared
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 14) {
                            Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                                .font(.system(size: 24))
                                .foregroundStyle(updater.isReadyToRestart ? Color.green : Color.accentColor)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(L("软件版本与自动更新 · UniMail v\(UniMailVersion.current) (Build \(UniMailVersion.build))", en: "Version & Auto-Updates · UniMail v\(UniMailVersion.current) (Build \(UniMailVersion.build))", ja: "バージョンと自動更新 · UniMail v\(UniMailVersion.current) (Build \(UniMailVersion.build))"))
                                    .font(.system(size: 13.5, weight: .bold))
                                Text(updater.statusMessage ?? L("已开启自动检测更新（启动时及每 6 小时检查一次官网最新版本）", en: "Automatic update checks enabled (on launch and every 6 hours)", ja: "自動アップデート確認が有効です（起動時および 6 時間ごと）"))
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                            Spacer()
                            if updater.availableUpdate != nil {
                                let ready = updater.isReadyToRestart
                                Button {
                                    Task { await updater.downloadAndInstallUpdate() }
                                } label: {
                                    Text(
                                        updater.isApplyingUpdate
                                            ? L("正在重启…", en: "Restarting…", ja: "再起動中…")
                                            : updater.isDownloading
                                                ? L("下载中 \(updater.progressPercent)%", en: "Downloading \(updater.progressPercent)%", ja: "ダウンロード中 \(updater.progressPercent)%")
                                                : ready
                                                    ? L("立即重启更新", en: "Restart to Update", ja: "再起動して更新")
                                                    : L("更新并重启", en: "Update & Restart", ja: "更新して再起動")
                                    )
                                        .font(.system(size: 12, weight: .semibold))
                                        .monospacedDigit()
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 6)
                                        .background(ready ? Color.green : Color.accentColor, in: Capsule())
                                        .foregroundStyle(.white)
                                }
                                .buttonStyle(.plain)
                                .disabled(updater.isDownloading || updater.isApplyingUpdate)
                            }
                            Button {
                                Task { await updater.checkForUpdates(manual: true) }
                            } label: {
                                Text(updater.isChecking ? L("检查中…") : L("检查更新"))
                                    .font(.system(size: 12, weight: .medium))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(UniTheme.subtleFill, in: Capsule())
                                    .overlay(Capsule().strokeBorder(UniTheme.hairline, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                            .disabled(updater.isChecking)
                        }

                        if updater.isDownloading {
                            VStack(alignment: .leading, spacing: 5) {
                                ProgressView(value: updater.downloadProgress, total: 1.0)
                                    .progressViewStyle(.linear)
                                    .tint(Color.accentColor)
                                HStack {
                                    Text(updater.formattedProgressDetail)
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundStyle(.secondary)
                                        .monospacedDigit()
                                    Spacer()
                                    Text("\(updater.progressPercent)%")
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(Color.accentColor)
                                        .monospacedDigit()
                                }
                            }
                        }
                    }
                    .padding(16)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(UniTheme.hairline, lineWidth: 1))
                }
                .padding(28)
                .frame(maxWidth: 1000)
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
