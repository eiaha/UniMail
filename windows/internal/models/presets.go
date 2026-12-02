package models

import (
	"strings"
	"time"
)

type ProviderPreset struct {
	ID                  string       `json:"id"`
	Name                string       `json:"name"`
	ShortBadge          string       `json:"shortBadge"`
	Domains             []string     `json:"domains"`
	IMAPHost            string       `json:"imapHost"`
	IMAPPort            int          `json:"imapPort"`
	IMAPSecurity        SecurityMode `json:"imapSecurity"`
	SMTPHost            string       `json:"smtpHost"`
	SMTPPort            int          `json:"smtpPort"`
	SMTPSecurity        SecurityMode `json:"smtpSecurity"`
	RequiresIMAPID      bool         `json:"requiresIMAPID"`
	RequiresAppPassword bool         `json:"requiresAppPassword"`
	SupportsOAuth       bool         `json:"supportsOAuth"`
	DefaultColor        AccountColor `json:"defaultColor"`
	AuthGuideTitle      string       `json:"authGuideTitle"`
	AuthGuideSteps      []string     `json:"authGuideSteps"`
	Notes               string       `json:"notes,omitempty"`
}

var ProviderPresets = []ProviderPreset{
	{
		ID:                  "qq",
		Name:                "QQ 邮箱",
		ShortBadge:          "QQ",
		Domains:             []string{"qq.com", "vip.qq.com", "foxmail.com"},
		IMAPHost:            "imap.qq.com",
		IMAPPort:            993,
		IMAPSecurity:        SecurityImplicitTLS,
		SMTPHost:            "smtp.qq.com",
		SMTPPort:            465,
		SMTPSecurity:        SecurityImplicitTLS,
		RequiresAppPassword: true,
		DefaultColor:        ColorBlue,
		AuthGuideTitle:      "QQ 邮箱需要使用 16 位授权码登录（非 QQ 密码）",
		AuthGuideSteps: []string{
			"登录网页版 QQ 邮箱（mail.qq.com）",
			"点击顶部「设置」→「账号」或「常规设置」→「第三方服务」",
			"开启「IMAP/SMTP 服务」并按提示发送验证短信",
			"复制生成的 16 位授权码粘贴到下方密码框",
		},
		Notes: "若收件箱只显示近 30 天邮件，可在网页版 QQ 邮箱设置中将「收取选项」改为「全部」。",
	},
	{
		ID:                  "netease-163",
		Name:                "网易 163 邮箱",
		ShortBadge:          "163",
		Domains:             []string{"163.com", "vip.163.com", "188.com"},
		IMAPHost:            "imap.163.com",
		IMAPPort:            993,
		IMAPSecurity:        SecurityImplicitTLS,
		SMTPHost:            "smtp.163.com",
		SMTPPort:            465,
		SMTPSecurity:        SecurityImplicitTLS,
		RequiresIMAPID:      true,
		RequiresAppPassword: true,
		DefaultColor:        ColorRed,
		AuthGuideTitle:      "网易 163 邮箱需使用授权密码，UniMail 已内置 RFC 2971 IMAP ID 兼容",
		AuthGuideSteps: []string{
			"登录网页版网易 163 邮箱（mail.163.com）",
			"点击「设置」→「POP3/SMTP/IMAP」",
			"开启「IMAP/SMTP 服务」",
			"在「授权密码管理」中点击「新增授权密码」并复制粘贴",
		},
		Notes: "UniMail 会自动发送 RFC 2971 客户端身份声明，彻底解决网易邮箱报 Unsafe Login 的问题。",
	},
	{
		ID:                  "netease-126",
		Name:                "网易 126 / Yeah 邮箱",
		ShortBadge:          "126",
		Domains:             []string{"126.com", "yeah.net", "vip.126.com"},
		IMAPHost:            "imap.126.com",
		IMAPPort:            993,
		IMAPSecurity:        SecurityImplicitTLS,
		SMTPHost:            "smtp.126.com",
		SMTPPort:            465,
		SMTPSecurity:        SecurityImplicitTLS,
		RequiresIMAPID:      true,
		RequiresAppPassword: true,
		DefaultColor:        ColorGreen,
		AuthGuideTitle:      "网易 126 / Yeah 邮箱需使用授权密码（已自动兼容 Unsafe Login）",
		AuthGuideSteps: []string{
			"登录网页版 126 / Yeah 邮箱",
			"进入「设置」→「POP3/SMTP/IMAP」开启 IMAP/SMTP 服务",
			"点击「新增授权密码」获取客户端专用密码",
		},
		Notes: "若为 @yeah.net 账号，将自动切换为 imap.yeah.net / smtp.yeah.net。",
	},
	{
		ID:                  "tencent-exmail",
		Name:                "腾讯企业邮",
		ShortBadge:          "企邮",
		Domains:             []string{"exmail.qq.com"},
		IMAPHost:            "imap.exmail.qq.com",
		IMAPPort:            993,
		IMAPSecurity:        SecurityImplicitTLS,
		SMTPHost:            "smtp.exmail.qq.com",
		SMTPPort:            465,
		SMTPSecurity:        SecurityImplicitTLS,
		RequiresAppPassword: true,
		DefaultColor:        ColorIndigo,
		AuthGuideTitle:      "腾讯企业邮（支持自定义企业域名）",
		AuthGuideSteps: []string{
			"登录网页版腾讯企业邮或企业微信邮箱",
			"进入「设置」→「客户端设置」或「账号安全」",
			"如开启了微信绑定安全登录，请生成「客户端专用密码」",
		},
	},
	{
		ID:             "aliyun-enterprise",
		Name:           "阿里企业邮 / 阿里云邮箱",
		ShortBadge:     "阿里",
		Domains:        []string{"aliyun.com", "alibaba-inc.com"},
		IMAPHost:       "imap.qiye.aliyun.com",
		IMAPPort:       993,
		IMAPSecurity:   SecurityImplicitTLS,
		SMTPHost:       "smtp.qiye.aliyun.com",
		SMTPPort:       465,
		SMTPSecurity:   SecurityImplicitTLS,
		DefaultColor:   ColorOrange,
		AuthGuideTitle: "阿里企业邮 / 个人阿里云邮箱",
		AuthGuideSteps: []string{
			"个人 @aliyun.com 邮箱自动使用 imap.aliyun.com",
			"企业域名邮箱使用 imap.qiye.aliyun.com / smtp.qiye.aliyun.com",
			"若企业开启了三方客户端安全密码，请在网页端「账户安全」中生成专用密码",
		},
	},
	{
		ID:                  "feishu",
		Name:                "飞书邮箱 / Lark",
		ShortBadge:          "飞书",
		Domains:             []string{"feishu.cn", "larksuite.com"},
		IMAPHost:            "imap.feishu.cn",
		IMAPPort:            993,
		IMAPSecurity:        SecurityImplicitTLS,
		SMTPHost:            "smtp.feishu.cn",
		SMTPPort:            465,
		SMTPSecurity:        SecurityImplicitTLS,
		RequiresAppPassword: true,
		DefaultColor:        ColorTeal,
		AuthGuideTitle:      "飞书邮箱需使用第三方客户端专用密码",
		AuthGuideSteps: []string{
			"打开飞书邮箱 → 右上角「设置」→「第三方邮箱客户端登录」",
			"开启 IMAP/SMTP 访问并点击「获取密码」",
			"海外版 Lark 请在高级设置中改为 imap.larksuite.com / smtp.larksuite.com",
		},
	},
	{
		ID:                  "icloud",
		Name:                "iCloud Mail",
		ShortBadge:          "iCloud",
		Domains:             []string{"icloud.com", "me.com", "mac.com"},
		IMAPHost:            "imap.mail.me.com",
		IMAPPort:            993,
		IMAPSecurity:        SecurityImplicitTLS,
		SMTPHost:            "smtp.mail.me.com",
		SMTPPort:            587,
		SMTPSecurity:        SecurityStartTLS,
		RequiresAppPassword: true,
		DefaultColor:        ColorTeal,
		AuthGuideTitle:      "iCloud 邮箱需要使用 Apple App 专用密码",
		AuthGuideSteps: []string{
			"访问 account.apple.com 登录你的 Apple 账户",
			"进入「登录和安全性」→「App 专用密码」",
			"点击「生成 App 专用密码」，名称填 UniMail 并复制密码",
		},
	},
	{
		ID:                  "gmail",
		Name:                "Gmail",
		ShortBadge:          "Gmail",
		Domains:             []string{"gmail.com", "googlemail.com"},
		IMAPHost:            "imap.gmail.com",
		IMAPPort:            993,
		IMAPSecurity:        SecurityImplicitTLS,
		SMTPHost:            "smtp.gmail.com",
		SMTPPort:            465,
		SMTPSecurity:        SecurityImplicitTLS,
		RequiresAppPassword: true,
		SupportsOAuth:       true,
		DefaultColor:        ColorRed,
		AuthGuideTitle:      "Gmail（已内置 OAuth 2.0 浏览器登录，也支持应用专用密码）",
		AuthGuideSteps: []string{
			"推荐直接选择「OAuth 2.0 浏览器授权」一键安全登录",
			"也可使用应用专用密码：登录 Google 账号并确保开启两步验证",
			"访问 myaccount.google.com/apppasswords 创建 16 位应用密码",
		},
	},
	{
		ID:                  "outlook",
		Name:                "Outlook / Hotmail",
		ShortBadge:          "Outlook",
		Domains:             []string{"outlook.com", "hotmail.com", "live.com", "msn.com"},
		IMAPHost:            "outlook.office365.com",
		IMAPPort:            993,
		IMAPSecurity:        SecurityImplicitTLS,
		SMTPHost:            "smtp.office365.com",
		SMTPPort:            587,
		SMTPSecurity:        SecurityStartTLS,
		RequiresAppPassword: true,
		SupportsOAuth:       true,
		DefaultColor:        ColorBlue,
		AuthGuideTitle:      "Outlook / Microsoft 365（已原生支持 OAuth 2.0 浏览器登录）",
		AuthGuideSteps: []string{
			"推荐直接使用「OAuth 2.0 浏览器授权」（微软个人账号已全面强制 OAuth 2.0）",
			"支持内置 Client ID 一键授权并自动刷新令牌",
		},
		Notes: "UniMail 已内置标准 PKCE + XOAUTH2 协议支持，授权后令牌 AES-256 加密保存于本地凭据库。",
	},
	{
		ID:                  "sina",
		Name:                "新浪邮箱",
		ShortBadge:          "新浪",
		Domains:             []string{"sina.com", "sina.cn", "vip.sina.com"},
		IMAPHost:            "imap.sina.com",
		IMAPPort:            993,
		IMAPSecurity:        SecurityImplicitTLS,
		SMTPHost:            "smtp.sina.com",
		SMTPPort:            465,
		SMTPSecurity:        SecurityImplicitTLS,
		RequiresAppPassword: true,
		DefaultColor:        ColorOrange,
		AuthGuideTitle:      "新浪邮箱需在网页端开启 IMAP 并获取授权码",
		AuthGuideSteps: []string{
			"登录网页版新浪邮箱 → 「设置」→「客户端 pop/imap/smtp」",
			"开启 IMAP4 服务并生成客户端授权码",
		},
	},
	{
		ID:                  "sohu",
		Name:                "搜狐邮箱",
		ShortBadge:          "搜狐",
		Domains:             []string{"sohu.com"},
		IMAPHost:            "imap.sohu.com",
		IMAPPort:            993,
		IMAPSecurity:        SecurityImplicitTLS,
		SMTPHost:            "smtp.sohu.com",
		SMTPPort:            465,
		SMTPSecurity:        SecurityImplicitTLS,
		RequiresAppPassword: true,
		DefaultColor:        ColorOrange,
		AuthGuideTitle:      "搜狐邮箱需开启 IMAP 并使用独立客户端密码",
		AuthGuideSteps: []string{
			"登录网页版搜狐邮箱 → 「选项」→「设置」→「POP3/SMTP/IMAP」",
			"开启 IMAP/SMTP 服务并设置独立密码",
		},
	},
	{
		ID:                  "fastmail",
		Name:                "Fastmail",
		ShortBadge:          "FM",
		Domains:             []string{"fastmail.com", "fastmail.fm"},
		IMAPHost:            "imap.fastmail.com",
		IMAPPort:            993,
		IMAPSecurity:        SecurityImplicitTLS,
		SMTPHost:            "smtp.fastmail.com",
		SMTPPort:            465,
		SMTPSecurity:        SecurityImplicitTLS,
		RequiresAppPassword: true,
		DefaultColor:        ColorIndigo,
		AuthGuideTitle:      "Fastmail 需创建 App Password",
		AuthGuideSteps: []string{
			"打开 Fastmail Settings → Privacy & Security → Integrations",
			"点击 New App Password，勾选 Mail (IMAP/SMTP) 并复制密码",
		},
	},
	{
		ID:                  "zoho",
		Name:                "Zoho Mail",
		ShortBadge:          "Zoho",
		Domains:             []string{"zoho.com", "zohomail.com", "zohomail.cn"},
		IMAPHost:            "imappro.zoho.com",
		IMAPPort:            993,
		IMAPSecurity:        SecurityImplicitTLS,
		SMTPHost:            "smtppro.zoho.com",
		SMTPPort:            465,
		SMTPSecurity:        SecurityImplicitTLS,
		RequiresAppPassword: true,
		DefaultColor:        ColorPurple,
		AuthGuideTitle:      "Zoho Mail（中国区请使用 imap.zoho.com.cn）",
		AuthGuideSteps: []string{
			"在 Zoho Mail 设置中开启 IMAP Access",
			"如已开启双因素认证，请在 Zoho Accounts 安全设置中生成应用密码",
		},
	},
	{
		ID:             "custom",
		Name:           "通用 IMAP / SMTP",
		ShortBadge:     "IMAP",
		Domains:        []string{},
		IMAPHost:       "",
		IMAPPort:       993,
		IMAPSecurity:   SecurityImplicitTLS,
		SMTPHost:       "",
		SMTPPort:       465,
		SMTPSecurity:   SecurityImplicitTLS,
		DefaultColor:   ColorPurple,
		AuthGuideTitle: "支持任意自建邮局、高校邮箱或企业域名邮箱",
		AuthGuideSteps: []string{
			"输入完整邮箱地址后，UniMail 会自动推测常见服务器地址",
			"你可在下方展开「服务器配置」按需修改 IMAP/SMTP 地址、端口与加密方式",
			"若遇到国内邮局提示客户端不安全，可勾选「发送 IMAP ID 声明」",
		},
	},
}

func PresetByID(id string) ProviderPreset {
	for _, p := range ProviderPresets {
		if p.ID == id {
			return p
		}
	}
	return ProviderPresets[len(ProviderPresets)-1]
}

type DetectedProvider struct {
	Preset   ProviderPreset `json:"preset"`
	IMAPHost string         `json:"imapHost"`
	SMTPHost string         `json:"smtpHost"`
}

func DetectProvider(email string) DetectedProvider {
	lower := strings.ToLower(strings.TrimSpace(email))
	idx := strings.LastIndex(lower, "@")
	if idx < 0 || idx == len(lower)-1 {
		c := PresetByID("custom")
		return DetectedProvider{Preset: c}
	}
	domain := lower[idx+1:]
	switch domain {
	case "yeah.net":
		return DetectedProvider{Preset: PresetByID("netease-126"), IMAPHost: "imap.yeah.net", SMTPHost: "smtp.yeah.net"}
	case "aliyun.com":
		return DetectedProvider{Preset: PresetByID("aliyun-enterprise"), IMAPHost: "imap.aliyun.com", SMTPHost: "smtp.aliyun.com"}
	case "larksuite.com":
		return DetectedProvider{Preset: PresetByID("feishu"), IMAPHost: "imap.larksuite.com", SMTPHost: "smtp.larksuite.com"}
	case "zohomail.cn":
		return DetectedProvider{Preset: PresetByID("zoho"), IMAPHost: "imap.zoho.com.cn", SMTPHost: "smtp.zoho.com.cn"}
	case "vip.163.com":
		return DetectedProvider{Preset: PresetByID("netease-163"), IMAPHost: "imap.vip.163.com", SMTPHost: "smtp.vip.163.com"}
	case "vip.126.com":
		return DetectedProvider{Preset: PresetByID("netease-126"), IMAPHost: "imap.vip.126.com", SMTPHost: "smtp.vip.126.com"}
	case "188.com":
		return DetectedProvider{Preset: PresetByID("netease-163"), IMAPHost: "imap.188.com", SMTPHost: "smtp.188.com"}
	}
	for _, p := range ProviderPresets {
		for _, d := range p.Domains {
			if d == domain {
				return DetectedProvider{Preset: p, IMAPHost: p.IMAPHost, SMTPHost: p.SMTPHost}
			}
		}
	}
	c := PresetByID("custom")
	return DetectedProvider{Preset: c, IMAPHost: "imap." + domain, SMTPHost: "smtp." + domain}
}

func BuiltInTemplates() []MailTemplate {
	now := time.Now()
	return []MailTemplate{
		{
			ID:        "10000000-0000-0000-0000-000000000001",
			Name:      "工作周报汇报",
			Category:  "工作沟通",
			Subject:   "【周报】{{发件人}} - {{日期}} 本周工作进展与下周计划",
			Body:      "各位好：\n\n以下为 {{日期}} 本周工作总结与下周计划，请查收：\n\n一、本周核心完成\n1. \n2. \n\n二、进行中与下周计划\n1. \n2. \n\n三、风险与需要协助\n- 暂无 / 请在此补充\n\n此致\n{{发件人}}",
			IsBuiltIn: true,
			CreatedAt: now,
			UpdatedAt: now,
		},
		{
			ID:        "10000000-0000-0000-0000-000000000002",
			Name:      "会议纪要与待办",
			Category:  "工作沟通",
			Subject:   "【会议纪要】{{项目名}} 对齐会 - {{日期}}",
			Body:      "各位参会同事：\n\n感谢今天参加讨论，以下是本次会议核心结论与行动项：\n\n【会议时间】{{日期}}\n【核心结论】\n1. \n2. \n\n【行动项（Action Items）】\n- [ ] 负责人：___ | 事项：___ | 截止日期：___\n- [ ] 负责人：___ | 事项：___ | 截止日期：___\n\n如有遗漏或补充，欢迎直接回复本邮件。\n\nBest regards,\n{{发件人}}",
			IsBuiltIn: true,
			CreatedAt: now,
			UpdatedAt: now,
		},
		{
			ID:        "10000000-0000-0000-0000-000000000003",
			Name:      "商务合作跟进",
			Category:  "商务合作",
			Subject:   "关于 {{项目名}} 合作方案沟通与后续安排",
			Body:      "{{收件人}} 您好：\n\n非常感谢此前愉快的沟通！附件/下文为您整理的 {{项目名}} 合作方案与报价说明，供您内部评估参考：\n\n- 合作亮点：\n- 预计排期：\n\n不知您本周哪天方便，我们可以约 20 分钟线上会议进一步确认细节？期待您的回复！\n\n祝商祺\n{{发件人}}",
			IsBuiltIn: true,
			CreatedAt: now,
			UpdatedAt: now,
		},
		{
			ID:        "10000000-0000-0000-0000-000000000004",
			Name:      "请假 / 调休申请",
			Category:  "行政办公",
			Subject:   "【请假申请】{{发件人}} - {{日期}}",
			Body:      "主管您好：\n\n因个人事宜，现申请休假/调休，具体安排如下：\n\n- 请假类型：年假 / 调休 / 事假\n- 起止时间：____年__月__日 至 ____年__月__日（共 __ 天）\n- 工作交接：期间常规事项已同步交接给 ____，紧急事务可通过手机/微信联系。\n\n望批准，感谢！\n\n{{发件人}}",
			IsBuiltIn: true,
			CreatedAt: now,
			UpdatedAt: now,
		},
		{
			ID:        "10000000-0000-0000-0000-000000000005",
			Name:      "面试邀约 / 感谢跟进",
			Category:  "求职招聘",
			Subject:   "感谢安排面试与后续沟通 - {{发件人}}",
			Body:      "{{收件人}} 您好：\n\n非常感谢今天抽出宝贵时间与我交流，通过本次沟通我对贵团队的业务方向与技术文化有了更深入的了解，也更加期待有机会加入团队贡献价值。\n\n如后续需要补充作品集、代码或任何资料，请随时告知。祝您工作顺利！\n\n此致\n{{发件人}}",
			IsBuiltIn: true,
			CreatedAt: now,
			UpdatedAt: now,
		},
		{
			ID:        "10000000-0000-0000-0000-000000000006",
			Name:      "English Follow-Up",
			Category:  "English",
			Subject:   "Quick Follow-Up: {{项目名}}",
			Body:      "Hi {{收件人}},\n\nHope your week is going well. I'm writing to briefly follow up on {{项目名}} and check if you need any additional details from our side.\n\nPlease let me know a convenient time to connect if you'd like to walk through the next steps together.\n\nBest regards,\n{{发件人}}",
			IsBuiltIn: true,
			CreatedAt: now,
			UpdatedAt: now,
		},
	}
}
