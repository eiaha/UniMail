import Foundation
import CoreFoundation

/// Parsed representation of an RFC 5322 / MIME email message.
public struct ParsedMIME: Sendable {
    public var messageId: String?
    public var inReplyTo: String?
    public var references: String?
    public var subject: String
    public var from: EmailAddress
    public var to: [EmailAddress]
    public var cc: [EmailAddress]
    public var date: Date
    public var textBody: String?
    public var htmlBody: String?
    public var snippet: String
    public var attachments: [MailAttachment]
    public var readReceiptTo: String?

    public init(
        messageId: String?,
        inReplyTo: String?,
        references: String?,
        subject: String,
        from: EmailAddress,
        to: [EmailAddress],
        cc: [EmailAddress],
        date: Date,
        textBody: String?,
        htmlBody: String?,
        snippet: String,
        attachments: [MailAttachment],
        readReceiptTo: String? = nil
    ) {
        self.messageId = messageId
        self.inReplyTo = inReplyTo
        self.references = references
        self.subject = subject
        self.from = from
        self.to = to
        self.cc = cc
        self.date = date
        self.textBody = textBody
        self.htmlBody = htmlBody
        self.snippet = snippet
        self.attachments = attachments
        self.readReceiptTo = readReceiptTo
    }
}

/// Pure-Swift RFC 5322 + MIME parser with full Chinese legacy charset (GB18030/GBK/GB2312/Big5),
/// RFC 2047 header decoding, Base64/Quoted-Printable decoding, recursive multipart parsing,
/// and inline cid: image substitution.
public enum MIMEParser {
    public static func parse(rawData: Data, messageId: String = "") -> ParsedMIME {
        let (headerData, bodyData) = splitHeaderAndBody(rawData)
        let headers = parseHeaders(headerData)

        let rawSubject = headers["subject"] ?? ""
        let subject = decodeRFC2047(rawSubject).trimmingCharacters(in: .whitespacesAndNewlines)
        let fromList = parseAddressList(headers["from"] ?? "")
        let from = fromList.first ?? EmailAddress(name: nil, address: "unknown@sender")
        let to = parseAddressList(headers["to"] ?? "")
        let cc = parseAddressList(headers["cc"] ?? "")
        let date = parseRFC2822Date(headers["date"]) ?? Date()
        let msgId = headers["message-id"]?.trimmingCharacters(in: .whitespacesAndNewlines)
        let inReplyTo = headers["in-reply-to"]?.trimmingCharacters(in: .whitespacesAndNewlines)
        let references = headers["references"]?.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawReceipt = headers["disposition-notification-to"] ?? headers["return-receipt-to"]
        let readReceiptTo: String? = rawReceipt.flatMap { parseAddressList($0).first?.address }
            .flatMap { $0.contains("@") ? $0 : nil }

        var textParts: [String] = []
        var htmlParts: [String] = []
        var attachments: [MailAttachment] = []
        var inlineCIDMap: [String: (mimeType: String, data: Data)] = [:]

        extractParts(
            headers: headers,
            bodyData: bodyData,
            messageId: messageId,
            textParts: &textParts,
            htmlParts: &htmlParts,
            attachments: &attachments,
            inlineCIDMap: &inlineCIDMap
        )

        let textBody = textParts.isEmpty ? nil : textParts.joined(separator: "\n\n")
        var htmlBody = htmlParts.isEmpty ? nil : htmlParts.joined(separator: "\n")

        // Replace cid: references inside HTML with data URIs for self-contained rendering
        if var html = htmlBody, !inlineCIDMap.isEmpty {
            for (cid, asset) in inlineCIDMap {
                let b64 = asset.data.base64EncodedString()
                let dataURI = "data:\(asset.mimeType);base64,\(b64)"
                html = html.replacingOccurrences(of: "cid:\(cid)", with: dataURI, options: .caseInsensitive)
                if let encodedCID = cid.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed), encodedCID != cid {
                    html = html.replacingOccurrences(of: "cid:\(encodedCID)", with: dataURI, options: .caseInsensitive)
                }
            }
            htmlBody = html
        }

        let snippetSource: String
        if let text = textBody, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            snippetSource = text
        } else if let html = htmlBody {
            snippetSource = stripHTML(html)
        } else {
            snippetSource = ""
        }
        let snippet = makeSnippet(from: snippetSource)

        return ParsedMIME(
            messageId: msgId,
            inReplyTo: inReplyTo,
            references: references,
            subject: subject.isEmpty ? "（无主题）" : subject,
            from: from,
            to: to,
            cc: cc,
            date: date,
            textBody: textBody,
            htmlBody: htmlBody,
            snippet: snippet,
            attachments: attachments,
            readReceiptTo: readReceiptTo
        )
    }

    // MARK: - Header & Body Splitting

    public static func splitHeaderAndBody(_ data: Data) -> (Data, Data) {
        let crlfcrlf = Data([0x0D, 0x0A, 0x0D, 0x0A])
        let lflf = Data([0x0A, 0x0A])

        let crlfRange = data.range(of: crlfcrlf)
        let lfRange = data.range(of: lflf)

        let chosenRange: Range<Data.Index>?
        switch (crlfRange, lfRange) {
        case let (r1?, r2?):
            chosenRange = r1.lowerBound <= r2.lowerBound ? r1 : r2
        case let (r1?, nil):
            chosenRange = r1
        case let (nil, r2?):
            chosenRange = r2
        case (nil, nil):
            chosenRange = nil
        }

        guard let range = chosenRange else {
            return (data, Data())
        }
        return (Data(data[..<range.lowerBound]), Data(data[range.upperBound...]))
    }

    public static func parseHeaders(_ headerData: Data) -> [String: String] {
        // Headers are ASCII/ISO-8859-1 with RFC 2047 encoded words; fallback to UTF-8 then Latin1
        let raw = String(data: headerData, encoding: .utf8)
            ?? String(data: headerData, encoding: .isoLatin1)
            ?? ""
        let normalized = raw.replacingOccurrences(of: "\r\n", with: "\n")
        let lines = normalized.components(separatedBy: "\n")

        var unfolded: [String] = []
        for line in lines {
            if let first = line.first, (first == " " || first == "\t"), !unfolded.isEmpty {
                unfolded[unfolded.count - 1] += " " + line.trimmingCharacters(in: .whitespaces)
            } else if !line.isEmpty {
                unfolded.append(line)
            }
        }

        var result: [String: String] = [:]
        for line in unfolded {
            guard let colonIdx = line.firstIndex(of: ":") else { continue }
            let key = String(line[..<colonIdx]).trimmingCharacters(in: .whitespaces).lowercased()
            let value = String(line[line.index(after: colonIdx)...]).trimmingCharacters(in: .whitespaces)
            if let existing = result[key] {
                result[key] = existing + ", " + value
            } else {
                result[key] = value
            }
        }
        return result
    }

    // MARK: - Recursive MIME Part Extraction

    private static func extractParts(
        headers: [String: String],
        bodyData: Data,
        messageId: String,
        textParts: inout [String],
        htmlParts: inout [String],
        attachments: inout [MailAttachment],
        inlineCIDMap: inout [String: (mimeType: String, data: Data)]
    ) {
        let contentTypeRaw = headers["content-type"] ?? "text/plain; charset=utf-8"
        let (mimeType, ctParams) = parseHeaderParameters(contentTypeRaw)
        let lowerMime = mimeType.lowercased()

        if lowerMime.hasPrefix("multipart/"), let boundary = ctParams["boundary"], !boundary.isEmpty {
            let subParts = splitMultipart(bodyData: bodyData, boundary: boundary)
            for partData in subParts {
                let (partHeaderData, partBodyData) = splitHeaderAndBody(partData)
                let partHeaders = parseHeaders(partHeaderData)
                extractParts(
                    headers: partHeaders,
                    bodyData: partBodyData,
                    messageId: messageId,
                    textParts: &textParts,
                    htmlParts: &htmlParts,
                    attachments: &attachments,
                    inlineCIDMap: &inlineCIDMap
                )
            }
            return
        }

        let transferEncoding = (headers["content-transfer-encoding"] ?? "7bit")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let decodedData = decodeTransferEncoding(bodyData, encoding: transferEncoding)

        let dispositionRaw = headers["content-disposition"] ?? ""
        let (dispositionType, dispParams) = parseHeaderParameters(dispositionRaw)
        let lowerDisposition = dispositionType.lowercased()

        let rawFilename = extractFilename(from: dispParams, baseKey: "filename")
            ?? extractFilename(from: ctParams, baseKey: "name")
        let filename = rawFilename.map { decodeParameterValue($0) }

        let contentId = headers["content-id"]?
            .trimmingCharacters(in: CharacterSet(charactersIn: "<> \t\r\n"))

        let isAttachment = lowerDisposition == "attachment"
            || (filename != nil && !lowerMime.hasPrefix("text/"))
            || (!lowerMime.hasPrefix("text/") && !lowerMime.hasPrefix("multipart/"))

        if isAttachment {
            let effectiveMime = inferImageMimeIfNeeded(mimeType: lowerMime, filename: filename)
            let hasCID = (contentId?.isEmpty == false)
            let isInline = lowerDisposition == "inline" || (hasCID && effectiveMime.hasPrefix("image/"))
            // Many Chinese/enterprise clients (QQ, Foxmail, Outlook) set Content-Disposition: attachment
            // even on cid: inline images — always register any Content-ID part in inlineCIDMap!
            if let cid = contentId, !cid.isEmpty {
                inlineCIDMap[cid] = (mimeType: effectiveMime, data: decodedData)
            }
            let att = MailAttachment(
                id: UUID().uuidString,
                messageId: messageId,
                filename: filename ?? "attachment.\(defaultExtension(for: effectiveMime))",
                mimeType: effectiveMime,
                size: decodedData.count,
                contentId: contentId,
                isInline: isInline,
                data: decodedData
            )
            attachments.append(att)
            return
        }

        let charset = ctParams["charset"] ?? "utf-8"
        let decodedText = decodeString(data: decodedData, charset: charset)

        if lowerMime == "text/html" {
            htmlParts.append(decodedText)
        } else {
            textParts.append(decodedText)
        }
    }

    private static func splitMultipart(bodyData: Data, boundary: String) -> [Data] {
        let delimiter = Data("--\(boundary)".utf8)
        var parts: [Data] = []
        var searchRange = bodyData.startIndex..<bodyData.endIndex

        var boundaryStarts: [Data.Index] = []
        while let found = bodyData.range(of: delimiter, options: [], in: searchRange) {
            searchRange = found.upperBound..<bodyData.endIndex

            // RFC 2046 §5.1.1: boundary delimiter must begin at start of buffer or immediately after LF
            let validStart = (found.lowerBound == bodyData.startIndex)
                || (bodyData[bodyData.index(before: found.lowerBound)] == 0x0A)
            guard validStart else { continue }

            // After `--boundary`, allow optional closing `--`, then optional LWSP (SP/HTAB),
            // followed by CRLF, LF, CR, or end-of-buffer (prevents prefix collisions like Part_1 vs Part_1_2)
            var pos = found.upperBound
            if pos + 1 < bodyData.endIndex && bodyData[pos] == 0x2D && bodyData[pos + 1] == 0x2D {
                pos += 2
            }
            while pos < bodyData.endIndex && (bodyData[pos] == 0x20 || bodyData[pos] == 0x09) {
                pos += 1
            }
            let validEnd = (pos == bodyData.endIndex)
                || (bodyData[pos] == 0x0A)
                || (bodyData[pos] == 0x0D)
            guard validEnd else { continue }

            boundaryStarts.append(found.lowerBound)
        }

        guard boundaryStarts.count >= 2 else { return parts }

        for idx in 0..<(boundaryStarts.count - 1) {
            var partStart = boundaryStarts[idx] + delimiter.count
            let partEnd = boundaryStarts[idx + 1]

            // Check if closing boundary "--"
            if partStart + 1 < bodyData.endIndex &&
                bodyData[partStart] == 0x2D && bodyData[partStart + 1] == 0x2D {
                break
            }
            // Skip trailing spaces and CRLF / LF after boundary line
            while partStart < partEnd && (bodyData[partStart] == 0x20 || bodyData[partStart] == 0x09) {
                partStart += 1
            }
            if partStart + 1 < partEnd && bodyData[partStart] == 0x0D && bodyData[partStart + 1] == 0x0A {
                partStart += 2
            } else if partStart < partEnd && bodyData[partStart] == 0x0A {
                partStart += 1
            }

            // Trim trailing CRLF / LF belonging to next boundary
            var trimmedEnd = partEnd
            if trimmedEnd >= partStart + 2 && bodyData[trimmedEnd - 2] == 0x0D && bodyData[trimmedEnd - 1] == 0x0A {
                trimmedEnd -= 2
            } else if trimmedEnd >= partStart + 1 && bodyData[trimmedEnd - 1] == 0x0A {
                trimmedEnd -= 1
            }

            if partStart < trimmedEnd {
                parts.append(Data(bodyData[partStart..<trimmedEnd]))
            }
        }
        return parts
    }

    // MARK: - Header Parameter Parsing

    public static func parseHeaderParameters(_ value: String) -> (String, [String: String]) {
        var segments: [String] = []
        var current = ""
        var inQuotes = false
        var escaped = false

        for ch in value {
            if escaped {
                current.append(ch)
                escaped = false
            } else if ch == "\\" && inQuotes {
                escaped = true
            } else if ch == "\"" {
                inQuotes.toggle()
                current.append(ch)
            } else if ch == ";" && !inQuotes {
                segments.append(current)
                current = ""
            } else {
                current.append(ch)
            }
        }
        if !current.isEmpty {
            segments.append(current)
        }

        let mainValue = segments.first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        var params: [String: String] = [:]

        for seg in segments.dropFirst() {
            guard let eqIdx = seg.firstIndex(of: "=") else { continue }
            let key = String(seg[..<eqIdx]).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            var val = String(seg[seg.index(after: eqIdx)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            if val.hasPrefix("\"") && val.hasSuffix("\"") && val.count >= 2 {
                val = String(val.dropFirst().dropLast())
            }
            params[key] = val
        }
        return (mainValue, params)
    }

    /// Reassembles RFC 2231 single or multi-segment parameters (`filename*0*`, `filename*1*`, ...).
    private static func extractFilename(from params: [String: String], baseKey: String) -> String? {
        if let extended = params["\(baseKey)*"], !extended.isEmpty {
            return extended
        }
        let numberedPrefix = "\(baseKey)*"
        var segments: [(index: Int, value: String, isPercentEncoded: Bool)] = []
        for (k, v) in params where k.hasPrefix(numberedPrefix) {
            let suffix = String(k.dropFirst(numberedPrefix.count))
            let isEncoded = suffix.hasSuffix("*")
            let numStr = isEncoded ? String(suffix.dropLast()) : suffix
            if let idx = Int(numStr) {
                segments.append((idx, v, isEncoded))
            }
        }
        if !segments.isEmpty {
            let sorted = segments.sorted { $0.index < $1.index }
            return sorted.map(\.value).joined()
        }
        if let plain = params[baseKey], !plain.isEmpty {
            return plain
        }
        return nil
    }

    private static func decodeParameterValue(_ value: String) -> String {
        // Handle RFC 2231 charset'lang'percent-encoded (e.g. UTF-8''%E6%B5%8B%E8%AF%95.pdf)
        if let firstQuote = value.firstIndex(of: "'"),
           let secondQuote = value[value.index(after: firstQuote)...].firstIndex(of: "'") {
            let charset = String(value[..<firstQuote])
            let encoded = String(value[value.index(after: secondQuote)...])
            if let decodedData = percentDecodeToData(encoded) {
                return decodeString(data: decodedData, charset: charset)
            }
        }
        return decodeRFC2047(value)
    }

    private static func percentDecodeToData(_ s: String) -> Data? {
        var bytes: [UInt8] = []
        let chars = Array(s.utf8)
        var i = 0
        while i < chars.count {
            if chars[i] == 0x25, i + 2 < chars.count,
               let hi = hexValue(chars[i + 1]),
               let lo = hexValue(chars[i + 2]) {
                bytes.append((hi << 4) | lo)
                i += 3
            } else {
                bytes.append(chars[i])
                i += 1
            }
        }
        return Data(bytes)
    }

    // MARK: - RFC 2047 Encoded-Word Decoding

    /// Decodes strings like `=?GB18030?B?...?=` and `=?UTF-8?Q?...?=`.
    /// Merges adjacent encoded-words sharing the same charset before decoding so multi-byte
    /// CJK characters split across adjacent Base64/QP words never produce mojibake.
    public static func decodeRFC2047(_ input: String) -> String {
        guard input.contains("=?") else { return input }

        let pattern = #"=\?([^?]+)\?([BbQq])\?([^?]*)\?="#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return input }

        let nsInput = input as NSString
        let matches = regex.matches(in: input, range: NSRange(location: 0, length: nsInput.length))
        guard !matches.isEmpty else { return input }

        var result = ""
        var lastEnd = 0
        var pendingCharset: String? = nil
        var pendingBytes = Data()

        func flushPending() {
            if let cs = pendingCharset, !pendingBytes.isEmpty {
                result += decodeString(data: pendingBytes, charset: cs)
            }
            pendingCharset = nil
            pendingBytes.removeAll(keepingCapacity: true)
        }

        for (index, match) in matches.enumerated() {
            let gapRange = NSRange(location: lastEnd, length: match.range.location - lastEnd)
            let gap = nsInput.substring(with: gapRange)
            let isWhitespaceGap = gap.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

            let charset = nsInput.substring(with: match.range(at: 1))
            let encoding = nsInput.substring(with: match.range(at: 2)).uppercased()
            let payload = nsInput.substring(with: match.range(at: 3))

            let decodedBytes: Data
            if encoding == "B" {
                var paddedPayload = payload
                let rem = paddedPayload.count % 4
                if rem == 2 {
                    paddedPayload += "=="
                } else if rem == 3 {
                    paddedPayload += "="
                }
                decodedBytes = Data(base64Encoded: paddedPayload, options: .ignoreUnknownCharacters) ?? Data(payload.utf8)
            } else {
                decodedBytes = decodeQuotedPrintableHeader(payload)
            }

            if index == 0 {
                result += gap
                pendingCharset = charset
                pendingBytes.append(decodedBytes)
            } else if isWhitespaceGap,
                      let currentCS = pendingCharset,
                      currentCS.caseInsensitiveCompare(charset) == .orderedSame {
                // RFC 2047: ignore whitespace between adjacent same-charset words and merge raw bytes
                pendingBytes.append(decodedBytes)
            } else {
                flushPending()
                if !isWhitespaceGap {
                    result += gap
                }
                pendingCharset = charset
                pendingBytes.append(decodedBytes)
            }
            lastEnd = match.range.location + match.range.length
        }

        flushPending()
        if lastEnd < nsInput.length {
            result += nsInput.substring(from: lastEnd)
        }
        return result
    }

    // MARK: - Transfer Encodings (Base64 & Quoted-Printable)

    public static func decodeTransferEncoding(_ data: Data, encoding: String) -> Data {
        switch encoding {
        case "base64":
            var cleaned = Data()
            cleaned.reserveCapacity(data.count + 4)
            for b in data {
                let isValidBase64 =
                    (b >= 0x41 && b <= 0x5A) // A-Z
                    || (b >= 0x61 && b <= 0x7A) // a-z
                    || (b >= 0x30 && b <= 0x39) // 0-9
                    || b == 0x2B // '+'
                    || b == 0x2F // '/'
                    || b == 0x3D // '='
                if isValidBase64 {
                    cleaned.append(b)
                }
            }
            let rem = cleaned.count % 4
            if rem == 2 {
                cleaned.append(0x3D)
                cleaned.append(0x3D)
            } else if rem == 3 {
                cleaned.append(0x3D)
            } else if rem == 1 {
                cleaned.removeLast()
            }
            return Data(base64Encoded: cleaned, options: .ignoreUnknownCharacters) ?? data
        case "quoted-printable":
            return decodeQuotedPrintableBody(data)
        default:
            return data
        }
    }

    private static func decodeQuotedPrintableHeader(_ input: String) -> Data {
        let bytes = Array(input.utf8)
        var out: [UInt8] = []
        var i = 0
        while i < bytes.count {
            if bytes[i] == 0x5F { // '_' -> space
                out.append(0x20)
                i += 1
            } else if bytes[i] == 0x3D, i + 2 < bytes.count,
                      let hi = hexValue(bytes[i + 1]),
                      let lo = hexValue(bytes[i + 2]) {
                out.append((hi << 4) | lo)
                i += 3
            } else {
                out.append(bytes[i])
                i += 1
            }
        }
        return Data(out)
    }

    public static func decodeQuotedPrintableBody(_ data: Data) -> Data {
        let bytes = Array(data)
        var out: [UInt8] = []
        out.reserveCapacity(bytes.count)
        var i = 0
        while i < bytes.count {
            if bytes[i] == 0x3D { // '='
                if i + 2 < bytes.count && bytes[i + 1] == 0x0D && bytes[i + 2] == 0x0A {
                    i += 3 // Soft line break CRLF
                    continue
                } else if i + 1 < bytes.count && bytes[i + 1] == 0x0A {
                    i += 2 // Soft line break LF
                    continue
                } else if i + 2 < bytes.count,
                          let hi = hexValue(bytes[i + 1]),
                          let lo = hexValue(bytes[i + 2]) {
                    out.append((hi << 4) | lo)
                    i += 3
                    continue
                }
            }
            out.append(bytes[i])
            i += 1
        }
        return Data(out)
    }

    private static func hexValue(_ byte: UInt8) -> UInt8? {
        switch byte {
        case 0x30...0x39: return byte - 0x30
        case 0x41...0x46: return byte - 0x41 + 10
        case 0x61...0x66: return byte - 0x61 + 10
        default: return nil
        }
    }

    // MARK: - Charset Decoding (Full Chinese GB18030/GBK/GB2312/Big5 + Global)

    public static func decodeString(data: Data, charset: String) -> String {
        let normalized = charset
            .trimmingCharacters(in: CharacterSet(charactersIn: "\"' \t\r\n"))
            .lowercased()

        let encoding: String.Encoding
        switch normalized {
        case "utf-8", "utf8", "":
            encoding = .utf8
        case "gb18030", "gbk", "gb2312", "gb_2312", "gb_2312-80", "csgb2312", "x-gbk":
            let cfEnc = CFStringConvertEncodingToNSStringEncoding(
                CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)
            )
            encoding = String.Encoding(rawValue: cfEnc)
        case "big5", "big5-hkscs", "csbig5":
            let cfEnc = CFStringConvertEncodingToNSStringEncoding(
                CFStringEncoding(CFStringEncodings.big5_HKSCS_1999.rawValue)
            )
            encoding = String.Encoding(rawValue: cfEnc)
        case "iso-2022-jp":
            encoding = .iso2022JP
        case "shift_jis", "shift-jis", "sjis":
            encoding = .shiftJIS
        case "euc-jp":
            encoding = .japaneseEUC
        case "iso-8859-1", "latin1", "latin-1":
            encoding = .isoLatin1
        case "windows-1252", "cp1252":
            encoding = .windowsCP1252
        case "utf-16", "utf-16le", "utf-16be":
            encoding = .utf16
        case "us-ascii", "ascii":
            encoding = .ascii
        default:
            let cfEncoding = CFStringConvertIANACharSetNameToEncoding(normalized as CFString)
            if cfEncoding != kCFStringEncodingInvalidId {
                encoding = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(cfEncoding))
            } else {
                encoding = .utf8
            }
        }

        if let str = String(data: data, encoding: encoding) {
            return str
        }
        if let utf8 = String(data: data, encoding: .utf8) {
            return utf8
        }
        let gbEnc = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
            CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)
        ))
        if let gb = String(data: data, encoding: gbEnc) {
            return gb
        }
        return String(data: data, encoding: .isoLatin1) ?? ""
    }

    // MARK: - Address Parsing

    public static func parseAddressList(_ raw: String) -> [EmailAddress] {
        guard !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }

        // Strip parenthesized RFC 5322 comments outside quotes & split on commas outside quotes/angles/comments
        var items: [String] = []
        var current = ""
        var inQuotes = false
        var escaped = false
        var angleDepth = 0
        var commentDepth = 0

        for ch in raw {
            if escaped {
                if commentDepth == 0 {
                    current.append(ch)
                }
                escaped = false
                continue
            }
            if ch == "\\" && (inQuotes || commentDepth > 0) {
                escaped = true
                if commentDepth == 0 {
                    current.append(ch)
                }
                continue
            }
            if commentDepth > 0 {
                if ch == "(" {
                    commentDepth += 1
                } else if ch == ")" {
                    commentDepth -= 1
                }
                continue
            }
            if ch == "\"" {
                inQuotes.toggle()
                current.append(ch)
            } else if ch == "(" && !inQuotes {
                commentDepth += 1
            } else if ch == "<" && !inQuotes {
                angleDepth += 1
                current.append(ch)
            } else if ch == ">" && !inQuotes {
                angleDepth = max(0, angleDepth - 1)
                current.append(ch)
            } else if ch == "," && !inQuotes && angleDepth == 0 {
                items.append(current)
                current = ""
            } else {
                current.append(ch)
            }
        }
        if !current.isEmpty {
            items.append(current)
        }

        var addresses: [EmailAddress] = []
        for item in items {
            let trimmed = item.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }

            if let lt = trimmed.lastIndex(of: "<"), let gt = trimmed.lastIndex(of: ">"), lt < gt {
                let rawNameSegment = String(trimmed[..<lt]).trimmingCharacters(in: .whitespacesAndNewlines)
                let unquotedName = unquoteRFC5322DisplayName(rawNameSegment)
                let email = String(trimmed[trimmed.index(after: lt)..<gt])
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let decodedName = decodeRFC2047(unquotedName)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !email.isEmpty {
                    addresses.append(EmailAddress(name: decodedName.isEmpty ? nil : decodedName, address: email))
                }
            } else if trimmed.contains("@") {
                addresses.append(EmailAddress(name: nil, address: trimmed))
            }
        }
        return addresses
    }

    private static func unquoteRFC5322DisplayName(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("\"") && s.hasSuffix("\"") && s.count >= 2 {
            s = String(s.dropFirst().dropLast())
            var out = ""
            var esc = false
            for ch in s {
                if esc {
                    out.append(ch)
                    esc = false
                } else if ch == "\\" {
                    esc = true
                } else {
                    out.append(ch)
                }
            }
            if esc { out.append("\\") }
            return out
        }
        return s.trimmingCharacters(in: CharacterSet(charactersIn: " \t\"'"))
    }

    // MARK: - RFC 2822 Date Parsing

    public static func parseRFC2822Date(_ raw: String?) -> Date? {
        guard let raw else { return nil }
        // Strip parenthesized timezone comments like "(CST)" or "(UTC)"
        var cleaned = raw.replacingOccurrences(of: #"\([^)]*\)"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        cleaned = cleaned.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)

        let formats = [
            "EEE, d MMM yyyy HH:mm:ss Z",
            "EEE, dd MMM yyyy HH:mm:ss Z",
            "d MMM yyyy HH:mm:ss Z",
            "EEE, d MMM yyyy HH:mm Z",
            "EEE, d MMM yyyy HH:mm:ss zzz",
            "d MMM yyyy HH:mm:ss zzz",
            "yyyy-MM-dd'T'HH:mm:ssZ",
            "yyyy-MM-dd HH:mm:ss Z"
        ]

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        for fmt in formats {
            formatter.dateFormat = fmt
            if let date = formatter.date(from: cleaned) {
                return date
            }
        }
        return nil
    }

    // MARK: - Helpers

    public static func stripHTML(_ html: String) -> String {
        var text = html
        // Remove Outlook MSO conditional comments & standard HTML comments first (#11)
        text = text.replacingOccurrences(of: #"(?is)<!--\[if[^\]]*\]>.*?<!\[endif\]-->"#, with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: #"(?is)<!--.*?-->"#, with: " ", options: .regularExpression)
        // Remove non-content blocks (head/title/script/style/noscript/xml)
        text = text.replacingOccurrences(of: #"(?is)<(head|title|script|style|noscript|xml)[^>]*>.*?</\1>"#, with: " ", options: .regularExpression)
        // Remove common hidden preheader/spacer elements (`display:none` / `max-height:0`)
        text = text.replacingOccurrences(
            of: #"(?is)<(div|span|p|td)[^>]*style\s*=\s*["'][^"']*(?:display\s*:\s*none|max-height\s*:\s*0(?:px)?\s*;|visibility\s*:\s*hidden)[^"']*["'][^>]*>.*?</\1>"#,
            with: " ",
            options: .regularExpression
        )
        text = text.replacingOccurrences(of: #"(?i)<(br|p|div|li|tr)[^>]*>"#, with: "\n", options: .regularExpression)
        text = text.replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
        text = decodeHTMLEntities(text)
        return text
    }

    public static func decodeHTMLEntities(_ input: String) -> String {
        guard input.contains("&") else { return input }
        var text = input
            .replacingOccurrences(of: "&nbsp;", with: " ", options: .caseInsensitive)
            .replacingOccurrences(of: "&zwnj;", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "&zwj;", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "&shy;", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "&amp;", with: "&", options: .caseInsensitive)
            .replacingOccurrences(of: "&lt;", with: "<", options: .caseInsensitive)
            .replacingOccurrences(of: "&gt;", with: ">", options: .caseInsensitive)
            .replacingOccurrences(of: "&quot;", with: "\"", options: .caseInsensitive)
            .replacingOccurrences(of: "&apos;", with: "'", options: .caseInsensitive)
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&mdash;", with: "—", options: .caseInsensitive)
            .replacingOccurrences(of: "&ndash;", with: "–", options: .caseInsensitive)
            .replacingOccurrences(of: "&hellip;", with: "…", options: .caseInsensitive)
            .replacingOccurrences(of: "&ldquo;", with: "“", options: .caseInsensitive)
            .replacingOccurrences(of: "&rdquo;", with: "”", options: .caseInsensitive)
            .replacingOccurrences(of: "&lsquo;", with: "‘", options: .caseInsensitive)
            .replacingOccurrences(of: "&rsquo;", with: "’", options: .caseInsensitive)
            .replacingOccurrences(of: "&copy;", with: "©", options: .caseInsensitive)

        // Decode numeric entities (&#847;, &#x200c;, &#160;, etc.)
        if let regex = try? NSRegularExpression(pattern: #"&#(?:x([0-9a-fA-F]{1,6})|(\d{1,7}));"#) {
            let ns = text as NSString
            let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
            if !matches.isEmpty {
                var mutable = text
                for m in matches.reversed() {
                    let codePoint: UInt32?
                    if m.range(at: 1).location != NSNotFound {
                        codePoint = UInt32(ns.substring(with: m.range(at: 1)), radix: 16)
                    } else if m.range(at: 2).location != NSNotFound {
                        codePoint = UInt32(ns.substring(with: m.range(at: 2)), radix: 10)
                    } else {
                        codePoint = nil
                    }
                    guard let cp = codePoint, let range = Range(m.range, in: mutable) else { continue }
                    // Strip invisible formatting/preheader filler codepoints (#11)
                    if cp == 0x00A0 || cp == 0x2007 || cp == 0x202F {
                        mutable.replaceSubrange(range, with: " ")
                    } else if cp == 0x034F || cp == 0x00AD || cp == 0xFEFF || (cp >= 0x200B && cp <= 0x200F) || (cp >= 0x2060 && cp <= 0x2064) {
                        mutable.replaceSubrange(range, with: "")
                    } else if let scalar = UnicodeScalar(cp) {
                        mutable.replaceSubrange(range, with: String(scalar))
                    }
                }
                text = mutable
            }
        }
        return text
    }

    public static func makeSnippet(from text: String, maxLength: Int = 180) -> String {
        var cleaned = text
        // If raw HTML tags or MSO comments appear in a snippet/plain part, strip them cleanly (#11)
        if cleaned.contains("<!--") || cleaned.contains("<![") || cleaned.range(of: #"(?i)</?(?:div|span|p|br|table|tr|td|style|head|html|body|a|img)\b"#, options: .regularExpression) != nil {
            cleaned = stripHTML(cleaned)
        }
        if cleaned.contains("[if ") && cleaned.contains("[endif]") {
            cleaned = cleaned.replacingOccurrences(of: #"(?i)\[if\s+[^\]]*\]>.*?<!\[endif\]"#, with: " ", options: .regularExpression)
        }
        if cleaned.contains("&") {
            cleaned = decodeHTMLEntities(cleaned)
        }
        // Strip invisible Unicode preheader padding characters (U+200B..U+200F, U+034F, U+00AD, U+FEFF, U+2060)
        cleaned = cleaned.replacingOccurrences(
            of: #"[\u{034F}\u{00AD}\u{FEFF}\u{200B}-\u{200F}\u{2060}-\u{2064}]+"#,
            with: "",
            options: .regularExpression
        )
        // Strip long tracking/redirect URLs (e.g. `(<https://click.example.com/...>)` or bare URLs > 36 chars)
        cleaned = cleaned.replacingOccurrences(
            of: #"[\(\[<]*https?://[^\s\)\]>]{36,}[\)\]>]*"#,
            with: " ",
            options: .regularExpression
        )
        let collapsed = cleaned
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if collapsed.count <= maxLength {
            return collapsed
        }
        let idx = collapsed.index(collapsed.startIndex, offsetBy: maxLength)
        return String(collapsed[..<idx]) + "…"
    }

    private static func inferImageMimeIfNeeded(mimeType: String, filename: String?) -> String {
        guard mimeType == "application/octet-stream" || mimeType.isEmpty,
              let filename else {
            return mimeType
        }
        let ext = (filename as NSString).pathExtension.lowercased()
        switch ext {
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "gif": return "image/gif"
        case "webp": return "image/webp"
        case "svg": return "image/svg+xml"
        default: return mimeType
        }
    }

    private static func defaultExtension(for mimeType: String) -> String {
        switch mimeType {
        case "image/png": return "png"
        case "image/jpeg": return "jpg"
        case "image/gif": return "gif"
        case "application/pdf": return "pdf"
        case "application/zip": return "zip"
        default: return "bin"
        }
    }
}
