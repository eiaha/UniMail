import Foundation
import Security
import CryptoKit
import Darwin

public protocol SecretStore: Sendable {
    func savePassword(_ password: String, forAccount accountId: UUID) throws
    func loadPassword(forAccount accountId: UUID) throws -> String?
    func deletePassword(forAccount accountId: UUID) throws
}

public enum KeychainError: LocalizedError {
    case encodingFailed
    case unhandledStatus(OSStatus)
    case vaultEncryptionFailed

    public var errorDescription: String? {
        switch self {
        case .encodingFailed:
            return "无法编码密码数据"
        case .unhandledStatus(let status):
            return "macOS 钥匙串访问错误（状态码：\(status)）"
        case .vaultEncryptionFailed:
            return "本地加密凭据库读写失败"
        }
    }
}

/// Zero-popup local AES-256-GCM encrypted credential vault stored in
/// `~/Library/Application Support/UniMail/vault.enc` (0600 owner-only permissions).
/// Eliminates macOS Legacy Keychain repeated ACL password popups across local rebuilds
/// and allows both UniMail.app and unimail-mcp (AI Agents) to share credentials seamlessly.
public final class LocalEncryptedSecretStore: SecretStore, @unchecked Sendable {
    private let lock = NSLock()
    private let directoryURL: URL
    private let vaultURL: URL
    private let keyURL: URL
    private let lockFileURL: URL
    private let legacyKeychain: KeychainService?
    private var cache: [String: String]?
    private var cacheStamp: (mtime: Date?, size: Int64?, inode: UInt64?) = (nil, nil, nil)

    public init(directoryURL: URL? = nil, migrateFromLegacyKeychain: Bool = true) {
        let baseDir: URL
        if let directoryURL {
            baseDir = directoryURL
        } else {
            baseDir = StorageLocationManager.activeDataDirectory()
        }
        self.directoryURL = baseDir
        self.vaultURL = baseDir.appendingPathComponent("vault.enc")
        self.keyURL = baseDir.appendingPathComponent(".vault.key")
        self.lockFileURL = baseDir.appendingPathComponent(".vault.lock")
        self.legacyKeychain = migrateFromLegacyKeychain ? KeychainService() : nil
    }

    private func withFileLock<T>(exclusive: Bool, _ body: () throws -> T) throws -> T {
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        let fd = open(lockFileURL.path, O_CREAT | O_RDWR, 0o600)
        guard fd >= 0 else {
            return try body()
        }
        defer {
            flock(fd, LOCK_UN)
            close(fd)
        }
        let mode: Int32 = exclusive ? LOCK_EX : LOCK_SH
        while flock(fd, mode) != 0 {
            if errno == EINTR { continue }
            break
        }
        return try body()
    }

    public func savePassword(_ password: String, forAccount accountId: UUID) throws {
        lock.lock()
        defer { lock.unlock() }

        try withFileLock(exclusive: true) {
            var map = try loadVaultMapLocked()
            map[accountId.uuidString] = password
            try persistVaultMapLocked(map)
            cache = map
        }
    }

    public func loadPassword(forAccount accountId: UUID) throws -> String? {
        lock.lock()
        defer { lock.unlock() }

        let key = accountId.uuidString
        let found: String? = try withFileLock(exclusive: false) {
            let map = try loadVaultMapLocked()
            if let existing = map[key], !existing.isEmpty {
                return existing
            }
            return nil
        }
        if let found {
            return found
        }

        // One-time automatic migration if user previously saved credentials in Legacy Keychain
        if let legacy = legacyKeychain,
           let migrated = try? legacy.loadPassword(forAccount: accountId),
           !migrated.isEmpty {
            try? withFileLock(exclusive: true) {
                var map = try loadVaultMapLocked()
                map[key] = migrated
                try persistVaultMapLocked(map)
                cache = map
            }
            return migrated
        }
        return nil
    }

    public func deletePassword(forAccount accountId: UUID) throws {
        lock.lock()
        defer { lock.unlock() }

        try withFileLock(exclusive: true) {
            var map = try loadVaultMapLocked()
            map.removeValue(forKey: accountId.uuidString)
            try persistVaultMapLocked(map)
            cache = map
        }
        try? legacyKeychain?.deletePassword(forAccount: accountId)
    }

    private func loadOrCreateSymmetricKeyLocked() throws -> SymmetricKey {
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        if FileManager.default.fileExists(atPath: keyURL.path),
           let keyData = try? Data(contentsOf: keyURL),
           keyData.count == 32 {
            return SymmetricKey(data: keyData)
        }
        let newKey = SymmetricKey(size: .bits256)
        let raw = newKey.withUnsafeBytes { Data($0) }
        try raw.write(to: keyURL, options: [.atomic])
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: keyURL.path)
        return newKey
    }

    private func currentVaultFileStamp() -> (mtime: Date?, size: Int64?, inode: UInt64?) {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: vaultURL.path) else {
            return (nil, nil, nil)
        }
        let mtime = attrs[.modificationDate] as? Date
        let size = (attrs[.size] as? NSNumber)?.int64Value
        let inode = (attrs[.systemFileNumber] as? NSNumber)?.uint64Value
        return (mtime, size, inode)
    }

    private func loadVaultMapLocked() throws -> [String: String] {
        let stamp = currentVaultFileStamp()
        if let cache,
           stamp.mtime == cacheStamp.mtime && stamp.size == cacheStamp.size && stamp.inode == cacheStamp.inode {
            return cache
        }
        guard FileManager.default.fileExists(atPath: vaultURL.path) else {
            cache = [:]
            cacheStamp = (nil, nil, nil)
            return [:]
        }
        let key = try loadOrCreateSymmetricKeyLocked()
        let encrypted = try Data(contentsOf: vaultURL)
        guard !encrypted.isEmpty else {
            cache = [:]
            cacheStamp = stamp
            return [:]
        }
        do {
            let sealedBox = try AES.GCM.SealedBox(combined: encrypted)
            let plaintext = try AES.GCM.open(sealedBox, using: key)
            let decoded = try JSONDecoder().decode([String: String].self, from: plaintext)
            cache = decoded
            cacheStamp = stamp
            return decoded
        } catch {
            throw KeychainError.vaultEncryptionFailed
        }
    }

    private func persistVaultMapLocked(_ map: [String: String]) throws {
        let key = try loadOrCreateSymmetricKeyLocked()
        let plaintext = try JSONEncoder().encode(map)
        guard let sealed = try? AES.GCM.seal(plaintext, using: key),
              let combined = sealed.combined else {
            throw KeychainError.vaultEncryptionFailed
        }
        try combined.write(to: vaultURL, options: [.atomic])
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: vaultURL.path)
        cacheStamp = currentVaultFileStamp()
    }
}

/// Legacy macOS Keychain-backed credential store (kept for one-time migration & optional direct use).
public final class KeychainService: SecretStore {
    private let service: String

    public init(service: String = "com.unimail.macos.credentials") {
        self.service = service
    }

    public func savePassword(_ password: String, forAccount accountId: UUID) throws {
        guard let data = password.data(using: .utf8) else {
            throw KeychainError.encodingFailed
        }
        let accountKey = accountId.uuidString

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: accountKey
        ]

        let attributesToUpdate: [String: Any] = [
            kSecValueData as String: data
        ]

        let updateStatus = SecItemUpdate(query as CFDictionary, attributesToUpdate as CFDictionary)
        if updateStatus == errSecItemNotFound {
            var addQuery = query
            addQuery[kSecValueData as String] = data
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
            guard addStatus == errSecSuccess else {
                throw KeychainError.unhandledStatus(addStatus)
            }
        } else if updateStatus != errSecSuccess {
            throw KeychainError.unhandledStatus(updateStatus)
        }
    }

    public func loadPassword(forAccount accountId: UUID) throws -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: accountId.uuidString,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess, let data = item as? Data else {
            throw KeychainError.unhandledStatus(status)
        }
        return String(data: data, encoding: .utf8)
    }

    public func deletePassword(forAccount accountId: UUID) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: accountId.uuidString
        ]
        let status = SecItemDelete(query as CFDictionary)
        if status != errSecSuccess && status != errSecItemNotFound {
            throw KeychainError.unhandledStatus(status)
        }
    }
}

/// Thread-safe in-memory secret store for unit testing or demo mode.
public final class InMemorySecretStore: SecretStore, @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [UUID: String] = [:]

    public init() {}

    public func savePassword(_ password: String, forAccount accountId: UUID) throws {
        lock.lock()
        defer { lock.unlock() }
        storage[accountId] = password
    }

    public func loadPassword(forAccount accountId: UUID) throws -> String? {
        lock.lock()
        defer { lock.unlock() }
        return storage[accountId]
    }

    public func deletePassword(forAccount accountId: UUID) throws {
        lock.lock()
        defer { lock.unlock() }
        storage.removeValue(forKey: accountId)
    }
}
