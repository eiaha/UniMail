import SwiftUI
import WebKit
import AppKit
import UniMailCore

extension AccountColor {
    var swiftUIColor: Color {
        switch self {
        case .blue: return Color(red: 0.06, green: 0.52, blue: 0.99)
        case .green: return Color(red: 0.16, green: 0.78, blue: 0.42)
        case .orange: return Color(red: 0.98, green: 0.58, blue: 0.10)
        case .purple: return Color(red: 0.68, green: 0.34, blue: 0.94)
        case .red: return Color(red: 0.96, green: 0.28, blue: 0.26)
        case .teal: return Color(red: 0.14, green: 0.70, blue: 0.82)
        case .pink: return Color(red: 0.96, green: 0.24, blue: 0.44)
        case .indigo: return Color(red: 0.37, green: 0.36, blue: 0.90)
        }
    }
}

extension MailLabelColor {
    var swiftUIColor: Color {
        switch self {
        case .red: return Color(red: 0.92, green: 0.32, blue: 0.30)
        case .orange: return Color(red: 0.95, green: 0.58, blue: 0.16)
        case .green: return Color(red: 0.22, green: 0.72, blue: 0.45)
        case .blue: return Color(red: 0.22, green: 0.55, blue: 0.94)
        case .purple: return Color(red: 0.64, green: 0.38, blue: 0.88)
        }
    }
}

enum SnoozePreset: String, CaseIterable, Identifiable {
    case oneHour = "1 小时后"
    case tonight = "今晚 20:00"
    case tomorrowMorning = "明早 09:00"
    case nextWeek = "下周一 09:00"

    var id: String { rawValue }

    func targetDate(from now: Date = Date()) -> Date {
        let cal = Calendar.current
        switch self {
        case .oneHour:
            return now.addingTimeInterval(3600)
        case .tonight:
            var comps = cal.dateComponents([.year, .month, .day], from: now)
            comps.hour = 20
            comps.minute = 0
            if let d = cal.date(from: comps), d > now.addingTimeInterval(600) {
                return d
            }
            return cal.date(byAdding: .day, value: 1, to: cal.date(from: comps) ?? now) ?? now.addingTimeInterval(3600 * 12)
        case .tomorrowMorning:
            let tomorrow = cal.date(byAdding: .day, value: 1, to: now) ?? now.addingTimeInterval(86400)
            var comps = cal.dateComponents([.year, .month, .day], from: tomorrow)
            comps.hour = 9
            comps.minute = 0
            return cal.date(from: comps) ?? tomorrow
        case .nextWeek:
            let nextMon = cal.nextDate(
                after: now,
                matching: DateComponents(hour: 9, minute: 0, weekday: 2),
                matchingPolicy: .nextTime
            )
            return nextMon ?? now.addingTimeInterval(86400 * 3)
        }
    }
}

@MainActor
func importCalendarInviteToMacOS(_ invite: CalendarInviteInfo) -> Bool {
    let safeName = invite.summary
        .replacingOccurrences(of: "/", with: "-")
        .replacingOccurrences(of: ":", with: "-")
        .trimmingCharacters(in: .whitespacesAndNewlines)
    let filename = (safeName.isEmpty ? "UniMail-Invite" : String(safeName.prefix(48))) + ".ics"
    let tempURL = FileManager.default.temporaryDirectory
        .appendingPathComponent("UniMailInvites", isDirectory: true)
    try? FileManager.default.createDirectory(at: tempURL, withIntermediateDirectories: true)
    let fileURL = tempURL.appendingPathComponent("\(UUID().uuidString.prefix(8))-\(filename)")
    do {
        try invite.rawICSData.write(to: fileURL, options: .atomic)
        return NSWorkspace.shared.open(fileURL)
    } catch {
        return false
    }
}

/// Highlights matched search keywords inside a SwiftUI `Text` with a warm amber background tint.
/// Strips smart search operators (`from:`, `subject:`, `is:unread`, `has:attachment`) cleanly.
func highlightedSearchText(_ text: String, query: String, highlightColor: Color = .orange) -> AttributedString {
    var attr = AttributedString(text)
    let rawTokens = query
        .trimmingCharacters(in: .whitespacesAndNewlines)
        .split(whereSeparator: { $0.isWhitespace })
        .map(String.init)
    guard !rawTokens.isEmpty else { return attr }

    var keywords: [String] = []
    for token in rawTokens {
        let lower = token.lowercased()
        if lower == "is:unread" || lower == "is:starred" || lower == "has:attachment" || lower == "has:attachments" {
            continue
        }
        if lower.hasPrefix("from:") && token.count > 5 {
            keywords.append(String(token.dropFirst(5)))
        } else if lower.hasPrefix("subject:") && token.count > 8 {
            keywords.append(String(token.dropFirst(8)))
        } else {
            keywords.append(token)
        }
    }
    guard !keywords.isEmpty else { return attr }

    for kw in keywords where !kw.isEmpty {
        var searchStart = attr.startIndex
        while searchStart < attr.endIndex,
              let range = attr[searchStart..<attr.endIndex].range(of: kw, options: [.caseInsensitive, .diacriticInsensitive]) {
            attr[range].backgroundColor = highlightColor.opacity(0.26)
            attr[range].foregroundColor = .primary
            searchStart = range.upperBound
        }
    }
    return attr
}

@MainActor
enum MailDateFormatter {
    private static let timeFmt: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm"
        return f
    }()

    private static let monthDayZH: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日"
        return f
    }()

    private static let monthDayEN: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US")
        f.dateFormat = "MMM d"
        return f
    }()

    private static let monthDayJA: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ja_JP")
        f.dateFormat = "M月d日"
        return f
    }()

    private static let fullDateFmt: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy/M/d"
        return f
    }()

    private static let fullDateTimeZH: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy年M月d日 HH:mm"
        return f
    }()

    private static let fullDateTimeEN: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US")
        f.dateFormat = "MMM d, yyyy HH:mm"
        return f
    }()

    private static let fullDateTimeJA: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ja_JP")
        f.dateFormat = "yyyy年M月d日 HH:mm"
        return f
    }()

    static func shortRelative(_ date: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) {
            return timeFmt.string(from: date)
        } else if cal.isDateInYesterday(date) {
            let t = timeFmt.string(from: date)
            return L("昨天 \(t)", en: "Yesterday \(t)", ja: "昨日 \(t)")
        } else if cal.component(.year, from: date) == cal.component(.year, from: Date()) {
            switch L10n.shared.resolved {
            case .zhHans: return monthDayZH.string(from: date)
            case .en: return monthDayEN.string(from: date)
            case .ja: return monthDayJA.string(from: date)
            }
        } else {
            return fullDateFmt.string(from: date)
        }
    }

    static func fullDateTime(_ date: Date) -> String {
        switch L10n.shared.resolved {
        case .zhHans: return fullDateTimeZH.string(from: date)
        case .en: return fullDateTimeEN.string(from: date)
        case .ja: return fullDateTimeJA.string(from: date)
        }
    }

    static func relativeSyncTime(_ date: Date?) -> String {
        guard let date else { return L("尚未同步", en: "Not synced", ja: "未同期") }
        let diff = Date().timeIntervalSince(date)
        if diff < 60 { return L("刚刚同步", en: "Synced just now", ja: "たった今同期") }
        if diff < 3600 {
            let mins = Int(diff / 60)
            return L("\(mins) 分钟前同步", en: "Synced \(mins)m ago", ja: "\(mins)分前に同期")
        }
        let t = timeFmt.string(from: date)
        return L("\(t) 同步", en: "Synced \(t)", ja: "\(t) に同期")
    }
}

/// Thread-safe in-memory thumbnail cache so attachment images are decoded once instead of on every SwiftUI frame.
@MainActor
enum AttachmentImageCache {
    private static let cache: NSCache<NSString, NSImage> = {
        let c = NSCache<NSString, NSImage>()
        c.countLimit = 80
        c.totalCostLimit = 64 * 1024 * 1024
        return c
    }()

    static func image(for attachment: MailAttachment) -> NSImage? {
        let key = attachment.id as NSString
        if let cached = cache.object(forKey: key) {
            return cached
        }
        guard let data = attachment.data, let img = NSImage(data: data) else {
            return nil
        }
        cache.setObject(img, forKey: key, cost: data.count)
        return img
    }
}

/// Safe native macOS WKWebView renderer for HTML emails.
/// Disables JavaScript for safety, properly resolves protocol-relative URLs & cid: data URIs,
/// supports full remote/inline images, and uses an O(1) render-key guard to avoid redundant work.
struct HTMLMailWebView: NSViewRepresentable {
    var messageKey: String = ""
    let htmlContent: String
    let allowRemoteImages: Bool
    var fontScale: Double = 1.0
    var forceLightPaper: Bool? = nil
    var colorScheme: ColorScheme = .light
    var collapseQuotedHistory: Bool = false
    var findQuery: String = ""
    var findTrigger: Int = 0
    var findBackwards: Bool = false

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.setValue(false, forKey: "drawsBackground")
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        let isDarkApp = (colorScheme == .dark)
        // Native WKWebView in-page Find (works even with JavaScript disabled!)
        if context.coordinator.lastFindTrigger != findTrigger {
            context.coordinator.lastFindTrigger = findTrigger
            let trimmedFind = findQuery.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedFind.isEmpty {
                let cfg = WKFindConfiguration()
                cfg.backwards = findBackwards
                cfg.caseSensitive = false
                cfg.wraps = true
                webView.find(trimmedFind, configuration: cfg) { _ in }
            }
        }
        // O(1) early exit before touching the HTML string when inputs have not changed
        let effectiveKey: String
        if !messageKey.isEmpty {
            effectiveKey = "\(messageKey)|\(htmlContent.utf8.count)|\(allowRemoteImages)|\(Int((fontScale * 100).rounded()))|\(forceLightPaper.map(String.init) ?? "auto")|\(isDarkApp)|\(collapseQuotedHistory)"
            if context.coordinator.lastRenderKey == effectiveKey {
                return
            }
            context.coordinator.lastRenderKey = effectiveKey
        } else {
            effectiveKey = ""
        }
        // Fix protocol-relative image/style URLs (e.g. src="//cdn.example.com/a.png")
        let normalizedHTML = htmlContent
            .replacingOccurrences(of: "src=\"//", with: "src=\"https://", options: .caseInsensitive)
            .replacingOccurrences(of: "src='//", with: "src='https://", options: .caseInsensitive)
            .replacingOccurrences(of: "href=\"//", with: "href=\"https://", options: .caseInsensitive)
            .replacingOccurrences(of: "url(//", with: "url(https://", options: .caseInsensitive)

        // Check if the HTML appears to be a rich marketing/table newsletter with explicit styling
        let autoRichNewsletter = normalizedHTML.localizedCaseInsensitiveContains("<table")
            && (normalizedHTML.localizedCaseInsensitiveContains("bgcolor")
                || normalizedHTML.localizedCaseInsensitiveContains("background-color")
                || normalizedHTML.localizedCaseInsensitiveContains("<style"))
        let useLightPaper = forceLightPaper ?? autoRichNewsletter
        webView.appearance = NSAppearance(named: (!useLightPaper && isDarkApp) ? .darkAqua : .aqua)
        let baseFontPx = String(format: "%.1f", 14.5 * max(0.85, min(1.35, fontScale)))

        let cspMeta: String
        if allowRemoteImages {
            // Allow images, stylesheets, fonts, and media while strictly blocking all scripts & frames
            cspMeta = #"<meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src * data: blob: cid:; style-src * 'unsafe-inline'; font-src * data:; media-src * data:;">"#
        } else {
            cspMeta = #"<meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src data: blob: cid:; style-src 'unsafe-inline';">"#
        }

        // Rich newsletters often specify dark text assuming a light page; keep them readable on Dark Mode
        // by wrapping them in a clean light sheet when needed, while normal emails adapt natively
        // to the in-app colorScheme (even when macOS system appearance differs)!
        let darkModeCSS: String
        if useLightPaper {
            darkModeCSS = """
            html, body {
                background: #ffffff;
                color: #1d1d1f;
                border-radius: 10px;
                padding: 16px 18px 28px 18px;
            }
            """
        } else if isDarkApp {
            darkModeCSS = """
            html, body {
                background: transparent;
                color: #ececf1;
                padding: 8px 4px 32px 4px;
            }
            a { color: #5ac8fa; }
            blockquote:not(.unimail-quoted-body) { border-left-color: #48484a; }
            code, pre { background: rgba(255,255,255,0.07); }
            hr { border-color: rgba(255,255,255,0.12); }
            """
        } else {
            darkModeCSS = """
            html, body {
                background: transparent;
                color: #1d1d1f;
                padding: 8px 4px 32px 4px;
            }
            """
        }

        // Unwrap full HTML documents cleanly so <body bgcolor/style> and <head><style> stay intact,
        // and strip any <meta http-equiv="refresh"> or <base> tags before loading into WKWebView.
        let embeddableBody = Self.stripDangerousTags(
            from: QuotedEmailHTMLBuilder.extractEmbeddableHTML(from: normalizedHTML)
        )

        let wrapped = """
        <!DOCTYPE html>
        <html>
        <head>
        <meta charset="utf-8">
        <meta name="referrer" content="no-referrer">
        \(cspMeta)
        <meta name="color-scheme" content="\(useLightPaper ? "light" : "light dark")">
        <style>
            :root { color-scheme: \(useLightPaper ? "light" : "light dark"); }
            html, body {
                margin: 0;
                font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "PingFang SC", "Helvetica Neue", sans-serif;
                font-size: \(baseFontPx)px;
                line-height: 1.72;
                letter-spacing: 0.01em;
                word-wrap: break-word;
                overflow-wrap: break-word;
                -webkit-font-smoothing: antialiased;
            }
            \(darkModeCSS)
            p { margin: 0 0 12px 0; }
            h1, h2, h3, h4 { font-weight: 600; margin: 16px 0 8px 0; line-height: 1.35; }
            a { color: #007aff; text-decoration: none; }
            a:hover { text-decoration: underline; }
            img { max-width: 100%; height: auto; }
            ul, ol { padding-left: 20px; margin: 8px 0 14px 0; }
            li { margin-bottom: 5px; }
            code {
                font-family: ui-monospace, SFMono-Regular, Menlo, monospace;
                font-size: 12.5px;
                background: rgba(0,0,0,0.05);
                padding: 2px 5px;
                border-radius: 4px;
            }
            pre {
                font-family: ui-monospace, SFMono-Regular, Menlo, monospace;
                font-size: 12.5px;
                background: rgba(0,0,0,0.04);
                padding: 12px 14px;
                border-radius: 8px;
                overflow-x: auto;
            }
            blockquote {
                margin: 10px 0;
                padding: 2px 0 2px 12px;
                border-left: 3px solid #d1d1d6;
            }
            .unimail-quoted-body {
                background: transparent !important;
                color: inherit;
            }
            \(collapseQuotedHistory ? """
            .gmail_quote,
            .gmail_attr,
            .yahoo_quoted,
            #divRplyFwdMsg,
            #appendonsend,
            .unimail-quoted-body,
            blockquote[type="cite"],
            blockquote {
                display: none !important;
            }
            """ : "")
            table { max-width: 100%; }
        </style>
        </head>
        <body>\(embeddableBody)</body>
        </html>
        """

        if !effectiveKey.isEmpty {
            webView.loadHTMLString(wrapped, baseURL: URL(string: "https://unimail.local/"))
        } else if context.coordinator.lastRenderedHash != wrapped.hashValue {
            context.coordinator.lastRenderedHash = wrapped.hashValue
            // Use https baseURL so relative/scheme-less image URLs resolve properly!
            webView.loadHTMLString(wrapped, baseURL: URL(string: "https://unimail.local/"))
        }
    }

    private static let metaRefreshRegex = try? NSRegularExpression(
        pattern: #"<meta\b[^>]*\bhttp-equiv\s*=\s*(?:"[^"]*refresh[^"]*"|'[^']*refresh[^']*'|refresh\b)[^>]*>"#,
        options: [.caseInsensitive, .dotMatchesLineSeparators]
    )
    private static let baseTagRegex = try? NSRegularExpression(
        pattern: #"<base\b[^>]*>"#,
        options: [.caseInsensitive, .dotMatchesLineSeparators]
    )

    private static func stripDangerousTags(from html: String) -> String {
        var result = html
        if let regex = metaRefreshRegex {
            result = regex.stringByReplacingMatches(
                in: result,
                range: NSRange(result.startIndex..., in: result),
                withTemplate: ""
            )
        }
        if let regex = baseTagRegex {
            result = regex.stringByReplacingMatches(
                in: result,
                range: NSRange(result.startIndex..., in: result),
                withTemplate: ""
            )
        }
        return result
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var lastRenderKey: String = ""
        var lastRenderedHash: Int = 0
        var lastFindTrigger: Int = 0

        private static let allowedSchemes: Set<String> = ["http", "https", "mailto", "tel"]

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
        ) {
            if navigationAction.navigationType == .linkActivated, let url = navigationAction.request.url {
                if let scheme = url.scheme?.lowercased(), Self.allowedSchemes.contains(scheme) {
                    NSWorkspace.shared.open(url)
                }
                decisionHandler(.cancel)
                return
            }
            // Allow ONLY the initial loadHTMLString navigation to unimail.local or about:blank;
            // cancel all .formSubmitted, meta-refresh, and external navigations.
            if navigationAction.navigationType == .other {
                let urlString = navigationAction.request.url?.absoluteString ?? ""
                if urlString == "https://unimail.local/" || urlString == "about:blank" {
                    decisionHandler(.allow)
                    return
                }
            }
            decisionHandler(.cancel)
        }
    }
}
