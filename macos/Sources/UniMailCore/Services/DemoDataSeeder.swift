import Foundation

/// Seeds a realistic multi-provider sandbox workspace (QQ, NetEase 163, Aliyun Work, iCloud)
/// so users can immediately explore Unified Inbox before linking real accounts.
public enum DemoDataSeeder {
    public static func seedDemoAccounts(into store: MailStore) async throws {
        let existing = try await store.fetchAccounts()
        if existing.contains(where: { $0.isDemo }) {
            return
        }

        let now = Date()

        let qqAccount = MailAccount(
            displayName: "个人 QQ 邮箱",
            emailAddress: "alex.chen@qq.com",
            providerId: "qq",
            imapHost: "imap.qq.com",
            imapPort: 993,
            imapSecurity: .implicitTLS,
            smtpHost: "smtp.qq.com",
            smtpPort: 465,
            smtpSecurity: .implicitTLS,
            requiresIMAPID: false,
            color: .blue,
            isDemo: true,
            lastSyncDate: now.addingTimeInterval(-120)
        )

        let neteaseAccount = MailAccount(
            displayName: "网易 163 主号",
            emailAddress: "alex_dev@163.com",
            providerId: "netease-163",
            imapHost: "imap.163.com",
            imapPort: 993,
            imapSecurity: .implicitTLS,
            smtpHost: "smtp.163.com",
            smtpPort: 465,
            smtpSecurity: .implicitTLS,
            requiresIMAPID: true,
            color: .red,
            isDemo: true,
            lastSyncDate: now.addingTimeInterval(-90)
        )

        let aliyunAccount = MailAccount(
            displayName: "星云科技 · 企业邮",
            emailAddress: "alex@nebula-tech.cn",
            providerId: "aliyun-enterprise",
            imapHost: "imap.qiye.aliyun.com",
            imapPort: 993,
            imapSecurity: .implicitTLS,
            smtpHost: "smtp.qiye.aliyun.com",
            smtpPort: 465,
            smtpSecurity: .implicitTLS,
            requiresIMAPID: false,
            color: .orange,
            isDemo: true,
            lastSyncDate: now.addingTimeInterval(-45)
        )

        let icloudAccount = MailAccount(
            displayName: "iCloud 个人邮箱",
            emailAddress: "alex.chen@icloud.com",
            providerId: "icloud",
            imapHost: "imap.mail.me.com",
            imapPort: 993,
            imapSecurity: .implicitTLS,
            smtpHost: "smtp.mail.me.com",
            smtpPort: 587,
            smtpSecurity: .startTLS,
            requiresIMAPID: false,
            color: .teal,
            isDemo: true,
            lastSyncDate: now.addingTimeInterval(-60)
        )

        let accounts = [aliyunAccount, qqAccount, neteaseAccount, icloudAccount]
        for acc in accounts {
            try await store.upsertAccount(acc)
        }

        // Folders for each account
        func makeFolders(for acc: MailAccount) -> (inbox: MailFolder, sent: MailFolder, drafts: MailFolder, trash: MailFolder) {
            let inbox = MailFolder(accountId: acc.id, imapName: "INBOX", displayName: "收件箱", role: .inbox)
            let sent = MailFolder(accountId: acc.id, imapName: ModifiedUTF7.encode("已发送"), displayName: "已发送", role: .sent)
            let drafts = MailFolder(accountId: acc.id, imapName: ModifiedUTF7.encode("草稿箱"), displayName: "草稿箱", role: .drafts)
            let trash = MailFolder(accountId: acc.id, imapName: ModifiedUTF7.encode("已删除"), displayName: "废纸篓", role: .trash)
            return (inbox, sent, drafts, trash)
        }

        let aliF = makeFolders(for: aliyunAccount)
        let qqF = makeFolders(for: qqAccount)
        let neF = makeFolders(for: neteaseAccount)
        let icF = makeFolders(for: icloudAccount)

        try await store.upsertFolders([
            aliF.inbox, aliF.sent, aliF.drafts, aliF.trash,
            qqF.inbox, qqF.sent, qqF.drafts, qqF.trash,
            neF.inbox, neF.sent, neF.drafts, neF.trash,
            icF.inbox, icF.sent, icF.drafts, icF.trash
        ])

        let sampleAttachmentData = Data("UniMail Q4 产品发布排期\n1. 多邮箱统一收件箱\n2. 163/QQ/企业邮一键适配\n3. macOS 原生 SwiftUI 架构\n".utf8)

        let msg1Id = "\(aliF.inbox.id)::1001"
        let msg3Id = "\(neF.inbox.id)::2001"

        let messages: [MailMessage] = [
            MailMessage(
                accountId: neteaseAccount.id,
                folderId: neF.inbox.id,
                folderRole: .inbox,
                uid: 2002,
                subject: "【GitHub】您的登录安全验证码：849201",
                from: EmailAddress(name: "GitHub Security", address: "noreply@github.com"),
                to: [EmailAddress(name: "Alex", address: neteaseAccount.emailAddress)],
                date: now.addingTimeInterval(-6 * 60),
                snippet: "您正在新设备上登录 GitHub 账号，本次登录验证码为 849201（10 分钟内有效）。点一下下方胶囊即可秒速复制。",
                textBody: "您好 Alex，\n\n检测到您正在 macOS 设备上登录 GitHub 开发者账号。\n本次登录安全验证码：849201\n有效期：10 分钟。\n\n如果这不是您本人的操作，请忽略此邮件并检查账号安全设置。",
                htmlBody: """
                <div style="font-family: -apple-system, sans-serif; line-height: 1.7;">
                  <p>您好 Alex，</p>
                  <p>检测到您正在 macOS 设备上登录 GitHub 开发者账号，本次登录安全验证码为：</p>
                  <div style="display:inline-block; padding: 12px 22px; margin: 8px 0; font-size: 26px; font-weight: 700; letter-spacing: 6px; border-radius: 10px; background: rgba(10,132,255,0.10); color: #0A84FF;">
                    849201
                  </div>
                  <p style="color:#888; font-size:13px;">验证码 10 分钟内有效。在 UniMail 中无需手动框选，点击邮件上方或列表中的验证码胶囊即可一键复制。</p>
                </div>
                """,
                isRead: false,
                isStarred: false,
                hasAttachments: false,
                isBodyLoaded: true,
                size: 1620
            ),
            MailMessage(
                accountId: aliyunAccount.id,
                folderId: aliF.inbox.id,
                folderRole: .inbox,
                uid: 1001,
                messageIdHeader: "<q4-plan@nebula-tech.cn>",
                subject: "【评审确认】Q4 跨平台客户端架构方案与发布排期",
                from: EmailAddress(name: "林思语 · 产品总监", address: "siyu.lin@nebula-tech.cn"),
                to: [EmailAddress(name: "Alex", address: aliyunAccount.emailAddress)],
                cc: [EmailAddress(name: "架构组", address: "arch@nebula-tech.cn")],
                date: now.addingTimeInterval(-18 * 60),
                snippet: "Hi Alex，附件是今天下午 4 点评审会需要的 Q4 里程碑文档，麻烦优先确认 IMAP 同步引擎与本地全文检索的交付节点。",
                textBody: "Hi Alex，\n\n附件是今天下午 4 点评审会需要的 Q4 里程碑文档，麻烦优先确认以下三项交付节点：\n1. 多邮箱统一收件箱与账号色彩标签\n2. 网易 163/126 RFC 2971 IMAP ID 兼容与授权码引导\n3. SQLite 离线缓存与即时搜索体验\n\n评审会议室已预定在 12F 猎户座，届时见。\n\nBest,\n思语",
                htmlBody: """
                <div style="font-family: -apple-system, BlinkMacSystemFont, sans-serif; line-height: 1.65;">
                  <p>Hi Alex，</p>
                  <p>附件是今天下午 4 点评审会需要的 <strong>Q4 里程碑文档</strong>，麻烦优先确认以下三项交付节点：</p>
                  <ul>
                    <li>多邮箱统一收件箱与账号色彩标签</li>
                    <li>网易 163/126 <code>RFC 2971 IMAP ID</code> 兼容与授权码引导</li>
                    <li>SQLite 离线缓存与即时搜索体验</li>
                  </ul>
                  <p style="padding: 10px 14px; border-left: 3px solid #FF9F0A; background: rgba(255,159,10,0.08); border-radius: 6px;">
                    评审会议室已预定在 <strong>12F 猎户座</strong>，请提前 5 分钟接入投屏。
                  </p>
                  <p>Best,<br/>思语</p>
                </div>
                """,
                isRead: false,
                isStarred: true,
                hasAttachments: true,
                isBodyLoaded: true,
                size: 8420,
                attachments: [
                    MailAttachment(
                        messageId: msg1Id,
                        filename: "Q4_客户端发布排期.txt",
                        mimeType: "text/plain",
                        size: sampleAttachmentData.count,
                        data: sampleAttachmentData
                    )
                ]
            ),
            MailMessage(
                accountId: qqAccount.id,
                folderId: qqF.inbox.id,
                folderRole: .inbox,
                uid: 3001,
                subject: "您的电子发票已开具：京东自营订单 #202611308821",
                from: EmailAddress(name: "京东电子发票服务", address: "invoice@jd.com"),
                to: [EmailAddress(name: "Alex", address: qqAccount.emailAddress)],
                date: now.addingTimeInterval(-55 * 60),
                snippet: "尊敬的用户，您购买的 Apple Studio Display 支架配件电子普通发票已开具，金额 ¥499.00，可随时下载归档。",
                textBody: "尊敬的客户：\n\n您购买的订单 #202611308821 电子发票已开具完成。\n开票金额：¥499.00\n开票日期：2026-11-30\n\n您可以在统一收件箱中直接搜索“发票”随时检索所有来自 QQ、163 和企业邮的票据邮件。",
                htmlBody: """
                <div style="font-family: -apple-system, sans-serif; line-height: 1.65;">
                  <h3 style="margin-top:0;">电子发票开具通知</h3>
                  <p>您购买的订单 <strong>#202611308821</strong> 电子发票已开具完成：</p>
                  <table style="border-collapse: collapse; width: 100%; max-width: 460px;">
                    <tr><td style="padding: 6px 0; color: #888;">商品名称</td><td style="padding: 6px 0;">桌面铝合金支架配件</td></tr>
                    <tr><td style="padding: 6px 0; color: #888;">开票金额</td><td style="padding: 6px 0;"><strong>¥499.00</strong></td></tr>
                    <tr><td style="padding: 6px 0; color: #888;">接收账号</td><td style="padding: 6px 0;">alex.chen@qq.com</td></tr>
                  </table>
                </div>
                """,
                isRead: false,
                isStarred: false,
                hasAttachments: false,
                isBodyLoaded: true,
                size: 3120
            ),
            MailMessage(
                accountId: neteaseAccount.id,
                folderId: neF.inbox.id,
                folderRole: .inbox,
                uid: 2001,
                subject: "【安全提醒】网易 163 邮箱 IMAP/SMTP 服务已成功通过 RFC 2971 校验",
                from: EmailAddress(name: "网易邮箱安全中心", address: "security@service.netease.com"),
                to: [EmailAddress(name: "Alex", address: neteaseAccount.emailAddress)],
                date: now.addingTimeInterval(-2.5 * 3600),
                snippet: "您的 163 邮箱已通过客户端身份声明（IMAP ID）安全登录，无需再担心第三方客户端出现 Unsafe Login 拦截。",
                textBody: "您好：\n\n您的网易 163 邮箱已使用授权密码并携带标准 RFC 2971 客户端身份信息完成安全接入。\n\nUniMail 已自动将「已发送」「草稿箱」「已删除」的 Modified UTF-7 文件夹映射为统一视图。",
                htmlBody: nil,
                isRead: false,
                isStarred: false,
                hasAttachments: true,
                isBodyLoaded: true,
                size: 4210,
                attachments: [
                    MailAttachment(
                        messageId: msg3Id,
                        filename: "登录安全报告.txt",
                        mimeType: "text/plain",
                        size: 256,
                        data: Data("Client: UniMail macOS 1.0\nProtocol: IMAP4rev1 + TLS + RFC 2971 ID\nStatus: Verified\n".utf8)
                    )
                ]
            ),
            MailMessage(
                accountId: icloudAccount.id,
                folderId: icF.inbox.id,
                folderRole: .inbox,
                uid: 4001,
                subject: "Your Apple Developer Program membership renewal confirmation",
                from: EmailAddress(name: "Apple Developer", address: "developer@email.apple.com"),
                to: [EmailAddress(name: "Alex Chen", address: icloudAccount.emailAddress)],
                date: now.addingTimeInterval(-5 * 3600),
                snippet: "Thank you for renewing your Apple Developer Program membership. Your certificates and notarization services remain active.",
                textBody: "Hello Alex Chen,\n\nThank you for renewing your Apple Developer Program membership. Your macOS signing certificates, TestFlight builds, and notarization workflow remain active without interruption.\n\nBest regards,\nApple Developer Relations",
                htmlBody: nil,
                isRead: true,
                isStarred: true,
                hasAttachments: false,
                isBodyLoaded: true,
                size: 2890
            ),
            MailMessage(
                accountId: aliyunAccount.id,
                folderId: aliF.inbox.id,
                folderRole: .inbox,
                uid: 1002,
                subject: "周报汇总：前端与原生客户端 11 月第 4 周进展",
                from: EmailAddress(name: "周明宇", address: "mingyu.zhou@nebula-tech.cn"),
                to: [EmailAddress(name: "Alex", address: aliyunAccount.emailAddress)],
                date: now.addingTimeInterval(-22 * 3600),
                snippet: "本周完成了 GB18030 / GBK 中文邮件编码回归测试，旧版国内邮局的乱码问题已全部清零。",
                textBody: "Alex 好，\n\n本周客户端核心进展如下：\n- 完成 GB18030 / GBK / Big5 历史中文邮件解码测试\n- 完成 IMAP 增量 UID 同步逻辑与断网重试保护\n- 下一周计划接入 OAuth2 扩展框架，支持更多企业单点登录邮箱。\n\n明宇",
                htmlBody: nil,
                isRead: true,
                isStarred: false,
                hasAttachments: false,
                isBodyLoaded: true,
                size: 1940
            ),
            MailMessage(
                accountId: qqAccount.id,
                folderId: qqF.inbox.id,
                folderRole: .inbox,
                uid: 3002,
                subject: "【顺丰速运】您的快件 SF1698234109 已派送签收",
                from: EmailAddress(name: "顺丰速运通知", address: "notice@sf-express.com"),
                to: [EmailAddress(name: "Alex", address: qqAccount.emailAddress)],
                date: now.addingTimeInterval(-28 * 3600),
                snippet: "您的快件已由前台代收，如有疑问请联系派件员。",
                textBody: "尊敬的客户，您的顺丰快件 SF1698234109 已于昨日 16:40 签收。",
                htmlBody: nil,
                isRead: true,
                isStarred: false,
                hasAttachments: false,
                isBodyLoaded: true,
                size: 1200
            ),
            MailMessage(
                accountId: aliyunAccount.id,
                folderId: aliF.sent.id,
                folderRole: .sent,
                uid: 5001,
                subject: "Re: 客户定制域名邮箱接入兼容性清单",
                from: EmailAddress(name: aliyunAccount.displayName, address: aliyunAccount.emailAddress),
                to: [EmailAddress(name: "客户成功部", address: "cs@nebula-tech.cn")],
                date: now.addingTimeInterval(-3 * 3600),
                snippet: "已整理完 14 家主流服务商与自建 Postfix/Dovecot 邮局的默认端口和 STARTTLS 策略。",
                textBody: "各位同事：\n\n已整理完 14 家主流服务商（含 QQ、163、126、腾讯企业邮、阿里企业邮、飞书邮箱、iCloud、Gmail、Outlook）以及自建邮局的兼容清单，均可在 UniMail 中一键添加。\n\nAlex",
                htmlBody: nil,
                isRead: true,
                isStarred: false,
                hasAttachments: false,
                isBodyLoaded: true,
                size: 1680
            ),
            MailMessage(
                accountId: neteaseAccount.id,
                folderId: neF.drafts.id,
                folderRole: .drafts,
                uid: 6001,
                subject: "【草稿】个人多邮箱迁移整理清单",
                from: EmailAddress(name: neteaseAccount.displayName, address: neteaseAccount.emailAddress),
                to: [],
                date: now.addingTimeInterval(-10 * 3600),
                snippet: "待迁移账号：1. 主力 QQ 邮箱 2. 网易 163 邮箱 3. 公司阿里企业邮 4. iCloud 个人邮箱",
                textBody: "待迁移账号：\n1. 主力 QQ 邮箱（已开授权码）\n2. 网易 163 邮箱（已开授权密码）\n3. 公司阿里企业邮\n4. iCloud 个人邮箱（App 专用密码）",
                htmlBody: nil,
                isRead: true,
                isStarred: false,
                hasAttachments: false,
                isBodyLoaded: true,
                size: 980
            )
        ]

        try await store.upsertMessages(messages)
    }

    public static func removeDemoAccounts(from store: MailStore) async throws {
        let accounts = try await store.fetchAccounts()
        for acc in accounts where acc.isDemo {
            try await store.deleteAccount(id: acc.id)
        }
    }
}
