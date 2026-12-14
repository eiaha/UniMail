import Foundation
import SQLite3
import CryptoKit

public enum MailStoreError: LocalizedError {
    case openFailed(String)
    case executionFailed(String)
    case prepareFailed(String)

    public var errorDescription: String? {
        switch self {
        case .openFailed(let msg): return "无法打开本地邮件数据库：\(msg)"
        case .executionFailed(let msg): return "数据库执行失败：\(msg)"
        case .prepareFailed(let msg): return "数据库语句准备失败：\(msg)"
        }
    }
}

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

/// Local offline SQLite + FTS5 database storing accounts, folders, messages, and attachments.
public actor MailStore {
    nonisolated(unsafe) private var db: OpaquePointer?
    private let databasePath: String
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    public init(databaseURL: URL? = nil) throws {
        let path: String
        if let url = databaseURL {
            let dir = url.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            path = url.path
        } else {
            let activeURL = StorageLocationManager.activeDatabaseURL()
            try FileManager.default.createDirectory(at: activeURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            path = activeURL.path
        }

        var handle: OpaquePointer?
        let flags = SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX
        if sqlite3_open_v2(path, &handle, flags, nil) != SQLITE_OK {
            let err = handle.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "Unknown error"
            sqlite3_close(handle)
            throw MailStoreError.openFailed(err)
        }
        self.db = handle
        self.databasePath = path
        try Self.initializeSchema(db: handle)
    }

    /// Creates an in-memory database (ideal for unit tests).
    public init(inMemory: Bool) throws {
        var handle: OpaquePointer?
        let path = inMemory ? ":memory:" : "/tmp/unimail_tmp.sqlite"
        let flags = SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX
        if sqlite3_open_v2(path, &handle, flags, nil) != SQLITE_OK {
            let err = handle.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "Unknown error"
            sqlite3_close(handle)
            throw MailStoreError.openFailed(err)
        }
        self.db = handle
        self.databasePath = path
        try Self.initializeSchema(db: handle)
    }

    deinit {
        if let db {
            sqlite3_close(db)
        }
    }

    private static func initializeSchema(db: OpaquePointer?) throws {
        let sql = """
        PRAGMA journal_mode = WAL;
        PRAGMA synchronous = NORMAL;
        PRAGMA cache_size = -16000;
        PRAGMA temp_store = MEMORY;
        PRAGMA busy_timeout = 5000;
        PRAGMA foreign_keys = ON;

        CREATE TABLE IF NOT EXISTS accounts (
            id TEXT PRIMARY KEY,
            display_name TEXT NOT NULL,
            email_address TEXT NOT NULL,
            username TEXT NOT NULL,
            provider_id TEXT NOT NULL,
            imap_host TEXT NOT NULL,
            imap_port INTEGER NOT NULL,
            imap_security TEXT NOT NULL,
            smtp_host TEXT NOT NULL,
            smtp_port INTEGER NOT NULL,
            smtp_security TEXT NOT NULL,
            requires_imap_id INTEGER NOT NULL DEFAULT 0,
            color TEXT NOT NULL,
            is_enabled INTEGER NOT NULL DEFAULT 1,
            is_demo INTEGER NOT NULL DEFAULT 0,
            last_sync_date REAL,
            last_error TEXT,
            created_at REAL NOT NULL
        );

        CREATE TABLE IF NOT EXISTS folders (
            id TEXT PRIMARY KEY,
            account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
            imap_name TEXT NOT NULL,
            display_name TEXT NOT NULL,
            delimiter TEXT NOT NULL,
            role TEXT NOT NULL,
            unread_count INTEGER NOT NULL DEFAULT 0,
            total_count INTEGER NOT NULL DEFAULT 0,
            uid_validity INTEGER NOT NULL DEFAULT 0,
            highest_uid INTEGER NOT NULL DEFAULT 0
        );

        CREATE TABLE IF NOT EXISTS messages (
            id TEXT PRIMARY KEY,
            account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
            folder_id TEXT NOT NULL REFERENCES folders(id) ON DELETE CASCADE,
            folder_role TEXT NOT NULL,
            uid INTEGER NOT NULL,
            message_id_header TEXT,
            in_reply_to TEXT,
            references_header TEXT,
            subject TEXT NOT NULL,
            from_name TEXT,
            from_address TEXT NOT NULL,
            to_json TEXT NOT NULL,
            cc_json TEXT NOT NULL,
            date REAL NOT NULL,
            snippet TEXT NOT NULL,
            text_body TEXT,
            html_body TEXT,
            is_read INTEGER NOT NULL DEFAULT 0,
            is_starred INTEGER NOT NULL DEFAULT 0,
            has_attachments INTEGER NOT NULL DEFAULT 0,
            is_body_loaded INTEGER NOT NULL DEFAULT 0,
            size INTEGER NOT NULL DEFAULT 0
        );

        CREATE INDEX IF NOT EXISTS idx_folders_account ON folders(account_id);
        CREATE INDEX IF NOT EXISTS idx_messages_date ON messages(date DESC);
        CREATE INDEX IF NOT EXISTS idx_messages_account_role ON messages(account_id, folder_role, date DESC);
        CREATE INDEX IF NOT EXISTS idx_messages_folder_uid ON messages(folder_id, uid DESC);
        CREATE INDEX IF NOT EXISTS idx_messages_folder_read ON messages(folder_id, is_read);
        CREATE INDEX IF NOT EXISTS idx_messages_role_date ON messages(folder_role, date DESC);
        CREATE INDEX IF NOT EXISTS idx_messages_unread_role ON messages(is_read, folder_role, date DESC);
        CREATE INDEX IF NOT EXISTS idx_messages_starred_date ON messages(is_starred, date DESC);
        CREATE INDEX IF NOT EXISTS idx_messages_account_msgid ON messages(account_id, message_id_header);

        CREATE TABLE IF NOT EXISTS attachments (
            id TEXT PRIMARY KEY,
            message_id TEXT NOT NULL REFERENCES messages(id) ON DELETE CASCADE,
            filename TEXT NOT NULL,
            mime_type TEXT NOT NULL,
            size INTEGER NOT NULL,
            content_id TEXT,
            is_inline INTEGER NOT NULL DEFAULT 0,
            data BLOB
        );
        CREATE INDEX IF NOT EXISTS idx_attachments_message_id ON attachments(message_id);

        CREATE VIRTUAL TABLE IF NOT EXISTS messages_fts USING fts5(
            message_id UNINDEXED,
            subject,
            sender,
            recipients,
            body
        );

        CREATE TABLE IF NOT EXISTS templates (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            category TEXT NOT NULL,
            subject TEXT NOT NULL,
            body TEXT NOT NULL,
            is_built_in INTEGER NOT NULL DEFAULT 0,
            created_at REAL NOT NULL,
            updated_at REAL NOT NULL
        );

        CREATE TABLE IF NOT EXISTS mail_rules (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            is_enabled INTEGER NOT NULL DEFAULT 1,
            account_id TEXT,
            match_field TEXT NOT NULL,
            match_keyword TEXT NOT NULL,
            action TEXT NOT NULL,
            target_folder_id TEXT,
            created_at REAL NOT NULL
        );

        CREATE TABLE IF NOT EXISTS contacts (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            email TEXT NOT NULL UNIQUE,
            group_name TEXT NOT NULL DEFAULT '常用联系人',
            note TEXT NOT NULL DEFAULT '',
            is_vip INTEGER NOT NULL DEFAULT 0,
            created_at REAL NOT NULL
        );

        CREATE TABLE IF NOT EXISTS scheduled_sends (
            id TEXT PRIMARY KEY,
            account_id TEXT NOT NULL,
            scheduled_at REAL NOT NULL,
            subject TEXT NOT NULL,
            recipient_summary TEXT NOT NULL,
            payload_json TEXT NOT NULL,
            existing_draft_id TEXT,
            created_at REAL NOT NULL
        );

        CREATE TABLE IF NOT EXISTS saved_searches (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            query TEXT NOT NULL,
            icon TEXT NOT NULL DEFAULT 'magnifyingglass.circle.fill',
            created_at REAL NOT NULL
        );

        CREATE TABLE IF NOT EXISTS signatures (
            id TEXT PRIMARY KEY,
            account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
            name TEXT NOT NULL,
            content TEXT NOT NULL,
            is_default INTEGER NOT NULL DEFAULT 0,
            updated_at REAL NOT NULL
        );
        """

        var errMsg: UnsafeMutablePointer<CChar>?
        if sqlite3_exec(db, sql, nil, nil, &errMsg) != SQLITE_OK {
            let message = errMsg.map { String(cString: $0) } ?? "Schema error"
            sqlite3_free(errMsg)
            throw MailStoreError.executionFailed(message)
        }

        // Idempotent column migrations for existing databases
        let migrations = [
            "ALTER TABLE accounts ADD COLUMN auth_method TEXT NOT NULL DEFAULT 'password';",
            "ALTER TABLE accounts ADD COLUMN oauth_provider_id TEXT;",
            "ALTER TABLE accounts ADD COLUMN oauth_client_id TEXT;",
            "ALTER TABLE accounts ADD COLUMN reply_to_address TEXT;",
            "ALTER TABLE accounts ADD COLUMN sender_aliases_json TEXT NOT NULL DEFAULT '[]';",
            "ALTER TABLE messages ADD COLUMN color_label TEXT;",
            "ALTER TABLE messages ADD COLUMN snooze_until REAL;",
            "ALTER TABLE messages ADD COLUMN private_note TEXT;",
            "ALTER TABLE messages ADD COLUMN read_receipt_to TEXT;",
            "ALTER TABLE messages ADD COLUMN read_receipt_sent INTEGER NOT NULL DEFAULT 0;",
            "ALTER TABLE mail_rules ADD COLUMN match_mode TEXT NOT NULL DEFAULT 'any';",
            "ALTER TABLE templates ADD COLUMN default_account_id TEXT;",
            "ALTER TABLE templates ADD COLUMN default_sender_name TEXT;"
        ]
        for alter in migrations {
            // Silently ignore "duplicate column name" when already migrated
            sqlite3_exec(db, alter, nil, nil, nil)
        }

        // One-time schema v2 migration: reconcile Gmail [Gmail]/All Mail (archive) mirror copies whose INBOX copy is already read
        var currentUserVersion: Int32 = 0
        var verStmt: OpaquePointer?
        if sqlite3_prepare_v2(db, "PRAGMA user_version;", -1, &verStmt, nil) == SQLITE_OK {
            if sqlite3_step(verStmt) == SQLITE_ROW {
                currentUserVersion = sqlite3_column_int(verStmt, 0)
            }
            sqlite3_finalize(verStmt)
        }
        if currentUserVersion < 2 {
            _ = sqlite3_exec(db, """
                UPDATE messages
                SET is_read = 1
                WHERE is_read = 0
                  AND folder_role = 'archive'
                  AND COALESCE(message_id_header, '') != ''
                  AND EXISTS (
                      SELECT 1 FROM messages m2
                      WHERE m2.account_id = messages.account_id
                        AND m2.message_id_header = messages.message_id_header
                        AND m2.folder_role != 'archive'
                        AND m2.is_read = 1
                  );
                UPDATE folders
                SET unread_count = (
                    SELECT COUNT(*) FROM messages m
                    WHERE m.folder_id = folders.id AND m.is_read = 0
                );
                PRAGMA user_version = 2;
            """, nil, nil, nil)
        }
    }

    /// Explicitly checkpoints WAL and closes the SQLite handle cleanly (used prior to iCloud restore/migration).
    public func close() {
        if let db {
            sqlite3_wal_checkpoint_v2(db, nil, SQLITE_CHECKPOINT_TRUNCATE, nil, nil)
            sqlite3_close_v2(db)
            self.db = nil
        }
    }

    private static let excludeArchiveMirrorDuplicateSQL = """
        NOT (
            COALESCE(m.message_id_header, '') != ''
            AND (
                (
                    m.folder_role = 'archive'
                    AND EXISTS (
                        SELECT 1 FROM messages m2
                        WHERE m2.account_id = m.account_id
                          AND m2.message_id_header = m.message_id_header
                          AND m2.folder_role NOT IN ('archive', 'trash', 'junk', 'sent', 'drafts', 'flagged')
                    )
                )
                OR (
                    m.folder_role = 'flagged'
                    AND EXISTS (
                        SELECT 1 FROM messages m2
                        WHERE m2.account_id = m.account_id
                          AND m2.message_id_header = m.message_id_header
                          AND m2.folder_role NOT IN ('flagged', 'trash', 'junk')
                    )
                )
                OR (
                    m.folder_role = 'custom'
                    AND EXISTS (
                        SELECT 1 FROM messages m2
                        WHERE m2.account_id = m.account_id
                          AND m2.message_id_header = m.message_id_header
                          AND (
                              m2.folder_role = 'inbox'
                              OR (m2.folder_role = 'custom' AND m2.id < m.id)
                          )
                    )
                )
            )
        )
    """

    // MARK: - Accounts

    public func upsertAccount(_ account: MailAccount) throws {
        let sql = """
        INSERT INTO accounts (
            id, display_name, email_address, username, provider_id,
            imap_host, imap_port, imap_security,
            smtp_host, smtp_port, smtp_security,
            requires_imap_id, color, is_enabled, is_demo,
            last_sync_date, last_error, created_at,
            auth_method, oauth_provider_id, oauth_client_id,
            reply_to_address, sender_aliases_json
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            display_name = excluded.display_name,
            email_address = excluded.email_address,
            username = excluded.username,
            provider_id = excluded.provider_id,
            imap_host = excluded.imap_host,
            imap_port = excluded.imap_port,
            imap_security = excluded.imap_security,
            smtp_host = excluded.smtp_host,
            smtp_port = excluded.smtp_port,
            smtp_security = excluded.smtp_security,
            requires_imap_id = excluded.requires_imap_id,
            color = excluded.color,
            is_enabled = excluded.is_enabled,
            is_demo = excluded.is_demo,
            last_sync_date = excluded.last_sync_date,
            last_error = excluded.last_error,
            auth_method = excluded.auth_method,
            oauth_provider_id = excluded.oauth_provider_id,
            oauth_client_id = excluded.oauth_client_id,
            reply_to_address = excluded.reply_to_address,
            sender_aliases_json = excluded.sender_aliases_json;
        """
        let stmt = try prepare(sql)
        defer { sqlite3_finalize(stmt) }

        let aliasesJSON = (try? String(data: encoder.encode(account.senderAliases), encoding: .utf8)) ?? "[]"

        bindText(stmt, 1, account.id.uuidString)
        bindText(stmt, 2, account.displayName)
        bindText(stmt, 3, account.emailAddress)
        bindText(stmt, 4, account.username)
        bindText(stmt, 5, account.providerId)
        bindText(stmt, 6, account.imapHost)
        sqlite3_bind_int(stmt, 7, Int32(account.imapPort))
        bindText(stmt, 8, account.imapSecurity.rawValue)
        bindText(stmt, 9, account.smtpHost)
        sqlite3_bind_int(stmt, 10, Int32(account.smtpPort))
        bindText(stmt, 11, account.smtpSecurity.rawValue)
        sqlite3_bind_int(stmt, 12, account.requiresIMAPID ? 1 : 0)
        bindText(stmt, 13, account.color.rawValue)
        sqlite3_bind_int(stmt, 14, account.isEnabled ? 1 : 0)
        sqlite3_bind_int(stmt, 15, account.isDemo ? 1 : 0)
        if let d = account.lastSyncDate {
            sqlite3_bind_double(stmt, 16, d.timeIntervalSince1970)
        } else {
            sqlite3_bind_null(stmt, 16)
        }
        bindOptionalText(stmt, 17, account.lastError)
        sqlite3_bind_double(stmt, 18, account.createdAt.timeIntervalSince1970)
        bindText(stmt, 19, account.authMethod.rawValue)
        bindOptionalText(stmt, 20, account.oauthProviderId)
        bindOptionalText(stmt, 21, account.oauthClientId)
        bindOptionalText(stmt, 22, account.replyToAddress)
        bindText(stmt, 23, aliasesJSON)

        try stepDone(stmt)
    }

    public func fetchAccounts() throws -> [MailAccount] {
        let sql = """
        SELECT id, display_name, email_address, username, provider_id,
               imap_host, imap_port, imap_security,
               smtp_host, smtp_port, smtp_security,
               requires_imap_id, color, is_enabled, is_demo,
               last_sync_date, last_error, created_at,
               auth_method, oauth_provider_id, oauth_client_id,
               reply_to_address, sender_aliases_json
        FROM accounts ORDER BY created_at ASC;
        """
        let stmt = try prepare(sql)
        defer { sqlite3_finalize(stmt) }

        var accounts: [MailAccount] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let id = UUID(uuidString: colText(stmt, 0)) else { continue }
            let lastSync: Date? = sqlite3_column_type(stmt, 15) == SQLITE_NULL
                ? nil
                : Date(timeIntervalSince1970: sqlite3_column_double(stmt, 15))
            let aliasesRaw = colOptionalText(stmt, 22) ?? "[]"
            let aliases = (try? decoder.decode([String].self, from: Data(aliasesRaw.utf8))) ?? []
            let account = MailAccount(
                id: id,
                displayName: colText(stmt, 1),
                emailAddress: colText(stmt, 2),
                username: colText(stmt, 3),
                providerId: colText(stmt, 4),
                authMethod: AuthMethod(rawValue: colText(stmt, 18)) ?? .password,
                oauthProviderId: colOptionalText(stmt, 19),
                oauthClientId: colOptionalText(stmt, 20),
                imapHost: colText(stmt, 5),
                imapPort: Int(sqlite3_column_int(stmt, 6)),
                imapSecurity: SecurityMode(rawValue: colText(stmt, 7)) ?? .implicitTLS,
                smtpHost: colText(stmt, 8),
                smtpPort: Int(sqlite3_column_int(stmt, 9)),
                smtpSecurity: SecurityMode(rawValue: colText(stmt, 10)) ?? .implicitTLS,
                requiresIMAPID: sqlite3_column_int(stmt, 11) != 0,
                color: AccountColor(rawValue: colText(stmt, 12)) ?? .blue,
                isEnabled: sqlite3_column_int(stmt, 13) != 0,
                isDemo: sqlite3_column_int(stmt, 14) != 0,
                lastSyncDate: lastSync,
                lastError: colOptionalText(stmt, 16),
                replyToAddress: colOptionalText(stmt, 21),
                senderAliases: aliases,
                createdAt: Date(timeIntervalSince1970: sqlite3_column_double(stmt, 17))
            )
            accounts.append(account)
        }
        return accounts
    }

    public func deleteAccount(id: UUID) throws {
        // Clean FTS entries belonging to this account first
        let ftsStmt = try prepare("""
            DELETE FROM messages_fts WHERE message_id IN (SELECT id FROM messages WHERE account_id = ?);
        """)
        defer { sqlite3_finalize(ftsStmt) }
        bindText(ftsStmt, 1, id.uuidString)
        try stepDone(ftsStmt)

        let stmt = try prepare("DELETE FROM accounts WHERE id = ?;")
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, 1, id.uuidString)
        try stepDone(stmt)
    }

    // MARK: - Email Templates

    public func ensureBuiltInTemplatesSeeded() throws {
        let countStmt = try prepare("SELECT COUNT(*) FROM templates;")
        defer { sqlite3_finalize(countStmt) }
        var count = 0
        if sqlite3_step(countStmt) == SQLITE_ROW {
            count = Int(sqlite3_column_int(countStmt, 0))
        }
        guard count == 0 else { return }

        for tpl in BuiltInTemplates.all {
            try upsertTemplate(tpl)
        }
    }

    public func upsertTemplate(_ template: MailTemplate) throws {
        let sql = """
        INSERT INTO templates (id, name, category, subject, body, is_built_in, default_account_id, default_sender_name, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            name = excluded.name,
            category = excluded.category,
            subject = excluded.subject,
            body = excluded.body,
            is_built_in = excluded.is_built_in,
            default_account_id = excluded.default_account_id,
            default_sender_name = excluded.default_sender_name,
            updated_at = excluded.updated_at;
        """
        let stmt = try prepare(sql)
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, 1, template.id.uuidString)
        bindText(stmt, 2, template.name)
        bindText(stmt, 3, template.category)
        bindText(stmt, 4, template.subject)
        bindText(stmt, 5, template.body)
        sqlite3_bind_int(stmt, 6, template.isBuiltIn ? 1 : 0)
        bindOptionalText(stmt, 7, template.defaultAccountId?.uuidString)
        bindOptionalText(stmt, 8, template.defaultSenderName)
        sqlite3_bind_double(stmt, 9, template.createdAt.timeIntervalSince1970)
        sqlite3_bind_double(stmt, 10, template.updatedAt.timeIntervalSince1970)
        try stepDone(stmt)
    }

    public func fetchTemplates() throws -> [MailTemplate] {
        try ensureBuiltInTemplatesSeeded()
        let sql = "SELECT id, name, category, subject, body, is_built_in, default_account_id, default_sender_name, created_at, updated_at FROM templates ORDER BY is_built_in ASC, updated_at DESC;"
        let stmt = try prepare(sql)
        defer { sqlite3_finalize(stmt) }

        var results: [MailTemplate] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let id = UUID(uuidString: colText(stmt, 0)) else { continue }
            results.append(MailTemplate(
                id: id,
                name: colText(stmt, 1),
                category: colText(stmt, 2),
                subject: colText(stmt, 3),
                body: colText(stmt, 4),
                isBuiltIn: sqlite3_column_int(stmt, 5) != 0,
                defaultAccountId: colOptionalText(stmt, 6).flatMap(UUID.init(uuidString:)),
                defaultSenderName: colOptionalText(stmt, 7),
                createdAt: Date(timeIntervalSince1970: sqlite3_column_double(stmt, 8)),
                updatedAt: Date(timeIntervalSince1970: sqlite3_column_double(stmt, 9))
            ))
        }
        return results
    }

    public func deleteTemplate(id: UUID) throws {
        let stmt = try prepare("DELETE FROM templates WHERE id = ?;")
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, 1, id.uuidString)
        try stepDone(stmt)
    }

    // MARK: - Folders

    public func upsertFolders(_ folders: [MailFolder]) throws {
        let sql = """
        INSERT INTO folders (
            id, account_id, imap_name, display_name, delimiter, role,
            unread_count, total_count, uid_validity, highest_uid
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            display_name = excluded.display_name,
            delimiter = excluded.delimiter,
            role = excluded.role,
            unread_count = excluded.unread_count,
            total_count = excluded.total_count,
            uid_validity = CASE
                WHEN excluded.uid_validity > 0 THEN excluded.uid_validity
                ELSE folders.uid_validity
            END,
            highest_uid = CASE
                WHEN folders.uid_validity != excluded.uid_validity AND excluded.uid_validity > 0
                THEN excluded.highest_uid
                ELSE MAX(folders.highest_uid, excluded.highest_uid)
            END;
        """
        for folder in folders {
            let stmt = try prepare(sql)
            defer { sqlite3_finalize(stmt) }
            bindText(stmt, 1, folder.id)
            bindText(stmt, 2, folder.accountId.uuidString)
            bindText(stmt, 3, folder.imapName)
            bindText(stmt, 4, folder.displayName)
            bindText(stmt, 5, folder.delimiter)
            bindText(stmt, 6, folder.role.rawValue)
            sqlite3_bind_int(stmt, 7, Int32(folder.unreadCount))
            sqlite3_bind_int(stmt, 8, Int32(folder.totalCount))
            sqlite3_bind_int64(stmt, 9, Int64(folder.uidValidity))
            sqlite3_bind_int64(stmt, 10, Int64(folder.highestUID))
            try stepDone(stmt)
            try recalculateFolderCounts(folderId: folder.id)
        }
    }

    public func fetchFolders(accountId: UUID? = nil) throws -> [MailFolder] {
        let sql: String
        if accountId != nil {
            sql = "SELECT * FROM folders WHERE account_id = ?;"
        } else {
            sql = "SELECT * FROM folders;"
        }
        let stmt = try prepare(sql)
        defer { sqlite3_finalize(stmt) }
        if let accountId {
            bindText(stmt, 1, accountId.uuidString)
        }

        var folders: [MailFolder] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let accId = UUID(uuidString: colText(stmt, 1)) else { continue }
            var folder = MailFolder(
                accountId: accId,
                imapName: colText(stmt, 2),
                displayName: colText(stmt, 3),
                delimiter: colText(stmt, 4),
                role: FolderRole(rawValue: colText(stmt, 5)) ?? .custom,
                unreadCount: Int(sqlite3_column_int(stmt, 6)),
                totalCount: Int(sqlite3_column_int(stmt, 7)),
                uidValidity: UInt32(max(0, sqlite3_column_int64(stmt, 8))),
                highestUID: UInt32(max(0, sqlite3_column_int64(stmt, 9)))
            )
            folder.id = colText(stmt, 0)
            folders.append(folder)
        }
        return folders.sorted {
            if $0.role.sortPriority != $1.role.sortPriority {
                return $0.role.sortPriority < $1.role.sortPriority
            }
            return $0.displayName.localizedCompare($1.displayName) == .orderedAscending
        }
    }

    // MARK: - Messages

    public func upsertMessage(_ message: MailMessage) throws {
        try upsertMessageInternal(message, recalculateCounts: true)
    }

    private func upsertMessageInternal(_ message: MailMessage, recalculateCounts: Bool) throws {
        // Reconcile local uid = 0 placeholder rows (from local move/archive/send) when the real server row (uid > 0) arrives
        var inheritedColorLabel = message.colorLabel?.rawValue
        var inheritedSnoozeUntil = message.snoozeUntil?.timeIntervalSince1970
        var inheritedPrivateNote = message.privateNote
        var inheritedReadReceiptSent = message.readReceiptSent
        var placeholderIdsToDelete: [String] = []

        if message.uid > 0, let rawHdr = message.messageIdHeader, !rawHdr.isEmpty {
            let findStmt = try prepare("""
                SELECT id, color_label, snooze_until, private_note, read_receipt_sent
                FROM messages
                WHERE account_id = ? AND folder_id = ? AND message_id_header = ? AND uid = 0 AND id != ?;
            """)
            defer { sqlite3_finalize(findStmt) }
            bindText(findStmt, 1, message.accountId.uuidString)
            bindText(findStmt, 2, message.folderId)
            bindText(findStmt, 3, rawHdr)
            bindText(findStmt, 4, message.id)
            while sqlite3_step(findStmt) == SQLITE_ROW {
                placeholderIdsToDelete.append(colText(findStmt, 0))
                if inheritedColorLabel == nil {
                    inheritedColorLabel = colOptionalText(findStmt, 1)
                }
                if inheritedSnoozeUntil == nil && sqlite3_column_type(findStmt, 2) != SQLITE_NULL {
                    inheritedSnoozeUntil = sqlite3_column_double(findStmt, 2)
                }
                if inheritedPrivateNote == nil {
                    inheritedPrivateNote = colOptionalText(findStmt, 3)
                }
                if sqlite3_column_int(findStmt, 4) != 0 {
                    inheritedReadReceiptSent = true
                }
            }
        }

        let sql = """
        INSERT INTO messages (
            id, account_id, folder_id, folder_role, uid,
            message_id_header, in_reply_to, references_header,
            subject, from_name, from_address, to_json, cc_json,
            date, snippet, text_body, html_body,
            is_read, is_starred, has_attachments, is_body_loaded, size,
            read_receipt_to, color_label, snooze_until, private_note, read_receipt_sent
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            folder_role = excluded.folder_role,
            subject = excluded.subject,
            from_name = excluded.from_name,
            from_address = excluded.from_address,
            to_json = excluded.to_json,
            cc_json = excluded.cc_json,
            date = excluded.date,
            snippet = CASE WHEN excluded.snippet != '' THEN excluded.snippet ELSE messages.snippet END,
            text_body = COALESCE(excluded.text_body, messages.text_body),
            html_body = COALESCE(excluded.html_body, messages.html_body),
            is_read = excluded.is_read,
            is_starred = excluded.is_starred,
            has_attachments = CASE WHEN excluded.is_body_loaded = 1 THEN excluded.has_attachments ELSE messages.has_attachments END,
            is_body_loaded = MAX(messages.is_body_loaded, excluded.is_body_loaded),
            size = excluded.size,
            read_receipt_to = COALESCE(excluded.read_receipt_to, messages.read_receipt_to),
            color_label = COALESCE(messages.color_label, excluded.color_label),
            snooze_until = COALESCE(messages.snooze_until, excluded.snooze_until),
            private_note = COALESCE(messages.private_note, excluded.private_note),
            read_receipt_sent = MAX(messages.read_receipt_sent, excluded.read_receipt_sent);
        """
        let stmt = try prepare(sql)
        defer { sqlite3_finalize(stmt) }

        let toJSON = (try? String(data: encoder.encode(message.to), encoding: .utf8)) ?? "[]"
        let ccJSON = (try? String(data: encoder.encode(message.cc), encoding: .utf8)) ?? "[]"

        bindText(stmt, 1, message.id)
        bindText(stmt, 2, message.accountId.uuidString)
        bindText(stmt, 3, message.folderId)
        bindText(stmt, 4, message.folderRole.rawValue)
        sqlite3_bind_int64(stmt, 5, Int64(message.uid))
        bindOptionalText(stmt, 6, message.messageIdHeader)
        bindOptionalText(stmt, 7, message.inReplyTo)
        bindOptionalText(stmt, 8, message.references)
        bindText(stmt, 9, message.subject)
        bindOptionalText(stmt, 10, message.from.name)
        bindText(stmt, 11, message.from.address)
        bindText(stmt, 12, toJSON)
        bindText(stmt, 13, ccJSON)
        sqlite3_bind_double(stmt, 14, message.date.timeIntervalSince1970)
        bindText(stmt, 15, message.snippet)
        bindOptionalText(stmt, 16, message.textBody)
        bindOptionalText(stmt, 17, message.htmlBody)
        sqlite3_bind_int(stmt, 18, message.isRead ? 1 : 0)
        sqlite3_bind_int(stmt, 19, message.isStarred ? 1 : 0)
        sqlite3_bind_int(stmt, 20, message.hasAttachments ? 1 : 0)
        sqlite3_bind_int(stmt, 21, message.isBodyLoaded ? 1 : 0)
        sqlite3_bind_int(stmt, 22, Int32(message.size))
        bindOptionalText(stmt, 23, message.readReceiptTo)
        bindOptionalText(stmt, 24, inheritedColorLabel)
        if let snooze = inheritedSnoozeUntil {
            sqlite3_bind_double(stmt, 25, snooze)
        } else {
            sqlite3_bind_null(stmt, 25)
        }
        bindOptionalText(stmt, 26, inheritedPrivateNote)
        sqlite3_bind_int(stmt, 27, inheritedReadReceiptSent ? 1 : 0)

        try stepDone(stmt)

        // Delete reconciled uid = 0 placeholder row(s) so moved/archived/sent messages never duplicate
        for pid in placeholderIdsToDelete {
            let delFTS = try prepare("DELETE FROM messages_fts WHERE message_id = ?;")
            defer { sqlite3_finalize(delFTS) }
            bindText(delFTS, 1, pid)
            try stepDone(delFTS)

            let delMsg = try prepare("DELETE FROM messages WHERE id = ?;")
            defer { sqlite3_finalize(delMsg) }
            bindText(delMsg, 1, pid)
            try stepDone(delMsg)
        }

        // Replace attachments if message body was loaded
        if message.isBodyLoaded {
            let delAtt = try prepare("DELETE FROM attachments WHERE message_id = ?;")
            defer { sqlite3_finalize(delAtt) }
            bindText(delAtt, 1, message.id)
            try stepDone(delAtt)

            for att in message.attachments {
                let insAtt = try prepare("""
                    INSERT INTO attachments (id, message_id, filename, mime_type, size, content_id, is_inline, data)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?);
                """)
                defer { sqlite3_finalize(insAtt) }
                bindText(insAtt, 1, att.id)
                bindText(insAtt, 2, message.id)
                bindText(insAtt, 3, att.filename)
                bindText(insAtt, 4, att.mimeType)
                sqlite3_bind_int(insAtt, 5, Int32(att.size))
                bindOptionalText(insAtt, 6, att.contentId)
                sqlite3_bind_int(insAtt, 7, att.isInline ? 1 : 0)
                if let data = att.data {
                    _ = data.withUnsafeBytes { buf in
                        sqlite3_bind_blob(insAtt, 8, buf.baseAddress, Int32(data.count), SQLITE_TRANSIENT)
                    }
                } else {
                    sqlite3_bind_null(insAtt, 8)
                }
                try stepDone(insAtt)
            }
        }

        // Update FTS5 index (preserving existing loaded text_body when header-only upsert runs)
        try upsertFTS(for: message)
        if recalculateCounts {
            try recalculateFolderCounts(folderId: message.folderId)
        }
    }

    /// Updates ONLY body, parsed header, and attachment columns + `is_body_loaded = 1`
    /// WITHOUT touching `is_read` or `is_starred`, returning the fresh row with current flags.
    public func updateMessageBody(
        id: String,
        subject: String,
        from: EmailAddress,
        to: [EmailAddress],
        cc: [EmailAddress],
        snippet: String,
        textBody: String?,
        htmlBody: String?,
        hasAttachments: Bool,
        attachments: [MailAttachment],
        readReceiptTo: String? = nil
    ) throws -> MailMessage? {
        try exec("BEGIN TRANSACTION;")
        do {
            let toJSON = (try? String(data: encoder.encode(to), encoding: .utf8)) ?? "[]"
            let ccJSON = (try? String(data: encoder.encode(cc), encoding: .utf8)) ?? "[]"

            let upd = try prepare("""
                UPDATE messages SET
                    subject = ?,
                    from_name = ?,
                    from_address = ?,
                    to_json = ?,
                    cc_json = ?,
                    snippet = CASE WHEN ? != '' THEN ? ELSE snippet END,
                    text_body = ?,
                    html_body = ?,
                    has_attachments = ?,
                    is_body_loaded = 1,
                    read_receipt_to = COALESCE(?, read_receipt_to)
                WHERE id = ?;
            """)
            defer { sqlite3_finalize(upd) }
            bindText(upd, 1, subject)
            bindOptionalText(upd, 2, from.name)
            bindText(upd, 3, from.address)
            bindText(upd, 4, toJSON)
            bindText(upd, 5, ccJSON)
            bindText(upd, 6, snippet)
            bindText(upd, 7, snippet)
            bindOptionalText(upd, 8, textBody)
            bindOptionalText(upd, 9, htmlBody)
            sqlite3_bind_int(upd, 10, hasAttachments ? 1 : 0)
            bindOptionalText(upd, 11, readReceiptTo)
            bindText(upd, 12, id)
            try stepDone(upd)

            let delAtt = try prepare("DELETE FROM attachments WHERE message_id = ?;")
            defer { sqlite3_finalize(delAtt) }
            bindText(delAtt, 1, id)
            try stepDone(delAtt)

            for att in attachments {
                let insAtt = try prepare("""
                    INSERT INTO attachments (id, message_id, filename, mime_type, size, content_id, is_inline, data)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?);
                """)
                defer { sqlite3_finalize(insAtt) }
                bindText(insAtt, 1, att.id)
                bindText(insAtt, 2, id)
                bindText(insAtt, 3, att.filename)
                bindText(insAtt, 4, att.mimeType)
                sqlite3_bind_int(insAtt, 5, Int32(att.size))
                bindOptionalText(insAtt, 6, att.contentId)
                sqlite3_bind_int(insAtt, 7, att.isInline ? 1 : 0)
                if let data = att.data {
                    _ = data.withUnsafeBytes { buf in
                        sqlite3_bind_blob(insAtt, 8, buf.baseAddress, Int32(data.count), SQLITE_TRANSIENT)
                    }
                } else {
                    sqlite3_bind_null(insAtt, 8)
                }
                try stepDone(insAtt)
            }

            let delFTS = try prepare("DELETE FROM messages_fts WHERE message_id = ?;")
            defer { sqlite3_finalize(delFTS) }
            bindText(delFTS, 1, id)
            try stepDone(delFTS)

            let insFTS = try prepare("""
                INSERT INTO messages_fts (message_id, subject, sender, recipients, body)
                VALUES (?, ?, ?, ?, ?);
            """)
            defer { sqlite3_finalize(insFTS) }
            let sender = "\(from.name ?? "") \(from.address)"
            let recipients = (to + cc).map { "\($0.name ?? "") \($0.address)" }.joined(separator: " ")
            let body = (textBody?.isEmpty == false) ? textBody! : snippet
            bindText(insFTS, 1, id)
            bindText(insFTS, 2, subject)
            bindText(insFTS, 3, sender)
            bindText(insFTS, 4, recipients)
            bindText(insFTS, 5, body)
            try stepDone(insFTS)

            try exec("COMMIT;")
        } catch {
            try? exec("ROLLBACK;")
            throw error
        }
        return try fetchMessageDetail(id: id)
    }

    public func upsertMessages(_ messages: [MailMessage]) throws {
        guard !messages.isEmpty else { return }
        try exec("BEGIN TRANSACTION;")
        do {
            var affectedFolders = Set<String>()
            for msg in messages {
                affectedFolders.insert(msg.folderId)
                try upsertMessageInternal(msg, recalculateCounts: false)
            }
            for fid in affectedFolders {
                try recalculateFolderCounts(folderId: fid)
            }
            try exec("COMMIT;")
        } catch {
            try? exec("ROLLBACK;")
            throw error
        }
    }

    /// Returns the set of UIDs in a folder whose full body has already been downloaded and cached.
    public func loadedMessageUIDs(inFolderId folderId: String) throws -> Set<UInt32> {
        let stmt = try prepare("SELECT uid FROM messages WHERE folder_id = ? AND is_body_loaded = 1;")
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, 1, folderId)
        var uids = Set<UInt32>()
        while sqlite3_step(stmt) == SQLITE_ROW {
            let v = sqlite3_column_int64(stmt, 0)
            if v > 0 { uids.insert(UInt32(v)) }
        }
        return uids
    }

    /// Returns every remote UID currently stored in a folder so sync can heal missing UID gaps & backfill history.
    public func existingMessageUIDs(inFolderId folderId: String) throws -> Set<UInt32> {
        let stmt = try prepare("SELECT uid FROM messages WHERE folder_id = ? AND uid > 0;")
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, 1, folderId)
        var uids = Set<UInt32>()
        while sqlite3_step(stmt) == SQLITE_ROW {
            let v = sqlite3_column_int64(stmt, 0)
            if v > 0 { uids.insert(UInt32(v)) }
        }
        return uids
    }

    private func upsertFTS(for message: MailMessage) throws {
        var resolvedBody = message.textBody ?? message.snippet
        if message.textBody == nil {
            let bodyStmt = try prepare("SELECT COALESCE(NULLIF(text_body, ''), snippet) FROM messages WHERE id = ?;")
            defer { sqlite3_finalize(bodyStmt) }
            bindText(bodyStmt, 1, message.id)
            if sqlite3_step(bodyStmt) == SQLITE_ROW {
                resolvedBody = colText(bodyStmt, 0)
            }
        }

        let del = try prepare("DELETE FROM messages_fts WHERE message_id = ?;")
        defer { sqlite3_finalize(del) }
        bindText(del, 1, message.id)
        try stepDone(del)

        let ins = try prepare("""
            INSERT INTO messages_fts (message_id, subject, sender, recipients, body)
            VALUES (?, ?, ?, ?, ?);
        """)
        defer { sqlite3_finalize(ins) }

        let sender = "\(message.from.name ?? "") \(message.from.address)"
        let recipients = (message.to + message.cc).map { "\($0.name ?? "") \($0.address)" }.joined(separator: " ")

        bindText(ins, 1, message.id)
        bindText(ins, 2, message.subject)
        bindText(ins, 3, sender)
        bindText(ins, 4, recipients)
        bindText(ins, 5, resolvedBody)
        try stepDone(ins)
    }

    public func fetchMessages(
        folderId: String? = nil,
        folderRole: FolderRole? = nil,
        accountId: UUID? = nil,
        unreadOnly: Bool = false,
        starredOnly: Bool = false,
        attachmentsOnly: Bool = false,
        searchQuery: String = "",
        limit: Int = 200,
        includeBodies: Bool = false
    ) throws -> [MailMessage] {
        var conditions: [String] = []
        var bindings: [String] = []

        if let folderId {
            conditions.append("m.folder_id = ?")
            bindings.append(folderId)
        } else if let folderRole {
            conditions.append("m.folder_role = ?")
            bindings.append(folderRole.rawValue)
        } else {
            // Cross-folder smart views (e.g. All Unread, Starred):
            // exclude Gmail All Mail (archive) mirror duplicates and non-actionable trash/junk/sent/drafts for unread
            conditions.append(Self.excludeArchiveMirrorDuplicateSQL)
            if unreadOnly {
                conditions.append("m.folder_role NOT IN ('trash', 'junk', 'sent', 'drafts')")
            } else if starredOnly {
                conditions.append("m.folder_role NOT IN ('trash', 'junk')")
            }
        }

        if let accountId {
            conditions.append("m.account_id = ?")
            bindings.append(accountId.uuidString)
        }
        if unreadOnly {
            conditions.append("m.is_read = 0")
        }
        if starredOnly {
            conditions.append("m.is_starred = 1")
        }
        if attachmentsOnly {
            conditions.append("m.has_attachments = 1")
        }

        let trimmedSearch = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedSearch.isEmpty {
            let tokens = trimmedSearch.split(whereSeparator: \.isWhitespace).map(String.init)
            for token in tokens {
                let lower = token.lowercased()
                if lower.hasPrefix("from:") && token.count > 5 {
                    let val = "%\(String(token.dropFirst(5)))%"
                    conditions.append("(m.from_name LIKE ? OR m.from_address LIKE ?)")
                    bindings.append(val)
                    bindings.append(val)
                } else if lower.hasPrefix("subject:") && token.count > 8 {
                    let val = "%\(String(token.dropFirst(8)))%"
                    conditions.append("m.subject LIKE ?")
                    bindings.append(val)
                } else if lower == "has:attachment" || lower == "has:attachments" {
                    conditions.append("m.has_attachments = 1")
                } else if lower == "is:unread" {
                    conditions.append("m.is_read = 0")
                } else if lower == "is:starred" {
                    conditions.append("m.is_starred = 1")
                } else {
                    let likePattern = "%\(token)%"
                    conditions.append("""
                        (m.subject LIKE ? OR m.from_name LIKE ? OR m.from_address LIKE ?
                         OR m.snippet LIKE ? OR COALESCE(m.text_body, '') LIKE ?
                         OR COALESCE(m.private_note, '') LIKE ?)
                    """)
                    for _ in 0..<6 {
                        bindings.append(likePattern)
                    }
                }
            }
        }

        let bodyColumns = includeBodies ? "m.text_body, m.html_body" : "NULL, NULL"
        let whereClause = conditions.isEmpty ? "" : "WHERE " + conditions.joined(separator: " AND ")
        let sql = """
            SELECT m.id, m.account_id, m.folder_id, m.folder_role, m.uid,
                   m.message_id_header, m.in_reply_to, m.references_header,
                   m.subject, m.from_name, m.from_address, m.to_json, m.cc_json,
                   m.date, m.snippet, \(bodyColumns),
                   m.is_read, m.is_starred, m.has_attachments, m.is_body_loaded, m.size,
                   m.color_label, m.snooze_until, m.private_note, m.read_receipt_to, m.read_receipt_sent
            FROM messages m
            \(whereClause)
            ORDER BY m.date DESC
            LIMIT \(limit);
        """

        let stmt = try prepare(sql)
        defer { sqlite3_finalize(stmt) }
        for (idx, val) in bindings.enumerated() {
            bindText(stmt, Int32(idx + 1), val)
        }

        let deduplicateSmartView = (folderId == nil && folderRole == nil)
        var messages: [MailMessage] = []
        var seenSmartKeys = Set<String>()
        while sqlite3_step(stmt) == SQLITE_ROW {
            if let msg = decodeMessageRow(stmt) {
                if deduplicateSmartView, let hdr = msg.messageIdHeader, !hdr.isEmpty {
                    let key = "\(msg.accountId.uuidString)::\(hdr)"
                    if !seenSmartKeys.insert(key).inserted {
                        continue
                    }
                }
                messages.append(msg)
            }
        }
        return messages
    }

    public func fetchMessageDetail(id: String) throws -> MailMessage? {
        let sql = """
            SELECT id, account_id, folder_id, folder_role, uid,
                   message_id_header, in_reply_to, references_header,
                   subject, from_name, from_address, to_json, cc_json,
                   date, snippet, text_body, html_body,
                   is_read, is_starred, has_attachments, is_body_loaded, size,
                   color_label, snooze_until, private_note, read_receipt_to, read_receipt_sent
            FROM messages WHERE id = ?;
        """
        let stmt = try prepare(sql)
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, 1, id)

        guard sqlite3_step(stmt) == SQLITE_ROW, var msg = decodeMessageRow(stmt) else {
            return nil
        }

        // Load attachments
        let attStmt = try prepare("""
            SELECT id, message_id, filename, mime_type, size, content_id, is_inline, data
            FROM attachments WHERE message_id = ?;
        """)
        defer { sqlite3_finalize(attStmt) }
        bindText(attStmt, 1, id)

        var attachments: [MailAttachment] = []
        while sqlite3_step(attStmt) == SQLITE_ROW {
            var blobData: Data?
            if sqlite3_column_type(attStmt, 7) != SQLITE_NULL,
               let ptr = sqlite3_column_blob(attStmt, 7) {
                let len = Int(sqlite3_column_bytes(attStmt, 7))
                blobData = Data(bytes: ptr, count: len)
            }
            attachments.append(MailAttachment(
                id: colText(attStmt, 0),
                messageId: colText(attStmt, 1),
                filename: colText(attStmt, 2),
                mimeType: colText(attStmt, 3),
                size: Int(sqlite3_column_int(attStmt, 4)),
                contentId: colOptionalText(attStmt, 5),
                isInline: sqlite3_column_int(attStmt, 6) != 0,
                data: blobData
            ))
        }
        msg.attachments = attachments
        return msg
    }

    private func messageIdentityInfo(for id: String) throws -> (accountId: String, folderId: String, messageIdHeader: String?)? {
        let stmt = try prepare("SELECT account_id, folder_id, message_id_header FROM messages WHERE id = ?;")
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, 1, id)
        guard sqlite3_step(stmt) == SQLITE_ROW else { return nil }
        return (colText(stmt, 0), colText(stmt, 1), colOptionalText(stmt, 2))
    }

    private func folderIdsMatching(accountId: String, messageIdHeader: String) throws -> [String] {
        let stmt = try prepare("SELECT DISTINCT folder_id FROM messages WHERE account_id = ? AND message_id_header = ?;")
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, 1, accountId)
        bindText(stmt, 2, messageIdHeader)
        var ids: [String] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            ids.append(colText(stmt, 0))
        }
        return ids
    }

    public func setMessageRead(id: String, isRead: Bool) throws {
        let info = try messageIdentityInfo(for: id)
        var affectedFolders = Set<String>()
        if let info { affectedFolders.insert(info.folderId) }

        let stmt = try prepare("UPDATE messages SET is_read = ? WHERE id = ?;")
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_int(stmt, 1, isRead ? 1 : 0)
        bindText(stmt, 2, id)
        try stepDone(stmt)

        // Propagate read state to duplicate copies in the same account (e.g. Gmail [Gmail]/All Mail)
        if let info, let msgId = info.messageIdHeader, !msgId.isEmpty {
            for fid in try folderIdsMatching(accountId: info.accountId, messageIdHeader: msgId) {
                affectedFolders.insert(fid)
            }
            let dupStmt = try prepare("UPDATE messages SET is_read = ? WHERE account_id = ? AND message_id_header = ?;")
            defer { sqlite3_finalize(dupStmt) }
            sqlite3_bind_int(dupStmt, 1, isRead ? 1 : 0)
            bindText(dupStmt, 2, info.accountId)
            bindText(dupStmt, 3, msgId)
            try stepDone(dupStmt)
        }

        for fid in affectedFolders {
            try recalculateFolderCounts(folderId: fid)
        }
    }

    public func batchSetMessagesRead(ids: [String], isRead: Bool) throws {
        guard !ids.isEmpty else { return }
        try exec("BEGIN TRANSACTION;")
        do {
            var affectedFolders = Set<String>()
            for id in ids {
                let info = try messageIdentityInfo(for: id)
                if let info { affectedFolders.insert(info.folderId) }

                let stmt = try prepare("UPDATE messages SET is_read = ? WHERE id = ?;")
                defer { sqlite3_finalize(stmt) }
                sqlite3_bind_int(stmt, 1, isRead ? 1 : 0)
                bindText(stmt, 2, id)
                try stepDone(stmt)

                if let info, let msgId = info.messageIdHeader, !msgId.isEmpty {
                    for fid in try folderIdsMatching(accountId: info.accountId, messageIdHeader: msgId) {
                        affectedFolders.insert(fid)
                    }
                    let dupStmt = try prepare("UPDATE messages SET is_read = ? WHERE account_id = ? AND message_id_header = ?;")
                    defer { sqlite3_finalize(dupStmt) }
                    sqlite3_bind_int(dupStmt, 1, isRead ? 1 : 0)
                    bindText(dupStmt, 2, info.accountId)
                    bindText(dupStmt, 3, msgId)
                    try stepDone(dupStmt)
                }
            }
            for fid in affectedFolders {
                try recalculateFolderCounts(folderId: fid)
            }
            try exec("COMMIT;")
        } catch {
            try? exec("ROLLBACK;")
            throw error
        }
    }

    public func batchSetMessagesStarred(ids: [String], isStarred: Bool) throws {
        guard !ids.isEmpty else { return }
        try exec("BEGIN TRANSACTION;")
        do {
            for id in ids {
                let info = try messageIdentityInfo(for: id)
                let stmt = try prepare("UPDATE messages SET is_starred = ? WHERE id = ?;")
                defer { sqlite3_finalize(stmt) }
                sqlite3_bind_int(stmt, 1, isStarred ? 1 : 0)
                bindText(stmt, 2, id)
                try stepDone(stmt)

                if let info, let msgId = info.messageIdHeader, !msgId.isEmpty {
                    let dupStmt = try prepare("UPDATE messages SET is_starred = ? WHERE account_id = ? AND message_id_header = ?;")
                    defer { sqlite3_finalize(dupStmt) }
                    sqlite3_bind_int(dupStmt, 1, isStarred ? 1 : 0)
                    bindText(dupStmt, 2, info.accountId)
                    bindText(dupStmt, 3, msgId)
                    try stepDone(dupStmt)
                }
            }
            try exec("COMMIT;")
        } catch {
            try? exec("ROLLBACK;")
            throw error
        }
    }

    public func batchDeleteMessages(ids: [String]) throws {
        guard !ids.isEmpty else { return }
        try exec("BEGIN TRANSACTION;")
        do {
            var affectedFolders = Set<String>()
            for id in ids {
                if let fid = try folderIdForMessage(id: id) {
                    affectedFolders.insert(fid)
                }
                let fts = try prepare("DELETE FROM messages_fts WHERE message_id = ?;")
                defer { sqlite3_finalize(fts) }
                bindText(fts, 1, id)
                try stepDone(fts)

                let stmt = try prepare("DELETE FROM messages WHERE id = ?;")
                defer { sqlite3_finalize(stmt) }
                bindText(stmt, 1, id)
                try stepDone(stmt)
            }
            for fid in affectedFolders {
                try recalculateFolderCounts(folderId: fid)
            }
            try exec("COMMIT;")
        } catch {
            try? exec("ROLLBACK;")
            throw error
        }
    }

    public func setMessageStarred(id: String, isStarred: Bool) throws {
        let info = try messageIdentityInfo(for: id)
        let stmt = try prepare("UPDATE messages SET is_starred = ? WHERE id = ?;")
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_int(stmt, 1, isStarred ? 1 : 0)
        bindText(stmt, 2, id)
        try stepDone(stmt)

        if let info, let msgId = info.messageIdHeader, !msgId.isEmpty {
            let dupStmt = try prepare("UPDATE messages SET is_starred = ? WHERE account_id = ? AND message_id_header = ?;")
            defer { sqlite3_finalize(dupStmt) }
            sqlite3_bind_int(dupStmt, 1, isStarred ? 1 : 0)
            bindText(dupStmt, 2, info.accountId)
            bindText(dupStmt, 3, msgId)
            try stepDone(dupStmt)
        }
    }

    public func deleteMessage(id: String) throws {
        let folderId = try folderIdForMessage(id: id)
        let fts = try prepare("DELETE FROM messages_fts WHERE message_id = ?;")
        defer { sqlite3_finalize(fts) }
        bindText(fts, 1, id)
        try stepDone(fts)

        let stmt = try prepare("DELETE FROM messages WHERE id = ?;")
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, 1, id)
        try stepDone(stmt)
        if let folderId {
            try recalculateFolderCounts(folderId: folderId)
        }
    }

    /// Moves one or more messages to another local folder (e.g., Archive or Trash) and updates folder counts.
    public func moveMessages(ids: [String], toFolder targetFolder: MailFolder) throws {
        guard !ids.isEmpty else { return }
        try exec("BEGIN TRANSACTION;")
        do {
            var affectedFolders = Set<String>([targetFolder.id])
            for id in ids {
                if let oldFolderId = try folderIdForMessage(id: id) {
                    affectedFolders.insert(oldFolderId)
                }
                // Reset uid = 0 because the source folder's UID is invalid in the destination IMAP folder
                let stmt = try prepare("UPDATE messages SET folder_id = ?, folder_role = ?, uid = 0 WHERE id = ?;")
                defer { sqlite3_finalize(stmt) }
                bindText(stmt, 1, targetFolder.id)
                bindText(stmt, 2, targetFolder.role.rawValue)
                bindText(stmt, 3, id)
                try stepDone(stmt)
            }
            for fid in affectedFolders {
                try recalculateFolderCounts(folderId: fid)
            }
            try exec("COMMIT;")
        } catch {
            try? exec("ROLLBACK;")
            throw error
        }
    }

    /// Returns the lowest synced IMAP UID currently stored in a folder (for loading older history).
    public func lowestUID(inFolderId folderId: String) throws -> UInt32? {
        let stmt = try prepare("SELECT MIN(uid) FROM messages WHERE folder_id = ? AND uid > 0;")
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, 1, folderId)
        if sqlite3_step(stmt) == SQLITE_ROW && sqlite3_column_type(stmt, 0) != SQLITE_NULL {
            let val = sqlite3_column_int64(stmt, 0)
            return val > 0 ? UInt32(val) : nil
        }
        return nil
    }

    /// Mines frequently contacted addresses from local message history for instant compose autocomplete.
    public func fetchRecentContacts(limit: Int = 120) throws -> [EmailAddress] {
        let stmt = try prepare("""
            SELECT from_name, from_address, to_json, cc_json
            FROM messages
            ORDER BY date DESC
            LIMIT 400;
        """)
        defer { sqlite3_finalize(stmt) }

        var counts: [String: (address: EmailAddress, score: Int)] = [:]
        func record(_ addr: EmailAddress, weight: Int) {
            let key = addr.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard key.contains("@"), !key.contains("noreply"), !key.contains("no-reply"), !key.contains("donotreply") else {
                return
            }
            if var existing = counts[key] {
                existing.score += weight
                if (existing.address.name?.isEmpty ?? true), let newName = addr.name, !newName.isEmpty {
                    existing.address = EmailAddress(name: newName, address: existing.address.address)
                }
                counts[key] = existing
            } else {
                counts[key] = (EmailAddress(name: addr.name, address: addr.address.trimmingCharacters(in: .whitespacesAndNewlines)), weight)
            }
        }

        while sqlite3_step(stmt) == SQLITE_ROW {
            let fromAddr = EmailAddress(name: colOptionalText(stmt, 0), address: colText(stmt, 1))
            record(fromAddr, weight: 2)

            let toJSON = colText(stmt, 2)
            if let toList = try? decoder.decode([EmailAddress].self, from: Data(toJSON.utf8)) {
                for item in toList { record(item, weight: 3) }
            }
            let ccJSON = colText(stmt, 3)
            if let ccList = try? decoder.decode([EmailAddress].self, from: Data(ccJSON.utf8)) {
                for item in ccList { record(item, weight: 1) }
            }
        }

        return counts.values
            .sorted { $0.score > $1.score }
            .prefix(limit)
            .map(\.address)
    }

    /// Finds related conversation messages in the same account using normalized subject or Message-ID threading.
    public func fetchRelatedThreadMessages(for message: MailMessage, limit: Int = 25) throws -> [MailMessage] {
        let baseSubject = Self.normalizeThreadSubject(message.subject)
        guard !baseSubject.isEmpty else { return [message] }

        let sql = """
            SELECT id, account_id, folder_id, folder_role, uid,
                   message_id_header, in_reply_to, references_header,
                   subject, from_name, from_address, to_json, cc_json,
                   date, snippet, text_body, html_body,
                   is_read, is_starred, has_attachments, is_body_loaded, size,
                   color_label, snooze_until, private_note, read_receipt_to, read_receipt_sent
            FROM messages
            WHERE account_id = ?
              AND (subject LIKE ? OR (? != '' AND (message_id_header = ? OR in_reply_to = ? OR COALESCE(references_header, '') LIKE ?)))
            ORDER BY date ASC
            LIMIT \(limit);
        """
        let stmt = try prepare(sql)
        defer { sqlite3_finalize(stmt) }
        let msgId = message.messageIdHeader ?? ""
        bindText(stmt, 1, message.accountId.uuidString)
        bindText(stmt, 2, "%\(baseSubject)%")
        bindText(stmt, 3, msgId)
        bindText(stmt, 4, msgId)
        bindText(stmt, 5, msgId)
        bindText(stmt, 6, "%\(msgId)%")

        var results: [MailMessage] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            if let m = decodeMessageRow(stmt) {
                let candidateNorm = Self.normalizeThreadSubject(m.subject)
                let linkedByHeader = !msgId.isEmpty && (
                    m.messageIdHeader == msgId
                        || m.inReplyTo == msgId
                        || (m.references?.contains(msgId) == true)
                )
                if candidateNorm.caseInsensitiveCompare(baseSubject) == .orderedSame || linkedByHeader || m.id == message.id {
                    if let hdr = m.messageIdHeader, !hdr.isEmpty {
                        if let existingIdx = results.firstIndex(where: { $0.messageIdHeader == hdr }) {
                            // Prefer the currently viewed message or non-archive folder over Gmail [Gmail]/All Mail mirror
                            if m.id == message.id || (results[existingIdx].folderRole == .archive && m.folderRole != .archive) {
                                results[existingIdx] = m
                            }
                            continue
                        }
                    }
                    results.append(m)
                }
            }
        }
        return results
    }

    /// Fetches correspondence history with the same counterpart (emails from or sent to this sender) in the same account.
    public func fetchCorrespondenceMessages(for message: MailMessage, limit: Int = 30) throws -> [MailMessage] {
        let senderEmail = message.from.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !senderEmail.isEmpty else { return [message] }

        let sql = """
            SELECT m.id, m.account_id, m.folder_id, m.folder_role, m.uid,
                   m.message_id_header, m.in_reply_to, m.references_header,
                   m.subject, m.from_name, m.from_address, m.to_json, m.cc_json,
                   m.date, m.snippet, m.text_body, m.html_body,
                   m.is_read, m.is_starred, m.has_attachments, m.is_body_loaded, m.size,
                   m.color_label, m.snooze_until, m.private_note, m.read_receipt_to, m.read_receipt_sent
            FROM messages m
            WHERE m.account_id = ?
              AND m.folder_role NOT IN ('trash', 'junk')
              AND \(Self.excludeArchiveMirrorDuplicateSQL)
              AND (LOWER(m.from_address) = ? OR LOWER(m.to_json) LIKE ? OR LOWER(m.cc_json) LIKE ?)
            ORDER BY m.date DESC
            LIMIT \(limit);
        """
        let stmt = try prepare(sql)
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, 1, message.accountId.uuidString)
        bindText(stmt, 2, senderEmail)
        bindText(stmt, 3, "%\(senderEmail)%")
        bindText(stmt, 4, "%\(senderEmail)%")

        var results: [MailMessage] = []
        var seenMessageIds = Set<String>()
        while sqlite3_step(stmt) == SQLITE_ROW {
            if let m = decodeMessageRow(stmt) {
                if let hdr = m.messageIdHeader, !hdr.isEmpty {
                    if seenMessageIds.contains(hdr) { continue }
                    seenMessageIds.insert(hdr)
                }
                results.append(m)
            }
        }
        return results
    }

    public static func normalizeThreadSubject(_ subject: String) -> String {
        var s = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefixRegex = try? NSRegularExpression(pattern: #"^(?:(?:re|fwd|fw|回复|转发)\s*[:：]\s*)+"#, options: [.caseInsensitive])
        if let regex = prefixRegex {
            let range = NSRange(location: 0, length: (s as NSString).length)
            s = regex.stringByReplacingMatches(in: s, range: range, withTemplate: "")
        }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public func unreadCounts() throws -> (inbox: Int, totalUnread: Int, starred: Int) {
        let stmt = try prepare("""
            SELECT
                SUM(CASE WHEN m.folder_role = 'inbox' AND m.is_read = 0 THEN 1 ELSE 0 END),
                COUNT(DISTINCT CASE
                    WHEN m.is_read = 0
                     AND m.folder_role NOT IN ('trash', 'junk', 'sent', 'drafts')
                     AND \(Self.excludeArchiveMirrorDuplicateSQL)
                    THEN CASE WHEN COALESCE(m.message_id_header, '') != '' THEN m.account_id || '::' || m.message_id_header ELSE m.id END
                    ELSE NULL
                END),
                COUNT(DISTINCT CASE
                    WHEN m.is_starred = 1
                     AND m.folder_role NOT IN ('trash', 'junk')
                     AND \(Self.excludeArchiveMirrorDuplicateSQL)
                    THEN CASE WHEN COALESCE(m.message_id_header, '') != '' THEN m.account_id || '::' || m.message_id_header ELSE m.id END
                    ELSE NULL
                END)
            FROM messages m;
        """)
        defer { sqlite3_finalize(stmt) }
        if sqlite3_step(stmt) == SQLITE_ROW {
            return (
                inbox: Int(sqlite3_column_int(stmt, 0)),
                totalUnread: Int(sqlite3_column_int(stmt, 1)),
                starred: Int(sqlite3_column_int(stmt, 2))
            )
        }
        return (0, 0, 0)
    }

    public func totalMessageCount() throws -> Int {
        let stmt = try prepare("SELECT COUNT(*) FROM messages;")
        defer { sqlite3_finalize(stmt) }
        if sqlite3_step(stmt) == SQLITE_ROW {
            return Int(sqlite3_column_int(stmt, 0))
        }
        return 0
    }

    // MARK: - Folder Management, Empty Trash & Bidirectional Flag Reconciliation

    public func emptyFolder(folderId: String) throws {
        try exec("BEGIN TRANSACTION;")
        do {
            let fts = try prepare("DELETE FROM messages_fts WHERE message_id IN (SELECT id FROM messages WHERE folder_id = ?);")
            defer { sqlite3_finalize(fts) }
            bindText(fts, 1, folderId)
            try stepDone(fts)

            let del = try prepare("DELETE FROM messages WHERE folder_id = ?;")
            defer { sqlite3_finalize(del) }
            bindText(del, 1, folderId)
            try stepDone(del)

            try recalculateFolderCounts(folderId: folderId)
            try exec("COMMIT;")
        } catch {
            try? exec("ROLLBACK;")
            throw error
        }
    }

    public func deleteFolder(id folderId: String) throws {
        try exec("BEGIN TRANSACTION;")
        do {
            let fts = try prepare("DELETE FROM messages_fts WHERE message_id IN (SELECT id FROM messages WHERE folder_id = ?);")
            defer { sqlite3_finalize(fts) }
            bindText(fts, 1, folderId)
            try stepDone(fts)

            let delFolder = try prepare("DELETE FROM folders WHERE id = ?;")
            defer { sqlite3_finalize(delFolder) }
            bindText(delFolder, 1, folderId)
            try stepDone(delFolder)
            try exec("COMMIT;")
        } catch {
            try? exec("ROLLBACK;")
            throw error
        }
    }

    /// Renames a custom folder while preserving all local messages, attachments, labels, snoozes, and private notes.
    public func renameFolder(oldFolder: MailFolder, newDisplayName: String, newImapName: String) throws -> MailFolder {
        var renamed = MailFolder(
            accountId: oldFolder.accountId,
            imapName: newImapName,
            displayName: newDisplayName,
            delimiter: oldFolder.delimiter,
            role: oldFolder.role,
            unreadCount: oldFolder.unreadCount,
            totalCount: oldFolder.totalCount,
            uidValidity: oldFolder.uidValidity,
            highestUID: oldFolder.highestUID
        )
        if renamed.id == oldFolder.id {
            let upd = try prepare("UPDATE folders SET display_name = ? WHERE id = ?;")
            defer { sqlite3_finalize(upd) }
            bindText(upd, 1, newDisplayName)
            bindText(upd, 2, oldFolder.id)
            try stepDone(upd)
            return renamed
        }

        try exec("BEGIN TRANSACTION;")
        do {
            let ins = try prepare("""
                INSERT INTO folders (id, account_id, imap_name, display_name, delimiter, role, unread_count, total_count, uid_validity, highest_uid)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(id) DO UPDATE SET
                    display_name = excluded.display_name,
                    imap_name = excluded.imap_name;
            """)
            defer { sqlite3_finalize(ins) }
            bindText(ins, 1, renamed.id)
            bindText(ins, 2, renamed.accountId.uuidString)
            bindText(ins, 3, renamed.imapName)
            bindText(ins, 4, renamed.displayName)
            bindText(ins, 5, renamed.delimiter)
            bindText(ins, 6, renamed.role.rawValue)
            sqlite3_bind_int(ins, 7, Int32(renamed.unreadCount))
            sqlite3_bind_int(ins, 8, Int32(renamed.totalCount))
            sqlite3_bind_int64(ins, 9, Int64(renamed.uidValidity))
            sqlite3_bind_int64(ins, 10, Int64(renamed.highestUID))
            try stepDone(ins)

            // Re-point all messages to the new folder_id before removing old folder row (avoids FK cascade!)
            let moveMsgs = try prepare("UPDATE messages SET folder_id = ? WHERE folder_id = ?;")
            defer { sqlite3_finalize(moveMsgs) }
            bindText(moveMsgs, 1, renamed.id)
            bindText(moveMsgs, 2, oldFolder.id)
            try stepDone(moveMsgs)

            let delOld = try prepare("DELETE FROM folders WHERE id = ?;")
            defer { sqlite3_finalize(delOld) }
            bindText(delOld, 1, oldFolder.id)
            try stepDone(delOld)

            try recalculateFolderCounts(folderId: renamed.id)
            try exec("COMMIT;")
        } catch {
            try? exec("ROLLBACK;")
            throw error
        }
        renamed.unreadCount = oldFolder.unreadCount
        renamed.totalCount = oldFolder.totalCount
        return renamed
    }

    public func resetFolderForUIDValidityChange(folderId: String, newUIDValidity: UInt32) throws {
        try exec("BEGIN TRANSACTION;")
        do {
            let fts = try prepare("DELETE FROM messages_fts WHERE message_id IN (SELECT id FROM messages WHERE folder_id = ?);")
            defer { sqlite3_finalize(fts) }
            bindText(fts, 1, folderId)
            try stepDone(fts)

            let del = try prepare("DELETE FROM messages WHERE folder_id = ?;")
            defer { sqlite3_finalize(del) }
            bindText(del, 1, folderId)
            try stepDone(del)

            let upd = try prepare("UPDATE folders SET uid_validity = ?, highest_uid = 0, unread_count = 0, total_count = 0 WHERE id = ?;")
            defer { sqlite3_finalize(upd) }
            sqlite3_bind_int64(upd, 1, Int64(newUIDValidity))
            bindText(upd, 2, folderId)
            try stepDone(upd)
            try exec("COMMIT;")
        } catch {
            try? exec("ROLLBACK;")
            throw error
        }
    }

    /// Returns the min/max UIDs among the most recent `limit` synced messages in a folder for lightweight flag reconciliation.
    public func fetchRecentUIDBounds(inFolderId folderId: String, limit: Int = 60) throws -> (minUID: UInt32, maxUID: UInt32)? {
        let stmt = try prepare("""
            SELECT MIN(uid), MAX(uid) FROM (
                SELECT uid FROM messages
                WHERE folder_id = ? AND uid > 0
                ORDER BY uid DESC
                LIMIT \(max(1, limit))
            );
        """)
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, 1, folderId)
        if sqlite3_step(stmt) == SQLITE_ROW,
           sqlite3_column_type(stmt, 0) != SQLITE_NULL,
           sqlite3_column_type(stmt, 1) != SQLITE_NULL {
            let minU = UInt32(max(0, sqlite3_column_int64(stmt, 0)))
            let maxU = UInt32(max(0, sqlite3_column_int64(stmt, 1)))
            if minU > 0 && maxU >= minU {
                return (minU, maxU)
            }
        }
        return nil
    }

    /// Reconciles remote IMAP `\Seen`, `\Flagged`, and server-side deletions back into local SQLite.
    /// Returns the number of local messages updated or removed.
    @discardableResult
    public func reconcileRemoteFolderFlags(
        folderId: String,
        remoteFlags: [UInt32: (isRead: Bool, isStarred: Bool)],
        minUID: UInt32,
        maxUID: UInt32,
        remoteExists: Int = 1
    ) throws -> Int {
        // Safety guard: never wipe local messages if the server still reports messages exist
        // in the mailbox (remoteExists > 0) yet UID FETCH returned an empty flag map.
        if remoteFlags.isEmpty && remoteExists > 0 {
            return 0
        }

        let stmt = try prepare("""
            SELECT id, uid, is_read, is_starred, account_id, message_id_header
            FROM messages
            WHERE folder_id = ? AND uid >= ? AND uid <= ?;
        """)
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, 1, folderId)
        sqlite3_bind_int64(stmt, 2, Int64(minUID))
        sqlite3_bind_int64(stmt, 3, Int64(maxUID))

        struct LocalRow {
            let id: String
            let uid: UInt32
            let isRead: Bool
            let isStarred: Bool
            let accountId: String
            let messageIdHeader: String?
        }
        var locals: [LocalRow] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            locals.append(LocalRow(
                id: colText(stmt, 0),
                uid: UInt32(max(0, sqlite3_column_int64(stmt, 1))),
                isRead: sqlite3_column_int(stmt, 2) != 0,
                isStarred: sqlite3_column_int(stmt, 3) != 0,
                accountId: colText(stmt, 4),
                messageIdHeader: colOptionalText(stmt, 5)
            ))
        }
        guard !locals.isEmpty else { return 0 }

        var changes = 0
        var affectedFolders = Set<String>()
        try exec("BEGIN TRANSACTION;")
        do {
            for row in locals {
                if let remote = remoteFlags[row.uid] {
                    if remote.isRead != row.isRead || remote.isStarred != row.isStarred {
                        let upd = try prepare("UPDATE messages SET is_read = ?, is_starred = ? WHERE id = ?;")
                        defer { sqlite3_finalize(upd) }
                        sqlite3_bind_int(upd, 1, remote.isRead ? 1 : 0)
                        sqlite3_bind_int(upd, 2, remote.isStarred ? 1 : 0)
                        bindText(upd, 3, row.id)
                        try stepDone(upd)
                        affectedFolders.insert(folderId)

                        // Propagate remote read/star changes to Gmail [Gmail]/All Mail mirrors too
                        if let msgId = row.messageIdHeader, !msgId.isEmpty {
                            for fid in try folderIdsMatching(accountId: row.accountId, messageIdHeader: msgId) {
                                affectedFolders.insert(fid)
                            }
                            let dup = try prepare("UPDATE messages SET is_read = ?, is_starred = ? WHERE account_id = ? AND message_id_header = ?;")
                            defer { sqlite3_finalize(dup) }
                            sqlite3_bind_int(dup, 1, remote.isRead ? 1 : 0)
                            sqlite3_bind_int(dup, 2, remote.isStarred ? 1 : 0)
                            bindText(dup, 3, row.accountId)
                            bindText(dup, 4, msgId)
                            try stepDone(dup)
                        }
                        changes += 1
                    }
                } else {
                    // UID no longer exists in this mailbox on the server (deleted or moved on another device)
                    let fts = try prepare("DELETE FROM messages_fts WHERE message_id = ?;")
                    defer { sqlite3_finalize(fts) }
                    bindText(fts, 1, row.id)
                    try stepDone(fts)

                    let del = try prepare("DELETE FROM messages WHERE id = ?;")
                    defer { sqlite3_finalize(del) }
                    bindText(del, 1, row.id)
                    try stepDone(del)
                    affectedFolders.insert(folderId)
                    changes += 1
                }
            }
            for fid in affectedFolders {
                try recalculateFolderCounts(folderId: fid)
            }
            try exec("COMMIT;")
        } catch {
            try? exec("ROLLBACK;")
            throw error
        }
        return changes
    }

    // MARK: - Mail Auto-Rules CRUD

    public func fetchRules() throws -> [MailRule] {
        let stmt = try prepare("""
            SELECT id, name, is_enabled, account_id, match_field, COALESCE(match_mode, 'any'), match_keyword, action, target_folder_id, created_at
            FROM mail_rules
            ORDER BY created_at DESC;
        """)
        defer { sqlite3_finalize(stmt) }
        var rules: [MailRule] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let id = UUID(uuidString: colText(stmt, 0)) else { continue }
            rules.append(MailRule(
                id: id,
                name: colText(stmt, 1),
                isEnabled: sqlite3_column_int(stmt, 2) != 0,
                accountId: colOptionalText(stmt, 3).flatMap(UUID.init(uuidString:)),
                matchField: MailRuleField(rawValue: colText(stmt, 4)) ?? .any,
                matchMode: MailRuleMatchMode(rawValue: colText(stmt, 5)) ?? .any,
                matchKeyword: colText(stmt, 6),
                action: MailRuleAction(rawValue: colText(stmt, 7)) ?? .markRead,
                targetFolderId: colOptionalText(stmt, 8),
                createdAt: Date(timeIntervalSince1970: sqlite3_column_double(stmt, 9))
            ))
        }
        return rules
    }

    public func upsertRule(_ rule: MailRule) throws {
        let sql = """
        INSERT INTO mail_rules (
            id, name, is_enabled, account_id, match_field, match_mode, match_keyword, action, target_folder_id, created_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            name = excluded.name,
            is_enabled = excluded.is_enabled,
            account_id = excluded.account_id,
            match_field = excluded.match_field,
            match_mode = excluded.match_mode,
            match_keyword = excluded.match_keyword,
            action = excluded.action,
            target_folder_id = excluded.target_folder_id;
        """
        let stmt = try prepare(sql)
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, 1, rule.id.uuidString)
        bindText(stmt, 2, rule.name)
        sqlite3_bind_int(stmt, 3, rule.isEnabled ? 1 : 0)
        bindOptionalText(stmt, 4, rule.accountId?.uuidString)
        bindText(stmt, 5, rule.matchField.rawValue)
        bindText(stmt, 6, rule.matchMode.rawValue)
        bindText(stmt, 7, rule.matchKeyword)
        bindText(stmt, 8, rule.action.rawValue)
        bindOptionalText(stmt, 9, rule.targetFolderId)
        sqlite3_bind_double(stmt, 10, rule.createdAt.timeIntervalSince1970)
        try stepDone(stmt)
    }

    /// Read-only dry-run preview for a draft or saved rule against local INBOX messages (#01).
    /// Never modifies any message state or remote server flags.
    public func previewRule(_ rule: MailRule, sampleLimit: Int = 5) throws -> MailRulePreviewResult {
        let keywords = rule.parsedKeywords
        guard !keywords.isEmpty else {
            return MailRulePreviewResult(
                matchCount: 0,
                matchedAccountIds: [],
                sampleMessages: [],
                keywords: [],
                matchMode: rule.matchMode
            )
        }
        let inboxMessages = try fetchMessages(
            folderRole: .inbox,
            accountId: rule.accountId,
            limit: 600
        )
        var matched: [MailMessage] = []
        var accountSet = Set<UUID>()
        for msg in inboxMessages where rule.matches(msg, ignoreEnabled: true) {
            matched.append(msg)
            accountSet.insert(msg.accountId)
        }
        return MailRulePreviewResult(
            matchCount: matched.count,
            matchedAccountIds: Array(accountSet),
            sampleMessages: Array(matched.prefix(sampleLimit)),
            keywords: keywords,
            matchMode: rule.matchMode
        )
    }

    public func deleteRule(id: UUID) throws {
        let stmt = try prepare("DELETE FROM mail_rules WHERE id = ?;")
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, 1, id.uuidString)
        try stepDone(stmt)
    }

    // MARK: - Contacts CRUD

    public func fetchContacts() throws -> [MailContact] {
        let stmt = try prepare("""
            SELECT id, name, email, group_name, note, is_vip, created_at
            FROM contacts
            ORDER BY is_vip DESC, group_name ASC, name ASC, email ASC;
        """)
        defer { sqlite3_finalize(stmt) }
        var out: [MailContact] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let id = UUID(uuidString: colText(stmt, 0)) else { continue }
            out.append(MailContact(
                id: id,
                name: colText(stmt, 1),
                email: colText(stmt, 2),
                groupName: colText(stmt, 3),
                note: colText(stmt, 4),
                isVIP: sqlite3_column_int(stmt, 5) != 0,
                createdAt: Date(timeIntervalSince1970: sqlite3_column_double(stmt, 6))
            ))
        }
        return out
    }

    public func upsertContact(_ contact: MailContact) throws {
        let sql = """
        INSERT INTO contacts (id, name, email, group_name, note, is_vip, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(email) DO UPDATE SET
            name = excluded.name,
            group_name = excluded.group_name,
            note = excluded.note,
            is_vip = excluded.is_vip;
        """
        let stmt = try prepare(sql)
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, 1, contact.id.uuidString)
        bindText(stmt, 2, contact.name)
        bindText(stmt, 3, contact.email.lowercased())
        bindText(stmt, 4, contact.groupName)
        bindText(stmt, 5, contact.note)
        sqlite3_bind_int(stmt, 6, contact.isVIP ? 1 : 0)
        sqlite3_bind_double(stmt, 7, contact.createdAt.timeIntervalSince1970)
        try stepDone(stmt)
    }

    public func deleteContact(id: UUID) throws {
        let stmt = try prepare("DELETE FROM contacts WHERE id = ?;")
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, 1, id.uuidString)
        try stepDone(stmt)
    }

    // MARK: - Persistent Scheduled Send Queue

    public func fetchScheduledSends() throws -> [ScheduledSendJob] {
        let stmt = try prepare("""
            SELECT id, account_id, scheduled_at, subject, recipient_summary, payload_json, existing_draft_id, created_at
            FROM scheduled_sends
            ORDER BY scheduled_at ASC;
        """)
        defer { sqlite3_finalize(stmt) }
        var jobs: [ScheduledSendJob] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let id = UUID(uuidString: colText(stmt, 0)),
                  let accId = UUID(uuidString: colText(stmt, 1)),
                  let draft = try? decoder.decode(OutgoingMessage.self, from: Data(colText(stmt, 5).utf8)) else {
                continue
            }
            jobs.append(ScheduledSendJob(
                id: id,
                accountId: accId,
                scheduledAt: Date(timeIntervalSince1970: sqlite3_column_double(stmt, 2)),
                subject: colText(stmt, 3),
                recipientSummary: colText(stmt, 4),
                draft: draft,
                existingDraftId: colOptionalText(stmt, 6),
                createdAt: Date(timeIntervalSince1970: sqlite3_column_double(stmt, 7))
            ))
        }
        return jobs
    }

    public func upsertScheduledSend(_ job: ScheduledSendJob) throws {
        let payloadData = try encoder.encode(job.draft)
        let payloadJSON = String(data: payloadData, encoding: .utf8) ?? "{}"
        let sql = """
        INSERT INTO scheduled_sends (
            id, account_id, scheduled_at, subject, recipient_summary, payload_json, existing_draft_id, created_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            scheduled_at = excluded.scheduled_at,
            subject = excluded.subject,
            recipient_summary = excluded.recipient_summary,
            payload_json = excluded.payload_json,
            existing_draft_id = excluded.existing_draft_id;
        """
        let stmt = try prepare(sql)
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, 1, job.id.uuidString)
        bindText(stmt, 2, job.accountId.uuidString)
        sqlite3_bind_double(stmt, 3, job.scheduledAt.timeIntervalSince1970)
        bindText(stmt, 4, job.subject)
        bindText(stmt, 5, job.recipientSummary)
        bindText(stmt, 6, payloadJSON)
        bindOptionalText(stmt, 7, job.existingDraftId)
        sqlite3_bind_double(stmt, 8, job.createdAt.timeIntervalSince1970)
        try stepDone(stmt)
    }

    public func deleteScheduledSend(id: UUID) throws {
        let stmt = try prepare("DELETE FROM scheduled_sends WHERE id = ?;")
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, 1, id.uuidString)
        try stepDone(stmt)
    }

    // MARK: - Color Labels & Snooze Reminders (待办提醒)

    public func setMessageLabel(id: String, label: MailLabelColor?) throws {
        let info = try messageIdentityInfo(for: id)
        let stmt = try prepare("UPDATE messages SET color_label = ? WHERE id = ?;")
        defer { sqlite3_finalize(stmt) }
        bindOptionalText(stmt, 1, label?.rawValue)
        bindText(stmt, 2, id)
        try stepDone(stmt)

        if let info, let msgId = info.messageIdHeader, !msgId.isEmpty {
            let dup = try prepare("UPDATE messages SET color_label = ? WHERE account_id = ? AND message_id_header = ?;")
            defer { sqlite3_finalize(dup) }
            bindOptionalText(dup, 1, label?.rawValue)
            bindText(dup, 2, info.accountId)
            bindText(dup, 3, msgId)
            try stepDone(dup)
        }
    }

    public func setMessageSnooze(id: String, until date: Date?) throws {
        let info = try messageIdentityInfo(for: id)
        let stmt = try prepare("UPDATE messages SET snooze_until = ? WHERE id = ?;")
        defer { sqlite3_finalize(stmt) }
        if let date {
            sqlite3_bind_double(stmt, 1, date.timeIntervalSince1970)
        } else {
            sqlite3_bind_null(stmt, 1)
        }
        bindText(stmt, 2, id)
        try stepDone(stmt)

        if let info, let msgId = info.messageIdHeader, !msgId.isEmpty {
            let dup = try prepare("UPDATE messages SET snooze_until = ? WHERE account_id = ? AND message_id_header = ?;")
            defer { sqlite3_finalize(dup) }
            if let date {
                sqlite3_bind_double(dup, 1, date.timeIntervalSince1970)
            } else {
                sqlite3_bind_null(dup, 1)
            }
            bindText(dup, 2, info.accountId)
            bindText(dup, 3, msgId)
            try stepDone(dup)
        }
    }

    public func batchSetMessagesLabel(ids: [String], label: MailLabelColor?) throws {
        guard !ids.isEmpty else { return }
        try exec("BEGIN TRANSACTION;")
        do {
            for id in ids {
                try setMessageLabel(id: id, label: label)
            }
            try exec("COMMIT;")
        } catch {
            try? exec("ROLLBACK;")
            throw error
        }
    }

    public func setMessageNote(id: String, note: String?) throws {
        let cleaned = note?.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalNote = (cleaned?.isEmpty == false) ? cleaned : nil
        let info = try messageIdentityInfo(for: id)
        let stmt = try prepare("UPDATE messages SET private_note = ? WHERE id = ?;")
        defer { sqlite3_finalize(stmt) }
        bindOptionalText(stmt, 1, finalNote)
        bindText(stmt, 2, id)
        try stepDone(stmt)

        if let info, let msgId = info.messageIdHeader, !msgId.isEmpty {
            let dup = try prepare("UPDATE messages SET private_note = ? WHERE account_id = ? AND message_id_header = ?;")
            defer { sqlite3_finalize(dup) }
            bindOptionalText(dup, 1, finalNote)
            bindText(dup, 2, info.accountId)
            bindText(dup, 3, msgId)
            try stepDone(dup)
        }
    }

    /// Returns all messages that have an active snooze reminder, color label, or private note (for the 待办提醒 smart view).
    public func fetchTodoAndLabeledMessages(accountId: UUID? = nil, limit: Int = 200) throws -> [MailMessage] {
        var conditions: [String] = [
            "(m.snooze_until IS NOT NULL OR m.color_label IS NOT NULL OR (m.private_note IS NOT NULL AND m.private_note != ''))",
            "m.folder_role NOT IN ('trash', 'junk')",
            Self.excludeArchiveMirrorDuplicateSQL
        ]
        var bindings: [String] = []
        if let accountId {
            conditions.append("m.account_id = ?")
            bindings.append(accountId.uuidString)
        }
        let sql = """
            SELECT m.id, m.account_id, m.folder_id, m.folder_role, m.uid,
                   m.message_id_header, m.in_reply_to, m.references_header,
                   m.subject, m.from_name, m.from_address, m.to_json, m.cc_json,
                   m.date, m.snippet, NULL, NULL,
                   m.is_read, m.is_starred, m.has_attachments, m.is_body_loaded, m.size,
                   m.color_label, m.snooze_until, m.private_note, m.read_receipt_to, m.read_receipt_sent
            FROM messages m
            WHERE \(conditions.joined(separator: " AND "))
            ORDER BY CASE WHEN m.snooze_until IS NOT NULL THEN 0 ELSE 1 END,
                     COALESCE(m.snooze_until, 0) ASC,
                     m.date DESC
            LIMIT \(limit);
        """
        let stmt = try prepare(sql)
        defer { sqlite3_finalize(stmt) }
        for (idx, val) in bindings.enumerated() {
            bindText(stmt, Int32(idx + 1), val)
        }
        var out: [MailMessage] = []
        var seenKeys = Set<String>()
        while sqlite3_step(stmt) == SQLITE_ROW {
            if let msg = decodeMessageRow(stmt) {
                if let hdr = msg.messageIdHeader, !hdr.isEmpty {
                    let key = "\(msg.accountId.uuidString)::\(hdr)"
                    if !seenKeys.insert(key).inserted { continue }
                }
                out.append(msg)
            }
        }
        return out
    }

    public func fetchDueSnoozedMessages(before now: Date = Date()) throws -> [MailMessage] {
        let sql = """
            SELECT m.id, m.account_id, m.folder_id, m.folder_role, m.uid,
                   m.message_id_header, m.in_reply_to, m.references_header,
                   m.subject, m.from_name, m.from_address, m.to_json, m.cc_json,
                   m.date, m.snippet, NULL, NULL,
                   m.is_read, m.is_starred, m.has_attachments, m.is_body_loaded, m.size,
                   m.color_label, m.snooze_until, m.private_note, m.read_receipt_to, m.read_receipt_sent
            FROM messages m
            WHERE m.snooze_until IS NOT NULL
              AND m.snooze_until <= ?
              AND \(Self.excludeArchiveMirrorDuplicateSQL);
        """
        let stmt = try prepare(sql)
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_double(stmt, 1, now.timeIntervalSince1970)
        var out: [MailMessage] = []
        var seenKeys = Set<String>()
        while sqlite3_step(stmt) == SQLITE_ROW {
            if let msg = decodeMessageRow(stmt) {
                if let hdr = msg.messageIdHeader, !hdr.isEmpty {
                    let key = "\(msg.accountId.uuidString)::\(hdr)"
                    if !seenKeys.insert(key).inserted { continue }
                }
                out.append(msg)
            }
        }
        return out
    }

    public func todoAndLabeledCount() throws -> Int {
        let stmt = try prepare("""
            SELECT COUNT(DISTINCT CASE WHEN COALESCE(m.message_id_header, '') != '' THEN m.account_id || '::' || m.message_id_header ELSE m.id END)
            FROM messages m
            WHERE (m.snooze_until IS NOT NULL OR m.color_label IS NOT NULL OR (m.private_note IS NOT NULL AND m.private_note != ''))
              AND m.folder_role NOT IN ('trash', 'junk')
              AND \(Self.excludeArchiveMirrorDuplicateSQL);
        """)
        defer { sqlite3_finalize(stmt) }
        if sqlite3_step(stmt) == SQLITE_ROW {
            return Int(sqlite3_column_int(stmt, 0))
        }
        return 0
    }

    // MARK: - Saved Smart Searches & Sender Correspondence Stats

    public func fetchSavedSearches() throws -> [SavedSearchView] {
        let stmt = try prepare("SELECT id, name, query, icon, created_at FROM saved_searches ORDER BY created_at DESC;")
        defer { sqlite3_finalize(stmt) }
        var out: [SavedSearchView] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let id = UUID(uuidString: colText(stmt, 0)) else { continue }
            out.append(SavedSearchView(
                id: id,
                name: colText(stmt, 1),
                query: colText(stmt, 2),
                icon: colText(stmt, 3),
                createdAt: Date(timeIntervalSince1970: sqlite3_column_double(stmt, 4))
            ))
        }
        return out
    }

    public func upsertSavedSearch(_ view: SavedSearchView) throws {
        let stmt = try prepare("""
            INSERT INTO saved_searches (id, name, query, icon, created_at)
            VALUES (?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
                name = excluded.name,
                query = excluded.query,
                icon = excluded.icon;
        """)
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, 1, view.id.uuidString)
        bindText(stmt, 2, view.name)
        bindText(stmt, 3, view.query)
        bindText(stmt, 4, view.icon)
        sqlite3_bind_double(stmt, 5, view.createdAt.timeIntervalSince1970)
        try stepDone(stmt)
    }

    public func deleteSavedSearch(id: UUID) throws {
        let stmt = try prepare("DELETE FROM saved_searches WHERE id = ?;")
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, 1, id.uuidString)
        try stepDone(stmt)
    }

    public func countMessages(forSenderEmail email: String) throws -> Int {
        let cleaned = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !cleaned.isEmpty else { return 0 }
        let stmt = try prepare("""
            SELECT COUNT(*) FROM messages m
            WHERE LOWER(m.from_address) = ?
              AND m.folder_role NOT IN ('trash', 'junk')
              AND \(Self.excludeArchiveMirrorDuplicateSQL);
        """)
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, 1, cleaned)
        if sqlite3_step(stmt) == SQLITE_ROW {
            return Int(sqlite3_column_int(stmt, 0))
        }
        return 0
    }

    // MARK: - Read Receipt State & Multi-Signature Profiles

    public func markReadReceiptHandled(id: String) throws {
        let info = try messageIdentityInfo(for: id)
        let stmt = try prepare("UPDATE messages SET read_receipt_sent = 1 WHERE id = ?;")
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, 1, id)
        try stepDone(stmt)

        if let info, let msgId = info.messageIdHeader, !msgId.isEmpty {
            let dup = try prepare("UPDATE messages SET read_receipt_sent = 1 WHERE account_id = ? AND message_id_header = ?;")
            defer { sqlite3_finalize(dup) }
            bindText(dup, 1, info.accountId)
            bindText(dup, 2, msgId)
            try stepDone(dup)
        }
    }

    public func fetchSignatures(accountId: UUID? = nil) throws -> [MailSignature] {
        let sql: String
        if accountId != nil {
            sql = "SELECT id, account_id, name, content, is_default, updated_at FROM signatures WHERE account_id = ? ORDER BY is_default DESC, updated_at DESC;"
        } else {
            sql = "SELECT id, account_id, name, content, is_default, updated_at FROM signatures ORDER BY is_default DESC, updated_at DESC;"
        }
        let stmt = try prepare(sql)
        defer { sqlite3_finalize(stmt) }
        if let accountId {
            bindText(stmt, 1, accountId.uuidString)
        }
        var out: [MailSignature] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let id = UUID(uuidString: colText(stmt, 0)),
                  let accId = UUID(uuidString: colText(stmt, 1)) else { continue }
            out.append(MailSignature(
                id: id,
                accountId: accId,
                name: colText(stmt, 2),
                content: colText(stmt, 3),
                isDefault: sqlite3_column_int(stmt, 4) != 0,
                updatedAt: Date(timeIntervalSince1970: sqlite3_column_double(stmt, 5))
            ))
        }
        return out
    }

    public func upsertSignature(_ sig: MailSignature) throws {
        try exec("BEGIN TRANSACTION;")
        do {
            if sig.isDefault {
                let clearDef = try prepare("UPDATE signatures SET is_default = 0 WHERE account_id = ?;")
                defer { sqlite3_finalize(clearDef) }
                bindText(clearDef, 1, sig.accountId.uuidString)
                try stepDone(clearDef)
            }
            let stmt = try prepare("""
                INSERT INTO signatures (id, account_id, name, content, is_default, updated_at)
                VALUES (?, ?, ?, ?, ?, ?)
                ON CONFLICT(id) DO UPDATE SET
                    name = excluded.name,
                    content = excluded.content,
                    is_default = excluded.is_default,
                    updated_at = excluded.updated_at;
            """)
            defer { sqlite3_finalize(stmt) }
            bindText(stmt, 1, sig.id.uuidString)
            bindText(stmt, 2, sig.accountId.uuidString)
            bindText(stmt, 3, sig.name)
            bindText(stmt, 4, sig.content)
            sqlite3_bind_int(stmt, 5, sig.isDefault ? 1 : 0)
            sqlite3_bind_double(stmt, 6, sig.updatedAt.timeIntervalSince1970)
            try stepDone(stmt)
            try exec("COMMIT;")
        } catch {
            try? exec("ROLLBACK;")
            throw error
        }
    }

    public func deleteSignature(id: UUID) throws {
        let stmt = try prepare("DELETE FROM signatures WHERE id = ?;")
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, 1, id.uuidString)
        try stepDone(stmt)
    }

    // MARK: - Attachment Center Queries

    public func totalAttachmentCount() throws -> Int {
        let stmt = try prepare("""
            SELECT COUNT(*) FROM attachments a
            JOIN messages m ON m.id = a.message_id
            WHERE a.is_inline = 0
              AND a.data IS NOT NULL
              AND m.folder_role NOT IN ('trash', 'junk')
              AND \(Self.excludeArchiveMirrorDuplicateSQL);
        """)
        defer { sqlite3_finalize(stmt) }
        if sqlite3_step(stmt) == SQLITE_ROW {
            return Int(sqlite3_column_int(stmt, 0))
        }
        return 0
    }

    public func fetchAllAttachments(
        searchQuery: String = "",
        category: AttachmentCategory = .all,
        accountId: UUID? = nil,
        limit: Int = 300
    ) throws -> [AttachmentCatalogItem] {
        var conditions: [String] = [
            "a.is_inline = 0",
            "a.data IS NOT NULL",
            "m.folder_role NOT IN ('trash', 'junk')",
            Self.excludeArchiveMirrorDuplicateSQL
        ]
        var bindings: [String] = []
        if let accountId {
            conditions.append("m.account_id = ?")
            bindings.append(accountId.uuidString)
        }
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            let pattern = "%\(trimmed)%"
            conditions.append("(a.filename LIKE ? OR m.subject LIKE ? OR m.from_name LIKE ? OR m.from_address LIKE ?)")
            for _ in 0..<4 { bindings.append(pattern) }
        }

        let sql = """
            SELECT a.id, a.message_id, m.account_id, a.filename, a.mime_type, a.size,
                   m.subject, COALESCE(m.from_name, ''), m.from_address, m.date, a.data
            FROM attachments a
            JOIN messages m ON m.id = a.message_id
            WHERE \(conditions.joined(separator: " AND "))
            ORDER BY m.date DESC
            LIMIT \(limit);
        """
        let stmt = try prepare(sql)
        defer { sqlite3_finalize(stmt) }
        for (idx, val) in bindings.enumerated() {
            bindText(stmt, Int32(idx + 1), val)
        }

        var items: [AttachmentCatalogItem] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let accId = UUID(uuidString: colText(stmt, 2)) else { continue }
            var fingerprint = ""
            if let ptr = sqlite3_column_blob(stmt, 10) {
                let len = Int(sqlite3_column_bytes(stmt, 10))
                if len > 0 {
                    let digest = SHA256.hash(data: Data(bytesNoCopy: UnsafeMutableRawPointer(mutating: ptr), count: len, deallocator: .none))
                    fingerprint = digest.map { String(format: "%02x", $0) }.joined()
                }
            }
            let item = AttachmentCatalogItem(
                id: colText(stmt, 0),
                messageId: colText(stmt, 1),
                accountId: accId,
                filename: colText(stmt, 3),
                mimeType: colText(stmt, 4),
                size: Int(sqlite3_column_int(stmt, 5)),
                messageSubject: colText(stmt, 6),
                senderName: colText(stmt, 7),
                senderAddress: colText(stmt, 8),
                messageDate: Date(timeIntervalSince1970: sqlite3_column_double(stmt, 9)),
                contentFingerprint: fingerprint
            )
            if category == .all || item.category == category {
                items.append(item)
            }
        }
        return items
    }

    public func fetchAttachmentData(id: String) throws -> MailAttachment? {
        let stmt = try prepare("""
            SELECT id, message_id, filename, mime_type, size, content_id, is_inline, data
            FROM attachments WHERE id = ?;
        """)
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, 1, id)
        guard sqlite3_step(stmt) == SQLITE_ROW else { return nil }
        var blobData: Data?
        if sqlite3_column_type(stmt, 7) != SQLITE_NULL,
           let ptr = sqlite3_column_blob(stmt, 7) {
            let len = Int(sqlite3_column_bytes(stmt, 7))
            blobData = Data(bytes: ptr, count: len)
        }
        return MailAttachment(
            id: colText(stmt, 0),
            messageId: colText(stmt, 1),
            filename: colText(stmt, 2),
            mimeType: colText(stmt, 3),
            size: Int(sqlite3_column_int(stmt, 4)),
            contentId: colOptionalText(stmt, 5),
            isInline: sqlite3_column_int(stmt, 6) != 0,
            data: blobData
        )
    }

    /// Creates a clean, atomic, single-file copy of the live database using SQLite `VACUUM INTO`.
    public func exportCleanSnapshot(to destinationURL: URL) throws {
        try FileManager.default.createDirectory(at: destinationURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: destinationURL)
        let escaped = destinationURL.path.replacingOccurrences(of: "'", with: "''")
        try exec("VACUUM INTO '\(escaped)';")
    }

    /// Flushes WAL journal into main SQLite file.
    public func checkpointWAL() throws {
        try exec("PRAGMA wal_checkpoint(TRUNCATE);")
    }

    /// Lightweight post-sync WAL maintenance: runs PASSIVE checkpoint normally,
    /// or TRUNCATE when `-wal` grows past `truncateThresholdBytes` (keeps iCloud Drive sync tidy).
    public func checkpointWALIfNeeded(truncateThresholdBytes: Int64 = 1_048_576) {
        guard databasePath != ":memory:", let db else { return }
        let walPath = databasePath + "-wal"
        let walSize = (try? FileManager.default.attributesOfItem(atPath: walPath)[.size] as? Int64) ?? 0
        let mode: Int32 = walSize >= truncateThresholdBytes ? SQLITE_CHECKPOINT_TRUNCATE : SQLITE_CHECKPOINT_PASSIVE
        sqlite3_wal_checkpoint_v2(db, nil, mode, nil, nil)
    }

    /// Reclaims deleted space and truncates WAL (`VACUUM`), returning total disk bytes before and after.
    public func vacuumAndCompact() throws -> (beforeBytes: Int64, afterBytes: Int64) {
        let totalBytesOnDisk: () -> Int64 = { [databasePath] in
            guard databasePath != ":memory:" else { return 0 }
            let fm = FileManager.default
            var sum: Int64 = 0
            for p in [databasePath, databasePath + "-wal", databasePath + "-shm"] {
                if let sz = (try? fm.attributesOfItem(atPath: p)[.size] as? Int64) {
                    sum += sz
                }
            }
            return sum
        }
        let before = totalBytesOnDisk()
        try exec("PRAGMA wal_checkpoint(TRUNCATE);")
        try exec("VACUUM;")
        try exec("PRAGMA wal_checkpoint(TRUNCATE);")
        let after = totalBytesOnDisk()
        return (before, after)
    }

    private func folderIdForMessage(id: String) throws -> String? {
        let stmt = try prepare("SELECT folder_id FROM messages WHERE id = ?;")
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, 1, id)
        if sqlite3_step(stmt) == SQLITE_ROW {
            return colText(stmt, 0)
        }
        return nil
    }

    private func recalculateFolderCounts(folderId: String) throws {
        let stmt = try prepare("""
            UPDATE folders SET
                unread_count = (SELECT COUNT(*) FROM messages WHERE folder_id = ? AND is_read = 0),
                total_count = (SELECT COUNT(*) FROM messages WHERE folder_id = ?)
            WHERE id = ?;
        """)
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, 1, folderId)
        bindText(stmt, 2, folderId)
        bindText(stmt, 3, folderId)
        try stepDone(stmt)
    }

    private func decodeMessageRow(_ stmt: OpaquePointer?) -> MailMessage? {
        guard let accId = UUID(uuidString: colText(stmt, 1)) else { return nil }
        let toJSON = colText(stmt, 11)
        let ccJSON = colText(stmt, 12)
        let toList = (try? decoder.decode([EmailAddress].self, from: Data(toJSON.utf8))) ?? []
        let ccList = (try? decoder.decode([EmailAddress].self, from: Data(ccJSON.utf8))) ?? []

        let colorLabel: MailLabelColor? = colOptionalText(stmt, 22).flatMap(MailLabelColor.init(rawValue:))
        let snoozeUntil: Date? = sqlite3_column_type(stmt, 23) != SQLITE_NULL
            ? Date(timeIntervalSince1970: sqlite3_column_double(stmt, 23))
            : nil
        let privateNote: String? = colOptionalText(stmt, 24)
        let readReceiptTo: String? = colOptionalText(stmt, 25)
        let readReceiptSent: Bool = sqlite3_column_int(stmt, 26) != 0

        var msg = MailMessage(
            accountId: accId,
            folderId: colText(stmt, 2),
            folderRole: FolderRole(rawValue: colText(stmt, 3)) ?? .custom,
            uid: UInt32(max(0, sqlite3_column_int64(stmt, 4))),
            messageIdHeader: colOptionalText(stmt, 5),
            inReplyTo: colOptionalText(stmt, 6),
            references: colOptionalText(stmt, 7),
            subject: colText(stmt, 8),
            from: EmailAddress(name: colOptionalText(stmt, 9), address: colText(stmt, 10)),
            to: toList,
            cc: ccList,
            date: Date(timeIntervalSince1970: sqlite3_column_double(stmt, 13)),
            snippet: colText(stmt, 14),
            textBody: colOptionalText(stmt, 15),
            htmlBody: colOptionalText(stmt, 16),
            isRead: sqlite3_column_int(stmt, 17) != 0,
            isStarred: sqlite3_column_int(stmt, 18) != 0,
            hasAttachments: sqlite3_column_int(stmt, 19) != 0,
            isBodyLoaded: sqlite3_column_int(stmt, 20) != 0,
            size: Int(sqlite3_column_int(stmt, 21)),
            colorLabel: colorLabel,
            snoozeUntil: snoozeUntil,
            privateNote: privateNote,
            readReceiptTo: readReceiptTo,
            readReceiptSent: readReceiptSent
        )
        msg.id = colText(stmt, 0)
        return msg
    }

    // MARK: - SQLite Helpers

    private func exec(_ sql: String) throws {
        var errMsg: UnsafeMutablePointer<CChar>?
        if sqlite3_exec(db, sql, nil, nil, &errMsg) != SQLITE_OK {
            let msg = errMsg.map { String(cString: $0) } ?? "SQLite error"
            sqlite3_free(errMsg)
            throw MailStoreError.executionFailed(msg)
        }
    }

    private func prepare(_ sql: String) throws -> OpaquePointer? {
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) != SQLITE_OK {
            let msg = db.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "Prepare failed"
            throw MailStoreError.prepareFailed(msg)
        }
        return stmt
    }

    private func stepDone(_ stmt: OpaquePointer?) throws {
        let rc = sqlite3_step(stmt)
        if rc != SQLITE_DONE && rc != SQLITE_ROW {
            let msg = db.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "Step failed (\(rc))"
            throw MailStoreError.executionFailed(msg)
        }
    }

    private func bindText(_ stmt: OpaquePointer?, _ index: Int32, _ value: String) {
        sqlite3_bind_text(stmt, index, value, -1, SQLITE_TRANSIENT)
    }

    private func bindOptionalText(_ stmt: OpaquePointer?, _ index: Int32, _ value: String?) {
        if let value {
            sqlite3_bind_text(stmt, index, value, -1, SQLITE_TRANSIENT)
        } else {
            sqlite3_bind_null(stmt, index)
        }
    }

    private func colText(_ stmt: OpaquePointer?, _ index: Int32) -> String {
        guard let cStr = sqlite3_column_text(stmt, index) else { return "" }
        return String(cString: cStr)
    }

    private func colOptionalText(_ stmt: OpaquePointer?, _ index: Int32) -> String? {
        guard sqlite3_column_type(stmt, index) != SQLITE_NULL,
              let cStr = sqlite3_column_text(stmt, index) else {
            return nil
        }
        return String(cString: cStr)
    }
}
