import Foundation

// MARK: - Transport Security

public enum SecurityMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case implicitTLS = "ssl_tls"
    case startTLS = "starttls"
    case none = "none"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .implicitTLS: return "SSL / TLS（推荐）"
        case .startTLS: return "STARTTLS"
        case .none: return "无加密（不推荐）"
        }
    }
}

// MARK: - Account Color Tag

public enum AccountColor: String, Codable, CaseIterable, Sendable, Identifiable {
    case blue
    case green
    case orange
    case purple
    case red
    case teal
    case pink
    case indigo

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .blue: return "海蓝"
        case .green: return "翠绿"
        case .orange: return "暖橙"
        case .purple: return "丁香紫"
        case .red: return "绯红"
        case .teal: return "青碧"
        case .pink: return "樱粉"
        case .indigo: return "靛蓝"
        }
    }

    public var hex: String {
        switch self {
        case .blue: return "#0A84FF"
        case .green: return "#30D158"
        case .orange: return "#FF9F0A"
        case .purple: return "#BF5AF2"
        case .red: return "#FF453A"
        case .teal: return "#64D2FF"
        case .pink: return "#FF375F"
        case .indigo: return "#5E5CE6"
        }
    }
}

// MARK: - Authentication Method

public enum AuthMethod: String, Codable, CaseIterable, Sendable, Identifiable {
    case password = "password"
    case oauth2 = "oauth2"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .password: return "授权码 / 密码"
        case .oauth2: return "OAuth 2.0 浏览器授权"
        }
    }
}

// MARK: - Mail Account

public struct MailAccount: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var displayName: String
    public var emailAddress: String
    public var username: String
    public var providerId: String
    public var authMethod: AuthMethod
    public var oauthProviderId: String?
    public var oauthClientId: String?
    public var imapHost: String
    public var imapPort: Int
    public var imapSecurity: SecurityMode
    public var smtpHost: String
    public var smtpPort: Int
    public var smtpSecurity: SecurityMode
    public var requiresIMAPID: Bool
    public var color: AccountColor
    public var isEnabled: Bool
    public var isDemo: Bool
    public var lastSyncDate: Date?
    public var lastError: String?
    public var replyToAddress: String?
    public var senderAliases: [String]
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        displayName: String,
        emailAddress: String,
        username: String? = nil,
        providerId: String = "custom",
        authMethod: AuthMethod = .password,
        oauthProviderId: String? = nil,
        oauthClientId: String? = nil,
        imapHost: String,
        imapPort: Int = 993,
        imapSecurity: SecurityMode = .implicitTLS,
        smtpHost: String,
        smtpPort: Int = 465,
        smtpSecurity: SecurityMode = .implicitTLS,
        requiresIMAPID: Bool = false,
        color: AccountColor = .blue,
        isEnabled: Bool = true,
        isDemo: Bool = false,
        lastSyncDate: Date? = nil,
        lastError: String? = nil,
        replyToAddress: String? = nil,
        senderAliases: [String] = [],
        createdAt: Date = Date()
    ) {
        self.id = id
        self.displayName = displayName
        self.emailAddress = emailAddress
        self.username = username ?? emailAddress
        self.providerId = providerId
        self.authMethod = authMethod
        self.oauthProviderId = oauthProviderId
        self.oauthClientId = oauthClientId
        self.imapHost = imapHost
        self.imapPort = imapPort
        self.imapSecurity = imapSecurity
        self.smtpHost = smtpHost
        self.smtpPort = smtpPort
        self.smtpSecurity = smtpSecurity
        self.requiresIMAPID = requiresIMAPID
        self.color = color
        self.isEnabled = isEnabled
        self.isDemo = isDemo
        self.lastSyncDate = lastSyncDate
        self.lastError = lastError
        let cleanReply = replyToAddress?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.replyToAddress = (cleanReply?.isEmpty == false) ? cleanReply : nil
        self.senderAliases = senderAliases
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.contains("@") }
        self.createdAt = createdAt
    }

    /// Local part of the email address before `@` (e.g. `yufei.0602` from `yufei.0602@gmail.com`).
    public var emailLocalPart: String {
        let trimmed = emailAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        if let at = trimmed.firstIndex(of: "@") {
            return String(trimmed[..<at])
        }
        return trimmed
    }

    /// Human-friendly sign-off name for templates (#08): avoids putting a raw full email address as the signature.
    public var preferredSignOffName: String {
        let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty && !trimmed.contains("@") {
            return trimmed
        }
        return emailLocalPart
    }

    /// Formats sender identity without duplicating the address when `displayName` equals `emailAddress` (#08).
    public var formattedSenderIdentity: String {
        let name = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let addr = emailAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty || name.caseInsensitiveCompare(addr) == .orderedSame {
            return addr
        }
        return "\(name) <\(addr)>"
    }

    /// Produces consistent disambiguated labels across all accounts (#10):
    /// when two accounts share the same display name (e.g. two "Gmail" accounts), appends the email prefix.
    public static func disambiguatedLabels(for accounts: [MailAccount]) -> [UUID: String] {
        var nameCounts: [String: Int] = [:]
        var localCounts: [String: Int] = [:]
        for acc in accounts {
            let normName = acc.displayName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            nameCounts[normName, default: 0] += 1
            let key = "\(normName)::\(acc.emailLocalPart.lowercased())"
            localCounts[key, default: 0] += 1
        }
        var result: [UUID: String] = [:]
        for acc in accounts {
            let trimmedName = acc.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
            let normName = trimmedName.lowercased()
            if trimmedName.isEmpty || normName == acc.emailAddress.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
                result[acc.id] = acc.emailAddress
            } else if (nameCounts[normName] ?? 0) > 1 {
                let localKey = "\(normName)::\(acc.emailLocalPart.lowercased())"
                if (localCounts[localKey] ?? 0) > 1 {
                    result[acc.id] = "\(trimmedName) (\(acc.emailAddress))"
                } else {
                    result[acc.id] = "\(trimmedName) (\(acc.emailLocalPart))"
                }
            } else {
                result[acc.id] = trimmedName
            }
        }
        return result
    }
}

// MARK: - Folder Role & Model

public enum FolderRole: String, Codable, CaseIterable, Sendable, Identifiable {
    case inbox
    case sent
    case drafts
    case archive
    case junk
    case trash
    case flagged
    case custom

    public var id: String { rawValue }

    public var localizedName: String {
        switch self {
        case .inbox: return "收件箱"
        case .sent: return "已发送"
        case .drafts: return "草稿箱"
        case .archive: return "归档"
        case .junk: return "垃圾邮件"
        case .trash: return "废纸篓"
        case .flagged: return "星标邮件"
        case .custom: return "自定义文件夹"
        }
    }

    public var sfSymbol: String {
        switch self {
        case .inbox: return "tray.fill"
        case .sent: return "paperplane.fill"
        case .drafts: return "doc.text.fill"
        case .archive: return "archivebox.fill"
        case .junk: return "exclamationmark.octagon.fill"
        case .trash: return "trash.fill"
        case .flagged: return "star.fill"
        case .custom: return "folder.fill"
        }
    }

    public var sortPriority: Int {
        switch self {
        case .inbox: return 0
        case .flagged: return 1
        case .drafts: return 2
        case .sent: return 3
        case .archive: return 4
        case .junk: return 5
        case .trash: return 6
        case .custom: return 10
        }
    }
}

public struct MailFolder: Identifiable, Codable, Hashable, Sendable {
    public var id: String // "\(accountId.uuidString)::\(imapName)"
    public var accountId: UUID
    public var imapName: String      // Raw IMAP mailbox name (Modified UTF-7)
    public var displayName: String   // Decoded human-readable folder name
    public var delimiter: String
    public var role: FolderRole
    public var unreadCount: Int
    public var totalCount: Int
    public var uidValidity: UInt32
    public var highestUID: UInt32

    public init(
        accountId: UUID,
        imapName: String,
        displayName: String,
        delimiter: String = "/",
        role: FolderRole = .custom,
        unreadCount: Int = 0,
        totalCount: Int = 0,
        uidValidity: UInt32 = 0,
        highestUID: UInt32 = 0
    ) {
        self.id = "\(accountId.uuidString)::\(imapName)"
        self.accountId = accountId
        self.imapName = imapName
        self.displayName = displayName
        self.delimiter = delimiter
        self.role = role
        self.unreadCount = unreadCount
        self.totalCount = totalCount
        self.uidValidity = uidValidity
        self.highestUID = highestUID
    }
}

// MARK: - Email Address

public struct EmailAddress: Codable, Hashable, Sendable {
    public var name: String?
    public var address: String

    public init(name: String? = nil, address: String) {
        let cleanedName = name?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.name = (cleanedName?.isEmpty == false) ? cleanedName : nil
        self.address = address.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public var displayLabel: String {
        if let name, !name.isEmpty {
            return name
        }
        return address
    }

    public var formattedRFC5322: String {
        if let name, !name.isEmpty {
            let escaped = name.replacingOccurrences(of: "\"", with: "\\\"")
            return "\"\(escaped)\" <\(address)>"
        }
        return address
    }

    public var initials: String {
        let source = (name?.isEmpty == false ? name! : address)
        let trimmed = source.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first else { return "?" }
        return String(first).uppercased()
    }
}

// MARK: - Attachment

public struct MailAttachment: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var messageId: String
    public var filename: String
    public var mimeType: String
    public var size: Int
    public var contentId: String?
    public var isInline: Bool
    public var data: Data?

    public init(
        id: String = UUID().uuidString,
        messageId: String,
        filename: String,
        mimeType: String,
        size: Int,
        contentId: String? = nil,
        isInline: Bool = false,
        data: Data? = nil
    ) {
        self.id = id
        self.messageId = messageId
        self.filename = filename
        self.mimeType = mimeType
        self.size = size
        self.contentId = contentId
        self.isInline = isInline
        self.data = data
    }

    public var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
    }
}

// MARK: - Color Labels (Foxmail-style Categories)

public enum MailLabelColor: String, Codable, CaseIterable, Identifiable, Sendable {
    case red = "red"
    case orange = "orange"
    case green = "green"
    case blue = "blue"
    case purple = "purple"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .red: return "重要"
        case .orange: return "待办"
        case .green: return "财务"
        case .blue: return "工作"
        case .purple: return "个人"
        }
    }
}

// MARK: - Mail Message

public struct MailMessage: Identifiable, Codable, Hashable, Sendable {
    public var id: String // "\(folderId)::\(uid)"
    public var accountId: UUID
    public var folderId: String
    public var folderRole: FolderRole
    public var uid: UInt32
    public var messageIdHeader: String?
    public var inReplyTo: String?
    public var references: String?
    public var subject: String
    public var from: EmailAddress
    public var to: [EmailAddress]
    public var cc: [EmailAddress]
    public var date: Date
    public var snippet: String
    public var textBody: String?
    public var htmlBody: String?
    public var isRead: Bool
    public var isStarred: Bool
    public var hasAttachments: Bool
    public var isBodyLoaded: Bool
    public var size: Int
    public var attachments: [MailAttachment]
    public var colorLabel: MailLabelColor?
    public var snoozeUntil: Date?
    public var privateNote: String?
    public var readReceiptTo: String?
    public var readReceiptSent: Bool

    public init(
        accountId: UUID,
        folderId: String,
        folderRole: FolderRole = .inbox,
        uid: UInt32,
        messageIdHeader: String? = nil,
        inReplyTo: String? = nil,
        references: String? = nil,
        subject: String,
        from: EmailAddress,
        to: [EmailAddress] = [],
        cc: [EmailAddress] = [],
        date: Date,
        snippet: String = "",
        textBody: String? = nil,
        htmlBody: String? = nil,
        isRead: Bool = false,
        isStarred: Bool = false,
        hasAttachments: Bool = false,
        isBodyLoaded: Bool = false,
        size: Int = 0,
        attachments: [MailAttachment] = [],
        colorLabel: MailLabelColor? = nil,
        snoozeUntil: Date? = nil,
        privateNote: String? = nil,
        readReceiptTo: String? = nil,
        readReceiptSent: Bool = false
    ) {
        self.id = "\(folderId)::\(uid)"
        self.accountId = accountId
        self.folderId = folderId
        self.folderRole = folderRole
        self.uid = uid
        self.messageIdHeader = messageIdHeader
        self.inReplyTo = inReplyTo
        self.references = references
        self.subject = subject
        self.from = from
        self.to = to
        self.cc = cc
        self.date = date
        self.snippet = snippet
        self.textBody = textBody
        self.htmlBody = htmlBody
        self.isRead = isRead
        self.isStarred = isStarred
        self.hasAttachments = hasAttachments
        self.isBodyLoaded = isBodyLoaded
        self.size = size
        self.attachments = attachments
        self.colorLabel = colorLabel
        self.snoozeUntil = snoozeUntil
        self.privateNote = privateNote
        self.readReceiptTo = readReceiptTo
        self.readReceiptSent = readReceiptSent
    }
}

// MARK: - Outgoing Draft & Priority

public enum MailPriority: String, Codable, CaseIterable, Identifiable, Sendable {
    case normal = "normal"
    case high = "high"
    case low = "low"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .normal: return "普通"
        case .high: return "重要（高优先级）"
        case .low: return "低优先级"
        }
    }
}

public struct OutgoingMessage: Codable, Sendable {
    public var fromAccountId: UUID
    public var to: [EmailAddress]
    public var cc: [EmailAddress]
    public var bcc: [EmailAddress]
    public var subject: String
    public var textBody: String
    public var htmlBody: String?
    public var inReplyTo: String?
    public var references: String?
    public var attachments: [OutgoingAttachment]
    public var priority: MailPriority
    public var requestReadReceipt: Bool
    public var sendIndividually: Bool
    public var replyTo: EmailAddress?
    public var fromAliasAddress: String?

    public init(
        fromAccountId: UUID,
        to: [EmailAddress],
        cc: [EmailAddress] = [],
        bcc: [EmailAddress] = [],
        subject: String,
        textBody: String,
        htmlBody: String? = nil,
        inReplyTo: String? = nil,
        references: String? = nil,
        attachments: [OutgoingAttachment] = [],
        priority: MailPriority = .normal,
        requestReadReceipt: Bool = false,
        sendIndividually: Bool = false,
        replyTo: EmailAddress? = nil,
        fromAliasAddress: String? = nil
    ) {
        self.fromAccountId = fromAccountId
        self.to = to
        self.cc = cc
        self.bcc = bcc
        self.subject = subject
        self.textBody = textBody
        self.htmlBody = htmlBody
        self.inReplyTo = inReplyTo
        self.references = references
        self.attachments = attachments
        self.priority = priority
        self.requestReadReceipt = requestReadReceipt
        self.sendIndividually = sendIndividually
        self.replyTo = replyTo
        self.fromAliasAddress = fromAliasAddress
    }
}

public struct OutgoingAttachment: Identifiable, Codable, Sendable {
    public var id: UUID
    public var filename: String
    public var mimeType: String
    public var data: Data
    public var contentId: String?
    public var isInline: Bool

    public init(
        id: UUID = UUID(),
        filename: String,
        mimeType: String,
        data: Data,
        contentId: String? = nil,
        isInline: Bool = false
    ) {
        self.id = id
        self.filename = filename
        self.mimeType = mimeType
        self.data = data
        self.contentId = contentId
        self.isInline = isInline
    }
}

// MARK: - Multi-Signature Profiles per Account

public struct MailSignature: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var accountId: UUID
    public var name: String
    public var content: String
    public var isDefault: Bool
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        accountId: UUID,
        name: String,
        content: String,
        isDefault: Bool = false,
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.accountId = accountId
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.name = trimmedName.isEmpty ? "默认签名" : trimmedName
        self.content = content
        self.isDefault = isDefault
        self.updatedAt = updatedAt
    }
}

// MARK: - Contacts & Scheduled Send Queue

public struct MailContact: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var email: String
    public var groupName: String
    public var note: String
    public var isVIP: Bool
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        email: String,
        groupName: String = "常用联系人",
        note: String = "",
        isVIP: Bool = false,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.email = email.trimmingCharacters(in: .whitespacesAndNewlines)
        let g = groupName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.groupName = g.isEmpty ? "常用联系人" : g
        self.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        self.isVIP = isVIP
        self.createdAt = createdAt
    }

    public var asEmailAddress: EmailAddress {
        EmailAddress(name: name.isEmpty ? nil : name, address: email)
    }

    public static func exportVCard(contacts: [MailContact]) -> String {
        contacts.map { c in
            let safeName = c.name.isEmpty ? c.email : c.name
            var lines = [
                "BEGIN:VCARD",
                "VERSION:3.0",
                "FN:\(safeName)",
                "EMAIL;TYPE=INTERNET:\(c.email)",
                "CATEGORIES:\(c.groupName)"
            ]
            if !c.note.isEmpty {
                lines.append("NOTE:\(c.note.replacingOccurrences(of: "\n", with: "\\n"))")
            }
            lines.append("END:VCARD")
            return lines.joined(separator: "\r\n")
        }.joined(separator: "\r\n")
    }

    /// Parses RFC 2426 / 6350 vCard (`.vcf`) text into deduplicated `MailContact` items.
    public static func importVCard(_ rawText: String) -> [MailContact] {
        let normalized = rawText
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        var unfolded: [String] = []
        for line in normalized.components(separatedBy: "\n") {
            if (line.hasPrefix(" ") || line.hasPrefix("\t")), !unfolded.isEmpty {
                unfolded[unfolded.count - 1] += String(line.dropFirst())
            } else {
                unfolded.append(line)
            }
        }

        var results: [MailContact] = []
        var seenEmails = Set<String>()
        var inCard = false
        var fn = ""
        var emails: [String] = []
        var group = "导入联系人"
        var note = ""

        func flushCard() {
            for rawEmail in emails {
                let cleaned = rawEmail.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                guard cleaned.contains("@"), seenEmails.insert(cleaned).inserted else { continue }
                results.append(MailContact(
                    name: fn.isEmpty ? cleaned : fn,
                    email: cleaned,
                    groupName: group,
                    note: note
                ))
            }
        }

        for line in unfolded {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let upper = trimmed.uppercased()
            if upper == "BEGIN:VCARD" {
                inCard = true
                fn = ""
                emails = []
                group = "导入联系人"
                note = ""
                continue
            }
            if upper == "END:VCARD" {
                if inCard { flushCard() }
                inCard = false
                continue
            }
            guard inCard, let colonIdx = trimmed.firstIndex(of: ":") else { continue }
            let left = String(trimmed[..<colonIdx]).uppercased()
            let val = String(trimmed[trimmed.index(after: colonIdx)...])
                .replacingOccurrences(of: "\\n", with: "\n")
                .replacingOccurrences(of: "\\,", with: ",")
                .replacingOccurrences(of: "\\;", with: ";")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let prop = left.split(separator: ";").first.map(String.init) ?? ""
            switch prop {
            case "FN":
                if !val.isEmpty { fn = val }
            case "EMAIL":
                if val.contains("@") { emails.append(val) }
            case "CATEGORIES":
                let firstCat = val.split(separator: ",").first.map { String($0).trimmingCharacters(in: .whitespaces) } ?? ""
                if !firstCat.isEmpty { group = firstCat }
            case "NOTE":
                if !val.isEmpty { note = val }
            default:
                break
            }
        }
        return results
    }

    /// Parses Foxmail / Outlook / Gmail exported CSV address books into `MailContact` items.
    public static func importCSV(_ rawText: String) -> [MailContact] {
        let lines = rawText
            .replacingOccurrences(of: "\u{FEFF}", with: "") // strip UTF-8 BOM
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        guard !lines.isEmpty else { return [] }

        let firstRow = parseCSVRow(lines[0])
        let lowerHeaders = firstRow.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }

        let hasHeader = lowerHeaders.contains { h in
            h.contains("email") || h.contains("e-mail") || h.contains("邮箱") || h.contains("邮件") || h.contains("mail")
        }

        var emailCol: Int?
        var nameCol: Int?
        var groupCol: Int?
        var noteCol: Int?

        if hasHeader {
            for (idx, h) in lowerHeaders.enumerated() {
                if emailCol == nil && (h.contains("email") || h.contains("e-mail") || h.contains("邮箱") || h.contains("邮件地址")) {
                    emailCol = idx
                } else if nameCol == nil && (h.contains("name") || h.contains("姓名") || h.contains("昵称") || h.contains("称呼")) {
                    nameCol = idx
                } else if groupCol == nil && (h.contains("group") || h.contains("category") || h.contains("分组") || h.contains("类别")) {
                    groupCol = idx
                } else if noteCol == nil && (h.contains("note") || h.contains("备注") || h.contains("comment")) {
                    noteCol = idx
                }
            }
        }

        let startIndex = hasHeader ? 1 : 0
        var results: [MailContact] = []
        var seen = Set<String>()

        for rowLine in lines[startIndex...] {
            let cols = parseCSVRow(rowLine)
            let resolvedEmail: String?
            if let eIdx = emailCol, cols.indices.contains(eIdx), cols[eIdx].contains("@") {
                resolvedEmail = cols[eIdx]
            } else {
                resolvedEmail = cols.first(where: { $0.contains("@") && $0.contains(".") })
            }
            guard let rawEmail = resolvedEmail else { continue }
            let email = rawEmail.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !email.isEmpty, seen.insert(email).inserted else { continue }

            let name: String
            if let nIdx = nameCol, cols.indices.contains(nIdx), !cols[nIdx].trimmingCharacters(in: .whitespaces).isEmpty {
                name = cols[nIdx].trimmingCharacters(in: .whitespaces)
            } else if !hasHeader, cols.count >= 2, !cols[0].contains("@") {
                name = cols[0].trimmingCharacters(in: .whitespaces)
            } else {
                name = email.split(separator: "@").first.map(String.init) ?? email
            }
            let group = (groupCol.flatMap { cols.indices.contains($0) ? cols[$0] : nil } ?? "")
                .trimmingCharacters(in: .whitespaces)
            let note = (noteCol.flatMap { cols.indices.contains($0) ? cols[$0] : nil } ?? "")
                .trimmingCharacters(in: .whitespaces)

            results.append(MailContact(
                name: name,
                email: email,
                groupName: group.isEmpty ? "导入联系人" : group,
                note: note
            ))
        }
        return results
    }

    private static func parseCSVRow(_ line: String) -> [String] {
        var fields: [String] = []
        var current = ""
        var inQuotes = false
        let chars = Array(line)
        var i = 0
        while i < chars.count {
            let ch = chars[i]
            if ch == "\"" {
                if inQuotes, i + 1 < chars.count, chars[i + 1] == "\"" {
                    current.append("\"")
                    i += 2
                    continue
                }
                inQuotes.toggle()
            } else if ch == "," && !inQuotes {
                fields.append(current)
                current = ""
            } else {
                current.append(ch)
            }
            i += 1
        }
        fields.append(current)
        return fields
    }
}

// MARK: - Saved Smart Search Views (智能筛选文件夹)

public struct SavedSearchView: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var query: String
    public var icon: String
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        query: String,
        icon: String = "magnifyingglass.circle.fill",
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        self.icon = icon
        self.createdAt = createdAt
    }
}

public struct ScheduledSendJob: Identifiable, Codable, Sendable {
    public var id: UUID
    public var accountId: UUID
    public var scheduledAt: Date
    public var subject: String
    public var recipientSummary: String
    public var draft: OutgoingMessage
    public var existingDraftId: String?
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        accountId: UUID,
        scheduledAt: Date,
        subject: String,
        recipientSummary: String,
        draft: OutgoingMessage,
        existingDraftId: String? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.accountId = accountId
        self.scheduledAt = scheduledAt
        self.subject = subject
        self.recipientSummary = recipientSummary
        self.draft = draft
        self.existingDraftId = existingDraftId
        self.createdAt = createdAt
    }
}

// MARK: - Connection Diagnostics

public struct ConnectionTestResult: Sendable {
    public var imapSuccess: Bool
    public var imapDetail: String
    public var imapFolderCount: Int
    public var smtpSuccess: Bool
    public var smtpDetail: String

    public var allPassed: Bool { imapSuccess && smtpSuccess }

    public init(
        imapSuccess: Bool,
        imapDetail: String,
        imapFolderCount: Int = 0,
        smtpSuccess: Bool,
        smtpDetail: String
    ) {
        self.imapSuccess = imapSuccess
        self.imapDetail = imapDetail
        self.imapFolderCount = imapFolderCount
        self.smtpSuccess = smtpSuccess
        self.smtpDetail = smtpDetail
    }
}
