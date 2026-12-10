import Foundation

public enum IMAPError: LocalizedError {
    case greetingFailed(String)
    case commandFailed(command: String, response: String)
    case authenticationFailed(String)
    case unsafeLoginRequired(String)
    case protocolError(String)

    public var errorDescription: String? {
        switch self {
        case .greetingFailed(let msg):
            return "IMAP 服务器握手失败：\(msg)"
        case .authenticationFailed(let msg):
            let lower = msg.lowercased()
            if lower.contains("user is authenticated but not connected") {
                return "Outlook / Microsoft 365 服务器临时拒绝连接（\(msg)），请稍后重试；若持续出现请在账号设置中重新进行 Microsoft OAuth 授权并确认邮箱已启用 IMAP。"
            }
            if lower.contains("xoauth2") {
                return "OAuth 2.0 认证失败（请在账号设置中重新授权登录）：\(msg)"
            }
            return "IMAP 登录验证失败（请确认是否开启了 IMAP 服务并使用授权码/专用密码）：\(msg)"
        case .unsafeLoginRequired(let msg):
            return "邮箱服务器拒绝访问（需要客户端 ID 声明）：\(msg)"
        case .commandFailed(let cmd, let resp):
            return "IMAP 指令 \(cmd) 执行失败：\(resp)"
        case .protocolError(let msg):
            return "IMAP 协议解析错误：\(msg)"
        }
    }
}

public struct IMAPMailboxInfo: Sendable, Hashable {
    public let rawName: String
    public let decodedName: String
    public let delimiter: String
    public let attributes: [String]
    public let role: FolderRole
    public let isSelectable: Bool
}

public struct IMAPSelectStatus: Sendable {
    public let exists: Int
    public let uidValidity: UInt32
    public let uidNext: UInt32
}

public struct IMAPFetchedMessage: Sendable {
    public let uid: UInt32
    public let flags: Set<String>
    public let size: Int
    public let rawData: Data

    public var isRead: Bool { flags.contains("\\seen") }
    public var isStarred: Bool { flags.contains("\\flagged") }
}

struct IMAPResponseItem: Sendable {
    let line: String
    let literals: [Data]
}

/// Pure-Swift async IMAP4rev1 client with built-in RFC 2971 IMAP ID support
/// (essential for NetEase 163/126/Yeah), Modified UTF-7 folder decoding,
/// and robust literal-aware response parsing.
public actor IMAPClient {
    private let transport: MailTransport
    private let security: SecurityMode
    private var tagCounter = 0
    private var idSent = false
    private var capabilities: Set<String> = []

    public init(host: String, port: Int, security: SecurityMode, timeout: TimeInterval = 20) {
        self.transport = AsyncSocketTransport(host: host, port: port, security: security, timeoutSeconds: timeout)
        self.security = security
    }

    public init(transport: MailTransport, security: SecurityMode = .implicitTLS) {
        self.transport = transport
        self.security = security
    }

    // MARK: - Connection Lifecycle

    public func connect() async throws {
        try await transport.connect()
        let greeting = try await transport.readLine()
        guard greeting.uppercased().hasPrefix("* OK") || greeting.uppercased().hasPrefix("* PREAUTH") else {
            throw IMAPError.greetingFailed(greeting)
        }
        recordCapabilities(from: greeting)
        if security == .startTLS {
            _ = try await sendCommand("STARTTLS")
            try await transport.upgradeToTLS()
            capabilities.removeAll()
        }
    }

    public func login(username: String, password: String, sendIMAPID: Bool = false) async throws {
        let cmd = "LOGIN \(Self.quote(username)) \(Self.quote(password))"
        do {
            _ = try await sendCommand(cmd, redactedName: "LOGIN")
        } catch IMAPError.commandFailed(_, let response) {
            throw IMAPError.authenticationFailed(response)
        }

        if sendIMAPID {
            try await sendClientID()
        }
    }

    /// Authenticates via SASL XOAUTH2 (required by Microsoft Outlook/Office 365 and Gmail OAuth 2.0).
    public func authenticateXOAuth2(username: String, accessToken: String, sendIMAPID: Bool = false) async throws {
        tagCounter += 1
        let tag = String(format: "A%04d", tagCounter)
        let sasl = XOAuth2.saslInitialResponse(username: username, accessToken: accessToken)
        try await transport.writeLine("\(tag) AUTHENTICATE XOAUTH2 \(sasl)")

        var decodedChallenge: String? = nil
        while true {
            let line = try await transport.readLine()
            if line.hasPrefix("+") {
                // Server returned an XOAUTH2 JSON error challenge; decode it for diagnostics and acknowledge with empty line
                let payload = String(line.dropFirst()).trimmingCharacters(in: .whitespaces)
                if let info = XOAuth2.decodeChallenge(payload) {
                    decodedChallenge = info
                }
                try await transport.writeLine("")
            } else if line.hasPrefix("\(tag) ") {
                recordCapabilities(from: line)
                let status = String(line.dropFirst(tag.count + 1))
                if status.uppercased().hasPrefix("OK") {
                    break
                } else {
                    if let decodedChallenge {
                        throw IMAPError.authenticationFailed("XOAUTH2 认证被拒绝（\(decodedChallenge)）：\(status)")
                    }
                    throw IMAPError.authenticationFailed("XOAUTH2 认证被拒绝：\(status)")
                }
            } else {
                recordCapabilities(from: line)
            }
        }

        if sendIMAPID {
            try await sendClientID()
        }
    }

    /// Sends RFC 2971 IMAP ID command required by NetEase (163/126/Yeah) servers.
    public func sendClientID() async throws {
        guard !idSent else { return }
        // Some servers don't implement ID; ignore BAD/NO quietly if unsupported.
        _ = try? await sendCommand(
            #"ID ("name" "UniMail" "version" "\#(UniMailVersion.current)" "vendor" "UniMail" "support-email" "support@unimail.local")"#
        )
        idSent = true
    }

    public func logout() async {
        _ = try? await sendCommand("LOGOUT")
        await transport.close()
    }

    // MARK: - Mailbox Discovery

    public func listMailboxes() async throws -> [IMAPMailboxInfo] {
        let responses = try await sendCommand(#"LIST "" "*""#)
        var results: [IMAPMailboxInfo] = []

        for item in responses {
            if let info = Self.parseListLine(item.line, literals: item.literals) {
                if info.isSelectable {
                    results.append(info)
                }
            }
        }
        return results
    }

    public func select(mailbox: String) async throws -> IMAPSelectStatus {
        return try await openMailbox(command: "SELECT", mailbox: mailbox)
    }

    /// Opens a mailbox in strict RFC 3501 READ-ONLY mode (`EXAMINE`) so sync, IDLE, and body fetches
    /// can NEVER flip `\Seen` or mutate any permanent flags on the IMAP server.
    public func examine(mailbox: String) async throws -> IMAPSelectStatus {
        return try await openMailbox(command: "EXAMINE", mailbox: mailbox)
    }

    private func openMailbox(command: String, mailbox: String) async throws -> IMAPSelectStatus {
        let encoded = Self.quote(mailbox)
        let responses: [IMAPResponseItem]
        do {
            responses = try await sendCommand("\(command) \(encoded)")
        } catch IMAPError.commandFailed(_, let resp) {
            // Auto-recover from NetEase "Unsafe Login" by sending IMAP ID and retrying once!
            if resp.localizedCaseInsensitiveContains("unsafe") && !idSent {
                try await sendClientID()
                responses = try await sendCommand("\(command) \(encoded)")
            } else {
                throw IMAPError.commandFailed(command: "\(command) \(mailbox)", response: resp)
            }
        }

        var exists = 0
        var uidValidity: UInt32 = 0
        var uidNext: UInt32 = 0

        for item in responses {
            let line = item.line
            if let match = line.firstMatch(of: /(?i)\*\s+(\d+)\s+EXISTS/) {
                exists = Int(match.1) ?? exists
            }
            if let match = line.firstMatch(of: /(?i)UIDVALIDITY\s+(\d+)/) {
                uidValidity = UInt32(match.1) ?? uidValidity
            }
            if let match = line.firstMatch(of: /(?i)UIDNEXT\s+(\d+)/) {
                uidNext = UInt32(match.1) ?? uidNext
            }
        }
        return IMAPSelectStatus(exists: exists, uidValidity: uidValidity, uidNext: uidNext)
    }

    // MARK: - Message Search & Fetch

    public func searchAllUIDs(afterUID: UInt32 = 0) async throws -> [UInt32] {
        let cmd = afterUID > 0 ? "UID SEARCH UID \(afterUID + 1):*" : "UID SEARCH ALL"
        let responses = try await sendCommand(cmd)
        var uids: [UInt32] = []

        for item in responses {
            let upper = item.line.uppercased()
            if upper.hasPrefix("* SEARCH") {
                let parts = item.line.split(whereSeparator: \.isWhitespace).dropFirst(2)
                for p in parts {
                    if let uid = UInt32(p), uid > afterUID {
                        uids.append(uid)
                    }
                }
            }
        }
        return uids.sorted()
    }

    /// Searches UIDs strictly older than `beforeUID` (for "Load older emails" pagination).
    public func searchOlderUIDs(beforeUID: UInt32) async throws -> [UInt32] {
        guard beforeUID > 1 else { return [] }
        let cmd = "UID SEARCH UID 1:\(beforeUID - 1)"
        let responses = try await sendCommand(cmd)
        var uids: [UInt32] = []

        for item in responses {
            let upper = item.line.uppercased()
            if upper.hasPrefix("* SEARCH") {
                let parts = item.line.split(whereSeparator: \.isWhitespace).dropFirst(2)
                for p in parts {
                    if let uid = UInt32(p), uid < beforeUID {
                        uids.append(uid)
                    }
                }
            }
        }
        return uids.sorted()
    }

    /// Fetches lightweight UID + FLAGS across a UID range to reconcile remote read/star/delete changes.
    public func fetchFlags(from minUID: UInt32, to maxUID: UInt32) async throws -> [UInt32: (isRead: Bool, isStarred: Bool)] {
        guard minUID > 0, maxUID >= minUID else { return [:] }
        let cmd = "UID FETCH \(minUID):\(maxUID) (UID FLAGS)"
        let responses = try await sendCommand(cmd)
        var result: [UInt32: (isRead: Bool, isStarred: Bool)] = [:]
        for item in responses {
            let line = item.line
            guard line.hasPrefix("* "), line.localizedCaseInsensitiveContains("FETCH") else { continue }
            guard let uidMatch = line.firstMatch(of: /(?i)UID\s+(\d+)/),
                  let uid = UInt32(uidMatch.1) else {
                continue
            }
            var flags = Set<String>()
            if let flagsMatch = line.firstMatch(of: /(?i)FLAGS\s*\(([^)]*)\)/) {
                for token in flagsMatch.1.split(whereSeparator: \.isWhitespace) {
                    flags.insert(String(token).lowercased())
                }
            }
            let isRead = flags.contains("\\seen")
            let isStarred = flags.contains("\\flagged")
            result[uid] = (isRead, isStarred)
        }
        return result
    }

    /// Fetches message headers + flags + size for a list of UIDs (fast initial sync).
    public func fetchHeaders(uids: [UInt32]) async throws -> [IMAPFetchedMessage] {
        guard !uids.isEmpty else { return [] }
        let uidSet = uids.map(String.init).joined(separator: ",")
        let cmd = "UID FETCH \(uidSet) (UID FLAGS RFC822.SIZE BODY.PEEK[HEADER.FIELDS (FROM TO CC SUBJECT DATE MESSAGE-ID IN-REPLY-TO REFERENCES CONTENT-TYPE)])"
        let responses = try await sendCommand(cmd)
        return Self.parseFetchResponses(responses)
    }

    /// Fetches full RFC 822 raw message data (body + attachments) for a single UID.
    public func fetchFullMessage(uid: UInt32) async throws -> IMAPFetchedMessage? {
        guard uid > 0 else { return nil }
        let cmd = "UID FETCH \(uid) (UID FLAGS RFC822.SIZE BODY.PEEK[])"
        let responses = try await sendCommand(cmd)
        return Self.parseFetchResponses(responses).first(where: { $0.uid == uid && !$0.rawData.isEmpty })
    }

    // MARK: - Flags & Mutations

    public func setSeen(uid: UInt32, isRead: Bool) async throws {
        guard uid > 0 else { return }
        let op = isRead ? "+FLAGS.SILENT" : "-FLAGS.SILENT"
        _ = try await sendCommand("UID STORE \(uid) \(op) (\\Seen)")
    }

    public func setSeen(uids: [UInt32], isRead: Bool) async throws {
        let validUIDs = uids.filter { $0 > 0 }
        guard !validUIDs.isEmpty else { return }
        let uidSet = validUIDs.map(String.init).joined(separator: ",")
        let op = isRead ? "+FLAGS.SILENT" : "-FLAGS.SILENT"
        _ = try await sendCommand("UID STORE \(uidSet) \(op) (\\Seen)")
    }

    public func setFlagged(uid: UInt32, isStarred: Bool) async throws {
        guard uid > 0 else { return }
        let op = isStarred ? "+FLAGS.SILENT" : "-FLAGS.SILENT"
        _ = try await sendCommand("UID STORE \(uid) \(op) (\\Flagged)")
    }

    public func setFlagged(uids: [UInt32], isStarred: Bool) async throws {
        let validUIDs = uids.filter { $0 > 0 }
        guard !validUIDs.isEmpty else { return }
        let uidSet = validUIDs.map(String.init).joined(separator: ",")
        let op = isStarred ? "+FLAGS.SILENT" : "-FLAGS.SILENT"
        _ = try await sendCommand("UID STORE \(uidSet) \(op) (\\Flagged)")
    }

    public func deleteMessage(uid: UInt32) async throws {
        try await deleteMessages(uids: [uid])
    }

    public func deleteMessages(uids: [UInt32]) async throws {
        let validUIDs = uids.filter { $0 > 0 }
        guard !validUIDs.isEmpty else { return }
        let uidSet = validUIDs.map(String.init).joined(separator: ",")
        _ = try await sendCommand("UID STORE \(uidSet) +FLAGS.SILENT (\\Deleted)")
        if capabilities.contains("UIDPLUS") {
            _ = try await sendCommand("UID EXPUNGE \(uidSet)")
        } else {
            _ = try await sendCommand("EXPUNGE")
        }
    }

    /// Moves a message to `destinationMailbox`, preferring RFC 6851 `UID MOVE` when advertised,
    /// otherwise falling back to `UID COPY` + `\Deleted` + `UID EXPUNGE`/`EXPUNGE`.
    public func moveMessage(uid: UInt32, to destinationMailbox: String) async throws {
        try await moveMessages(uids: [uid], to: destinationMailbox)
    }

    /// Moves a batch of messages to `destinationMailbox` with single-command `UID MOVE` or batched `UID STORE` + single expunge.
    public func moveMessages(uids: [UInt32], to destinationMailbox: String) async throws {
        let validUIDs = uids.filter { $0 > 0 }
        guard !validUIDs.isEmpty else { return }
        let uidSet = validUIDs.map(String.init).joined(separator: ",")
        if capabilities.contains("MOVE") {
            _ = try await sendCommand("UID MOVE \(uidSet) \(Self.quote(destinationMailbox))")
            return
        }
        _ = try await sendCommand("UID COPY \(uidSet) \(Self.quote(destinationMailbox))")
        _ = try await sendCommand("UID STORE \(uidSet) +FLAGS.SILENT (\\Deleted)")
        if capabilities.contains("UIDPLUS") {
            _ = try await sendCommand("UID EXPUNGE \(uidSet)")
        } else {
            _ = try await sendCommand("EXPUNGE")
        }
    }

    /// Permanently empties all messages in the currently selected mailbox (used for Empty Trash / Empty Junk).
    public func emptySelectedMailbox() async throws {
        _ = try await sendCommand("STORE 1:* +FLAGS.SILENT (\\Deleted)")
        _ = try await sendCommand("EXPUNGE")
    }

    /// Creates a new IMAP folder (automatically encodes Unicode/Chinese names using Modified UTF-7).
    public func createMailbox(_ displayName: String) async throws -> String {
        let encoded = ModifiedUTF7.encode(displayName)
        _ = try await sendCommand("CREATE \(Self.quote(encoded))")
        return encoded
    }

    /// Renames an existing IMAP folder.
    public func renameMailbox(from rawImapName: String, to newDisplayName: String) async throws -> String {
        let encodedNew = ModifiedUTF7.encode(newDisplayName)
        _ = try await sendCommand("RENAME \(Self.quote(rawImapName)) \(Self.quote(encodedNew))")
        return encodedNew
    }

    /// Deletes an existing IMAP folder.
    public func deleteMailbox(_ rawImapName: String) async throws {
        _ = try await sendCommand("DELETE \(Self.quote(rawImapName))")
    }

    /// Queries IMAP server capabilities and returns true when RFC 2177 `IDLE` push is supported.
    public func supportsIDLE() async throws -> Bool {
        let items = try await sendCommand("CAPABILITY")
        for item in items {
            recordCapabilities(from: item.line)
        }
        return capabilities.contains("IDLE")
    }

    /// Queries server capabilities (best-effort) so `MOVE`/`UIDPLUS` optimizations can be used when advertised.
    public func refreshCapabilities() async {
        if let items = try? await sendCommand("CAPABILITY") {
            for item in items {
                recordCapabilities(from: item.line)
            }
        }
    }

    /// Enters RFC 2177 `IDLE` mode on the currently selected mailbox and waits for server push notifications
    /// (`* N EXISTS`, `* N RECENT`, `* N EXPUNGE`, `* N FETCH`). Returns `true` when mailbox state changed,
    /// or `false` on clean timeout/BYE so the caller can re-enter IDLE.
    public func idleWaitForChange() async throws -> Bool {
        tagCounter += 1
        let tag = String(format: "A%04d", tagCounter)
        try await transport.writeLine("\(tag) IDLE")

        var mailboxChanged = false
        // Wait for `+ idling` continuation (recording any untagged changes arriving before `+`
        // so we STILL send DONE and consume the tagged completion without desyncing the session)
        while true {
            let item = try await readLogicalResponse()
            let cont = item.line
            if cont.hasPrefix("+") {
                break
            } else if cont.hasPrefix("\(tag) ") {
                let rest = String(cont.dropFirst(tag.count + 1))
                throw IMAPError.commandFailed(command: "IDLE", response: rest)
            } else if cont.hasPrefix("*") {
                let upper = cont.uppercased()
                if upper.hasPrefix("* BYE") {
                    return false
                }
                if Self.isIdleChangeLine(upper) {
                    mailboxChanged = true
                }
            }
        }

        if mailboxChanged {
            try await sendDoneAndConsumeTaggedCompletion(tag: tag)
            return true
        }

        while true {
            let item: IMAPResponseItem
            do {
                item = try await readLogicalResponse()
            } catch TransportError.timeout {
                // Socket read timeout reached cleanly — close & re-enter IDLE cycle
                await transport.close()
                return false
            }
            let line = item.line
            let upper = line.uppercased()
            if line.hasPrefix("\(tag) ") {
                return mailboxChanged
            }
            if upper.hasPrefix("* BYE") {
                return false
            }
            if upper.hasPrefix("* ") && Self.isIdleChangeLine(upper) {
                mailboxChanged = true
                try await sendDoneAndConsumeTaggedCompletion(tag: tag)
                return true
            }
        }
    }

    private static func isIdleChangeLine(_ upperLine: String) -> Bool {
        upperLine.contains(" EXISTS")
            || upperLine.contains(" RECENT")
            || upperLine.contains(" EXPUNGE")
            || upperLine.contains(" FETCH")
    }

    private func sendDoneAndConsumeTaggedCompletion(tag: String) async throws {
        try await transport.writeLine("DONE")
        while true {
            let doneItem = try await readLogicalResponse()
            if doneItem.line.hasPrefix("\(tag) ") {
                break
            }
        }
    }

    /// Immediately closes the underlying socket (used to unblock a pending IDLE read on cancellation).
    public func closeImmediately() async {
        await transport.close()
    }

    public func appendMessage(to mailbox: String, rawData: Data, flags: [String] = ["\\Seen"]) async throws {
        tagCounter += 1
        let tag = String(format: "A%04d", tagCounter)
        let flagList = flags.joined(separator: " ")
        let cmd = "\(tag) APPEND \(Self.quote(mailbox)) (\(flagList)) {\(rawData.count)}"
        try await transport.writeLine(cmd)

        // Loop past any untagged server notifications (`* EXISTS`, `* OK`, etc.) before `+` continuation
        while true {
            let cont = try await transport.readLine()
            if cont.hasPrefix("+") {
                break
            } else if cont.hasPrefix("\(tag) ") {
                let rest = String(cont.dropFirst(tag.count + 1))
                throw IMAPError.commandFailed(command: "APPEND", response: rest)
            } else if cont.hasPrefix("*") {
                continue
            } else {
                throw IMAPError.commandFailed(command: "APPEND", response: cont)
            }
        }
        try await transport.write(rawData)
        try await transport.writeLine("")

        while true {
            let line = try await transport.readLine()
            if line.hasPrefix("\(tag) ") {
                let rest = String(line.dropFirst(tag.count + 1))
                if rest.uppercased().hasPrefix("OK") {
                    return
                } else {
                    throw IMAPError.commandFailed(command: "APPEND", response: rest)
                }
            }
        }
    }

    private func recordCapabilities(from line: String) {
        let upper = line.uppercased()
        if upper.hasPrefix("* CAPABILITY ") {
            let tokens = upper.dropFirst("* CAPABILITY ".count).split(whereSeparator: \.isWhitespace)
            for token in tokens {
                capabilities.insert(String(token))
            }
        } else if let match = upper.firstMatch(of: /\[CAPABILITY\s+([^\]]+)\]/) {
            for token in match.1.split(whereSeparator: \.isWhitespace) {
                capabilities.insert(String(token))
            }
        }
    }

    // MARK: - Core Command & Literal-Aware Reader

    private func sendCommand(_ command: String, redactedName: String? = nil) async throws -> [IMAPResponseItem] {
        tagCounter += 1
        let tag = String(format: "A%04d", tagCounter)
        try await transport.writeLine("\(tag) \(command)")

        var untagged: [IMAPResponseItem] = []

        while true {
            let item = try await readLogicalResponse()
            let line = item.line
            recordCapabilities(from: line)

            if line.hasPrefix("\(tag) ") {
                let status = String(line.dropFirst(tag.count + 1))
                if status.uppercased().hasPrefix("OK") {
                    return untagged
                } else {
                    throw IMAPError.commandFailed(command: redactedName ?? command, response: status)
                }
            } else {
                untagged.append(item)
            }
        }
    }

    /// Reads an IMAP response line, automatically consuming any `{N}\r\n<N bytes>` literals
    /// and continuing until the logical response line terminates.
    private func readLogicalResponse() async throws -> IMAPResponseItem {
        var combinedLine = ""
        var literals: [Data] = []

        while true {
            let line = try await transport.readLine()
            combinedLine += line

            if let literalLen = Self.trailingLiteralLength(in: line) {
                let data = try await transport.readExact(literalLen)
                literals.append(data)
                combinedLine += "\n"
            } else {
                break
            }
        }
        return IMAPResponseItem(line: combinedLine, literals: literals)
    }

    /// Merges multiple untagged `* N FETCH` responses sharing the same UID
    /// (unioning `flags`, taking non-zero `size`, and keeping the largest non-empty literal).
    static func parseFetchResponses(_ items: [IMAPResponseItem]) -> [IMAPFetchedMessage] {
        var order: [UInt32] = []
        var mergedByUID: [UInt32: (flags: Set<String>, size: Int, rawData: Data)] = [:]

        for item in items {
            let line = item.line
            guard line.range(of: #"^\*\s+\d+\s+FETCH\s+\("#, options: [.regularExpression, .caseInsensitive]) != nil else {
                continue
            }

            guard let uidMatch = line.firstMatch(of: /(?i)\bUID\s+(\d+)/),
                  let uid = UInt32(uidMatch.1),
                  uid > 0 else {
                continue
            }

            var flags = Set<String>()
            if let flagsMatch = line.firstMatch(of: /(?i)FLAGS\s*\(([^)]*)\)/) {
                let tokens = flagsMatch.1.split(whereSeparator: \.isWhitespace)
                for token in tokens {
                    flags.insert(String(token).lowercased())
                }
            }

            var size = 0
            if let sizeMatch = line.firstMatch(of: /(?i)RFC822\.SIZE\s+(\d+)/) {
                size = Int(sizeMatch.1) ?? 0
            }

            // Prefer the largest literal (the HEADER or BODY[] payload)
            let rawData = item.literals.max(by: { $0.count < $1.count }) ?? Data()

            if var existing = mergedByUID[uid] {
                existing.flags.formUnion(flags)
                if size > 0 {
                    existing.size = max(existing.size, size)
                }
                if rawData.count > existing.rawData.count {
                    existing.rawData = rawData
                }
                mergedByUID[uid] = existing
            } else {
                order.append(uid)
                mergedByUID[uid] = (flags: flags, size: size, rawData: rawData)
            }
        }

        return order.compactMap { uid in
            guard let entry = mergedByUID[uid] else { return nil }
            let effectiveSize = entry.size > 0 ? entry.size : entry.rawData.count
            return IMAPFetchedMessage(
                uid: uid,
                flags: entry.flags,
                size: effectiveSize,
                rawData: entry.rawData
            )
        }
    }

    // MARK: - Static Parsers (Internal/Public for Unit Testing)

    public static func trailingLiteralLength(in line: String) -> Int? {
        guard line.hasSuffix("}"), let openBrace = line.lastIndex(of: "{") else {
            return nil
        }
        // Status lines (`* OK ...`, `* NO ...`, `* BAD ...`, `* BYE ...`, `+ ...`, `A0001 OK ...`)
        // never end with RFC 3501 data literals.
        if line.hasPrefix("+") { return nil }
        if line.range(of: #"^(?:\*|[A-Za-z0-9]+)\s+(?:OK|NO|BAD|BYE|PREAUTH)\b"#, options: [.regularExpression, .caseInsensitive]) != nil {
            return nil
        }

        // Literal marker `{N}` must be preceded by whitespace, `(`, or start of line, and not inside quotes
        if openBrace > line.startIndex {
            let prevChar = line[line.index(before: openBrace)]
            guard prevChar == " " || prevChar == "(" else { return nil }
        }
        var inQuotes = false
        var escaped = false
        for ch in line[..<openBrace] {
            if escaped {
                escaped = false
            } else if ch == "\\" && inQuotes {
                escaped = true
            } else if ch == "\"" {
                inQuotes.toggle()
            }
        }
        guard !inQuotes else { return nil }

        let numStr = String(line[line.index(after: openBrace)..<line.index(before: line.endIndex)])
        // Support literal+ `{123+}` as well
        let cleaned = numStr.hasSuffix("+") ? String(numStr.dropLast()) : numStr
        guard !cleaned.isEmpty, cleaned.count <= 10, cleaned.allSatisfy(\.isNumber),
              let length = Int(cleaned),
              length >= 0, length <= 100 * 1024 * 1024 else {
            return nil
        }
        return length
    }

    public static func parseListLine(_ line: String, literals: [Data] = []) -> IMAPMailboxInfo? {
        // Format: * LIST (\HasNoChildren \Sent) "/" "&XfJT0ZAB-"
        guard let regex = try? NSRegularExpression(
            pattern: #"^\*\s+LIST\s+\(([^)]*)\)\s+(NIL|"[^"]*")\s+(.+)$"#,
            options: [.caseInsensitive]
        ) else { return nil }

        let firstLine = line.components(separatedBy: "\n").first ?? line
        let nsLine = firstLine as NSString
        guard let match = regex.firstMatch(in: firstLine, range: NSRange(location: 0, length: nsLine.length)) else {
            return nil
        }

        let attrStr = nsLine.substring(with: match.range(at: 1))
        let attributes = attrStr.split(whereSeparator: \.isWhitespace).map(String.init)
        let lowerAttrs = Set(attributes.map { $0.lowercased() })
        let isSelectable = !lowerAttrs.contains("\\noselect") && !lowerAttrs.contains("\\nonexistent")

        let delimRaw = nsLine.substring(with: match.range(at: 2))
        let delimiter = delimRaw.uppercased() == "NIL"
            ? "/"
            : delimRaw.trimmingCharacters(in: CharacterSet(charactersIn: "\""))

        var rawName = nsLine.substring(with: match.range(at: 3)).trimmingCharacters(in: .whitespacesAndNewlines)
        if rawName.hasPrefix("{"), let lit = literals.first {
            rawName = String(data: lit, encoding: .utf8) ?? String(data: lit, encoding: .isoLatin1) ?? ""
        } else if rawName.hasPrefix("\"") && rawName.hasSuffix("\"") && rawName.count >= 2 {
            rawName = String(rawName.dropFirst().dropLast())
                .replacingOccurrences(of: "\\\"", with: "\"")
                .replacingOccurrences(of: "\\\\", with: "\\")
        }

        guard !rawName.isEmpty else { return nil }
        let decodedName = ModifiedUTF7.decode(rawName)
        let role = FolderRoleDetector.detectRole(imapName: rawName, decodedName: decodedName, attributes: attributes)

        return IMAPMailboxInfo(
            rawName: rawName,
            decodedName: decodedName,
            delimiter: delimiter,
            attributes: attributes,
            role: role,
            isSelectable: isSelectable
        )
    }

    public static func quote(_ value: String) -> String {
        let sanitized = value
            .replacingOccurrences(of: "\r", with: "")
            .replacingOccurrences(of: "\n", with: "")
            .replacingOccurrences(of: "\0", with: "")
        let escaped = sanitized
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escaped)\""
    }
}
