package store

import (
	"fmt"
	"time"

	"unimail-mobilecore/internal/models"
)

func SeedDemoWorkspace(s *MailStore) error {
	existing, err := s.FetchAccounts()
	if err != nil {
		return err
	}
	for _, a := range existing {
		if a.IsDemo {
			return nil
		}
	}

	now := time.Now()
	t := func(d time.Duration) *time.Time {
		v := now.Add(d)
		return &v
	}

	qq := models.MailAccount{
		ID: "demo-qq", DisplayName: "个人 QQ 邮箱", EmailAddress: "alex.chen@qq.com", ProviderID: "qq",
		IMAPHost: "imap.qq.com", IMAPPort: 993, IMAPSecurity: models.SecurityImplicitTLS,
		SMTPHost: "smtp.qq.com", SMTPPort: 465, SMTPSecurity: models.SecurityImplicitTLS,
		AuthMethod: models.AuthPassword, Color: models.ColorBlue, IsEnabled: true, IsDemo: true,
		LastSyncDate: t(-2 * time.Minute),
	}
	ne := models.MailAccount{
		ID: "demo-163", DisplayName: "网易 163 主号", EmailAddress: "alex_dev@163.com", ProviderID: "netease-163",
		IMAPHost: "imap.163.com", IMAPPort: 993, IMAPSecurity: models.SecurityImplicitTLS,
		SMTPHost: "smtp.163.com", SMTPPort: 465, SMTPSecurity: models.SecurityImplicitTLS,
		AuthMethod: models.AuthPassword, RequiresIMAPID: true, Color: models.ColorRed, IsEnabled: true, IsDemo: true,
		LastSyncDate: t(-90 * time.Second),
	}
	ali := models.MailAccount{
		ID: "demo-aliyun", DisplayName: "星云科技 · 企业邮", EmailAddress: "alex@nebula-tech.cn", ProviderID: "aliyun-enterprise",
		IMAPHost: "imap.qiye.aliyun.com", IMAPPort: 993, IMAPSecurity: models.SecurityImplicitTLS,
		SMTPHost: "smtp.qiye.aliyun.com", SMTPPort: 465, SMTPSecurity: models.SecurityImplicitTLS,
		AuthMethod: models.AuthPassword, Color: models.ColorOrange, IsEnabled: true, IsDemo: true,
		LastSyncDate: t(-45 * time.Second),
	}
	ic := models.MailAccount{
		ID: "demo-icloud", DisplayName: "iCloud 个人邮箱", EmailAddress: "alex.chen@icloud.com", ProviderID: "icloud",
		IMAPHost: "imap.mail.me.com", IMAPPort: 993, IMAPSecurity: models.SecurityImplicitTLS,
		SMTPHost: "smtp.mail.me.com", SMTPPort: 587, SMTPSecurity: models.SecurityStartTLS,
		AuthMethod: models.AuthPassword, Color: models.ColorTeal, IsEnabled: true, IsDemo: true,
		LastSyncDate: t(-1 * time.Minute),
	}

	accounts := []models.MailAccount{ali, qq, ne, ic}
	for _, a := range accounts {
		if err := s.UpsertAccount(a); err != nil {
			return err
		}
	}

	makeFolders := func(accID string) []models.MailFolder {
		return []models.MailFolder{
			{ID: accID + "::INBOX", AccountID: accID, IMAPName: "INBOX", DisplayName: "收件箱", Role: models.RoleInbox},
			{ID: accID + "::Sent", AccountID: accID, IMAPName: "Sent", DisplayName: "已发送", Role: models.RoleSent},
			{ID: accID + "::Drafts", AccountID: accID, IMAPName: "Drafts", DisplayName: "草稿箱", Role: models.RoleDrafts},
			{ID: accID + "::Archive", AccountID: accID, IMAPName: "Archive", DisplayName: "归档", Role: models.RoleArchive},
			{ID: accID + "::Trash", AccountID: accID, IMAPName: "Trash", DisplayName: "废纸篓", Role: models.RoleTrash},
		}
	}
	var allFolders []models.MailFolder
	for _, a := range accounts {
		allFolders = append(allFolders, makeFolders(a.ID)...)
	}
	if err := s.UpsertFolders(allFolders); err != nil {
		return err
	}

	planDoc := []byte("UniMail Android Q4 发布排期\n1. 多邮箱统一收件箱\n2. 163/QQ/Gmail/Outlook 一键适配\n3. 纯 Go 核心 + Jetpack Compose 原生体验\n")
	invoiceDoc := []byte("京东电子普通发票 #202611308821\n商品：桌面铝合金支架配件\n金额：¥499.00\n")
	meetingICS := []byte("BEGIN:VCALENDAR\r\nVERSION:2.0\r\nBEGIN:VEVENT\r\nSUMMARY:Q4 跨平台架构评审会\r\nDTSTART:20261215T080000Z\r\nDTEND:20261215T090000Z\r\nLOCATION:12F 猎户座会议室\r\nORGANIZER;CN=\"林思语\":mailto:siyu.lin@nebula-tech.cn\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n")

	messages := []models.MailMessage{
		{
			ID: ne.ID + "::INBOX::2002", AccountID: ne.ID, FolderID: ne.ID + "::INBOX", FolderRole: models.RoleInbox, UID: 2002,
			MessageIDHeader: "<otp-849201@github.com>",
			Subject:         "【GitHub】您的登录安全验证码：849201",
			From:            models.EmailAddress{Name: "GitHub Security", Address: "noreply@github.com"},
			To:              []models.EmailAddress{{Name: "Alex", Address: ne.EmailAddress}},
			Date:            now.Add(-6 * time.Minute),
			Snippet:         "您正在 Windows 设备上登录 GitHub 账号，本次登录验证码为 849201（10 分钟内有效）。点一下下方胶囊即可秒速复制。",
			TextBody:        "您好 Alex，\n\n检测到您正在 Windows 设备上登录 GitHub 开发者账号。\n本次登录安全验证码：849201\n有效期：10 分钟。\n\n如果这不是您本人的操作，请忽略此邮件并检查账号安全设置。",
			HTMLBody: `<div style="font-family: 'Segoe UI', 'Microsoft YaHei UI', sans-serif; line-height: 1.7;">
  <p>您好 Alex，</p>
  <p>检测到您正在 Windows 设备上登录 GitHub 开发者账号，本次登录安全验证码为：</p>
  <div style="display:inline-block; padding: 12px 24px; margin: 10px 0; font-size: 26px; font-weight: 700; letter-spacing: 6px; border-radius: 10px; background: rgba(0,113,227,0.10); color: #0071e3;">849201</div>
  <p style="color:#6e6e73; font-size:13px;">验证码 10 分钟内有效。在 UniMail 中无需手动框选，点击邮件上方或列表中的验证码胶囊即可一键复制。</p>
</div>`,
			IsRead: false, IsBodyLoaded: true, Size: 1620,
		},
		{
			ID: ali.ID + "::INBOX::1001", AccountID: ali.ID, FolderID: ali.ID + "::INBOX", FolderRole: models.RoleInbox, UID: 1001,
			MessageIDHeader: "<q4-plan@nebula-tech.cn>",
			Subject:         "【评审确认】Q4 跨平台客户端架构方案与发布排期",
			From:            models.EmailAddress{Name: "林思语 · 产品总监", Address: "siyu.lin@nebula-tech.cn"},
			To:              []models.EmailAddress{{Name: "Alex", Address: ali.EmailAddress}},
			Cc:              []models.EmailAddress{{Name: "架构组", Address: "arch@nebula-tech.cn"}},
			Date:            now.Add(-18 * time.Minute),
			Snippet:         "Hi Alex，附件是今天下午 4 点评审会需要的 Q4 里程碑文档，麻烦优先确认 IMAP 同步引擎与本地全文检索的交付节点。",
			TextBody:        "Hi Alex，\n\n附件是今天下午 4 点评审会需要的 Q4 里程碑文档，麻烦优先确认以下三项交付节点：\n1. 多邮箱统一收件箱与账号色彩标签\n2. 网易 163/126 RFC 2971 IMAP ID 兼容与授权码引导\n3. SQLite 离线缓存与即时搜索体验\n\n评审会议室已预定在 12F 猎户座，届时见。\n\nBest,\n思语",
			HTMLBody: `<div style="font-family: 'Segoe UI', 'Microsoft YaHei UI', sans-serif; line-height: 1.68;">
  <p>Hi Alex，</p>
  <p>附件是今天下午 4 点评审会需要的 <strong>Q4 里程碑文档</strong>，麻烦优先确认以下三项交付节点：</p>
  <ul>
    <li>多邮箱统一收件箱与账号色彩标签</li>
    <li>网易 163/126 <code>RFC 2971 IMAP ID</code> 兼容与授权码引导</li>
    <li>SQLite 离线缓存与即时搜索体验</li>
  </ul>
  <p style="padding: 10px 14px; border-left: 3px solid #f59e0b; background: rgba(245,158,11,0.10); border-radius: 6px;">评审会议室已预定在 <strong>12F 猎户座</strong>，请提前 5 分钟接入投屏。</p>
  <p>Best,<br/>思语</p>
</div>`,
			IsRead: false, IsStarred: true, HasAttachments: true, IsBodyLoaded: true, Size: 8420,
			Label: "今日必看", Note: "16:00 12F 猎户座评审会",
			Attachments: []models.MailAttachment{
				{ID: "att-demo-1", MessageID: ali.ID + "::INBOX::1001", Filename: "Q4_客户端发布排期.txt", MIMEType: "text/plain", Size: len(planDoc), RawData: planDoc},
				{ID: "att-demo-ics", MessageID: ali.ID + "::INBOX::1001", Filename: "Q4_评审会.ics", MIMEType: "text/calendar", Size: len(meetingICS), RawData: meetingICS},
			},
		},
		{
			ID: qq.ID + "::INBOX::3001", AccountID: qq.ID, FolderID: qq.ID + "::INBOX", FolderRole: models.RoleInbox, UID: 3001,
			MessageIDHeader: "<inv-20261130@jd.com>",
			Subject:         "您的电子发票已开具：京东自营订单 #202611308821",
			From:            models.EmailAddress{Name: "京东电子发票服务", Address: "invoice@jd.com"},
			To:              []models.EmailAddress{{Name: "Alex", Address: qq.EmailAddress}},
			Date:            now.Add(-55 * time.Minute),
			Snippet:         "尊敬的用户，您购买的桌面铝合金支架配件电子普通发票已开具，金额 ¥499.00，可随时下载归档。",
			TextBody:        "尊敬的客户：\n\n您购买的订单 #202611308821 电子发票已开具完成。\n开票金额：¥499.00\n开票日期：2026-12-02",
			HTMLBody: `<div style="font-family: 'Segoe UI', 'Microsoft YaHei UI', sans-serif; line-height: 1.65;">
  <h3 style="margin-top:0;">电子发票开具通知</h3>
  <p>您购买的订单 <strong>#202611308821</strong> 电子发票已开具完成：</p>
  <table style="border-collapse: collapse; width: 100%; max-width: 460px; border: 1px solid #e5e7eb;">
    <tr style="border-bottom: 1px solid #e5e7eb;"><td style="padding: 8px 12px; color: #6e6e73;">商品名称</td><td style="padding: 8px 12px;">桌面铝合金支架配件</td></tr>
    <tr style="border-bottom: 1px solid #e5e7eb;"><td style="padding: 8px 12px; color: #6e6e73;">开票金额</td><td style="padding: 8px 12px;"><strong>¥499.00</strong></td></tr>
    <tr><td style="padding: 8px 12px; color: #6e6e73;">接收账号</td><td style="padding: 8px 12px;">alex.chen@qq.com</td></tr>
  </table>
</div>`,
			IsRead: false, HasAttachments: true, IsBodyLoaded: true, Size: 3240,
			Attachments: []models.MailAttachment{
				{ID: "att-demo-2", MessageID: qq.ID + "::INBOX::3001", Filename: "京东电子发票_499元.pdf", MIMEType: "application/pdf", Size: len(invoiceDoc), RawData: invoiceDoc},
			},
		},
		{
			ID: ne.ID + "::INBOX::2001", AccountID: ne.ID, FolderID: ne.ID + "::INBOX", FolderRole: models.RoleInbox, UID: 2001,
			Subject:  "【安全提醒】网易 163 邮箱 IMAP/SMTP 授权登录通知",
			From:     models.EmailAddress{Name: "网易邮箱安全中心", Address: "security@163.com"},
			To:       []models.EmailAddress{{Name: "Alex", Address: ne.EmailAddress}},
			Date:     now.Add(-2*time.Hour - 20*time.Minute),
			Snippet:  "您的 163 邮箱已通过客户端身份声明（IMAP ID）安全登录，如非本人操作请及时前往安全中心修改授权密码。",
			TextBody: "亲爱的 163 邮箱用户：\n\n您的账号已通过 UniMail (RFC 2971 IMAP ID) 完成 TLS 加密握手并安全连接。",
			IsRead:   false, IsBodyLoaded: true, Size: 1980,
		},
		{
			ID: ic.ID + "::INBOX::4001", AccountID: ic.ID, FolderID: ic.ID + "::INBOX", FolderRole: models.RoleInbox, UID: 4001,
			Subject:  "Your Developer Program Membership Renewal",
			From:     models.EmailAddress{Name: "Developer Support", Address: "developer@icloud.com"},
			To:       []models.EmailAddress{{Name: "Alex", Address: ic.EmailAddress}},
			Date:     now.Add(-4 * time.Hour),
			Snippet:  "Thank you for renewing your membership. Invoice amount: $99.00. Your certificates and distribution profiles remain active.",
			TextBody: "Hi Alex,\n\nThank you for renewing your membership. Total billed: $99.00.\nAll signing certificates remain active without interruption.",
			IsRead:   true, IsStarred: true, IsBodyLoaded: true, Size: 2150,
		},
		{
			ID: ali.ID + "::INBOX::1000", AccountID: ali.ID, FolderID: ali.ID + "::INBOX", FolderRole: models.RoleInbox, UID: 1000,
			Subject:  "Re: 【评审确认】Q4 跨平台客户端架构方案与发布排期",
			From:     models.EmailAddress{Name: "周明宇 · 前端负责人", Address: "mingyu.zhou@nebula-tech.cn"},
			To:       []models.EmailAddress{{Name: "Alex", Address: ali.EmailAddress}},
			Date:     now.Add(-22 * time.Hour),
			Snippet:  "本周完成了 GB18030 / GBK 中文邮件编码回归测试与 Android 多主题适配，工单号 TK-20261214，收据号 RC-884210。",
			TextBody: "Hi Alex，\n\n本周完成了 GB18030 / GBK 中文邮件编码回归测试与多主题适配，整体交互非常顺滑。\n关联工单号：TK-20261214\n报销收据号：RC-884210\n\n明天评审会见！\n\n在 2026年12月13日，Alex <alex@nebula-tech.cn> 写道：\n> 请在周五前同步编码测试结果与排期。\n> 感谢支持！",
			IsRead:   true, IsBodyLoaded: true, Size: 1840,
		},
		{
			ID: qq.ID + "::INBOX::3000", AccountID: qq.ID, FolderID: qq.ID + "::INBOX", FolderRole: models.RoleInbox, UID: 3000,
			Subject:  "【顺丰速运通知】您的快件 SF1698234109 已签收",
			From:     models.EmailAddress{Name: "顺丰速运通知", Address: "notify@sf-express.com"},
			To:       []models.EmailAddress{{Name: "Alex", Address: qq.EmailAddress}},
			Date:     now.Add(-28 * time.Hour),
			Snippet:  "您的快件 SF1698234109 已由前台代收，点击运单胶囊可一键复制单号查询轨迹。",
			TextBody: "尊敬的客户，您的顺丰快件单号 SF1698234109 已由公司前台代收，如有疑问请联系派件员。",
			IsRead:   true, IsBodyLoaded: true, Size: 1420,
		},
	}

	if err := s.UpsertMessages(messages); err != nil {
		return fmt.Errorf("seed demo messages: %w", err)
	}
	return s.EnsureBuiltInTemplates()
}
