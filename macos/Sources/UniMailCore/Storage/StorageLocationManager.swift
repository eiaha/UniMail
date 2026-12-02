import Foundation

/// Persisted storage & iCloud configuration shared between UniMail.app and unimail-mcp.
public struct UniMailStorageConfig: Codable, Equatable, Sendable {
    public var customDataDirectory: String?
    public var autoBackupToICloud: Bool
    public var lastICloudBackupDate: Date?

    public init(
        customDataDirectory: String? = nil,
        autoBackupToICloud: Bool = false,
        lastICloudBackupDate: Date? = nil
    ) {
        self.customDataDirectory = customDataDirectory
        self.autoBackupToICloud = autoBackupToICloud
        self.lastICloudBackupDate = lastICloudBackupDate
    }
}

public struct ICloudBackupSummary: Codable, Sendable {
    public var backedUpAt: Date
    public var accountCount: Int
    public var messageCount: Int
    public var templateCount: Int
    public var includesEncryptedVault: Bool
    public var databaseByteSize: Int64

    public init(
        backedUpAt: Date = Date(),
        accountCount: Int,
        messageCount: Int,
        templateCount: Int,
        includesEncryptedVault: Bool,
        databaseByteSize: Int64
    ) {
        self.backedUpAt = backedUpAt
        self.accountCount = accountCount
        self.messageCount = messageCount
        self.templateCount = templateCount
        self.includesEncryptedVault = includesEncryptedVault
        self.databaseByteSize = databaseByteSize
    }
}

public enum StorageLocationError: LocalizedError {
    case iCloudDriveUnavailable
    case iCloudBackupNotFound
    case sameDirectory
    case invalidDirectory(String)

    public var errorDescription: String? {
        switch self {
        case .iCloudDriveUnavailable:
            return "未检测到本机 iCloud 云盘目录（请确认已在 macOS 系统设置中登录 Apple 账户并开启 iCloud 云盘）"
        case .iCloudBackupNotFound:
            return "iCloud 云盘中尚未找到 UniMail 备份数据"
        case .sameDirectory:
            return "选择的目录与当前数据目录相同"
        case .invalidDirectory(let path):
            return "无法访问目标目录：\(path)"
        }
    }
}

/// Manages UniMail's active data directory (default, custom folder, or iCloud Drive),
/// safe data migration between directories, and atomic iCloud Drive backup/restore
/// of added mailboxes, encrypted credentials, templates, and offline email database.
public enum StorageLocationManager {
    private static let managedFilenames = [
        "unimail.sqlite",
        "unimail.sqlite-wal",
        "unimail.sqlite-shm",
        "vault.enc",
        ".vault.key"
    ]

    public static var defaultApplicationSupportDirectory: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport.appendingPathComponent("UniMail", isDirectory: true)
    }

    public static var configFileURL: URL {
        defaultApplicationSupportDirectory.appendingPathComponent("storage-config.json")
    }

    /// Standard macOS iCloud Drive local synced directory (`~/Library/Mobile Documents/com~apple~CloudDocs/UniMail`).
    public static var iCloudDriveRootDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs", isDirectory: true)
    }

    public static var iCloudUniMailDirectory: URL {
        iCloudDriveRootDirectory.appendingPathComponent("UniMail", isDirectory: true)
    }

    public static var isICloudDriveAvailable: Bool {
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: iCloudDriveRootDirectory.path, isDirectory: &isDir) && isDir.boolValue
    }

    public static func loadConfig(configURL: URL? = nil) -> UniMailStorageConfig {
        let url = configURL ?? configFileURL
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(UniMailStorageConfig.self, from: data) else {
            return UniMailStorageConfig()
        }
        return decoded
    }

    public static func saveConfig(_ config: UniMailStorageConfig, configURL: URL? = nil) throws {
        let url = configURL ?? configFileURL
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(config)
        try data.write(to: url, options: [.atomic])
    }

    /// Resolves the active storage directory used by both UniMail.app and unimail-mcp.
    public static func activeDataDirectory(configURL: URL? = nil) -> URL {
        if configURL == nil,
           let envDir = ProcessInfo.processInfo.environment["UNIMAIL_STORAGE_DIR"]?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !envDir.isEmpty {
            return URL(fileURLWithPath: envDir, isDirectory: true)
        }
        let config = loadConfig(configURL: configURL)
        if let custom = config.customDataDirectory?.trimmingCharacters(in: .whitespacesAndNewlines),
           !custom.isEmpty {
            return URL(fileURLWithPath: custom, isDirectory: true)
        }
        return defaultApplicationSupportDirectory
    }

    public static func activeDatabaseURL(configURL: URL? = nil) -> URL {
        activeDataDirectory(configURL: configURL).appendingPathComponent("unimail.sqlite")
    }

    /// Computes total disk usage of UniMail data files inside a directory.
    public static func directoryDataSize(at directory: URL) -> Int64 {
        var total: Int64 = 0
        for name in managedFilenames {
            let fileURL = directory.appendingPathComponent(name)
            if let attrs = try? FileManager.default.attributesOfItem(atPath: fileURL.path),
               let size = attrs[.size] as? NSNumber {
                total += size.int64Value
            }
        }
        return total
    }

    /// Migrates (copies) UniMail's SQLite database + encrypted credential vault from `sourceDir` to `targetDir`.
    /// Call `await store.checkpointWAL()` before invoking to ensure WAL is flushed into `unimail.sqlite`.
    public static func migrateData(
        from sourceDir: URL,
        to targetDir: URL,
        copyExistingData: Bool,
        activeStore: MailStore? = nil,
        configURL: URL? = nil
    ) async throws {
        let srcPath = sourceDir.standardizedFileURL.path
        let dstPath = targetDir.standardizedFileURL.path
        guard srcPath != dstPath else {
            throw StorageLocationError.sameDirectory
        }

        try FileManager.default.createDirectory(at: targetDir, withIntermediateDirectories: true)
        guard FileManager.default.isWritableFile(atPath: targetDir.path) else {
            throw StorageLocationError.invalidDirectory(targetDir.path)
        }

        if copyExistingData {
            // Safely create a clean single-file snapshot of the live SQLite database into targetDir
            let targetDB = targetDir.appendingPathComponent("unimail.sqlite")
            if let activeStore {
                try? FileManager.default.removeItem(at: targetDB)
                try? FileManager.default.removeItem(at: targetDir.appendingPathComponent("unimail.sqlite-wal"))
                try? FileManager.default.removeItem(at: targetDir.appendingPathComponent("unimail.sqlite-shm"))
                try await activeStore.exportCleanSnapshot(to: targetDB)
            } else {
                let srcDB = sourceDir.appendingPathComponent("unimail.sqlite")
                if FileManager.default.fileExists(atPath: srcDB.path) {
                    try? FileManager.default.removeItem(at: targetDB)
                    try FileManager.default.copyItem(at: srcDB, to: targetDB)
                }
            }

            // Copy AES-256-GCM encrypted credential vault & key with strict 0600 permissions
            for secretFile in ["vault.enc", ".vault.key"] {
                let src = sourceDir.appendingPathComponent(secretFile)
                let dst = targetDir.appendingPathComponent(secretFile)
                if FileManager.default.fileExists(atPath: src.path) {
                    try? FileManager.default.removeItem(at: dst)
                    try FileManager.default.copyItem(at: src, to: dst)
                    try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: dst.path)
                }
            }
        }

        // Persist the new storage pointer
        var config = loadConfig(configURL: configURL)
        let defaultPath = defaultApplicationSupportDirectory.standardizedFileURL.path
        config.customDataDirectory = (dstPath == defaultPath) ? nil : dstPath
        try saveConfig(config, configURL: configURL)
    }

    // MARK: - iCloud Drive Complete Backup & Restore (Accounts + Credentials + Templates + All Mail Data)

    /// Saves a complete, atomic snapshot of all accounts, encrypted credentials, templates,
    /// and the entire mail database into `iCloud Drive/UniMail/iCloudSync/` (or a custom URL for testing).
    public static func backupToICloud(
        store: MailStore,
        sourceDataDirectory: URL,
        iCloudBaseDirectory: URL? = nil,
        configURL: URL? = nil
    ) async throws -> ICloudBackupSummary {
        let baseDir: URL
        if let customICloud = iCloudBaseDirectory {
            baseDir = customICloud
        } else {
            guard isICloudDriveAvailable else {
                throw StorageLocationError.iCloudDriveUnavailable
            }
            baseDir = iCloudUniMailDirectory
        }

        let syncDir = baseDir.appendingPathComponent("iCloudSync", isDirectory: true)
        try FileManager.default.createDirectory(at: syncDir, withIntermediateDirectories: true)

        // 1. Atomic SQLite snapshot via VACUUM INTO (safe while live DB is open!)
        let dbSnapshotURL = syncDir.appendingPathComponent("unimail-backup.sqlite")
        try? FileManager.default.removeItem(at: dbSnapshotURL)
        try await store.exportCleanSnapshot(to: dbSnapshotURL)

        // 2. Human-inspectable portable JSON exports of added accounts & templates
        let accounts = try await store.fetchAccounts()
        let templates = try await store.fetchTemplates()
        let messageCount = try await store.totalMessageCount()

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        try encoder.encode(accounts).write(to: syncDir.appendingPathComponent("accounts.json"), options: [.atomic])
        try encoder.encode(templates).write(to: syncDir.appendingPathComponent("templates.json"), options: [.atomic])

        // 3. Copy AES-256-GCM encrypted credential vault & key
        var hasVault = false
        for secretFile in ["vault.enc", ".vault.key"] {
            let src = sourceDataDirectory.appendingPathComponent(secretFile)
            let dst = syncDir.appendingPathComponent(secretFile)
            if FileManager.default.fileExists(atPath: src.path) {
                try? FileManager.default.removeItem(at: dst)
                try FileManager.default.copyItem(at: src, to: dst)
                try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: dst.path)
                if secretFile == "vault.enc" { hasVault = true }
            }
        }

        let dbBytes = ((try? FileManager.default.attributesOfItem(atPath: dbSnapshotURL.path)[.size]) as? NSNumber)?.int64Value ?? 0
        let summary = ICloudBackupSummary(
            backedUpAt: Date(),
            accountCount: accounts.count,
            messageCount: messageCount,
            templateCount: templates.count,
            includesEncryptedVault: hasVault,
            databaseByteSize: dbBytes
        )
        try encoder.encode(summary).write(to: syncDir.appendingPathComponent("manifest.json"), options: [.atomic])

        var config = loadConfig(configURL: configURL)
        config.lastICloudBackupDate = summary.backedUpAt
        try? saveConfig(config, configURL: configURL)

        return summary
    }

    public static func inspectICloudBackup(iCloudBaseDirectory: URL? = nil) -> ICloudBackupSummary? {
        let baseDir = iCloudBaseDirectory ?? iCloudUniMailDirectory
        let manifestURL = baseDir.appendingPathComponent("iCloudSync/manifest.json")
        guard let data = try? Data(contentsOf: manifestURL) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(ICloudBackupSummary.self, from: data)
    }

    /// Restores all accounts, encrypted credentials, templates, and mail data from iCloud Drive
    /// into `targetDataDirectory`.
    public static func restoreFromICloud(
        to targetDataDirectory: URL,
        iCloudBaseDirectory: URL? = nil
    ) throws -> ICloudBackupSummary {
        let baseDir: URL
        if let customICloud = iCloudBaseDirectory {
            baseDir = customICloud
        } else {
            guard isICloudDriveAvailable else {
                throw StorageLocationError.iCloudDriveUnavailable
            }
            baseDir = iCloudUniMailDirectory
        }

        let syncDir = baseDir.appendingPathComponent("iCloudSync", isDirectory: true)
        let backupDB = syncDir.appendingPathComponent("unimail-backup.sqlite")
        guard FileManager.default.fileExists(atPath: backupDB.path) else {
            throw StorageLocationError.iCloudBackupNotFound
        }

        try FileManager.default.createDirectory(at: targetDataDirectory, withIntermediateDirectories: true)

        // Replace target SQLite database cleanly (remove stale WAL/SHM files)
        let targetDB = targetDataDirectory.appendingPathComponent("unimail.sqlite")
        try? FileManager.default.removeItem(at: targetDB)
        try? FileManager.default.removeItem(at: targetDataDirectory.appendingPathComponent("unimail.sqlite-wal"))
        try? FileManager.default.removeItem(at: targetDataDirectory.appendingPathComponent("unimail.sqlite-shm"))
        try FileManager.default.copyItem(at: backupDB, to: targetDB)

        // Restore encrypted credentials vault & key
        for secretFile in ["vault.enc", ".vault.key"] {
            let src = syncDir.appendingPathComponent(secretFile)
            let dst = targetDataDirectory.appendingPathComponent(secretFile)
            if FileManager.default.fileExists(atPath: src.path) {
                try? FileManager.default.removeItem(at: dst)
                try FileManager.default.copyItem(at: src, to: dst)
                try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: dst.path)
            }
        }

        if let summary = inspectICloudBackup(iCloudBaseDirectory: baseDir) {
            return summary
        }
        return ICloudBackupSummary(
            backedUpAt: Date(),
            accountCount: 0,
            messageCount: 0,
            templateCount: 0,
            includesEncryptedVault: FileManager.default.fileExists(atPath: targetDataDirectory.appendingPathComponent("vault.enc").path),
            databaseByteSize: directoryDataSize(at: targetDataDirectory)
        )
    }
}
