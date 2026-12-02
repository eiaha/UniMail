import Foundation

public enum SmartHighlightKind: String, Codable, Hashable, Sendable {
    case verificationCode
    case trackingNumber
    case amount
}

public struct SmartHighlight: Identifiable, Hashable, Sendable {
    public let id: String
    public let kind: SmartHighlightKind
    public let label: String
    public let copyValue: String

    public init(kind: SmartHighlightKind, label: String, copyValue: String) {
        self.id = "\(kind.rawValue)::\(copyValue)"
        self.kind = kind
        self.label = label
        self.copyValue = copyValue
    }
}

/// Automatically extracts actionable items (verification codes, express tracking numbers,
/// and billing amounts) from Chinese & English emails for 1-click copy pills.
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

        func appendUnique(_ item: SmartHighlight) {
            if seen.insert(item.id).inserted {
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

        // 3. Currency / Invoice amounts
        if let amountRegex, let match = amountRegex.firstMatch(in: combined, range: fullRange) {
            let rawAmount = nsCombined.substring(with: match.range).trimmingCharacters(in: .whitespaces)
            appendUnique(SmartHighlight(kind: .amount, label: "金额 \(rawAmount)", copyValue: rawAmount))
        }

        return results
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
