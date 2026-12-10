import Foundation
import CryptoKit
import Network
import Security

// MARK: - OAuth 2.0 Configuration & Token Bundle

public struct OAuthProviderSpec: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let authorizationEndpoint: String
    public let tokenEndpoint: String
    public let scopes: [String]
    public let requiredScopes: [String]
    public let redirectHost: String
    public let supportsClientSecret: Bool
    public let builtInClientId: String?
    public let builtInClientSecret: String?
    public let extraAuthParams: [String: String]
    public let setupGuideTitle: String
    public let setupGuideSteps: [String]

    public var hasBuiltInClient: Bool {
        !(builtInClientId?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
    }

    public init(
        id: String,
        name: String,
        authorizationEndpoint: String,
        tokenEndpoint: String,
        scopes: [String],
        requiredScopes: [String] = [],
        redirectHost: String = "127.0.0.1",
        supportsClientSecret: Bool = false,
        builtInClientId: String? = nil,
        builtInClientSecret: String? = nil,
        extraAuthParams: [String: String] = [:],
        setupGuideTitle: String,
        setupGuideSteps: [String]
    ) {
        self.id = id
        self.name = name
        self.authorizationEndpoint = authorizationEndpoint
        self.tokenEndpoint = tokenEndpoint
        self.scopes = scopes
        self.requiredScopes = requiredScopes
        self.redirectHost = redirectHost
        self.supportsClientSecret = supportsClientSecret
        self.builtInClientId = builtInClientId
        self.builtInClientSecret = builtInClientSecret
        self.extraAuthParams = extraAuthParams
        self.setupGuideTitle = setupGuideTitle
        self.setupGuideSteps = setupGuideSteps
    }
}

public enum OAuthProviderCatalog {
    public static let microsoft = OAuthProviderSpec(
        id: "microsoft",
        name: "Microsoft (Outlook / Hotmail / Microsoft 365)",
        authorizationEndpoint: "https://login.microsoftonline.com/common/oauth2/v2.0/authorize",
        tokenEndpoint: "https://login.microsoftonline.com/common/oauth2/v2.0/token",
        scopes: [
            "offline_access",
            "openid",
            "email",
            "https://outlook.office.com/IMAP.AccessAsUser.All",
            "https://outlook.office.com/SMTP.Send"
        ],
        requiredScopes: [
            "https://outlook.office.com/IMAP.AccessAsUser.All",
            "https://outlook.office.com/SMTP.Send"
        ],
        redirectHost: "localhost",
        supportsClientSecret: false,
        builtInClientId: ProcessInfo.processInfo.environment["UNIMAIL_MICROSOFT_CLIENT_ID"],
        extraAuthParams: ["prompt": "select_account"],
        setupGuideTitle: "2 分钟免费申请微软 OAuth Client ID（个人与企业 Outlook 均可用）",
        setupGuideSteps: [
            "登录 portal.azure.com → 搜索进入「Microsoft Entra ID」→「应用注册」→「新注册」",
            "受支持的账户类型选择「任何组织目录中的账户和个人 Microsoft 账户」",
            "重定向 URI 平台选择「移动和桌面应用程序」，填写 http://localhost/callback",
            "创建完成后复制「应用程序(客户端) ID」粘贴到上方，即可一键浏览器登录！"
        ]
    )

    public static let google = OAuthProviderSpec(
        id: "google",
        name: "Google (Gmail / Google Workspace)",
        authorizationEndpoint: "https://accounts.google.com/o/oauth2/v2/auth",
        tokenEndpoint: "https://oauth2.googleapis.com/token",
        scopes: [
            "openid",
            "email",
            "profile",
            "https://mail.google.com/"
        ],
        requiredScopes: [
            "https://mail.google.com/"
        ],
        redirectHost: "127.0.0.1",
        supportsClientSecret: true,
        builtInClientId: ProcessInfo.processInfo.environment["UNIMAIL_GOOGLE_CLIENT_ID"],
        builtInClientSecret: ProcessInfo.processInfo.environment["UNIMAIL_GOOGLE_CLIENT_SECRET"],
        extraAuthParams: [
            "access_type": "offline",
            "prompt": "consent"
        ],
        setupGuideTitle: "申请 Google Cloud 桌面端 OAuth Client ID（测试模式免审核）",
        setupGuideSteps: [
            "打开 console.cloud.google.com → 「API 和服务」→「OAuth 同意屏幕」选择「外部」并将自己邮箱加入测试用户",
            "进入「凭据」→「创建凭据」→「OAuth 客户端 ID」→ 应用类型选「桌面应用」",
            "复制生成的 Client ID 与 Client Secret 粘贴到上方，点击浏览器授权即可完成登录"
        ]
    )

    public static let custom = OAuthProviderSpec(
        id: "custom",
        name: "自定义 OAuth 2.0 服务",
        authorizationEndpoint: "",
        tokenEndpoint: "",
        scopes: ["offline_access"],
        redirectHost: "127.0.0.1",
        supportsClientSecret: true,
        extraAuthParams: [:],
        setupGuideTitle: "支持任意标准 OAuth 2.0 + XOAUTH2 邮局",
        setupGuideSteps: [
            "填写服务商提供的授权端点、Token 端点、Scope 与 Client ID",
            "在服务端将 http://127.0.0.1/callback 或 http://localhost/callback 加入允许回调地址"
        ]
    )

    public static func spec(forProviderId id: String) -> OAuthProviderSpec {
        switch id.lowercased() {
        case "outlook", "microsoft", "hotmail", "live", "office365":
            return microsoft
        case "gmail", "google":
            return google
        default:
            return custom
        }
    }

    public static func supportsOAuth(providerId: String) -> Bool {
        let lower = providerId.lowercased()
        return lower == "outlook" || lower == "gmail" || lower == "custom"
            || lower == "microsoft" || lower == "google"
    }
}

/// Encrypted OAuth 2.0 token bundle stored as JSON inside `LocalEncryptedSecretStore`.
public struct OAuthTokenBundle: Codable, Equatable, Sendable {
    public var accessToken: String
    public var refreshToken: String?
    public var expiresAt: Date
    public var tokenEndpoint: String
    public var clientId: String
    public var clientSecret: String?
    public var scope: String
    public var userEmail: String?
    public var userDisplayName: String?

    public init(
        accessToken: String,
        refreshToken: String?,
        expiresAt: Date,
        tokenEndpoint: String,
        clientId: String,
        clientSecret: String? = nil,
        scope: String,
        userEmail: String? = nil,
        userDisplayName: String? = nil
    ) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresAt = expiresAt
        self.tokenEndpoint = tokenEndpoint
        self.clientId = clientId
        self.clientSecret = clientSecret
        self.scope = scope
        self.userEmail = userEmail
        self.userDisplayName = userDisplayName
    }

    public var isExpiredOrExpiringSoon: Bool {
        Date().addingTimeInterval(120) >= expiresAt
    }

    public func encodedString() throws -> String {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(self)
        return String(data: data, encoding: .utf8) ?? ""
    }

    public static func decode(from string: String) -> OAuthTokenBundle? {
        guard let data = string.data(using: .utf8) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(OAuthTokenBundle.self, from: data)
    }
}

public enum OAuthError: LocalizedError {
    case invalidConfiguration(String)
    case listenerFailed(String)
    case authorizationDenied(String)
    case stateMismatch
    case timeout
    case tokenExchangeFailed(String)
    case missingRequiredScope(String)
    case missingTokenBundle
    case missingRefreshToken

    public var errorDescription: String? {
        switch self {
        case .invalidConfiguration(let msg): return "OAuth 配置无效：\(msg)"
        case .listenerFailed(let msg): return "无法启动本地授权回调服务：\(msg)"
        case .authorizationDenied(let msg): return "浏览器授权未通过：\(msg)"
        case .stateMismatch: return "OAuth 安全状态校验（state）不匹配，请重试"
        case .timeout: return "等待浏览器授权超时，请重新点击授权"
        case .tokenExchangeFailed(let msg): return "获取或刷新 OAuth 令牌失败：\(msg)"
        case .missingRequiredScope(let scope):
            return "未授予邮箱读写权限（缺少 \(scope)）！请在浏览器授权页面务必勾选全部邮件权限（例如 Gmail 的「阅读、撰写、发送及永久删除您的全部电子邮件」），然后重新点击继续。"
        case .missingTokenBundle: return "未找到该账号的 OAuth 授权令牌，请重新授权登录"
        case .missingRefreshToken: return "该 OAuth 令牌已过期且无 refresh_token，请重新完成浏览器授权"
        }
    }
}

// MARK: - SASL XOAUTH2 Helper & PKCE Cryptography

public enum XOAuth2 {
    /// Generates standard RFC-style SASL XOAUTH2 base64 initial response:
    /// `base64("user=<email>\x01auth=Bearer <accessToken>\x01\x01")`
    public static func saslInitialResponse(username: String, accessToken: String) -> String {
        let raw = "user=\(username)\u{01}auth=Bearer \(accessToken)\u{01}\u{01}"
        return Data(raw.utf8).base64EncodedString()
    }

    /// Decodes a server's base64-encoded XOAUTH2 JSON error challenge (e.g. Google/Microsoft `{"status":"400","scope":"..."}`).
    public static func decodeChallenge(_ base64Text: String) -> String? {
        let trimmed = base64Text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let data = Data(base64Encoded: trimmed),
              let str = String(data: data, encoding: .utf8),
              !str.isEmpty else {
            return nil
        }
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            var parts: [String] = []
            if let status = json["status"] { parts.append("status=\(status)") }
            if let scope = json["scope"] as? String, !scope.isEmpty { parts.append("required_scope=\(scope)") }
            if let msg = json["message"] as? String, !msg.isEmpty { parts.append(msg) }
            if !parts.isEmpty { return parts.joined(separator: ", ") }
        }
        return str
    }

    /// Generates an RFC 7636 PKCE (S256) verifier and challenge pair.
    public static func generatePKCE() -> (verifier: String, challenge: String) {
        var randomBytes = [UInt8](repeating: 0, count: 48)
        _ = SecRandomCopyBytes(kSecRandomDefault, randomBytes.count, &randomBytes)
        let verifier = base64URLEncode(Data(randomBytes))
        let hash = SHA256.hash(data: Data(verifier.utf8))
        let challenge = base64URLEncode(Data(hash))
        return (verifier, challenge)
    }

    public static func randomState() -> String {
        var bytes = [UInt8](repeating: 0, count: 24)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return base64URLEncode(Data(bytes))
    }

    public static func base64URLEncode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    /// Extracts email and display name claims from an OIDC `id_token` JWT payload (best-effort).
    public static func extractIdentityFromIDToken(_ idToken: String) -> (email: String?, name: String?) {
        let parts = idToken.split(separator: ".")
        guard parts.count >= 2 else { return (nil, nil) }
        var base64 = String(parts[1])
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        while base64.count % 4 != 0 { base64.append("=") }
        guard let data = Data(base64Encoded: base64),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return (nil, nil)
        }
        let email = (json["email"] as? String)
            ?? (json["preferred_username"] as? String)
            ?? (json["upn"] as? String)
        let name = json["name"] as? String
        return (email, name)
    }
}

// MARK: - RFC 8252 Native Desktop OAuth 2.0 + PKCE Loopback Service

public enum OAuthService {
    /// Runs the full RFC 8252 desktop OAuth 2.0 + PKCE flow:
    /// 1. Starts an ephemeral loopback HTTP listener on `127.0.0.1:<port>`
    /// 2. Calls `openBrowser(authURL)` to launch the user's system browser
    /// 3. Captures the callback authorization code and exchanges it for access + refresh tokens
    public static func authorizeInBrowser(
        spec: OAuthProviderSpec,
        clientId: String,
        clientSecret: String? = nil,
        loginHint: String? = nil,
        timeoutSeconds: TimeInterval = 180,
        openBrowser: @Sendable (URL) -> Void
    ) async throws -> OAuthTokenBundle {
        let trimmedClientId = clientId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedClientId.isEmpty else {
            throw OAuthError.invalidConfiguration("请先填写 OAuth Client ID")
        }
        guard !spec.authorizationEndpoint.isEmpty, !spec.tokenEndpoint.isEmpty else {
            throw OAuthError.invalidConfiguration("请完整填写授权端点与 Token 端点")
        }

        let pkce = XOAuth2.generatePKCE()
        let state = XOAuth2.randomState()

        let server = try LoopbackOAuthServer()
        let port = try await server.start()
        let redirectURI = "http://\(spec.redirectHost):\(port)/callback"

        guard var comps = URLComponents(string: spec.authorizationEndpoint) else {
            await server.stop()
            throw OAuthError.invalidConfiguration(spec.authorizationEndpoint)
        }

        var queryItems: [URLQueryItem] = [
            URLQueryItem(name: "client_id", value: trimmedClientId),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "scope", value: spec.scopes.joined(separator: " ")),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "code_challenge", value: pkce.challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256")
        ]
        if let loginHint, !loginHint.isEmpty {
            queryItems.append(URLQueryItem(name: "login_hint", value: loginHint))
        }
        for (k, v) in spec.extraAuthParams {
            queryItems.append(URLQueryItem(name: k, value: v))
        }
        comps.queryItems = queryItems

        guard let authURL = comps.url else {
            await server.stop()
            throw OAuthError.invalidConfiguration("无法构造授权 URL")
        }

        openBrowser(authURL)

        let callbackResult: (code: String, state: String?)
        do {
            callbackResult = try await withTaskCancellationHandler {
                try await server.waitForCode(timeoutSeconds: timeoutSeconds)
            } onCancel: {
                Task { await server.stop() }
            }
        } catch {
            await server.stop()
            throw error
        }
        await server.stop()

        guard callbackResult.state == state else {
            throw OAuthError.stateMismatch
        }

        let bundle = try await exchangeCodeForTokens(
            tokenEndpoint: spec.tokenEndpoint,
            clientId: trimmedClientId,
            clientSecret: clientSecret?.trimmingCharacters(in: .whitespacesAndNewlines),
            code: callbackResult.code,
            redirectURI: redirectURI,
            codeVerifier: pkce.verifier,
            fallbackScope: spec.scopes.joined(separator: " ")
        )
        try validateRequiredScopes(grantedScope: bundle.scope, requiredScopes: spec.requiredScopes)
        return bundle
    }

    /// Verifies that all mandatory mail scopes (e.g. `https://mail.google.com/` or Outlook IMAP/SMTP) were granted.
    public static func validateRequiredScopes(grantedScope: String, requiredScopes: [String]) throws {
        guard !requiredScopes.isEmpty else { return }
        let normalize: (String) -> String = { raw in
            var s = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            while s.hasSuffix("/") { s.removeLast() }
            return s
        }
        let grantedSet = Set(
            grantedScope
                .split(whereSeparator: \.isWhitespace)
                .map { normalize(String($0)) }
        )
        for required in requiredScopes {
            if !grantedSet.contains(normalize(required)) {
                throw OAuthError.missingRequiredScope(required)
            }
        }
    }

    private actor RefreshCoordinator {
        private var inFlight: [UUID: Task<OAuthTokenBundle, Error>] = [:]

        func refresh(accountId: UUID, operation: @escaping @Sendable () async throws -> OAuthTokenBundle) async throws -> OAuthTokenBundle {
            if let existing = inFlight[accountId] {
                return try await existing.value
            }
            let task = Task { try await operation() }
            inFlight[accountId] = task
            defer { inFlight[accountId] = nil }
            return try await task.value
        }
    }

    private static let refreshCoordinator = RefreshCoordinator()

    /// Returns a fresh, valid OAuth2 access token for an account, automatically refreshing
    /// via `refresh_token` with per-account single-flight coalescing so concurrent IMAP/SMTP
    /// callers never race and invalidate rotating refresh tokens.
    public static func validAccessToken(
        for account: MailAccount,
        secretStore: SecretStore,
        forceRefresh: Bool = false
    ) async throws -> String {
        guard let stored = try secretStore.loadPassword(forAccount: account.id),
              let bundle = OAuthTokenBundle.decode(from: stored) else {
            throw OAuthError.missingTokenBundle
        }

        if !forceRefresh && !bundle.isExpiredOrExpiringSoon {
            return bundle.accessToken
        }

        let refreshed = try await refreshCoordinator.refresh(accountId: account.id) {
            // Re-check vault inside single-flight lock in case another task or process just refreshed it
            let latestBundle: OAuthTokenBundle
            if let latestRaw = try secretStore.loadPassword(forAccount: account.id),
               let latest = OAuthTokenBundle.decode(from: latestRaw) {
                if !forceRefresh && !latest.isExpiredOrExpiringSoon {
                    return latest
                }
                latestBundle = latest
            } else {
                latestBundle = bundle
            }
            let next = try await refreshAccessToken(bundle: latestBundle)
            let encoded = try next.encodedString()
            try secretStore.savePassword(encoded, forAccount: account.id)
            return next
        }
        return refreshed.accessToken
    }

    /// Returns the canonical email/UPN recorded inside the account's OAuth token bundle, if available.
    public static func tokenUserEmail(for account: MailAccount, secretStore: SecretStore) -> String? {
        guard let stored = try? secretStore.loadPassword(forAccount: account.id),
              let bundle = OAuthTokenBundle.decode(from: stored),
              let email = bundle.userEmail?.trimmingCharacters(in: .whitespacesAndNewlines),
              email.contains("@") else {
            return nil
        }
        return email
    }

    public static func canonicalMicrosoftRefreshScope(existing: String) -> String {
        // Microsoft Entra ID often returns shortened scope names (e.g. `IMAP.AccessAsUser.All` without the
        // `https://outlook.office.com/` resource prefix) or omits `offline_access` in token responses.
        // Passing truncated scopes on subsequent refreshes can mint tokens lacking the Outlook IMAP audience,
        // causing `NO User is authenticated but not connected.` on outlook.office365.com.
        let required = OAuthProviderCatalog.microsoft.scopes
        var ordered = required
        var seen = Set(required.map { $0.lowercased() })
        for raw in existing.split(whereSeparator: \.isWhitespace) {
            let tok = String(raw)
            let low = tok.lowercased()
            // Skip bare short duplicates of Outlook scopes
            if low == "imap.accessasuser.all" || low == "smtp.send" { continue }
            if seen.insert(low).inserted {
                ordered.append(tok)
            }
        }
        return ordered.joined(separator: " ")
    }

    public static func refreshAccessToken(bundle: OAuthTokenBundle) async throws -> OAuthTokenBundle {
        guard let refreshToken = bundle.refreshToken, !refreshToken.isEmpty else {
            throw OAuthError.missingRefreshToken
        }
        var form: [String: String] = [
            "grant_type": "refresh_token",
            "client_id": bundle.clientId,
            "refresh_token": refreshToken
        ]
        if let secret = bundle.clientSecret, !secret.isEmpty {
            form["client_secret"] = secret
        }
        // Google's OAuth 2.0 refresh endpoint rejects or breaks on extra `scope` parameters;
        // Microsoft endpoints REQUIRE full resource-qualified Outlook scopes on refresh.
        let lowerEndpoint = bundle.tokenEndpoint.lowercased()
        let isGoogleEndpoint = lowerEndpoint.contains("googleapis.com")
        let isMicrosoftEndpoint = lowerEndpoint.contains("microsoftonline.com") || lowerEndpoint.contains("live.com")
        if isMicrosoftEndpoint {
            form["scope"] = canonicalMicrosoftRefreshScope(existing: bundle.scope)
        } else if !isGoogleEndpoint && !bundle.scope.isEmpty {
            form["scope"] = bundle.scope
        }

        let json = try await postForm(to: bundle.tokenEndpoint, fields: form)
        guard let accessToken = json["access_token"] as? String, !accessToken.isEmpty else {
            let errDesc = (json["error_description"] as? String) ?? (json["error"] as? String) ?? "服务器未返回 access_token"
            throw OAuthError.tokenExchangeFailed(errDesc)
        }
        let expiresIn = (json["expires_in"] as? Double) ?? Double(json["expires_in"] as? Int ?? 3600)
        let rotatedRefresh = (json["refresh_token"] as? String) ?? refreshToken
        let identity = (json["id_token"] as? String).map { XOAuth2.extractIdentityFromIDToken($0) }
        let returnedScope = (json["scope"] as? String) ?? bundle.scope
        let storedScope = isMicrosoftEndpoint
            ? canonicalMicrosoftRefreshScope(existing: returnedScope)
            : returnedScope

        return OAuthTokenBundle(
            accessToken: accessToken,
            refreshToken: rotatedRefresh,
            expiresAt: Date().addingTimeInterval(expiresIn),
            tokenEndpoint: bundle.tokenEndpoint,
            clientId: bundle.clientId,
            clientSecret: bundle.clientSecret,
            scope: storedScope,
            userEmail: identity?.email ?? bundle.userEmail,
            userDisplayName: identity?.name ?? bundle.userDisplayName
        )
    }

    private static func exchangeCodeForTokens(
        tokenEndpoint: String,
        clientId: String,
        clientSecret: String?,
        code: String,
        redirectURI: String,
        codeVerifier: String,
        fallbackScope: String
    ) async throws -> OAuthTokenBundle {
        var form: [String: String] = [
            "grant_type": "authorization_code",
            "client_id": clientId,
            "code": code,
            "redirect_uri": redirectURI,
            "code_verifier": codeVerifier
        ]
        if let clientSecret, !clientSecret.isEmpty {
            form["client_secret"] = clientSecret
        }

        let json = try await postForm(to: tokenEndpoint, fields: form)
        guard let accessToken = json["access_token"] as? String, !accessToken.isEmpty else {
            let errDesc = (json["error_description"] as? String) ?? (json["error"] as? String) ?? "服务器未返回 access_token"
            throw OAuthError.tokenExchangeFailed(errDesc)
        }

        let expiresIn = (json["expires_in"] as? Double) ?? Double(json["expires_in"] as? Int ?? 3600)
        let refreshToken = json["refresh_token"] as? String
        let rawScope = (json["scope"] as? String) ?? fallbackScope
        let lowerEndpoint = tokenEndpoint.lowercased()
        let scope = (lowerEndpoint.contains("microsoftonline.com") || lowerEndpoint.contains("live.com"))
            ? canonicalMicrosoftRefreshScope(existing: rawScope)
            : rawScope
        let identity = (json["id_token"] as? String).map { XOAuth2.extractIdentityFromIDToken($0) }

        return OAuthTokenBundle(
            accessToken: accessToken,
            refreshToken: refreshToken,
            expiresAt: Date().addingTimeInterval(expiresIn),
            tokenEndpoint: tokenEndpoint,
            clientId: clientId,
            clientSecret: clientSecret,
            scope: scope,
            userEmail: identity?.email,
            userDisplayName: identity?.name
        )
    }

    private static func postForm(to endpoint: String, fields: [String: String]) async throws -> [String: Any] {
        guard let url = URL(string: endpoint) else {
            throw OAuthError.invalidConfiguration(endpoint)
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 25

        let bodyString = fields.map { key, val in
            let k = urlEncodeFormComponent(key)
            let v = urlEncodeFormComponent(val)
            return "\(k)=\(v)"
        }.joined(separator: "&")
        request.httpBody = Data(bodyString.utf8)

        let (data, response) = try await URLSession.shared.data(for: request)
        let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
        let json = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        if statusCode >= 400 {
            let err = (json["error_description"] as? String)
                ?? (json["error"] as? String)
                ?? String(data: data, encoding: .utf8)
                ?? "HTTP \(statusCode)"
            throw OAuthError.tokenExchangeFailed(err)
        }
        return json
    }

    private static func urlEncodeFormComponent(_ value: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }
}

// MARK: - Minimal Ephemeral Loopback HTTP Server (127.0.0.1 + ::1 dual-stack)

private actor LoopbackOAuthServer {
    private var listener: NWListener?
    private var ipv6Listener: NWListener?
    private let queue = DispatchQueue(label: "com.unimail.oauth.loopback")
    private var continuation: CheckedContinuation<(code: String, state: String?), Error>?
    private var bufferedResult: Result<(code: String, state: String?), Error>?
    private var timeoutTask: Task<Void, Never>?

    init() throws {
        let params = NWParameters.tcp
        params.requiredLocalEndpoint = NWEndpoint.hostPort(host: .ipv4(.loopback), port: .any)
        self.listener = try NWListener(using: params)
    }

    func start() async throws -> UInt16 {
        guard let listener else { throw OAuthError.listenerFailed("Listener unavailable") }

        listener.newConnectionHandler = { [weak self] connection in
            Task { await self?.handleConnection(connection) }
        }

        let port: UInt16 = try await withCheckedThrowingContinuation { cont in
            let flag = LoopbackOnceFlag()
            listener.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    if flag.tryOnce() {
                        let boundPort = listener.port?.rawValue ?? 0
                        if boundPort > 0 {
                            cont.resume(returning: boundPort)
                        } else {
                            cont.resume(throwing: OAuthError.listenerFailed("未能分配本地端口"))
                        }
                    }
                case .failed(let error):
                    if flag.tryOnce() {
                        cont.resume(throwing: OAuthError.listenerFailed(error.localizedDescription))
                    }
                case .cancelled:
                    if flag.tryOnce() {
                        cont.resume(throwing: CancellationError())
                    }
                default:
                    break
                }
            }
            listener.start(queue: queue)
        }

        // Best-effort IPv6 loopback listener on the exact same port so browsers resolving
        // `localhost` to `::1` connect instantaneously without fallback delay.
        if let nwPort = NWEndpoint.Port(rawValue: port) {
            let v6Params = NWParameters.tcp
            v6Params.requiredLocalEndpoint = NWEndpoint.hostPort(host: .ipv6(.loopback), port: nwPort)
            if let v6 = try? NWListener(using: v6Params) {
                v6.newConnectionHandler = { [weak self] connection in
                    Task { await self?.handleConnection(connection) }
                }
                v6.start(queue: queue)
                self.ipv6Listener = v6
            }
        }

        return port
    }

    func waitForCode(timeoutSeconds: TimeInterval) async throws -> (code: String, state: String?) {
        if let bufferedResult {
            return try bufferedResult.get()
        }

        return try await withCheckedThrowingContinuation { cont in
            self.continuation = cont
            self.timeoutTask?.cancel()
            self.timeoutTask = Task { [weak self] in
                do {
                    try await Task.sleep(for: .seconds(timeoutSeconds))
                } catch {
                    return
                }
                await self?.finish(.failure(OAuthError.timeout))
            }
        }
    }

    func stop() {
        timeoutTask?.cancel()
        timeoutTask = nil
        listener?.cancel()
        listener = nil
        ipv6Listener?.cancel()
        ipv6Listener = nil
        finish(.failure(CancellationError()))
    }

    private func handleConnection(_ connection: NWConnection) {
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] data, _, _, _ in
            guard let data, let requestText = String(data: data, encoding: .utf8) else {
                connection.cancel()
                return
            }

            let firstLine = requestText.components(separatedBy: "\r\n").first ?? ""
            let parts = firstLine.split(separator: " ")
            let pathAndQuery = parts.count >= 2 ? String(parts[1]) : "/"

            // Ignore favicon requests cleanly
            if pathAndQuery.hasPrefix("/favicon") {
                let notFound = "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
                connection.send(content: Data(notFound.utf8), completion: .contentProcessed { _ in connection.cancel() })
                return
            }

            let comps = URLComponents(string: "http://localhost\(pathAndQuery)")
            let queryItems = comps?.queryItems ?? []
            let code = queryItems.first(where: { $0.name == "code" })?.value
            let state = queryItems.first(where: { $0.name == "state" })?.value
            let errorParam = queryItems.first(where: { $0.name == "error_description" })?.value
                ?? queryItems.first(where: { $0.name == "error" })?.value

            let html: String
            let outcome: Result<(code: String, state: String?), Error>
            if let code, !code.isEmpty {
                outcome = .success((code, state))
                html = """
                <!DOCTYPE html><html><head><meta charset="utf-8"><title>UniMail 授权成功</title>
                <style>body{font-family:-apple-system,sans-serif;display:flex;align-items:center;justify-content:center;height:100vh;margin:0;background:#f5f7fb;color:#1d1d1f;}
                .card{background:#fff;padding:34px 42px;border-radius:16px;box-shadow:0 12px 36px rgba(0,0,0,.08);text-align:center;max-width:400px;}
                h2{margin:0 0 8px;color:#0a84ff;}p{margin:0;color:#666;font-size:14px;line-height:1.6;}</style></head>
                <body><div class="card"><h2>✓ 授权成功</h2><p>UniMail 已安全收到您的 OAuth 2.0 授权令牌。<br>现在可以关闭此浏览器标签页并返回 UniMail。</p></div></body></html>
                """
            } else {
                let reason = errorParam ?? "用户取消或未返回授权码"
                let escapedReason = reason
                    .replacingOccurrences(of: "&", with: "&amp;")
                    .replacingOccurrences(of: "<", with: "&lt;")
                    .replacingOccurrences(of: ">", with: "&gt;")
                    .replacingOccurrences(of: "\"", with: "&quot;")
                outcome = .failure(OAuthError.authorizationDenied(reason))
                html = """
                <!DOCTYPE html><html><head><meta charset="utf-8"><title>UniMail 授权未完成</title></head>
                <body style="font-family:-apple-system,sans-serif;padding:40px;text-align:center;">
                <h3>授权未完成</h3><p>\(escapedReason)</p></body></html>
                """
            }

            let bodyData = Data(html.utf8)
            let httpResp = "HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(bodyData.count)\r\nConnection: close\r\n\r\n"
            var respData = Data(httpResp.utf8)
            respData.append(bodyData)

            connection.send(content: respData, completion: .contentProcessed { _ in
                connection.cancel()
            })

            Task { await self?.finish(outcome) }
        }
    }

    private func finish(_ result: Result<(code: String, state: String?), Error>) {
        timeoutTask?.cancel()
        timeoutTask = nil
        if let cont = continuation {
            continuation = nil
            cont.resume(with: result)
        } else if bufferedResult == nil {
            bufferedResult = result
        }
    }
}

private final class LoopbackOnceFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var done = false
    func tryOnce() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if done { return false }
        done = true
        return true
    }
}
