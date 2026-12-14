import Foundation

public enum SmartHighlightKind: String, Codable, Hashable, Sendable {
    case verificationCode
    case trackingNumber
    case ticketNumber
    case receiptNumber
    case amount
}

public struct SmartHighlight: Identifiable, Hashable, Sendable {
    public let id: String
    public let kind: SmartHighlightKind
    public let label: String
    public let copyValue: String

    /// Whether this highlight can be searched directly to pull up related email threads (#13).
    public var isSearchable: Bool {
        switch kind {
        case .ticketNumber, .receiptNumber, .trackingNumber:
            return true
        case .verificationCode, .amount:
            return false
        }
    }

    public init(kind: SmartHighlightKind, label: String, copyValue: String) {
        self.id = "\(kind.rawValue)::\(copyValue)"
        self.kind = kind
        self.label = label
        self.copyValue = copyValue
    }
}

/// Automatically extracts actionable items (verification codes, express tracking numbers,
/// support ticket/case IDs, receipt/invoice numbers, and billing amounts) from Chinese & English emails.
/// All regular expressions are precompiled once at launch for zero frame-drop overhead.
public enum SmartContentExtractor {
    private static let otpRegexes: [NSRegularExpression] = [
        #"(?:验证码|校验码|动态码|安全码|一次性代码|口令)[^\dA-Za-z]{0,16}(\d{4,8})\b"#,
        #"(?:verification\s+code|security\s+code|one-time\s+code|login\s+code|passcode|OTP|your\s+code(?:\s+is)?)[^\dA-Za-z]{0,16}(\d{4,8})\b"#
    ].compactMap { try? NSRegularExpression(pattern: $0, options: [.caseInsensitive]) }

    private static let trackingRegex: NSRegularExpression? = try? NSRegularExpression(
        pattern: #"\b((?:SF|JD|YT|ZT|ST|YD|EMS)\d{9,15})\b"#,
        options: [.caseInsensitive]
    )

    // Explicitly labeled support ticket / case IDs (#13)
    private static let ticketRegexes: [NSRegularExpression] = [
        #"(?:工单号|工单编号|服务单号|客服单号|案件编号|咨询编号)[\s：:#No.]*([A-Za-z0-9][A-Za-z0-9_-]{3,24})"#,
        #"(?:\b(?:ticket|case|support\s+request|request|incident)(?:\s+(?:id|no\.?|number))?)\s*(?:#|:|is\b)?\s*#?([A-Za-z0-9][A-Za-z0-9_-]{3,24})\b"#
    ].compactMap { try? NSRegularExpression(pattern: $0, options: [.caseInsensitive]) }

    // Explicitly labeled receipt / invoice / order IDs (#13)
    private static let receiptRegexes: [NSRegularExpression] = [
        #"(?:收据号|收据编号|发票号|发票号码|订单号|订单编号|交易单号)[\s：:#No.]*([A-Za-z0-9][A-Za-z0-9_-]{3,28})"#,
        #"(?:\b(?:receipt|invoice|order)(?:\s+(?:id|no\.?|number))?)\s*(?:#|:|is\b)?\s*#?([A-Za-z0-9][A-Za-z0-9_-]{3,28})\b"#
    ].compactMap { try? NSRegularExpression(pattern: $0, options: [.caseInsensitive]) }

    private static let amountRegex: NSRegularExpression? = try? NSRegularExpression(
        pattern: #"(?:¥|￥|RMB\s*|USD\s*|\$)(\d{1,3}(?:,\d{3})*(?:\.\d{1,2})?|\d+(?:\.\d{1,2})?)"#,
        options: [.caseInsensitive]
    )

    public static func extract(subject: String, text: String) -> [SmartHighlight] {
        // Cap scanned text length so massive newsletters never stall extraction
        let boundedText = text.count > 4000 ? String(text.prefix(4000)) : text
        let combined = subject + "\n" + boundedText
        let nsCombined = combined as NSString
        let fullRange = NSRange(location: 0, length: nsCombined.length)

        var results: [SmartHighlight] = []
        var seen = Set<String>()
        var claimedValues = Set<String>()

        func appendUnique(_ item: SmartHighlight) {
            if seen.insert(item.id).inserted {
                claimedValues.insert(item.copyValue.lowercased())
                results.append(item)
            }
        }

        // 1. Verification / OTP codes (Chinese & English patterns)
        for regex in otpRegexes {
            if let code = firstCapture(regex: regex, in: nsCombined, range: fullRange) {
                appendUnique(SmartHighlight(kind: .verificationCode, label: "验证码 \(code)", copyValue: code))
                break
            }
        }

        // 2. Express tracking numbers (SF, JD, YT, ZT, EMS, etc.)
        if let trackingRegex, let tracking = firstCapture(regex: trackingRegex, in: nsCombined, range: fullRange) {
            appendUnique(SmartHighlight(kind: .trackingNumber, label: "运单 \(tracking)", copyValue: tracking))
        }

        // 3. Support Ticket / Case IDs (#13 — requires at least one digit so plain English words never match)
        for regex in ticketRegexes {
            if let ticket = firstIdentifierCapture(regex: regex, in: nsCombined, range: fullRange),
               !claimedValues.contains(ticket.lowercased()) {
                appendUnique(SmartHighlight(kind: .ticketNumber, label: "工单号 \(ticket)", copyValue: ticket))
                break
            }
        }

        // 4. Receipt / Invoice / Order IDs (#13 — kept distinct from ticket numbers)
        for regex in receiptRegexes {
            if let receipt = firstIdentifierCapture(regex: regex, in: nsCombined, range: fullRange),
               !claimedValues.contains(receipt.lowercased()) {
                appendUnique(SmartHighlight(kind: .receiptNumber, label: "收据号 \(receipt)", copyValue: receipt))
                break
            }
        }

        // 5. Currency / Invoice amounts
        if let amountRegex, let match = amountRegex.firstMatch(in: combined, range: fullRange) {
            let rawAmount = nsCombined.substring(with: match.range).trimmingCharacters(in: .whitespaces)
            appendUnique(SmartHighlight(kind: .amount, label: "金额 \(rawAmount)", copyValue: rawAmount))
        }

        return results
    }

    private static func firstIdentifierCapture(regex: NSRegularExpression, in nsText: NSString, range: NSRange) -> String? {
        let matches = regex.matches(in: nsText as String, range: range)
        for m in matches where m.numberOfRanges > 1 {
            let r = m.range(at: 1)
            guard r.location != NSNotFound else { continue }
            let val = nsText.substring(with: r).trimmingCharacters(in: CharacterSet(charactersIn: ".,;:)]}"))
            if val.count >= 4 && val.rangeOfCharacter(from: .decimalDigits) != nil {
                return val
            }
        }
        return nil
    }

    private static func firstCapture(regex: NSRegularExpression, in nsText: NSString, range: NSRange) -> String? {
        guard let match = regex.firstMatch(in: nsText as String, range: range),
              match.numberOfRanges > 1 else {
            return nil
        }
        let captureRange = match.range(at: 1)
        guard captureRange.location != NSNotFound else { return nil }
        return nsText.substring(with: captureRange)
    }
}
