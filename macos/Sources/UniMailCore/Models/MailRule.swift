import Foundation

// MARK: - Email Auto-Rules (Foxmail-style Automatic Inbox Filtering)

public enum MailRuleField: String, Codable, CaseIterable, Identifiable, Sendable {
    case any = "any"
    case from = "from"
    case subject = "subject"
    case body = "body"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .any: return "发件人 / 主题 / 正文"
        case .from: return "发件人包含"
        case .subject: return "主题包含"
        case .body: return "正文 / 摘要包含"
        }
    }
}

public enum MailRuleAction: String, Codable, CaseIterable, Identifiable, Sendable {
    case markRead = "mark_read"
    case star = "star"
    case archive = "archive"
    case moveToFolder = "move_to_folder"
    case delete = "delete"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .markRead: return "自动标为已读"
        case .star: return "自动添加星标"
        case .archive: return "自动归档"
        case .moveToFolder: return "移动到指定文件夹"
        case .delete: return "自动删除"
        }
    }

    public var systemImage: String {
        switch self {
        case .markRead: return "envelope.open"
        case .star: return "star.fill"
        case .archive: return "archivebox"
        case .moveToFolder: return "folder"
        case .delete: return "trash"
        }
    }
}

public enum MailRuleMatchMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case any = "any"
    case all = "all"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .any: return "匹配任一关键词"
        case .all: return "匹配全部关键词"
        }
    }
}

public struct MailRulePreviewResult: Sendable {
    public let matchCount: Int
    public let matchedAccountIds: [UUID]
    public let sampleMessages: [MailMessage]
    public let keywords: [String]
    public let matchMode: MailRuleMatchMode

    public init(
        matchCount: Int,
        matchedAccountIds: [UUID],
        sampleMessages: [MailMessage],
        keywords: [String],
        matchMode: MailRuleMatchMode
    ) {
        self.matchCount = matchCount
        self.matchedAccountIds = matchedAccountIds
        self.sampleMessages = sampleMessages
        self.keywords = keywords
        self.matchMode = matchMode
    }
}

public struct MailRule: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var isEnabled: Bool
    public var accountId: UUID?
    public var matchField: MailRuleField
    public var matchMode: MailRuleMatchMode
    public var matchKeyword: String
    public var action: MailRuleAction
    public var targetFolderId: String?
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        isEnabled: Bool = true,
        accountId: UUID? = nil,
        matchField: MailRuleField = .any,
        matchMode: MailRuleMatchMode = .any,
        matchKeyword: String,
        action: MailRuleAction = .markRead,
        targetFolderId: String? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.isEnabled = isEnabled
        self.accountId = accountId
        self.matchField = matchField
        self.matchMode = matchMode
        self.matchKeyword = matchKeyword
        self.action = action
        self.targetFolderId = targetFolderId
        self.createdAt = createdAt
    }

    public var parsedKeywords: [String] {
        matchKeyword
            .replacingOccurrences(of: "，", with: ",")
            .replacingOccurrences(of: "；", with: ",")
            .replacingOccurrences(of: ";", with: ",")
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    /// Evaluates whether this rule matches `message` (case-insensitive substring match;
    /// supports comma/semicolon-separated keywords with `.any` (OR) or `.all` (AND) semantics).
    public func matches(_ message: MailMessage, ignoreEnabled: Bool = false) -> Bool {
        guard ignoreEnabled || isEnabled else { return false }
        if let accountId, accountId != message.accountId {
            return false
        }
        let keywords = parsedKeywords
        guard !keywords.isEmpty else { return false }

        let senderHaystack = "\(message.from.name ?? "") \(message.from.address)"
        let subjectHaystack = message.subject
        let bodyHaystack = "\(message.snippet) \(message.textBody ?? "")"

        let haystack: String
        switch matchField {
        case .from:
            haystack = senderHaystack
        case .subject:
            haystack = subjectHaystack
        case .body:
            haystack = bodyHaystack
        case .any:
            haystack = "\(senderHaystack)\n\(subjectHaystack)\n\(bodyHaystack)"
        }

        switch matchMode {
        case .any:
            return keywords.contains { haystack.localizedCaseInsensitiveContains($0) }
        case .all:
            return keywords.allSatisfy { haystack.localizedCaseInsensitiveContains($0) }
        }
    }
}

// MARK: - Attachment Center Catalog Model

public enum AttachmentCategory: String, CaseIterable, Identifiable, Sendable {
    case all = "全部"
    case images = "图片"
    case documents = "文档"
    case archives = "压缩包"
    case other = "其他"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .all: return "paperclip"
        case .images: return "photo"
        case .documents: return "doc.text"
        case .archives: return "doc.zipper"
        case .other: return "doc"
        }
    }

    public static func classify(filename: String, mimeType: String) -> AttachmentCategory {
        let mime = mimeType.lowercased()
        let ext = (filename as NSString).pathExtension.lowercased()
        if mime.hasPrefix("image/") || ["png", "jpg", "jpeg", "gif", "webp", "heic", "bmp", "svg"].contains(ext) {
            return .images
        }
        if mime.contains("pdf") || mime.contains("word") || mime.contains("excel") || mime.contains("spreadsheet")
            || mime.contains("presentation") || mime.contains("powerpoint") || mime.hasPrefix("text/")
            || ["pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "csv", "txt", "md", "rtf", "pages", "numbers", "key"].contains(ext) {
            return .documents
        }
        if mime.contains("zip") || mime.contains("tar") || mime.contains("rar") || mime.contains("7z") || mime.contains("gzip")
            || ["zip", "rar", "7z", "tar", "gz", "tgz", "dmg", "pkg"].contains(ext) {
            return .archives
        }
        return .other
    }
}

public struct AttachmentCatalogItem: Identifiable, Hashable, Sendable {
    public let id: String
    public let messageId: String
    public let accountId: UUID
    public let filename: String
    public let mimeType: String
    public let size: Int
    public let messageSubject: String
    public let senderName: String
    public let senderAddress: String
    public let messageDate: Date
    public let contentFingerprint: String

    public var category: AttachmentCategory {
        AttachmentCategory.classify(filename: filename, mimeType: mimeType)
    }

    public var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: Int64(max(0, size)), countStyle: .file)
    }

    public init(
        id: String,
        messageId: String,
        accountId: UUID,
        filename: String,
        mimeType: String,
        size: Int,
        messageSubject: String,
        senderName: String,
        senderAddress: String,
        messageDate: Date,
        contentFingerprint: String = ""
    ) {
        self.id = id
        self.messageId = messageId
        self.accountId = accountId
        self.filename = filename
        self.mimeType = mimeType
        self.size = size
        self.messageSubject = messageSubject
        self.senderName = senderName
        self.senderAddress = senderAddress
        self.messageDate = messageDate
        self.contentFingerprint = contentFingerprint.isEmpty ? "\(id)::\(size)" : contentFingerprint
    }
}
