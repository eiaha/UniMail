import Foundation

/// Preserves original HTML email fidelity (tables, inline CSS, fonts, colors, images, cid: resources)
/// when quoting replies or forwarding emails — matching Foxmail / Apple Mail quote formatting.
public enum QuotedEmailHTMLBuilder {
    public enum QuoteStyle: Sendable {
        case reply
        case forward
    }

    /// Builds a Foxmail-style metadata header + verbatim original HTML block.
    public static func buildQuotedBlockHTML(
        original: MailMessage,
        style: QuoteStyle,
        formattedDate: String
    ) -> String {
        let headerTitle = (style == .forward) ? "转发邮件" : "原始邮件"
        let senderText = formatAddress(original.from)
        let toText = original.to.map(formatAddress).joined(separator: "; ")
        let ccText = original.cc.map(formatAddress).joined(separator: "; ")
        let subjectText = escapeHTML(original.subject)

        var metaRows = """
        <div><strong style="color:#666;">发件人：</strong>\(escapeHTML(senderText))</div>
        <div><strong style="color:#666;">发送时间：</strong>\(escapeHTML(formattedDate))</div>
        """
        if !toText.isEmpty {
            metaRows += "\n<div><strong style=\"color:#666;\">收件人：</strong>\(escapeHTML(toText))</div>"
        }
        if !ccText.isEmpty {
            metaRows += "\n<div><strong style=\"color:#666;\">抄送：</strong>\(escapeHTML(ccText))</div>"
        }
        metaRows += "\n<div><strong style=\"color:#666;\">主题：</strong>\(subjectText)</div>"

        let originalInnerHTML: String
        if let rawHTML = original.htmlBody, !rawHTML.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            originalInnerHTML = extractEmbeddableHTML(from: rawHTML)
        } else {
            let plain = original.textBody ?? original.snippet
            originalInnerHTML = """
            <div style="white-space:pre-wrap; font-family:-apple-system, BlinkMacSystemFont, 'PingFang SC', sans-serif; font-size:14px; line-height:1.65;">\(escapeHTML(plain))</div>
            """
        }

        let headerBlock = """
        <div style="margin:18px 0 12px 0; padding:10px 14px; background:#f5f6f8; border:1px solid #e5e7eb; border-radius:6px; font-family:-apple-system, BlinkMacSystemFont, 'PingFang SC', sans-serif; font-size:12px; line-height:1.65; color:#4b5563;">
            <div style="font-weight:600; color:#374151; margin-bottom:4px;">---------- \(headerTitle) ----------</div>
            \(metaRows)
        </div>
        """

        if style == .reply {
            return """
            <div class="unimail-quote-container">
                \(headerBlock)
                <blockquote type="cite" class="unimail-quoted-body" style="margin:0; padding:0 0 0 12px; border-left:3px solid #d0d7de; background:transparent; color:inherit;">
                    \(originalInnerHTML)
                </blockquote>
            </div>
            """
        } else {
            return """
            <div class="unimail-forward-container">
                \(headerBlock)
                <div class="unimail-quoted-body" style="margin-top:8px;">
                    \(originalInnerHTML)
                </div>
            </div>
            """
        }
    }

    /// Combines the user's newly typed rich HTML (or plain text) with the preserved original HTML block.
    public static func composeFullHTML(
        userHTML: String?,
        userPlainText: String,
        quotedBlockHTML: String
    ) -> String {
        let userFragment: String
        if let rawUserHTML = userHTML, !rawUserHTML.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            userFragment = extractEmbeddableHTML(from: rawUserHTML)
        } else if !userPlainText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            userFragment = """
            <div style="white-space:pre-wrap; font-family:-apple-system, BlinkMacSystemFont, 'PingFang SC', sans-serif; font-size:14px; line-height:1.65;">\(escapeHTML(userPlainText))</div>
            """
        } else {
            userFragment = "<div><br></div>"
        }

        return """
        <!DOCTYPE html>
        <html>
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1.0">
        </head>
        <body style="margin:0; padding:0; font-family:-apple-system, BlinkMacSystemFont, 'PingFang SC', sans-serif; font-size:14px; line-height:1.65;">
        <div class="unimail-reply-body">\(userFragment)</div>
        \(quotedBlockHTML)
        </body>
        </html>
        """
    }

    /// Clean plain-text fallback for MIME `multipart/alternative` compatibility.
    public static func buildQuotedPlainText(
        original: MailMessage,
        style: QuoteStyle,
        formattedDate: String
    ) -> String {
        let originalText = original.textBody ?? MIMEParser.stripHTML(original.htmlBody ?? original.snippet)
        let senderText = formatAddress(original.from)
        if style == .forward {
            return """
            ---------- 转发邮件 ----------
            发件人：\(senderText)
            发送时间：\(formattedDate)
            主题：\(original.subject)

            \(originalText)
            """
        } else {
            let quoted = originalText
                .components(separatedBy: "\n")
                .map { "> \($0)" }
                .joined(separator: "\n")
            return """
            在 \(formattedDate)，\(senderText) 写道：
            \(quoted)
            """
        }
    }

    /// Extracts inline `cid:` attachments so embedded images in quoted original HTML stay intact when sent.
    public static func extractInlineAttachments(from message: MailMessage) -> [OutgoingAttachment] {
        message.attachments.compactMap { att in
            guard att.isInline, let data = att.data, !data.isEmpty else { return nil }
            return OutgoingAttachment(
                filename: att.filename,
                mimeType: att.mimeType,
                data: data,
                contentId: att.contentId,
                isInline: true
            )
        }
    }

    /// Extracts regular (non-inline) file attachments so forwarding preserves original email attachments.
    public static func extractRegularAttachments(from message: MailMessage) -> [OutgoingAttachment] {
        message.attachments.compactMap { att in
            guard !att.isInline, let data = att.data, !data.isEmpty else { return nil }
            return OutgoingAttachment(
                filename: att.filename,
                mimeType: att.mimeType,
                data: data,
                contentId: nil,
                isInline: false
            )
        }
    }

    /// Extracts `<style>` blocks, `<body>` attributes (`bgcolor`, `style`), and inner `<body>` markup
    /// from a full HTML document without losing any visual styling.
    public static func extractEmbeddableHTML(from html: String) -> String {
        var styles: [String] = []
        if let styleRegex = try? NSRegularExpression(
            pattern: #"<style\b[^>]*>[\s\S]*?</style>"#,
            options: [.caseInsensitive]
        ) {
            let ns = html as NSString
            let matches = styleRegex.matches(in: html, range: NSRange(location: 0, length: ns.length))
            for m in matches {
                styles.append(ns.substring(with: m.range))
            }
        }

        let bodyInner: String
        var bodyWrapperStyleParts: [String] = []
        if let bodyRegex = try? NSRegularExpression(
            pattern: #"<body\b([^>]*)>([\s\S]*?)</body>"#,
            options: [.caseInsensitive]
        ) {
            let ns = html as NSString
            if let match = bodyRegex.firstMatch(in: html, range: NSRange(location: 0, length: ns.length)),
               match.numberOfRanges >= 3 {
                let attrs = ns.substring(with: match.range(at: 1))
                bodyInner = ns.substring(with: match.range(at: 2))
                if let bgRegex = try? NSRegularExpression(pattern: #"bgcolor\s*=\s*["']?([^"'\s>]+)["']?"#, options: [.caseInsensitive]),
                   let bgMatch = bgRegex.firstMatch(in: attrs, range: NSRange(location: 0, length: (attrs as NSString).length)),
                   bgMatch.numberOfRanges >= 2 {
                    let bgVal = (attrs as NSString).substring(with: bgMatch.range(at: 1))
                    bodyWrapperStyleParts.append("background-color:\(bgVal);")
                }
                if let stRegex = try? NSRegularExpression(pattern: #"style\s*=\s*"([^"]*)""#, options: [.caseInsensitive]),
                   let stMatch = stRegex.firstMatch(in: attrs, range: NSRange(location: 0, length: (attrs as NSString).length)),
                   stMatch.numberOfRanges >= 2 {
                    let stVal = (attrs as NSString).substring(with: stMatch.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
                    if !stVal.isEmpty {
                        bodyWrapperStyleParts.append(stVal.hasSuffix(";") ? stVal : "\(stVal);")
                    }
                }
            } else {
                bodyInner = stripDocumentWrapperTags(html)
            }
        } else {
            bodyInner = stripDocumentWrapperTags(html)
        }

        let styledInner: String
        if bodyWrapperStyleParts.isEmpty {
            styledInner = bodyInner
        } else {
            let combinedStyle = bodyWrapperStyleParts.joined(separator: " ")
            styledInner = #"<div style="\#(combinedStyle)">\#(bodyInner)</div>"#
        }

        // Preserve any <style> blocks that appeared in <head> (outside <body>)
        let headStyles = styles.filter { !bodyInner.contains($0) }.joined(separator: "\n")
        return headStyles.isEmpty ? styledInner : "\(headStyles)\n\(styledInner)"
    }

    private static func stripDocumentWrapperTags(_ html: String) -> String {
        var result = html
        let patterns = [
            #"<!DOCTYPE[^>]*>"#,
            #"<head\b[^>]*>[\s\S]*?</head>"#,
            #"</?html\b[^>]*>"#,
            #"</?body\b[^>]*>"#
        ]
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
                let ns = result as NSString
                result = regex.stringByReplacingMatches(
                    in: result,
                    range: NSRange(location: 0, length: ns.length),
                    withTemplate: ""
                )
            }
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func formatAddress(_ addr: EmailAddress) -> String {
        if let name = addr.name?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
            return "\(name) <\(addr.address)>"
        }
        return addr.address
    }

    private static func escapeHTML(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}
