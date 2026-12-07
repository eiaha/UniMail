import Foundation

public enum SMTPError: LocalizedError {
    case unexpectedReply(expected: Int, actual: String)
    case authenticationFailed(String)
    case sendFailed(String)

    public var errorDescription: String? {
        switch self {
        case .unexpectedReply(_, let actual):
            return "SMTP 服务器返回异常响应：\(actual)"
        case .authenticationFailed(let msg):
            return "SMTP 发信认证失败（请检查邮箱授权码/密码及发信权限）：\(msg)"
        case .sendFailed(let msg):
            return "邮件发送失败：\(msg)"
        }
    }
}

/// Pure-Swift async RFC 5321 SMTP client supporting SSL/TLS (465) and STARTTLS (587),
/// AUTH PLAIN & AUTH LOGIN auto-negotiation, and RFC 5322 MIME construction.
public actor SMTPClient {
    private let transport: MailTransport
    private let security: SecurityMode

    public init(host: String, port: Int, security: SecurityMode, timeout: TimeInterval = 20) {
        self.transport = AsyncSocketTransport(host: host, port: port, security: security, timeoutSeconds: timeout)
        self.security = security
    }

    public init(transport: MailTransport, security: SecurityMode = .implicitTLS) {
        self.transport = transport
        self.security = security
    }

    public func connectAndAuthenticate(username: String, password: String) async throws {
        try await transport.connect()
        let greeting = try await readReply()
        guard greeting.code == 220 else {
            throw SMTPError.unexpectedReply(expected: 220, actual: greeting.text)
        }

        var ehlo = try await sendEHLO()
        if security == .startTLS {
            let startResp = try await sendCommand("STARTTLS")
            guard startResp.code == 220 else {
                throw SMTPError.unexpectedReply(expected: 220, actual: startResp.text)
            }
            try await transport.upgradeToTLS()
            ehlo = try await sendEHLO()
        }

        let upperCaps = ehlo.text.uppercased()
        if upperCaps.contains("AUTH") && upperCaps.contains("PLAIN") {
            try await authPlain(username: username, password: password)
        } else {
            try await authLogin(username: username, password: password)
        }
    }

    /// Connects and authenticates via SASL XOAUTH2 (Outlook / Office 365 / Gmail OAuth 2.0).
    public func connectAndAuthenticateXOAuth2(username: String, accessToken: String) async throws {
        try await transport.connect()
        let greeting = try await readReply()
        guard greeting.code == 220 else {
            throw SMTPError.unexpectedReply(expected: 220, actual: greeting.text)
        }

        _ = try await sendEHLO()
        if security == .startTLS {
            let startResp = try await sendCommand("STARTTLS")
            guard startResp.code == 220 else {
                throw SMTPError.unexpectedReply(expected: 220, actual: startResp.text)
            }
            try await transport.upgradeToTLS()
            _ = try await sendEHLO()
        }

        let sasl = XOAuth2.saslInitialResponse(username: username, accessToken: accessToken)
        let resp = try await sendCommand("AUTH XOAUTH2 \(sasl)")
        if resp.code == 235 {
            return
        }
        if resp.code == 334 {
            // Decode base64 XOAUTH2 error challenge and acknowledge with empty line to receive final reply cleanly
            let challengePayload = resp.text.count > 4 ? String(resp.text.dropFirst(4)) : ""
            let decoded = XOAuth2.decodeChallenge(challengePayload)
            let errResp = try await sendCommand("")
            if let decoded {
                throw SMTPError.authenticationFailed("XOAUTH2 发信认证被拒绝（\(decoded)）：\(errResp.text)")
            }
            throw SMTPError.authenticationFailed("XOAUTH2 发信认证被拒绝：\(errResp.text)")
        }
        throw SMTPError.authenticationFailed("XOAUTH2 发信认证失败：\(resp.text)")
    }

    private static func sanitizeSMTPAddress(_ addr: String) -> String {
        addr.replacingOccurrences(of: "\r", with: "")
            .replacingOccurrences(of: "\n", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public func send(from: EmailAddress, message: OutgoingMessage) async throws -> Data {
        let rawMIME = MIMEBuilder.build(from: from, message: message)

        let safeFrom = Self.sanitizeSMTPAddress(from.address)
        let mailFromResp = try await sendCommand("MAIL FROM:<\(safeFrom)>")
        guard mailFromResp.code == 250 else {
            throw SMTPError.sendFailed(mailFromResp.text)
        }

        let allRecipients = message.to + message.cc + message.bcc
        guard !allRecipients.isEmpty else {
            throw SMTPError.sendFailed("至少需要填写一位收件人")
        }

        for rcpt in allRecipients {
            let safeRcpt = Self.sanitizeSMTPAddress(rcpt.address)
            let rcptResp = try await sendCommand("RCPT TO:<\(safeRcpt)>")
            guard rcptResp.code == 250 || rcptResp.code == 251 else {
                throw SMTPError.sendFailed("收件人 \(safeRcpt) 被拒绝：\(rcptResp.text)")
            }
        }

        let dataResp = try await sendCommand("DATA")
        guard dataResp.code == 354 else {
            throw SMTPError.sendFailed(dataResp.text)
        }

        let stuffed = Self.dotStuff(rawMIME)
        try await transport.write(stuffed)
        let endsWithCRLF = stuffed.count >= 2 && stuffed[stuffed.count - 2] == 0x0D && stuffed[stuffed.count - 1] == 0x0A
        try await transport.write(Data((endsWithCRLF ? ".\r\n" : "\r\n.\r\n").utf8))

        let finishResp = try await readReply()
        guard finishResp.code == 250 else {
            throw SMTPError.sendFailed(finishResp.text)
        }
        return rawMIME
    }

    public func quit() async {
        _ = try? await sendCommand("QUIT")
        await transport.close()
    }

    // MARK: - Private SMTP Helpers

    private func sendEHLO() async throws -> (code: Int, text: String) {
        let resp = try await sendCommand("EHLO unimail.local")
        guard resp.code == 250 else {
            throw SMTPError.unexpectedReply(expected: 250, actual: resp.text)
        }
        return resp
    }

    private func authPlain(username: String, password: String) async throws {
        let payload = "\0\(username)\0\(password)"
        let b64 = Data(payload.utf8).base64EncodedString()
        let resp = try await sendCommand("AUTH PLAIN \(b64)")
        if resp.code == 235 {
            return
        }
        // Fallback to AUTH LOGIN if server prefers it
        try await authLogin(username: username, password: password)
    }

    private func authLogin(username: String, password: String) async throws {
        let r1 = try await sendCommand("AUTH LOGIN")
        guard r1.code == 334 else {
            throw SMTPError.authenticationFailed(r1.text)
        }
        let r2 = try await sendCommand(Data(username.utf8).base64EncodedString())
        guard r2.code == 334 else {
            throw SMTPError.authenticationFailed(r2.text)
        }
        let r3 = try await sendCommand(Data(password.utf8).base64EncodedString())
        guard r3.code == 235 else {
            throw SMTPError.authenticationFailed(r3.text)
        }
    }

    private func sendCommand(_ command: String) async throws -> (code: Int, text: String) {
        try await transport.writeLine(command)
        return try await readReply()
    }

    private func readReply() async throws -> (code: Int, text: String) {
        var lines: [String] = []
        var statusCode = 0

        while true {
            let line = try await transport.readLine()
            lines.append(line)
            if line.count >= 3, let code = Int(line.prefix(3)) {
                statusCode = code
                if line.count == 3 || line[line.index(line.startIndex, offsetBy: 3)] == " " {
                    break
                }
            } else {
                break
            }
        }
        return (statusCode, lines.joined(separator: "\n"))
    }

    /// RFC 5321 Section 4.5.2 transparency dot-stuffing (byte-safe for any encoding).
    public static func dotStuff(_ data: Data) -> Data {
        var out = Data()
        out.reserveCapacity(data.count + 64)
        var atLineStart = true
        var i = data.startIndex
        while i < data.endIndex {
            let b = data[i]
            if b == 0x0D { // \r
                out.append(0x0D)
                out.append(0x0A)
                let next = data.index(after: i)
                if next < data.endIndex && data[next] == 0x0A {
                    i = data.index(after: next)
                } else {
                    i = next
                }
                atLineStart = true
            } else if b == 0x0A { // lone \n
                out.append(0x0D)
                out.append(0x0A)
                i = data.index(after: i)
                atLineStart = true
            } else {
                if atLineStart && b == 0x2E { // '.'
                    out.append(0x2E)
                }
                out.append(b)
                atLineStart = false
                i = data.index(after: i)
            }
        }
        return out
    }
}

/// Builds standards-compliant RFC 5322 + MIME messages for outgoing email.
public enum MIMEBuilder {
    private static func stripHeaderCRLF(_ value: String) -> String {
        value.replacingOccurrences(of: "\r", with: "")
            .replacingOccurrences(of: "\n", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func build(from: EmailAddress, message: OutgoingMessage) -> Data {
        let effectiveFrom: EmailAddress
        if let alias = message.fromAliasAddress?.trimmingCharacters(in: .whitespacesAndNewlines),
           alias.contains("@") {
            effectiveFrom = EmailAddress(name: from.name, address: alias)
        } else {
            effectiveFrom = from
        }

        let domain = effectiveFrom.address.split(separator: "@").last.map(String.init) ?? "unimail.local"
        let msgId = "<\(UUID().uuidString.lowercased())@\(domain)>"

        let dateFormatter = DateFormatter()
        dateFormatter.locale = Locale(identifier: "en_US_POSIX")
        dateFormatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss Z"
        let dateStr = dateFormatter.string(from: Date())

        let toHeaderValue = message.to.isEmpty
            ? "undisclosed-recipients:;"
            : message.to.map(formatAddress).joined(separator: ", ")

        var headers: [String] = [
            "From: \(formatAddress(effectiveFrom))",
            "To: \(toHeaderValue)",
            "Subject: \(encodeRFC2047(message.subject))",
            "Date: \(dateStr)",
            "Message-ID: \(msgId)",
            "MIME-Version: 1.0",
            "X-Mailer: UniMail macOS \(UniMailVersion.current)"
        ]

        if let replyTo = message.replyTo, !replyTo.address.isEmpty {
            headers.append("Reply-To: \(formatAddress(replyTo))")
        }
        if !message.cc.isEmpty {
            headers.append("Cc: \(message.cc.map(formatAddress).joined(separator: ", "))")
        }
        if let inReplyTo = message.inReplyTo, !inReplyTo.isEmpty {
            headers.append("In-Reply-To: \(stripHeaderCRLF(inReplyTo))")
        }
        if let references = message.references, !references.isEmpty {
            headers.append("References: \(stripHeaderCRLF(references))")
        }
        switch message.priority {
        case .high:
            headers.append("X-Priority: 1 (Highest)")
            headers.append("Importance: High")
        case .low:
            headers.append("X-Priority: 5 (Lowest)")
            headers.append("Importance: Low")
        case .normal:
            break
        }
        if message.requestReadReceipt {
            let safeFrom = stripHeaderCRLF(effectiveFrom.address)
            headers.append("Disposition-Notification-To: <\(safeFrom)>")
            headers.append("Return-Receipt-To: <\(safeFrom)>")
        }

        let inlineAtts = message.attachments.filter { $0.isInline && $0.contentId != nil }
        let regularAtts = message.attachments.filter { !($0.isInline && $0.contentId != nil) }

        func buildBodyPart(html: String?) -> (contentTypeHeader: String, bodyContent: String) {
            guard let html, !html.isEmpty else {
                return (
                    "Content-Type: text/plain; charset=utf-8\r\nContent-Transfer-Encoding: base64",
                    chunkedBase64(Data(message.textBody.utf8)) + "\r\n"
                )
            }

            let htmlPart: (header: String, body: String)
            if inlineAtts.isEmpty {
                htmlPart = (
                    "Content-Type: text/html; charset=utf-8\r\nContent-Transfer-Encoding: base64",
                    chunkedBase64(Data(html.utf8)) + "\r\n"
                )
            } else {
                let relBoundary = "=_UniMail_Rel_\(UUID().uuidString.prefix(12))"
                var rel = "--\(relBoundary)\r\n"
                rel += "Content-Type: text/html; charset=utf-8\r\n"
                rel += "Content-Transfer-Encoding: base64\r\n\r\n"
                rel += chunkedBase64(Data(html.utf8)) + "\r\n"
                for att in inlineAtts {
                    let encodedName = encodeRFC2047(att.filename)
                    let cid = stripHeaderCRLF(att.contentId ?? UUID().uuidString)
                    rel += "--\(relBoundary)\r\n"
                    rel += "Content-Type: \(att.mimeType); name=\"\(encodedName)\"\r\n"
                    rel += "Content-ID: <\(cid)>\r\n"
                    rel += "Content-Disposition: inline; filename=\"\(encodedName)\"\r\n"
                    rel += "Content-Transfer-Encoding: base64\r\n\r\n"
                    rel += chunkedBase64(att.data) + "\r\n"
                }
                rel += "--\(relBoundary)--\r\n"
                htmlPart = ("Content-Type: multipart/related; boundary=\"\(relBoundary)\"", rel)
            }

            let altBoundary = "=_UniMail_Alt_\(UUID().uuidString.prefix(12))"
            var alt = "--\(altBoundary)\r\n"
            alt += "Content-Type: text/plain; charset=utf-8\r\n"
            alt += "Content-Transfer-Encoding: base64\r\n\r\n"
            alt += chunkedBase64(Data(message.textBody.utf8)) + "\r\n"
            alt += "--\(altBoundary)\r\n"
            alt += htmlPart.header + "\r\n\r\n"
            alt += htmlPart.body
            alt += "--\(altBoundary)--\r\n"
            return ("Content-Type: multipart/alternative; boundary=\"\(altBoundary)\"", alt)
        }

        let mainPart = buildBodyPart(html: message.htmlBody)
        if regularAtts.isEmpty {
            headers.append(mainPart.contentTypeHeader)
            return Data((headers.joined(separator: "\r\n") + "\r\n\r\n" + mainPart.bodyContent).utf8)
        }

        let mixBoundary = "=_UniMail_Mix_\(UUID().uuidString.prefix(12))"
        headers.append("Content-Type: multipart/mixed; boundary=\"\(mixBoundary)\"")
        var body = headers.joined(separator: "\r\n") + "\r\n\r\n"
        body += "--\(mixBoundary)\r\n"
        body += mainPart.contentTypeHeader + "\r\n\r\n"
        body += mainPart.bodyContent

        for att in regularAtts {
            let encodedName = encodeRFC2047(att.filename)
            body += "--\(mixBoundary)\r\n"
            body += "Content-Type: \(att.mimeType); name=\"\(encodedName)\"\r\n"
            body += "Content-Disposition: attachment; filename=\"\(encodedName)\"\r\n"
            body += "Content-Transfer-Encoding: base64\r\n\r\n"
            body += chunkedBase64(att.data) + "\r\n"
        }

        body += "--\(mixBoundary)--\r\n"
        return Data(body.utf8)
    }

    public static func encodeRFC2047(_ text: String) -> String {
        let clean = stripHeaderCRLF(text)
        if clean.allSatisfy({ $0.isASCII && $0.asciiValue.map({ $0 >= 32 && $0 <= 126 }) == true }) {
            return clean
        }
        // RFC 2047 Section 2: each encoded-word must be <= 75 characters.
        // "=?UTF-8?B?" (10) + base64 (<= 60 chars, i.e. <= 45 UTF-8 bytes) + "?=" (2) = 72 <= 75.
        let maxBytesPerWord = 45
        var words: [String] = []
        var chunkBytes: [UInt8] = []
        chunkBytes.reserveCapacity(maxBytesPerWord)

        for scalar in clean.unicodeScalars {
            let scalarBytes = Array(String(scalar).utf8)
            if !chunkBytes.isEmpty && chunkBytes.count + scalarBytes.count > maxBytesPerWord {
                let b64 = Data(chunkBytes).base64EncodedString()
                words.append("=?UTF-8?B?\(b64)?=")
                chunkBytes.removeAll(keepingCapacity: true)
            }
            chunkBytes.append(contentsOf: scalarBytes)
        }
        if !chunkBytes.isEmpty {
            let b64 = Data(chunkBytes).base64EncodedString()
            words.append("=?UTF-8?B?\(b64)?=")
        }
        return words.joined(separator: "\r\n ")
    }

    private static func formatAddress(_ addr: EmailAddress) -> String {
        let safeAddr = stripHeaderCRLF(addr.address)
        if let rawName = addr.name {
            let cleanName = stripHeaderCRLF(rawName)
            if !cleanName.isEmpty {
                let isPrintableASCII = cleanName.allSatisfy {
                    $0.isASCII && $0.asciiValue.map({ $0 >= 32 && $0 <= 126 }) == true
                }
                if isPrintableASCII {
                    let specials = CharacterSet(charactersIn: "()<>@,;:\\\".[]")
                    if cleanName.rangeOfCharacter(from: specials) != nil {
                        let escaped = cleanName
                            .replacingOccurrences(of: "\\", with: "\\\\")
                            .replacingOccurrences(of: "\"", with: "\\\"")
                        return "\"\(escaped)\" <\(safeAddr)>"
                    }
                    return "\(cleanName) <\(safeAddr)>"
                }
                return "\(encodeRFC2047(cleanName)) <\(safeAddr)>"
            }
        }
        return safeAddr
    }

    private static func chunkedBase64(_ data: Data) -> String {
        data.base64EncodedString(options: [.lineLength76Characters, .endLineWithCarriageReturn, .endLineWithLineFeed])
    }

    /// Exports an existing `MailMessage` (including HTML/text bodies and attachments) as a standards-compliant `.eml` file.
    public static func exportEML(for message: MailMessage) -> Data {
        let outgoingAttachments = message.attachments.compactMap { att -> OutgoingAttachment? in
            guard !att.isInline, let data = att.data else { return nil }
            return OutgoingAttachment(filename: att.filename, mimeType: att.mimeType, data: data)
        }
        let draft = OutgoingMessage(
            fromAccountId: message.accountId,
            to: message.to.isEmpty ? [EmailAddress(address: "undisclosed-recipients@unimail.local")] : message.to,
            cc: message.cc,
            subject: message.subject,
            textBody: message.textBody ?? MIMEParser.stripHTML(message.htmlBody ?? message.snippet),
            htmlBody: message.htmlBody,
            inReplyTo: message.inReplyTo,
            references: message.references,
            attachments: outgoingAttachments
        )
        return build(from: message.from, message: draft)
    }
}
