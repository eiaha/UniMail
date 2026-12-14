import Foundation
import SwiftUI
import AppKit
import Observation
import UniformTypeIdentifiers
import UniMailCore

public enum WorkspaceToolPage: String, Hashable, CaseIterable, Identifiable {
    case attachments = "附件中心"
    case rules = "自动规则"
    case contacts = "通讯录"
    case scheduledSends = "定时发送"
    case templates = "发送模板"
    case themes = "主题外观"
    case storage = "存储与 iCloud"
    case mcp = "MCP · AI Agent"
    case license = "Pro 授权"
    case help = "使用帮助"

    public var id: String { rawValue }
}

public enum SidebarSelection: Hashable {
    case unifiedInbox
    case unread
    case starred
    case todoReminders
    case unifiedSent
    case unifiedDrafts
    case unifiedArchive
    case unifiedTrash
    case account(UUID)
    case folder(String)
    case tool(WorkspaceToolPage)
}

public enum MessageQuickFilter: String, CaseIterable, Identifiable {
    case all = "全部"
    case unread = "未读"
    case starred = "星标"
    case attachments = "含附件"

    public var id: String { rawValue }
}

public enum MessageSortOrder: String, CaseIterable, Identifiable {
    case newest = "最新优先"
    case oldest = "最早优先"
    case unreadFirst = "未读优先"
    case senderAsc = "发件人 A–Z"
    case largestFirst = "邮件大小"

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .newest: return "arrow.down.circle"
        case .oldest: return "arrow.up.circle"
        case .unreadFirst: return "envelope.badge"
        case .senderAsc: return "textformat.abc"
        case .largestFirst: return "internaldrive"
        }
    }
}

public enum ListDensity: String, CaseIterable, Identifiable {
    case comfortable = "舒适"
    case compact = "紧凑"

    public var id: String { rawValue }
}

public enum AppAppearance: String, CaseIterable, Identifiable {
    case system = "跟随系统"
    case light = "浅色"
    case dark = "深色"

    public var id: String { rawValue }

    public var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

public enum VisualVibe: String, CaseIterable, Identifiable {
    case swiss = "极简瑞士"
    case aurora = "流光暗夜"
    case warmPaper = "暖纸手账"
    case cyberMono = "终端极客"
    case inkBamboo = "松烟墨韵"
    case sakuraCream = "樱花奶霜"
    case amberSunset = "琥珀日落"
    case oceanMidnight = "深海午夜"

    public var id: String { rawValue }

    public var subtitle: String {
        switch self {
        case .swiss: return "清爽克制 · 原生高效"
        case .aurora: return "流动光晕 · 紫蓝星云"
        case .warmPaper: return "温暖书纸 · 衬线阅读"
        case .cyberMono: return "等宽锐利 · 霓虹青绿"
        case .inkBamboo: return "东方竹青 · 宣纸护眼"
        case .sakuraCream: return "柔雾樱粉 · 轻盈奶霜"
        case .amberSunset: return "暖杏金沙 · 落日琥珀"
        case .oceanMidnight: return "冰川雾蓝 · 静谧专注"
        }
    }

    public var symbol: String {
        switch self {
        case .swiss: return "square.grid.2x2"
        case .aurora: return "sparkles"
        case .warmPaper: return "book.pages"
        case .cyberMono: return "terminal"
        case .inkBamboo: return "leaf.fill"
        case .sakuraCream: return "camera.macro"
        case .amberSunset: return "sun.horizon.fill"
        case .oceanMidnight: return "water.waves"
        }
    }
}

public enum AutoSyncInterval: Int, CaseIterable, Identifiable {
    case manual = 0
    case oneMinute = 60
    case threeMinutes = 180
    case fiveMinutes = 300
    case fifteenMinutes = 900

    public var id: Int { rawValue }

    public var displayName: String {
        switch self {
        case .manual: return "仅手动收信"
        case .oneMinute: return "每 1 分钟"
        case .threeMinutes: return "每 3 分钟（推荐）"
        case .fiveMinutes: return "每 5 分钟"
        case .fifteenMinutes: return "每 15 分钟"
        }
    }

    public var shortLabel: String {
        switch self {
        case .manual: return "手动收信"
        case .oneMinute: return "每1分钟自动"
        case .threeMinutes: return "每3分钟自动"
        case .fiveMinutes: return "每5分钟自动"
        case .fifteenMinutes: return "每15分钟自动"
        }
    }
}

public struct ComposeContext: Identifiable {
    public let id = UUID()
    public var defaultAccountId: UUID?
    public var initialTo: String
    public var initialCc: String
    public var initialSubject: String
    public var initialBody: String
    public var initialAttachments: [OutgoingAttachment]
    public var quotedBlockHTML: String?
    public var quotedPlainTextFallback: String?
    public var quotedInlineAttachments: [OutgoingAttachment]
    public var quotedSummaryTitle: String?
    public var inReplyTo: String?
    public var references: String?
    public var existingDraftId: String?
    public var initialSendIndividually: Bool
    public var title: String

    public init(
        defaultAccountId: UUID? = nil,
        initialTo: String = "",
        initialCc: String = "",
        initialSubject: String = "",
        initialBody: String = "",
        initialAttachments: [OutgoingAttachment] = [],
        quotedBlockHTML: String? = nil,
        quotedPlainTextFallback: String? = nil,
        quotedInlineAttachments: [OutgoingAttachment] = [],
        quotedSummaryTitle: String? = nil,
        inReplyTo: String? = nil,
        references: String? = nil,
        existingDraftId: String? = nil,
        initialSendIndividually: Bool = false,
        title: String = "新建邮件"
    ) {
        self.defaultAccountId = defaultAccountId
        self.initialTo = initialTo
        self.initialCc = initialCc
        self.initialSubject = initialSubject
        self.initialBody = initialBody
        self.initialAttachments = initialAttachments
        self.quotedBlockHTML = quotedBlockHTML
        self.quotedPlainTextFallback = quotedPlainTextFallback
        self.quotedInlineAttachments = quotedInlineAttachments
        self.quotedSummaryTitle = quotedSummaryTitle
        self.inReplyTo = inReplyTo
        self.references = references
        self.existingDraftId = existingDraftId
        self.initialSendIndividually = initialSendIndividually
        self.title = title
    }
}

public struct PendingScheduledSend: Identifiable, Equatable {
    public let id: UUID
    public let recipientSummary: String
    public let accountName: String
    public var remainingSeconds: Int

    public init(id: UUID = UUID(), recipientSummary: String, accountName: String, remainingSeconds: Int) {
        self.id = id
        self.recipientSummary = recipientSummary
        self.accountName = accountName
        self.remainingSeconds = remainingSeconds
    }
}

public enum UndoSendDelay: Int, CaseIterable, Identifiable {
    case off = 0
    case fiveSeconds = 5
    case tenSeconds = 10

    public var id: Int { rawValue }

    public var displayName: String {
        switch self {
        case .off: return "关闭（立即发送）"
        case .fiveSeconds: return "5 秒内可撤销（推荐）"
        case .tenSeconds: return "10 秒内可撤销"
        }
    }

    public var shortLabel: String {
        switch self {
        case .off: return "关闭"
        case .fiveSeconds: return "5 秒"
        case .tenSeconds: return "10 秒"
        }
    }
}

public enum AutoMarkReadDelay: Int, CaseIterable, Identifiable {
    case immediate = 0
    case twoSeconds = 2
    case fiveSeconds = 5
    case manual = -1

    public var id: Int { rawValue }

    public var displayName: String {
        switch self {
        case .immediate: return "选中立即标为已读"
        case .twoSeconds: return "停留 2 秒后标为已读"
        case .fiveSeconds: return "停留 5 秒后标为已读"
        case .manual: return "不自动标为已读（手动）"
        }
    }

    public var shortLabel: String {
        switch self {
        case .immediate: return "立即"
        case .twoSeconds: return "2 秒"
        case .fiveSeconds: return "5 秒"
        case .manual: return "手动"
        }
    }
}

public struct BannerNotice: Identifiable, Equatable {
    public let id = UUID()
    public let isError: Bool
    public let message: String
    public let canUndoDelete: Bool

    public init(isError: Bool, message: String, canUndoDelete: Bool = false) {
        self.isError = isError
        self.message = message
        self.canUndoDelete = canUndoDelete
    }
}

@MainActor
@Observable
final class MailViewModel {
    // Core services (mutable to support live directory switching & iCloud restore)
    private var store: MailStore?
    private var engine: MailSyncEngine?
    private var secretStore: SecretStore = LocalEncryptedSecretStore(migrateFromLegacyKeychain: true)

    // Navigation & filters
    var selection: SidebarSelection = .unifiedInbox
    var quickFilter: MessageQuickFilter = .all
    var accountFilterId: UUID? = nil
    var searchQuery: String = ""

    // Data state
    var accounts: [MailAccount] = []
    private(set) var accountsById: [UUID: MailAccount] = [:]
    var foldersByAccount: [UUID: [MailFolder]] = [:]
    private(set) var foldersById: [String: MailFolder] = [:]
    var messages: [MailMessage] = []
    private(set) var visibleMessages: [MailMessage] = []
    private(set) var groupedMessages: [(title: String, items: [MailMessage])] = []
    private(set) var threadCountByMessageId: [String: Int] = [:]
    private(set) var primaryHighlightsByMessageId: [String: SmartHighlight] = [:]
    private(set) var unreadInCurrentList: Int = 0
    var templates: [MailTemplate] = []
    var rules: [MailRule] = []
    var contacts: [MailContact] = []
    var scheduledSends: [ScheduledSendJob] = []
    var savedSearches: [SavedSearchView] = []
    var signaturesByAccount: [UUID: [MailSignature]] = [:]
    var recentContacts: [EmailAddress] = []
    var selectedMessageId: String? = nil
    var selectedMessageDetail: MailMessage? = nil
    private(set) var selectedMessageHighlights: [SmartHighlight] = []
    var relatedThreadMessages: [MailMessage] = []
    var relatedCorrespondenceMessages: [MailMessage] = []
    private(set) var hasBootstrapped: Bool = false

    // Undo-Send State (5s/10s safety net)
    var pendingSend: PendingScheduledSend? = nil
    private var pendingSendTask: Task<Void, Never>? = nil
    private var pendingSendPayload: (draft: OutgoingMessage, existingDraftId: String?)? = nil

    // Counters
    var unifiedInboxUnread: Int = 0
    var totalUnread: Int = 0
    var totalStarred: Int = 0
    var todoReminderCount: Int = 0
    var totalAttachmentCount: Int = 0

    // Activity & sheets
    var syncingAccountIds: Set<UUID> = []
    private var consecutiveOutlookBusyFailures: [UUID: Int] = [:]
    var isLoadingDetail: Bool = false
    var isLoadingOlderMessages: Bool = false
    var showingAddAccount: Bool = false
    var showingCommandPalette: Bool = false
    var showingShortcutGuide: Bool = false
    var previewingEMLMessage: MailMessage? = nil
    var focusInEmailFindTrigger: Int = 0
    var editingAccount: MailAccount? = nil
    var bannerNotice: BannerNotice? = nil

    // UI Preferences & Personality State (persisted in UserDefaults)
    var listDensity: ListDensity = {
        if let raw = UserDefaults.standard.string(forKey: "unimail.listDensity"),
           let val = ListDensity(rawValue: raw) {
            return val
        }
        return .comfortable
    }() {
        didSet { UserDefaults.standard.set(listDensity.rawValue, forKey: "unimail.listDensity") }
    }

    /// Number of body preview snippet lines shown in the message list (0 = hidden, 1...3).
    var listPreviewLines: Int = {
        if UserDefaults.standard.object(forKey: "unimail.listPreviewLines") != nil {
            let val = UserDefaults.standard.integer(forKey: "unimail.listPreviewLines")
            return min(max(val, 0), 3)
        }
        return 1
    }() {
        didSet { UserDefaults.standard.set(listPreviewLines, forKey: "unimail.listPreviewLines") }
    }

    var groupListByDate: Bool = {
        if UserDefaults.standard.object(forKey: "unimail.groupListByDate") != nil {
            return UserDefaults.standard.bool(forKey: "unimail.groupListByDate")
        }
        return true
    }() {
        didSet { UserDefaults.standard.set(groupListByDate, forKey: "unimail.groupListByDate") }
    }

    var showListAvatars: Bool = {
        if UserDefaults.standard.object(forKey: "unimail.showListAvatars") != nil {
            return UserDefaults.standard.bool(forKey: "unimail.showListAvatars")
        }
        return false
    }() {
        didSet { UserDefaults.standard.set(showListAvatars, forKey: "unimail.showListAvatars") }
    }

    var showListSmartHighlights: Bool = {
        if UserDefaults.standard.object(forKey: "unimail.showListSmartHighlights") != nil {
            return UserDefaults.standard.bool(forKey: "unimail.showListSmartHighlights")
        }
        return false
    }() {
        didSet { UserDefaults.standard.set(showListSmartHighlights, forKey: "unimail.showListSmartHighlights") }
    }

    var showListAccountBadge: Bool = {
        if UserDefaults.standard.object(forKey: "unimail.showListAccountBadge") != nil {
            return UserDefaults.standard.bool(forKey: "unimail.showListAccountBadge")
        }
        return true
    }() {
        didSet { UserDefaults.standard.set(showListAccountBadge, forKey: "unimail.showListAccountBadge") }
    }

    var listSubjectFirst: Bool = {
        if UserDefaults.standard.object(forKey: "unimail.listSubjectFirst") != nil {
            return UserDefaults.standard.bool(forKey: "unimail.listSubjectFirst")
        }
        return false
    }() {
        didSet { UserDefaults.standard.set(listSubjectFirst, forKey: "unimail.listSubjectFirst") }
    }

    func resetListDisplayOptions() {
        listDensity = .comfortable
        listPreviewLines = 1
        groupListByDate = true
        groupByConversation = false
        showListAvatars = false
        showListSmartHighlights = false
        showListAccountBadge = true
        listSubjectFirst = false
    }

    var groupByConversation: Bool = {
        if UserDefaults.standard.object(forKey: "unimail.groupByConversation") != nil {
            return UserDefaults.standard.bool(forKey: "unimail.groupByConversation")
        }
        return false
    }() {
        didSet {
            UserDefaults.standard.set(groupByConversation, forKey: "unimail.groupByConversation")
            rebuildMessageDerivedCaches()
        }
    }

    var sortOrder: MessageSortOrder = {
        if let raw = UserDefaults.standard.string(forKey: "unimail.sortOrder"),
           let val = MessageSortOrder(rawValue: raw) {
            return val
        }
        return .newest
    }() {
        didSet {
            UserDefaults.standard.set(sortOrder.rawValue, forKey: "unimail.sortOrder")
            rebuildMessageDerivedCaches()
        }
    }

    var appearance: AppAppearance = {
        if let raw = UserDefaults.standard.string(forKey: "unimail.appearance"),
           let val = AppAppearance(rawValue: raw) {
            return val
        }
        return .system
    }() {
        didSet { UserDefaults.standard.set(appearance.rawValue, forKey: "unimail.appearance") }
    }

    var visualVibe: VisualVibe = {
        if let raw = UserDefaults.standard.string(forKey: "unimail.visualVibe"),
           let val = VisualVibe(rawValue: raw) {
            return val
        }
        return .aurora
    }() {
        didSet { UserDefaults.standard.set(visualVibe.rawValue, forKey: "unimail.visualVibe") }
    }

    var autoLoadRemoteImages: Bool = {
        if UserDefaults.standard.object(forKey: "unimail.autoLoadRemoteImages") != nil {
            return UserDefaults.standard.bool(forKey: "unimail.autoLoadRemoteImages")
        }
        return true
    }() {
        didSet { UserDefaults.standard.set(autoLoadRemoteImages, forKey: "unimail.autoLoadRemoteImages") }
    }

    var stripTrackingPixels: Bool = {
        if UserDefaults.standard.object(forKey: "unimail.stripTrackingPixels") != nil {
            return UserDefaults.standard.bool(forKey: "unimail.stripTrackingPixels")
        }
        return true
    }() {
        didSet { UserDefaults.standard.set(stripTrackingPixels, forKey: "unimail.stripTrackingPixels") }
    }

    var enableIMAPIdlePush: Bool = {
        if UserDefaults.standard.object(forKey: "unimail.enableIMAPIdlePush") != nil {
            return UserDefaults.standard.bool(forKey: "unimail.enableIMAPIdlePush")
        }
        return true
    }() {
        didSet {
            UserDefaults.standard.set(enableIMAPIdlePush, forKey: "unimail.enableIMAPIdlePush")
            restartIMAPIdleWatchers()
        }
    }

    var preferRichTextCompose: Bool = {
        if UserDefaults.standard.object(forKey: "unimail.preferRichTextCompose") != nil {
            return UserDefaults.standard.bool(forKey: "unimail.preferRichTextCompose")
        }
        return true
    }() {
        didSet { UserDefaults.standard.set(preferRichTextCompose, forKey: "unimail.preferRichTextCompose") }
    }

    var isAppLockEnabled: Bool = {
        UserDefaults.standard.bool(forKey: "unimail.appLockEnabled")
    }() {
        didSet { UserDefaults.standard.set(isAppLockEnabled, forKey: "unimail.appLockEnabled") }
    }

    /// Decoupled from manual locking (`⌘⌃L`): default OFF so cold-launching never surprises the user.
    var lockOnLaunch: Bool = {
        UserDefaults.standard.bool(forKey: "unimail.lockOnLaunch")
    }() {
        didSet { UserDefaults.standard.set(lockOnLaunch, forKey: "unimail.lockOnLaunch") }
    }

    var autoMarkReadDelay: AutoMarkReadDelay = {
        if UserDefaults.standard.object(forKey: "unimail.autoMarkReadDelay") != nil {
            let raw = UserDefaults.standard.integer(forKey: "unimail.autoMarkReadDelay")
            return AutoMarkReadDelay(rawValue: raw) ?? .immediate
        }
        return .immediate
    }() {
        didSet { UserDefaults.standard.set(autoMarkReadDelay.rawValue, forKey: "unimail.autoMarkReadDelay") }
    }

    private var delayedMarkReadTask: Task<Void, Never>? = nil
    private var loadingDetailMessageId: String? = nil
    private var manualReadOverrideIds: Set<String> = []

    struct MessageMutationPatch: Equatable {
        var isRead: Bool? = nil
        var isStarred: Bool? = nil
        var colorLabel: MailLabelColor?? = nil
        var snoozeUntil: Date?? = nil
        var privateNote: String?? = nil
        var readReceiptSent: Bool? = nil
    }

    /// Lightweight mutation mirror so open standalone reader windows stay live-synced
    /// even after the main window switches to a different folder.
    var messageMutationPatches: [String: MessageMutationPatch] = [:]

    var isLocked: Bool = false {
        didSet {
            guard isLocked != oldValue else { return }
            if isLocked {
                cancelDelayedMarkRead()
            }
            MessageReaderWindowManager.shared.setPrivacyLocked(isLocked)
            ComposeWindowManager.shared.setPrivacyLocked(isLocked)
        }
    }
    var lockErrorMessage: String? = nil
    var idleConnectedAccountIds: Set<UUID> = []

    // Commercial Offline Ed25519 License State (disabled for free public launch — all features unlocked)
    static let commercialLicensingEnabled: Bool = false
    static let freeRealAccountLimit: Int = 2
    var activeLicense: VerifiedLicense? = LicenseStorage.loadVerifiedLicense()

    var isProUnlocked: Bool {
        !Self.commercialLicensingEnabled || activeLicense != nil
    }

    var canAddMoreRealAccounts: Bool {
        isProUnlocked || accounts.filter { !$0.isDemo }.count < Self.freeRealAccountLimit
    }

    func isThemeUnlocked(_ vibe: VisualVibe) -> Bool {
        isProUnlocked || vibe == .swiss || vibe == .aurora
    }

    @discardableResult
    func activateLicense(rawKey: String) -> Result<VerifiedLicense, Error> {
        do {
            let verified = try LicenseStorage.saveVerifiedLicense(rawKey)
            self.activeLicense = verified
            showBanner("已成功激活 \(verified.tier.displayName)（#\(verified.licenseId)）！", isError: false)
            return .success(verified)
        } catch {
            return .failure(error)
        }
    }

    func deactivateLicense() {
        LicenseStorage.clearLicense()
        self.activeLicense = nil
        if !isThemeUnlocked(visualVibe) {
            visualVibe = .aurora
        }
        showBanner("已取消本机的 Pro 授权激活（本地邮件数据均已保留）", isError: false)
    }

    func requestAddAccountFlow() {
        if canAddMoreRealAccounts {
            showingAddAccount = true
        } else {
            showBanner("免费版最多接入 \(Self.freeRealAccountLimit) 个真实邮箱，升级 UniMail Pro 即可解锁无限邮箱", isError: false)
            openTool(.license)
        }
    }

    var readerFontScale: Double = {
        let saved = UserDefaults.standard.double(forKey: "unimail.readerFontScale")
        return (saved >= 0.85 && saved <= 1.35) ? saved : 1.0
    }() {
        didSet { UserDefaults.standard.set(readerFontScale, forKey: "unimail.readerFontScale") }
    }

    var undoSendDelay: UndoSendDelay = {
        if UserDefaults.standard.object(forKey: "unimail.undoSendDelay") != nil {
            let raw = UserDefaults.standard.integer(forKey: "unimail.undoSendDelay")
            return UndoSendDelay(rawValue: raw) ?? .fiveSeconds
        }
        return .fiveSeconds
    }() {
        didSet { UserDefaults.standard.set(undoSendDelay.rawValue, forKey: "unimail.undoSendDelay") }
    }

    var isZenFocusMode: Bool = false
    var focusQuickReplyTrigger: Int = 0
    var focusSearchTrigger: Int = 0
    var keyboardScrollTrigger: Int = 0

    // Per-message inline quick-reply drafts (never lost when switching emails)
    var quickReplyDrafts: [String: String] = [:]

    // Debounced search handle
    private var searchDebounceTask: Task<Void, Never>? = nil

    // Auto-Fetch & Desktop Alerts (persisted in UserDefaults)
    var autoSyncInterval: AutoSyncInterval = {
        if UserDefaults.standard.object(forKey: "unimail.autoSyncInterval") != nil {
            let raw = UserDefaults.standard.integer(forKey: "unimail.autoSyncInterval")
            return AutoSyncInterval(rawValue: raw) ?? .threeMinutes
        }
        return .threeMinutes
    }() {
        didSet {
            UserDefaults.standard.set(autoSyncInterval.rawValue, forKey: "unimail.autoSyncInterval")
            restartAutoSyncScheduler()
        }
    }

    var enableNewMailNotifications: Bool = {
        if UserDefaults.standard.object(forKey: "unimail.enableNotifications") != nil {
            return UserDefaults.standard.bool(forKey: "unimail.enableNotifications")
        }
        return true
    }() {
        didSet {
            UserDefaults.standard.set(enableNewMailNotifications, forKey: "unimail.enableNotifications")
            if enableNewMailNotifications {
                DesktopNotificationService.requestAuthorizationIfNeeded()
            }
        }
    }

    var showDockUnreadBadge: Bool = {
        if UserDefaults.standard.object(forKey: "unimail.showDockBadge") != nil {
            return UserDefaults.standard.bool(forKey: "unimail.showDockBadge")
        }
        return false
    }() {
        didSet {
            UserDefaults.standard.set(showDockUnreadBadge, forKey: "unimail.showDockBadge")
            DesktopNotificationService.updateDockBadge(unreadCount: unifiedInboxUnread, enabled: showDockUnreadBadge)
        }
    }

    // Storage & iCloud State
    var activeStorageDirectory: URL = StorageLocationManager.activeDataDirectory()
    var storageUsageBytes: Int64 = 0
    var autoBackupToICloud: Bool = StorageLocationManager.loadConfig().autoBackupToICloud {
        didSet {
            var cfg = StorageLocationManager.loadConfig()
            cfg.autoBackupToICloud = autoBackupToICloud
            try? StorageLocationManager.saveConfig(cfg)
        }
    }
    var iCloudBackupSummary: ICloudBackupSummary? = nil
    var isBusyStorageOperation: Bool = false

    var isICloudDriveAvailable: Bool {
        StorageLocationManager.isICloudDriveAvailable
    }

    var isUsingCustomStorage: Bool {
        activeStorageDirectory.standardizedFileURL.path != StorageLocationManager.defaultApplicationSupportDirectory.standardizedFileURL.path
    }

    var isUsingICloudAsLiveDirectory: Bool {
        activeStorageDirectory.standardizedFileURL.path == StorageLocationManager.iCloudUniMailDirectory.standardizedFileURL.path
    }

    // Background scheduler handles
    private var autoSyncTask: Task<Void, Never>? = nil
    private var scheduledSendPollTask: Task<Void, Never>? = nil
    private var idleTasksByAccount: [UUID: Task<Void, Never>] = [:]
    private var wakeObserver: NSObjectProtocol? = nil

    // Batch Selection State
    var isSelectionMode: Bool = false
    var checkedMessageIds: Set<String> = []
    var selectionAnchorId: String? = nil

    // Undo Buffer (supports single/batch Delete AND single/batch Archive with genuine cancellable remote IMAP delay!)
    private enum UndoableAction {
        case deleted([MailMessage])
        case archived([MailMessage])
    }
    private var lastUndoableAction: UndoableAction? = nil
    private var pendingRemoteMutationTask: Task<Void, Never>? = nil
    private var pendingRemoteMutationFlush: (@Sendable () async -> Void)? = nil
    private var reloadGeneration: UInt64 = 0

    var hasUndoableAction: Bool { lastUndoableAction != nil }

    /// Current ambient mood color derived from active account or selected email.
    var activeAuraColor: Color {
        if case .account(let accId) = selection, let acc = account(for: accId) {
            return acc.color.swiftUIColor
        }
        if let filterId = accountFilterId, let acc = account(for: filterId) {
            return acc.color.swiftUIColor
        }
        if let msg = selectedMessageDetail, let acc = account(for: msg.accountId) {
            return acc.color.swiftUIColor
        }
        return Color.accentColor
    }

    var canSelectPreviousMessage: Bool {
        guard let id = selectedMessageId,
              let idx = visibleMessages.firstIndex(where: { $0.id == id }) else { return false }
        return idx > 0
    }

    var canSelectNextMessage: Bool {
        guard let id = selectedMessageId,
              let idx = visibleMessages.firstIndex(where: { $0.id == id }) else { return false }
        return idx + 1 < visibleMessages.count
    }

    var isAnySyncing: Bool { !syncingAccountIds.isEmpty }
    var hasDemoAccounts: Bool { accounts.contains(where: { $0.isDemo }) }

    /// Consistent disambiguated labels across all accounts (#10):
    /// e.g. two "Gmail" accounts display as `Gmail (yufei.0602)` and `Gmail (eiaha.rich)` everywhere.
    var accountDisambiguatedLabels: [UUID: String] {
        MailAccount.disambiguatedLabels(for: accounts)
    }

    func disambiguatedLabel(for account: MailAccount) -> String {
        accountDisambiguatedLabels[account.id] ?? account.displayName
    }

    func disambiguatedLabel(forAccountId accountId: UUID) -> String {
        if let acc = account(for: accountId) {
            return disambiguatedLabel(for: acc)
        }
        return ""
    }

    /// Saved Attachment Center filter when jumping out to "搜索含附件的邮件" (#04).
    struct AttachmentReturnContext: Equatable {
        let category: AttachmentCategory
        let search: String
        let accountId: UUID?
    }
    var attachmentReturnContext: AttachmentReturnContext? = nil
    var restoredAttachmentFilter: AttachmentReturnContext? = nil
    var expandCorrespondenceTrigger: Int = 0
    var correspondenceHighlightedQuery: String = ""

    func searchMessagesWithAttachments(category: AttachmentCategory, search: String, accountId: UUID?) {
        attachmentReturnContext = AttachmentReturnContext(category: category, search: search, accountId: accountId)
        accountFilterId = accountId
        selection = .unifiedInbox
        let trimmed = search.trimmingCharacters(in: .whitespacesAndNewlines)
        searchQuery = trimmed.isEmpty ? "has:attachment" : "has:attachment \(trimmed)"
        quickFilter = .attachments
        Task { await reloadMessages() }
    }

    func returnToAttachmentsFromSearch() {
        restoredAttachmentFilter = attachmentReturnContext
        attachmentReturnContext = nil
        searchQuery = ""
        quickFilter = .all
        openTool(.attachments)
    }

    /// Jumps to unified search for an extracted ticket/receipt/tracking identifier (#13).
    func searchRelatedCorrespondence(for query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        attachmentReturnContext = nil
        accountFilterId = nil
        quickFilter = .all
        selection = .unifiedInbox
        searchQuery = trimmed
        Task { await reloadMessages() }
    }

    /// Selects a message (if needed) and immediately expands the correspondence drawer with search-hit badges (#09).
    func openCorrespondence(for message: MailMessage) {
        correspondenceHighlightedQuery = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if selectedMessageId != message.id {
            Task {
                await selectMessage(id: message.id, autoMarkRead: false)
                expandCorrespondenceTrigger &+= 1
            }
        } else {
            expandCorrespondenceTrigger &+= 1
        }
    }

    var activeToolPage: WorkspaceToolPage? {
        if case .tool(let page) = selection { return page }
        return nil
    }

    func openTool(_ page: WorkspaceToolPage) {
        cancelDelayedMarkRead()
        searchDebounceTask?.cancel()
        searchDebounceTask = nil
        reloadGeneration &+= 1
        selection = .tool(page)
        isSelectionMode = false
        checkedMessageIds.removeAll()
        if isZenFocusMode { isZenFocusMode = false }
    }

    private func cancelDelayedMarkRead() {
        delayedMarkReadTask?.cancel()
        delayedMarkReadTask = nil
    }

    private func canAutoMarkReadMainWindow() -> Bool {
        NSApp.isActive && !isLocked && activeToolPage == nil && (NSApp.mainWindow?.isVisible ?? false)
    }

    private func recordMessageMutation(
        id: String,
        isRead: Bool? = nil,
        isStarred: Bool? = nil,
        colorLabel: MailLabelColor?? = nil,
        snoozeUntil: Date?? = nil,
        privateNote: String?? = nil,
        readReceiptSent: Bool? = nil
    ) {
        var patch = messageMutationPatches[id] ?? MessageMutationPatch()
        if let isRead { patch.isRead = isRead }
        if let isStarred { patch.isStarred = isStarred }
        if let colorLabel { patch.colorLabel = colorLabel }
        if let snoozeUntil { patch.snoozeUntil = snoozeUntil }
        if let privateNote { patch.privateNote = privateNote }
        if let readReceiptSent { patch.readReceiptSent = readReceiptSent }
        if messageMutationPatches.count > 1000 && messageMutationPatches[id] == nil {
            messageMutationPatches.removeAll(keepingCapacity: true)
        }
        messageMutationPatches[id] = patch
    }

    var selectionTitle: String {
        switch selection {
        case .unifiedInbox: return "统一收件箱"
        case .unread: return "全部未读"
        case .starred: return "星标邮件"
        case .todoReminders: return "待办提醒"
        case .unifiedSent: return "全部已发送"
        case .unifiedDrafts: return "全部草稿"
        case .unifiedArchive: return "全部归档"
        case .unifiedTrash: return "废纸篓"
        case .account(let id):
            return account(for: id)?.displayName ?? "账号收件箱"
        case .folder(let folderId):
            return folder(for: folderId)?.displayName ?? "文件夹"
        case .tool(let page):
            return page.rawValue
        }
    }

    var isUnifiedView: Bool {
        switch selection {
        case .unifiedInbox, .unread, .starred, .todoReminders, .unifiedSent, .unifiedDrafts, .unifiedArchive, .unifiedTrash:
            return true
        case .account, .folder, .tool:
            return false
        }
    }

    func account(for id: UUID) -> MailAccount? {
        accountsById[id] ?? accounts.first(where: { $0.id == id })
    }

    func folder(for id: String) -> MailFolder? {
        foldersById[id]
    }

    private func rebuildMessageDerivedCaches() {
        var displayList: [MailMessage] = []
        var countsById: [String: Int] = [:]

        if groupByConversation {
            var threadIndexByKey: [String: Int] = [:]
            var countsByKey: [String: Int] = [:]
            var hasUnreadByKey: [String: Bool] = [:]
            displayList.reserveCapacity(messages.count)
            // messages are already ordered newest-first from SQLite
            for msg in messages {
                let norm = MailStore.normalizeThreadSubject(msg.subject)
                let key = norm.isEmpty ? "single:\(msg.id)" : "\(msg.accountId.uuidString)::\(norm)"
                if let existingIdx = threadIndexByKey[key] {
                    countsByKey[key, default: 1] += 1
                    if !msg.isRead {
                        hasUnreadByKey[key] = true
                        displayList[existingIdx].isRead = false
                    }
                    if msg.isStarred && !displayList[existingIdx].isStarred {
                        displayList[existingIdx].isStarred = true
                    }
                    if msg.hasAttachments && !displayList[existingIdx].hasAttachments {
                        displayList[existingIdx].hasAttachments = true
                    }
                } else {
                    threadIndexByKey[key] = displayList.count
                    countsByKey[key] = 1
                    hasUnreadByKey[key] = !msg.isRead
                    displayList.append(msg)
                }
            }
            for (key, idx) in threadIndexByKey {
                let c = countsByKey[key] ?? 1
                if c > 1 {
                    countsById[displayList[idx].id] = c
                }
            }
        } else {
            displayList = messages
        }

        // Apply user-selected sort order & build display sections
        let sections: [(title: String, items: [MailMessage])]
        switch sortOrder {
        case .newest:
            let dict = Dictionary(grouping: displayList) { MailDateGroup.classify($0.date) }
            sections = MailDateGroup.allCases.compactMap { group in
                guard let items = dict[group], !items.isEmpty else { return nil }
                return (group.rawValue, items)
            }
        case .oldest:
            displayList.sort { $0.date < $1.date }
            let dict = Dictionary(grouping: displayList) { MailDateGroup.classify($0.date) }
            sections = MailDateGroup.allCases.reversed().compactMap { group in
                guard let items = dict[group], !items.isEmpty else { return nil }
                return (group.rawValue, items)
            }
        case .unreadFirst:
            let unread = displayList.filter { !$0.isRead }
            let read = displayList.filter { $0.isRead }
            displayList = unread + read
            var s: [(String, [MailMessage])] = []
            if !unread.isEmpty { s.append(("__unread__", unread)) }
            if !read.isEmpty { s.append(("__read__", read)) }
            sections = s
        case .senderAsc:
            displayList.sort {
                let lhs = $0.from.displayLabel.localizedLowercase
                let rhs = $1.from.displayLabel.localizedLowercase
                if lhs != rhs { return lhs < rhs }
                return $0.date > $1.date
            }
            sections = displayList.isEmpty ? [] : [("__sender_asc__", displayList)]
        case .largestFirst:
            displayList.sort {
                if $0.size != $1.size { return $0.size > $1.size }
                return $0.date > $1.date
            }
            sections = displayList.isEmpty ? [] : [("__largest_first__", displayList)]
        }

        self.visibleMessages = displayList
        self.threadCountByMessageId = countsById
        self.groupedMessages = sections
        var highlights: [String: SmartHighlight] = [:]
        highlights.reserveCapacity(displayList.count / 4)
        var unreadCount = 0
        for msg in messages {
            if !msg.isRead { unreadCount += 1 }
        }
        for msg in displayList {
            let items = SmartContentExtractor.extract(subject: msg.subject, text: msg.snippet)
            if let hit = items.first(where: { $0.kind == .verificationCode || $0.kind == .trackingNumber }) {
                highlights[msg.id] = hit
            }
        }
        self.primaryHighlightsByMessageId = highlights
        self.unreadInCurrentList = unreadCount
    }

    private func updateFoldersCache(from allFolders: [MailFolder]) {
        var grouped: [UUID: [MailFolder]] = [:]
        var byId: [String: MailFolder] = [:]
        byId.reserveCapacity(allFolders.count)
        for f in allFolders {
            grouped[f.accountId, default: []].append(f)
            byId[f.id] = f
        }
        self.foldersByAccount = grouped
        self.foldersById = byId
    }

    func computeHighlights(for message: MailMessage) -> [SmartHighlight] {
        let sourceText: String
        if let text = message.textBody, !text.isEmpty {
            sourceText = text
        } else if let html = message.htmlBody, !html.isEmpty {
            sourceText = MIMEParser.stripHTML(html.count > 12000 ? String(html.prefix(12000)) : html)
        } else {
            sourceText = message.snippet
        }
        return SmartContentExtractor.extract(subject: message.subject, text: sourceText)
    }

    // MARK: - Lifecycle

    func bootstrap() async {
        guard store == nil else { return }
        if isAppLockEnabled && lockOnLaunch {
            self.isLocked = true
        }
        defer { self.hasBootstrapped = true }
        do {
            let db = try MailStore()
            self.store = db
            self.engine = MailSyncEngine(store: db, secretStore: secretStore)
            await reloadAll()
            self.hasBootstrapped = true

            if enableNewMailNotifications {
                DesktopNotificationService.requestAuthorizationIfNeeded()
            }
            DesktopNotificationService.installClickHandler { [weak self] messageId in
                Task { @MainActor [weak self] in
                    await self?.jumpToMessage(id: messageId)
                }
            }

            // Start periodic background auto-fetch loop, IMAP IDLE real-time push, scheduled-send dispatcher & wake-from-sleep listener
            restartAutoSyncScheduler()
            restartIMAPIdleWatchers()
            startScheduledSendDispatcher()
            installWakeObserver()

            // Silent startup sync if user has real accounts and auto-sync is enabled
            if autoSyncInterval != .manual && accounts.contains(where: { $0.isEnabled && !$0.isDemo }) {
                Task { [weak self] in
                    try? await Task.sleep(for: .seconds(1.5))
                    await self?.syncAllAccounts(silent: true)
                }
            }
        } catch {
            showBanner(error.localizedDescription, isError: true)
        }
    }

    func restartAutoSyncScheduler() {
        autoSyncTask?.cancel()
        autoSyncTask = nil

        let seconds = autoSyncInterval.rawValue
        guard seconds > 0 else { return }

        autoSyncTask = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: .seconds(seconds))
                } catch {
                    break
                }
                guard !Task.isCancelled, let self else { break }
                if !self.isAnySyncing && self.accounts.contains(where: { $0.isEnabled && !$0.isDemo }) {
                    await self.syncAllAccounts(silent: true)
                }
            }
        }
    }

    private func installWakeObserver() {
        guard wakeObserver == nil else { return }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self,
                      self.autoSyncInterval != .manual,
                      self.accounts.contains(where: { $0.isEnabled && !$0.isDemo }) else {
                    return
                }
                try? await Task.sleep(for: .seconds(3))
                await self.syncAllAccounts(silent: true)
            }
        }
    }

    func reloadAll(refreshContacts: Bool = true) async {
        guard let store else { return }
        do {
            let accs = try await store.fetchAccounts()
            self.accounts = accs
            self.accountsById = Dictionary(uniqueKeysWithValues: accs.map { ($0.id, $0) })
            self.templates = (try? await store.fetchTemplates()) ?? BuiltInTemplates.all
            self.rules = (try? await store.fetchRules()) ?? []
            self.contacts = (try? await store.fetchContacts()) ?? []
            self.scheduledSends = (try? await store.fetchScheduledSends()) ?? []
            self.savedSearches = (try? await store.fetchSavedSearches()) ?? []
            let allSigs = (try? await store.fetchSignatures()) ?? []
            var sigMap = Dictionary(grouping: allSigs, by: \.accountId)
            // Seamless one-time migration of any legacy UserDefaults signature into multi-signature SQLite table
            for acc in accs where (sigMap[acc.id]?.isEmpty ?? true) {
                let legacy = UserDefaults.standard.string(forKey: "unimail.signature.\(acc.id.uuidString)") ?? ""
                if !legacy.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    let migrated = MailSignature(accountId: acc.id, name: "默认签名", content: legacy, isDefault: true)
                    try? await store.upsertSignature(migrated)
                    sigMap[acc.id] = [migrated]
                }
            }
            self.signaturesByAccount = sigMap

            let allFolders = try await store.fetchFolders()
            updateFoldersCache(from: allFolders)

            let counts = try await store.unreadCounts()
            self.unifiedInboxUnread = counts.inbox
            self.totalUnread = counts.totalUnread
            self.totalStarred = counts.starred
            self.todoReminderCount = (try? await store.todoAndLabeledCount()) ?? 0
            self.totalAttachmentCount = (try? await store.totalAttachmentCount()) ?? 0
            DesktopNotificationService.updateDockBadge(unreadCount: counts.inbox, enabled: showDockUnreadBadge)

            await reloadMessages()

            // Mine recent contacts lazily without delaying list display, prioritizing saved Contacts
            if refreshContacts {
                let savedContacts = self.contacts.map(\.asEmailAddress)
                Task { [weak self] in
                    guard let self, let store = self.store else { return }
                    let mined = (try? await store.fetchRecentContacts()) ?? []
                    var seen = Set<String>()
                    var merged: [EmailAddress] = []
                    for addr in savedContacts + mined {
                        let key = addr.address.lowercased()
                        if seen.insert(key).inserted {
                            merged.append(addr)
                        }
                    }
                    self.recentContacts = merged
                }
            }
        } catch {
            showBanner(error.localizedDescription, isError: true)
        }
    }

    func navigate(to target: SidebarSelection) {
        selection = target
        isSelectionMode = false
        checkedMessageIds.removeAll()
        if case .unifiedInbox = target {
            accountFilterId = nil
        }
        Task { await reloadMessages() }
    }

    func reloadMessages() async {
        searchDebounceTask?.cancel()
        searchDebounceTask = nil
        guard let store else { return }
        if case .tool = selection { return }
        reloadGeneration &+= 1
        let gen = reloadGeneration
        do {
            var folderId: String? = nil
            var folderRole: FolderRole? = nil
            var targetAccountId: UUID? = isUnifiedView ? accountFilterId : nil
            var unreadOnly = (quickFilter == .unread)
            var starredOnly = (quickFilter == .starred)
            let attachmentsOnly = (quickFilter == .attachments)

            let fetched: [MailMessage]
            if case .todoReminders = selection {
                var items = try await store.fetchTodoAndLabeledMessages(accountId: targetAccountId)
                if unreadOnly { items = items.filter { !$0.isRead } }
                if starredOnly { items = items.filter(\.isStarred) }
                if attachmentsOnly { items = items.filter(\.hasAttachments) }
                let trimmedQ = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                if !trimmedQ.isEmpty {
                    items = items.filter {
                        $0.subject.lowercased().contains(trimmedQ)
                            || $0.from.displayLabel.lowercased().contains(trimmedQ)
                            || $0.from.address.lowercased().contains(trimmedQ)
                            || $0.snippet.lowercased().contains(trimmedQ)
                            || ($0.colorLabel?.displayName.lowercased().contains(trimmedQ) ?? false)
                            || ($0.privateNote?.lowercased().contains(trimmedQ) ?? false)
                    }
                }
                fetched = items
            } else {
                switch selection {
                case .unifiedInbox:
                    folderRole = .inbox
                case .unread:
                    unreadOnly = true
                case .starred:
                    starredOnly = true
                case .todoReminders:
                    break
                case .unifiedSent:
                    folderRole = .sent
                case .unifiedDrafts:
                    folderRole = .drafts
                case .unifiedArchive:
                    folderRole = .archive
                case .unifiedTrash:
                    folderRole = .trash
                case .account(let accId):
                    targetAccountId = accId
                    folderRole = .inbox
                case .folder(let fId):
                    folderId = fId
                case .tool:
                    break
                }

                fetched = try await store.fetchMessages(
                    folderId: folderId,
                    folderRole: folderRole,
                    accountId: targetAccountId,
                    unreadOnly: unreadOnly,
                    starredOnly: starredOnly,
                    attachmentsOnly: attachmentsOnly,
                    searchQuery: searchQuery
                )
            }
            // Discard stale query results if a newer navigation/search reload started while awaiting SQLite
            guard gen == reloadGeneration else { return }
            self.messages = fetched
            if !messageMutationPatches.isEmpty {
                for row in fetched where messageMutationPatches[row.id] != nil {
                    messageMutationPatches[row.id] = MessageMutationPatch(
                        isRead: row.isRead,
                        isStarred: row.isStarred,
                        colorLabel: .some(row.colorLabel),
                        snoozeUntil: .some(row.snoozeUntil),
                        privateNote: .some(row.privateNote),
                        readReceiptSent: row.readReceiptSent
                    )
                }
            }
            rebuildMessageDerivedCaches()

            let previousId = selectedMessageId
            if let selId = selectedMessageId {
                if !fetched.contains(where: { $0.id == selId }) {
                    self.selectedMessageId = visibleMessages.first?.id
                }
            } else {
                self.selectedMessageId = visibleMessages.first?.id
            }

            if let currentId = selectedMessageId {
                // Never re-invoke selectMessage while this exact message is already downloading its body from IMAP
                if loadingDetailMessageId == currentId {
                    // Keep the in-flight detail load undisturbed
                } else if previousId == currentId,
                   var existing = self.selectedMessageDetail,
                   existing.id == currentId,
                   existing.isBodyLoaded {
                    if let freshRow = fetched.first(where: { $0.id == currentId }),
                       (existing.isRead != freshRow.isRead
                        || existing.isStarred != freshRow.isStarred
                        || existing.hasAttachments != freshRow.hasAttachments
                        || existing.colorLabel != freshRow.colorLabel
                        || existing.snoozeUntil != freshRow.snoozeUntil
                        || existing.privateNote != freshRow.privateNote
                        || existing.readReceiptSent != freshRow.readReceiptSent) {
                        existing.isRead = freshRow.isRead
                        existing.isStarred = freshRow.isStarred
                        existing.hasAttachments = freshRow.hasAttachments
                        existing.colorLabel = freshRow.colorLabel
                        existing.snoozeUntil = freshRow.snoozeUntil
                        existing.privateNote = freshRow.privateNote
                        existing.readReceiptSent = freshRow.readReceiptSent
                        self.selectedMessageDetail = existing
                    }
                    let thread = (try? await store.fetchRelatedThreadMessages(for: existing)) ?? []
                    let nextThread = thread.count > 1 ? thread : []
                    if self.selectedMessageId == currentId && self.relatedThreadMessages.map(\.id) != nextThread.map(\.id) {
                        self.relatedThreadMessages = nextThread
                    }
                } else {
                    await selectMessage(id: currentId, autoMarkRead: false)
                }
            } else {
                self.selectedMessageDetail = nil
                self.selectedMessageHighlights = []
                self.relatedThreadMessages = []
            }
        } catch {
            showBanner(error.localizedDescription, isError: true)
        }
    }

    private func triggerAutoMarkReadIfConfigured(for message: MailMessage, account acc: MailAccount, folder targetFolder: MailFolder?) async {
        cancelDelayedMarkRead()
        guard !message.isRead else { return }
        switch autoMarkReadDelay {
        case .manual:
            return
        case .immediate:
            guard canAutoMarkReadMainWindow() else { return }
            await commitAutoMarkRead(message: message, account: acc, folder: targetFolder)
        case .twoSeconds, .fiveSeconds:
            let delaySeconds = autoMarkReadDelay.rawValue
            let targetId = message.id
            delayedMarkReadTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(delaySeconds))
                guard !Task.isCancelled,
                      let self,
                      self.selectedMessageId == targetId,
                      self.canAutoMarkReadMainWindow(),
                      !self.manualReadOverrideIds.contains(targetId) else {
                    return
                }
                if let detail = self.selectedMessageDetail, detail.id == targetId, detail.isRead {
                    return
                }
                await self.commitAutoMarkRead(message: message, account: acc, folder: targetFolder)
            }
        }
    }

    private func commitAutoMarkRead(message: MailMessage, account acc: MailAccount, folder targetFolder: MailFolder?) async {
        guard let store, let engine else { return }
        let id = message.id
        if var detail = selectedMessageDetail, detail.id == id {
            detail.isRead = true
            selectedMessageDetail = detail
        }
        try? await store.setMessageRead(id: id, isRead: true)
        await refreshCountsAndRow(messageId: id, isRead: true)
        let bgEngine = engine
        Task.detached(priority: .utility) {
            await bgEngine.pushRemoteRead(message: message, isRead: true, account: acc, folder: targetFolder)
        }
    }

    func selectMessage(id: String?, autoMarkRead: Bool = true) async {
        cancelDelayedMarkRead()
        self.selectedMessageId = id
        guard let id, let engine else {
            self.selectedMessageDetail = nil
            self.selectedMessageHighlights = []
            self.relatedThreadMessages = []
            self.relatedCorrespondenceMessages = []
            return
        }
        manualReadOverrideIds.remove(id)

        // Fast-path: exact same email is already loaded in full — never overwrite with a body-less summary
        if let existing = self.selectedMessageDetail, existing.id == id, existing.isBodyLoaded {
            if autoMarkRead && !existing.isRead, let acc = account(for: existing.accountId) {
                let targetFolder = folder(for: existing.folderId)
                await triggerAutoMarkReadIfConfigured(for: existing, account: acc, folder: targetFolder)
            }
            return
        }

        var resolvedMsg = messages.first(where: { $0.id == id })
        if resolvedMsg == nil, let store {
            resolvedMsg = try? await store.fetchMessageDetail(id: id)
            guard self.selectedMessageId == id else { return }
        }
        guard let listMsg = resolvedMsg,
              let acc = account(for: listMsg.accountId) else {
            self.selectedMessageDetail = nil
            self.selectedMessageHighlights = []
            self.relatedThreadMessages = []
            self.relatedCorrespondenceMessages = []
            return
        }

        let targetFolder = folder(for: listMsg.folderId)

        // Atomic local-cached path (<1ms SQLite read):
        // Load full body, attachments, highlights, and related thread BEFORE updating UI state so
        // the right-hand reader paints ONCE with zero snippet-to-HTML flash or header height shift.
        if (listMsg.isBodyLoaded || acc.isDemo), let store {
            let fullDetail: MailMessage
            if listMsg.htmlBody != nil || listMsg.textBody != nil {
                fullDetail = listMsg
            } else {
                fullDetail = (try? await store.fetchMessageDetail(id: id)) ?? listMsg
            }
            let thread = (try? await store.fetchRelatedThreadMessages(for: fullDetail)) ?? []
            let correspondence = (try? await store.fetchCorrespondenceMessages(for: fullDetail)) ?? []
            guard self.selectedMessageId == id else { return }

            var finalDetail = fullDetail
            if autoMarkRead && autoMarkReadDelay == .immediate && canAutoMarkReadMainWindow() && !manualReadOverrideIds.contains(id) {
                finalDetail.isRead = true
            }
            self.isLoadingDetail = false
            self.selectedMessageDetail = finalDetail
            self.selectedMessageHighlights = computeHighlights(for: finalDetail)
            self.relatedThreadMessages = thread
            self.relatedCorrespondenceMessages = correspondence

            if autoMarkRead && !listMsg.isRead && !manualReadOverrideIds.contains(id) {
                await triggerAutoMarkReadIfConfigured(for: listMsg, account: acc, folder: targetFolder)
            }
            return
        }

        // Uncached remote email path: show header + loading indicator while downloading full MIME from IMAP
        let preThread = (try? await store?.fetchRelatedThreadMessages(for: listMsg)) ?? []
        let preCorrespondence = (try? await store?.fetchCorrespondenceMessages(for: listMsg)) ?? []
        guard self.selectedMessageId == id else { return }

        self.selectedMessageDetail = listMsg
        self.selectedMessageHighlights = computeHighlights(for: listMsg)
        self.relatedThreadMessages = preThread
        self.relatedCorrespondenceMessages = preCorrespondence
        self.isLoadingDetail = true
        self.loadingDetailMessageId = id
        defer {
            if self.loadingDetailMessageId == id {
                self.loadingDetailMessageId = nil
            }
        }

        do {
            if let detailed = try await engine.loadMessageDetail(messageId: id, account: acc, folder: targetFolder) {
                // Preserve any manual flag/label/note mutations made while the body was downloading
                var finalDetail = detailed
                if let liveDetail = self.selectedMessageDetail, liveDetail.id == id {
                    finalDetail.isRead = liveDetail.isRead
                    finalDetail.isStarred = liveDetail.isStarred
                    finalDetail.colorLabel = liveDetail.colorLabel
                    finalDetail.snoozeUntil = liveDetail.snoozeUntil
                    finalDetail.privateNote = liveDetail.privateNote
                    finalDetail.readReceiptSent = liveDetail.readReceiptSent
                } else if let liveRow = self.messages.first(where: { $0.id == id }) {
                    finalDetail.isRead = liveRow.isRead
                    finalDetail.isStarred = liveRow.isStarred
                    finalDetail.colorLabel = liveRow.colorLabel
                    finalDetail.snoozeUntil = liveRow.snoozeUntil
                    finalDetail.privateNote = liveRow.privateNote
                    finalDetail.readReceiptSent = liveRow.readReceiptSent
                }

                if self.selectedMessageId == id {
                    self.selectedMessageDetail = finalDetail
                    self.selectedMessageHighlights = computeHighlights(for: finalDetail)
                }
                if let idx = self.messages.firstIndex(where: { $0.id == id }) {
                    var summaryCopy = self.messages[idx]
                    summaryCopy.snippet = finalDetail.snippet
                    summaryCopy.hasAttachments = finalDetail.hasAttachments
                    summaryCopy.isBodyLoaded = true
                    self.messages[idx] = summaryCopy
                    rebuildMessageDerivedCaches()
                }
                // Start auto-mark-read only AFTER body finishes loading, without clobbering manual toggles
                if self.selectedMessageId == id,
                   autoMarkRead,
                   !finalDetail.isRead,
                   !manualReadOverrideIds.contains(id) {
                    await triggerAutoMarkReadIfConfigured(for: finalDetail, account: acc, folder: targetFolder)
                }
            }
        } catch {
            if self.selectedMessageId == id {
                showBanner("正文加载失败：\(error.localizedDescription)", isError: true)
            }
        }
        if self.selectedMessageId == id {
            self.isLoadingDetail = false
        }
    }

    /// Opens an email in its own independent macOS reader window (Foxmail-style double-click behavior).
    /// Drafts automatically open in the independent Compose window instead.
    func openMessageInStandaloneWindow(_ message: MailMessage) {
        guard !isLocked else { return }
        if message.folderRole == .drafts {
            openDraft(message)
            return
        }
        MessageReaderWindowManager.shared.open(message: message, viewModel: self)
    }

    func fetchThreadAndCorrespondence(for message: MailMessage) async -> (thread: [MailMessage], correspondence: [MailMessage]) {
        guard let store else { return ([message], [message]) }
        let thread = (try? await store.fetchRelatedThreadMessages(for: message)) ?? [message]
        let correspondence = (try? await store.fetchCorrespondenceMessages(for: message)) ?? [message]
        return (thread, correspondence)
    }

    // MARK: - Foxmail-Style Drag & Drop to Sidebar Folders

    enum SidebarDropTarget {
        case starred
        case archive
        case trash
        case folder(MailFolder)
    }

    static let dragPayloadPrefix = "unimail-msg:"

    static func encodeDragPayload(ids: [String]) -> String {
        dragPayloadPrefix + ids.joined(separator: "\n")
    }

    static func decodeDragPayload(_ raw: String) -> [String] {
        guard raw.hasPrefix(dragPayloadPrefix) else { return [] }
        let body = String(raw.dropFirst(dragPayloadPrefix.count))
        return body.split(separator: "\n").map(String.init).filter { !$0.isEmpty }
    }

    func handleDroppedMessages(payload: String, target: SidebarDropTarget) async {
        let ids = Self.decodeDragPayload(payload)
        guard !ids.isEmpty else { return }

        var resolved: [MailMessage] = []
        for id in ids {
            if let inList = messages.first(where: { $0.id == id }) {
                resolved.append(inList)
            } else if let store, let fetched = try? await store.fetchMessageDetail(id: id) {
                resolved.append(fetched)
            }
        }
        guard !resolved.isEmpty else { return }

        switch target {
        case .starred:
            var count = 0
            for msg in resolved where !msg.isStarred {
                await toggleStarred(msg)
                count += 1
            }
            if count > 0 {
                showBanner("已为 \(count) 封邮件添加星标", isError: false)
            }
        case .archive:
            for msg in resolved where msg.folderRole != .archive {
                await archiveMessage(msg)
            }
        case .trash:
            for msg in resolved where msg.folderRole != .trash {
                await deleteMessage(msg)
            }
        case .folder(let destFolder):
            var movedCount = 0
            var skippedCrossAccount = 0
            for msg in resolved {
                if msg.accountId != destFolder.accountId {
                    skippedCrossAccount += 1
                    continue
                }
                if msg.folderId == destFolder.id { continue }
                await moveMessage(msg, to: destFolder)
                movedCount += 1
            }
            if movedCount > 0 {
                showBanner("已将 \(movedCount) 封邮件移动至「\(destFolder.displayName)」", isError: false)
            } else if skippedCrossAccount > 0 {
                showBanner("暂不支持跨不同邮箱账号拖拽移动文件夹", isError: true)
            }
        }
    }

    /// Loads full body, attachments, and marks read (unless configured `.manual`) for a standalone reader window without hijacking main selection.
    func loadFullMessageForStandaloneWindow(_ message: MailMessage) async -> MailMessage? {
        guard let engine, let acc = account(for: message.accountId) else {
            return message
        }
        let id = message.id
        let targetFolder = folder(for: message.folderId)
        let shouldAutoMarkRead = (autoMarkReadDelay != .manual) && !message.isRead

        // Mark read only when user did not configure .manual auto-mark-read
        if shouldAutoMarkRead, let store {
            try? await store.setMessageRead(id: id, isRead: true)
            await refreshCountsAndRow(messageId: id, isRead: true)
            let bgEngine = engine
            Task.detached(priority: .utility) {
                await bgEngine.pushRemoteRead(message: message, isRead: true, account: acc, folder: targetFolder)
            }
        }

        // Fast-path: already loaded in main detail or cached locally in SQLite
        if let current = selectedMessageDetail, current.id == id, current.isBodyLoaded {
            var copy = current
            if shouldAutoMarkRead { copy.isRead = true }
            return copy
        }
        if (message.isBodyLoaded || acc.isDemo), let store {
            if var cached = try? await store.fetchMessageDetail(id: id) {
                if shouldAutoMarkRead { cached.isRead = true }
                return cached
            }
            var copy = message
            if shouldAutoMarkRead { copy.isRead = true }
            return copy
        }

        // Fetch full MIME from IMAP
        do {
            if var detailed = try await engine.loadMessageDetail(messageId: id, account: acc, folder: targetFolder) {
                if shouldAutoMarkRead {
                    detailed.isRead = true
                } else if let liveRow = self.messages.first(where: { $0.id == id }) {
                    detailed.isRead = liveRow.isRead
                }
                if let idx = self.messages.firstIndex(where: { $0.id == id }) {
                    var summaryCopy = self.messages[idx]
                    summaryCopy.snippet = detailed.snippet
                    summaryCopy.hasAttachments = detailed.hasAttachments
                    summaryCopy.isBodyLoaded = true
                    if shouldAutoMarkRead { summaryCopy.isRead = true }
                    self.messages[idx] = summaryCopy
                    rebuildMessageDerivedCaches()
                }
                if self.selectedMessageId == id {
                    self.selectedMessageDetail = detailed
                    self.selectedMessageHighlights = computeHighlights(for: detailed)
                }
                return detailed
            }
        } catch {
            showBanner("独立窗口正文加载失败：\(error.localizedDescription)", isError: true)
        }
        var fallback = message
        if shouldAutoMarkRead { fallback.isRead = true }
        return fallback
    }

    // MARK: - Account Management & Diagnostics

    func testConnection(account: MailAccount, password: String) async -> ConnectionTestResult {
        guard let engine else {
            return ConnectionTestResult(imapSuccess: false, imapDetail: "同步引擎未初始化", smtpSuccess: false, smtpDetail: "同步引擎未初始化")
        }
        return await engine.testConnection(account: account, password: password)
    }

    func saveAccount(_ account: MailAccount, password: String?) async {
        guard let store else { return }
        do {
            try await store.upsertAccount(account)
            if let password, !password.isEmpty {
                try secretStore.savePassword(password, forAccount: account.id)
            }
            await reloadAll()
            restartIMAPIdleWatchers()
            showBanner("已保存邮箱账号「\(account.displayName)」", isError: false)
            await syncAccount(account)
            if autoBackupToICloud && isICloudDriveAvailable {
                await backupNowToICloud(silent: true)
            }
        } catch {
            showBanner("保存账号失败：\(error.localizedDescription)", isError: true)
        }
    }

    func deleteAccount(_ account: MailAccount) async {
        guard let store else { return }
        do {
            try await store.deleteAccount(id: account.id)
            try? secretStore.deletePassword(forAccount: account.id)
            if accountFilterId == account.id {
                accountFilterId = nil
            }
            if case .account(let id) = selection, id == account.id {
                selection = .unifiedInbox
            }
            await reloadAll()
            restartIMAPIdleWatchers()
            showBanner("已移除邮箱账号「\(account.displayName)」", isError: false)
        } catch {
            showBanner("删除账号失败：\(error.localizedDescription)", isError: true)
        }
    }

    func loadDemoWorkspace() async {
        guard let store else { return }
        do {
            try await DemoDataSeeder.seedDemoAccounts(into: store)
            selection = .unifiedInbox
            accountFilterId = nil
            await reloadAll()
            showBanner("已加载 4 个演示邮箱（QQ、163、阿里企业邮、iCloud），可随时一键清除", isError: false)
        } catch {
            showBanner("演示数据加载失败：\(error.localizedDescription)", isError: true)
        }
    }

    func clearDemoWorkspace() async {
        guard let store else { return }
        do {
            try await DemoDataSeeder.removeDemoAccounts(from: store)
            accountFilterId = nil
            selection = .unifiedInbox
            await reloadAll()
            showBanner("已清空所有演示账号数据", isError: false)
        } catch {
            showBanner("清除演示数据失败：\(error.localizedDescription)", isError: true)
        }
    }

    // MARK: - Syncing

    func syncAllAccounts(silent: Bool = false) async {
        guard !accounts.isEmpty else { return }
        await withTaskGroup(of: Void.self) { group in
            for acc in accounts where acc.isEnabled {
                if silent && acc.isDemo { continue }
                group.addTask {
                    await self.syncAccount(acc, silent: silent, reloadAfterSync: false)
                }
            }
        }
        // Single coalesced refresh after all accounts finish syncing (instead of N redundant DB reloads)
        await reloadAll(refreshContacts: false)
    }

    func syncAccount(_ account: MailAccount, silent: Bool = false, reloadAfterSync: Bool = true) async {
        guard let engine else { return }
        guard !syncingAccountIds.contains(account.id) else { return }

        syncingAccountIds.insert(account.id)
        defer { syncingAccountIds.remove(account.id) }

        do {
            let outcome = try await engine.syncAccount(account)
            consecutiveOutlookBusyFailures[account.id] = 0
            if reloadAfterSync || !outcome.newUnreadInboxMessages.isEmpty {
                await reloadAll(refreshContacts: false)
            }

            if !outcome.newUnreadInboxMessages.isEmpty {
                let count = outcome.newUnreadInboxMessages.count
                if enableNewMailNotifications {
                    DesktopNotificationService.notifyNewMail(
                        messages: outcome.newUnreadInboxMessages,
                        accountName: account.displayName
                    )
                }
                showBanner(
                L("「\(account.displayName)」收到 \(count) 封新邮件", en: "\(account.displayName): \(count) new message(s)", ja: "「\(account.displayName)」に \(count) 件の新着メール"),
                isError: false
            )
            }
        } catch {
            if reloadAfterSync {
                await reloadAll(refreshContacts: false)
            }
            let isOutlookTransient = error.localizedDescription.lowercased().contains("user is authenticated but not connected")
            if isOutlookTransient {
                let nextCount = (consecutiveOutlookBusyFailures[account.id] ?? 0) + 1
                consecutiveOutlookBusyFailures[account.id] = nextCount
                if !silent {
                    // During multi-account "Sync All" (`!reloadAfterSync`), avoid alarming red alerts on a 1st transient Microsoft throttle
                    if !reloadAfterSync && nextCount < 2 {
                        showBanner(
                            L("\(account.displayName) 微软服务器正忙，稍后将自动重试",
                              en: "\(account.displayName): Microsoft server is busy, will retry automatically",
                              ja: "\(account.displayName)：Microsoft サーバーが混雑しています（後ほど自動再試行します）"),
                            isError: false
                        )
                    } else {
                        showBanner("\(account.displayName) 同步失败：\(error.localizedDescription)", isError: true)
                    }
                }
            } else if !silent {
                showBanner("\(account.displayName) 同步失败：\(error.localizedDescription)", isError: true)
            }
        }
    }

    /// Ultra-fast INBOX-only sync invoked by IMAP IDLE push notifications (<1s, zero full-folder scan).
    func syncInboxFast(_ account: MailAccount, silent: Bool = true) async {
        guard let engine else { return }
        guard !syncingAccountIds.contains(account.id) else { return }

        syncingAccountIds.insert(account.id)
        defer { syncingAccountIds.remove(account.id) }

        do {
            let outcome = try await engine.syncInboxFast(account)
            consecutiveOutlookBusyFailures[account.id] = 0
            if !outcome.newUnreadInboxMessages.isEmpty {
                await reloadAll(refreshContacts: false)
                let count = outcome.newUnreadInboxMessages.count
                if enableNewMailNotifications {
                    DesktopNotificationService.notifyNewMail(
                        messages: outcome.newUnreadInboxMessages,
                        accountName: account.displayName
                    )
                }
                showBanner(
                    L("「\(account.displayName)」收到 \(count) 封新邮件", en: "\(account.displayName): \(count) new message(s)", ja: "「\(account.displayName)」に \(count) 件の新着メール"),
                    isError: false
                )
            } else {
                await reloadAll(refreshContacts: false)
            }
        } catch {
            if !silent {
                showBanner("\(account.displayName) 同步失败：\(error.localizedDescription)", isError: true)
            }
        }
    }

    func compactLocalDatabase() async {
        guard let store, !isBusyStorageOperation else { return }
        isBusyStorageOperation = true
        defer { isBusyStorageOperation = false }
        do {
            let (before, after) = try await store.vacuumAndCompact()
            refreshStorageStats()
            let saved = max(0, before - after)
            let formatter = ByteCountFormatter()
            formatter.allowedUnits = [.useKB, .useMB, .useGB]
            formatter.countStyle = .file
            let afterStr = formatter.string(fromByteCount: after)
            if saved > 10_240 {
                let savedStr = formatter.string(fromByteCount: saved)
                showBanner(
                    L("数据库已压缩优化，释放 \(savedStr)（当前 \(afterStr)）",
                      en: "Database compacted, reclaimed \(savedStr) (now \(afterStr))",
                      ja: "データベースを最適化し \(savedStr) を解放しました（現在 \(afterStr)）"),
                    isError: false
                )
            } else {
                showBanner(
                    L("数据库已完成 WAL 合并与优化（当前 \(afterStr)）",
                      en: "Database WAL checkpointed and optimized (now \(afterStr))",
                      ja: "データベースの WAL 統合と最適化が完了しました（現在 \(afterStr)）"),
                    isError: false
                )
            }
        } catch {
            showBanner(L("压缩优化数据库失败：\(error.localizedDescription)", en: "Database compaction failed: \(error.localizedDescription)", ja: "データベース最適化失敗：\(error.localizedDescription)"), isError: true)
        }
    }

    // MARK: - Message Actions (100% Instant Local-First Optimistic UI + Background IMAP Sync)

    func toggleRead(_ message: MailMessage) async {
        cancelDelayedMarkRead()
        manualReadOverrideIds.insert(message.id)
        guard let store, let engine, let acc = account(for: message.accountId) else { return }
        let newState = !message.isRead
        let targetFolder = folder(for: message.folderId)
        do {
            try await store.setMessageRead(id: message.id, isRead: newState)
            await refreshCountsAndRow(messageId: message.id, isRead: newState)
            Task.detached(priority: .utility) {
                await engine.pushRemoteRead(message: message, isRead: newState, account: acc, folder: targetFolder)
            }
        } catch {
            showBanner(error.localizedDescription, isError: true)
        }
    }

    func toggleStarred(_ message: MailMessage) async {
        guard let store, let engine, let acc = account(for: message.accountId) else { return }
        let newState = !message.isStarred
        let targetFolder = folder(for: message.folderId)
        do {
            try await store.setMessageStarred(id: message.id, isStarred: newState)
            await refreshCountsAndRow(messageId: message.id, isStarred: newState)
            Task.detached(priority: .utility) {
                await engine.pushRemoteStarred(message: message, isStarred: newState, account: acc, folder: targetFolder)
            }
        } catch {
            showBanner(error.localizedDescription, isError: true)
        }
    }

    private func scheduleUndoableRemoteMutation(_ operation: @escaping @Sendable () async -> Void) {
        // Flush any previous un-undone remote mutation immediately before replacing the undo slot
        if let prevFlush = pendingRemoteMutationFlush {
            pendingRemoteMutationTask?.cancel()
            pendingRemoteMutationTask = nil
            pendingRemoteMutationFlush = nil
            Task.detached(priority: .utility) {
                await prevFlush()
            }
        }
        pendingRemoteMutationFlush = operation
        pendingRemoteMutationTask = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(6))
            } catch {
                return // Cancelled by Undo (⌘Z) — never hits IMAP!
            }
            guard !Task.isCancelled else { return }
            await MainActor.run {
                self?.pendingRemoteMutationTask = nil
                self?.pendingRemoteMutationFlush = nil
                self?.lastUndoableAction = nil
                if self?.bannerNotice?.canUndoDelete == true {
                    self?.bannerNotice = nil
                }
            }
            await operation()
        }
    }

    /// Synchronously flushes any pending delayed IMAP delete/archive/move before process termination.
    func flushPendingRemoteMutationSynchronously() {
        guard let flush = pendingRemoteMutationFlush else { return }
        pendingRemoteMutationTask?.cancel()
        pendingRemoteMutationTask = nil
        pendingRemoteMutationFlush = nil
        lastUndoableAction = nil
        let semaphore = DispatchSemaphore(value: 0)
        Task.detached(priority: .userInitiated) {
            await flush()
            semaphore.signal()
        }
        _ = semaphore.wait(timeout: .now() + 4.0)
    }

    func deleteMessage(_ message: MailMessage) async {
        guard let store, let engine, let acc = account(for: message.accountId) else { return }
        let targetFolder = folder(for: message.folderId)
        // Preserve full snapshot for instant Undo (⌘Z)
        let snapshot = (try? await store.fetchMessageDetail(id: message.id)) ?? message
        self.lastUndoableAction = .deleted([snapshot])

        // Pick smooth next message before removing
        let nextCandidateId = nextMessageIdAfterRemoving([message.id])

        do {
            try await store.deleteMessage(id: message.id)
            removeMessagesLocally(ids: [message.id], nextSelection: nextCandidateId)
            await refreshSidebarCountsOnly()
            showBanner(
                L("已移出「\(message.subject)」", en: "Moved \"\(message.subject)\" to Trash", ja: "「\(message.subject)」を削除しました"),
                isError: false,
                canUndoDelete: true
            )

            scheduleUndoableRemoteMutation {
                await engine.pushRemoteDelete(message: message, account: acc, folder: targetFolder)
            }
        } catch {
            showBanner("删除失败：\(error.localizedDescription)", isError: true)
        }
    }

    private func nextMessageIdAfterRemoving(_ removedIds: Set<String>) -> String? {
        guard let selId = selectedMessageId, removedIds.contains(selId) else {
            return selectedMessageId
        }
        guard let idx = messages.firstIndex(where: { $0.id == selId }) else { return nil }
        for i in (idx + 1)..<messages.count where !removedIds.contains(messages[i].id) {
            return messages[i].id
        }
        for i in stride(from: idx - 1, through: 0, by: -1) where !removedIds.contains(messages[i].id) {
            return messages[i].id
        }
        return nil
    }

    private func removeMessagesLocally(ids: Set<String>, nextSelection: String?) {
        messages.removeAll { ids.contains($0.id) }
        rebuildMessageDerivedCaches()
        if let selId = selectedMessageId, ids.contains(selId) {
            selectedMessageId = nextSelection
            if let nextId = nextSelection {
                Task { await selectMessage(id: nextId, autoMarkRead: false) }
            } else {
                selectedMessageDetail = nil
                relatedThreadMessages = []
            }
        }
    }

    private func refreshSidebarCountsOnly() async {
        guard let store else { return }
        if let counts = try? await store.unreadCounts() {
            self.unifiedInboxUnread = counts.inbox
            self.totalUnread = counts.totalUnread
            self.totalStarred = counts.starred
            DesktopNotificationService.updateDockBadge(unreadCount: counts.inbox, enabled: showDockUnreadBadge)
        }
        self.todoReminderCount = (try? await store.todoAndLabeledCount()) ?? 0
        if let allFolders = try? await store.fetchFolders() {
            updateFoldersCache(from: allFolders)
        }
    }

    func undoLastDelete() async {
        guard let store, let action = lastUndoableAction else { return }
        // Cancel pending remote IMAP delete/archive before it ever executes on the server!
        pendingRemoteMutationTask?.cancel()
        pendingRemoteMutationTask = nil
        pendingRemoteMutationFlush = nil
        self.lastUndoableAction = nil
        do {
            switch action {
            case .deleted(let toRestore):
                try await store.upsertMessages(toRestore)
                await reloadAll(refreshContacts: false)
                if let first = toRestore.first {
                    await selectMessage(id: first.id, autoMarkRead: false)
                }
                let desc = toRestore.count == 1
                    ? "已撤销删除，恢复邮件「\(toRestore[0].subject)」"
                    : "已撤销批量删除，恢复 \(toRestore.count) 封邮件"
                showBanner(desc, isError: false)

            case .archived(let snapshots):
                // Upsert original snapshots cleanly to restore original folderId, folderRole, and exact IMAP UID
                try await store.upsertMessages(snapshots)
                await reloadAll(refreshContacts: false)
                if let first = snapshots.first {
                    await selectMessage(id: first.id, autoMarkRead: false)
                }
                let desc = snapshots.count == 1
                    ? "已撤销归档，邮件已移回原文件夹"
                    : "已撤销批量归档，恢复 \(snapshots.count) 封邮件"
                showBanner(desc, isError: false)
            }
        } catch {
            showBanner("撤销失败：\(error.localizedDescription)", isError: true)
        }
    }

    // MARK: - Batch Selection & Bulk Actions

    /// Exact visual top-to-bottom order currently displayed in the message list (handles date/unread grouping).
    var orderedListMessages: [MailMessage] {
        groupListByDate ? groupedMessages.flatMap(\.items) : visibleMessages
    }

    func toggleSelectionMode() {
        isSelectionMode.toggle()
        if !isSelectionMode {
            checkedMessageIds.removeAll()
            selectionAnchorId = selectedMessageId
        }
    }

    func toggleChecked(messageId: String) {
        if checkedMessageIds.contains(messageId) {
            checkedMessageIds.remove(messageId)
        } else {
            checkedMessageIds.insert(messageId)
        }
        selectionAnchorId = messageId
    }

    /// Native desktop Shift+Click (range) and Cmd+Click (toggle) multi-selection handler.
    func handleMessageClick(_ msg: MailMessage, modifiers: NSEvent.ModifierFlags) {
        let ordered = orderedListMessages

        if modifiers.contains(.shift) {
            let anchorId = selectionAnchorId ?? selectedMessageId ?? ordered.first?.id
            if let anchorId,
               let aIdx = ordered.firstIndex(where: { $0.id == anchorId }),
               let bIdx = ordered.firstIndex(where: { $0.id == msg.id }) {
                let lo = min(aIdx, bIdx)
                let hi = max(aIdx, bIdx)
                let rangeIds = Set(ordered[lo...hi].map(\.id))
                isSelectionMode = true
                if modifiers.contains(.command) {
                    checkedMessageIds.formUnion(rangeIds)
                } else {
                    checkedMessageIds = rangeIds
                }
                selectionAnchorId = anchorId
                selectedMessageId = msg.id
                return
            }
            isSelectionMode = true
            checkedMessageIds.insert(msg.id)
            selectionAnchorId = msg.id
            selectedMessageId = msg.id
            return
        }

        if modifiers.contains(.command) {
            if !isSelectionMode {
                isSelectionMode = true
                if let currentId = selectedMessageId, currentId != msg.id {
                    checkedMessageIds.insert(currentId)
                }
            }
            if checkedMessageIds.contains(msg.id) {
                checkedMessageIds.remove(msg.id)
                if checkedMessageIds.isEmpty {
                    isSelectionMode = false
                }
            } else {
                checkedMessageIds.insert(msg.id)
            }
            selectionAnchorId = msg.id
            selectedMessageId = msg.id
            return
        }

        if isSelectionMode {
            toggleChecked(messageId: msg.id)
            return
        }

        checkedMessageIds.removeAll()
        selectionAnchorId = msg.id
        Task { await selectMessage(id: msg.id, autoMarkRead: true) }
    }

    /// Keyboard Shift+Up / Shift+Down contiguous range selection.
    func extendSelectionByKeyboard(offset: Int) {
        let ordered = orderedListMessages
        guard !ordered.isEmpty else { return }

        let anchorId = selectionAnchorId ?? selectedMessageId ?? ordered[0].id
        let cursorId = selectedMessageId ?? anchorId
        guard let curIdx = ordered.firstIndex(where: { $0.id == cursorId }),
              let anchorIdx = ordered.firstIndex(where: { $0.id == anchorId }) else {
            return
        }
        let targetIdx = max(0, min(ordered.count - 1, curIdx + offset))
        let lo = min(anchorIdx, targetIdx)
        let hi = max(anchorIdx, targetIdx)

        selectionAnchorId = anchorId
        isSelectionMode = true
        checkedMessageIds = Set(ordered[lo...hi].map(\.id))
        selectedMessageId = ordered[targetIdx].id
        keyboardScrollTrigger += 1
    }

    func selectAllVisibleMessages() {
        isSelectionMode = true
        checkedMessageIds = Set(visibleMessages.map(\.id))
    }

    func clearCheckedMessages() {
        checkedMessageIds.removeAll()
        isSelectionMode = false
    }

    private func accountsAndFoldersMaps() -> ([UUID: MailAccount], [String: MailFolder]) {
        let accMap = Dictionary(uniqueKeysWithValues: accounts.map { ($0.id, $0) })
        var folderMap: [String: MailFolder] = [:]
        for list in foldersByAccount.values {
            for f in list { folderMap[f.id] = f }
        }
        return (accMap, folderMap)
    }

    func localizedSectionTitle(for key: String, count: Int) -> String {
        if let dateGroup = MailDateGroup(rawValue: key) {
            return dateGroup.localizedTitle
        }
        switch key {
        case "__unread__":
            return L("未读邮件 (\(count))", en: "Unread (\(count))", ja: "未読 (\(count))")
        case "__read__":
            return L("已读邮件 (\(count))", en: "Read (\(count))", ja: "既読 (\(count))")
        case "__sender_asc__":
            return L("按发件人 A–Z 排序", en: "Sorted by Sender (A–Z)", ja: "差出人順 (A–Z)")
        case "__largest_first__":
            return L("按邮件大小排序（大 → 小）", en: "Sorted by Size (Largest First)", ja: "サイズ順（大きい順）")
        default:
            return L(key)
        }
    }

    func markAllVisibleUnreadAsRead() async {
        guard let store, let engine else { return }
        let unreadTargets = messages.filter { !$0.isRead }
        guard !unreadTargets.isEmpty else {
            showBanner(L("当前列表已全部是已读状态"), isError: false)
            return
        }
        let (accMap, folderMap) = accountsAndFoldersMaps()
        do {
            try await store.batchSetMessagesRead(ids: unreadTargets.map(\.id), isRead: true)
            for idx in messages.indices { messages[idx].isRead = true }
            for msg in unreadTargets { recordMessageMutation(id: msg.id, isRead: true) }
            if selectedMessageDetail != nil { selectedMessageDetail?.isRead = true }
            rebuildMessageDerivedCaches()
            await refreshSidebarCountsOnly()
            showBanner(
                L("已将 \(unreadTargets.count) 封未读邮件全部标为已读", en: "Marked \(unreadTargets.count) messages as read", ja: "\(unreadTargets.count) 件を既読にしました"),
                isError: false
            )

            Task.detached(priority: .utility) {
                await engine.pushRemoteBatchRead(messages: unreadTargets, isRead: true, accountsById: accMap, foldersById: folderMap)
            }
        } catch {
            showBanner(L("批量已读失败：\(error.localizedDescription)", en: "Failed to mark read: \(error.localizedDescription)", ja: "既読設定に失敗：\(error.localizedDescription)"), isError: true)
        }
    }

    func markAccountAllRead(_ account: MailAccount) async {
        guard let store, let engine else { return }
        do {
            let unread = try await store.fetchMessages(accountId: account.id, unreadOnly: true, limit: 500)
            guard !unread.isEmpty else {
                showBanner("「\(account.displayName)」没有未读邮件", isError: false)
                return
            }
            let (accMap, folderMap) = accountsAndFoldersMaps()
            try await store.batchSetMessagesRead(ids: unread.map(\.id), isRead: true)
            let unreadIds = Set(unread.map(\.id))
            for id in unreadIds { recordMessageMutation(id: id, isRead: true) }
            for idx in messages.indices where unreadIds.contains(messages[idx].id) {
                messages[idx].isRead = true
            }
            if let sel = selectedMessageDetail, unreadIds.contains(sel.id) {
                selectedMessageDetail?.isRead = true
            }
            rebuildMessageDerivedCaches()
            await refreshSidebarCountsOnly()
            showBanner("已将「\(account.displayName)」的 \(unread.count) 封未读邮件标为已读", isError: false)

            Task.detached(priority: .utility) {
                await engine.pushRemoteBatchRead(messages: unread, isRead: true, accountsById: accMap, foldersById: folderMap)
            }
        } catch {
            showBanner("操作失败：\(error.localizedDescription)", isError: true)
        }
    }

    func batchMarkChecked(isRead: Bool) async {
        guard let store, let engine else { return }
        let targets = messages.filter { checkedMessageIds.contains($0.id) }
        guard !targets.isEmpty else { return }
        let targetIds = Set(targets.map(\.id))
        let (accMap, folderMap) = accountsAndFoldersMaps()
        do {
            try await store.batchSetMessagesRead(ids: targets.map(\.id), isRead: isRead)
            for id in targetIds { recordMessageMutation(id: id, isRead: isRead) }
            for idx in messages.indices where targetIds.contains(messages[idx].id) {
                messages[idx].isRead = isRead
            }
            if let sel = selectedMessageDetail, targetIds.contains(sel.id) {
                selectedMessageDetail?.isRead = isRead
            }
            checkedMessageIds.removeAll()
            isSelectionMode = false
            rebuildMessageDerivedCaches()
            await refreshSidebarCountsOnly()
            showBanner("已将选中的 \(targets.count) 封邮件标为\(isRead ? "已读" : "未读")", isError: false)

            Task.detached(priority: .utility) {
                await engine.pushRemoteBatchRead(messages: targets, isRead: isRead, accountsById: accMap, foldersById: folderMap)
            }
        } catch {
            showBanner("批量操作失败：\(error.localizedDescription)", isError: true)
        }
    }

    func batchStarChecked(isStarred: Bool) async {
        guard let store, let engine else { return }
        let targets = messages.filter { checkedMessageIds.contains($0.id) }
        guard !targets.isEmpty else { return }
        let targetIds = Set(targets.map(\.id))
        let (accMap, folderMap) = accountsAndFoldersMaps()
        do {
            try await store.batchSetMessagesStarred(ids: targets.map(\.id), isStarred: isStarred)
            for id in targetIds { recordMessageMutation(id: id, isStarred: isStarred) }
            for idx in messages.indices where targetIds.contains(messages[idx].id) {
                messages[idx].isStarred = isStarred
            }
            if let sel = selectedMessageDetail, targetIds.contains(sel.id) {
                selectedMessageDetail?.isStarred = isStarred
            }
            checkedMessageIds.removeAll()
            isSelectionMode = false
            rebuildMessageDerivedCaches()
            await refreshSidebarCountsOnly()
            showBanner("已将选中的 \(targets.count) 封邮件\(isStarred ? "添加星标" : "取消星标")", isError: false)

            Task.detached(priority: .utility) {
                await engine.pushRemoteBatchStarred(messages: targets, isStarred: isStarred, accountsById: accMap, foldersById: folderMap)
            }
        } catch {
            showBanner("批量操作失败：\(error.localizedDescription)", isError: true)
        }
    }

    func batchDeleteChecked() async {
        guard let store, let engine else { return }
        let targets = messages.filter { checkedMessageIds.contains($0.id) }
        guard !targets.isEmpty else { return }
        let targetIds = Set(targets.map(\.id))

        var snapshots: [MailMessage] = []
        for m in targets {
            if let full = try? await store.fetchMessageDetail(id: m.id) {
                snapshots.append(full)
            } else {
                snapshots.append(m)
            }
        }
        self.lastUndoableAction = .deleted(snapshots)

        let nextCandidate = nextMessageIdAfterRemoving(targetIds)
        let (accMap, folderMap) = accountsAndFoldersMaps()
        do {
            try await store.batchDeleteMessages(ids: targets.map(\.id))
            checkedMessageIds.removeAll()
            isSelectionMode = false
            removeMessagesLocally(ids: targetIds, nextSelection: nextCandidate)
            await refreshSidebarCountsOnly()
            showBanner("已批量删除 \(targets.count) 封邮件", isError: false, canUndoDelete: true)

            scheduleUndoableRemoteMutation {
                await engine.pushRemoteBatchDelete(messages: targets, accountsById: accMap, foldersById: folderMap)
            }
        } catch {
            showBanner("批量删除失败：\(error.localizedDescription)", isError: true)
        }
    }

    func selectAdjacentMessage(offset: Int) async {
        let ordered = orderedListMessages
        guard !ordered.isEmpty else { return }
        if isSelectionMode {
            isSelectionMode = false
            checkedMessageIds.removeAll()
        }
        guard let currentId = selectedMessageId,
              let idx = ordered.firstIndex(where: { $0.id == currentId }) else {
            let firstId = ordered.first?.id
            selectionAnchorId = firstId
            await selectMessage(id: firstId, autoMarkRead: true)
            return
        }
        let targetIdx = max(0, min(ordered.count - 1, idx + offset))
        guard targetIdx != idx else { return }
        let targetId = ordered[targetIdx].id
        selectionAnchorId = targetId
        await selectMessage(id: targetId, autoMarkRead: true)
        keyboardScrollTrigger += 1
    }

    func triggerQuickReplyFocus() {
        guard selectedMessageDetail != nil || MessageReaderWindowManager.shared.isKeyWindowStandalone else { return }
        focusQuickReplyTrigger += 1
    }

    func triggerSearchFocus() {
        focusSearchTrigger += 1
    }

    func scheduleSearchReload() {
        searchDebounceTask?.cancel()
        searchDebounceTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(160))
            guard !Task.isCancelled, let self else { return }
            self.searchDebounceTask = nil
            await self.reloadMessages()
        }
    }

    func filterBySender(_ address: String) {
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        searchQuery = "from:\(trimmed)"
        Task { await reloadMessages() }
    }

    func adjustReaderFontScale(delta: Double) {
        let next = (readerFontScale + delta).rounded(toPlaces: 2)
        readerFontScale = max(0.85, min(1.35, next))
    }

    func resetReaderFontScale() {
        readerFontScale = 1.0
    }

    // MARK: - Per-Account Multi-Signature Profiles

    func signatures(forAccount accountId: UUID) -> [MailSignature] {
        signaturesByAccount[accountId] ?? []
    }

    func defaultSignature(forAccount accountId: UUID) -> MailSignature? {
        let list = signatures(forAccount: accountId)
        return list.first(where: \.isDefault) ?? list.first
    }

    func signature(forAccount accountId: UUID) -> String {
        if let sig = defaultSignature(forAccount: accountId) {
            return sig.content
        }
        return UserDefaults.standard.string(forKey: "unimail.signature.\(accountId.uuidString)") ?? ""
    }

    func setSignature(_ text: String, forAccount accountId: UUID) {
        UserDefaults.standard.set(text, forKey: "unimail.signature.\(accountId.uuidString)")
    }

    func saveSignature(_ sig: MailSignature) async {
        guard let store else { return }
        do {
            var updated = sig
            updated.updatedAt = Date()
            try await store.upsertSignature(updated)
            let list = try await store.fetchSignatures(accountId: sig.accountId)
            signaturesByAccount[sig.accountId] = list
            showBanner("已保存签名档「\(updated.name)」", isError: false)
        } catch {
            showBanner("保存签名档失败：\(error.localizedDescription)", isError: true)
        }
    }

    func deleteSignature(_ sig: MailSignature) async {
        guard let store else { return }
        do {
            try await store.deleteSignature(id: sig.id)
            let list = try await store.fetchSignatures(accountId: sig.accountId)
            signaturesByAccount[sig.accountId] = list
            showBanner("已删除签名档「\(sig.name)」", isError: false)
        } catch {
            showBanner("删除签名档失败：\(error.localizedDescription)", isError: true)
        }
    }

    // MARK: - IMAP IDLE Real-Time Push, Touch ID Privacy Lock & Incoming Read Receipts

    func restartIMAPIdleWatchers() {
        for task in idleTasksByAccount.values {
            task.cancel()
        }
        idleTasksByAccount.removeAll()
        idleConnectedAccountIds.removeAll()

        guard enableIMAPIdlePush, let engine else { return }
        let targets = accounts.filter { $0.isEnabled && !$0.isDemo }
        for acc in targets {
            let accId = acc.id
            let task = Task { [weak self] in
                await engine.monitorInboxWithIDLE(
                    account: acc,
                    onStateChange: { [weak self] connected in
                        Task { @MainActor in
                            guard let self else { return }
                            if connected {
                                self.idleConnectedAccountIds.insert(accId)
                            } else {
                                self.idleConnectedAccountIds.remove(accId)
                            }
                        }
                    },
                    onServerPush: { [weak self] in
                        await MainActor.run {
                            guard let self, let liveAcc = self.account(for: accId) else { return }
                            Task {
                                await self.syncInboxFast(liveAcc, silent: true)
                            }
                        }
                    }
                )
            }
            idleTasksByAccount[accId] = task
        }
    }

    func lockAppNow() {
        cancelDelayedMarkRead()
        lockErrorMessage = nil
        isLocked = true
    }

    func unlockAppWithBiometrics() async {
        lockErrorMessage = nil
        let res = await PrivacyLockService.authenticate(reason: "解锁 UniMail 以查看您的邮件")
        if res.success {
            isLocked = false
            lockErrorMessage = nil
        } else if let msg = res.errorMessage {
            lockErrorMessage = msg
        }
    }

    func toggleAppLockEnabled() async {
        let targetState = !isAppLockEnabled
        let reason = targetState ? "开启 UniMail 隐私锁（需要验证身份）" : "关闭 UniMail 隐私锁（需要验证身份）"
        let res = await PrivacyLockService.authenticate(reason: reason)
        if res.success {
            isAppLockEnabled = targetState
            if !targetState { isLocked = false }
            showBanner(targetState ? "已开启 Touch ID / 密码应用隐私锁（⌘⌃L 立即锁定）" : "已关闭应用隐私锁", isError: false)
        } else if let err = res.errorMessage {
            showBanner("身份验证未通过：\(err)", isError: true)
        }
    }

    func sendReadReceipt(for message: MailMessage) async {
        guard let engine, let acc = account(for: message.accountId) else { return }
        do {
            try await engine.sendReadReceipt(for: message, account: acc)
            if let idx = messages.firstIndex(where: { $0.id == message.id }) {
                messages[idx].readReceiptSent = true
            }
            if let vIdx = visibleMessages.firstIndex(where: { $0.id == message.id }) {
                visibleMessages[vIdx].readReceiptSent = true
            }
            if selectedMessageDetail?.id == message.id {
                selectedMessageDetail?.readReceiptSent = true
            }
            recordMessageMutation(id: message.id, readReceiptSent: true)
            showBanner("已向 \(message.readReceiptTo ?? message.from.address) 发送已读回执", isError: false)
        } catch {
            showBanner("发送已读回执失败：\(error.localizedDescription)", isError: true)
        }
    }

    func dismissReadReceipt(for message: MailMessage) async {
        guard let store else { return }
        try? await store.markReadReceiptHandled(id: message.id)
        if let idx = messages.firstIndex(where: { $0.id == message.id }) {
            messages[idx].readReceiptSent = true
        }
        if let vIdx = visibleMessages.firstIndex(where: { $0.id == message.id }) {
            visibleMessages[vIdx].readReceiptSent = true
        }
        if selectedMessageDetail?.id == message.id {
            selectedMessageDetail?.readReceiptSent = true
        }
        recordMessageMutation(id: message.id, readReceiptSent: true)
    }

    // MARK: - Archive, On-Demand Folder Sync & Load Older History

    var activeFolderForPagination: (folder: MailFolder, account: MailAccount)? {
        switch selection {
        case .folder(let fid):
            guard let f = folder(for: fid), let acc = account(for: f.accountId), !acc.isDemo else { return nil }
            return (f, acc)
        case .account(let accId):
            guard let acc = account(for: accId), !acc.isDemo,
                  let inbox = (foldersByAccount[accId] ?? []).first(where: { $0.role == .inbox }) else { return nil }
            return (inbox, acc)
        default:
            return nil
        }
    }

    func syncFolderOnDemand(_ folderId: String) async {
        guard let engine,
              let targetFolder = folder(for: folderId),
              let acc = account(for: targetFolder.accountId),
              !acc.isDemo else { return }
        guard !syncingAccountIds.contains(acc.id) else { return }
        syncingAccountIds.insert(acc.id)
        defer { syncingAccountIds.remove(acc.id) }
        do {
            let count = try await engine.syncFolder(targetFolder, account: acc)
            if count > 0 {
                await reloadAll()
            }
        } catch {
            showBanner("同步文件夹「\(targetFolder.displayName)」失败：\(error.localizedDescription)", isError: true)
        }
    }

    func loadOlderMessagesInCurrentFolder() async {
        guard let engine, let target = activeFolderForPagination, !isLoadingOlderMessages else { return }
        isLoadingOlderMessages = true
        defer { isLoadingOlderMessages = false }
        do {
            let count = try await engine.loadOlderMessages(in: target.folder, account: target.account, pageSize: 35)
            await reloadAll()
            if count > 0 {
                showBanner("已加载 \(count) 封更早的历史邮件", isError: false)
            } else {
                showBanner("已到达「\(target.folder.displayName)」最早的邮件", isError: false)
            }
        } catch {
            showBanner("加载更早邮件失败：\(error.localizedDescription)", isError: true)
        }
    }

    func archiveMessage(_ message: MailMessage) async {
        guard let store, let engine else { return }
        let (accMap, folderMap) = accountsAndFoldersMaps()
        let nextCandidateId = nextMessageIdAfterRemoving([message.id])
        let snapshot = (try? await store.fetchMessageDetail(id: message.id)) ?? message
        do {
            let remoteArchiveMap = try await engine.commitLocalBatchArchive(messages: [message], accountsById: accMap)
            self.lastUndoableAction = .archived([snapshot])
            removeMessagesLocally(ids: [message.id], nextSelection: nextCandidateId)
            await refreshSidebarCountsOnly()
            showBanner("已归档「\(message.subject)」", isError: false, canUndoDelete: true)

            scheduleUndoableRemoteMutation {
                await engine.pushRemoteBatchArchive(
                    messages: [message],
                    accountsById: accMap,
                    foldersById: folderMap,
                    remoteArchiveFoldersByAccount: remoteArchiveMap
                )
            }
        } catch {
            showBanner("归档失败：\(error.localizedDescription)", isError: true)
        }
    }

    func batchArchiveChecked() async {
        guard let store, let engine else { return }
        let targets = messages.filter { checkedMessageIds.contains($0.id) }
        guard !targets.isEmpty else { return }
        let targetIds = Set(targets.map(\.id))
        let nextCandidate = nextMessageIdAfterRemoving(targetIds)
        let (accMap, folderMap) = accountsAndFoldersMaps()
        var snapshots: [MailMessage] = []
        for m in targets {
            snapshots.append((try? await store.fetchMessageDetail(id: m.id)) ?? m)
        }
        do {
            let remoteArchiveMap = try await engine.commitLocalBatchArchive(messages: targets, accountsById: accMap)
            self.lastUndoableAction = .archived(snapshots)
            checkedMessageIds.removeAll()
            isSelectionMode = false
            removeMessagesLocally(ids: targetIds, nextSelection: nextCandidate)
            await refreshSidebarCountsOnly()
            showBanner("已归档选中的 \(targets.count) 封邮件", isError: false, canUndoDelete: true)

            scheduleUndoableRemoteMutation {
                await engine.pushRemoteBatchArchive(
                    messages: targets,
                    accountsById: accMap,
                    foldersById: folderMap,
                    remoteArchiveFoldersByAccount: remoteArchiveMap
                )
            }
        } catch {
            showBanner("批量归档失败：\(error.localizedDescription)", isError: true)
        }
    }

    func saveDraft(_ draft: OutgoingMessage, existingDraftId: String? = nil) async {
        guard let engine, let acc = account(for: draft.fromAccountId) else { return }
        do {
            _ = try await engine.saveLocalDraft(draft, account: acc, existingDraftId: existingDraftId)
            await reloadAll()
            showBanner("草稿已保存至「\(acc.displayName)」草稿箱", isError: false)
        } catch {
            showBanner("保存草稿失败：\(error.localizedDescription)", isError: true)
        }
    }

    /// Quietly persists an in-progress compose draft in-place without disrupting the user or duplicating entries.
    func autoSaveDraft(_ draft: OutgoingMessage, existingDraftId: String?) async -> String? {
        guard let engine, let acc = account(for: draft.fromAccountId) else { return existingDraftId }
        do {
            let saved = try await engine.saveLocalDraft(draft, account: acc, existingDraftId: existingDraftId)
            if case .unifiedDrafts = selection {
                await reloadMessages()
            } else {
                await refreshSidebarCountsOnly()
            }
            return saved.id
        } catch {
            return existingDraftId
        }
    }

    /// Ensures full body + attachments are hydrated from local SQLite when an action (Draft/Reply/Forward)
    /// is invoked from a body-less list summary row.
    private func hydrateMessageIfNeeded(_ message: MailMessage) async -> MailMessage {
        if message.textBody != nil || message.htmlBody != nil || !message.attachments.isEmpty {
            return message
        }
        if selectedMessageDetail?.id == message.id, let current = selectedMessageDetail {
            return current
        }
        if let store, let full = try? await store.fetchMessageDetail(id: message.id) {
            return full
        }
        return message
    }

    func openDraft(_ message: MailMessage) {
        Task { [weak self] in
            guard let self else { return }
            let full = await self.hydrateMessageIfNeeded(message)
            let toStr = full.to.map(\.address).joined(separator: ", ")
            let ccStr = full.cc.map(\.address).joined(separator: ", ")
            let restoredAttachments = full.attachments.compactMap { att -> OutgoingAttachment? in
                guard !att.isInline, let data = att.data else { return nil }
                return OutgoingAttachment(filename: att.filename, mimeType: att.mimeType, data: data)
            }
            let cleanSubject = full.subject == "（无主题草稿）" ? "" : full.subject
            self.presentCompose(ComposeContext(
                defaultAccountId: full.accountId,
                initialTo: toStr,
                initialCc: ccStr,
                initialSubject: cleanSubject,
                initialBody: full.textBody ?? full.snippet,
                initialAttachments: restoredAttachments,
                inReplyTo: full.inReplyTo,
                references: full.references,
                existingDraftId: full.id,
                title: "继续编辑草稿"
            ))
        }
    }

    // MARK: - Move to Any Folder, Custom Folder Management, Empty Trash, Rules & Attachment Center

    func moveMessage(_ message: MailMessage, to destinationFolder: MailFolder) async {
        guard let store, let engine, let acc = account(for: message.accountId) else { return }
        guard destinationFolder.id != message.folderId else { return }
        let snapshot = (try? await store.fetchMessageDetail(id: message.id)) ?? message
        let (_, folderMap) = accountsAndFoldersMaps()
        let nextCandidateId = nextMessageIdAfterRemoving([message.id])
        do {
            try await engine.commitLocalMove(messages: [message], to: destinationFolder)
            self.lastUndoableAction = .archived([snapshot])
            removeMessagesLocally(ids: [message.id], nextSelection: nextCandidateId)
            await refreshSidebarCountsOnly()
            showBanner("已移动至「\(destinationFolder.displayName)」", isError: false, canUndoDelete: true)

            scheduleUndoableRemoteMutation {
                await engine.pushRemoteMove(messages: [message], to: destinationFolder, account: acc, foldersById: folderMap)
            }
        } catch {
            showBanner("移动邮件失败：\(error.localizedDescription)", isError: true)
        }
    }

    func emptyTrash(folder specificFolder: MailFolder? = nil) async {
        guard let engine else { return }
        do {
            if let target = specificFolder, let acc = account(for: target.accountId) {
                try await engine.emptyFolder(target, account: acc)
                await reloadAll(refreshContacts: false)
                showBanner("已清空「\(acc.displayName) · \(target.displayName)」", isError: false)
            } else {
                var emptiedCount = 0
                for acc in accounts {
                    let folders = foldersByAccount[acc.id] ?? []
                    for f in folders where f.role == .trash {
                        try await engine.emptyFolder(f, account: acc)
                        emptiedCount += 1
                    }
                }
                await reloadAll(refreshContacts: false)
                showBanner(emptiedCount > 0 ? "已清空全部废纸篓" : "废纸篓为空", isError: false)
            }
        } catch {
            showBanner("清空失败：\(error.localizedDescription)", isError: true)
        }
    }

    func createCustomFolder(name: String, forAccount account: MailAccount) async {
        guard let engine else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        do {
            let created = try await engine.createFolder(displayName: trimmed, forAccount: account)
            await reloadAll(refreshContacts: false)
            showBanner("已在「\(account.displayName)」新建文件夹「\(created.displayName)」", isError: false)
        } catch {
            showBanner("新建文件夹失败：\(error.localizedDescription)", isError: true)
        }
    }

    func deleteCustomFolder(_ folder: MailFolder, account: MailAccount) async {
        guard let engine else { return }
        do {
            try await engine.deleteFolder(folder, account: account)
            if case .folder(let fid) = selection, fid == folder.id {
                selection = .account(account.id)
            }
            await reloadAll(refreshContacts: false)
            showBanner("已删除文件夹「\(folder.displayName)」", isError: false)
        } catch {
            showBanner("删除文件夹失败：\(error.localizedDescription)", isError: true)
        }
    }

    func renameCustomFolder(_ folder: MailFolder, to newName: String, account: MailAccount) async {
        guard let engine else { return }
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != folder.displayName else { return }
        do {
            let renamed = try await engine.renameFolder(folder, to: trimmed, account: account)
            if case .folder(let fid) = selection, fid == folder.id {
                selection = .folder(renamed.id)
            }
            await reloadAll(refreshContacts: false)
            showBanner("已将文件夹重命名为「\(renamed.displayName)」", isError: false)
        } catch {
            showBanner("重命名文件夹失败：\(error.localizedDescription)", isError: true)
        }
    }

    func saveRule(_ rule: MailRule) async {
        guard let store else { return }
        do {
            try await store.upsertRule(rule)
            self.rules = try await store.fetchRules()
            showBanner("已保存自动规则「\(rule.name)」", isError: false)
        } catch {
            showBanner("保存规则失败：\(error.localizedDescription)", isError: true)
        }
    }

    func toggleRule(_ rule: MailRule) async {
        var updated = rule
        updated.isEnabled.toggle()
        guard let store else { return }
        do {
            try await store.upsertRule(updated)
            self.rules = try await store.fetchRules()
        } catch {
            showBanner("更新规则失败：\(error.localizedDescription)", isError: true)
        }
    }

    func deleteRule(_ rule: MailRule) async {
        guard let store else { return }
        do {
            try await store.deleteRule(id: rule.id)
            self.rules = try await store.fetchRules()
            showBanner("已删除规则「\(rule.name)」", isError: false)
        } catch {
            showBanner("删除规则失败：\(error.localizedDescription)", isError: true)
        }
    }

    func runRulesNow() async {
        guard let engine else { return }
        do {
            let count = try await engine.runRulesNow(rules: rules, accounts: accounts)
            await reloadAll(refreshContacts: false)
            showBanner(count > 0 ? "规则执行完成，共处理 \(count) 封匹配邮件" : "当前收件箱暂无匹配规则的邮件", isError: false)
        } catch {
            showBanner("执行规则失败：\(error.localizedDescription)", isError: true)
        }
    }

    /// Read-only preview of a draft rule against local INBOX messages (#01).
    func previewRule(_ rule: MailRule) async -> MailRulePreviewResult {
        guard let store else {
            return MailRulePreviewResult(matchCount: 0, matchedAccountIds: [], sampleMessages: [], keywords: rule.parsedKeywords, matchMode: rule.matchMode)
        }
        return (try? await store.previewRule(rule, sampleLimit: 5))
            ?? MailRulePreviewResult(matchCount: 0, matchedAccountIds: [], sampleMessages: [], keywords: rule.parsedKeywords, matchMode: rule.matchMode)
    }

    func fetchCatalogAttachments(search: String, category: AttachmentCategory, accountId: UUID?) async -> [AttachmentCatalogItem] {
        guard let store else { return [] }
        return (try? await store.fetchAllAttachments(searchQuery: search, category: category, accountId: accountId)) ?? []
    }

    func loadAttachmentBlob(id: String) async -> MailAttachment? {
        guard let store else { return nil }
        return try? await store.fetchAttachmentData(id: id)
    }

    func presentCompose(_ context: ComposeContext) {
        guard !isLocked else { return }
        ComposeWindowManager.shared.open(context: context, viewModel: self)
    }

    // MARK: - Contacts, Block Sender / Spam, EML Export & Persistent Scheduled Sends

    func triggerInEmailFind() {
        guard selectedMessageDetail != nil || MessageReaderWindowManager.shared.isKeyWindowStandalone else { return }
        focusInEmailFindTrigger += 1
    }

    func saveContact(_ contact: MailContact) async {
        guard let store else { return }
        do {
            try await store.upsertContact(contact)
            self.contacts = try await store.fetchContacts()
            let key = contact.email.lowercased()
            if !recentContacts.contains(where: { $0.address.lowercased() == key }) {
                recentContacts.insert(contact.asEmailAddress, at: 0)
            }
            showBanner("已保存联系人「\(contact.name.isEmpty ? contact.email : contact.name)」", isError: false)
        } catch {
            showBanner("保存联系人失败：\(error.localizedDescription)", isError: true)
        }
    }

    func deleteContact(_ contact: MailContact) async {
        guard let store else { return }
        do {
            try await store.deleteContact(id: contact.id)
            self.contacts = try await store.fetchContacts()
            showBanner("已移除联系人「\(contact.name.isEmpty ? contact.email : contact.name)」", isError: false)
        } catch {
            showBanner("删除联系人失败：\(error.localizedDescription)", isError: true)
        }
    }

    func openCompose(toContacts targets: [MailContact], sendIndividually: Bool = false) {
        let toStr = targets.map(\.asEmailAddress.formattedRFC5322).joined(separator: ", ")
        let preferredAccId = accountFilterId ?? accounts.first?.id
        presentCompose(ComposeContext(
            defaultAccountId: preferredAccId,
            initialTo: toStr,
            initialSendIndividually: sendIndividually && targets.count > 1,
            title: sendIndividually && targets.count > 1 ? "分别发送（群发单显）" : "新建邮件"
        ))
    }

    /// Blocks a sender address or their entire domain: adds an automatic rule + cleans existing inbox emails.
    func blockSender(_ message: MailMessage, entireDomain: Bool) async {
        guard let store else { return }
        let addr = message.from.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let keyword: String
        let label: String
        if entireDomain, let atIdx = addr.lastIndex(of: "@") {
            keyword = String(addr[atIdx...])
            label = "域名 \(keyword)"
        } else {
            keyword = addr
            label = addr
        }
        guard !keyword.isEmpty else { return }

        // Prefer moving to account's Junk/Spam folder if available, otherwise delete
        let accFolders = foldersByAccount[message.accountId] ?? []
        let junkFolder = accFolders.first(where: { $0.role == .junk }) ?? accFolders.first(where: { $0.role == .trash })

        let blockRule = MailRule(
            name: "拒收黑名单：\(label)",
            isEnabled: true,
            accountId: nil,
            matchField: .from,
            matchKeyword: keyword,
            action: junkFolder != nil ? .moveToFolder : .delete,
            targetFolderId: junkFolder?.id
        )
        do {
            try await store.upsertRule(blockRule)
            self.rules = try await store.fetchRules()
            if let junkFolder {
                await moveMessage(message, to: junkFolder)
            } else {
                await deleteMessage(message)
            }
            showBanner("已将「\(label)」加入拒收黑名单，后续新邮件将自动拦截", isError: false)
        } catch {
            showBanner("加入黑名单失败：\(error.localizedDescription)", isError: true)
        }
    }

    func exportMessageToEML(_ message: MailMessage) {
        Task { [weak self] in
            guard let self else { return }
            let full = await self.hydrateMessageIfNeeded(message)
            let emlData = MIMEBuilder.exportEML(for: full)
            let safeSubject = full.subject
                .replacingOccurrences(of: "/", with: "-")
                .replacingOccurrences(of: ":", with: "-")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let filename = (safeSubject.isEmpty ? "UniMail-Export" : String(safeSubject.prefix(60))) + ".eml"

            let panel = NSSavePanel()
            panel.nameFieldStringValue = filename
            panel.canCreateDirectories = true
            if panel.runModal() == .OK, let url = panel.url {
                do {
                    try emlData.write(to: url, options: .atomic)
                    self.showBanner("已导出标准邮件文件「\(url.lastPathComponent)」", isError: false)
                } catch {
                    self.showBanner("导出 .eml 失败：\(error.localizedDescription)", isError: true)
                }
            }
        }
    }

    func scheduleFutureSend(_ draft: OutgoingMessage, at date: Date, existingDraftId: String? = nil) async throws {
        guard let store else { throw SyncError.folderNotFound }
        let recipientSummary = draft.to.map(\.displayLabel).joined(separator: "、")
        let job = ScheduledSendJob(
            accountId: draft.fromAccountId,
            scheduledAt: date,
            subject: draft.subject.isEmpty ? "（无主题）" : draft.subject,
            recipientSummary: recipientSummary.isEmpty ? "收件人" : recipientSummary,
            draft: draft,
            existingDraftId: existingDraftId
        )
        try await store.upsertScheduledSend(job)
        self.scheduledSends = try await store.fetchScheduledSends()
        showBanner("已设定定时发送（\(MailDateFormatter.fullDateTime(date))）", isError: false)
    }

    func cancelScheduledSend(_ job: ScheduledSendJob) async {
        guard let store else { return }
        do {
            try await store.deleteScheduledSend(id: job.id)
            self.scheduledSends = try await store.fetchScheduledSends()
            showBanner("已取消定时发送，内容已恢复至写信窗口", isError: false)
            reopenComposeFromDraft(job.draft, existingDraftId: job.existingDraftId, title: "已取消定时发送 · 编辑")
        } catch {
            showBanner("取消定时发送失败：\(error.localizedDescription)", isError: true)
        }
    }

    func sendScheduledNow(_ job: ScheduledSendJob) async {
        guard let store else { return }
        do {
            try await store.deleteScheduledSend(id: job.id)
            self.scheduledSends = try await store.fetchScheduledSends()
            try await sendOutgoingMessage(job.draft)
            await deleteDraftIfNeeded(job.existingDraftId)
        } catch {
            showBanner("发送失败：\(error.localizedDescription)", isError: true)
        }
    }

    private func startScheduledSendDispatcher() {
        scheduledSendPollTask?.cancel()
        scheduledSendPollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(20))
                guard !Task.isCancelled, let self, let store = self.store else { break }
                let now = Date()

                // 1. Dispatch due scheduled outgoing emails
                let dueJobs = self.scheduledSends.filter { $0.scheduledAt <= now }
                for job in dueJobs {
                    try? await store.deleteScheduledSend(id: job.id)
                    self.scheduledSends.removeAll { $0.id == job.id }
                    do {
                        try await self.sendOutgoingMessage(job.draft)
                        await self.deleteDraftIfNeeded(job.existingDraftId)
                    } catch {
                        self.showBanner("定时邮件「\(job.subject)」发送失败：\(error.localizedDescription)", isError: true)
                    }
                }

                // 2. Wake up due Snooze / Todo reminders
                if let dueReminders = try? await store.fetchDueSnoozedMessages(before: now), !dueReminders.isEmpty {
                    for item in dueReminders {
                        try? await store.setMessageSnooze(id: item.id, until: nil)
                        if let idx = self.messages.firstIndex(where: { $0.id == item.id }) {
                            self.messages[idx].snoozeUntil = nil
                        }
                        if self.selectedMessageDetail?.id == item.id {
                            self.selectedMessageDetail?.snoozeUntil = nil
                        }
                        self.recordMessageMutation(id: item.id, snoozeUntil: .some(nil))
                        if self.enableNewMailNotifications {
                            DesktopNotificationService.notifySnoozeReminder(message: item)
                        }
                    }
                    self.rebuildMessageDerivedCaches()
                    await self.refreshSidebarCountsOnly()
                    if let first = dueReminders.first {
                        let title = dueReminders.count == 1
                            ? "待办提醒：「\(first.subject)」已到设定时间"
                            : "待办提醒：有 \(dueReminders.count) 封邮件已到设定时间"
                        self.showBanner(title, isError: false)
                    }
                }
            }
        }
    }

    // MARK: - Color Labels, Snooze Reminders & Local .eml Viewer

    func setLabel(_ label: MailLabelColor?, for message: MailMessage) async {
        guard let store else { return }
        do {
            try await store.setMessageLabel(id: message.id, label: label)
            if let idx = messages.firstIndex(where: { $0.id == message.id }) {
                messages[idx].colorLabel = label
            }
            if selectedMessageDetail?.id == message.id {
                selectedMessageDetail?.colorLabel = label
            }
            recordMessageMutation(id: message.id, colorLabel: .some(label))
            if case .todoReminders = selection {
                await reloadMessages()
            } else {
                rebuildMessageDerivedCaches()
            }
            await refreshSidebarCountsOnly()
            if let label {
                showBanner("已标记为「\(label.displayName)」", isError: false)
            } else {
                showBanner("已清除颜色标签", isError: false)
            }
        } catch {
            showBanner("设置标签失败：\(error.localizedDescription)", isError: true)
        }
    }

    func snoozeMessage(_ message: MailMessage, until date: Date?) async {
        guard let store else { return }
        do {
            try await store.setMessageSnooze(id: message.id, until: date)
            if let idx = messages.firstIndex(where: { $0.id == message.id }) {
                messages[idx].snoozeUntil = date
            }
            if selectedMessageDetail?.id == message.id {
                selectedMessageDetail?.snoozeUntil = date
            }
            recordMessageMutation(id: message.id, snoozeUntil: .some(date))
            if case .todoReminders = selection {
                await reloadMessages()
            } else {
                rebuildMessageDerivedCaches()
            }
            await refreshSidebarCountsOnly()
            if let date {
                showBanner("已设为稍后提醒（\(MailDateFormatter.fullDateTime(date))）", isError: false)
            } else {
                showBanner("已清除待办提醒", isError: false)
            }
        } catch {
            showBanner("设置稍后提醒失败：\(error.localizedDescription)", isError: true)
        }
    }

    func saveNote(_ note: String?, for message: MailMessage) async {
        guard let store else { return }
        let cleaned = note?.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalNote = (cleaned?.isEmpty == false) ? cleaned : nil
        do {
            try await store.setMessageNote(id: message.id, note: finalNote)
            if let idx = messages.firstIndex(where: { $0.id == message.id }) {
                messages[idx].privateNote = finalNote
            }
            if selectedMessageDetail?.id == message.id {
                selectedMessageDetail?.privateNote = finalNote
            }
            recordMessageMutation(id: message.id, privateNote: .some(finalNote))
            if case .todoReminders = selection {
                await reloadMessages()
            } else {
                rebuildMessageDerivedCaches()
            }
            await refreshSidebarCountsOnly()
            showBanner(finalNote != nil ? "已保存邮件私人备注" : "已清除邮件备注", isError: false)
        } catch {
            showBanner("保存备注失败：\(error.localizedDescription)", isError: true)
        }
    }

    func batchSetLabelChecked(_ label: MailLabelColor?) async {
        guard let store else { return }
        let targets = messages.filter { checkedMessageIds.contains($0.id) }
        guard !targets.isEmpty else { return }
        let targetIds = Set(targets.map(\.id))
        do {
            try await store.batchSetMessagesLabel(ids: targets.map(\.id), label: label)
            for id in targetIds { recordMessageMutation(id: id, colorLabel: .some(label)) }
            for idx in messages.indices where targetIds.contains(messages[idx].id) {
                messages[idx].colorLabel = label
            }
            if let sel = selectedMessageDetail, targetIds.contains(sel.id) {
                selectedMessageDetail?.colorLabel = label
            }
            checkedMessageIds.removeAll()
            isSelectionMode = false
            if case .todoReminders = selection {
                await reloadMessages()
            } else {
                rebuildMessageDerivedCaches()
            }
            await refreshSidebarCountsOnly()
            if let label {
                showBanner("已将选中的 \(targets.count) 封邮件标记为「\(label.displayName)」", isError: false)
            } else {
                showBanner("已清除选中邮件的颜色标签", isError: false)
            }
        } catch {
            showBanner("批量标记标签失败：\(error.localizedDescription)", isError: true)
        }
    }

    func openForwardAsAttachment(of message: MailMessage) {
        Task { [weak self] in
            guard let self else { return }
            let full = await self.hydrateMessageIfNeeded(message)
            let emlData = MIMEBuilder.exportEML(for: full)
            let safeSubject = full.subject
                .replacingOccurrences(of: "/", with: "-")
                .replacingOccurrences(of: ":", with: "-")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let filename = (safeSubject.isEmpty ? "Forwarded-Mail" : String(safeSubject.prefix(50))) + ".eml"
            let att = OutgoingAttachment(filename: filename, mimeType: "message/rfc822", data: emlData)
            let subject = full.subject.lowercased().hasPrefix("fwd:") ? full.subject : "Fwd: \(full.subject)"
            self.presentCompose(ComposeContext(
                defaultAccountId: full.accountId,
                initialSubject: subject,
                initialBody: "您好，\n\n原邮件已作为 .eml 附件附后，请查收。\n",
                initialAttachments: [att],
                title: "作为附件转发"
            ))
        }
    }

    func handleIncomingURL(_ url: URL) {
        NSApplication.shared.activate(ignoringOtherApps: true)
        if url.isFileURL, url.pathExtension.lowercased() == "eml" {
            openLocalEMLFile(at: url)
            return
        }
        if let parsed = MailtoURLParser.parse(url) {
            let preferredAccId = accountFilterId ?? accounts.first?.id
            presentCompose(ComposeContext(
                defaultAccountId: preferredAccId,
                initialTo: parsed.to,
                initialCc: parsed.cc,
                initialSubject: parsed.subject,
                initialBody: parsed.body,
                title: "新建邮件"
            ))
        }
    }

    // MARK: - Saved Smart Searches, Sender Stats, Contact Import & Batch EML Export

    func saveCurrentSearch(named name: String) async {
        guard let store else { return }
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedQuery = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty, !trimmedQuery.isEmpty else { return }
        let view = SavedSearchView(name: trimmedName, query: trimmedQuery)
        do {
            try await store.upsertSavedSearch(view)
            self.savedSearches = try await store.fetchSavedSearches()
            showBanner("已保存智能筛选「\(view.name)」", isError: false)
        } catch {
            showBanner("保存智能筛选失败：\(error.localizedDescription)", isError: true)
        }
    }

    func applySavedSearch(_ saved: SavedSearchView) {
        selection = .unifiedInbox
        accountFilterId = nil
        quickFilter = .all
        isSelectionMode = false
        checkedMessageIds.removeAll()
        searchQuery = saved.query
        Task { await reloadMessages() }
    }

    func deleteSavedSearch(_ saved: SavedSearchView) async {
        guard let store else { return }
        do {
            try await store.deleteSavedSearch(id: saved.id)
            self.savedSearches = try await store.fetchSavedSearches()
            showBanner("已移除智能筛选「\(saved.name)」", isError: false)
        } catch {
            showBanner("移除失败：\(error.localizedDescription)", isError: true)
        }
    }

    func contact(forEmail email: String) -> MailContact? {
        let key = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return contacts.first { $0.email.lowercased() == key }
    }

    func countMessagesFromSender(_ email: String) async -> Int {
        guard let store else { return 0 }
        return (try? await store.countMessages(forSenderEmail: email)) ?? 0
    }

    func toggleVIP(for address: EmailAddress) async {
        if var existing = contact(forEmail: address.address) {
            existing.isVIP.toggle()
            await saveContact(existing)
        } else {
            let created = MailContact(name: address.displayLabel, email: address.address, groupName: "VIP 联系人", isVIP: true)
            await saveContact(created)
        }
    }

    func importContacts(_ incoming: [MailContact]) async -> Int {
        guard let store else { return 0 }
        let existingKeys = Set(contacts.map { $0.email.lowercased() })
        var added = 0
        for item in incoming {
            let key = item.email.lowercased()
            guard key.contains("@"), !existingKeys.contains(key) else { continue }
            if (try? await store.upsertContact(item)) != nil {
                added += 1
            }
        }
        if added > 0 {
            self.contacts = (try? await store.fetchContacts()) ?? self.contacts
            let savedAddrs = self.contacts.map(\.asEmailAddress)
            var seen = Set<String>()
            var merged: [EmailAddress] = []
            for addr in savedAddrs + recentContacts {
                let k = addr.address.lowercased()
                if seen.insert(k).inserted { merged.append(addr) }
            }
            self.recentContacts = merged
        }
        return added
    }

    func batchExportCheckedToEML() {
        let targets = messages.filter { checkedMessageIds.contains($0.id) }
        guard !targets.isEmpty else { return }

        let panel = NSOpenPanel()
        panel.title = "选择批量导出 .eml 归档目录"
        panel.prompt = "导出至此文件夹"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let dirURL = panel.url else { return }

        Task { [weak self] in
            guard let self else { return }
            let df = DateFormatter()
            df.dateFormat = "yyyy-MM-dd"
            var exportedCount = 0
            for (idx, msg) in targets.enumerated() {
                let full = await self.hydrateMessageIfNeeded(msg)
                let emlData = MIMEBuilder.exportEML(for: full)
                let safeSubject = full.subject
                    .replacingOccurrences(of: "/", with: "-")
                    .replacingOccurrences(of: ":", with: "-")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let baseName = "\(df.string(from: full.date))_\(safeSubject.isEmpty ? "Mail" : String(safeSubject.prefix(48)))"
                var fileURL = dirURL.appendingPathComponent("\(baseName).eml")
                if FileManager.default.fileExists(atPath: fileURL.path) {
                    fileURL = dirURL.appendingPathComponent("\(baseName)_\(idx + 1).eml")
                }
                if (try? emlData.write(to: fileURL, options: .atomic)) != nil {
                    exportedCount += 1
                }
            }
            self.checkedMessageIds.removeAll()
            self.isSelectionMode = false
            self.showBanner("已批量导出 \(exportedCount) 封 .eml 邮件至「\(dirURL.lastPathComponent)」", isError: false)
        }
    }

    func openLocalEMLFile() {
        let panel = NSOpenPanel()
        panel.title = "打开本地 .eml 邮件文件"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        if let emlType = UTType(filenameExtension: "eml") {
            panel.allowedContentTypes = [emlType]
        }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        openLocalEMLFile(at: url)
    }

    func openLocalEMLFile(at url: URL) {
        do {
            let data = try Data(contentsOf: url)
            let localId = "local-eml::\(UUID().uuidString)"
            let parsed = MIMEParser.parse(rawData: data, messageId: localId)
            let message = MailMessage(
                accountId: accounts.first?.id ?? UUID(),
                folderId: "local-eml-\(UUID().uuidString.prefix(8))",
                uid: 0,
                messageIdHeader: parsed.messageId,
                inReplyTo: parsed.inReplyTo,
                references: parsed.references,
                subject: parsed.subject.isEmpty ? url.lastPathComponent : parsed.subject,
                from: parsed.from,
                to: parsed.to,
                cc: parsed.cc,
                date: parsed.date,
                snippet: parsed.snippet,
                textBody: parsed.textBody,
                htmlBody: parsed.htmlBody,
                isRead: true,
                isStarred: false,
                hasAttachments: !parsed.attachments.isEmpty,
                isBodyLoaded: true,
                size: data.count,
                attachments: parsed.attachments
            )
            self.previewingEMLMessage = message
        } catch {
            showBanner("打开 .eml 文件失败：\(error.localizedDescription)", isError: true)
        }
    }

    func deleteDraftIfNeeded(_ draftId: String?) async {
        guard let draftId, let store else { return }
        try? await store.deleteMessage(id: draftId)
    }

    func copyToClipboard(_ value: String, label: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
        showBanner(
            L("已复制 \(label) 到剪贴板", en: "Copied \(label) to clipboard", ja: "\(label) をクリップボードにコピーしました"),
            isError: false
        )
    }

    private func refreshCountsAndRow(messageId: String, isRead: Bool? = nil, isStarred: Bool? = nil) async {
        if let idx = messages.firstIndex(where: { $0.id == messageId }) {
            let wasUnread = !messages[idx].isRead
            if let isRead { messages[idx].isRead = isRead }
            if let isStarred { messages[idx].isStarred = isStarred }
            let isNowUnread = !messages[idx].isRead
            if wasUnread != isNowUnread {
                unreadInCurrentList = max(0, unreadInCurrentList + (isNowUnread ? 1 : -1))
            }
            if sortOrder == .unreadFirst || groupByConversation {
                rebuildMessageDerivedCaches()
            } else {
                // Update matching visible & grouped row in-place instead of re-running 200 regex extractions!
                let updatedRow = messages[idx]
                if let vIdx = visibleMessages.firstIndex(where: { $0.id == messageId }) {
                    visibleMessages[vIdx] = updatedRow
                }
                for gIdx in groupedMessages.indices {
                    if let itemIdx = groupedMessages[gIdx].items.firstIndex(where: { $0.id == messageId }) {
                        groupedMessages[gIdx].items[itemIdx] = updatedRow
                        break
                    }
                }
            }
        }
        if selectedMessageDetail?.id == messageId {
            if let isRead { selectedMessageDetail?.isRead = isRead }
            if let isStarred { selectedMessageDetail?.isStarred = isStarred }
        }
        recordMessageMutation(id: messageId, isRead: isRead, isStarred: isStarred)
        await refreshSidebarCountsOnly()
    }

    private func stopBackgroundSyncTasks() {
        for task in idleTasksByAccount.values {
            task.cancel()
        }
        idleTasksByAccount.removeAll()
        idleConnectedAccountIds.removeAll()
        autoSyncTask?.cancel()
        autoSyncTask = nil
        scheduledSendPollTask?.cancel()
        scheduledSendPollTask = nil
    }

    // MARK: - Storage Location Migration & iCloud Backup / Restore

    /// Offloads directory size calculation & iCloud Drive manifest inspection off the Main Thread
    /// so UI interactions NEVER block on iCloud Drive (`bird`) disk I/O.
    func refreshStorageStats() {
        Task.detached(priority: .utility) {
            let activeDir = StorageLocationManager.activeDataDirectory()
            let bytes = StorageLocationManager.directoryDataSize(at: activeDir)
            let summary = StorageLocationManager.inspectICloudBackup()
            await MainActor.run { [weak self] in
                self?.activeStorageDirectory = activeDir
                self?.storageUsageBytes = bytes
                self?.iCloudBackupSummary = summary
            }
        }
    }

    func switchStorageDirectory(to targetDirectory: URL, migrateExisting: Bool) async {
        guard !isBusyStorageOperation else { return }
        isBusyStorageOperation = true
        defer { isBusyStorageOperation = false }

        let oldDir = activeStorageDirectory
        // Stop IDLE watchers, auto-sync, and scheduled-send poller before closing/migrating SQLite
        stopBackgroundSyncTasks()
        do {
            try await StorageLocationManager.migrateData(
                from: oldDir,
                to: targetDirectory,
                copyExistingData: migrateExisting,
                activeStore: store
            )
            // Release old handles cleanly and re-open at the new location
            await self.store?.close()
            self.engine = nil
            self.store = nil

            let newDB = try MailStore()
            let newSecrets = LocalEncryptedSecretStore(migrateFromLegacyKeychain: false)
            self.store = newDB
            self.secretStore = newSecrets
            self.engine = MailSyncEngine(store: newDB, secretStore: newSecrets)

            selectedMessageId = nil
            selectedMessageDetail = nil
            messageMutationPatches.removeAll()
            selection = .unifiedInbox
            accountFilterId = nil
            await reloadAll()
            restartIMAPIdleWatchers()
            restartAutoSyncScheduler()
            startScheduledSendDispatcher()

            let actionText = migrateExisting ? "已迁移全部数据并切换保存目录" : "已切换至新保存目录（未迁移旧数据）"
            showBanner(actionText, isError: false)
        } catch {
            restartIMAPIdleWatchers()
            restartAutoSyncScheduler()
            startScheduledSendDispatcher()
            showBanner("切换目录失败：\(error.localizedDescription)", isError: true)
        }
    }

    func backupNowToICloud(silent: Bool = false) async {
        guard let store else { return }
        guard !isBusyStorageOperation else { return }
        isBusyStorageOperation = true
        defer { isBusyStorageOperation = false }

        do {
            let summary = try await StorageLocationManager.backupToICloud(
                store: store,
                sourceDataDirectory: activeStorageDirectory
            )
            self.iCloudBackupSummary = summary
            if !silent {
                showBanner("已备份 \(summary.accountCount) 个邮箱账号、\(summary.messageCount) 封邮件与模板至 iCloud 云盘", isError: false)
            }
        } catch {
            if !silent {
                showBanner("iCloud 备份失败：\(error.localizedDescription)", isError: true)
            }
        }
    }

    func restoreNowFromICloud() async {
        guard !isBusyStorageOperation else { return }
        isBusyStorageOperation = true
        defer { isBusyStorageOperation = false }

        // Stop IDLE watchers, auto-sync, and scheduled-send poller before closing/replacing SQLite
        stopBackgroundSyncTasks()
        do {
            // Close active SQLite connection cleanly before replacing database file
            await self.store?.close()
            self.engine = nil
            self.store = nil

            let summary = try StorageLocationManager.restoreFromICloud(to: activeStorageDirectory)

            let restoredDB = try MailStore()
            let restoredSecrets = LocalEncryptedSecretStore(migrateFromLegacyKeychain: false)
            self.store = restoredDB
            self.secretStore = restoredSecrets
            self.engine = MailSyncEngine(store: restoredDB, secretStore: restoredSecrets)

            selectedMessageId = nil
            selectedMessageDetail = nil
            messageMutationPatches.removeAll()
            selection = .unifiedInbox
            accountFilterId = nil
            await reloadAll()
            restartIMAPIdleWatchers()
            restartAutoSyncScheduler()
            startScheduledSendDispatcher()

            showBanner("已从 iCloud 恢复 \(summary.accountCount) 个邮箱账号与 \(summary.messageCount) 封邮件", isError: false)
        } catch {
            // Re-open existing DB if restore failed
            if self.store == nil, let fallbackDB = try? MailStore() {
                self.store = fallbackDB
                self.engine = MailSyncEngine(store: fallbackDB, secretStore: secretStore)
            }
            restartIMAPIdleWatchers()
            restartAutoSyncScheduler()
            startScheduledSendDispatcher()
            showBanner("从 iCloud 恢复失败：\(error.localizedDescription)", isError: true)
        }
    }

    // MARK: - Templates

    func saveTemplate(_ template: MailTemplate) async {
        guard let store else { return }
        do {
            var updated = template
            updated.updatedAt = Date()
            try await store.upsertTemplate(updated)
            self.templates = try await store.fetchTemplates()
            showBanner("已保存模板「\(updated.name)」", isError: false)
        } catch {
            showBanner("保存模板失败：\(error.localizedDescription)", isError: true)
        }
    }

    func deleteTemplate(_ template: MailTemplate) async {
        guard let store else { return }
        do {
            try await store.deleteTemplate(id: template.id)
            self.templates = try await store.fetchTemplates()
            showBanner("已删除模板「\(template.name)」", isError: false)
        } catch {
            showBanner("删除模板失败：\(error.localizedDescription)", isError: true)
        }
    }

    func openCompose(using template: MailTemplate) {
        let preferredAccId: UUID?
        if let tplAccId = template.defaultAccountId, account(for: tplAccId) != nil {
            preferredAccId = tplAccId
        } else {
            switch selection {
            case .account(let id):
                preferredAccId = id
            case .folder(let fId):
                preferredAccId = folder(for: fId)?.accountId
            default:
                preferredAccId = accountFilterId ?? accounts.first?.id
            }
        }
        let acc = preferredAccId.flatMap { account(for: $0) }
        let senderName = template.defaultSenderName ?? acc?.preferredSignOffName ?? L("我", en: "Me", ja: "自分")
        let rendered = template.rendered(senderName: senderName)
        presentCompose(ComposeContext(
            defaultAccountId: preferredAccId,
            initialSubject: rendered.subject,
            initialBody: rendered.body,
            title: "\(L("新建邮件")) · \(template.name)"
        ))
    }

    // MARK: - Compose & Send

    func openCompose() {
        let preferredAccId: UUID?
        switch selection {
        case .account(let id):
            preferredAccId = id
        case .folder(let fId):
            preferredAccId = folder(for: fId)?.accountId
        default:
            preferredAccId = accountFilterId ?? accounts.first?.id
        }
        presentCompose(ComposeContext(defaultAccountId: preferredAccId, title: L("新建邮件")))
    }

    func openReply(to message: MailMessage, replyAll: Bool, prefillText: String = "") {
        Task { [weak self] in
            guard let self else { return }
            let full = await self.hydrateMessageIfNeeded(message)
            let subject = full.subject.lowercased().hasPrefix("re:") ? full.subject : "Re: \(full.subject)"
            let toStr = full.from.address
            var ccStr = ""
            if replyAll {
                let myEmail = self.account(for: full.accountId)?.emailAddress.lowercased()
                let others = (full.to + full.cc)
                    .map(\.address)
                    .filter { $0.lowercased() != myEmail && $0.lowercased() != full.from.address.lowercased() }
                ccStr = Array(Set(others)).joined(separator: ", ")
            }

            let formattedDate = MailDateFormatter.fullDateTime(full.date)
            let quotedHTML = QuotedEmailHTMLBuilder.buildQuotedBlockHTML(
                original: full,
                style: .reply,
                formattedDate: formattedDate
            )
            let quotedPlain = QuotedEmailHTMLBuilder.buildQuotedPlainText(
                original: full,
                style: .reply,
                formattedDate: formattedDate
            )
            let inlineAttachments = QuotedEmailHTMLBuilder.extractInlineAttachments(from: full)
            let prefix = prefillText.trimmingCharacters(in: .whitespacesAndNewlines)

            self.presentCompose(ComposeContext(
                defaultAccountId: full.accountId,
                initialTo: toStr,
                initialCc: ccStr,
                initialSubject: subject,
                initialBody: prefix,
                quotedBlockHTML: quotedHTML,
                quotedPlainTextFallback: quotedPlain,
                quotedInlineAttachments: inlineAttachments,
                quotedSummaryTitle: L("回复原邮件：\(full.from.displayLabel) · \(full.subject)", en: "Replying to \(full.from.displayLabel) · \(full.subject)", ja: "返信元：\(full.from.displayLabel) · \(full.subject)"),
                inReplyTo: full.messageIdHeader,
                references: [full.references, full.messageIdHeader].compactMap { $0 }.joined(separator: " "),
                title: replyAll ? L("全部回复") : L("回复邮件", en: "Reply", ja: "返信")
            ))
        }
    }

    func openForward(of message: MailMessage) {
        Task { [weak self] in
            guard let self else { return }
            let full = await self.hydrateMessageIfNeeded(message)
            let subject = full.subject.lowercased().hasPrefix("fwd:") ? full.subject : "Fwd: \(full.subject)"
            let formattedDate = MailDateFormatter.fullDateTime(full.date)
            let quotedHTML = QuotedEmailHTMLBuilder.buildQuotedBlockHTML(
                original: full,
                style: .forward,
                formattedDate: formattedDate
            )
            let quotedPlain = QuotedEmailHTMLBuilder.buildQuotedPlainText(
                original: full,
                style: .forward,
                formattedDate: formattedDate
            )
            let inlineAttachments = QuotedEmailHTMLBuilder.extractInlineAttachments(from: full)
            let regularAttachments = QuotedEmailHTMLBuilder.extractRegularAttachments(from: full)

            self.presentCompose(ComposeContext(
                defaultAccountId: full.accountId,
                initialSubject: subject,
                initialBody: "",
                initialAttachments: regularAttachments,
                quotedBlockHTML: quotedHTML,
                quotedPlainTextFallback: quotedPlain,
                quotedInlineAttachments: inlineAttachments,
                quotedSummaryTitle: L("转发原邮件：\(full.from.displayLabel) · \(full.subject)", en: "Forwarding \(full.from.displayLabel) · \(full.subject)", ja: "転送元：\(full.from.displayLabel) · \(full.subject)"),
                title: L("转发邮件", en: "Forward", ja: "転送")
            ))
        }
    }

    func jumpToMessage(id: String) async {
        NSApplication.shared.activate(ignoringOtherApps: true)
        if activeToolPage != nil || !messages.contains(where: { $0.id == id }) {
            selection = .unifiedInbox
            accountFilterId = nil
            searchQuery = ""
            quickFilter = .all
            await reloadMessages()
        }
        await selectMessage(id: id, autoMarkRead: true)
        keyboardScrollTrigger += 1
    }

    func sendOutgoingMessage(_ draft: OutgoingMessage) async throws {
        guard let engine, let acc = account(for: draft.fromAccountId) else {
            throw SyncError.folderNotFound
        }
        try await engine.sendMessage(draft, account: acc)
        await reloadAll()
        showBanner(
            L("邮件已通过「\(acc.displayName)」发送成功", en: "Sent via \(acc.displayName)", ja: "「\(acc.displayName)」から送信しました"),
            isError: false
        )
    }

    /// Schedules an outgoing email with the user's configured Undo Send delay (default 5s).
    /// Immediately returns so the compose sheet can dismiss cleanly while displaying a live cancel pill.
    func scheduleSendWithUndo(_ draft: OutgoingMessage, existingDraftId: String? = nil) async throws {
        guard let acc = account(for: draft.fromAccountId) else {
            throw SyncError.folderNotFound
        }

        let delay = undoSendDelay.rawValue
        if delay <= 0 {
            try await sendOutgoingMessage(draft)
            await deleteDraftIfNeeded(existingDraftId)
            return
        }

        // If a previous scheduled send is still ticking, flush it immediately first
        if let prev = pendingSendPayload {
            pendingSendTask?.cancel()
            pendingSendTask = nil
            pendingSend = nil
            pendingSendPayload = nil
            Task {
                try? await self.sendOutgoingMessage(prev.draft)
                await self.deleteDraftIfNeeded(prev.existingDraftId)
            }
        }

        let recipientLabel = draft.to.first?.displayLabel ?? draft.to.first?.address ?? "收件人"
        let scheduled = PendingScheduledSend(
            recipientSummary: recipientLabel,
            accountName: acc.displayName,
            remainingSeconds: delay
        )
        self.pendingSend = scheduled
        self.pendingSendPayload = (draft, existingDraftId)

        pendingSendTask = Task { [weak self] in
            guard let self else { return }
            for remaining in stride(from: delay, through: 1, by: -1) {
                guard !Task.isCancelled else { return }
                self.pendingSend?.remainingSeconds = remaining
                do {
                    try await Task.sleep(for: .seconds(1))
                } catch {
                    return
                }
            }
            guard !Task.isCancelled, let payload = self.pendingSendPayload else { return }
            self.pendingSend = nil
            self.pendingSendPayload = nil
            self.pendingSendTask = nil
            do {
                try await self.sendOutgoingMessage(payload.draft)
                await self.deleteDraftIfNeeded(payload.existingDraftId)
            } catch {
                self.showBanner("发送失败：\(error.localizedDescription)", isError: true)
                self.reopenComposeFromDraft(payload.draft, existingDraftId: payload.existingDraftId, title: "发送失败 · 重新编辑")
            }
        }
    }

    func cancelPendingSendAndReopen() {
        pendingSendTask?.cancel()
        pendingSendTask = nil
        pendingSend = nil
        guard let payload = pendingSendPayload else { return }
        pendingSendPayload = nil
        showBanner(L("已取消发送，邮件已重新打开编辑"), isError: false)
        reopenComposeFromDraft(payload.draft, existingDraftId: payload.existingDraftId, title: L("已撤销发送 · 继续编辑", en: "Send Cancelled · Draft", ja: "送信取消 · 下書き編集"))
    }

    func sendPendingImmediately() {
        pendingSendTask?.cancel()
        pendingSendTask = nil
        pendingSend = nil
        guard let payload = pendingSendPayload else { return }
        pendingSendPayload = nil
        Task {
            do {
                try await self.sendOutgoingMessage(payload.draft)
                await self.deleteDraftIfNeeded(payload.existingDraftId)
            } catch {
                self.showBanner("发送失败：\(error.localizedDescription)", isError: true)
                self.reopenComposeFromDraft(payload.draft, existingDraftId: payload.existingDraftId, title: "发送失败 · 重新编辑")
            }
        }
    }

    private func reopenComposeFromDraft(_ draft: OutgoingMessage, existingDraftId: String?, title: String) {
        presentCompose(ComposeContext(
            defaultAccountId: draft.fromAccountId,
            initialTo: draft.to.map(\.formattedRFC5322).joined(separator: ", "),
            initialCc: draft.cc.map(\.formattedRFC5322).joined(separator: ", "),
            initialSubject: draft.subject,
            initialBody: draft.textBody,
            initialAttachments: draft.attachments,
            inReplyTo: draft.inReplyTo,
            references: draft.references,
            existingDraftId: existingDraftId,
            title: title
        ))
    }

    // MARK: - Banner Notice

    func showBanner(_ message: String, isError: Bool, canUndoDelete: Bool = false) {
        let notice = BannerNotice(isError: isError, message: L(message), canUndoDelete: canUndoDelete)
        self.bannerNotice = notice
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(isError ? 6 : (canUndoDelete ? 5.5 : 3.2)))
            if self?.bannerNotice?.id == notice.id {
                self?.bannerNotice = nil
            }
        }
    }
}

private extension Double {
    func rounded(toPlaces places: Int) -> Double {
        let factor = pow(10.0, Double(places))
        return (self * factor).rounded() / factor
    }
}
