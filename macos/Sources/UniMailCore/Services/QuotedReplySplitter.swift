import Foundation

public struct SplitReplyContent: Sendable, Equatable {
    public let latestReply: String
    public let quotedHistory: String?

    public var hasQuotedHistory: Bool {
        guard let quotedHistory else { return false }
        return !quotedHistory.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public init(latestReply: String, quotedHistory: String?) {
        self.latestReply = latestReply
        self.quotedHistory = quotedHistory
    }
}

/// Splits an incoming email's latest reply from nested quoted history so the reader can
/// collapse historical quotes and translate ONLY the newest reply cleanly (#12).
public enum QuotedReplySplitter {
    private static let plainQuoteHeaderPatterns: [NSRegularExpression] = [
        #"(?im)^On\s+.{6,160}\s+wrote:\s*$"#,
        #"(?im)^在\s*.{4,120}\s*写道[：:]\s*$"#,
        #"(?im)^-{2,}\s*(?:Original Message|原始邮件|Forwarded message|转发的邮件)\s*-{2,}\s*$"#,
        #"(?im)^_{8,}\s*$"#,
        #"(?im)^(?:From|发件人)\s*[：:]\s*.+\r?\n(?:Sent|Date|发送时间|日期)\s*[：:]\s*.+"#
    ].compactMap { try? NSRegularExpression(pattern: $0) }

    /// Splits a plain-text email body into `(latestReply, quotedHistory)`.
    public static func splitPlainText(_ text: String) -> SplitReplyContent {
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        let ns = normalized as NSString
        let fullRange = NSRange(location: 0, length: ns.length)

        var earliestLocation: Int? = nil

        for regex in plainQuoteHeaderPatterns {
            if let m = regex.firstMatch(in: normalized, range: fullRange), m.range.location > 0 {
                let prefix = ns.substring(to: m.range.location).trimmingCharacters(in: .whitespacesAndNewlines)
                if !prefix.isEmpty {
                    earliestLocation = min(earliestLocation ?? m.range.location, m.range.location)
                }
            }
        }

        // Also detect a block of >= 2 consecutive `> ` quoted lines after non-empty reply prose
        let lines = normalized.components(separatedBy: "\n")
        var offset = 0
        var hasProseBefore = false
        for idx in 0..<lines.count {
            let line = lines[idx]
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix(">") {
                let nextIsQuoted = (idx + 1 < lines.count) && lines[idx + 1].trimmingCharacters(in: .whitespaces).hasPrefix(">")
                if hasProseBefore && nextIsQuoted {
                    earliestLocation = min(earliestLocation ?? offset, offset)
                    break
                }
            } else if !trimmed.isEmpty {
                hasProseBefore = true
            }
            offset += (line as NSString).length + 1
        }

        guard let cut = earliestLocation, cut > 0, cut < ns.length else {
            return SplitReplyContent(latestReply: normalized.trimmingCharacters(in: .whitespacesAndNewlines), quotedHistory: nil)
        }
        let latest = ns.substring(to: cut).trimmingCharacters(in: .whitespacesAndNewlines)
        let quoted = ns.substring(from: cut).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !latest.isEmpty && !quoted.isEmpty else {
            return SplitReplyContent(latestReply: normalized.trimmingCharacters(in: .whitespacesAndNewlines), quotedHistory: nil)
        }
        return SplitReplyContent(latestReply: latest, quotedHistory: quoted)
    }

    /// Extracts plain-text of ONLY the latest reply from a `MailMessage` (preferring textBody, falling back to stripped HTML).
    public static func latestReplyPlainText(for message: MailMessage) -> SplitReplyContent {
        let baseText: String
        if let txt = message.textBody, !txt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            baseText = txt
        } else if let html = message.htmlBody, !html.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            baseText = MIMEParser.stripHTML(html)
        } else {
            baseText = message.snippet
        }
        return splitPlainText(baseText)
    }

    /// Detects whether an HTML email contains standard quoted reply wrappers (`gmail_quote`, `blockquote`, Outlook `#divRplyFwdMsg`, etc.).
    public static func hasHTMLQuotedHistory(_ html: String) -> Bool {
        let lower = html.lowercased()
        let markers = [
            "class=\"gmail_quote",
            "class='gmail_quote",
            "class=\"yahoo_quoted",
            "class='yahoo_quoted",
            "id=\"divrplyfwdmsg\"",
            "id='divrplyfwdmsg'",
            "id=\"appendonsend\"",
            "class=\"unimail-quoted-body",
            "class='unimail-quoted-body",
            "<blockquote"
        ]
        return markers.contains(where: { lower.contains($0) })
    }

    /// Returns true if the text is predominantly CJK characters (helps pick translation target language).
    public static func isPredominantlyChinese(_ text: String) -> Bool {
        var cjkCount = 0
        var latinCount = 0
        for scalar in text.unicodeScalars {
            let v = scalar.value
            if (0x4E00...0x9FFF).contains(v) || (0x3400...0x4DBF).contains(v) {
                cjkCount += 1
            } else if (0x41...0x5A).contains(v) || (0x61...0x7A).contains(v) {
                latinCount += 1
            }
        }
        return cjkCount > 0 && cjkCount * 2 >= latinCount
    }
}
