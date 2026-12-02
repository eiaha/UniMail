import Foundation

// MARK: - RFC 6068 mailto: URL Parser

public struct ParsedMailtoURL: Equatable, Sendable {
    public var to: String
    public var cc: String
    public var subject: String
    public var body: String

    public init(to: String = "", cc: String = "", subject: String = "", body: String = "") {
        self.to = to
        self.cc = cc
        self.subject = subject
        self.body = body
    }
}

public enum MailtoURLParser {
    /// Parses a standard `mailto:` URL (RFC 6068) into prefill fields for the compose window.
    public static func parse(_ url: URL) -> ParsedMailtoURL? {
        guard url.scheme?.lowercased() == "mailto" else { return nil }
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return nil
        }

        var toList: [String] = []
        let pathTarget = components.path.trimmingCharacters(in: .whitespacesAndNewlines)
        if !pathTarget.isEmpty {
            toList.append(contentsOf: pathTarget.split(separator: ",").map {
                String($0).trimmingCharacters(in: .whitespacesAndNewlines)
            }.filter { !$0.isEmpty })
        }

        var ccList: [String] = []
        var subject = ""
        var body = ""

        for item in components.queryItems ?? [] {
            let key = item.name.lowercased()
            let val = item.value ?? ""
            switch key {
            case "to":
                let extras = val.split(separator: ",").map {
                    String($0).trimmingCharacters(in: .whitespacesAndNewlines)
                }.filter { !$0.isEmpty }
                toList.append(contentsOf: extras)
            case "cc":
                let extras = val.split(separator: ",").map {
                    String($0).trimmingCharacters(in: .whitespacesAndNewlines)
                }.filter { !$0.isEmpty }
                ccList.append(contentsOf: extras)
            case "subject":
                subject = val
            case "body":
                body = val
            default:
                break
            }
        }

        return ParsedMailtoURL(
            to: toList.joined(separator: ", "),
            cc: ccList.joined(separator: ", "),
            subject: subject,
            body: body
        )
    }
}

// MARK: - Missing Attachment Guard (防漏附件智能提醒)

public enum MissingAttachmentDetector {
    private static let chineseKeywords = [
        "见附件", "详见附件", "请查收附件", "附上", "附件如下", "附件中", "附件为",
        "附件请", "附后", "附件", "请查阅附件"
    ]

    private static let englishPatterns = [
        #"\battached\b"#,
        #"\battachment\b"#,
        #"\battachments\b"#,
        #"\bsee attached\b"#,
        #"\bfind attached\b"#,
        #"\benclosed\b"#
    ]

    /// Inspects subject & freshly written (non-quoted) body text and returns the first attachment cue word
    /// when `hasAttachments` is false, helping prevent accidental sends without attachments.
    public static func detectMissingCue(subject: String, body: String, hasAttachments: Bool) -> String? {
        guard !hasAttachments else { return nil }

        // Exclude quoted reply/forward lines so replying to an old email mentioning "附件" doesn't false-trigger
        let freshLines = body
            .replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n")
            .prefix(while: { line in
                let t = line.trimmingCharacters(in: .whitespaces)
                return !t.hasPrefix("---------- 转发邮件")
                    && !(t.hasPrefix("在 ") && t.hasSuffix("写道："))
                    && !t.hasPrefix("On ")
            })
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix(">") }

        let combined = subject + "\n" + freshLines.joined(separator: "\n")
        guard !combined.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }

        for kw in chineseKeywords {
            if combined.contains(kw) {
                return kw
            }
        }

        let lowered = combined.lowercased()
        for pattern in englishPatterns {
            if let range = lowered.range(of: pattern, options: .regularExpression) {
                return String(lowered[range])
            }
        }
        return nil
    }
}

// MARK: - Privacy Tracking Pixel Shield (防追踪像素拦截)

public struct HTMLPrivacyReport: Equatable, Sendable {
    public let sanitizedHTML: String
    public let blockedCount: Int
    public let blockedDomains: [String]

    public init(sanitizedHTML: String, blockedCount: Int, blockedDomains: [String]) {
        self.sanitizedHTML = sanitizedHTML
        self.blockedCount = blockedCount
        self.blockedDomains = blockedDomains
    }
}

public enum HTMLPrivacyInspector {
    private static let imgTagRegex = try? NSRegularExpression(
        pattern: #"<img\b[^>]*>"#,
        options: [.caseInsensitive]
    )
    private static let srcAttrRegex = try? NSRegularExpression(
        pattern: #"\bsrc\s*=\s*(?:"([^"]*)"|'([^']*)')"#,
        options: [.caseInsensitive]
    )
    private static let widthAttrRegex = try? NSRegularExpression(
        pattern: #"\bwidth\s*=\s*["']?\s*(\d+)(?:px)?\s*["']?"#,
        options: [.caseInsensitive]
    )
    private static let heightAttrRegex = try? NSRegularExpression(
        pattern: #"\bheight\s*=\s*["']?\s*(\d+)(?:px)?\s*["']?"#,
        options: [.caseInsensitive]
    )

    private static let knownTrackerPatterns = [
        "sendgrid.net/wf/open",
        "list-manage.com/track/open",
        "mandrillapp.com/track/open",
        "awstrack.me/i0/",
        "mailtrack.io/trace/",
        "ct.sendgrid.net",
        "track/open",
        "/open.php",
        "pixel.gif",
        "pixel.png",
        "spacer.gif",
        "t.sidekickopen",
        "trk.klclick",
        "click.pstmrk.it",
        "mailfoogae.appspot.com/t",
        "beacon.gif",
        "o.gif",
        "open-track"
    ]

    /// Inspects an HTML email body, detects hidden/1x1/known open-tracking pixel `<img>` tags,
    /// and returns a sanitized HTML string with only those tracking pixels stripped (keeping real content images intact).
    public static func inspectAndSanitize(_ html: String) -> HTMLPrivacyReport {
        guard let regex = imgTagRegex, !html.isEmpty else {
            return HTMLPrivacyReport(sanitizedHTML: html, blockedCount: 0, blockedDomains: [])
        }
        let nsHTML = html as NSString
        let matches = regex.matches(in: html, range: NSRange(location: 0, length: nsHTML.length))
        guard !matches.isEmpty else {
            return HTMLPrivacyReport(sanitizedHTML: html, blockedCount: 0, blockedDomains: [])
        }

        var rangesToRemove: [NSRange] = []
        var domainSet: Set<String> = []

        for match in matches {
            let tag = nsHTML.substring(with: match.range)
            guard let src = extractSrc(from: tag),
                  !src.isEmpty,
                  !src.lowercased().hasPrefix("data:"),
                  !src.lowercased().hasPrefix("cid:") else {
                continue
            }

            if isTrackingImageTag(tag: tag, src: src) {
                rangesToRemove.append(match.range)
                if let host = URL(string: src)?.host, !host.isEmpty {
                    domainSet.insert(host.lowercased())
                }
            }
        }

        guard !rangesToRemove.isEmpty else {
            return HTMLPrivacyReport(sanitizedHTML: html, blockedCount: 0, blockedDomains: [])
        }

        let mutable = NSMutableString(string: html)
        for range in rangesToRemove.reversed() {
            mutable.replaceCharacters(in: range, with: "")
        }

        return HTMLPrivacyReport(
            sanitizedHTML: mutable as String,
            blockedCount: rangesToRemove.count,
            blockedDomains: domainSet.sorted()
        )
    }

    private static func extractSrc(from tag: String) -> String? {
        guard let regex = srcAttrRegex else { return nil }
        let ns = tag as NSString
        guard let match = regex.firstMatch(in: tag, range: NSRange(location: 0, length: ns.length)) else { return nil }
        for group in [1, 2] {
            let r = match.range(at: group)
            if r.location != NSNotFound {
                return ns.substring(with: r).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return nil
    }

    private static func extractDimension(_ regex: NSRegularExpression?, from tag: String) -> Int? {
        guard let regex else { return nil }
        let ns = tag as NSString
        guard let match = regex.firstMatch(in: tag, range: NSRange(location: 0, length: ns.length)),
              match.range(at: 1).location != NSNotFound else { return nil }
        return Int(ns.substring(with: match.range(at: 1)))
    }

    private static func isTrackingImageTag(tag: String, src: String) -> Bool {
        let lowerSrc = src.lowercased()
        let lowerTag = tag.lowercased()

        // 1. Known email open-tracking beacon endpoints
        for pattern in knownTrackerPatterns {
            if lowerSrc.contains(pattern) {
                return true
            }
        }

        // 2. Invisible 1x1 or 0x0 HTML attributes
        let w = extractDimension(widthAttrRegex, from: tag)
        let h = extractDimension(heightAttrRegex, from: tag)
        if let w, let h, w <= 1 && h <= 1 {
            return true
        }
        if (w == 0) || (h == 0) {
            return true
        }

        // 3. Inline CSS hiding (display:none, visibility:hidden, opacity:0, 1px x 1px)
        let compactTag = lowerTag.replacingOccurrences(of: " ", with: "")
        if compactTag.contains("display:none")
            || compactTag.contains("visibility:hidden")
            || compactTag.contains("opacity:0;")
            || (compactTag.contains("width:1px") && compactTag.contains("height:1px"))
            || (compactTag.contains("width:0") && compactTag.contains("height:0")) {
            return true
        }

        return false
    }
}

// MARK: - Smart Newsletter Unsubscribe Detector (一键退订识别)

public struct UnsubscribeTarget: Equatable, Sendable {
    public let url: URL
    public let isMailto: Bool
    public let hostDisplay: String

    public init(url: URL) {
        self.url = url
        self.isMailto = url.scheme?.lowercased() == "mailto"
        self.hostDisplay = url.host ?? url.absoluteString
    }
}

public enum UnsubscribeDetector {
    private static let anchorRegex = try? NSRegularExpression(
        pattern: #"<a\b[^>]*\bhref\s*=\s*(?:"([^"]+)"|'([^']+)')[^>]*>([\s\S]*?)</a>"#,
        options: [.caseInsensitive]
    )
    private static let tagStripRegex = try? NSRegularExpression(pattern: #"<[^>]+>"#)

    private static let labelKeywords = [
        "退订", "取消订阅", "不再接收", "停止接收", "退订此邮件", "取消关注",
        "unsubscribe", "opt-out", "opt out", "manage preferences", "email preferences"
    ]

    private static let urlKeywords = [
        "unsubscribe", "optout", "opt-out", "unsub", "remove_sub", "cancel_sub"
    ]

    /// Safely detects a newsletter unsubscribe target (`https://`, `http://`, or `mailto:`)
    /// from an email's HTML body (falling back to plain text if needed).
    public static func extractTarget(htmlBody: String?, textBody: String?) -> UnsubscribeTarget? {
        if let html = htmlBody, !html.isEmpty, let regex = anchorRegex {
            let ns = html as NSString
            let matches = regex.matches(in: html, range: NSRange(location: 0, length: ns.length))
            var urlKeywordFallback: UnsubscribeTarget?

            for match in matches {
                var href: String?
                for g in [1, 2] {
                    let r = match.range(at: g)
                    if r.location != NSNotFound {
                        href = ns.substring(with: r)
                        break
                    }
                }
                guard let rawHref = href?
                    .replacingOccurrences(of: "&amp;", with: "&")
                    .trimmingCharacters(in: .whitespacesAndNewlines),
                      let url = safeUnsubscribeURL(from: rawHref) else {
                    continue
                }

                let innerRaw = match.range(at: 3).location != NSNotFound ? ns.substring(with: match.range(at: 3)) : ""
                let innerText = stripTags(innerRaw).lowercased()

                if labelKeywords.contains(where: { innerText.contains($0) }) {
                    return UnsubscribeTarget(url: url)
                }
                if urlKeywordFallback == nil {
                    let lowerURL = url.absoluteString.lowercased()
                    if urlKeywords.contains(where: { lowerURL.contains($0) }) {
                        urlKeywordFallback = UnsubscribeTarget(url: url)
                    }
                }
            }
            if let fallback = urlKeywordFallback {
                return fallback
            }
        }

        if let text = textBody, !text.isEmpty {
            let lines = text.components(separatedBy: .newlines)
            for line in lines {
                let lower = line.lowercased()
                guard labelKeywords.contains(where: { lower.contains($0) })
                    || urlKeywords.contains(where: { lower.contains($0) }) else {
                    continue
                }
                if let range = line.range(of: #"https?://[^\s<>"]+"#, options: .regularExpression),
                   let url = safeUnsubscribeURL(from: String(line[range])) {
                    return UnsubscribeTarget(url: url)
                }
            }
        }

        return nil
    }

    private static func safeUnsubscribeURL(from raw: String) -> URL? {
        guard let url = URL(string: raw),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http" || scheme == "mailto" else {
            return nil
        }
        if scheme != "mailto", (url.host?.isEmpty ?? true) {
            return nil
        }
        return url
    }

    private static func stripTags(_ raw: String) -> String {
        guard let regex = tagStripRegex else { return raw }
        let range = NSRange(location: 0, length: (raw as NSString).length)
        return regex.stringByReplacingMatches(in: raw, range: range, withTemplate: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
