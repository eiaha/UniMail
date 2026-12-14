import SwiftUI
import AppKit
import UniMailCore

// MARK: - Calm, High-Craft macOS Design Tokens

enum UniTheme {
    static let windowCanvas = Color(nsColor: .windowBackgroundColor)
    static let listSurface = Color(nsColor: .controlBackgroundColor).opacity(0.55)
    static let elevatedSurface = Color(nsColor: .controlBackgroundColor)
    static let paperSurface = Color(nsColor: .textBackgroundColor)

    static let hairline = Color.primary.opacity(0.075)
    static let strongHairline = Color.primary.opacity(0.12)
    static let subtleFill = Color.primary.opacity(0.04)
    static let hoverFill = Color.primary.opacity(0.055)
    static let selectedFill = Color.accentColor.opacity(0.115)
    static let selectedBorder = Color.accentColor.opacity(0.32)

    static let radiusSmall: CGFloat = 6
    static let radiusMedium: CGFloat = 10
    static let radiusLarge: CGFloat = 14
}

// MARK: - Refined Account Color Dot / Monogram

struct ProviderMonogram: View {
    let shortText: String
    let color: Color
    var size: CGFloat = 22

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(color.opacity(0.14))
                .frame(width: size, height: size)
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                        .strokeBorder(color.opacity(0.32), lineWidth: 1)
                )

            Text(String(shortText.prefix(2)))
                .font(.system(size: size * 0.38, weight: .bold, design: .rounded))
                .foregroundStyle(color)
                .minimumScaleFactor(0.65)
        }
    }
}

/// Branded solid icon reserved for Hero headers / Account Setup sheet / Settings cards
struct ProviderBadgeIcon: View {
    let shortText: String
    let color: Color
    var size: CGFloat = 28

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [color.opacity(0.95), color.opacity(0.76)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: size, height: size)
                .shadow(color: color.opacity(0.20), radius: 3, y: 1)

            Text(String(shortText.prefix(2)))
                .font(.system(size: size * 0.38, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .minimumScaleFactor(0.65)
        }
    }
}

// MARK: - Calm Neutral Sender Avatar (Zero Color Clash with Account Indicator)

struct SenderAvatarView: View {
    let address: EmailAddress
    let accountColor: Color
    var size: CGFloat = 32
    var showAccountDot: Bool = false
    var emphasize: Bool = false

    var body: some View {
        ZStack {
            Circle()
                .fill(emphasize ? accountColor.opacity(0.14) : Color.primary.opacity(0.065))
                .frame(width: size, height: size)
                .overlay(
                    Circle()
                        .strokeBorder(
                            emphasize ? accountColor.opacity(0.28) : Color.primary.opacity(0.09),
                            lineWidth: 1
                        )
                )

            Text(address.initials)
                .font(.system(size: size * 0.40, weight: .semibold, design: .rounded))
                .foregroundStyle(emphasize ? accountColor : Color.primary.opacity(0.75))
        }
    }
}

// MARK: - Subtle Hover Icon Button

struct SubtleIconButton: View {
    let systemName: String
    var tint: Color = .secondary
    var activeTint: Color? = nil
    var isActive: Bool = false
    var size: CGFloat = 26
    var helpText: String = ""
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size * 0.47, weight: .medium))
                .foregroundStyle(isActive ? (activeTint ?? .accentColor) : (isHovered ? .primary : tint))
                .frame(width: size, height: size)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isHovered ? UniTheme.hoverFill : Color.clear)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(helpText.isEmpty ? systemName : helpText)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHovered = hovering
            }
        }
        .help(helpText)
    }
}

// MARK: - Compact Labeled Action Pill (Reader Toolbar)

struct ReaderActionPill: View {
    let title: String
    let systemName: String
    var isProminent: Bool = false
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: systemName)
                    .font(.system(size: 11.5, weight: .medium))
                Text(title)
                    .font(.system(size: 12, weight: .medium))
            }
            .foregroundStyle(isProminent ? .white : (isHovered ? .primary : .primary.opacity(0.82)))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(
                        isProminent
                            ? Color.accentColor
                            : (isHovered ? UniTheme.hoverFill : UniTheme.subtleFill)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(isProminent ? Color.clear : UniTheme.hairline, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHovered = hovering
            }
        }
    }
}

// MARK: - File Type Icon Helper for Attachments

enum AttachmentIconStyle {
    static func iconAndColor(for filename: String, mimeType: String) -> (symbol: String, color: Color) {
        let ext = (filename as NSString).pathExtension.lowercased()
        if mimeType.hasPrefix("image/") || ["png", "jpg", "jpeg", "gif", "webp", "heic"].contains(ext) {
            return ("photo.fill", .purple)
        }
        if ext == "pdf" || mimeType == "application/pdf" {
            return ("doc.richtext.fill", .red)
        }
        if ["zip", "rar", "7z", "tar", "gz"].contains(ext) {
            return ("doc.zipper", .orange)
        }
        if ["xls", "xlsx", "csv"].contains(ext) {
            return ("tablecells.fill", .green)
        }
        if ["ppt", "pptx", "key"].contains(ext) {
            return ("chart.bar.doc.horizontal.fill", .orange)
        }
        if ["doc", "docx", "pages", "md", "txt"].contains(ext) {
            return ("doc.text.fill", .blue)
        }
        return ("paperclip.circle.fill", .secondary)
    }
}

// MARK: - Date Grouping Helper for Message List

enum MailDateGroup: String, CaseIterable, Identifiable {
    case today = "今天"
    case yesterday = "昨天"
    case thisWeek = "本周"
    case earlier = "更早"

    var id: String { rawValue }

    static func classify(_ date: Date) -> MailDateGroup {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return .today }
        if cal.isDateInYesterday(date) { return .yesterday }
        if let weekAgo = cal.date(byAdding: .day, value: -7, to: Date()), date >= weekAgo {
            return .thisWeek
        }
        return .earlier
    }
}

// MARK: - Card Container Modifier

struct SurfaceCardModifier: ViewModifier {
    var cornerRadius: CGFloat = UniTheme.radiusMedium
    var padding: CGFloat = 14

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(UniTheme.elevatedSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(UniTheme.hairline, lineWidth: 1)
            )
    }
}

extension View {
    func surfaceCard(cornerRadius: CGFloat = UniTheme.radiusMedium, padding: CGFloat = 14) -> some View {
        modifier(SurfaceCardModifier(cornerRadius: cornerRadius, padding: padding))
    }
}

// MARK: - Modern macOS Modal & Settings Form Primitives

struct ModernInputField: View {
    let icon: String
    let placeholder: String
    @Binding var text: String
    var isSecure: Bool = false
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: icon)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(isFocused ? Color.accentColor : Color.secondary.opacity(0.75))
                .frame(width: 16)

            Group {
                if isSecure {
                    SecureField(placeholder, text: $text)
                } else {
                    TextField(placeholder, text: $text)
                }
            }
            .textFieldStyle(.plain)
            .font(.system(size: 13))
            .focused($isFocused)

            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.quaternary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 36)
        .background(UniTheme.paperSurface, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(isFocused ? Color.accentColor.opacity(0.65) : UniTheme.strongHairline, lineWidth: isFocused ? 1.5 : 1)
        )
        .animation(.easeOut(duration: 0.14), value: isFocused)
    }
}

struct SettingsGroupContainer<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 0) {
            content
        }
        .background(UniTheme.elevatedSurface.opacity(0.85), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(UniTheme.hairline, lineWidth: 1)
        )
    }
}

struct CleanAccordionCard<Content: View>: View {
    let title: String
    let subtitle: String?
    let icon: String
    var iconTint: Color = .secondary
    @Binding var isExpanded: Bool
    let content: Content

    init(
        title: String,
        subtitle: String? = nil,
        icon: String,
        iconTint: Color = .secondary,
        isExpanded: Binding<Bool>,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.icon = icon
        self.iconTint = iconTint
        self._isExpanded = isExpanded
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(spacing: 9) {
                    Image(systemName: icon)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(iconTint)
                        .frame(width: 18)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(title)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(.primary)
                        if let subtitle, !subtitle.isEmpty {
                            Text(subtitle)
                                .font(.system(size: 11))
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                        }
                    }

                    Spacer()

                    Image(systemName: "chevron.right")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isExpanded {
                Divider()
                    .padding(.horizontal, 14)

                content
                    .padding(14)
                    .transition(.opacity)
            }
        }
        .background(UniTheme.elevatedSurface.opacity(0.75), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(UniTheme.hairline, lineWidth: 1)
        )
    }
}

extension URL {
    /// Formats `/Users/<name>/...` cleanly as `~/...` for display in UI.
    var abbreviatedHomePath: String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if path.hasPrefix(home) {
            return "~" + path.dropFirst(home.count)
        }
        return path
    }
}
