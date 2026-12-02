import Foundation

/// Lightweight, zero-dependency Markdown-to-HTML converter tailored for universal email clients
/// (Apple Mail, Outlook, Gmail, QQ Mail, 163) with safe HTML escaping and inline CSS.
public enum MarkdownEmailRenderer {
    /// Returns true if the text contains common Markdown formatting markers.
    public static func containsMarkdownFormatting(_ text: String) -> Bool {
        let patterns = [
            #"\*\*[^*\n]+\*\*"#,
            #"(?<!\*)\*[^*\n]+\*(?!\*)"#,
            #"`[^`\n]+`"#,
            #"\[[^\]]+\]\(https?://[^)]+\)"#,
            #"(?m)^\s*[-*•]\s+\S"#,
            #"(?m)^\s*>\s+\S"#,
            #"(?m)^#{1,3}\s+\S"#
        ]
        for p in patterns {
            if text.range(of: p, options: .regularExpression) != nil {
                return true
            }
        }
        return false
    }

    /// Converts Markdown plain text into clean, email-safe HTML with inline typography styles.
    public static func renderHTML(from markdown: String) -> String {
        let lines = markdown
            .replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n")

        var htmlParts: [String] = []
        var inList = false
        var quoteBuffer: [String] = []

        func closeList() {
            if inList {
                htmlParts.append("</ul>")
                inList = false
            }
        }

        func flushQuote() {
            if !quoteBuffer.isEmpty {
                let joined = quoteBuffer.joined(separator: "<br>")
                htmlParts.append(
                    "<blockquote style=\"margin:10px 0;padding:8px 14px;border-left:3px solid #d1d1d6;color:#636366;background:rgba(0,0,0,0.02);\">\(joined)</blockquote>"
                )
                quoteBuffer.removeAll()
            }
        }

        for rawLine in lines {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)

            if trimmed.hasPrefix(">") {
                closeList()
                let quoteContent = String(trimmed.dropFirst()).trimmingCharacters(in: .whitespaces)
                quoteBuffer.append(formatInline(quoteContent))
                continue
            } else {
                flushQuote()
            }

            if trimmed.isEmpty {
                closeList()
                htmlParts.append("<div style=\"height:10px;\"></div>")
                continue
            }

            if trimmed.hasPrefix("### ") {
                closeList()
                htmlParts.append("<h3 style=\"font-size:15px;font-weight:600;margin:14px 0 6px;\">\(formatInline(String(trimmed.dropFirst(4))))</h3>")
            } else if trimmed.hasPrefix("## ") {
                closeList()
                htmlParts.append("<h2 style=\"font-size:16.5px;font-weight:700;margin:16px 0 8px;\">\(formatInline(String(trimmed.dropFirst(3))))</h2>")
            } else if trimmed.hasPrefix("# ") {
                closeList()
                htmlParts.append("<h1 style=\"font-size:18.5px;font-weight:700;margin:18px 0 8px;\">\(formatInline(String(trimmed.dropFirst(2))))</h1>")
            } else if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
                if !inList {
                    htmlParts.append("<ul style=\"margin:6px 0 12px;padding-left:20px;\">")
                    inList = true
                }
                let item = String(trimmed.dropFirst(2))
                htmlParts.append("<li style=\"margin-bottom:4px;\">\(formatInline(item))</li>")
            } else if trimmed == "--" || trimmed == "---" {
                closeList()
                htmlParts.append("<hr style=\"border:none;border-top:1px solid #e5e5ea;margin:14px 0;\">")
            } else {
                closeList()
                htmlParts.append("<p style=\"margin:0 0 8px;\">\(formatInline(rawLine))</p>")
            }
        }

        closeList()
        flushQuote()

        let inner = htmlParts.joined(separator: "\n")
        return """
        <div style="font-family:-apple-system,BlinkMacSystemFont,'PingFang SC','Helvetica Neue',sans-serif;font-size:14.5px;line-height:1.68;color:#1d1d1f;">
        \(inner)
        </div>
        """
    }

    private static func escapeHTML(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    private static let linkRegex = try? NSRegularExpression(pattern: #"\[([^\]]+)\]\((https?://[^)\s]+)\)"#)
    private static let inlineCodeRegex = try? NSRegularExpression(pattern: #"`([^`]+)`"#)
    private static let boldRegex = try? NSRegularExpression(pattern: #"\*\*([^*]+)\*\*"#)
    private static let italicRegex = try? NSRegularExpression(pattern: #"(?<!\*)\*([^*]+)\*(?!\*)"#)

    private static func formatInline(_ raw: String) -> String {
        var s = escapeHTML(raw)

        // Markdown links [label](https://...)
        if let linkRegex {
            let ns = s as NSString
            let matches = linkRegex.matches(in: s, range: NSRange(location: 0, length: ns.length))
            for m in matches.reversed() {
                let label = ns.substring(with: m.range(at: 1))
                let url = ns.substring(with: m.range(at: 2))
                let replacement = "<a href=\"\(url)\" style=\"color:#007aff;text-decoration:none;\">\(label)</a>"
                s = (s as NSString).replacingCharacters(in: m.range, with: replacement)
            }
        }

        // Inline code `code`
        s = replaceRegex(
            in: s,
            regex: inlineCodeRegex,
            template: "<code style=\"font-family:ui-monospace,Menlo,monospace;font-size:12.5px;background:rgba(0,0,0,0.06);padding:1px 5px;border-radius:4px;\">$1</code>"
        )
        // Bold **text**
        s = replaceRegex(in: s, regex: boldRegex, template: "<strong>$1</strong>")
        // Italic *text*
        s = replaceRegex(in: s, regex: italicRegex, template: "<em>$1</em>")
        return s
    }

    private static func replaceRegex(in text: String, regex: NSRegularExpression?, template: String) -> String {
        guard let regex else { return text }
        let range = NSRange(location: 0, length: (text as NSString).length)
        return regex.stringByReplacingMatches(in: text, range: range, withTemplate: template)
    }
}
