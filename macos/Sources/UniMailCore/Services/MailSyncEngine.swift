import Foundation

public struct SyncAccountOutcome: Sendable {
    public let newUnreadInboxMessages: [MailMessage]
    public let syncedFolderCount: Int

    public init(newUnreadInboxMessages: [MailMessage] = [], syncedFolderCount: Int = 0) {
        self.newUnreadInboxMessages = newUnreadInboxMessages
        self.syncedFolderCount = syncedFolderCount
    }
}

public enum SyncError: LocalizedError {
    case missingCredentials(String)
    case folderNotFound

    public var errorDescription: String? {
        switch self {
        case .missingCredentials(let email):
            return "未在加密凭据库中找到 \(email) 的授权码或 OAuth 令牌，请重新验证该账号"
        case .folderNotFound:
            return "未找到目标邮件文件夹"
        }
    }
}

/// Orchestrates IMAP/SMTP connectivity tests, incremental multi-account sync,
/// on-demand MIME body fetching, flag updates, and outgoing mail delivery.
/// Transparently supports both Password/Auth-Code login AND OAuth 2.0 (XOAUTH2) with auto-refresh.
public actor MailSyncEngine {
    public let store: MailStore
    public let secretStore: SecretStore
    private var activeSyncTasks: [UUID: Task<SyncAccountOutcome, Error>] = [:]
    // Strict single-connection gate for Microsoft Outlook/Office 365 accounts:
    // Live testing confirmed Exchange Online rejects concurrent IMAP sessions with
    // `NO User is authenticated but not connected.` (0% success under concurrency vs high success serialized).
    private var microsoftGateLocked: Set<UUID> = []
    private var microsoftGateWaiters: [UUID: [CheckedContinuation<Void, Never>]] = [:]
    private var activeIdleClients: [UUID: IMAPClient] = [:]
    private var preemptedIdleAccounts: Set<UUID> = []

    public init(store: MailStore, secretStore: SecretStore) {
        self.store = store
        self.secretStore = secretStore
    }

    public static func isMicrosoftIMAPAccount(_ account: MailAccount) -> Bool {
        let pid = account.providerId.lowercased()
        if pid == "outlook" || pid == "office365" || pid == "microsoft" || pid == "hotmail" || pid == "live" {
            return true
        }
        let host = account.imapHost.lowercased()
        return host.contains("office365.com")
            || host.contains("outlook.com")
            || host.contains("hotmail.com")
            || host.contains("live.com")
    }

    private func acquireMicrosoftGate(for accountId: UUID) async {
        while microsoftGateLocked.contains(accountId) {
            await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
                microsoftGateWaiters[accountId, default: []].append(cont)
            }
        }
        microsoftGateLocked.insert(accountId)
    }

    private func releaseMicrosoftGate(for accountId: UUID) {
        microsoftGateLocked.remove(accountId)
        if var waiters = microsoftGateWaiters[accountId], !waiters.isEmpty {
            let next = waiters.removeFirst()
            if waiters.isEmpty {
                microsoftGateWaiters.removeValue(forKey: accountId)
            } else {
                microsoftGateWaiters[accountId] = waiters
            }
            next.resume()
        }
    }

    private func waitUntilMicrosoftGateFree(for accountId: UUID) async {
        while microsoftGateLocked.contains(accountId) && !Task.isCancelled {
            await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
                microsoftGateWaiters[accountId, default: []].append(cont)
            }
        }
    }

    private func preemptMicrosoftIdleIfActive(for accountId: UUID) async {
        guard let idleClient = activeIdleClients.removeValue(forKey: accountId) else { return }
        preemptedIdleAccounts.insert(accountId)
        await idleClient.closeImmediately()
        // Brief cool-down so Exchange Online releases the closed IDLE session slot before foreground connect
        try? await Task.sleep(for: .milliseconds(350))
    }

    /// Determines whether an unchanged folder can safely skip `UID SEARCH` completely based on
    /// RFC 3501 `EXAMINE` metadata (`UIDVALIDITY`, `EXISTS`, `UIDNEXT`) and local cached window completeness.
    public static func shouldSkipUnchangedFolderSearch(
        folder: MailFolder,
        remoteExists: Int,
        remoteUIDValidity: UInt32,
        remoteUIDNext: UInt32,
        localCount: Int,
        targetWindow: Int
    ) -> Bool {
        guard folder.uidValidity > 0, remoteUIDValidity > 0, folder.uidValidity == remoteUIDValidity else {
            return false
        }
        if remoteExists == 0 && localCount == 0 {
            return true
        }
        guard folder.highestUID > 0 else { return false }
        let expectedWindow = min(remoteExists, targetWindow)
        guard localCount >= expectedWindow else { return false }
        if remoteUIDNext > 0 && remoteUIDNext <= folder.highestUID + 1 {
            return true
        }
        // For non-INBOX/Archive folders, identical EXISTS + full window also guarantees no new mail arrived
        if folder.role != .inbox && folder.role != .archive && remoteExists == folder.totalCount {
            return true
        }
        return false
    }

    /// Determines whether we can issue a fast incremental `UID SEARCH UID (highest+1):*`
    /// instead of fetching all historical UIDs in the folder.
    public static func shouldUseIncrementalUIDSearch(
        folder: MailFolder,
        remoteExists: Int,
        remoteUIDValidity: UInt32,
        localCount: Int,
        targetWindow: Int
    ) -> Bool {
        guard folder.uidValidity > 0, remoteUIDValidity > 0, folder.uidValidity == remoteUIDValidity else {
            return false
        }
        guard folder.highestUID > 0 else { return false }
        // Judge window completeness against the PREVIOUSLY synced total (not the new remote EXISTS),
        // so a freshly arrived message still qualifies for the cheap incremental `UID SEARCH`.
        let expectedWindow = min(max(folder.totalCount, 0), targetWindow)
        return localCount >= expectedWindow
    }

    /// Runs an IMAP operation under a strict per-account single-connection gate for Microsoft Outlook/Office 365
    /// accounts (preempting IDLE first so no two IMAP sockets ever overlap on Exchange Online).
    private func withMicrosoftSerialGate<T: Sendable>(
        for account: MailAccount,
        _ operation: () async throws -> T
    ) async throws -> T {
        guard Self.isMicrosoftIMAPAccount(account) else {
            return try await operation()
        }
        await acquireMicrosoftGate(for: account.id)
        defer { releaseMicrosoftGate(for: account.id) }
        await preemptMicrosoftIdleIfActive(for: account.id)
        return try await operation()
    }

    // MARK: - Unified Dual-Auth Helpers (Password + OAuth 2.0 XOAUTH2)

    private func resolveAccessToken(for account: MailAccount, overrideSecret: String? = nil) async throws -> String {
        if let overrideSecret, !overrideSecret.isEmpty {
            if let bundle = OAuthTokenBundle.decode(from: overrideSecret) {
                if !bundle.isExpiredOrExpiringSoon {
                    return bundle.accessToken
                }
                let refreshed = try await OAuthService.refreshAccessToken(bundle: bundle)
                return refreshed.accessToken
            }
            return overrideSecret
        }
        return try await OAuthService.validAccessToken(for: account, secretStore: secretStore)
    }

    private func resolvePassword(for account: MailAccount, overrideSecret: String? = nil) throws -> String {
        if let overrideSecret, !overrideSecret.isEmpty {
            return overrideSecret
        }
        guard let saved = try secretStore.loadPassword(forAccount: account.id), !saved.isEmpty else {
            throw SyncError.missingCredentials(account.emailAddress)
        }
        return saved
    }

    private func oauthAuthUsername(for account: MailAccount) -> String {
        let user = account.username.trimmingCharacters(in: .whitespacesAndNewlines)
        if user.contains("@") { return user }
        return account.emailAddress.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func authenticateIMAP(_ client: IMAPClient, account: MailAccount, overrideSecret: String? = nil) async throws {
        switch account.authMethod {
        case .oauth2:
            let token = try await resolveAccessToken(for: account, overrideSecret: overrideSecret)
            try await client.authenticateXOAuth2(
                username: oauthAuthUsername(for: account),
                accessToken: token,
                sendIMAPID: account.requiresIMAPID
            )
        case .password:
            let pwd = try resolvePassword(for: account, overrideSecret: overrideSecret)
            try await client.login(
                username: account.username,
                password: pwd,
                sendIMAPID: account.requiresIMAPID
            )
        }
    }

    private func connectAndAuthenticateSMTP(_ client: SMTPClient, account: MailAccount, overrideSecret: String? = nil) async throws {
        switch account.authMethod {
        case .oauth2:
            let token = try await resolveAccessToken(for: account, overrideSecret: overrideSecret)
            try await client.connectAndAuthenticateXOAuth2(
                username: oauthAuthUsername(for: account),
                accessToken: token
            )
        case .password:
            let pwd = try resolvePassword(for: account, overrideSecret: overrideSecret)
            try await client.connectAndAuthenticate(username: account.username, password: pwd)
        }
    }

    public static func isRetryableXOAuth2Error(_ error: Error) -> Bool {
        let lower = error.localizedDescription.lowercased()
        return lower.contains("user is authenticated but not connected")
            || lower.contains("xoauth2")
            || lower.contains("authenticate failed")
            || lower.contains("not connected")
    }

    private static func isOutlookNotConnectedError(_ error: Error) -> Bool {
        error.localizedDescription.lowercased().contains("user is authenticated but not connected")
    }

    private func connectAndAuthenticateIMAP(
        account: MailAccount,
        overrideSecret: String? = nil,
        timeout: TimeInterval = 25
    ) async throws -> IMAPClient {
        let firstClient = IMAPClient(
            host: account.imapHost,
            port: account.imapPort,
            security: account.imapSecurity,
            timeout: timeout
        )
        do {
            try await firstClient.connect()
            try await authenticateIMAP(firstClient, account: account, overrideSecret: overrideSecret)
            return firstClient
        } catch {
            await firstClient.closeImmediately()
            guard account.authMethod == .oauth2,
                  overrideSecret == nil,
                  Self.isRetryableXOAuth2Error(error) else {
                throw error
            }

            // Exchange Online (outlook.office365.com) periodically returns transient
            // `NO User is authenticated but not connected.` due to backend mailbox routing hiccups,
            // short-term session throttling, or truncated refresh scopes.
            // Refresh the OAuth token ONCE, then reuse it across up to 4 fresh TLS sockets with
            // progressive backoff (5 total attempts) without hammering Microsoft's token endpoint.
            try await Task.sleep(for: .milliseconds(1000))
            try Task.checkCancellation()

            let primaryUser = oauthAuthUsername(for: account)
            let freshToken = try await OAuthService.validAccessToken(
                for: account,
                secretStore: secretStore,
                forceRefresh: true
            )
            let tokenEmail = OAuthService.tokenUserEmail(for: account, secretStore: secretStore)
            let alternateUser: String? = {
                guard let tokenEmail,
                      tokenEmail.caseInsensitiveCompare(primaryUser) != .orderedSame else {
                    return nil
                }
                return tokenEmail
            }()

            // Attempts 2..5 (retry delays before attempts 3, 4, 5)
            let retryBackoffsMs: [Int] = [0, 1800, 2600, 3500]
            var lastError: Error = error
            for (idx, delayMs) in retryBackoffsMs.enumerated() {
                if delayMs > 0 {
                    try await Task.sleep(for: .milliseconds(delayMs))
                    try Task.checkCancellation()
                }
                let attemptUser = (idx == 0 ? (alternateUser ?? primaryUser) : primaryUser)
                let retryClient = IMAPClient(
                    host: account.imapHost,
                    port: account.imapPort,
                    security: account.imapSecurity,
                    timeout: timeout
                )
                do {
                    try await retryClient.connect()
                    try await retryClient.authenticateXOAuth2(
                        username: attemptUser,
                        accessToken: freshToken,
                        sendIMAPID: account.requiresIMAPID
                    )
                    return retryClient
                } catch {
                    await retryClient.closeImmediately()
                    lastError = error
                    // Only continue retrying on transient Exchange Online `not connected` rejections
                    guard Self.isOutlookNotConnectedError(error) else {
                        throw error
                    }
                }
            }
            throw lastError
        }
    }

    private func connectAndAuthenticateSMTPWithRetry(
        account: MailAccount,
        overrideSecret: String? = nil,
        timeout: TimeInterval = 25
    ) async throws -> SMTPClient {
        let firstSMTP = SMTPClient(
            host: account.smtpHost,
            port: account.smtpPort,
            security: account.smtpSecurity,
            timeout: timeout
        )
        do {
            try await connectAndAuthenticateSMTP(firstSMTP, account: account, overrideSecret: overrideSecret)
            return firstSMTP
        } catch {
            await firstSMTP.quit()
            guard account.authMethod == .oauth2,
                  overrideSecret == nil,
                  Self.isRetryableXOAuth2Error(error) else {
                throw error
            }

            try await Task.sleep(for: .milliseconds(1200))
            try Task.checkCancellation()

            let freshToken = try await OAuthService.validAccessToken(
                for: account,
                secretStore: secretStore,
                forceRefresh: true
            )
            let primaryUser = oauthAuthUsername(for: account)
            let tokenEmail = OAuthService.tokenUserEmail(for: account, secretStore: secretStore)
            let retryUser: String
            if let tokenEmail, tokenEmail.caseInsensitiveCompare(primaryUser) != .orderedSame {
                retryUser = tokenEmail
            } else {
                retryUser = primaryUser
            }

            let retrySMTP = SMTPClient(
                host: account.smtpHost,
                port: account.smtpPort,
                security: account.smtpSecurity,
                timeout: timeout
            )
            do {
                try await retrySMTP.connectAndAuthenticateXOAuth2(username: retryUser, accessToken: freshToken)
                return retrySMTP
            } catch {
                await retrySMTP.quit()
                throw error
            }
        }
    }

    // MARK: - Live Connection Diagnostics (Add Account Wizard)

    /// `password` carries either the app password OR the serialized `OAuthTokenBundle` JSON for `.oauth2` accounts.
    public func testConnection(account: MailAccount, password: String) async -> ConnectionTestResult {
        // Resolve OAuth2 access token ONCE before concurrent IMAP/SMTP tests so rotating refresh_tokens never race
        var effectiveSecret = password
        if account.authMethod == .oauth2 {
            do {
                effectiveSecret = try await resolveAccessToken(
                    for: account,
                    overrideSecret: password.isEmpty ? nil : password
                )
            } catch {
                let detail = error.localizedDescription
                return ConnectionTestResult(
                    imapSuccess: false,
                    imapDetail: detail,
                    imapFolderCount: 0,
                    smtpSuccess: false,
                    smtpDetail: detail
                )
            }
        }

        async let imapOutcome = testIMAP(account: account, secret: effectiveSecret)
        async let smtpOutcome = testSMTP(account: account, secret: effectiveSecret)
        let (imap, smtp) = await (imapOutcome, smtpOutcome)

        return ConnectionTestResult(
            imapSuccess: imap.success,
            imapDetail: imap.detail,
            imapFolderCount: imap.folderCount,
            smtpSuccess: smtp.success,
            smtpDetail: smtp.detail
        )
    }

    private func testIMAP(account: MailAccount, secret: String) async -> (success: Bool, detail: String, folderCount: Int) {
        let client = IMAPClient(
            host: account.imapHost,
            port: account.imapPort,
            security: account.imapSecurity,
            timeout: 15
        )
        do {
            try await client.connect()
            try await authenticateIMAP(client, account: account, overrideSecret: secret.isEmpty ? nil : secret)
            let boxes = try await client.listMailboxes()
            _ = try await client.examine(mailbox: "INBOX")
            await client.logout()
            let authLabel = account.authMethod == .oauth2 ? "XOAUTH2" : "IMAP"
            return (true, "\(authLabel) 连接与收件箱验证成功（发现 \(boxes.count) 个文件夹）", boxes.count)
        } catch {
            await client.logout()
            return (false, error.localizedDescription, 0)
        }
    }

    private func testSMTP(account: MailAccount, secret: String) async -> (success: Bool, detail: String) {
        let client = SMTPClient(
            host: account.smtpHost,
            port: account.smtpPort,
            security: account.smtpSecurity,
            timeout: 15
        )
        do {
            try await connectAndAuthenticateSMTP(client, account: account, overrideSecret: secret.isEmpty ? nil : secret)
            await client.quit()
            let authLabel = account.authMethod == .oauth2 ? "SMTP XOAUTH2" : "SMTP"
            return (true, "\(authLabel) 发信服务认证成功")
        } catch {
            await client.quit()
            return (false, error.localizedDescription)
        }
    }

    // MARK: - Account Sync

    @discardableResult
    public func syncAccount(_ account: MailAccount, maxMessagesPerFolder: Int = 500) async throws -> SyncAccountOutcome {
        if let existingTask = activeSyncTasks[account.id] {
            return try await existingTask.value
        }
        let task = Task<SyncAccountOutcome, Error> {
            try await self.performSyncAccount(account, maxMessagesPerFolder: maxMessagesPerFolder)
        }
        activeSyncTasks[account.id] = task
        defer { activeSyncTasks[account.id] = nil }
        return try await task.value
    }

    private func performSyncAccount(_ account: MailAccount, maxMessagesPerFolder: Int) async throws -> SyncAccountOutcome {
        if account.isDemo {
            var updated = account
            updated.lastSyncDate = Date()
            updated.lastError = nil
            try await store.upsertAccount(updated)
            return SyncAccountOutcome(newUnreadInboxMessages: [], syncedFolderCount: 0)
        }

        return try await withMicrosoftSerialGate(for: account) {
            var client: IMAPClient?
            var workingAccount = account
            var newlyArrivedUnreadInbox: [MailMessage] = []
            var syncedFolderCount = 0
            do {
                let connected = try await connectAndAuthenticateIMAP(account: account, timeout: 25)
                client = connected

                let mailboxes = try await connected.listMailboxes()
            let existingFolders = try await store.fetchFolders(accountId: account.id)
            let existingByImap = Dictionary(uniqueKeysWithValues: existingFolders.map { ($0.imapName, $0) })

            var syncedFolders: [MailFolder] = []
            for box in mailboxes {
                let prev = existingByImap[box.rawName]
                let folder = MailFolder(
                    accountId: account.id,
                    imapName: box.rawName,
                    displayName: box.role == .inbox ? "收件箱" : box.decodedName,
                    delimiter: box.delimiter,
                    role: box.role,
                    unreadCount: prev?.unreadCount ?? 0,
                    totalCount: prev?.totalCount ?? 0,
                    uidValidity: prev?.uidValidity ?? 0,
                    highestUID: prev?.highestUID ?? 0
                )
                syncedFolders.append(folder)
            }

            if !syncedFolders.contains(where: { $0.role == .inbox }) {
                syncedFolders.insert(
                    MailFolder(accountId: account.id, imapName: "INBOX", displayName: "收件箱", role: .inbox),
                    at: 0
                )
            }
            try await store.upsertFolders(syncedFolders)

            let priorityRoles: Set<FolderRole> = [.inbox, .sent, .drafts, .archive, .trash, .junk]
            let primaryFolders = syncedFolders.filter { priorityRoles.contains($0.role) }
            let customFolders = Array(syncedFolders.filter { !priorityRoles.contains($0.role) }.prefix(80))
            let targetFolders = primaryFolders + customFolders

            for var folder in targetFolders {
                do {
                    let status = try await connected.examine(mailbox: folder.imapName)
                    // Handle IMAP UIDVALIDITY reset cleanly (purge stale UIDs from old epoch)
                    if folder.uidValidity != 0 && status.uidValidity != 0 && folder.uidValidity != status.uidValidity {
                        try await store.resetFolderForUIDValidityChange(folderId: folder.id, newUIDValidity: status.uidValidity)
                        folder.uidValidity = status.uidValidity
                        folder.highestUID = 0
                    }

                    let isIncrementalSync = (folder.highestUID > 0 && status.uidValidity > 0 && folder.uidValidity == status.uidValidity)

                    // Bidirectional reconciliation on INBOX and Archive (e.g. Gmail [Gmail]/All Mail):
                    // sync read/star/delete changes made on phone/webmail
                    if isIncrementalSync && (folder.role == .inbox || folder.role == .archive),
                       let bounds = try? await store.fetchRecentUIDBounds(inFolderId: folder.id, limit: 60) {
                        if let remoteFlags = try? await connected.fetchFlags(from: bounds.minUID, to: bounds.maxUID) {
                            _ = try? await store.reconcileRemoteFolderFlags(
                                folderId: folder.id,
                                remoteFlags: remoteFlags,
                                minUID: bounds.minUID,
                                maxUID: bounds.maxUID,
                                remoteExists: status.exists
                            )
                        }
                    }

                    let existingUIDs = (try? await store.existingMessageUIDs(inFolderId: folder.id)) ?? []
                    let targetWindow: Int
                    switch folder.role {
                    case .inbox:
                        targetWindow = maxMessagesPerFolder
                    case .sent, .drafts, .archive, .trash, .junk:
                        targetWindow = min(maxMessagesPerFolder, 300)
                    default:
                        targetWindow = min(maxMessagesPerFolder, 200)
                    }

                    let skipSearch = Self.shouldSkipUnchangedFolderSearch(
                        folder: folder,
                        remoteExists: status.exists,
                        remoteUIDValidity: status.uidValidity,
                        remoteUIDNext: status.uidNext,
                        localCount: existingUIDs.count,
                        targetWindow: targetWindow
                    )
                    let prevHighest = folder.highestUID
                    let recentUIDs: [UInt32]
                    if skipSearch {
                        recentUIDs = []
                    } else {
                        let useIncremental = Self.shouldUseIncrementalUIDSearch(
                            folder: folder,
                            remoteExists: status.exists,
                            remoteUIDValidity: status.uidValidity,
                            localCount: existingUIDs.count,
                            targetWindow: targetWindow
                        )
                        let allUIDs = try await connected.searchAllUIDs(afterUID: useIncremental ? folder.highestUID : 0)
                        let windowUIDs = Array(allUIDs.suffix(targetWindow))
                        recentUIDs = windowUIDs.filter { !existingUIDs.contains($0) }
                    }
                    if !recentUIDs.isEmpty {
                        // Fetch headers in chunks of 50 (newest first) so large mailboxes never hit IMAP command limits
                        let orderedFetch = Array(recentUIDs.reversed())
                        var parsedMessages: [MailMessage] = []
                        var folderHadChunkFailure = false
                        var maxFetchedUID: UInt32 = 0
                        var idx = 0
                        while idx < orderedFetch.count {
                            let end = min(idx + 50, orderedFetch.count)
                            let chunk = Array(orderedFetch[idx..<end])
                            idx = end
                            let fetched: [IMAPFetchedMessage]
                            do {
                                fetched = try await connected.fetchHeaders(uids: chunk)
                            } catch let transportErr as TransportError {
                                folderHadChunkFailure = true
                                throw transportErr
                            } catch {
                                folderHadChunkFailure = true
                                continue
                            }
                            for item in fetched {
                                if item.uid > maxFetchedUID {
                                    maxFetchedUID = item.uid
                                }
                                let msgId = "\(folder.id)::\(item.uid)"
                                let parsed = MIMEParser.parse(rawData: item.rawData, messageId: msgId)
                                let hasAttHint = (MIMEParser.parseHeaders(item.rawData)["content-type"] ?? "")
                                    .localizedCaseInsensitiveContains("multipart/mixed")
                                let msg = MailMessage(
                                    accountId: account.id,
                                    folderId: folder.id,
                                    folderRole: folder.role,
                                    uid: item.uid,
                                    messageIdHeader: parsed.messageId,
                                    inReplyTo: parsed.inReplyTo,
                                    references: parsed.references,
                                    subject: parsed.subject,
                                    from: parsed.from,
                                    to: parsed.to,
                                    cc: parsed.cc,
                                    date: parsed.date,
                                    snippet: parsed.snippet,
                                    textBody: nil,
                                    htmlBody: nil,
                                    isRead: item.isRead,
                                    isStarred: item.isStarred,
                                    hasAttachments: hasAttHint,
                                    isBodyLoaded: false,
                                    size: item.size
                                )
                                parsedMessages.append(msg)

                                if isIncrementalSync && folder.role == .inbox && !item.isRead && item.uid > prevHighest {
                                    newlyArrivedUnreadInbox.append(msg)
                                }
                            }
                        }
                        if !parsedMessages.isEmpty {
                            try await store.upsertMessages(parsedMessages)
                        }

                        // Do not prefetch full bodies for unread messages during background sync
                        // (prevents any enterprise/domestic IMAP server from flipping \Seen; bodies load on demand via EXAMINE).

                        // Only advance highestUID when every chunk succeeded so failed UIDs are never permanently skipped
                        if !folderHadChunkFailure && maxFetchedUID > 0 {
                            folder.highestUID = max(folder.highestUID, maxFetchedUID)
                        }
                    }
                    folder.uidValidity = status.uidValidity
                    folder.totalCount = max(folder.totalCount, status.exists)
                    try await store.upsertFolders([folder])
                    syncedFolderCount += 1
                } catch let transportErr as TransportError {
                    // Transport dropped or timed out — do NOT swallow across remaining folders
                    throw transportErr
                } catch {
                    continue
                }
            }

            await connected.logout()

            // Execute enabled Mail Auto-Rules against newly arrived INBOX messages
            if !newlyArrivedUnreadInbox.isEmpty {
                let enabledRules = ((try? await store.fetchRules()) ?? []).filter(\.isEnabled)
                if !enabledRules.isEmpty {
                    let suppressedIds = await applyRules(
                        enabledRules,
                        to: newlyArrivedUnreadInbox,
                        account: workingAccount,
                        accountFolders: syncedFolders
                    )
                    if !suppressedIds.isEmpty {
                        newlyArrivedUnreadInbox.removeAll { suppressedIds.contains($0.id) }
                    }
                }
            }

            workingAccount.lastSyncDate = Date()
            workingAccount.lastError = nil
            try await store.upsertAccount(workingAccount)
            await store.checkpointWALIfNeeded()
            return SyncAccountOutcome(
                newUnreadInboxMessages: newlyArrivedUnreadInbox,
                syncedFolderCount: syncedFolderCount
            )
        } catch {
            if let client {
                if error is TransportError {
                    await client.closeImmediately()
                } else {
                    await client.logout()
                }
            }
            workingAccount.lastError = error.localizedDescription
            try? await store.upsertAccount(workingAccount)
            throw error
        }
        }
    }

    /// Ultra-fast INBOX-only sync triggered by IMAP `IDLE` server push (<1s latency, zero multi-folder scan overhead).
    /// Automatically falls back to full `syncAccount` if the account has not been initialized yet.
    @discardableResult
    public func syncInboxFast(_ account: MailAccount, maxMessages: Int = 500) async throws -> SyncAccountOutcome {
        if account.isDemo {
            return SyncAccountOutcome(newUnreadInboxMessages: [], syncedFolderCount: 0)
        }
        if let existingTask = activeSyncTasks[account.id] {
            return try await existingTask.value
        }
        let existingFolders = try await store.fetchFolders(accountId: account.id)
        guard var inbox = existingFolders.first(where: { $0.role == .inbox }) else {
            return try await syncAccount(account, maxMessagesPerFolder: maxMessages)
        }

        return try await withMicrosoftSerialGate(for: account) {
            var client: IMAPClient?
            var workingAccount = account
            var newlyArrivedUnreadInbox: [MailMessage] = []
            do {
                let connected = try await connectAndAuthenticateIMAP(account: account, timeout: 20)
                client = connected

                let status = try await connected.examine(mailbox: inbox.imapName)
                if inbox.uidValidity != 0 && status.uidValidity != 0 && inbox.uidValidity != status.uidValidity {
                    try await store.resetFolderForUIDValidityChange(folderId: inbox.id, newUIDValidity: status.uidValidity)
                    inbox.uidValidity = status.uidValidity
                    inbox.highestUID = 0
                }

                let isIncremental = (inbox.highestUID > 0 && status.uidValidity > 0 && inbox.uidValidity == status.uidValidity)
                if isIncremental,
                   let bounds = try? await store.fetchRecentUIDBounds(inFolderId: inbox.id, limit: 60) {
                    if let remoteFlags = try? await connected.fetchFlags(from: bounds.minUID, to: bounds.maxUID) {
                        _ = try? await store.reconcileRemoteFolderFlags(
                            folderId: inbox.id,
                            remoteFlags: remoteFlags,
                            minUID: bounds.minUID,
                            maxUID: bounds.maxUID,
                            remoteExists: status.exists
                        )
                    }
                }

                let existingUIDs = (try? await store.existingMessageUIDs(inFolderId: inbox.id)) ?? []
                let skipSearch = Self.shouldSkipUnchangedFolderSearch(
                    folder: inbox,
                    remoteExists: status.exists,
                    remoteUIDValidity: status.uidValidity,
                    remoteUIDNext: status.uidNext,
                    localCount: existingUIDs.count,
                    targetWindow: maxMessages
                )
                let prevHighest = inbox.highestUID
                let recentUIDs: [UInt32]
                if skipSearch {
                    recentUIDs = []
                } else {
                    let useIncremental = Self.shouldUseIncrementalUIDSearch(
                        folder: inbox,
                        remoteExists: status.exists,
                        remoteUIDValidity: status.uidValidity,
                        localCount: existingUIDs.count,
                        targetWindow: maxMessages
                    )
                    let uids = try await connected.searchAllUIDs(afterUID: useIncremental ? inbox.highestUID : 0)
                    recentUIDs = Array(uids.suffix(maxMessages)).filter { !existingUIDs.contains($0) }
                }

                if !recentUIDs.isEmpty {
                    let orderedFetch = Array(recentUIDs.reversed())
                    var parsedMessages: [MailMessage] = []
                    var folderHadChunkFailure = false
                    var maxFetchedUID: UInt32 = 0
                    var idx = 0
                    while idx < orderedFetch.count {
                        let end = min(idx + 50, orderedFetch.count)
                        let chunk = Array(orderedFetch[idx..<end])
                        idx = end
                        let fetched: [IMAPFetchedMessage]
                        do {
                            fetched = try await connected.fetchHeaders(uids: chunk)
                        } catch let transportErr as TransportError {
                            folderHadChunkFailure = true
                            throw transportErr
                        } catch {
                            folderHadChunkFailure = true
                            continue
                        }
                        for item in fetched {
                            if item.uid > maxFetchedUID { maxFetchedUID = item.uid }
                        }
                        let batch = parseHeaderBatch(fetched, accountId: account.id, folder: inbox)
                        parsedMessages.append(contentsOf: batch)
                        for msg in batch where isIncremental && !msg.isRead && msg.uid > prevHighest {
                            newlyArrivedUnreadInbox.append(msg)
                        }
                    }
                    if !parsedMessages.isEmpty {
                        try await store.upsertMessages(parsedMessages)
                    }
                    if !folderHadChunkFailure && maxFetchedUID > 0 {
                        inbox.highestUID = max(inbox.highestUID, maxFetchedUID)
                    }
                }
                inbox.uidValidity = status.uidValidity
                inbox.totalCount = max(inbox.totalCount, status.exists)
                try await store.upsertFolders([inbox])
                await connected.logout()

                if !newlyArrivedUnreadInbox.isEmpty {
                    let enabledRules = ((try? await store.fetchRules()) ?? []).filter(\.isEnabled)
                    if !enabledRules.isEmpty {
                        let suppressedIds = await applyRules(
                            enabledRules,
                            to: newlyArrivedUnreadInbox,
                            account: workingAccount,
                            accountFolders: existingFolders
                        )
                        if !suppressedIds.isEmpty {
                            newlyArrivedUnreadInbox.removeAll { suppressedIds.contains($0.id) }
                        }
                    }
                }

                workingAccount.lastSyncDate = Date()
                workingAccount.lastError = nil
                try await store.upsertAccount(workingAccount)
                await store.checkpointWALIfNeeded()
                return SyncAccountOutcome(newUnreadInboxMessages: newlyArrivedUnreadInbox, syncedFolderCount: 1)
            } catch {
                if let client {
                    if error is TransportError {
                        await client.closeImmediately()
                    } else {
                        await client.logout()
                    }
                }
                throw error
            }
        }
    }

    /// On-demand sync for ANY specific folder (including custom folders, Junk, Trash, Archive).
    @discardableResult
    public func syncFolder(_ folder: MailFolder, account: MailAccount, maxMessages: Int = 35) async throws -> Int {
        guard !account.isDemo else { return 0 }
        return try await withMicrosoftSerialGate(for: account) {
            let client = try await connectAndAuthenticateIMAP(account: account, timeout: 25)
            do {
                var updatedFolder = folder
                let status = try await client.examine(mailbox: folder.imapName)
            // Handle IMAP UIDVALIDITY reset cleanly (purge stale UIDs from old epoch)
            if updatedFolder.uidValidity != 0 && status.uidValidity != 0 && updatedFolder.uidValidity != status.uidValidity {
                try await store.resetFolderForUIDValidityChange(folderId: updatedFolder.id, newUIDValidity: status.uidValidity)
                updatedFolder.uidValidity = status.uidValidity
                updatedFolder.highestUID = 0
            }

            let isIncremental = (updatedFolder.highestUID > 0 && status.uidValidity > 0 && updatedFolder.uidValidity == status.uidValidity)

            if isIncremental && (updatedFolder.role == .inbox || updatedFolder.role == .archive),
               let bounds = try? await store.fetchRecentUIDBounds(inFolderId: updatedFolder.id, limit: 60) {
                if let remoteFlags = try? await client.fetchFlags(from: bounds.minUID, to: bounds.maxUID) {
                    _ = try? await store.reconcileRemoteFolderFlags(
                        folderId: updatedFolder.id,
                        remoteFlags: remoteFlags,
                        minUID: bounds.minUID,
                        maxUID: bounds.maxUID,
                        remoteExists: status.exists
                    )
                }
            }

            let uids = try await client.searchAllUIDs(afterUID: isIncremental ? updatedFolder.highestUID : 0)
            let recentUIDs = Array(uids.suffix(maxMessages))
            guard !recentUIDs.isEmpty else {
                updatedFolder.uidValidity = status.uidValidity
                updatedFolder.totalCount = max(updatedFolder.totalCount, status.exists)
                try await store.upsertFolders([updatedFolder])
                await client.logout()
                return 0
            }

            var folderHadChunkFailure = false
            var maxFetchedUID: UInt32 = 0
            var parsedMessages: [MailMessage] = []
            var idx = 0
            while idx < recentUIDs.count {
                let end = min(idx + 50, recentUIDs.count)
                let chunk = Array(recentUIDs[idx..<end])
                idx = end
                let fetched: [IMAPFetchedMessage]
                do {
                    fetched = try await client.fetchHeaders(uids: chunk)
                } catch let transportErr as TransportError {
                    folderHadChunkFailure = true
                    throw transportErr
                } catch {
                    folderHadChunkFailure = true
                    continue
                }
                for item in fetched {
                    if item.uid > maxFetchedUID {
                        maxFetchedUID = item.uid
                    }
                }
                parsedMessages.append(contentsOf: parseHeaderBatch(fetched, accountId: account.id, folder: updatedFolder))
            }

            if !parsedMessages.isEmpty {
                try await store.upsertMessages(parsedMessages)
            }
            if !folderHadChunkFailure && maxFetchedUID > 0 {
                updatedFolder.highestUID = max(updatedFolder.highestUID, maxFetchedUID)
            }
            updatedFolder.uidValidity = status.uidValidity
            updatedFolder.totalCount = max(updatedFolder.totalCount, status.exists)
            try await store.upsertFolders([updatedFolder])
            await client.logout()
            return parsedMessages.count
        } catch {
            await client.closeImmediately()
            throw error
        }
        }
    }

    /// Paginates older historical messages strictly before the lowest synced UID in a folder.
    @discardableResult
    public func loadOlderMessages(in folder: MailFolder, account: MailAccount, pageSize: Int = 35) async throws -> Int {
        guard !account.isDemo else { return 0 }
        guard let lowest = try await store.lowestUID(inFolderId: folder.id), lowest > 1 else {
            return 0
        }

        return try await withMicrosoftSerialGate(for: account) {
            let client = try await connectAndAuthenticateIMAP(account: account, timeout: 25)
            do {
                _ = try await client.examine(mailbox: folder.imapName)

                let olderUIDs = try await client.searchOlderUIDs(beforeUID: lowest)
                let batchUIDs = Array(olderUIDs.suffix(pageSize))
                guard !batchUIDs.isEmpty else {
                    await client.logout()
                    return 0
                }

                let fetched = try await client.fetchHeaders(uids: batchUIDs)
                await client.logout()
                let parsedMessages = parseHeaderBatch(fetched, accountId: account.id, folder: folder)
                try await store.upsertMessages(parsedMessages)
                return parsedMessages.count
            } catch {
                await client.closeImmediately()
                throw error
            }
        }
    }

    private func parseHeaderBatch(_ fetched: [IMAPFetchedMessage], accountId: UUID, folder: MailFolder) -> [MailMessage] {
        fetched.map { item in
            let msgId = "\(folder.id)::\(item.uid)"
            let parsed = MIMEParser.parse(rawData: item.rawData, messageId: msgId)
            let hasAttHint = (MIMEParser.parseHeaders(item.rawData)["content-type"] ?? "")
                .localizedCaseInsensitiveContains("multipart/mixed")
            return MailMessage(
                accountId: accountId,
                folderId: folder.id,
                folderRole: folder.role,
                uid: item.uid,
                messageIdHeader: parsed.messageId,
                inReplyTo: parsed.inReplyTo,
                references: parsed.references,
                subject: parsed.subject,
                from: parsed.from,
                to: parsed.to,
                cc: parsed.cc,
                date: parsed.date,
                snippet: parsed.snippet,
                textBody: nil,
                htmlBody: nil,
                isRead: item.isRead,
                isStarred: item.isStarred,
                hasAttachments: hasAttHint,
                isBodyLoaded: false,
                size: item.size
            )
        }
    }

    // MARK: - On-Demand Full Body Fetch

    public func loadMessageDetail(messageId: String, account: MailAccount, folder: MailFolder?) async throws -> MailMessage? {
        guard let existing = try await store.fetchMessageDetail(id: messageId) else {
            return nil
        }
        if existing.isBodyLoaded || account.isDemo {
            return existing
        }
        guard existing.uid > 0, let folder else { return existing }

        return try await withMicrosoftSerialGate(for: account) {
            let client = try await connectAndAuthenticateIMAP(account: account, timeout: 25)
            do {
                _ = try await client.examine(mailbox: folder.imapName)

                guard let full = try await client.fetchFullMessage(uid: existing.uid),
                      full.uid == existing.uid,
                      !full.rawData.isEmpty else {
                    await client.logout()
                    return existing
                }
                await client.logout()

                let parsed = MIMEParser.parse(rawData: full.rawData, messageId: existing.id)
                let nonInlineAttachments = parsed.attachments.filter { !$0.isInline }

                let updated = try await store.updateMessageBody(
                    id: existing.id,
                    subject: parsed.subject,
                    from: parsed.from,
                    to: parsed.to,
                    cc: parsed.cc,
                    snippet: parsed.snippet,
                    textBody: parsed.textBody,
                    htmlBody: parsed.htmlBody,
                    hasAttachments: !nonInlineAttachments.isEmpty,
                    attachments: parsed.attachments,
                    readReceiptTo: parsed.readReceiptTo ?? existing.readReceiptTo
                )
                return updated ?? existing
            } catch {
                await client.closeImmediately()
                throw error
            }
        }
    }

    // MARK: - Message Mutations (Read / Star / Delete / Archive + Instant Local-First Helpers)

    public func batchSetRead(messages: [MailMessage], isRead: Bool, accountsById: [UUID: MailAccount], foldersById: [String: MailFolder]) async throws {
        try await store.batchSetMessagesRead(ids: messages.map(\.id), isRead: isRead)
        await pushRemoteBatchRead(messages: messages, isRead: isRead, accountsById: accountsById, foldersById: foldersById)
    }

    public func pushRemoteBatchRead(messages: [MailMessage], isRead: Bool, accountsById: [UUID: MailAccount], foldersById: [String: MailFolder]) async {
        let groupedByAccount = Dictionary(grouping: messages, by: \.accountId)
        for (accId, accMessages) in groupedByAccount {
            guard let acc = accountsById[accId], !acc.isDemo else { continue }
            _ = try? await withMicrosoftSerialGate(for: acc) {
                var client: IMAPClient?
                do {
                    let connected = try await connectAndAuthenticateIMAP(account: acc)
                    client = connected
                    let byFolder = Dictionary(grouping: accMessages, by: \.folderId)
                    for (fid, folderMsgs) in byFolder {
                        guard let folder = foldersById[fid] else { continue }
                        _ = try await connected.select(mailbox: folder.imapName)
                        for m in folderMsgs where m.uid > 0 {
                            try? await connected.setSeen(uid: m.uid, isRead: isRead)
                        }
                    }
                    await connected.logout()
                } catch {
                    if let client { await client.logout() }
                }
            }
        }
    }

    public func batchSetStarred(messages: [MailMessage], isStarred: Bool, accountsById: [UUID: MailAccount], foldersById: [String: MailFolder]) async throws {
        try await store.batchSetMessagesStarred(ids: messages.map(\.id), isStarred: isStarred)
        await pushRemoteBatchStarred(messages: messages, isStarred: isStarred, accountsById: accountsById, foldersById: foldersById)
    }

    public func pushRemoteBatchStarred(messages: [MailMessage], isStarred: Bool, accountsById: [UUID: MailAccount], foldersById: [String: MailFolder]) async {
        let groupedByAccount = Dictionary(grouping: messages, by: \.accountId)
        for (accId, accMessages) in groupedByAccount {
            guard let acc = accountsById[accId], !acc.isDemo else { continue }
            _ = try? await withMicrosoftSerialGate(for: acc) {
                var client: IMAPClient?
                do {
                    let connected = try await connectAndAuthenticateIMAP(account: acc)
                    client = connected
                    let byFolder = Dictionary(grouping: accMessages, by: \.folderId)
                    for (fid, folderMsgs) in byFolder {
                        guard let folder = foldersById[fid] else { continue }
                        _ = try await connected.select(mailbox: folder.imapName)
                        for m in folderMsgs where m.uid > 0 {
                            try? await connected.setFlagged(uid: m.uid, isStarred: isStarred)
                        }
                    }
                    await connected.logout()
                } catch {
                    if let client { await client.logout() }
                }
            }
        }
    }

    public func batchDelete(messages: [MailMessage], accountsById: [UUID: MailAccount], foldersById: [String: MailFolder]) async throws {
        try await store.batchDeleteMessages(ids: messages.map(\.id))
        await pushRemoteBatchDelete(messages: messages, accountsById: accountsById, foldersById: foldersById)
    }

    public func pushRemoteBatchDelete(messages: [MailMessage], accountsById: [UUID: MailAccount], foldersById: [String: MailFolder]) async {
        let groupedByAccount = Dictionary(grouping: messages, by: \.accountId)
        for (accId, accMessages) in groupedByAccount {
            guard let acc = accountsById[accId], !acc.isDemo else { continue }
            _ = try? await withMicrosoftSerialGate(for: acc) {
                var client: IMAPClient?
                do {
                    let connected = try await connectAndAuthenticateIMAP(account: acc)
                    client = connected
                    await connected.refreshCapabilities()
                    let byFolder = Dictionary(grouping: accMessages, by: \.folderId)
                    for (fid, folderMsgs) in byFolder {
                        guard let folder = foldersById[fid] else { continue }
                        let validUIDs = folderMsgs.map(\.uid).filter { $0 > 0 }
                        guard !validUIDs.isEmpty else { continue }
                        _ = try await connected.select(mailbox: folder.imapName)
                        try? await connected.deleteMessages(uids: validUIDs)
                    }
                    await connected.logout()
                } catch {
                    if let client { await client.logout() }
                }
            }
        }
    }

    public func setRead(message: MailMessage, isRead: Bool, account: MailAccount, folder: MailFolder?) async throws {
        try await store.setMessageRead(id: message.id, isRead: isRead)
        await pushRemoteRead(message: message, isRead: isRead, account: account, folder: folder)
    }

    public func pushRemoteRead(message: MailMessage, isRead: Bool, account: MailAccount, folder: MailFolder?) async {
        guard !account.isDemo, message.uid > 0, let folder else { return }
        _ = try? await withMicrosoftSerialGate(for: account) {
            var client: IMAPClient?
            do {
                let connected = try await connectAndAuthenticateIMAP(account: account)
                client = connected
                _ = try await connected.select(mailbox: folder.imapName)
                try await connected.setSeen(uid: message.uid, isRead: isRead)
                await connected.logout()
            } catch {
                if let client { await client.logout() }
            }
        }
    }

    public func setStarred(message: MailMessage, isStarred: Bool, account: MailAccount, folder: MailFolder?) async throws {
        try await store.setMessageStarred(id: message.id, isStarred: isStarred)
        await pushRemoteStarred(message: message, isStarred: isStarred, account: account, folder: folder)
    }

    public func pushRemoteStarred(message: MailMessage, isStarred: Bool, account: MailAccount, folder: MailFolder?) async {
        guard !account.isDemo, message.uid > 0, let folder else { return }
        _ = try? await withMicrosoftSerialGate(for: account) {
            var client: IMAPClient?
            do {
                let connected = try await connectAndAuthenticateIMAP(account: account)
                client = connected
                _ = try await connected.select(mailbox: folder.imapName)
                try await connected.setFlagged(uid: message.uid, isStarred: isStarred)
                await connected.logout()
            } catch {
                if let client { await client.logout() }
            }
        }
    }

    public func deleteMessage(message: MailMessage, account: MailAccount, folder: MailFolder?) async throws {
        try await store.deleteMessage(id: message.id)
        await pushRemoteDelete(message: message, account: account, folder: folder)
    }

    public func pushRemoteDelete(message: MailMessage, account: MailAccount, folder: MailFolder?) async {
        guard !account.isDemo, message.uid > 0, let folder else { return }
        _ = try? await withMicrosoftSerialGate(for: account) {
            var client: IMAPClient?
            do {
                let connected = try await connectAndAuthenticateIMAP(account: account)
                client = connected
                _ = try await connected.select(mailbox: folder.imapName)
                try await connected.deleteMessage(uid: message.uid)
                await connected.logout()
            } catch {
                if let client { await client.logout() }
            }
        }
    }

    /// Local-first archive commit (returns immediately in <1ms; follow up with `pushRemoteBatchArchive`).
    public func commitLocalBatchArchive(messages: [MailMessage], accountsById: [UUID: MailAccount]) async throws -> [UUID: MailFolder] {
        var resolvedArchiveFolders: [UUID: MailFolder] = [:]
        let groupedByAccount = Dictionary(grouping: messages, by: \.accountId)
        for (accId, accMessages) in groupedByAccount {
            guard accountsById[accId] != nil else { continue }
            let accountFolders = try await store.fetchFolders(accountId: accId)
            let archiveFolder: MailFolder
            if let existing = accountFolders.first(where: { $0.role == .archive }) {
                archiveFolder = existing
                resolvedArchiveFolders[accId] = existing
            } else {
                let created = MailFolder(accountId: accId, imapName: "Archive", displayName: "归档", role: .archive)
                try await store.upsertFolders([created])
                archiveFolder = created
                resolvedArchiveFolders[accId] = created
            }
            try await store.moveMessages(ids: accMessages.map(\.id), toFolder: archiveFolder)
        }
        return resolvedArchiveFolders
    }

    public func pushRemoteBatchArchive(
        messages: [MailMessage],
        accountsById: [UUID: MailAccount],
        foldersById: [String: MailFolder],
        remoteArchiveFoldersByAccount: [UUID: MailFolder]
    ) async {
        let groupedByAccount = Dictionary(grouping: messages, by: \.accountId)
        for (accId, accMessages) in groupedByAccount {
            guard let acc = accountsById[accId], !acc.isDemo,
                  let archiveFolder = remoteArchiveFoldersByAccount[accId] else { continue }
            _ = try? await withMicrosoftSerialGate(for: acc) {
                var client: IMAPClient?
                do {
                    let connected = try await connectAndAuthenticateIMAP(account: acc)
                    client = connected
                    await connected.refreshCapabilities()
                    // Ensure the destination Archive mailbox exists on the server before moving/copying
                    let remoteBoxes = (try? await connected.listMailboxes()) ?? []
                    let archiveExists = remoteBoxes.contains {
                        $0.rawName.caseInsensitiveCompare(archiveFolder.imapName) == .orderedSame
                    }
                    if !archiveExists {
                        _ = try? await connected.createMailbox(ModifiedUTF7.decode(archiveFolder.imapName))
                    }
                    let byFolder = Dictionary(grouping: accMessages, by: \.folderId)
                    for (fid, folderMsgs) in byFolder {
                        guard let srcFolder = foldersById[fid], srcFolder.id != archiveFolder.id else { continue }
                        let validUIDs = folderMsgs.map(\.uid).filter { $0 > 0 }
                        guard !validUIDs.isEmpty else { continue }
                        _ = try await connected.select(mailbox: srcFolder.imapName)
                        try? await connected.moveMessages(uids: validUIDs, to: archiveFolder.imapName)
                    }
                    await connected.logout()
                } catch {
                    if let client { await client.logout() }
                }
            }
        }
    }

    /// Archives one or more messages into each account's Archive folder (creating a local Archive folder if needed).
    public func batchArchive(messages: [MailMessage], accountsById: [UUID: MailAccount], foldersById: [String: MailFolder]) async throws {
        let remoteArchiveFolders = try await commitLocalBatchArchive(messages: messages, accountsById: accountsById)
        await pushRemoteBatchArchive(
            messages: messages,
            accountsById: accountsById,
            foldersById: foldersById,
            remoteArchiveFoldersByAccount: remoteArchiveFolders
        )
    }

    // MARK: - Move to Any Folder, Folder CRUD, Empty Trash & Mail Rules Execution

    /// Moves one or more messages locally into an arbitrary destination folder (instant <1ms).
    public func commitLocalMove(messages: [MailMessage], to destinationFolder: MailFolder) async throws {
        guard !messages.isEmpty else { return }
        try await store.moveMessages(ids: messages.map(\.id), toFolder: destinationFolder)
    }

    /// Pushes a move operation to IMAP (`UID COPY` + `\Deleted` + `EXPUNGE`) in the background.
    public func pushRemoteMove(
        messages: [MailMessage],
        to destinationFolder: MailFolder,
        account: MailAccount,
        foldersById: [String: MailFolder]
    ) async {
        guard !account.isDemo else { return }
        let byFolder = Dictionary(grouping: messages, by: \.folderId)
        _ = try? await withMicrosoftSerialGate(for: account) {
            var client: IMAPClient?
            do {
                let connected = try await connectAndAuthenticateIMAP(account: account)
                client = connected
                await connected.refreshCapabilities()
                for (fid, folderMsgs) in byFolder {
                    guard let srcFolder = foldersById[fid], srcFolder.id != destinationFolder.id else { continue }
                    let validUIDs = folderMsgs.map(\.uid).filter { $0 > 0 }
                    guard !validUIDs.isEmpty else { continue }
                    _ = try await connected.select(mailbox: srcFolder.imapName)
                    try? await connected.moveMessages(uids: validUIDs, to: destinationFolder.imapName)
                }
                await connected.logout()
            } catch {
                if let client { await client.logout() }
            }
        }
    }

    /// Permanently empties a folder locally and on the IMAP server (e.g., Empty Trash / Empty Junk).
    public func emptyFolder(_ folder: MailFolder, account: MailAccount) async throws {
        try await store.emptyFolder(folderId: folder.id)
        guard !account.isDemo else { return }
        _ = try? await withMicrosoftSerialGate(for: account) {
            var client: IMAPClient?
            do {
                let connected = try await connectAndAuthenticateIMAP(account: account)
                client = connected
                let status = try await connected.select(mailbox: folder.imapName)
                if status.exists > 0 {
                    try await connected.emptySelectedMailbox()
                }
                await connected.logout()
            } catch {
                if let client { await client.logout() }
            }
        }
    }

    /// Creates a new custom folder on the IMAP server (if real account) and saves it to local SQLite.
    public func createFolder(displayName: String, forAccount account: MailAccount) async throws -> MailFolder {
        let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw SyncError.folderNotFound
        }
        var rawImapName = ModifiedUTF7.encode(trimmed)
        if !account.isDemo {
            rawImapName = try await withMicrosoftSerialGate(for: account) {
                let client = try await connectAndAuthenticateIMAP(account: account)
                do {
                    let created = try await client.createMailbox(trimmed)
                    await client.logout()
                    return created
                } catch {
                    await client.logout()
                    throw error
                }
            }
        }
        let folder = MailFolder(
            accountId: account.id,
            imapName: rawImapName,
            displayName: trimmed,
            delimiter: "/",
            role: .custom
        )
        try await store.upsertFolders([folder])
        return folder
    }

    /// Deletes a custom folder from both the IMAP server and local SQLite.
    public func deleteFolder(_ folder: MailFolder, account: MailAccount) async throws {
        if !account.isDemo {
            try await withMicrosoftSerialGate(for: account) {
                let client = try await connectAndAuthenticateIMAP(account: account)
                do {
                    try await client.deleteMailbox(folder.imapName)
                    await client.logout()
                } catch {
                    await client.logout()
                    throw error
                }
            }
        }
        try await store.deleteFolder(id: folder.id)
    }

    /// Renames a custom folder on both the IMAP server and local SQLite while preserving all local messages.
    public func renameFolder(_ folder: MailFolder, to newDisplayName: String, account: MailAccount) async throws -> MailFolder {
        let trimmed = newDisplayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw SyncError.folderNotFound
        }
        var encodedNew = ModifiedUTF7.encode(trimmed)
        if !account.isDemo {
            encodedNew = try await withMicrosoftSerialGate(for: account) {
                let client = try await connectAndAuthenticateIMAP(account: account)
                do {
                    let renamed = try await client.renameMailbox(from: folder.imapName, to: trimmed)
                    await client.logout()
                    return renamed
                } catch {
                    await client.logout()
                    throw error
                }
            }
        }
        return try await store.renameFolder(oldFolder: folder, newDisplayName: trimmed, newImapName: encodedNew)
    }

    /// Executes enabled `MailRule`s against a batch of messages.
    /// Returns IDs of messages that were marked read, archived, moved, or deleted (so notifications can stay quiet).
    @discardableResult
    public func applyRules(
        _ rules: [MailRule],
        to messages: [MailMessage],
        account: MailAccount,
        accountFolders: [MailFolder]
    ) async -> Set<String> {
        let activeRules = rules.filter { $0.isEnabled && ($0.accountId == nil || $0.accountId == account.id) }
        guard !activeRules.isEmpty, !messages.isEmpty else { return [] }

        let foldersById = Dictionary(uniqueKeysWithValues: accountFolders.map { ($0.id, $0) })
        let accountsById = [account.id: account]
        var suppressedNotificationIds = Set<String>()

        for msg in messages {
            ruleLoop: for rule in activeRules where rule.matches(msg) {
                switch rule.action {
                case .markRead:
                    try? await store.setMessageRead(id: msg.id, isRead: true)
                    await pushRemoteRead(message: msg, isRead: true, account: account, folder: foldersById[msg.folderId])
                    suppressedNotificationIds.insert(msg.id)
                case .star:
                    try? await store.setMessageStarred(id: msg.id, isStarred: true)
                    await pushRemoteStarred(message: msg, isStarred: true, account: account, folder: foldersById[msg.folderId])
                case .archive:
                    if let remoteMap = try? await commitLocalBatchArchive(messages: [msg], accountsById: accountsById) {
                        await pushRemoteBatchArchive(
                            messages: [msg],
                            accountsById: accountsById,
                            foldersById: foldersById,
                            remoteArchiveFoldersByAccount: remoteMap
                        )
                    }
                    suppressedNotificationIds.insert(msg.id)
                    break ruleLoop
                case .moveToFolder:
                    if let targetId = rule.targetFolderId, let destFolder = foldersById[targetId], destFolder.id != msg.folderId {
                        try? await commitLocalMove(messages: [msg], to: destFolder)
                        await pushRemoteMove(messages: [msg], to: destFolder, account: account, foldersById: foldersById)
                        suppressedNotificationIds.insert(msg.id)
                    }
                    break ruleLoop
                case .delete:
                    try? await store.deleteMessage(id: msg.id)
                    await pushRemoteDelete(message: msg, account: account, folder: foldersById[msg.folderId])
                    suppressedNotificationIds.insert(msg.id)
                    break ruleLoop
                }
            }
        }
        return suppressedNotificationIds
    }

    /// Manually runs all enabled rules across current INBOX messages of all (or one) accounts.
    public func runRulesNow(rules: [MailRule], accounts: [MailAccount]) async throws -> Int {
        let enabledRules = rules.filter(\.isEnabled)
        guard !enabledRules.isEmpty else { return 0 }
        var matchedTotal = 0
        for acc in accounts where acc.isEnabled {
            let folders = try await store.fetchFolders(accountId: acc.id)
            let inboxMsgs = try await store.fetchMessages(folderRole: .inbox, accountId: acc.id, limit: 200)
            let matched = inboxMsgs.filter { msg in enabledRules.contains { $0.matches(msg) } }
            guard !matched.isEmpty else { continue }
            _ = await applyRules(enabledRules, to: matched, account: acc, accountFolders: folders)
            matchedTotal += matched.count
        }
        return matchedTotal
    }

    /// Saves a local draft into the account's Drafts folder so users can resume editing anytime.
    @discardableResult
    public func saveLocalDraft(
        _ draft: OutgoingMessage,
        account: MailAccount,
        existingDraftId: String? = nil
    ) async throws -> MailMessage {
        let folders = try await store.fetchFolders(accountId: account.id)
        let draftsFolder: MailFolder
        if let existing = folders.first(where: { $0.role == .drafts }) {
            draftsFolder = existing
        } else {
            draftsFolder = MailFolder(accountId: account.id, imapName: "Drafts", displayName: "草稿箱", role: .drafts)
            try await store.upsertFolders([draftsFolder])
        }

        if let existingDraftId {
            try? await store.deleteMessage(id: existingDraftId)
        }

        let syntheticUID = UInt32(Date().timeIntervalSince1970.truncatingRemainder(dividingBy: Double(UInt32.max - 5000)))
        let msgId = "\(draftsFolder.id)::draft-\(UUID().uuidString.prefix(8))"
        let fromAddr = EmailAddress(name: account.displayName, address: account.emailAddress)
        let localAttachments = draft.attachments.map {
            MailAttachment(
                messageId: msgId,
                filename: $0.filename,
                mimeType: $0.mimeType,
                size: $0.data.count,
                isInline: false,
                data: $0.data
            )
        }
        var msg = MailMessage(
            accountId: account.id,
            folderId: draftsFolder.id,
            folderRole: .drafts,
            uid: syntheticUID,
            inReplyTo: draft.inReplyTo,
            references: draft.references,
            subject: draft.subject.isEmpty ? "（无主题草稿）" : draft.subject,
            from: fromAddr,
            to: draft.to,
            cc: draft.cc,
            date: Date(),
            snippet: MIMEParser.makeSnippet(from: draft.textBody),
            textBody: draft.textBody,
            htmlBody: draft.htmlBody,
            isRead: true,
            isStarred: false,
            hasAttachments: !localAttachments.isEmpty,
            isBodyLoaded: true,
            size: draft.textBody.utf8.count,
            attachments: localAttachments
        )
        msg.id = msgId
        try await store.upsertMessage(msg)
        return msg
    }

    // MARK: - Outgoing Mail

    public func sendMessage(_ draft: OutgoingMessage, account: MailAccount) async throws {
        // Foxmail-style Individual Send (分别发送 / 群发单显):
        // Each recipient receives an individual message showing ONLY their own address in `To:`.
        if draft.sendIndividually && draft.to.count > 1 {
            for recipient in draft.to {
                var single = draft
                single.to = [recipient]
                single.cc = []
                single.bcc = []
                single.sendIndividually = false
                try await sendMessage(single, account: account)
            }
            return
        }

        var effectiveDraft = draft
        if effectiveDraft.replyTo == nil, let configuredReplyTo = account.replyToAddress, configuredReplyTo.contains("@") {
            effectiveDraft.replyTo = EmailAddress(name: account.displayName, address: configuredReplyTo)
        }
        let senderEmail: String
        if let alias = effectiveDraft.fromAliasAddress?.trimmingCharacters(in: .whitespacesAndNewlines),
           alias.contains("@") {
            senderEmail = alias
        } else {
            senderEmail = account.emailAddress
        }
        let fromAddr = EmailAddress(name: account.displayName, address: senderEmail)

        var sentMessageIdHeader: String? = nil

        if !account.isDemo {
            let smtp = try await connectAndAuthenticateSMTPWithRetry(account: account, timeout: 25)
            do {
                let rawMIME = try await smtp.send(from: fromAddr, message: effectiveDraft)
                await smtp.quit()

                sentMessageIdHeader = MIMEParser.parseHeaders(rawMIME)["message-id"]?
                    .trimmingCharacters(in: .whitespacesAndNewlines)

                // Gmail and Outlook/Office 365 SMTP servers automatically save outgoing messages to Sent;
                // appending manually creates permanent duplicate Sent items.
                if !Self.providerAutoSavesSent(account) {
                    let folders = try await store.fetchFolders(accountId: account.id)
                    if let sentFolder = folders.first(where: { $0.role == .sent }) {
                        var imap: IMAPClient?
                        do {
                            let connected = try await connectAndAuthenticateIMAP(account: account)
                            imap = connected
                            try await connected.appendMessage(to: sentFolder.imapName, rawData: rawMIME)
                            await connected.logout()
                        } catch {
                            if let imap { await imap.logout() }
                        }
                    }
                }
            } catch {
                await smtp.quit()
                throw error
            }
        } else {
            sentMessageIdHeader = "<\(UUID().uuidString.lowercased())@demo.unimail.local>"
        }

        let folders = try await store.fetchFolders(accountId: account.id)
        let sentFolder: MailFolder
        if let existingSent = folders.first(where: { $0.role == .sent }) {
            sentFolder = existingSent
        } else {
            sentFolder = MailFolder(accountId: account.id, imapName: "Sent", displayName: "已发送", role: .sent)
            try await store.upsertFolders([sentFolder])
        }

        let uniqueMsgId = "\(sentFolder.id)::sent-\(UUID().uuidString)"
        let localAttachments = effectiveDraft.attachments.map {
            MailAttachment(
                messageId: uniqueMsgId,
                filename: $0.filename,
                mimeType: $0.mimeType,
                size: $0.data.count,
                contentId: $0.contentId,
                isInline: $0.isInline,
                data: $0.data
            )
        }
        var sentMsg = MailMessage(
            accountId: account.id,
            folderId: sentFolder.id,
            folderRole: .sent,
            uid: 0,
            messageIdHeader: sentMessageIdHeader,
            subject: draft.subject.isEmpty ? "（无主题）" : draft.subject,
            from: fromAddr,
            to: draft.to,
            cc: draft.cc,
            date: Date(),
            snippet: MIMEParser.makeSnippet(from: draft.textBody),
            textBody: draft.textBody,
            htmlBody: draft.htmlBody,
            isRead: true,
            isStarred: false,
            hasAttachments: !localAttachments.isEmpty,
            isBodyLoaded: true,
            size: draft.textBody.utf8.count,
            attachments: localAttachments
        )
        sentMsg.id = uniqueMsgId
        try await store.upsertMessage(sentMsg)
    }

    private static func providerAutoSavesSent(_ account: MailAccount) -> Bool {
        let pid = account.providerId.lowercased()
        let smtp = account.smtpHost.lowercased()
        if pid == "gmail" || pid == "google" || pid == "outlook" || pid == "office365" || pid == "microsoft" {
            return true
        }
        if smtp.contains("gmail.com") || smtp.contains("googlemail.com")
            || smtp.contains("office365.com") || smtp.contains("outlook.com") || smtp.contains("hotmail.com") {
            return true
        }
        return false
    }

    /// Sends a polite read receipt confirmation when the sender requested `Disposition-Notification-To`.
    public func sendReadReceipt(for message: MailMessage, account: MailAccount) async throws {
        guard let recipient = message.readReceiptTo, recipient.contains("@") else {
            try await store.markReadReceiptHandled(id: message.id)
            return
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy年M月d日 HH:mm"
        let nowStr = formatter.string(from: Date())

        let receiptDraft = OutgoingMessage(
            fromAccountId: account.id,
            to: [EmailAddress(address: recipient)],
            subject: "已读回执：\(message.subject)",
            textBody: """
            您好，

            您发送的邮件「\(message.subject)」已于 \(nowStr) 被 \(account.displayName) <\(account.emailAddress)> 阅读。

            （此回执由 UniMail macOS 自动发送）
            """,
            inReplyTo: message.messageIdHeader
        )
        try await sendMessage(receiptDraft, account: account)
        try await store.markReadReceiptHandled(id: message.id)
    }

    /// Maintains a lightweight RFC 2177 IMAP `IDLE` push listener on an account's INBOX.
    /// Automatically backs off on transient network drops and exits immediately on task cancellation.
    public func monitorInboxWithIDLE(
        account: MailAccount,
        onStateChange: @escaping @Sendable (Bool) -> Void,
        onServerPush: @escaping @Sendable () async -> Void
    ) async {
        guard !account.isDemo, account.isEnabled else { return }
        var backoffSeconds: UInt64 = 5

        let isMicrosoft = Self.isMicrosoftIMAPAccount(account)

        while !Task.isCancelled {
            if isMicrosoft {
                // Never open an IDLE connection while a foreground sync/fetch/mutation owns the single Outlook slot
                await waitUntilMicrosoftGateFree(for: account.id)
                if Task.isCancelled { break }
            }
            var activeClient: IMAPClient?
            do {
                let client = try await connectAndAuthenticateIMAP(account: account, timeout: 180)
                activeClient = client
                if isMicrosoft {
                    if microsoftGateLocked.contains(account.id) {
                        // Foreground operation acquired the slot while we were connecting; yield immediately
                        await client.closeImmediately()
                        continue
                    }
                    activeIdleClients[account.id] = client
                }
                try await withTaskCancellationHandler {
                    let supported = try await client.supportsIDLE()
                    guard supported else {
                        if isMicrosoft { activeIdleClients.removeValue(forKey: account.id) }
                        await client.logout()
                        onStateChange(false)
                        // Server does not advertise IDLE — fall back quietly to periodic auto-sync
                        try await Task.sleep(for: .seconds(3600))
                        return
                    }
                    _ = try await client.examine(mailbox: "INBOX")
                    backoffSeconds = 5
                    onStateChange(true)

                    while !Task.isCancelled {
                        let changed = try await client.idleWaitForChange()
                        if changed {
                            if isMicrosoft {
                                // Release the IDLE socket BEFORE triggering sync so Exchange Online never sees 2 concurrent sessions!
                                activeIdleClients.removeValue(forKey: account.id)
                                await client.logout()
                                activeClient = nil
                                onStateChange(false)
                                try? await Task.sleep(for: .milliseconds(300))
                                await onServerPush()
                                break
                            } else {
                                await onServerPush()
                            }
                        } else {
                            // Socket timed out cleanly at 180s or received BYE -> cycle fresh IDLE session
                            break
                        }
                    }
                    if let remaining = activeClient {
                        if isMicrosoft { activeIdleClients.removeValue(forKey: account.id) }
                        await remaining.logout()
                    }
                } onCancel: {
                    Task { await client.closeImmediately() }
                }
            } catch {
                if isMicrosoft { activeIdleClients.removeValue(forKey: account.id) }
                if let activeClient {
                    await activeClient.closeImmediately()
                }
                onStateChange(false)
                if Task.isCancelled { break }
                if isMicrosoft && preemptedIdleAccounts.remove(account.id) != nil {
                    // Clean preemption by foreground sync/fetch — wait for it to finish plus a brief cool-down
                    await waitUntilMicrosoftGateFree(for: account.id)
                    try? await Task.sleep(for: .seconds(3))
                    continue
                }
                if Self.isOutlookNotConnectedError(error) {
                    // Back off gently on Exchange Online session throttling so IDLE never piles onto the mailbox
                    backoffSeconds = max(backoffSeconds, 30)
                }
                try? await Task.sleep(for: .seconds(backoffSeconds))
                let maxBackoff: UInt64 = Self.isOutlookNotConnectedError(error) ? 180 : 60
                backoffSeconds = min(maxBackoff, backoffSeconds * 2)
            }
        }
        if isMicrosoft { activeIdleClients.removeValue(forKey: account.id) }
        onStateChange(false)
    }
}
