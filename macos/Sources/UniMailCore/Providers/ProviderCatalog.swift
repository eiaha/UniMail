import Foundation

/// Built-in email provider presets with server settings, protocol quirks,
/// and step-by-step Chinese authorization code instructions.
public struct ProviderPreset: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let shortBadge: String
    public let domains: [String]
    public let imapHost: String
    public let imapPort: Int
    public let imapSecurity: SecurityMode
    public let smtpHost: String
    public let smtpPort: Int
    public let smtpSecurity: SecurityMode
    public let requiresIMAPID: Bool
    public let requiresAppPassword: Bool
    public let defaultColor: AccountColor
    public let authGuideTitle: String
    public let authGuideSteps: [String]
    public let notes: String?

    public init(
        id: String,
        name: String,
        shortBadge: String,
        domains: [String],
        imapHost: String,
        imapPort: Int,
        imapSecurity: SecurityMode,
        smtpHost: String,
        smtpPort: Int,
        smtpSecurity: SecurityMode,
        requiresIMAPID: Bool = false,
        requiresAppPassword: Bool = true,
        defaultColor: AccountColor = .blue,
        authGuideTitle: String,
        authGuideSteps: [String],
        notes: String? = nil
    ) {
        self.id = id
        self.name = name
        self.shortBadge = shortBadge
        self.domains = domains
        self.imapHost = imapHost
        self.imapPort = imapPort
        self.imapSecurity = imapSecurity
        self.smtpHost = smtpHost
        self.smtpPort = smtpPort
        self.smtpSecurity = smtpSecurity
        self.requiresIMAPID = requiresIMAPID
        self.requiresAppPassword = requiresAppPassword
        self.defaultColor = defaultColor
        self.authGuideTitle = authGuideTitle
        self.authGuideSteps = authGuideSteps
        self.notes = notes
    }
}

public enum ProviderCatalog {
    public static let all: [ProviderPreset] = [
        ProviderPreset(
            id: "qq",
            name: "QQ 邮箱 / Foxmail",
            shortBadge: "QQ",
            domains: ["qq.com", "vip.qq.com", "foxmail.com"],
            imapHost: "imap.qq.com",
            imapPort: 993,
            imapSecurity: .implicitTLS,
            smtpHost: "smtp.qq.com",
            smtpPort: 465,
            smtpSecurity: .implicitTLS,
            requiresIMAPID: false,
            requiresAppPassword: true,
            defaultColor: .blue,
            authGuideTitle: "QQ 邮箱需要使用 16 位授权码登录（非 QQ 密码）",
            authGuideSteps: [
                "登录网页版 QQ 邮箱（mail.qq.com）",
                "点击顶部「设置」→「账号」或「常规设置」→「第三方服务」",
                "开启「IMAP/SMTP 服务」并按提示发送验证短信",
                "复制生成的 16 位授权码粘贴到下方密码框"
            ],
            notes: "若收件箱只显示近 30 天邮件，可在网页版 QQ 邮箱设置中将「收取选项」改为「全部」。"
        ),
        ProviderPreset(
            id: "netease-163",
            name: "网易 163 邮箱",
            shortBadge: "163",
            domains: ["163.com", "vip.163.com", "188.com"],
            imapHost: "imap.163.com",
            imapPort: 993,
            imapSecurity: .implicitTLS,
            smtpHost: "smtp.163.com",
            smtpPort: 465,
            smtpSecurity: .implicitTLS,
            requiresIMAPID: true,
            requiresAppPassword: true,
            defaultColor: .red,
            authGuideTitle: "网易 163 邮箱需使用授权密码，UniMail 已内置 RFC 2971 IMAP ID 兼容",
            authGuideSteps: [
                "登录网页版网易 163 邮箱（mail.163.com）",
                "点击「设置」→「POP3/SMTP/IMAP」",
                "开启「IMAP/SMTP 服务」",
                "在「授权密码管理」中点击「新增授权密码」并复制粘贴"
            ],
            notes: "UniMail 会自动发送 RFC 2971 客户端身份声明，解决多数客户端在网易邮箱报 Unsafe Login 的问题。"
        ),
        ProviderPreset(
            id: "netease-126",
            name: "网易 126 / Yeah 邮箱",
            shortBadge: "126",
            domains: ["126.com", "yeah.net", "vip.126.com"],
            imapHost: "imap.126.com",
            imapPort: 993,
            imapSecurity: .implicitTLS,
            smtpHost: "smtp.126.com",
            smtpPort: 465,
            smtpSecurity: .implicitTLS,
            requiresIMAPID: true,
            requiresAppPassword: true,
            defaultColor: .green,
            authGuideTitle: "网易 126 / Yeah 邮箱需使用授权密码（已自动兼容 Unsafe Login）",
            authGuideSteps: [
                "登录网页版 126 / Yeah 邮箱",
                "进入「设置」→「POP3/SMTP/IMAP」开启 IMAP/SMTP 服务",
                "点击「新增授权密码」获取客户端专用密码"
            ],
            notes: "若为 @yeah.net 账号，将自动切换为 imap.yeah.net / smtp.yeah.net。"
        ),
        ProviderPreset(
            id: "tencent-exmail",
            name: "腾讯企业邮",
            shortBadge: "企邮",
            domains: ["exmail.qq.com"],
            imapHost: "imap.exmail.qq.com",
            imapPort: 993,
            imapSecurity: .implicitTLS,
            smtpHost: "smtp.exmail.qq.com",
            smtpPort: 465,
            smtpSecurity: .implicitTLS,
            requiresIMAPID: false,
            requiresAppPassword: true,
            defaultColor: .indigo,
            authGuideTitle: "腾讯企业邮（支持自定义企业域名）",
            authGuideSteps: [
                "登录网页版腾讯企业邮或企业微信邮箱",
                "进入「设置」→「客户端设置」或「账号安全」",
                "如开启了微信绑定安全登录，请生成「客户端专用密码」"
            ]
        ),
        ProviderPreset(
            id: "aliyun-enterprise",
            name: "阿里企业邮 / 阿里云邮箱",
            shortBadge: "阿里",
            domains: ["aliyun.com", "alibaba-inc.com"],
            imapHost: "imap.qiye.aliyun.com",
            imapPort: 993,
            imapSecurity: .implicitTLS,
            smtpHost: "smtp.qiye.aliyun.com",
            smtpPort: 465,
            smtpSecurity: .implicitTLS,
            requiresIMAPID: false,
            requiresAppPassword: false,
            defaultColor: .orange,
            authGuideTitle: "阿里企业邮 / 个人阿里云邮箱",
            authGuideSteps: [
                "个人 @aliyun.com 邮箱自动使用 imap.aliyun.com",
                "企业域名邮箱使用 imap.qiye.aliyun.com / smtp.qiye.aliyun.com",
                "若企业开启了三方客户端安全密码，请在网页端「账户安全」中生成专用密码"
            ]
        ),
        ProviderPreset(
            id: "feishu",
            name: "飞书邮箱 / Lark",
            shortBadge: "飞书",
            domains: ["feishu.cn", "larksuite.com"],
            imapHost: "imap.feishu.cn",
            imapPort: 993,
            imapSecurity: .implicitTLS,
            smtpHost: "smtp.feishu.cn",
            smtpPort: 465,
            smtpSecurity: .implicitTLS,
            requiresIMAPID: false,
            requiresAppPassword: true,
            defaultColor: .teal,
            authGuideTitle: "飞书邮箱需使用第三方客户端专用密码",
            authGuideSteps: [
                "打开飞书邮箱 → 右上角「设置」→「第三方邮箱客户端登录」",
                "开启 IMAP/SMTP 访问并点击「获取密码」",
                "海外版 Lark 请在高级设置中改为 imap.larksuite.com / smtp.larksuite.com"
            ]
        ),
        ProviderPreset(
            id: "icloud",
            name: "iCloud Mail",
            shortBadge: "iCloud",
            domains: ["icloud.com", "me.com", "mac.com"],
            imapHost: "imap.mail.me.com",
            imapPort: 993,
            imapSecurity: .implicitTLS,
            smtpHost: "smtp.mail.me.com",
            smtpPort: 587,
            smtpSecurity: .startTLS,
            requiresIMAPID: false,
            requiresAppPassword: true,
            defaultColor: .teal,
            authGuideTitle: "iCloud 邮箱需要使用 Apple App 专用密码",
            authGuideSteps: [
                "访问 account.apple.com 登录你的 Apple 账户",
                "进入「登录和安全性」→「App 专用密码」",
                "点击「生成 App 专用密码」，名称填 UniMail 并复制密码"
            ]
        ),
        ProviderPreset(
            id: "gmail",
            name: "Gmail",
            shortBadge: "Gmail",
            domains: ["gmail.com", "googlemail.com"],
            imapHost: "imap.gmail.com",
            imapPort: 993,
            imapSecurity: .implicitTLS,
            smtpHost: "smtp.gmail.com",
            smtpPort: 465,
            smtpSecurity: .implicitTLS,
            requiresIMAPID: false,
            requiresAppPassword: true,
            defaultColor: .red,
            authGuideTitle: "Gmail（已内置 OAuth 2.0 浏览器登录，也支持应用专用密码）",
            authGuideSteps: [
                "登录 Google 账号并确保已开启「两步验证」",
                "访问 myaccount.google.com/apppasswords",
                "创建一个新的应用专用密码（如 UniMail），复制 16 位密码"
            ]
        ),
        ProviderPreset(
            id: "outlook",
            name: "Outlook / Hotmail",
            shortBadge: "Outlook",
            domains: ["outlook.com", "hotmail.com", "live.com", "msn.com"],
            imapHost: "outlook.office365.com",
            imapPort: 993,
            imapSecurity: .implicitTLS,
            smtpHost: "smtp.office365.com",
            smtpPort: 587,
            smtpSecurity: .startTLS,
            requiresIMAPID: false,
            requiresAppPassword: true,
            defaultColor: .blue,
            authGuideTitle: "Outlook / Microsoft 365（已原生支持 OAuth 2.0 浏览器登录）",
            authGuideSteps: [
                "推荐直接切换上方认证方式为「OAuth 2.0 浏览器授权」（微软个人账号已全面强制 OAuth 2.0）",
                "按引导填入微软 Azure Entra ID 应用 Client ID 后即可一键浏览器授权并自动刷新令牌"
            ],
            notes: "UniMail 已内置标准 PKCE + XOAUTH2 协议支持，授权后令牌加密保存于本地凭据库。"
        ),
        ProviderPreset(
            id: "sina",
            name: "新浪邮箱",
            shortBadge: "新浪",
            domains: ["sina.com", "sina.cn", "vip.sina.com"],
            imapHost: "imap.sina.com",
            imapPort: 993,
            imapSecurity: .implicitTLS,
            smtpHost: "smtp.sina.com",
            smtpPort: 465,
            smtpSecurity: .implicitTLS,
            requiresIMAPID: false,
            requiresAppPassword: true,
            defaultColor: .orange,
            authGuideTitle: "新浪邮箱需在网页端开启 IMAP 并获取授权码",
            authGuideSteps: [
                "登录网页版新浪邮箱 → 「设置」→「客户端 pop/imap/smtp」",
                "开启 IMAP4 服务并生成客户端授权码"
            ]
        ),
        ProviderPreset(
            id: "sohu",
            name: "搜狐邮箱",
            shortBadge: "搜狐",
            domains: ["sohu.com"],
            imapHost: "imap.sohu.com",
            imapPort: 993,
            imapSecurity: .implicitTLS,
            smtpHost: "smtp.sohu.com",
            smtpPort: 465,
            smtpSecurity: .implicitTLS,
            requiresIMAPID: false,
            requiresAppPassword: true,
            defaultColor: .orange,
            authGuideTitle: "搜狐邮箱需开启 IMAP 并使用独立客户端密码",
            authGuideSteps: [
                "登录网页版搜狐邮箱 → 「选项」→「设置」→「POP3/SMTP/IMAP」",
                "开启 IMAP/SMTP 服务并设置独立密码"
            ]
        ),
        ProviderPreset(
            id: "fastmail",
            name: "Fastmail",
            shortBadge: "FM",
            domains: ["fastmail.com", "fastmail.fm"],
            imapHost: "imap.fastmail.com",
            imapPort: 993,
            imapSecurity: .implicitTLS,
            smtpHost: "smtp.fastmail.com",
            smtpPort: 465,
            smtpSecurity: .implicitTLS,
            requiresIMAPID: false,
            requiresAppPassword: true,
            defaultColor: .indigo,
            authGuideTitle: "Fastmail 需创建 App Password",
            authGuideSteps: [
                "打开 Fastmail Settings → Privacy & Security → Integrations",
                "点击 New App Password，勾选 Mail (IMAP/SMTP) 并复制密码"
            ]
        ),
        ProviderPreset(
            id: "zoho",
            name: "Zoho Mail",
            shortBadge: "Zoho",
            domains: ["zoho.com", "zohomail.com", "zohomail.cn"],
            imapHost: "imappro.zoho.com",
            imapPort: 993,
            imapSecurity: .implicitTLS,
            smtpHost: "smtppro.zoho.com",
            smtpPort: 465,
            smtpSecurity: .implicitTLS,
            requiresIMAPID: false,
            requiresAppPassword: true,
            defaultColor: .purple,
            authGuideTitle: "Zoho Mail（中国区请使用 imap.zoho.com.cn）",
            authGuideSteps: [
                "在 Zoho Mail 设置中开启 IMAP Access",
                "如已开启双因素认证，请在 Zoho Accounts 安全设置中生成应用密码"
            ]
        ),
        ProviderPreset(
            id: "custom",
            name: "通用 IMAP / SMTP",
            shortBadge: "IMAP",
            domains: [],
            imapHost: "",
            imapPort: 993,
            imapSecurity: .implicitTLS,
            smtpHost: "",
            smtpPort: 465,
            smtpSecurity: .implicitTLS,
            requiresIMAPID: false,
            requiresAppPassword: false,
            defaultColor: .purple,
            authGuideTitle: "支持任意自建邮局、高校邮箱或企业域名邮箱",
            authGuideSteps: [
                "输入完整邮箱地址后，UniMail 会自动推测常见服务器地址",
                "你可在下方展开「服务器配置」按需修改 IMAP/SMTP 地址、端口与加密方式",
                "若遇到国内邮局提示客户端不安全，可勾选「发送 IMAP ID 声明」"
            ]
        )
    ]

    public static func preset(forId id: String) -> ProviderPreset {
        all.first(where: { $0.id == id }) ?? all.last!
    }

    /// Detects the best provider preset and concrete hostnames from an email address.
    public static func detect(forEmail email: String) -> (preset: ProviderPreset, imapHost: String, smtpHost: String) {
        let lower = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard let atIndex = lower.lastIndex(of: "@") else {
            let custom = preset(forId: "custom")
            return (custom, "", "")
        }
        let domain = String(lower[lower.index(after: atIndex)...])
        guard !domain.isEmpty else {
            let custom = preset(forId: "custom")
            return (custom, "", "")
        }

        // Exact domain overrides for subtle sub-brands
        if domain == "yeah.net" {
            let p = preset(forId: "netease-126")
            return (p, "imap.yeah.net", "smtp.yeah.net")
        }
        if domain == "aliyun.com" {
            let p = preset(forId: "aliyun-enterprise")
            return (p, "imap.aliyun.com", "smtp.aliyun.com")
        }
        if domain == "larksuite.com" {
            let p = preset(forId: "feishu")
            return (p, "imap.larksuite.com", "smtp.larksuite.com")
        }
        if domain == "zohomail.cn" {
            let p = preset(forId: "zoho")
            return (p, "imap.zoho.com.cn", "smtp.zoho.com.cn")
        }
        if domain == "vip.163.com" {
            let p = preset(forId: "netease-163")
            return (p, "imap.vip.163.com", "smtp.vip.163.com")
        }
        if domain == "vip.126.com" {
            let p = preset(forId: "netease-126")
            return (p, "imap.vip.126.com", "smtp.vip.126.com")
        }
        if domain == "188.com" {
            let p = preset(forId: "netease-163")
            return (p, "imap.188.com", "smtp.188.com")
        }

        for preset in all where preset.domains.contains(domain) {
            return (preset, preset.imapHost, preset.smtpHost)
        }

        let custom = preset(forId: "custom")
        return (custom, "imap.\(domain)", "smtp.\(domain)")
    }
}
