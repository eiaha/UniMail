package models

import (
	"fmt"
	"path/filepath"
	"regexp"
	"strings"
	"time"
	"unicode"
)

const (
	AppVersion = "4.2.0"
	AppBuild   = 48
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

// EmailLocalPart returns the local part of EmailAddress before '@'.
func (a MailAccount) EmailLocalPart() string {
	trimmed := strings.TrimSpace(a.EmailAddress)
	if at := strings.IndexByte(trimmed, '@'); at > 0 {
		return trimmed[:at]
	}
	return trimmed
}

// PreferredSignOffName returns a human-friendly sign-off name (#08), avoiding raw email addresses.
func PreferredSignOffName(acc MailAccount) string {
	trimmed := strings.TrimSpace(acc.DisplayName)
	if trimmed != "" && !strings.Contains(trimmed, "@") {
		return trimmed
	}
	return acc.EmailLocalPart()
}

// FormattedSenderIdentity formats sender identity without duplicating addr <addr> (#08).
func FormattedSenderIdentity(acc MailAccount) string {
	name := strings.TrimSpace(acc.DisplayName)
	addr := strings.TrimSpace(acc.EmailAddress)
	if name == "" || strings.EqualFold(name, addr) {
		return addr
	}
	return fmt.Sprintf("%s <%s>", name, addr)
}

// DisambiguateAccounts produces consistent disambiguated labels across accounts (#10).
// When two accounts share the same displayName (e.g. two "Gmail" accounts), appends the email local part
// (or full email address if local parts also collide).
func DisambiguateAccounts(accounts []MailAccount) map[string]string {
	nameCounts := make(map[string]int, len(accounts))
	localCounts := make(map[string]int, len(accounts))
	for _, acc := range accounts {
		normName := strings.ToLower(strings.TrimSpace(acc.DisplayName))
		nameCounts[normName]++
		localKey := normName + "::" + strings.ToLower(acc.EmailLocalPart())
		localCounts[localKey]++
	}
	result := make(map[string]string, len(accounts))
	for _, acc := range accounts {
		trimmedName := strings.TrimSpace(acc.DisplayName)
		normName := strings.ToLower(trimmedName)
		trimmedAddr := strings.TrimSpace(acc.EmailAddress)
		if trimmedName == "" || strings.EqualFold(trimmedName, trimmedAddr) {
			result[acc.ID] = trimmedAddr
		} else if nameCounts[normName] > 1 {
			localKey := normName + "::" + strings.ToLower(acc.EmailLocalPart())
			if localCounts[localKey] > 1 {
				result[acc.ID] = fmt.Sprintf("%s (%s)", trimmedName, trimmedAddr)
			} else {
				result[acc.ID] = fmt.Sprintf("%s (%s)", trimmedName, acc.EmailLocalPart())
			}
		} else {
			result[acc.ID] = trimmedName
		}
	}
	return result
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
	HighlightVerificationCode SmartHighlightKind = "otp"
	HighlightTrackingNumber   SmartHighlightKind = "tracking"
	HighlightTicketNumber     SmartHighlightKind = "ticket"
	HighlightReceiptNumber    SmartHighlightKind = "receipt"
	HighlightAmount           SmartHighlightKind = "amount"
)

type SmartHighlight struct {
	ID           string             `json:"id"`
	Kind         SmartHighlightKind `json:"kind"`
	Label        string             `json:"label"`
	CopyValue    string             `json:"copyValue"`
	IsSearchable bool               `json:"isSearchable"`
}

type CalendarInviteInfo struct {
	Summary   string     `json:"summary"`
	StartDate *time.Time `json:"startDate,omitempty"`
	EndDate   *time.Time `json:"endDate,omitempty"`
	IsAllDay  bool       `json:"isAllDay"`
	Location  string     `json:"location,omitempty"`
	Organizer string     `json:"organizer,omitempty"`
	RawICS    string     `json:"rawIcs,omitempty"`
}

type UnsubscribeTarget struct {
	URL         string `json:"url"`
	IsMailto    bool   `json:"isMailto"`
	HostDisplay string `json:"hostDisplay"`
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
	ThreadCount     int              `json:"threadCount,omitempty"`
}

// --- Mail Rules (#01 MatchMode & Read-Only Preview) ---

type MailRuleField string

const (
	RuleFieldAny     MailRuleField = "any"
	RuleFieldFrom    MailRuleField = "from"
	RuleFieldSubject MailRuleField = "subject"
	RuleFieldBody    MailRuleField = "body"
)

type MailRuleMatchMode string

const (
	RuleMatchAny MailRuleMatchMode = "any"
	RuleMatchAll MailRuleMatchMode = "all"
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
	ID             string            `json:"id"`
	Name           string            `json:"name"`
	IsEnabled      bool              `json:"isEnabled"`
	AccountID      string            `json:"accountId,omitempty"`
	MatchField     MailRuleField     `json:"matchField"`
	MatchMode      MailRuleMatchMode `json:"matchMode"`
	MatchKeyword   string            `json:"matchKeyword"`
	Action         MailRuleAction    `json:"action"`
	TargetFolderID string            `json:"targetFolderId,omitempty"`
	CreatedAt      time.Time         `json:"createdAt"`
}

type RulePreviewResult struct {
	MatchCount        int               `json:"matchCount"`
	MatchMode         MailRuleMatchMode `json:"matchMode"`
	Keywords          []string          `json:"keywords"`
	MatchedAccountIDs []string          `json:"matchedAccountIds"`
	SampleMessages    []MailMessage     `json:"sampleMessages"`
}

func NormalizeRuleMatchMode(mode MailRuleMatchMode) MailRuleMatchMode {
	if strings.EqualFold(strings.TrimSpace(string(mode)), string(RuleMatchAll)) {
		return RuleMatchAll
	}
	return RuleMatchAny
}

func ParseRuleKeywords(keyword string) []string {
	raw := strings.NewReplacer("，", ",", "；", ",", ";", ",").Replace(keyword)
	parts := strings.Split(raw, ",")
	out := make([]string, 0, len(parts))
	for _, p := range parts {
		t := strings.TrimSpace(p)
		if t != "" {
			out = append(out, t)
		}
	}
	return out
}

func RuleMatches(r MailRule, msg MailMessage, ignoreEnabled bool) bool {
	if !ignoreEnabled && !r.IsEnabled {
		return false
	}
	if r.AccountID != "" && r.AccountID != msg.AccountID {
		return false
	}
	keywords := ParseRuleKeywords(r.MatchKeyword)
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

	mode := NormalizeRuleMatchMode(r.MatchMode)
	if mode == RuleMatchAll {
		for _, kw := range keywords {
			if !strings.Contains(haystack, strings.ToLower(kw)) {
				return false
			}
		}
		return true
	}
	for _, kw := range keywords {
		if strings.Contains(haystack, strings.ToLower(kw)) {
			return true
		}
	}
	return false
}

func (r MailRule) Matches(msg MailMessage) bool {
	return RuleMatches(r, msg, false)
}

// --- Mail Templates (#05, #06, #08) ---

type MailTemplate struct {
	ID                string    `json:"id"`
	Name              string    `json:"name"`
	Category          string    `json:"category"`
	Subject           string    `json:"subject"`
	Body              string    `json:"body"`
	IsBuiltIn         bool      `json:"isBuiltIn"`
	DefaultAccountID  string    `json:"defaultAccountId,omitempty"`
	DefaultSenderName string    `json:"defaultSenderName,omitempty"`
	Placeholders      []string  `json:"placeholders,omitempty"`
	SampleSubject     string    `json:"sampleSubject,omitempty"`
	SampleBody        string    `json:"sampleBody,omitempty"`
	CreatedAt         time.Time `json:"createdAt"`
	UpdatedAt         time.Time `json:"updatedAt"`
}

var templatePlaceholderRe = regexp.MustCompile(`\{\{\s*([^{}\r\n]+?)\s*\}\}`)

// ExtractTemplatePlaceholders extracts ordered, deduplicated {{variable}} names across texts (#05).
func ExtractTemplatePlaceholders(texts ...string) []string {
	ordered := []string{}
	seen := make(map[string]bool)
	for _, text := range texts {
		matches := templatePlaceholderRe.FindAllStringSubmatch(text, -1)
		for _, m := range matches {
			if len(m) < 2 {
				continue
			}
			key := strings.TrimSpace(m[1])
			if key != "" && !seen[key] {
				seen[key] = true
				ordered = append(ordered, key)
			}
		}
	}
	return ordered
}

// ApplyTemplateVariables replaces {{key}} occurrences in text for non-empty values in vars (#05).
func ApplyTemplateVariables(vars map[string]string, text string) string {
	if len(vars) == 0 || !strings.Contains(text, "{{") {
		return text
	}
	return templatePlaceholderRe.ReplaceAllStringFunc(text, func(match string) string {
		sub := templatePlaceholderRe.FindStringSubmatch(match)
		if len(sub) < 2 {
			return match
		}
		key := strings.TrimSpace(sub[1])
		if val, ok := vars[key]; ok && val != "" {
			return val
		}
		return match
	})
}

func (t MailTemplate) Render(senderName, recipientName string, extra map[string]string) (string, string) {
	today := time.Now().Format("2006年1月2日")
	effectiveSender := strings.TrimSpace(t.DefaultSenderName)
	if effectiveSender == "" {
		effectiveSender = strings.TrimSpace(senderName)
	}
	vars := map[string]string{
		"日期":     today,
		"date":   today,
		"发件人":    effectiveSender,
		"sender": effectiveSender,
	}
	if strings.TrimSpace(recipientName) != "" {
		vars["收件人"] = strings.TrimSpace(recipientName)
		vars["recipient"] = strings.TrimSpace(recipientName)
	}
	for k, v := range extra {
		if strings.TrimSpace(v) != "" {
			vars[k] = v
		}
	}
	return ApplyTemplateVariables(vars, t.Subject), ApplyTemplateVariables(vars, t.Body)
}

// SamplePreviewTemplate renders realistic sample values for read-only template preview (#06).
func SamplePreviewTemplate(tpl MailTemplate, fallbackSender string) (string, string) {
	sender := strings.TrimSpace(tpl.DefaultSenderName)
	if sender == "" {
		sender = strings.TrimSpace(fallbackSender)
	}
	if sender == "" {
		sender = "Alex"
	}
	sampleExtras := map[string]string{
		"项目名":     "Q4 战略合作项目",
		"project": "Q4 Partnership",
		"客户姓名":    "张总",
		"对方姓名":    "张总",
	}
	builtIns := map[string]bool{
		"日期": true, "date": true,
		"发件人": true, "sender": true,
		"收件人": true, "recipient": true,
	}
	for _, key := range ExtractTemplatePlaceholders(tpl.Subject, tpl.Body) {
		if _, exists := sampleExtras[key]; !exists && !builtIns[key] {
			sampleExtras[key] = "示例" + key
		}
	}
	return tpl.Render(sender, "张总", sampleExtras)
}

// --- Attachments Catalog (#02, #03) ---

type AttachmentCatalogItem struct {
	ID                 string    `json:"id"`
	MessageID          string    `json:"messageId"`
	AccountID          string    `json:"accountId"`
	Filename           string    `json:"filename"`
	MIMEType           string    `json:"mimeType"`
	Size               int       `json:"size"`
	Category           string    `json:"category"`
	MessageSubject     string    `json:"messageSubject"`
	SenderName         string    `json:"senderName"`
	SenderAddress      string    `json:"senderAddress"`
	MessageDate        time.Time `json:"messageDate"`
	ContentFingerprint string    `json:"contentFingerprint"`
}

type AttachmentCatalogResult struct {
	Items              []AttachmentCatalogItem `json:"items"`
	TotalCachedInScope int                     `json:"totalCachedInScope"`
}

func ClassifyAttachment(filename, mimeType string) string {
	mime := strings.ToLower(mimeType)
	ext := strings.ToLower(strings.TrimPrefix(filepath.Ext(filename), "."))
	switch {
	case strings.HasPrefix(mime, "image/") || containsStr([]string{"png", "jpg", "jpeg", "gif", "webp", "heic", "bmp", "svg"}, ext):
		return "图片"
	case strings.Contains(mime, "pdf") || strings.Contains(mime, "word") || strings.Contains(mime, "excel") ||
		strings.Contains(mime, "spreadsheet") || strings.Contains(mime, "presentation") || strings.Contains(mime, "powerpoint") ||
		strings.HasPrefix(mime, "text/") || containsStr([]string{"pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "csv", "txt", "md", "rtf", "pages", "numbers", "key"}, ext):
		return "文档"
	case strings.Contains(mime, "zip") || strings.Contains(mime, "tar") || strings.Contains(mime, "rar") ||
		strings.Contains(mime, "7z") || strings.Contains(mime, "gzip") || containsStr([]string{"zip", "rar", "7z", "tar", "gz", "tgz", "exe", "msi", "dmg", "pkg", "apk"}, ext):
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

// --- Contacts, Saved Searches & Scheduled Sends ---

type ContactSummary struct {
	ID            string     `json:"id"`
	Address       string     `json:"address"`
	Name          string     `json:"name"`
	GroupName     string     `json:"groupName"`
	Note          string     `json:"note,omitempty"`
	MessageCount  int        `json:"messageCount"`
	LastMessageAt *time.Time `json:"lastMessageAt,omitempty"`
	AccountIDs    []string   `json:"accountIds"`
	IsVIP         bool       `json:"isVip"`
	IsSaved       bool       `json:"isSaved"`
}

func ExportContactsVCard(contacts []ContactSummary) string {
	blocks := make([]string, 0, len(contacts))
	for _, c := range contacts {
		addr := strings.TrimSpace(c.Address)
		if addr == "" {
			continue
		}
		safeName := strings.TrimSpace(c.Name)
		if safeName == "" {
			safeName = addr
		}
		group := strings.TrimSpace(c.GroupName)
		if group == "" {
			group = "默认分组"
		}
		lines := []string{
			"BEGIN:VCARD",
			"VERSION:3.0",
			"FN:" + safeName,
			"EMAIL;TYPE=INTERNET:" + addr,
			"CATEGORIES:" + group,
		}
		if note := strings.TrimSpace(c.Note); note != "" {
			lines = append(lines, "NOTE:"+strings.ReplaceAll(note, "\n", `\n`))
		}
		lines = append(lines, "END:VCARD")
		blocks = append(blocks, strings.Join(lines, "\r\n"))
	}
	return strings.Join(blocks, "\r\n")
}

type SavedSearch struct {
	ID        string    `json:"id"`
	Name      string    `json:"name"`
	Query     string    `json:"query"`
	Icon      string    `json:"icon"`
	CreatedAt time.Time `json:"createdAt"`
}

type ScheduledSend struct {
	ID               string           `json:"id"`
	AccountID        string           `json:"accountId"`
	ScheduledAt      time.Time        `json:"scheduledAt"`
	Subject          string           `json:"subject"`
	RecipientSummary string           `json:"recipientSummary"`
	Request          SendEmailRequest `json:"request"`
	ExistingDraftID  string           `json:"existingDraftId,omitempty"`
	CreatedAt        time.Time        `json:"createdAt"`
}

// --- Preferences & Requests ---

type AppPreferences struct {
	Language             string `json:"language"`             // system | zh-Hans | en | ja
	Appearance           string `json:"appearance"`           // system | light | dark
	VisualVibe           string `json:"visualVibe"`           // swiss | aurora | warmPaper | cyberMono | inkBamboo | sakuraCream | amberSunset | oceanMidnight
	ListDensity          string `json:"listDensity"`          // compact | comfortable | spacious
	ListPreviewLines     int    `json:"listPreviewLines"`     // 0..3
	ListTitleFirst       string `json:"listTitleFirst"`       // sender | subject
	ListDateGrouping     bool   `json:"listDateGrouping"`
	ListConversationFold bool   `json:"listConversationFold"`
	ShowListAvatars      bool   `json:"showListAvatars"`
	ShowListHighlights   bool   `json:"showListHighlights"`
	ShowAccountBadges    bool   `json:"showAccountBadges"`
	AutoMarkReadDelay    int    `json:"autoMarkReadDelay"`    // 0, 2, 5, -1(manual)
	AutoSyncInterval     int    `json:"autoSyncInterval"`     // 0, 1, 3, 5, 15 (minutes)
	UndoSendDelay        int    `json:"undoSendDelay"`        // 0, 5, 10 (seconds)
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
		ShowListAvatars:      true,
		ShowListHighlights:   true,
		ShowAccountBadges:    true,
		AutoMarkReadDelay:    2,
		AutoSyncInterval:     3,
		UndoSendDelay:        5,
		BlockTrackers:        true,
		BlockRemoteImages:    false,
		CloseToTray:          false,
		AutoStart:            false,
		LockOnLaunch:         false,
	}
}

type SendEmailRequest struct {
	AccountID      string               `json:"accountId"`
	To             []EmailAddress       `json:"to"`
	Cc             []EmailAddress       `json:"cc"`
	Bcc            []EmailAddress       `json:"bcc"`
	Subject        string               `json:"subject"`
	TextBody       string               `json:"textBody"`
	HTMLBody       string               `json:"htmlBody"`
	InReplyTo      string               `json:"inReplyTo,omitempty"`
	References     string               `json:"references,omitempty"`
	Attachments    []OutgoingAttachment `json:"attachments,omitempty"`
	DraftMessageID string               `json:"draftMessageId,omitempty"`
}

type StorageStatus struct {
	ActiveDir       string   `json:"activeDir"`
	DefaultDir      string   `json:"defaultDir"`
	DatabaseSizeKB  int64    `json:"databaseSizeKB"`
	MessageCount    int      `json:"messageCount"`
	AccountCount    int      `json:"accountCount"`
	AttachmentCount int      `json:"attachmentCount"`
	Backups         []string `json:"backups"`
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
