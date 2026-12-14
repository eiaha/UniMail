import SwiftUI
import UniMailCore

// MARK: - Tactile Spring Press Button Style

struct SpringPressButtonStyle: ButtonStyle {
    var scale: CGFloat = 0.96

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1.0)
            .animation(.spring(response: 0.22, dampingFraction: 0.65), value: configuration.isPressed)
    }
}

// MARK: - Animated Star Button with Golden Sparkle Burst

struct AnimatedStarButton: View {
    let isStarred: Bool
    var size: CGFloat = 26
    let action: () -> Void

    @State private var isHovered = false
    @State private var burstPhase: CGFloat = 0
    @State private var showBurst = false

    var body: some View {
        let helpText: String = isStarred ? L("取消星标 (⌘⇧L)") : L("添加星标 (⌘⇧L)")
        let iconColor: Color = isStarred ? .orange : (isHovered ? .primary : .secondary)
        let bgColor: Color = isHovered ? UniTheme.hoverFill : .clear

        Button {
            if !isStarred {
                triggerBurst()
            }
            action()
        } label: {
            ZStack {
                if showBurst {
                    sparkleBurstLayer
                }

                Image(systemName: isStarred ? "star.fill" : "star")
                    .font(.system(size: size * 0.48, weight: .medium))
                    .foregroundStyle(iconColor)
                    .scaleEffect(isStarred && showBurst ? 1.24 : 1.0)
                    .animation(.spring(response: 0.24, dampingFraction: 0.5), value: isStarred)
            }
            .frame(width: size, height: size)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(bgColor)
            )
        }
        .buttonStyle(SpringPressButtonStyle(scale: 0.88))
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHovered = hovering
            }
        }
        .help(helpText)
    }

    @ViewBuilder
    private var sparkleBurstLayer: some View {
        let radius: CGFloat = 6 + burstPhase * 11
        let dotOpacity: Double = Double(1.0 - burstPhase)
        let dotScale: CGFloat = 1.0 - burstPhase * 0.4
        ForEach(0..<6, id: \.self) { index in
            let angle: Double = Double(index) * (Double.pi / 3.0)
            let dx: CGFloat = CGFloat(cos(angle)) * radius
            let dy: CGFloat = CGFloat(sin(angle)) * radius
            Circle()
                .fill(Color.orange)
                .frame(width: 3.5, height: 3.5)
                .offset(x: dx, y: dy)
                .opacity(dotOpacity)
                .scaleEffect(dotScale)
        }
    }

    private func triggerBurst() {
        burstPhase = 0
        showBurst = true
        withAnimation(.easeOut(duration: 0.36)) {
            burstPhase = 1.0
        }
        Task {
            try? await Task.sleep(for: .milliseconds(380))
            showBurst = false
            burstPhase = 0
        }
    }
}

// MARK: - Smart One-Click Copy Pill (OTP Codes, Tracking Numbers, Amounts)

struct SmartHighlightPill: View {
    let highlight: SmartHighlight
    var compact: Bool = false
    var onSearchCorrespondence: ((String) -> Void)? = nil
    let onCopy: (String, String) -> Void

    @State private var didCopy = false
    @State private var isHovered = false

    private var accentColor: Color {
        switch highlight.kind {
        case .verificationCode: return Color(red: 0.06, green: 0.52, blue: 0.99)
        case .trackingNumber: return Color(red: 0.96, green: 0.54, blue: 0.08)
        case .ticketNumber: return Color(red: 0.45, green: 0.34, blue: 0.92)
        case .receiptNumber: return Color(red: 0.05, green: 0.62, blue: 0.68)
        case .amount: return Color(red: 0.16, green: 0.74, blue: 0.42)
        }
    }

    private var iconName: String {
        if didCopy { return "checkmark" }
        switch highlight.kind {
        case .verificationCode: return "key.viewfinder"
        case .trackingNumber: return "shippingbox.fill"
        case .ticketNumber: return "ticket.fill"
        case .receiptNumber: return "doc.plaintext.fill"
        case .amount: return "yensign.circle.fill"
        }
    }

    var body: some View {
        let showSearchAction = !compact && highlight.isSearchable && onSearchCorrespondence != nil
        HStack(spacing: 0) {
            Button {
                onCopy(highlight.copyValue, highlight.label)
                withAnimation(.spring(response: 0.24, dampingFraction: 0.65)) {
                    didCopy = true
                }
                Task {
                    try? await Task.sleep(for: .seconds(1.5))
                    withAnimation(.easeOut(duration: 0.2)) {
                        didCopy = false
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: iconName)
                        .font(.system(size: compact ? 9.5 : 11, weight: .semibold))
                    Text(didCopy ? L("已复制 \(highlight.copyValue)", en: "Copied \(highlight.copyValue)", ja: "コピー済み \(highlight.copyValue)") : highlight.label)
                        .font(.system(size: compact ? 10.5 : 11.5, weight: .semibold, design: .monospaced))
                        .lineLimit(1)
                    if !didCopy && !compact {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 9.5))
                            .opacity(isHovered ? 0.95 : 0.55)
                    }
                }
                .foregroundStyle(didCopy ? .white : accentColor)
                .padding(.leading, compact ? 7 : 10)
                .padding(.trailing, showSearchAction ? 8 : (compact ? 7 : 10))
                .padding(.vertical, compact ? 2.5 : 4.5)
            }
            .buttonStyle(SpringPressButtonStyle(scale: 0.94))
            .help(L("点击一键复制「\(highlight.copyValue)」", en: "Click to copy \"\(highlight.copyValue)\"", ja: "クリックして「\(highlight.copyValue)」をコピー"))
            .accessibilityLabel(L("复制 \(highlight.label)"))

            if showSearchAction, let onSearchCorrespondence {
                Rectangle()
                    .fill(didCopy ? Color.white.opacity(0.35) : accentColor.opacity(0.28))
                    .frame(width: 1, height: 13)

                Button {
                    onSearchCorrespondence(highlight.copyValue)
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 9.5, weight: .semibold))
                        Text(L("查往来", en: "Find Thread", ja: "履歴検索"))
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundStyle(didCopy ? .white : accentColor)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4.5)
                }
                .buttonStyle(SpringPressButtonStyle(scale: 0.94))
                .help(L("搜索包含「\(highlight.copyValue)」的全部往来邮件", en: "Search all correspondence mentioning \"\(highlight.copyValue)\"", ja: "「\(highlight.copyValue)」を含むやり取りを検索"))
                .accessibilityLabel(L("搜索 \(highlight.label) 往来邮件"))
            }
        }
        .background(
            Capsule()
                .fill(didCopy ? Color.green : accentColor.opacity(isHovered ? 0.17 : 0.11))
        )
        .overlay(
            Capsule()
                .strokeBorder(didCopy ? Color.clear : accentColor.opacity(0.32), lineWidth: 1)
        )
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHovered = hovering
            }
        }
    }
}

// MARK: - Living Ambient Aura & Vibe Surface Helper

struct AmbientAuraBackdrop: View {
    let vibe: VisualVibe
    let auraColor: Color
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            vibe.paperFill(for: colorScheme)

            switch vibe {
            case .swiss:
                EmptyView()
            case .aurora:
                ZStack {
                    RadialGradient(
                        colors: [
                            Color(red: 0.45, green: 0.32, blue: 0.96).opacity(colorScheme == .dark ? 0.34 : 0.20),
                            auraColor.opacity(colorScheme == .dark ? 0.16 : 0.10),
                            Color.clear
                        ],
                        center: .topTrailing,
                        startRadius: 10,
                        endRadius: 560
                    )
                    RadialGradient(
                        colors: [
                            Color(red: 0.18, green: 0.72, blue: 0.95).opacity(colorScheme == .dark ? 0.22 : 0.13),
                            Color.clear
                        ],
                        center: .bottomLeading,
                        startRadius: 10,
                        endRadius: 480
                    )
                }
                .animation(.easeInOut(duration: 0.45), value: auraColor)
            case .warmPaper:
                LinearGradient(
                    colors: [
                        Color(red: 0.85, green: 0.62, blue: 0.32).opacity(colorScheme == .dark ? 0.14 : 0.13),
                        Color.clear,
                        Color(red: 0.76, green: 0.50, blue: 0.26).opacity(colorScheme == .dark ? 0.08 : 0.06)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            case .cyberMono:
                LinearGradient(
                    colors: [
                        Color(red: 0.05, green: 0.82, blue: 0.76).opacity(colorScheme == .dark ? 0.24 : 0.14),
                        Color.clear,
                        Color(red: 0.08, green: 0.55, blue: 0.92).opacity(colorScheme == .dark ? 0.18 : 0.09)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .animation(.easeInOut(duration: 0.4), value: auraColor)
            case .inkBamboo:
                RadialGradient(
                    colors: [
                        Color(red: 0.18, green: 0.62, blue: 0.48).opacity(colorScheme == .dark ? 0.20 : 0.12),
                        Color.clear
                    ],
                    center: .topTrailing,
                    startRadius: 15,
                    endRadius: 520
                )
            case .sakuraCream:
                RadialGradient(
                    colors: [
                        Color(red: 0.94, green: 0.56, blue: 0.68).opacity(colorScheme == .dark ? 0.20 : 0.15),
                        Color(red: 0.98, green: 0.76, blue: 0.82).opacity(colorScheme == .dark ? 0.08 : 0.07),
                        Color.clear
                    ],
                    center: .topTrailing,
                    startRadius: 12,
                    endRadius: 540
                )
            case .amberSunset:
                LinearGradient(
                    colors: [
                        Color(red: 0.98, green: 0.54, blue: 0.24).opacity(colorScheme == .dark ? 0.22 : 0.14),
                        Color.clear,
                        Color(red: 0.96, green: 0.74, blue: 0.30).opacity(colorScheme == .dark ? 0.12 : 0.09)
                    ],
                    startPoint: .topTrailing,
                    endPoint: .bottomLeading
                )
            case .oceanMidnight:
                RadialGradient(
                    colors: [
                        Color(red: 0.16, green: 0.48, blue: 0.88).opacity(colorScheme == .dark ? 0.26 : 0.15),
                        Color.clear
                    ],
                    center: .topLeading,
                    startRadius: 12,
                    endRadius: 560
                )
            }
        }
        .ignoresSafeArea()
    }
}

extension VisualVibe {
    func chromeFill(for scheme: ColorScheme) -> Color {
        switch self {
        case .swiss:
            return scheme == .dark
                ? Color(red: 0.11, green: 0.115, blue: 0.125)
                : Color(red: 0.955, green: 0.96, blue: 0.97)
        case .aurora:
            return scheme == .dark
                ? Color(red: 0.085, green: 0.09, blue: 0.185)
                : Color(red: 0.915, green: 0.905, blue: 0.985)
        case .warmPaper:
            return scheme == .dark
                ? Color(red: 0.155, green: 0.13, blue: 0.105)
                : Color(red: 0.905, green: 0.87, blue: 0.79)
        case .cyberMono:
            return scheme == .dark
                ? Color(red: 0.045, green: 0.075, blue: 0.105)
                : Color(red: 0.875, green: 0.92, blue: 0.945)
        case .inkBamboo:
            return scheme == .dark
                ? Color(red: 0.085, green: 0.13, blue: 0.112)
                : Color(red: 0.875, green: 0.925, blue: 0.898)
        case .sakuraCream:
            return scheme == .dark
                ? Color(red: 0.16, green: 0.11, blue: 0.135)
                : Color(red: 0.975, green: 0.918, blue: 0.935)
        case .amberSunset:
            return scheme == .dark
                ? Color(red: 0.165, green: 0.12, blue: 0.095)
                : Color(red: 0.975, green: 0.915, blue: 0.855)
        case .oceanMidnight:
            return scheme == .dark
                ? Color(red: 0.06, green: 0.095, blue: 0.16)
                : Color(red: 0.88, green: 0.922, blue: 0.972)
        }
    }

    func sidebarFill(for scheme: ColorScheme) -> Color {
        switch self {
        case .swiss:
            return scheme == .dark
                ? Color(red: 0.095, green: 0.10, blue: 0.11)
                : Color(red: 0.925, green: 0.933, blue: 0.948)
        case .aurora:
            return scheme == .dark
                ? Color(red: 0.07, green: 0.075, blue: 0.165)
                : Color(red: 0.895, green: 0.88, blue: 0.98)
        case .warmPaper:
            return scheme == .dark
                ? Color(red: 0.135, green: 0.112, blue: 0.09)
                : Color(red: 0.885, green: 0.842, blue: 0.752)
        case .cyberMono:
            return scheme == .dark
                ? Color(red: 0.035, green: 0.06, blue: 0.088)
                : Color(red: 0.845, green: 0.90, blue: 0.93)
        case .inkBamboo:
            return scheme == .dark
                ? Color(red: 0.07, green: 0.112, blue: 0.095)
                : Color(red: 0.845, green: 0.905, blue: 0.872)
        case .sakuraCream:
            return scheme == .dark
                ? Color(red: 0.14, green: 0.095, blue: 0.118)
                : Color(red: 0.96, green: 0.892, blue: 0.915)
        case .amberSunset:
            return scheme == .dark
                ? Color(red: 0.145, green: 0.102, blue: 0.08)
                : Color(red: 0.962, green: 0.888, blue: 0.812)
        case .oceanMidnight:
            return scheme == .dark
                ? Color(red: 0.048, green: 0.08, blue: 0.14)
                : Color(red: 0.85, green: 0.902, blue: 0.962)
        }
    }

    func listFill(for scheme: ColorScheme) -> Color {
        switch self {
        case .swiss:
            return scheme == .dark
                ? Color(red: 0.125, green: 0.13, blue: 0.145)
                : Color(red: 0.975, green: 0.98, blue: 0.985)
        case .aurora:
            return scheme == .dark
                ? Color(red: 0.10, green: 0.108, blue: 0.215)
                : Color(red: 0.948, green: 0.942, blue: 0.995)
        case .warmPaper:
            return scheme == .dark
                ? Color(red: 0.165, green: 0.14, blue: 0.112)
                : Color(red: 0.948, green: 0.916, blue: 0.848)
        case .cyberMono:
            return scheme == .dark
                ? Color(red: 0.055, green: 0.09, blue: 0.125)
                : Color(red: 0.918, green: 0.948, blue: 0.965)
        case .inkBamboo:
            return scheme == .dark
                ? Color(red: 0.098, green: 0.145, blue: 0.125)
                : Color(red: 0.922, green: 0.955, blue: 0.935)
        case .sakuraCream:
            return scheme == .dark
                ? Color(red: 0.178, green: 0.122, blue: 0.15)
                : Color(red: 0.988, green: 0.952, blue: 0.964)
        case .amberSunset:
            return scheme == .dark
                ? Color(red: 0.18, green: 0.132, blue: 0.104)
                : Color(red: 0.988, green: 0.95, blue: 0.908)
        case .oceanMidnight:
            return scheme == .dark
                ? Color(red: 0.072, green: 0.112, blue: 0.185)
                : Color(red: 0.925, green: 0.952, blue: 0.985)
        }
    }

    func paperFill(for scheme: ColorScheme) -> Color {
        switch self {
        case .swiss:
            return scheme == .dark
                ? Color(red: 0.145, green: 0.15, blue: 0.165)
                : Color.white
        case .aurora:
            return scheme == .dark
                ? Color(red: 0.082, green: 0.09, blue: 0.18)
                : Color(red: 0.978, green: 0.974, blue: 1.0)
        case .warmPaper:
            return scheme == .dark
                ? Color(red: 0.145, green: 0.122, blue: 0.098)
                : Color(red: 0.985, green: 0.962, blue: 0.908)
        case .cyberMono:
            return scheme == .dark
                ? Color(red: 0.042, green: 0.07, blue: 0.10)
                : Color(red: 0.958, green: 0.978, blue: 0.988)
        case .inkBamboo:
            return scheme == .dark
                ? Color(red: 0.082, green: 0.125, blue: 0.108)
                : Color(red: 0.962, green: 0.982, blue: 0.968)
        case .sakuraCream:
            return scheme == .dark
                ? Color(red: 0.155, green: 0.108, blue: 0.132)
                : Color(red: 0.998, green: 0.982, blue: 0.988)
        case .amberSunset:
            return scheme == .dark
                ? Color(red: 0.158, green: 0.115, blue: 0.09)
                : Color(red: 0.998, green: 0.978, blue: 0.952)
        case .oceanMidnight:
            return scheme == .dark
                ? Color(red: 0.055, green: 0.09, blue: 0.155)
                : Color(red: 0.965, green: 0.98, blue: 0.998)
        }
    }

    func accentTint(for scheme: ColorScheme) -> Color {
        switch self {
        case .swiss:
            return scheme == .dark
                ? Color(red: 0.38, green: 0.65, blue: 0.98)
                : Color(red: 0.15, green: 0.39, blue: 0.92)
        case .aurora:
            return scheme == .dark
                ? Color(red: 0.62, green: 0.49, blue: 1.0)
                : Color(red: 0.43, green: 0.30, blue: 0.92)
        case .warmPaper:
            return scheme == .dark
                ? Color(red: 0.89, green: 0.59, blue: 0.32)
                : Color(red: 0.72, green: 0.35, blue: 0.16)
        case .cyberMono:
            return scheme == .dark
                ? Color(red: 0.08, green: 0.90, blue: 0.72)
                : Color(red: 0.03, green: 0.57, blue: 0.70)
        case .inkBamboo:
            return scheme == .dark
                ? Color(red: 0.34, green: 0.82, blue: 0.62)
                : Color(red: 0.14, green: 0.53, blue: 0.38)
        case .sakuraCream:
            return scheme == .dark
                ? Color(red: 0.96, green: 0.54, blue: 0.69)
                : Color(red: 0.82, green: 0.32, blue: 0.49)
        case .amberSunset:
            return scheme == .dark
                ? Color(red: 0.98, green: 0.60, blue: 0.28)
                : Color(red: 0.86, green: 0.40, blue: 0.12)
        case .oceanMidnight:
            return scheme == .dark
                ? Color(red: 0.36, green: 0.72, blue: 1.0)
                : Color(red: 0.12, green: 0.42, blue: 0.78)
        }
    }

    var cardCornerRadius: CGFloat {
        switch self {
        case .swiss: return 6
        case .aurora: return 13
        case .warmPaper: return 8
        case .cyberMono: return 4
        case .inkBamboo: return 9
        case .sakuraCream: return 14
        case .amberSunset: return 11
        case .oceanMidnight: return 9
        }
    }

    var headlineFontDesign: Font.Design {
        switch self {
        case .warmPaper, .inkBamboo: return .serif
        case .cyberMono: return .monospaced
        case .aurora, .sakuraCream, .amberSunset: return .rounded
        case .swiss, .oceanMidnight: return .default
        }
    }

    var listFontDesign: Font.Design {
        switch self {
        case .warmPaper, .inkBamboo: return .serif
        case .cyberMono: return .monospaced
        case .aurora, .sakuraCream, .amberSunset: return .rounded
        case .swiss, .oceanMidnight: return .default
        }
    }
}

// MARK: - Playful Inbox Zero Celebration View

struct InboxZeroCelebrationView: View {
    let auraColor: Color
    let onShowAll: () -> Void

    @State private var floatOffset: CGFloat = 0

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(auraColor.opacity(0.11))
                    .frame(width: 72, height: 72)

                Circle()
                    .strokeBorder(auraColor.opacity(0.28), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                    .frame(width: 86, height: 86)

                Image(systemName: "sparkles")
                    .font(.system(size: 28, weight: .medium))
                    .foregroundStyle(auraColor)
            }
            .offset(y: floatOffset)
            .onAppear {
                withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) {
                    floatOffset = -5
                }
            }

            VStack(spacing: 4) {
                Text(L("Inbox Zero · 全部未读已清空"))
                    .font(.system(size: 14.5, weight: .bold, design: .rounded))
                Text(L("所有邮箱的未读消息都已处理完毕，享受此刻的专注与宁静。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }

            Button(L("查看全部邮件"), action: onShowAll)
                .buttonStyle(.bordered)
                .controlSize(.small)
                .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Interactive Keyboard Shortcut Guide Overlay (?)

struct ShortcutGuideOverlay: View {
    let onClose: () -> Void

    private var singleKeyShortcuts: [(keys: String, title: String)] {
        [
            ("J / K", L("下一封 / 上一封邮件", en: "Next / Previous Message", ja: "次 / 前のメッセージ")),
            ("E", L("归档当前邮件", en: "Archive Message", ja: "メッセージをアーカイブ")),
            ("S", L("切换星标", en: "Toggle Star", ja: "スターを切り替え")),
            ("U", L("切换已读 / 未读", en: "Toggle Read / Unread", ja: "既読 / 未読を切り替え")),
            ("R / A", L("回复 / 全部回复", en: "Reply / Reply All", ja: "返信 / 全員に返信")),
            ("F", L("转发当前邮件", en: "Forward Message", ja: "メッセージを転送")),
            ("C", L("撰写新邮件", en: "Compose New Message", ja: "新規メールを作成")),
            ("/", L("聚焦搜索框", en: "Focus Search Box", ja: "検索ボックスにフォーカス")),
            ("?", L("打开快捷键速查指南", en: "Open Shortcut Guide", ja: "ショートカット一覧を表示")),
            ("↩ / ⌫", L("独立窗口打开 / 删除所选", en: "Open Window / Delete Selected", ja: "別ウィンドウ / 選択を削除"))
        ]
    }

    private var modifierShortcuts: [(keys: String, title: String)] {
        [
            ("⇧ 点击 / ↑↓", L("连续区间多选邮件", en: "Range Multi-Select", ja: "範囲複数選択")),
            ("⌘ 点击 / ⌘ A", L("点选多封 / 全选当前列表", en: "Toggle Multi-Select / Select All", ja: "個別選択 / 全選択")),
            ("⌘ 1 ~ 6", L("收件箱 / 未读 / 星标 / 已发送 / 草稿 / 待办", en: "Inbox / Unread / Starred / Sent / Drafts / Todo", ja: "受信 / 未読 / スター / 送信済 / 下書 / ToDo")),
            ("⌘ K", L("唤出快捷命令与邮件跳转", en: "Command Palette", ja: "コマンドパレット")),
            ("⌘ N", L("打开独立多账号写信窗口", en: "Compose New Window", ja: "新規作成ウィンドウ")),
            ("⌘ R", L("同步全部已接入邮箱", en: "Sync All Accounts", ja: "すべてのアカウントを同期")),
            ("⌘ F", L("搜索邮件列表", en: "Search Mail List", ja: "メールを検索")),
            ("⌘ ⌥ F", L("在当前邮件正文中查找", en: "Find in Message Body", ja: "メール本文を検索")),
            ("⌘ \\", L("进入 / 退出沉浸专注阅读", en: "Toggle Focus Reading Mode", ja: "集中閲覧モード切替")),
            ("⌘ ⇧ E", L("聚焦底部行内快速回复", en: "Focus Quick Reply", ja: "クイック返信にフォーカス")),
            ("⌘ ↩", L("发送邮件（支持撤销发送）", en: "Send (with Undo Send)", ja: "送信（取り消し対応）")),
            ("⌘ Z", L("撤销删除或归档", en: "Undo Delete / Archive", ja: "削除・アーカイブを取り消す")),
            ("⌘ O", L("打开本地 .eml 邮件预览", en: "Open Local .eml File", ja: "ローカル .eml を開く")),
            ("⌘ ⌃ L", L("立即隐私锁定 UniMail", en: "Privacy Lock Now", ja: "今すぐプライバシーロック")),
            ("⌘ + / - / 0", L("放大 / 缩小 / 重置字号", en: "Zoom In / Out / Reset Font", ja: "文字サイズ 拡大/縮小/戻す")),
            ("⌘ ⇧ O", L("在独立窗口打开当前邮件", en: "Open in Standalone Window", ja: "別ウィンドウで開く"))
        ]
    }

    var body: some View {
        let _ = L10n.shared.resolved
        ZStack {
            Color.black.opacity(0.28)
                .ignoresSafeArea()
                .onTapGesture(perform: onClose)

            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Label(L("UniMail 键盘流快捷键"), systemImage: "keyboard")
                        .font(.system(size: 15, weight: .bold))
                    Spacer()
                    Button(action: onClose) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 16))
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                }

                Divider()

                VStack(alignment: .leading, spacing: 8) {
                    Text(L("单键快捷操作（非输入状态）"))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.secondary)

                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 7) {
                        ForEach(singleKeyShortcuts, id: \.keys) { item in
                            shortcutRow(item.title, keys: item.keys, accent: true)
                        }
                    }
                }

                Divider()

                VStack(alignment: .leading, spacing: 8) {
                    Text(L("全局与组合键"))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.secondary)

                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 7) {
                        ForEach(modifierShortcuts, id: \.keys) { item in
                            shortcutRow(item.title, keys: item.keys, accent: false)
                        }
                    }
                }
            }
            .padding(20)
            .frame(width: 600)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .strokeBorder(UniTheme.strongHairline, lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.24), radius: 28, y: 12)
        }
        .onExitCommand(perform: onClose)
    }

    private func shortcutRow(_ title: String, keys: String, accent: Bool) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 12))
                .foregroundStyle(.primary.opacity(0.88))
                .lineLimit(1)
            Spacer(minLength: 4)
            Text(keys)
                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(accent ? Color.accentColor : .secondary)
                .padding(.horizontal, 6.5)
                .padding(.vertical, 2.5)
                .background(
                    accent ? Color.accentColor.opacity(0.11) : UniTheme.subtleFill,
                    in: RoundedRectangle(cornerRadius: 5)
                )
        }
    }
}
