package unimailmobile

import (
	"context"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"

	"github.com/google/uuid"

	"unimail-mobilecore/internal/models"
	"unimail-mobilecore/internal/protocols"
	"unimail-mobilecore/internal/security"
	"unimail-mobilecore/internal/services"
	"unimail-mobilecore/internal/store"
)

// EventListener receives asynchronous Go core events on Android/iOS (e.g. mail:synced, mail:sync-status, mail:new-arrivals).
type EventListener interface {
	OnEvent(eventType string, payloadJSON string)
}

// OAuthOpener launches the system browser / Chrome Custom Tabs on Android for RFC 7636 PKCE OAuth 2.0 loopback login.
type OAuthOpener interface {
	OpenAuthURL(rawURL string)
}

type undoEntry struct {
	Description    string
	Snapshots      []models.MailMessage
	TargetFolderID string
	TargetRole     models.FolderRole
}

// Engine is the single gomobile-bindable entry point for the UniMail Android pure-Go mail core.
type Engine struct {
	ctx        context.Context
	cancel     context.CancelFunc
	dataDir    string
	listener   EventListener
	store      *store.MailStore
	vault      *security.Vault
	syncEngine *services.SyncEngine

	mu        sync.Mutex
	undoStack []undoEntry
	closed    bool

	remoteMu           sync.Mutex
	pendingRemoteTimer *time.Timer
	pendingRemoteFn    func()
	pendingRemoteGen   uint64
}

// NewEngine opens SQLite + AES-256-GCM vault inside dataDir and starts background schedulers.
func NewEngine(dataDir string, listener EventListener) (*Engine, error) {
	dir := strings.TrimSpace(dataDir)
	if dir == "" {
		return nil, fmt.Errorf("dataDir cannot be empty")
	}
	if err := os.MkdirAll(dir, 0o700); err != nil {
		return nil, fmt.Errorf("create dataDir: %w", err)
	}
	st, err := store.Open(dir)
	if err != nil {
		return nil, fmt.Errorf("open sqlite store: %w", err)
	}
	vault, err := security.NewVault(dir)
	if err != nil {
		_ = st.Close()
		return nil, fmt.Errorf("open security vault: %w", err)
	}
	_ = st.EnsureBuiltInTemplates()

	ctx, cancel := context.WithCancel(context.Background())
	e := &Engine{
		ctx:      ctx,
		cancel:   cancel,
		dataDir:  dir,
		listener: listener,
		store:    st,
		vault:    vault,
	}

	e.syncEngine = services.NewSyncEngine(st, vault, func(event string, payload any) {
		e.emitEvent(event, payload)
	})

	go e.scheduledSendLoop()
	return e, nil
}

// Close flushes pending remote mutations, stops background workers, and closes SQLite cleanly.
func (e *Engine) Close() {
	e.mu.Lock()
	if e.closed {
		e.mu.Unlock()
		return
	}
	e.closed = true
	cancel := e.cancel
	se := e.syncEngine
	st := e.store
	e.mu.Unlock()

	e.flushPendingRemoteMutation()
	if cancel != nil {
		cancel()
	}
	if se != nil {
		se.StopIdleWatchers()
	}
	if st != nil {
		_ = st.Close()
	}
}

func (e *Engine) emitEvent(eventType string, payload any) {
	if e.listener == nil {
		return
	}
	raw, err := json.Marshal(payload)
	if err != nil {
		raw = []byte("{}")
	}
	e.listener.OnEvent(eventType, string(raw))
}

func (e *Engine) scheduledSendLoop() {
	ticker := time.NewTicker(30 * time.Second)
	defer ticker.Stop()
	for {
		select {
		case <-e.ctx.Done():
			return
		case <-ticker.C:
			due, err := e.store.FetchDueScheduledSends(time.Now())
			if err != nil || len(due) == 0 {
				continue
			}
			for _, job := range due {
				if e.ctx.Err() != nil {
					return
				}
				sendCtx, cancel := context.WithTimeout(e.ctx, 45*time.Second)
				sendErr := e.syncEngine.SendEmail(sendCtx, job.Request)
				cancel()
				if sendErr == nil {
					_ = e.store.DeleteScheduledSend(job.ID)
					e.emitEvent("mail:scheduled-sent", map[string]any{
						"id":      job.ID,
						"subject": job.Subject,
					})
				}
			}
		}
	}
}

func (e *Engine) scheduleUndoableRemoteMutation(fn func()) {
	e.remoteMu.Lock()
	var prev func()
	if e.pendingRemoteTimer != nil {
		if e.pendingRemoteTimer.Stop() {
			prev = e.pendingRemoteFn
		}
		e.pendingRemoteTimer = nil
		e.pendingRemoteFn = nil
	}
	e.pendingRemoteGen++
	myGen := e.pendingRemoteGen
	e.pendingRemoteFn = fn
	e.pendingRemoteTimer = time.AfterFunc(5*time.Second, func() {
		e.remoteMu.Lock()
		if e.pendingRemoteGen == myGen {
			e.pendingRemoteTimer = nil
			e.pendingRemoteFn = nil
		}
		e.remoteMu.Unlock()
		if fn != nil {
			fn()
		}
	})
	e.remoteMu.Unlock()
	if prev != nil {
		go prev()
	}
}

func (e *Engine) cancelPendingRemoteMutation() bool {
	e.remoteMu.Lock()
	defer e.remoteMu.Unlock()
	if e.pendingRemoteTimer != nil {
		stopped := e.pendingRemoteTimer.Stop()
		e.pendingRemoteGen++
		e.pendingRemoteTimer = nil
		e.pendingRemoteFn = nil
		return stopped
	}
	return false
}

func (e *Engine) flushPendingRemoteMutation() {
	e.remoteMu.Lock()
	var run func()
	if e.pendingRemoteTimer != nil {
		if e.pendingRemoteTimer.Stop() {
			run = e.pendingRemoteFn
		}
		e.pendingRemoteGen++
		e.pendingRemoteTimer = nil
		e.pendingRemoteFn = nil
	}
	e.remoteMu.Unlock()
	if run != nil {
		run()
	}
}

func (e *Engine) pushUndo(desc string, snaps []models.MailMessage, targetFolderID string, targetRole models.FolderRole) {
	e.mu.Lock()
	defer e.mu.Unlock()
	e.undoStack = append(e.undoStack, undoEntry{
		Description:    desc,
		Snapshots:      snaps,
		TargetFolderID: targetFolderID,
		TargetRole:     targetRole,
	})
	if len(e.undoStack) > 12 {
		e.undoStack = e.undoStack[len(e.undoStack)-12:]
	}
}

func marshalJSON(v any) (string, error) {
	raw, err := json.Marshal(v)
	if err != nil {
		return "", err
	}
	return string(raw), nil
}

// --- Bootstrap & Demo ---

type bootstrapCounts struct {
	InboxUnread    int `json:"inboxUnread"`
	Starred        int `json:"starred"`
	Todos          int `json:"todos"`
	Attachments    int `json:"attachments"`
	Accounts       int `json:"accounts"`
	Messages       int `json:"messages"`
	ScheduledSends int `json:"scheduledSends"`
}

type bootstrapPayload struct {
	Version                   string                         `json:"version"`
	Build                     int                            `json:"build"`
	Accounts                  []models.MailAccount           `json:"accounts"`
	DisambiguatedLabels       map[string]string              `json:"disambiguatedLabels"`
	PreferredSignOffNames     map[string]string              `json:"preferredSignOffNames"`
	FormattedSenderIdentities map[string]string              `json:"formattedSenderIdentities"`
	Folders                   []models.MailFolder            `json:"folders"`
	FoldersByAccount          map[string][]models.MailFolder `json:"foldersByAccount"`
	Counts                    bootstrapCounts                `json:"counts"`
	Rules                     []models.MailRule              `json:"rules"`
	Templates                 []models.MailTemplate          `json:"templates"`
	Contacts                  []models.ContactSummary        `json:"contacts"`
	SavedSearches             []models.SavedSearch           `json:"savedSearches"`
	ScheduledSends            []models.ScheduledSend         `json:"scheduledSends"`
	Preferences               models.AppPreferences          `json:"preferences"`
	Presets                   []models.ProviderPreset        `json:"presets"`
	StorageStatus             models.StorageStatus           `json:"storageStatus"`
	UndoLabel                 string                         `json:"undoLabel"`
}

func (e *Engine) buildStorageStatus() models.StorageStatus {
	accCnt, msgCnt, attCnt := e.store.Counts()
	var dbKB int64
	if st, err := os.Stat(e.store.DBPath()); err == nil {
		dbKB = st.Size() / 1024
	}
	return models.StorageStatus{
		ActiveDir:       e.dataDir,
		DefaultDir:      e.dataDir,
		DatabaseSizeKB:  dbKB,
		MessageCount:    msgCnt,
		AccountCount:    accCnt,
		AttachmentCount: attCnt,
		Backups:         security.ListBackups(e.dataDir),
	}
}

func (e *Engine) enrichTemplates(tpls []models.MailTemplate, accounts []models.MailAccount) []models.MailTemplate {
	accByID := make(map[string]models.MailAccount, len(accounts))
	for _, a := range accounts {
		accByID[a.ID] = a
	}
	defaultFallback := "Alex"
	if len(accounts) > 0 {
		defaultFallback = models.PreferredSignOffName(accounts[0])
	}
	for i := range tpls {
		tpls[i].Placeholders = models.ExtractTemplatePlaceholders(tpls[i].Subject, tpls[i].Body)
		fallback := defaultFallback
		if tpls[i].DefaultAccountID != "" {
			if acc, ok := accByID[tpls[i].DefaultAccountID]; ok {
				fallback = models.PreferredSignOffName(acc)
			}
		}
		sSubj, sBody := models.SamplePreviewTemplate(tpls[i], fallback)
		tpls[i].SampleSubject = sSubj
		tpls[i].SampleBody = sBody
	}
	return tpls
}

func (e *Engine) GetBootstrapJSON() (string, error) {
	accs, err := e.store.FetchAccounts()
	if err != nil {
		return "", err
	}
	folders, err := e.store.FetchFolders()
	if err != nil {
		return "", err
	}
	foldersByAcc := make(map[string][]models.MailFolder, len(accs))
	for _, a := range accs {
		foldersByAcc[a.ID] = []models.MailFolder{}
	}
	for _, f := range folders {
		foldersByAcc[f.AccountID] = append(foldersByAcc[f.AccountID], f)
	}

	rules, err := e.store.FetchRules()
	if err != nil {
		return "", err
	}
	_ = e.store.EnsureBuiltInTemplates()
	tpls, err := e.store.FetchTemplates()
	if err != nil {
		return "", err
	}
	tpls = e.enrichTemplates(tpls, accs)

	contacts, err := e.store.FetchContacts()
	if err != nil {
		return "", err
	}
	savedSearches, err := e.store.FetchSavedSearches()
	if err != nil {
		return "", err
	}
	scheduledSends, err := e.store.FetchScheduledSends()
	if err != nil {
		return "", err
	}

	signOffs := make(map[string]string, len(accs))
	identities := make(map[string]string, len(accs))
	for _, a := range accs {
		signOffs[a.ID] = models.PreferredSignOffName(a)
		identities[a.ID] = models.FormattedSenderIdentity(a)
	}

	e.mu.Lock()
	undoLbl := ""
	if len(e.undoStack) > 0 {
		undoLbl = e.undoStack[len(e.undoStack)-1].Description
	}
	e.mu.Unlock()

	accCnt, msgCnt, _ := e.store.Counts()
	payload := bootstrapPayload{
		Version:                   models.AppVersion,
		Build:                     models.AppBuild,
		Accounts:                  accs,
		DisambiguatedLabels:       models.DisambiguateAccounts(accs),
		PreferredSignOffNames:     signOffs,
		FormattedSenderIdentities: identities,
		Folders:                   folders,
		FoldersByAccount:          foldersByAcc,
		Counts: bootstrapCounts{
			InboxUnread:    e.store.TotalInboxUnread(),
			Starred:        e.store.CountStarred(),
			Todos:          e.store.CountTodos(),
			Attachments:    e.store.CountAttachments(),
			Accounts:       accCnt,
			Messages:       msgCnt,
			ScheduledSends: len(scheduledSends),
		},
		Rules:          rules,
		Templates:      tpls,
		Contacts:       contacts,
		SavedSearches:  savedSearches,
		ScheduledSends: scheduledSends,
		Preferences:    e.store.LoadPreferences(),
		Presets:        models.ProviderPresets,
		StorageStatus:  e.buildStorageStatus(),
		UndoLabel:      undoLbl,
	}
	return marshalJSON(payload)
}

func (e *Engine) LoadDemoWorkspace() error {
	return store.SeedDemoWorkspace(e.store)
}

func (e *Engine) ExitDemoWorkspace() error {
	return e.store.DeleteDemoAccounts()
}

// --- Accounts & OAuth ---

func (e *Engine) DetectProviderJSON(email string) string {
	raw, _ := json.Marshal(models.DetectProvider(email))
	return string(raw)
}

func (e *Engine) StartOAuthLoginJSON(providerID, customClientID, customClientSecret string, opener OAuthOpener) (string, error) {
	ctx, cancel := context.WithTimeout(e.ctx, 3*time.Minute)
	defer cancel()
	var openFn func(string) error
	if opener != nil {
		openFn = func(rawURL string) error {
			opener.OpenAuthURL(rawURL)
			return nil
		}
	}
	bundle, err := protocols.StartOAuthLogin(ctx, providerID, customClientID, customClientSecret, openFn)
	if err != nil {
		return "", err
	}
	return marshalJSON(bundle)
}

type testConnectionRequest struct {
	Account          models.MailAccount `json:"account"`
	Password         string             `json:"password"`
	OAuthAccessToken string             `json:"oauthAccessToken"`
}

func (e *Engine) TestAccountConnection(reqJSON string) error {
	var req testConnectionRequest
	if err := json.Unmarshal([]byte(reqJSON), &req); err != nil {
		return fmt.Errorf("invalid test connection request: %w", err)
	}
	ctx, cancel := context.WithTimeout(e.ctx, 25*time.Second)
	defer cancel()
	return e.syncEngine.TestConnection(ctx, req.Account, req.Password, req.OAuthAccessToken)
}

type saveAccountRequest struct {
	Account     models.MailAccount       `json:"account"`
	Password    string                   `json:"password"`
	OAuthBundle *models.OAuthTokenBundle `json:"oauthBundle,omitempty"`
}

func (e *Engine) SaveAccountJSON(reqJSON string) (string, error) {
	var req saveAccountRequest
	if err := json.Unmarshal([]byte(reqJSON), &req); err != nil {
		return "", fmt.Errorf("invalid save account request: %w", err)
	}
	acc := req.Account
	if acc.ID == "" {
		acc.ID = uuid.NewString()
	}
	if strings.TrimSpace(acc.DisplayName) == "" {
		acc.DisplayName = acc.EmailAddress
	}
	acc.IsEnabled = true
	acc.IsDemo = false

	if acc.AuthMethod == models.AuthOAuth2 && req.OAuthBundle != nil {
		if err := e.vault.SaveOAuthTokens(acc.ID, *req.OAuthBundle); err != nil {
			return "", err
		}
	} else if req.Password != "" {
		if err := e.vault.SavePassword(acc.ID, req.Password); err != nil {
			return "", err
		}
	}
	if err := e.store.UpsertAccount(acc); err != nil {
		return "", err
	}
	_ = e.store.DeleteDemoAccounts()

	go func(account models.MailAccount) {
		if e.ctx.Err() != nil {
			return
		}
		ctx, cancel := context.WithTimeout(e.ctx, 2*time.Minute)
		defer cancel()
		_, _ = e.syncEngine.SyncAccount(ctx, account)
		if e.ctx.Err() == nil {
			e.syncEngine.StartIdleWatchers()
		}
	}(acc)
	return marshalJSON(acc)
}

func (e *Engine) UpdateAccountMeta(accountID, displayName, color, signature string) error {
	accs, err := e.store.FetchAccounts()
	if err != nil {
		return err
	}
	for _, acc := range accs {
		if acc.ID == accountID {
			if strings.TrimSpace(displayName) != "" {
				acc.DisplayName = strings.TrimSpace(displayName)
			}
			if strings.TrimSpace(color) != "" {
				acc.Color = models.AccountColor(strings.TrimSpace(color))
			}
			acc.Signature = signature
			return e.store.UpsertAccount(acc)
		}
	}
	return fmt.Errorf("未找到账号")
}

func (e *Engine) DeleteAccount(accountID string) error {
	e.syncEngine.StopIdleWatcher(accountID)
	_ = e.vault.DeleteAccountSecrets(accountID)
	return e.store.DeleteAccount(accountID)
}

// --- Sync & Folders ---

func (e *Engine) SyncAllAccounts() (int, error) {
	ctx, cancel := context.WithTimeout(e.ctx, 3*time.Minute)
	defer cancel()
	return e.syncEngine.SyncAllAccounts(ctx)
}

func (e *Engine) SyncAccount(accountID string) (int, error) {
	accs, err := e.store.FetchAccounts()
	if err != nil {
		return 0, err
	}
	for _, acc := range accs {
		if acc.ID == accountID {
			ctx, cancel := context.WithTimeout(e.ctx, 2*time.Minute)
			defer cancel()
			return e.syncEngine.SyncAccount(ctx, acc)
		}
	}
	return 0, fmt.Errorf("未找到账号")
}

func (e *Engine) findAccountAndFolder(accountID, folderID string) (*models.MailAccount, *models.MailFolder, error) {
	accs, err := e.store.FetchAccounts()
	if err != nil {
		return nil, nil, err
	}
	folders, err := e.store.FetchFolders()
	if err != nil {
		return nil, nil, err
	}
	var targetAcc *models.MailAccount
	for i := range accs {
		if accs[i].ID == accountID {
			targetAcc = &accs[i]
			break
		}
	}
	var targetFolder *models.MailFolder
	for i := range folders {
		if folders[i].ID == folderID {
			targetFolder = &folders[i]
			break
		}
	}
	if targetAcc == nil || targetFolder == nil {
		return nil, nil, fmt.Errorf("folder not found")
	}
	return targetAcc, targetFolder, nil
}

func (e *Engine) SyncFolder(accountID, folderID string) (int, error) {
	acc, folder, err := e.findAccountAndFolder(accountID, folderID)
	if err != nil {
		return 0, err
	}
	ctx, cancel := context.WithTimeout(e.ctx, 60*time.Second)
	defer cancel()
	return e.syncEngine.SyncSingleFolder(ctx, *acc, *folder)
}

func (e *Engine) LoadOlderMessages(accountID, folderID string) (int, error) {
	acc, folder, err := e.findAccountAndFolder(accountID, folderID)
	if err != nil {
		return 0, err
	}
	ctx, cancel := context.WithTimeout(e.ctx, 90*time.Second)
	defer cancel()
	return e.syncEngine.LoadOlderMessages(ctx, *acc, *folder)
}

func (e *Engine) CreateFolderJSON(accountID, name string) (string, error) {
	accs, err := e.store.FetchAccounts()
	if err != nil {
		return "", err
	}
	for _, acc := range accs {
		if acc.ID == accountID {
			ctx, cancel := context.WithTimeout(e.ctx, 30*time.Second)
			defer cancel()
			folder, err := e.syncEngine.CreateFolder(ctx, acc, name)
			if err != nil {
				return "", err
			}
			return marshalJSON(folder)
		}
	}
	return "", fmt.Errorf("account not found")
}

func (e *Engine) RenameFolder(accountID, folderID, newName string) error {
	acc, folder, err := e.findAccountAndFolder(accountID, folderID)
	if err != nil {
		return err
	}
	ctx, cancel := context.WithTimeout(e.ctx, 30*time.Second)
	defer cancel()
	return e.syncEngine.RenameFolder(ctx, *acc, *folder, newName)
}

func (e *Engine) DeleteFolder(accountID, folderID string) error {
	acc, folder, err := e.findAccountAndFolder(accountID, folderID)
	if err != nil {
		return err
	}
	ctx, cancel := context.WithTimeout(e.ctx, 30*time.Second)
	defer cancel()
	return e.syncEngine.DeleteFolder(ctx, *acc, *folder)
}

func (e *Engine) EmptyTrash(accountID string) (int, error) {
	n, err := e.store.EmptyTrash(accountID)
	if err == nil {
		go e.syncEngine.PushRemoteEmptyTrash(accountID)
	}
	return n, err
}

func (e *Engine) MarkAllRead(view, accountID, folderID string) (int, error) {
	unreadMsgs, _ := e.store.FetchUnreadForMarkAllRead(view, accountID, folderID)
	n, err := e.store.MarkAllRead(view, accountID, folderID)
	if err == nil && len(unreadMsgs) > 0 {
		go e.syncEngine.PushRemoteBatchFlags(unreadMsgs, `\Seen`, true)
	}
	return n, err
}

// --- Messages & Reader ---

type queryMessagesRequest struct {
	View        string `json:"view"`        // unifiedInbox | unread | starred | todos | sent | drafts | archive | trash | junk | all | folder
	AccountID   string `json:"accountId"`
	FolderID    string `json:"folderId"`
	QuickFilter string `json:"quickFilter"` // all | unread | starred | attachments
	Filter      string `json:"filter"`      // alias for quickFilter
	SearchQuery string `json:"searchQuery"`
	SearchText  string `json:"searchText"`  // alias for searchQuery
	SortOrder   string `json:"sortOrder"`   // newest | oldest | unreadFirst | sender | subject
	Limit       int    `json:"limit"`
}

type queryMessagesResponse struct {
	Messages []models.MailMessage `json:"messages"`
	Total    int                  `json:"total"`
}

func (e *Engine) QueryMessagesJSON(reqJSON string) (string, error) {
	var req queryMessagesRequest
	if strings.TrimSpace(reqJSON) != "" {
		if err := json.Unmarshal([]byte(reqJSON), &req); err != nil {
			return "", fmt.Errorf("invalid query messages request: %w", err)
		}
	}
	searchText := strings.TrimSpace(req.SearchQuery)
	if searchText == "" {
		searchText = strings.TrimSpace(req.SearchText)
	}
	quickFilter := strings.TrimSpace(req.QuickFilter)
	if quickFilter == "" {
		quickFilter = strings.TrimSpace(req.Filter)
	}
	limit := req.Limit
	if limit <= 0 {
		limit = 500
	}

	q := store.MessageQuery{
		AccountID:  req.AccountID,
		SearchText: searchText,
		SortOrder:  req.SortOrder,
		Limit:      limit,
	}
	switch req.View {
	case "unifiedInbox", "inbox", "":
		q.FolderRole = models.RoleInbox
	case "unread":
		q.UnreadOnly = true
	case "starred":
		q.StarredOnly = true
	case "todos":
		q.TodoOnly = true
	case "sent":
		q.FolderRole = models.RoleSent
	case "drafts":
		q.FolderRole = models.RoleDrafts
	case "archive":
		q.FolderRole = models.RoleArchive
	case "trash":
		q.FolderRole = models.RoleTrash
	case "junk":
		q.FolderRole = models.RoleJunk
	case "all", "search":
		// all non-trash/non-junk (handled by store when FolderRole/FolderID empty)
	case "folder":
		q.FolderID = req.FolderID
	default:
		if req.FolderID != "" {
			q.FolderID = req.FolderID
		} else {
			q.FolderRole = models.RoleInbox
		}
	}
	switch strings.ToLower(quickFilter) {
	case "unread":
		q.UnreadOnly = true
	case "starred":
		q.StarredOnly = true
	case "attachments":
		q.HasAttachOnly = true
	}

	msgs, err := e.store.QueryMessages(q)
	if err != nil {
		return "", err
	}

	// Compute thread counts across normalized subjects in this result set
	threadCounts := make(map[string]int, len(msgs))
	for _, m := range msgs {
		if norm := store.NormalizeSubject(m.Subject); norm != "" {
			threadCounts[norm]++
		}
	}

	for i := range msgs {
		msgs[i].Snippet = protocols.MakeSnippet(msgs[i].Snippet)
		msgs[i].Highlights = services.ExtractSmartHighlights(msgs[i].Subject, msgs[i].Snippet)
		if norm := store.NormalizeSubject(msgs[i].Subject); norm != "" {
			msgs[i].ThreadCount = threadCounts[norm]
		} else {
			msgs[i].ThreadCount = 1
		}
	}

	return marshalJSON(queryMessagesResponse{
		Messages: msgs,
		Total:    len(msgs),
	})
}

type messageDetailResponse struct {
	Message                 models.MailMessage         `json:"message"`
	PreparedHTML            string                     `json:"preparedHtml"`
	BlockedTrackerCount     int                        `json:"blockedTrackerCount"`
	BlockedTrackerDomains   []string                   `json:"blockedTrackerDomains"`
	BlockedRemoteImageCount int                        `json:"blockedRemoteImageCount"`
	SmartHighlights         []models.SmartHighlight    `json:"smartHighlights"`
	CalendarInvite          *models.CalendarInviteInfo `json:"calendarInvite,omitempty"`
	UnsubscribeTarget       *models.UnsubscribeTarget  `json:"unsubscribeTarget,omitempty"`
	UnsubscribeURL          string                     `json:"unsubscribeUrl,omitempty"`
	SplitReply              services.SplitReplyContent `json:"splitReply"`
	HasQuotedHistory        bool                       `json:"hasQuotedHistory"`
	IsPredominantlyChinese  bool                       `json:"isPredominantlyChinese"`
	SameSubjectCount        int                        `json:"sameSubjectCount"`
	SameSenderCount         int                        `json:"sameSenderCount"`
}

func (e *Engine) ensureBodyLoaded(msg *models.MailMessage) *models.MailMessage {
	if msg == nil || msg.IsBodyLoaded || msg.UID == 0 || e.syncEngine == nil {
		return msg
	}
	ctx, cancel := context.WithTimeout(e.ctx, 25*time.Second)
	defer cancel()
	if hydrated, err := e.syncEngine.FetchFullMessageBody(ctx, *msg); err == nil && hydrated != nil {
		return hydrated
	}
	return msg
}

func (e *Engine) GetMessageDetailJSON(messageID string, allowRemoteImages bool) (string, error) {
	msg, err := e.store.FetchMessageDetail(messageID)
	if err != nil {
		return "", err
	}
	if msg == nil {
		return "", fmt.Errorf("未找到邮件: %s", messageID)
	}
	msg = e.ensureBodyLoaded(msg)
	msg.Snippet = protocols.MakeSnippet(msg.Snippet)

	prefs := e.store.LoadPreferences()
	highlights := services.ExtractSmartHighlights(msg.Subject, msg.TextBody+"\n"+msg.Snippet)
	msg.Highlights = highlights

	blockRemote := prefs.BlockRemoteImages && !allowRemoteImages
	preparedHTML, blockedTrackers, blockedDomains, blockedRemote := services.PrepareReaderHTMLDetailed(*msg, prefs.BlockTrackers, blockRemote)
	unsubTarget := services.ExtractUnsubscribeTarget(msg.HTMLBody, msg.TextBody)
	unsubURL := ""
	if unsubTarget != nil {
		unsubURL = unsubTarget.URL
	}
	calInvite := services.ExtractCalendarInvite(*msg)

	splitReply := services.LatestReplyPlainText(*msg)
	hasQuoted := splitReply.HasQuotedHistory || services.HasHTMLQuotedHistory(msg.HTMLBody)
	isChinese := services.IsPredominantlyChinese(msg.Subject + "\n" + splitReply.LatestReply)
	sameSubj, sameSender := e.store.CountCorrespondence(msg)

	resp := messageDetailResponse{
		Message:                 *msg,
		PreparedHTML:            preparedHTML,
		BlockedTrackerCount:     blockedTrackers,
		BlockedTrackerDomains:   blockedDomains,
		BlockedRemoteImageCount: blockedRemote,
		SmartHighlights:         highlights,
		CalendarInvite:          calInvite,
		UnsubscribeTarget:       unsubTarget,
		UnsubscribeURL:          unsubURL,
		SplitReply:              splitReply,
		HasQuotedHistory:        hasQuoted,
		IsPredominantlyChinese:  isChinese,
		SameSubjectCount:        sameSubj,
		SameSenderCount:         sameSender,
	}
	return marshalJSON(resp)
}

type correspondenceResponse struct {
	ThreadMessages         []models.MailMessage `json:"threadMessages"`
	CorrespondenceMessages []models.MailMessage `json:"correspondenceMessages"`
}

func (e *Engine) GetCorrespondenceJSON(messageID string) (string, error) {
	threadMsgs, senderMsgs, err := e.store.FetchCorrespondence(messageID)
	if err != nil {
		return "", err
	}
	for i := range threadMsgs {
		threadMsgs[i].Snippet = protocols.MakeSnippet(threadMsgs[i].Snippet)
	}
	for i := range senderMsgs {
		senderMsgs[i].Snippet = protocols.MakeSnippet(senderMsgs[i].Snippet)
	}
	return marshalJSON(correspondenceResponse{
		ThreadMessages:         threadMsgs,
		CorrespondenceMessages: senderMsgs,
	})
}

type quotedReplyResponse struct {
	QuotedHTML        string                      `json:"quotedHtml"`
	QuotedPlain       string                      `json:"quotedPlain"`
	InlineAttachments []models.OutgoingAttachment `json:"inlineAttachments"`
	FileAttachments   []models.OutgoingAttachment `json:"fileAttachments"`
}

func (e *Engine) BuildQuotedReplyJSON(messageID, style string) (string, error) {
	msg, err := e.store.FetchMessageDetail(messageID)
	if err != nil || msg == nil {
		return "", fmt.Errorf("未找到原始邮件")
	}
	msg = e.ensureBodyLoaded(msg)
	qs := protocols.QuoteReply
	if strings.EqualFold(strings.TrimSpace(style), "forward") {
		qs = protocols.QuoteForward
	}
	formattedDate := msg.Date.Format("2006年01月02日 15:04")
	qHTML := protocols.BuildQuotedBlockHTML(*msg, qs, formattedDate)
	qPlain := protocols.BuildQuotedPlainText(*msg, qs, formattedDate)

	inlineAtts := []models.OutgoingAttachment{}
	fileAtts := []models.OutgoingAttachment{}
	for _, att := range msg.Attachments {
		if len(att.RawData) == 0 {
			continue
		}
		oa := models.OutgoingAttachment{
			Filename:  att.Filename,
			MIMEType:  att.MIMEType,
			DataB64:   base64.StdEncoding.EncodeToString(att.RawData),
			ContentID: att.ContentID,
			IsInline:  att.IsInline,
		}
		if att.IsInline {
			inlineAtts = append(inlineAtts, oa)
		} else if qs == protocols.QuoteForward {
			fileAtts = append(fileAtts, oa)
		}
	}
	return marshalJSON(quotedReplyResponse{
		QuotedHTML:        qHTML,
		QuotedPlain:       qPlain,
		InlineAttachments: inlineAtts,
		FileAttachments:   fileAtts,
	})
}

// --- Message Actions ---

func (e *Engine) ToggleRead(messageID string, isRead bool) error {
	msg, _ := e.store.FetchMessageDetail(messageID)
	if err := e.store.UpdateMessageRead(messageID, isRead); err != nil {
		return err
	}
	if msg != nil {
		e.syncEngine.SyncFlagRemote(*msg, `\Seen`, isRead)
	}
	return nil
}

func (e *Engine) ToggleStar(messageID string, isStarred bool) error {
	msg, _ := e.store.FetchMessageDetail(messageID)
	if err := e.store.UpdateMessageStarred(messageID, isStarred); err != nil {
		return err
	}
	if msg != nil {
		e.syncEngine.SyncFlagRemote(*msg, `\Flagged`, isStarred)
	}
	return nil
}

func (e *Engine) ArchiveMessage(messageID string) error {
	msg, err := e.store.FetchMessageDetail(messageID)
	if err != nil || msg == nil {
		return err
	}
	snap := *msg
	folders, _ := e.store.FetchFolders()
	destID := msg.AccountID + "::Archive"
	for _, f := range folders {
		if f.AccountID == msg.AccountID && f.Role == models.RoleArchive {
			destID = f.ID
			break
		}
	}
	e.pushUndo("撤销归档「"+msg.Subject+"」", []models.MailMessage{snap}, destID, models.RoleArchive)
	if err := e.store.MoveMessageFolder(messageID, destID, models.RoleArchive); err != nil {
		return err
	}
	e.scheduleUndoableRemoteMutation(func() {
		e.syncEngine.PushRemoteMove([]models.MailMessage{snap}, destID, models.RoleArchive)
	})
	return nil
}

func (e *Engine) DeleteMessage(messageID string) error {
	msg, err := e.store.FetchMessageDetail(messageID)
	if err != nil || msg == nil {
		return err
	}
	snap := *msg
	if msg.FolderRole == models.RoleTrash {
		if err := e.store.DeleteMessageHard(messageID); err != nil {
			return err
		}
		go e.syncEngine.PushRemoteDelete([]models.MailMessage{snap})
		return nil
	}
	folders, _ := e.store.FetchFolders()
	destID := msg.AccountID + "::Trash"
	for _, f := range folders {
		if f.AccountID == msg.AccountID && f.Role == models.RoleTrash {
			destID = f.ID
			break
		}
	}
	e.pushUndo("撤销删除「"+msg.Subject+"」", []models.MailMessage{snap}, destID, models.RoleTrash)
	if err := e.store.MoveMessageFolder(messageID, destID, models.RoleTrash); err != nil {
		return err
	}
	e.scheduleUndoableRemoteMutation(func() {
		e.syncEngine.PushRemoteDelete([]models.MailMessage{snap})
	})
	return nil
}

func (e *Engine) MoveMessage(messageID, targetFolderID, targetRole string) error {
	msg, err := e.store.FetchMessageDetail(messageID)
	if err != nil || msg == nil {
		return err
	}
	snap := *msg
	role := models.FolderRole(targetRole)
	e.pushUndo("撤销移动「"+msg.Subject+"」", []models.MailMessage{snap}, targetFolderID, role)
	if err := e.store.MoveMessageFolder(messageID, targetFolderID, role); err != nil {
		return err
	}
	e.scheduleUndoableRemoteMutation(func() {
		e.syncEngine.PushRemoteMove([]models.MailMessage{snap}, targetFolderID, role)
	})
	return nil
}

type batchActionRequest struct {
	MessageIDs     []string `json:"messageIds"`
	Action         string   `json:"action"` // read | unread | star | unstar | archive | delete | move
	TargetFolderID string   `json:"targetFolderId,omitempty"`
	TargetRole     string   `json:"targetRole,omitempty"`
}

func (e *Engine) BatchAction(reqJSON string) (int, error) {
	var req batchActionRequest
	if err := json.Unmarshal([]byte(reqJSON), &req); err != nil {
		return 0, fmt.Errorf("invalid batch action request: %w", err)
	}
	if len(req.MessageIDs) == 0 {
		return 0, nil
	}
	var snaps []models.MailMessage
	for _, id := range req.MessageIDs {
		if m, _ := e.store.FetchMessageDetail(id); m != nil {
			snaps = append(snaps, *m)
		}
	}
	switch req.Action {
	case "archive":
		e.pushUndo(fmt.Sprintf("撤销批量归档 (%d 封)", len(snaps)), snaps, "", models.RoleArchive)
	case "delete":
		e.pushUndo(fmt.Sprintf("撤销批量删除 (%d 封)", len(snaps)), snaps, "", models.RoleTrash)
	case "move":
		e.pushUndo(fmt.Sprintf("撤销批量移动 (%d 封)", len(snaps)), snaps, req.TargetFolderID, models.FolderRole(req.TargetRole))
	}

	folders, _ := e.store.FetchFolders()
	count := 0
	for _, m := range snaps {
		switch req.Action {
		case "read":
			_ = e.store.UpdateMessageRead(m.ID, true)
			e.syncEngine.SyncFlagRemote(m, `\Seen`, true)
		case "unread":
			_ = e.store.UpdateMessageRead(m.ID, false)
			e.syncEngine.SyncFlagRemote(m, `\Seen`, false)
		case "star":
			_ = e.store.UpdateMessageStarred(m.ID, true)
			e.syncEngine.SyncFlagRemote(m, `\Flagged`, true)
		case "unstar":
			_ = e.store.UpdateMessageStarred(m.ID, false)
			e.syncEngine.SyncFlagRemote(m, `\Flagged`, false)
		case "archive":
			dest := m.AccountID + "::Archive"
			for _, f := range folders {
				if f.AccountID == m.AccountID && f.Role == models.RoleArchive {
					dest = f.ID
					break
				}
			}
			_ = e.store.MoveMessageFolder(m.ID, dest, models.RoleArchive)
		case "move":
			_ = e.store.MoveMessageFolder(m.ID, req.TargetFolderID, models.FolderRole(req.TargetRole))
		case "delete":
			if m.FolderRole == models.RoleTrash {
				_ = e.store.DeleteMessageHard(m.ID)
			} else {
				dest := m.AccountID + "::Trash"
				for _, f := range folders {
					if f.AccountID == m.AccountID && f.Role == models.RoleTrash {
						dest = f.ID
						break
					}
				}
				_ = e.store.MoveMessageFolder(m.ID, dest, models.RoleTrash)
			}
		}
		count++
	}

	if len(snaps) > 0 {
		batchSnaps := append([]models.MailMessage(nil), snaps...)
		switch req.Action {
		case "archive":
			e.scheduleUndoableRemoteMutation(func() {
				e.syncEngine.PushRemoteMove(batchSnaps, "", models.RoleArchive)
			})
		case "move":
			targetID := req.TargetFolderID
			targetRole := models.FolderRole(req.TargetRole)
			e.scheduleUndoableRemoteMutation(func() {
				e.syncEngine.PushRemoteMove(batchSnaps, targetID, targetRole)
			})
		case "delete":
			e.scheduleUndoableRemoteMutation(func() {
				e.syncEngine.PushRemoteDelete(batchSnaps)
			})
		}
	}
	return count, nil
}

func (e *Engine) UndoLastAction() (string, error) {
	cancelled := e.cancelPendingRemoteMutation()
	e.mu.Lock()
	if len(e.undoStack) == 0 {
		e.mu.Unlock()
		return "", nil
	}
	last := e.undoStack[len(e.undoStack)-1]
	e.undoStack = e.undoStack[:len(e.undoStack)-1]
	e.mu.Unlock()

	if err := e.store.UpsertMessages(last.Snapshots); err != nil {
		return "", err
	}
	if !cancelled && (last.TargetFolderID != "" || last.TargetRole != "") {
		go e.syncEngine.PushRemoteRestore(last.Snapshots, last.TargetFolderID, last.TargetRole)
	}
	return "已" + last.Description, nil
}

func (e *Engine) UpdateMessageMeta(messageID, label, note, snoozeISO string) error {
	var snoozeUnix int64
	if strings.TrimSpace(snoozeISO) != "" {
		if t, err := time.Parse(time.RFC3339, strings.TrimSpace(snoozeISO)); err == nil {
			snoozeUnix = t.Unix()
		}
	}
	return e.store.UpdateMessageMeta(messageID, &label, &note, &snoozeUnix)
}

func (e *Engine) SendEmail(reqJSON string) error {
	var req models.SendEmailRequest
	if err := json.Unmarshal([]byte(reqJSON), &req); err != nil {
		return fmt.Errorf("invalid send email request: %w", err)
	}
	ctx, cancel := context.WithTimeout(e.ctx, 45*time.Second)
	defer cancel()
	return e.syncEngine.SendEmail(ctx, req)
}

func (e *Engine) SaveDraft(reqJSON string) (string, error) {
	var req models.SendEmailRequest
	if err := json.Unmarshal([]byte(reqJSON), &req); err != nil {
		return "", fmt.Errorf("invalid save draft request: %w", err)
	}
	return e.syncEngine.SaveDraft(req)
}

func (e *Engine) BlockSender(messageID string, entireDomain bool) error {
	msg, err := e.store.FetchMessageDetail(messageID)
	if err != nil {
		return err
	}
	if msg == nil {
		return fmt.Errorf("未找到邮件")
	}
	addr := strings.ToLower(strings.TrimSpace(msg.From.Address))
	if addr == "" {
		return fmt.Errorf("该邮件缺少有效发件人地址")
	}
	keyword := addr
	ruleName := "屏蔽发件人 " + addr
	if entireDomain {
		if at := strings.LastIndexByte(addr, '@'); at >= 0 && at < len(addr)-1 {
			keyword = "@" + addr[at+1:]
			ruleName = "屏蔽域名 " + keyword
		}
	}
	rule := models.MailRule{
		ID:           uuid.NewString(),
		Name:         ruleName,
		IsEnabled:    true,
		AccountID:    msg.AccountID,
		MatchField:   models.RuleFieldFrom,
		MatchMode:    models.RuleMatchAny,
		MatchKeyword: keyword,
		Action:       models.RuleActionDelete,
		CreatedAt:    time.Now(),
	}
	if err := e.store.UpsertRule(rule); err != nil {
		return err
	}
	return e.DeleteMessage(messageID)
}

// --- Rules (#01 MatchMode & Dry-Run Preview) ---

func (e *Engine) GetRulesJSON() (string, error) {
	rules, err := e.store.FetchRules()
	if err != nil {
		return "", err
	}
	return marshalJSON(rules)
}

func (e *Engine) PreviewRuleJSON(ruleJSON string) (string, error) {
	var rule models.MailRule
	if err := json.Unmarshal([]byte(ruleJSON), &rule); err != nil {
		return "", fmt.Errorf("invalid rule payload: %w", err)
	}
	res, err := e.store.PreviewRule(rule, 5)
	if err != nil {
		return "", err
	}
	return marshalJSON(res)
}

func (e *Engine) SaveRuleJSON(ruleJSON string) (string, error) {
	var rule models.MailRule
	if err := json.Unmarshal([]byte(ruleJSON), &rule); err != nil {
		return "", fmt.Errorf("invalid rule payload: %w", err)
	}
	if rule.ID == "" {
		rule.ID = uuid.NewString()
	}
	rule.MatchMode = models.NormalizeRuleMatchMode(rule.MatchMode)
	if err := e.store.UpsertRule(rule); err != nil {
		return "", err
	}
	return marshalJSON(rule)
}

func (e *Engine) DeleteRule(id string) error {
	return e.store.DeleteRule(id)
}

func (e *Engine) RunRulesNow() (int, error) {
	return e.syncEngine.RunRulesNow()
}

// --- Attachments (#02, #03) ---

func (e *Engine) GetAttachmentsJSON(accountID, category, search string) (string, error) {
	res, err := e.store.FetchAttachmentCatalogFiltered(accountID, category, search)
	if err != nil {
		return "", err
	}
	return marshalJSON(res)
}

func (e *Engine) GetAttachmentBytes(attachmentID string) ([]byte, error) {
	att, err := e.store.FetchAttachmentBytes(attachmentID)
	if err != nil {
		return nil, err
	}
	if att == nil {
		return nil, fmt.Errorf("未找到附件")
	}
	return att.RawData, nil
}

func (e *Engine) SaveAttachmentToPath(attachmentID, destPath string) (string, error) {
	att, err := e.store.FetchAttachmentBytes(attachmentID)
	if err != nil {
		return "", err
	}
	if att == nil {
		return "", fmt.Errorf("未找到附件")
	}
	target := strings.TrimSpace(destPath)
	if target == "" {
		return "", fmt.Errorf("目标路径不能为空")
	}
	if info, statErr := os.Stat(target); statErr == nil && info.IsDir() {
		name := strings.TrimSpace(att.Filename)
		if name == "" {
			name = "attachment.bin"
		}
		target = filepath.Join(target, filepath.Base(name))
	} else {
		if err := os.MkdirAll(filepath.Dir(target), 0o755); err != nil {
			return "", err
		}
	}
	if err := os.WriteFile(target, att.RawData, 0o644); err != nil {
		return "", err
	}
	return target, nil
}

// --- Templates (#05, #06, #08) ---

func (e *Engine) GetTemplatesJSON() (string, error) {
	_ = e.store.EnsureBuiltInTemplates()
	tpls, err := e.store.FetchTemplates()
	if err != nil {
		return "", err
	}
	accs, _ := e.store.FetchAccounts()
	tpls = e.enrichTemplates(tpls, accs)
	return marshalJSON(tpls)
}

func (e *Engine) SaveTemplateJSON(tplJSON string) (string, error) {
	var tpl models.MailTemplate
	if err := json.Unmarshal([]byte(tplJSON), &tpl); err != nil {
		return "", fmt.Errorf("invalid template payload: %w", err)
	}
	if tpl.ID == "" {
		tpl.ID = uuid.NewString()
	}
	if strings.TrimSpace(tpl.Category) == "" {
		tpl.Category = "自定义"
	}
	if err := e.store.UpsertTemplate(tpl); err != nil {
		return "", err
	}
	accs, _ := e.store.FetchAccounts()
	enriched := e.enrichTemplates([]models.MailTemplate{tpl}, accs)
	return marshalJSON(enriched[0])
}

func (e *Engine) DeleteTemplate(id string) error {
	return e.store.DeleteTemplate(id)
}

// --- Contacts ---

func (e *Engine) GetContactsJSON() (string, error) {
	contacts, err := e.store.FetchContacts()
	if err != nil {
		return "", err
	}
	return marshalJSON(contacts)
}

func (e *Engine) SaveContactJSON(contactJSON string) (string, error) {
	var raw struct {
		ID        string `json:"id"`
		Address   string `json:"address"`
		Email     string `json:"email"`
		Name      string `json:"name"`
		GroupName string `json:"groupName"`
		Note      string `json:"note"`
		IsVIP     bool   `json:"isVip"`
	}
	if err := json.Unmarshal([]byte(contactJSON), &raw); err != nil {
		return "", fmt.Errorf("invalid contact payload: %w", err)
	}
	addr := strings.TrimSpace(raw.Address)
	if addr == "" {
		addr = strings.TrimSpace(raw.Email)
	}
	saved, err := e.store.UpsertContact(models.ContactSummary{
		ID:        raw.ID,
		Address:   addr,
		Name:      raw.Name,
		GroupName: raw.GroupName,
		Note:      raw.Note,
		IsVIP:     raw.IsVIP,
	})
	if err != nil {
		return "", err
	}
	return marshalJSON(saved)
}

func (e *Engine) DeleteContact(id string) error {
	return e.store.DeleteContact(id)
}

func (e *Engine) ToggleVIPContact(address string) (bool, error) {
	return e.store.ToggleVIPContact(address)
}

func (e *Engine) ExportContactsVCard() (string, error) {
	contacts, err := e.store.FetchContacts()
	if err != nil {
		return "", err
	}
	return models.ExportContactsVCard(contacts), nil
}

// --- Saved Searches ---

func (e *Engine) GetSavedSearchesJSON() (string, error) {
	items, err := e.store.FetchSavedSearches()
	if err != nil {
		return "", err
	}
	return marshalJSON(items)
}

func (e *Engine) SaveSearchJSON(name, query string) (string, error) {
	n := strings.TrimSpace(name)
	q := strings.TrimSpace(query)
	if n == "" || q == "" {
		return "", fmt.Errorf("搜索名称和条件不能为空")
	}
	item := models.SavedSearch{
		ID:        uuid.NewString(),
		Name:      n,
		Query:     q,
		Icon:      "search",
		CreatedAt: time.Now(),
	}
	if err := e.store.UpsertSavedSearch(item); err != nil {
		return "", err
	}
	return marshalJSON(item)
}

func (e *Engine) DeleteSavedSearch(id string) error {
	return e.store.DeleteSavedSearch(id)
}

// --- Scheduled Sends ---

type scheduleSendRequest struct {
	ID              string                  `json:"id,omitempty"`
	AccountID       string                  `json:"accountId"`
	ScheduledAtISO  string                  `json:"scheduledAtIso"`
	ScheduledAtUnix int64                   `json:"scheduledAtUnix,omitempty"`
	Request         models.SendEmailRequest `json:"request"`
	ExistingDraftID string                  `json:"existingDraftId,omitempty"`
}

func (e *Engine) GetScheduledSendsJSON() (string, error) {
	jobs, err := e.store.FetchScheduledSends()
	if err != nil {
		return "", err
	}
	return marshalJSON(jobs)
}

func (e *Engine) ScheduleSendJSON(reqJSON string) (string, error) {
	var in scheduleSendRequest
	if err := json.Unmarshal([]byte(reqJSON), &in); err != nil {
		return "", fmt.Errorf("invalid schedule send request: %w", err)
	}
	var schedAt time.Time
	if strings.TrimSpace(in.ScheduledAtISO) != "" {
		parsed, err := time.Parse(time.RFC3339, strings.TrimSpace(in.ScheduledAtISO))
		if err != nil {
			return "", fmt.Errorf("invalid scheduledAtIso: %w", err)
		}
		schedAt = parsed
	} else if in.ScheduledAtUnix > 0 {
		schedAt = time.Unix(in.ScheduledAtUnix, 0)
	} else {
		return "", fmt.Errorf("scheduledAtIso or scheduledAtUnix is required")
	}

	accID := strings.TrimSpace(in.AccountID)
	if accID == "" {
		accID = strings.TrimSpace(in.Request.AccountID)
	}
	in.Request.AccountID = accID

	recipients := make([]string, 0, len(in.Request.To))
	for _, r := range in.Request.To {
		recipients = append(recipients, r.DisplayName())
	}
	recipientSummary := strings.Join(recipients, ", ")

	job := models.ScheduledSend{
		ID:               in.ID,
		AccountID:        accID,
		ScheduledAt:      schedAt,
		Subject:          in.Request.Subject,
		RecipientSummary: recipientSummary,
		Request:          in.Request,
		ExistingDraftID:  in.ExistingDraftID,
		CreatedAt:        time.Now(),
	}
	if job.ID == "" {
		job.ID = uuid.NewString()
	}
	if err := e.store.UpsertScheduledSend(job); err != nil {
		return "", err
	}
	return marshalJSON(job)
}

func (e *Engine) CancelScheduledSend(id string) error {
	return e.store.DeleteScheduledSend(id)
}

func (e *Engine) SendScheduledNow(id string) error {
	job, err := e.store.FetchScheduledSendByID(id)
	if err != nil {
		return err
	}
	if job == nil {
		return fmt.Errorf("未找到定时发送任务")
	}
	ctx, cancel := context.WithTimeout(e.ctx, 45*time.Second)
	defer cancel()
	if err := e.syncEngine.SendEmail(ctx, job.Request); err != nil {
		return err
	}
	return e.store.DeleteScheduledSend(id)
}

// --- Preferences & Storage ---

func (e *Engine) GetPreferencesJSON() (string, error) {
	return marshalJSON(e.store.LoadPreferences())
}

func (e *Engine) SavePreferencesJSON(prefsJSON string) error {
	prefs := e.store.LoadPreferences()
	if err := json.Unmarshal([]byte(prefsJSON), &prefs); err != nil {
		return fmt.Errorf("invalid preferences payload: %w", err)
	}
	if prefs.Language == "" {
		prefs.Language = "system"
	}
	return e.store.SavePreferences(prefs)
}

func (e *Engine) GetStorageStatusJSON() (string, error) {
	return marshalJSON(e.buildStorageStatus())
}

func (e *Engine) CompactDatabaseJSON() (string, error) {
	before, after, err := e.store.VacuumAndCompact()
	if err != nil {
		return "", err
	}
	saved := before - after
	if saved < 0 {
		saved = 0
	}
	return marshalJSON(map[string]int64{
		"beforeBytes": before,
		"afterBytes":  after,
		"savedBytes":  saved,
	})
}
