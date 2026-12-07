import Foundation

/// RFC 3501 Section 5.1.3 Modified UTF-7 encoder & decoder for IMAP mailbox names.
/// Converts strings like "&XfJT0ZAB-" <-> "已发送" and "&-" <-> "&".
public enum ModifiedUTF7 {
    private static let base64Chars = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+,")
    private static let decodeLookup: [UInt8: UInt8] = {
        var map: [UInt8: UInt8] = [:]
        for (i, ch) in base64Chars.enumerated() {
            if let ascii = ch.asciiValue {
                map[ascii] = UInt8(i)
            }
        }
        return map
    }()

    /// Decodes an IMAP Modified UTF-7 mailbox name into a Unicode String.
    public static func decode(_ input: String) -> String {
        let bytes = Array(input.utf8)
        var result = ""
        var i = 0

        while i < bytes.count {
            let b = bytes[i]
            if b == 0x26 { // '&'
                if i + 1 < bytes.count && bytes[i + 1] == 0x2D { // '&-'
                    result.append("&")
                    i += 2
                    continue
                }
                // Find terminating '-'
                var end = i + 1
                while end < bytes.count && bytes[end] != 0x2D {
                    end += 1
                }
                if end < bytes.count {
                    let encodedSlice = bytes[(i + 1)..<end]
                    if let decoded = decodeModifiedBase64UTF16BE(encodedSlice) {
                        result.append(decoded)
                    } else {
                        // Fallback: keep raw segment if malformed
                        if let raw = String(bytes: bytes[i...end], encoding: .utf8) {
                            result.append(raw)
                        }
                    }
                    i = end + 1
                    continue
                } else {
                    // Unterminated '&', append literally
                    result.append("&")
                    i += 1
                    continue
                }
            } else {
                result.append(Character(UnicodeScalar(b)))
                i += 1
            }
        }
        return result
    }

    /// Encodes a Unicode String into an IMAP Modified UTF-7 mailbox name.
    public static func encode(_ input: String) -> String {
        var output = ""
        var nonASCIIBuffer: [UInt16] = []

        func flushBuffer() {
            guard !nonASCIIBuffer.isEmpty else { return }
            var bigEndianBytes: [UInt8] = []
            bigEndianBytes.reserveCapacity(nonASCIIBuffer.count * 2)
            for unit in nonASCIIBuffer {
                bigEndianBytes.append(UInt8((unit >> 8) & 0xFF))
                bigEndianBytes.append(UInt8(unit & 0xFF))
            }
            output.append("&")
            output.append(encodeModifiedBase64(bigEndianBytes))
            output.append("-")
            nonASCIIBuffer.removeAll(keepingCapacity: true)
        }

        for unit in input.utf16 {
            if unit >= 0x20 && unit <= 0x7E {
                flushBuffer()
                if unit == 0x26 { // '&'
                    output.append("&-")
                } else {
                    output.append(Character(UnicodeScalar(unit)!))
                }
            } else {
                nonASCIIBuffer.append(unit)
            }
        }
        flushBuffer()
        return output
    }

    private static func decodeModifiedBase64UTF16BE(_ slice: ArraySlice<UInt8>) -> String? {
        var bitBuffer: UInt32 = 0
        var bitsInBuffer = 0
        var outBytes: [UInt8] = []
        outBytes.reserveCapacity((slice.count * 3) / 4)

        for byte in slice {
            guard let val = decodeLookup[byte] else { return nil }
            bitBuffer = (bitBuffer << 6) | UInt32(val)
            bitsInBuffer += 6
            while bitsInBuffer >= 8 {
                bitsInBuffer -= 8
                outBytes.append(UInt8((bitBuffer >> bitsInBuffer) & 0xFF))
            }
        }

        guard outBytes.count % 2 == 0 else { return nil }
        var utf16Units: [UInt16] = []
        utf16Units.reserveCapacity(outBytes.count / 2)
        var idx = 0
        while idx < outBytes.count {
            let unit = (UInt16(outBytes[idx]) << 8) | UInt16(outBytes[idx + 1])
            utf16Units.append(unit)
            idx += 2
        }
        return String(utf16CodeUnits: utf16Units, count: utf16Units.count)
    }

    private static func encodeModifiedBase64(_ bytes: [UInt8]) -> String {
        var result = ""
        var i = 0
        while i < bytes.count {
            let b0 = UInt32(bytes[i])
            let b1 = (i + 1 < bytes.count) ? UInt32(bytes[i + 1]) : 0
            let b2 = (i + 2 < bytes.count) ? UInt32(bytes[i + 2]) : 0
            let triple = (b0 << 16) | (b1 << 8) | b2

            result.append(base64Chars[Int((triple >> 18) & 0x3F)])
            result.append(base64Chars[Int((triple >> 12) & 0x3F)])
            if i + 1 < bytes.count {
                result.append(base64Chars[Int((triple >> 6) & 0x3F)])
            }
            if i + 2 < bytes.count {
                result.append(base64Chars[Int(triple & 0x3F)])
            }
            i += 3
        }
        return result
    }
}

/// Normalizes IMAP folder names and RFC 6154 SPECIAL-USE attributes into canonical FolderRole values.
public enum FolderRoleDetector {
    public static func detectRole(imapName: String, decodedName: String, attributes: [String]) -> FolderRole {
        let lowerAttrs = Set(attributes.map { $0.lowercased() })

        // 1. Standard RFC 6154 SPECIAL-USE attributes take priority
        if lowerAttrs.contains("\\sent") { return .sent }
        if lowerAttrs.contains("\\drafts") { return .drafts }
        if lowerAttrs.contains("\\trash") { return .trash }
        if lowerAttrs.contains("\\junk") { return .junk }
        if lowerAttrs.contains("\\archive") || lowerAttrs.contains("\\all") { return .archive }
        if lowerAttrs.contains("\\flagged") { return .flagged }

        // 2. Exact INBOX check (RFC 3501 case-insensitive)
        let rawLower = imapName.lowercased()
        let leafName = decodedName
            .split(whereSeparator: { $0 == "/" || $0 == "." })
            .last
            .map(String.init) ?? decodedName
        let lowerLeaf = leafName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        if rawLower == "inbox" || lowerLeaf == "inbox" || lowerLeaf == "收件箱" {
            return .inbox
        }

        // 3. Multilingual Chinese & English heuristic fallback (QQ, 163, 126, Aliyun, iCloud, Gmail, Outlook)
        let sentNames: Set<String> = [
            "sent", "sent messages", "sent items", "sent mail",
            "已发送", "发件箱", "已发邮件", "寄件备份"
        ]
        if sentNames.contains(lowerLeaf) { return .sent }

        let draftNames: Set<String> = [
            "draft", "drafts", "草稿", "草稿箱"
        ]
        if draftNames.contains(lowerLeaf) { return .drafts }

        let trashNames: Set<String> = [
            "trash", "deleted", "deleted messages", "deleted items", "bin",
            "已删除", "废纸篓", "回收站", "已删除邮件"
        ]
        if trashNames.contains(lowerLeaf) { return .trash }

        let junkNames: Set<String> = [
            "junk", "junk e-mail", "junk email", "spam", "bulk mail",
            "垃圾邮件", "垃圾箱", "广告邮件"
        ]
        if junkNames.contains(lowerLeaf) { return .junk }

        let archiveNames: Set<String> = [
            "archive", "archives", "all mail", "归档", "全部邮件", "所有邮件"
        ]
        if archiveNames.contains(lowerLeaf) { return .archive }

        let flaggedNames: Set<String> = [
            "starred", "flagged", "红旗邮件", "星标邮件"
        ]
        if flaggedNames.contains(lowerLeaf) { return .flagged }

        return .custom
    }
}
