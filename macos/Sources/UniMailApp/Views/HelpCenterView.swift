import SwiftUI
import UniMailCore

/// Native in-app Help Center & Keyboard Shortcut Reference page (replaces broken macOS Help Book alert).
struct HelpCenterView: View {
    @Bindable var viewModel: MailViewModel
    @Environment(\.colorScheme) private var colorScheme
    @State private var searchQuery: String = ""

    private struct HelpTopic: Identifiable {
        let id = UUID()
        let icon: String
        let tint: Color
        let title: String
        let summary: String
        let steps: [String]
    }

    private let topics: [HelpTopic] = [
        HelpTopic(
            icon: "person.crop.circle.badge.plus",
            tint: .blue,
            title: "接入多邮箱账号（国内授权码 & 海外 OAuth 2.0）",
            summary: "支持 QQ、163/126、阿里/腾讯企业邮、Gmail、Outlook、iCloud 及任意自定义 IMAP/SMTP。",
            steps: [
                "点击左上角 + 或按 ⌘⇧A 打开添加账号向导，输入邮箱即可自动识别服务器配置。",
                "QQ / 163 / 126 邮箱请先在网页端开启 IMAP 服务，并填入 16 位授权码（非登录密码）。",
                "Gmail 与 Outlook 支持标准 OAuth 2.0 浏览器一键授权，无需明文密码。",
                "在账号高级设置中可配置自定义回复地址 (Reply-To) 及多个发件别名。"
            ]
        ),
        HelpTopic(
            icon: "pencil.and.outline",
            tint: .purple,
            title: "高效写信：富文本、多签名档、定时与分别发送",
            summary: "支持独立多窗口写信、所见即所得排版与 Markdown 双模式自由切换。",
            steps: [
                "按 ⌘N 打开独立写信窗口，可同时撰写多封邮件不阻塞主窗口阅读。",
                "富文本工具栏支持字号、文字色、背景高亮、商务表格、超链接与正文内嵌图片；右侧可一键切换 Markdown。",
                "支持每账号管理多套签名档、定时发送、分别发送（群发单显）、防漏附件提醒与每 25 秒自动存草稿。"
            ]
        ),
        HelpTopic(
            icon: "tray.full.fill",
            tint: .orange,
            title: "收件箱整理：标签、稍后提醒、私人备注与智能筛选",
            summary: "像专业桌面客户端一样高效清空收件箱，不错过任何待办。",
            steps: [
                "右键任意邮件或点正文右上角 ⋯ 可打上 5 色分类标签、设定稍后提醒 (Snooze) 或写入仅本地可见的私人备注。",
                "侧边栏「待办提醒 (⌘6)」自动汇总全部提醒、标签与备注邮件，到点自动推送系统通知。",
                "在列表搜索框输入条件（如 from: / subject: / has:attachment / is:unread）后点书签图标，可保存为永久「智能筛选」。"
            ]
        ),
        HelpTopic(
            icon: "lock.shield.fill",
            tint: .green,
            title: "隐私防护、IMAP IDLE 实时推送与本地归档",
            summary: "全本地加密存储、防追踪像素屏蔽、Touch ID 应用锁与 iCloud 同步。",
            steps: [
                "默认开启 IMAP IDLE 实时秒推（新邮件 1~2 秒直达）与防追踪像素屏蔽（保留正文图片同时剥离隐藏追踪器）。",
                "按 ⌘⌃L 可立即隐私锁定窗口，点击解锁按钮后通过 Touch ID 或系统密码解锁。",
                "支持双击 Finder 中的 .eml 文件直接阅读、点击网页 mailto: 直接写信、以及批量导出 .eml 与 iCloud 云盘备份。"
            ]
        ),
        HelpTopic(
            icon: "cpu.fill",
            tint: .indigo,
            title: "AI Agent 接入（unimail-mcp 14 个工具）",
            summary: "让 Antigravity、Claude Desktop、Cursor 等 AI 助手安全读写和整理你的邮箱。",
            steps: [
                "在左侧「效率工具 → MCP · AI Agent」页面一键复制标准 JSON 配置。",
                "支持查询账号、检索与阅读邮件、提取验证码、发送邮件、套用模板，以及打标签、设稍后提醒与写入备注。"
            ]
        )
    ]

    private let shortcuts: [(keys: String, title: String)] = [
        ("⌘ 1 ~ 6", "收件箱 / 未读 / 星标 / 已发送 / 草稿 / 待办提醒"),
        ("⌘ ↓ / ↑", "下一封 / 上一封邮件"),
        ("⌘ N", "打开独立多账号写信窗口"),
        ("⌘ R", "立即同步全部邮箱"),
        ("⌘ K", "唤出快捷命令与邮件跳转面板"),
        ("⌘ F", "搜索邮件列表（支持 from: / has:attachment）"),
        ("⌘ ⇧ F", "在当前邮件正文中查找关键词"),
        ("⌘ O", "打开本地 .eml 邮件文件预览"),
        ("⌘ E", "归档当前邮件（可 ⌘Z 撤销）"),
        ("⌘ Z", "撤销刚刚的删除或归档"),
        ("⌘ ⇧ U", "切换已读 / 未读"),
        ("⌘ ⇧ L", "切换星标"),
        ("⌘ ⇧ E", "聚焦底部行内快速回复"),
        ("⌘ \\", "进入 / 退出沉浸专注阅读"),
        ("⌘ ⌃ L", "立即隐私锁定 UniMail"),
        ("⌘ + / - / 0", "放大 / 缩小 / 重置正文字号")
    ]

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
        VStack(spacing: 0) {
            WorkspacePageHeader(
                title: "UniMail 使用帮助与指南",
                subtitle: "版本 v\(UniMailVersion.current) (Build \(UniMailVersion.build)) · 原生 macOS 多账号高效邮件客户端",
                icon: "questionmark.circle.fill",
                iconTint: viewModel.visualVibe.accentTint(for: colorScheme),
                vibe: viewModel.visualVibe
            ) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.tertiary)
                    TextField("搜索帮助主题或快捷键…", text: $searchQuery)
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
                            Text("欢迎使用 UniMail \(UniMailVersion.current)")
                                .font(.system(size: 15.5, weight: .bold, design: viewModel.visualVibe.headlineFontDesign))
                            Text("所有独立工具均直接在右侧工作区展开，随时点击左侧收件箱返回邮件浏览。")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button {
                            viewModel.openTool(.themes)
                        } label: {
                            Label("主题外观", systemImage: "paintpalette")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Button {
                            viewModel.showingAddAccount = true
                        } label: {
                            Label("添加邮箱", systemImage: "plus")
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
                            Text("功能使用指南")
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
                            Text("键盘快捷键速查表")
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
                    HStack(spacing: 14) {
                        Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                            .font(.system(size: 24))
                            .foregroundStyle(Color.accentColor)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("软件版本与自动更新 · UniMail v\(UniMailVersion.current) (Build \(UniMailVersion.build))")
                                .font(.system(size: 13.5, weight: .bold))
                            Text(AppUpdateService.shared.statusMessage ?? "已开启自动检测更新（启动时及每 6 小时检查一次官网最新版本）")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if AppUpdateService.shared.availableUpdate != nil {
                            Button {
                                Task { await AppUpdateService.shared.downloadAndInstallUpdate() }
                            } label: {
                                Text(AppUpdateService.shared.isDownloading ? "下载中…" : "下载并安装")
                                    .font(.system(size: 12, weight: .semibold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(Color.accentColor, in: Capsule())
                                    .foregroundStyle(.white)
                            }
                            .buttonStyle(.plain)
                        }
                        Button {
                            Task { await AppUpdateService.shared.checkForUpdates(manual: true) }
                        } label: {
                            Text(AppUpdateService.shared.isChecking ? "检查中…" : "检查更新")
                                .font(.system(size: 12, weight: .medium))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(UniTheme.subtleFill, in: Capsule())
                                .overlay(Capsule().strokeBorder(UniTheme.hairline, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .disabled(AppUpdateService.shared.isChecking)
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
