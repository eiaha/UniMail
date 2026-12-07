package models

import (
	"fmt"
	"path/filepath"
	"strings"
	"time"
	"unicode"
)

const (
	AppVersion = "3.8.5"
	AppBuild   = 38
)

type SecurityMode string

const (
	SecurityImplicitTLS SecurityMode = "implicitTLS"
	SecurityStartTLS    SecurityMode = "startTLS"
	SecurityPlain       SecurityMode = "plain"
)

type AuthMethod string

const (
	AuthPassword AuthMethod = "password"
	AuthOAuth2   AuthMethod = "oauth2"
)

type AccountColor string

const (
	ColorBlue   AccountColor = "blue"
	ColorRed    AccountColor = "red"
	ColorGreen  AccountColor = "green"
	ColorOrange AccountColor = "orange"
	ColorPurple AccountColor = "purple"
	ColorTeal   AccountColor = "teal"
	ColorIndigo AccountColor = "indigo"
	ColorPink   AccountColor = "pink"
)

type FolderRole string

const (
	RoleInbox   FolderRole = "inbox"
	RoleSent    FolderRole = "sent"
	RoleDrafts  FolderRole = "drafts"
	RoleTrash   FolderRole = "trash"
	RoleJunk    FolderRole = "junk"
	RoleArchive FolderRole = "archive"
	RoleAllMail FolderRole = "allMail"
	RoleCustom  FolderRole = "custom"
)

type EmailAddress struct {
	Name    string `json:"name"`
	Address string `json:"address"`
}

func (e EmailAddress) DisplayName() string {
	n := strings.TrimSpace(e.Name)
	if n != "" {
		return n
	}
	return e.Address
}

func (e EmailAddress) Initials() string {
	src := strings.TrimSpace(e.Name)
	if src == "" {
		src = strings.TrimSpace(e.Address)
	}
	if src == "" {
		return "?"
	}
	runes := []rune(src)
	if len(runes) == 0 {
		return "?"
	}
	if runes[0] > 127 {
		return string(runes[0])
	}
	parts := strings.FieldsFunc(src, func(r rune) bool {
		return unicode.IsSpace(r) || r == '.' || r == '_' || r == '-' || r == '@'
	})
	if len(parts) >= 2 && len([]rune(parts[0])) > 0 && len([]rune(parts[1])) > 0 {
		return strings.ToUpper(string([]rune(parts[0])[0]) + string([]rune(parts[1])[0]))
	}
	return strings.ToUpper(string(runes[0]))
}

type MailAccount struct {
	ID             string       `json:"id"`
	DisplayName    string       `json:"displayName"`
	EmailAddress   string       `json:"emailAddress"`
	ProviderID     string       `json:"providerId"`
	IMAPHost       string       `json:"imapHost"`
	IMAPPort       int          `json:"imapPort"`
	IMAPSecurity   SecurityMode `json:"imapSecurity"`
	SMTPHost       string       `json:"smtpHost"`
	SMTPPort       int          `json:"smtpPort"`
	SMTPSecurity   SecurityMode `json:"smtpSecurity"`
	AuthMethod     AuthMethod   `json:"authMethod"`
	OAuthProvider  string       `json:"oauthProvider,omitempty"`
	OAuthClientID  string       `json:"oauthClientId,omitempty"`
	RequiresIMAPID bool         `json:"requiresIMAPID"`
	Signature      string       `json:"signature"`
	Color          AccountColor `json:"color"`
	IsEnabled      bool         `json:"isEnabled"`
	IsDemo         bool         `json:"isDemo"`
	LastSyncDate   *time.Time   `json:"lastSyncDate,omitempty"`
	LastError      string       `json:"lastError,omitempty"`
}

type MailFolder struct {
	ID          string     `json:"id"`
	AccountID   string     `json:"accountId"`
	IMAPName    string     `json:"imapName"`
	DisplayName string     `json:"displayName"`
	Role        FolderRole `json:"role"`
	UnreadCount int        `json:"unreadCount"`
	TotalCount  int        `json:"totalCount"`
}

type MailAttachment struct {
	ID        string `json:"id"`
	MessageID string `json:"messageId"`
	Filename  string `json:"filename"`
	MIMEType  string `json:"mimeType"`
	Size      int    `json:"size"`
	ContentID string `json:"contentId,omitempty"`
	IsInline  bool   `json:"isInline"`
	DataB64   string `json:"dataBase64,omitempty"`
	RawData   []byte `json:"-"`
}

type OutgoingAttachment struct {
	Filename  string `json:"filename"`
	MIMEType  string `json:"mimeType"`
	DataB64   string `json:"dataBase64,omitempty"`
	RawData   []byte `json:"-"`
	ContentID string `json:"contentId,omitempty"`
	IsInline  bool   `json:"isInline"`
}

type SmartHighlightKind string

const (
	HighlightVerificationCode SmartHighlightKind = "verificationCode"
	HighlightTrackingNumber   SmartHighlightKind = "trackingNumber"
	HighlightAmount           SmartHighlightKind = "amount"
)

type SmartHighlight struct {
	ID        string             `json:"id"`
	Kind      SmartHighlightKind `json:"kind"`
	Label     string             `json:"label"`
	CopyValue string             `json:"copyValue"`
}

type MailMessage struct {
	ID              string           `json:"id"`
	AccountID       string           `json:"accountId"`
	FolderID        string           `json:"folderId"`
	FolderRole      FolderRole       `json:"folderRole"`
	UID             uint32           `json:"uid"`
	MessageIDHeader string           `json:"messageIdHeader,omitempty"`
	InReplyTo       string           `json:"inReplyTo,omitempty"`
	References      string           `json:"references,omitempty"`
	Subject         string           `json:"subject"`
	From            EmailAddress     `json:"from"`
	To              []EmailAddress   `json:"to"`
	Cc              []EmailAddress   `json:"cc"`
	Bcc             []EmailAddress   `json:"bcc,omitempty"`
	Date            time.Time        `json:"date"`
	Snippet         string           `json:"snippet"`
	TextBody        string           `json:"textBody,omitempty"`
	HTMLBody        string           `json:"htmlBody,omitempty"`
	IsRead          bool             `json:"isRead"`
	IsStarred       bool             `json:"isStarred"`
	HasAttachments  bool             `json:"hasAttachments"`
	IsBodyLoaded    bool             `json:"isBodyLoaded"`
	Size            int              `json:"size"`
	Label           string           `json:"label,omitempty"`
	Note            string           `json:"note,omitempty"`
	SnoozeUntil     *time.Time       `json:"snoozeUntil,omitempty"`
	Attachments     []MailAttachment `json:"attachments,omitempty"`
	Highlights      []SmartHighlight `json:"highlights,omitempty"`
}

type MailRuleField string

const (
	RuleFieldAny     MailRuleField = "any"
	RuleFieldFrom    MailRuleField = "from"
	RuleFieldSubject MailRuleField = "subject"
	RuleFieldBody    MailRuleField = "body"
)

type MailRuleAction string

const (
	RuleActionMarkRead     MailRuleAction = "mark_read"
	RuleActionStar         MailRuleAction = "star"
	RuleActionArchive      MailRuleAction = "archive"
	RuleActionMoveToFolder MailRuleAction = "move_to_folder"
	RuleActionDelete       MailRuleAction = "delete"
)

type MailRule struct {
	ID             string         `json:"id"`
	Name           string         `json:"name"`
	IsEnabled      bool           `json:"isEnabled"`
	AccountID      string         `json:"accountId,omitempty"`
	MatchField     MailRuleField  `json:"matchField"`
	MatchKeyword   string         `json:"matchKeyword"`
	Action         MailRuleAction `json:"action"`
	TargetFolderID string         `json:"targetFolderId,omitempty"`
	CreatedAt      time.Time      `json:"createdAt"`
}

func (r MailRule) Matches(msg MailMessage) bool {
	if !r.IsEnabled {
		return false
	}
	if r.AccountID != "" && r.AccountID != msg.AccountID {
		return false
	}
	raw := strings.NewReplacer("，", ",", "；", ",", ";", ",").Replace(r.MatchKeyword)
	parts := strings.Split(raw, ",")
	var keywords []string
	for _, p := range parts {
		t := strings.TrimSpace(p)
		if t != "" {
			keywords = append(keywords, strings.ToLower(t))
		}
	}
	if len(keywords) == 0 {
		return false
	}
	senderHay := strings.ToLower(msg.From.Name + " " + msg.From.Address)
	subjHay := strings.ToLower(msg.Subject)
	bodyHay := strings.ToLower(msg.Snippet + " " + msg.TextBody)

	var haystack string
	switch r.MatchField {
	case RuleFieldFrom:
		haystack = senderHay
	case RuleFieldSubject:
		haystack = subjHay
	case RuleFieldBody:
		haystack = bodyHay
	default:
		haystack = senderHay + "\n" + subjHay + "\n" + bodyHay
	}
	for _, kw := range keywords {
		if strings.Contains(haystack, kw) {
			return true
		}
	}
	return false
}

type MailTemplate struct {
	ID        string    `json:"id"`
	Name      string    `json:"name"`
	Category  string    `json:"category"`
	Subject   string    `json:"subject"`
	Body      string    `json:"body"`
	IsBuiltIn bool      `json:"isBuiltIn"`
	CreatedAt time.Time `json:"createdAt"`
	UpdatedAt time.Time `json:"updatedAt"`
}

func (t MailTemplate) Render(senderName, recipientName string, extra map[string]string) (string, string) {
	today := time.Now().Format("2006年1月2日")
	vars := map[string]string{
		"日期":   today,
		"date": today,
		"发件人":  senderName,
		"sender": senderName,
	}
	if strings.TrimSpace(recipientName) != "" {
		vars["收件人"] = recipientName
		vars["recipient"] = recipientName
	}
	for k, v := range extra {
		vars[k] = v
	}
	apply := func(in string) string {
		out := in
		for k, v := range vars {
			out = strings.ReplaceAll(out, "{{"+k+"}}", v)
		}
		return out
	}
	return apply(t.Subject), apply(t.Body)
}

type AttachmentCatalogItem struct {
	ID             string    `json:"id"`
	MessageID      string    `json:"messageId"`
	AccountID      string    `json:"accountId"`
	Filename       string    `json:"filename"`
	MIMEType       string    `json:"mimeType"`
	Size           int       `json:"size"`
	Category       string    `json:"category"`
	MessageSubject string    `json:"messageSubject"`
	SenderName     string    `json:"senderName"`
	SenderAddress  string    `json:"senderAddress"`
	MessageDate    time.Time `json:"messageDate"`
}

func ClassifyAttachment(filename, mimeType string) string {
	mime := strings.ToLower(mimeType)
	ext := strings.ToLower(strings.TrimPrefix(filepath.Ext(filename), "."))
	switch {
	case strings.HasPrefix(mime, "image/") || containsStr([]string{"png", "jpg", "jpeg", "gif", "webp", "heic", "bmp", "svg"}, ext):
		return "图片"
	case strings.Contains(mime, "pdf") || strings.Contains(mime, "word") || strings.Contains(mime, "excel") ||
		strings.Contains(mime, "spreadsheet") || strings.Contains(mime, "presentation") || strings.Contains(mime, "powerpoint") ||
		strings.HasPrefix(mime, "text/") || containsStr([]string{"pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "csv", "txt", "md", "rtf"}, ext):
		return "文档"
	case strings.Contains(mime, "zip") || strings.Contains(mime, "tar") || strings.Contains(mime, "rar") ||
		strings.Contains(mime, "7z") || strings.Contains(mime, "gzip") || containsStr([]string{"zip", "rar", "7z", "tar", "gz", "tgz", "exe", "msi"}, ext):
		return "压缩包"
	default:
		return "其他"
	}
}

func containsStr(slice []string, item string) bool {
	for _, s := range slice {
		if s == item {
			return true
		}
	}
	return false
}

type ContactSummary struct {
	Address       string    `json:"address"`
	Name          string    `json:"name"`
	MessageCount  int       `json:"messageCount"`
	LastMessageAt time.Time `json:"lastMessageAt"`
	AccountIDs    []string  `json:"accountIds"`
	IsVIP         bool      `json:"isVip"`
}

type AppPreferences struct {
	Language             string `json:"language"`            // system | zh-Hans | en | ja
	Appearance           string `json:"appearance"`          // system | light | dark
	VisualVibe           string `json:"visualVibe"`          // swiss | aurora | warmPaper | cyberMono | inkBamboo | sakuraCream | amberSunset | oceanMidnight
	ListDensity          string `json:"listDensity"`         // compact | comfortable | spacious
	ListPreviewLines     int    `json:"listPreviewLines"`    // 0..3
	ListTitleFirst       string `json:"listTitleFirst"`      // sender | subject
	ListDateGrouping     bool   `json:"listDateGrouping"`
	ListConversationFold bool   `json:"listConversationFold"`
	ShowListAvatars      bool   `json:"showListAvatars"`
	ShowListHighlights   bool   `json:"showListHighlights"`
	ShowAccountBadges    bool   `json:"showAccountBadges"`
	AutoMarkReadDelay    int    `json:"autoMarkReadDelay"`   // 0, 2, 5, -1(manual)
	AutoSyncInterval     int    `json:"autoSyncInterval"`    // 0, 1, 3, 5, 15 (minutes)
	UndoSendDelay        int    `json:"undoSendDelay"`       // 0, 5, 10 (seconds)
	BlockTrackers        bool   `json:"blockTrackers"`
	BlockRemoteImages    bool   `json:"blockRemoteImages"`
	CloseToTray          bool   `json:"closeToTray"`
	AutoStart            bool   `json:"autoStart"`
	LockOnLaunch         bool   `json:"lockOnLaunch"`
	PrivacyPINHash       string `json:"privacyPinHash,omitempty"`
}

func DefaultPreferences() AppPreferences {
	return AppPreferences{
		Language:             "system",
		Appearance:           "system",
		VisualVibe:           "swiss",
		ListDensity:          "comfortable",
		ListPreviewLines:     1,
		ListTitleFirst:       "sender",
		ListDateGrouping:     true,
		ListConversationFold: false,
		ShowListAvatars:      false,
		ShowListHighlights:   false,
		ShowAccountBadges:    true,
		AutoMarkReadDelay:    2,
		AutoSyncInterval:     3,
		UndoSendDelay:        5,
		BlockTrackers:        true,
		BlockRemoteImages:    false,
		CloseToTray:          true,
		AutoStart:            false,
		LockOnLaunch:         false,
	}
}

type SendEmailRequest struct {
	AccountID        string               `json:"accountId"`
	To               []EmailAddress       `json:"to"`
	Cc               []EmailAddress       `json:"cc"`
	Bcc              []EmailAddress       `json:"bcc"`
	Subject          string               `json:"subject"`
	TextBody         string               `json:"textBody"`
	HTMLBody         string               `json:"htmlBody"`
	InReplyTo        string               `json:"inReplyTo,omitempty"`
	References       string               `json:"references,omitempty"`
	Attachments      []OutgoingAttachment `json:"attachments,omitempty"`
	DraftMessageID   string               `json:"draftMessageId,omitempty"`
}

type StorageStatus struct {
	ActiveDir       string   `json:"activeDir"`
	DefaultDir      string   `json:"defaultDir"`
	OneDriveDir     string   `json:"oneDriveDir,omitempty"`
	DatabaseSizeKB  int64    `json:"databaseSizeKB"`
	MessageCount    int      `json:"messageCount"`
	AccountCount    int      `json:"accountCount"`
	AttachmentCount int      `json:"attachmentCount"`
	Backups         []string `json:"backups"`
}

type MCPInfo struct {
	BinaryPath   string `json:"binaryPath"`
	BinaryExists bool   `json:"binaryExists"`
	ConfigJSON   string `json:"configJson"`
	ToolCount    int    `json:"toolCount"`
}

type OAuthTokenBundle struct {
	AccessToken  string    `json:"accessToken"`
	RefreshToken string    `json:"refreshToken"`
	ExpiresAt    time.Time `json:"expiresAt"`
	Scope        string    `json:"scope,omitempty"`
	TokenType    string    `json:"tokenType,omitempty"`
	ClientID     string    `json:"clientId,omitempty"`
	ClientSecret string    `json:"clientSecret,omitempty"`
	ProviderID   string    `json:"providerId,omitempty"`
	Email        string    `json:"email,omitempty"`
}

func (b OAuthTokenBundle) IsExpired() bool {
	if b.ExpiresAt.IsZero() {
		return false
	}
	return time.Now().Add(2 * time.Minute).After(b.ExpiresAt)
}

func FormatByteSize(size int) string {
	if size < 1024 {
		return fmt.Sprintf("%d B", size)
	}
	if size < 1024*1024 {
		return fmt.Sprintf("%.1f KB", float64(size)/1024.0)
	}
	return fmt.Sprintf("%.1f MB", float64(size)/(1024.0*1024.0))
}
