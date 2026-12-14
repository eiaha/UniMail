package main

import (
	"context"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"mime"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strings"
	"sync"
	"time"

	"github.com/google/uuid"
	wailsRuntime "github.com/wailsapp/wails/v2/pkg/runtime"

	"unimail-windows/internal/models"
	"unimail-windows/internal/protocols"
	"unimail-windows/internal/security"
	"unimail-windows/internal/services"
	"unimail-windows/internal/store"
)

type App struct {
	ctx                  context.Context
	dataDir              string
	store                *store.MailStore
	vault                *security.Vault
	engine               *services.SyncEngine
	mu                   sync.Mutex
	undoStack            []undoEntry
	syncTicker           *time.Ticker
	syncStop             chan struct{}
	forceQuit            bool
	windowHidden         bool
	remoteMu             sync.Mutex
	pendingRemoteTimer   *time.Timer
	pendingRemoteFn      func()
	pendingRemoteGen     uint64
	updateMu             sync.Mutex
	stagedUpdatePath     string
	stagedUpdatePortable bool
	stagedUpdateRelease  *services.UpdateRelease
	stagingUpdate        bool
}

func (a *App) scheduleUndoableRemoteMutation(fn func()) {
	a.remoteMu.Lock()
	var prev func()
	if a.pendingRemoteTimer != nil {
		if a.pendingRemoteTimer.Stop() {
			prev = a.pendingRemoteFn
		}
		a.pendingRemoteTimer = nil
		a.pendingRemoteFn = nil
	}
	a.pendingRemoteGen++
	myGen := a.pendingRemoteGen
	a.pendingRemoteFn = fn
	a.pendingRemoteTimer = time.AfterFunc(5*time.Second, func() {
		a.remoteMu.Lock()
		if a.pendingRemoteGen == myGen {
			a.pendingRemoteTimer = nil
			a.pendingRemoteFn = nil
		}
		a.remoteMu.Unlock()
		if fn != nil {
			fn()
		}
	})
	a.remoteMu.Unlock()
	if prev != nil {
		go prev()
	}
}

func (a *App) cancelPendingRemoteMutation() bool {
	a.remoteMu.Lock()
	defer a.remoteMu.Unlock()
	if a.pendingRemoteTimer != nil {
		stopped := a.pendingRemoteTimer.Stop()
		a.pendingRemoteGen++
		a.pendingRemoteTimer = nil
		a.pendingRemoteFn = nil
		return stopped
	}
	return false
}

func (a *App) flushPendingRemoteMutation() {
	a.remoteMu.Lock()
	var run func()
	if a.pendingRemoteTimer != nil {
		if a.pendingRemoteTimer.Stop() {
			run = a.pendingRemoteFn
		}
		a.pendingRemoteGen++
		a.pendingRemoteTimer = nil
		a.pendingRemoteFn = nil
	}
	a.remoteMu.Unlock()
	if run != nil {
		run()
	}
}

type undoEntry struct {
	Description    string
	Snapshots      []models.MailMessage
	TargetFolderID string
	TargetRole     models.FolderRole
}

func NewApp() *App {
	return &App{}
}

func (a *App) currentStore() *store.MailStore {
	a.mu.Lock()
	defer a.mu.Unlock()
	return a.store
}

func (a *App) currentEngine() *services.SyncEngine {
	a.mu.Lock()
	defer a.mu.Unlock()
	return a.engine
}

func (a *App) refreshTrayUnread() {
	if st := a.currentStore(); st != nil {
		UpdateTrayUnread(st.TotalInboxUnread())
	}
}

func (a *App) BringToFront() {
	if a.ctx == nil {
		return
	}
	a.mu.Lock()
	a.windowHidden = false
	a.mu.Unlock()
	wailsRuntime.WindowShow(a.ctx)
	if wailsRuntime.WindowIsMinimised(a.ctx) {
		wailsRuntime.WindowUnminimise(a.ctx)
	}
	if runtime.GOOS == "windows" {
		wailsRuntime.WindowSetAlwaysOnTop(a.ctx, true)
		go func() {
			time.Sleep(60 * time.Millisecond)
			if a.ctx != nil {
				wailsRuntime.WindowSetAlwaysOnTop(a.ctx, false)
			}
		}()
	}
}

func (a *App) WindowMinimise() {
	if a.ctx != nil {
		wailsRuntime.WindowMinimise(a.ctx)
	}
}

func (a *App) WindowToggleMaximise() bool {
	if a.ctx == nil {
		return false
	}
	wailsRuntime.WindowToggleMaximise(a.ctx)
	return wailsRuntime.WindowIsMaximised(a.ctx)
}

func (a *App) WindowIsMaximised() bool {
	if a.ctx == nil {
		return false
	}
	return wailsRuntime.WindowIsMaximised(a.ctx)
}

func (a *App) WindowClose() {
	if a.ctx == nil {
		return
	}
	if a.beforeClose(a.ctx) {
		return
	}
	a.QuitApplication()
}

func (a *App) OpenExternalURL(rawURL string) error {
	trimmed := strings.TrimSpace(rawURL)
	lower := strings.ToLower(trimmed)
	if !strings.HasPrefix(lower, "http://") && !strings.HasPrefix(lower, "https://") && !strings.HasPrefix(lower, "mailto:") {
		return fmt.Errorf("unsupported external URL scheme")
	}
	return protocols.OpenSystemURL(trimmed)
}

func (a *App) openDataDir(dir string) error {
	a.mu.Lock()
	oldEngine := a.engine
	oldStore := a.store
	a.engine = nil
	a.store = nil
	a.mu.Unlock()

	if oldEngine != nil {
		oldEngine.StopIdleWatchers()
	}
	if oldStore != nil {
		_ = oldStore.Close()
	}
	st, err := store.Open(dir)
	if err != nil {
		return err
	}
	v, err := security.NewVault(dir)
	if err != nil {
		_ = st.Close()
		return err
	}
	_ = st.EnsureBuiltInTemplates()

	eng := services.NewSyncEngine(st, v, func(event string, payload any) {
		if event == "mail:synced" {
			a.refreshTrayUnread()
		}
		if event == "mail:new-arrivals" {
			a.refreshTrayUnread()
			if m, ok := payload.(map[string]any); ok {
				count, _ := m["count"].(int)
				subj, _ := m["latestSubject"].(string)
				acct, _ := m["accountName"].(string)
				if acct == "" {
					acct, _ = m["accountEmail"].(string)
				}
				a.mu.Lock()
				hidden := a.windowHidden
				a.mu.Unlock()
				minimised := a.ctx != nil && wailsRuntime.WindowIsMinimised(a.ctx)
				if count > 0 && (hidden || minimised) {
					title := fmt.Sprintf("UniMail (%d)", count)
					body := subj
					if body == "" {
						body = acct
					} else if acct != "" {
						body = acct + " · " + body
					}
					ShowTrayNotification(title, body)
				}
			}
		}
		if a.ctx != nil {
			wailsRuntime.EventsEmit(a.ctx, event, payload)
		}
	})

	a.mu.Lock()
	a.dataDir = dir
	a.store = st
	a.vault = v
	a.engine = eng
	a.mu.Unlock()
	return nil
}

func (a *App) startup(ctx context.Context) {
	a.ctx = ctx
	for _, arg := range os.Args[1:] {
		if strings.EqualFold(arg, "--minimized") || strings.EqualFold(arg, "--hidden") {
			a.mu.Lock()
			a.windowHidden = true
			a.mu.Unlock()
		}
	}
	dir := security.ActiveDataDir()
	if err := a.openDataDir(dir); err != nil {
		fmt.Fprintf(os.Stderr, "open store failed: %v\n", err)
		return
	}

	// Seed demo workspace automatically if brand new so first launch is immediately rich & interactive
	accs, _ := a.store.FetchAccounts()
	if len(accs) == 0 {
		_ = store.SeedDemoWorkspace(a.store)
		accs, _ = a.store.FetchAccounts()
	}

	a.engine.StartIdleWatchers()
	a.restartAutoSyncTimer()
	a.startAutoUpdateChecker()

	prefs := a.store.LoadPreferences()
	SetTrayLanguage(prefs.Language)

	// Start native Windows System Tray icon so closing window minimizes cleanly to background
	startSystemTray(
		func() {
			a.BringToFront()
		},
		func() {
			a.BringToFront()
			if a.ctx != nil {
				wailsRuntime.EventsEmit(a.ctx, "app:open-compose", nil)
			}
		},
		func() {
			if eng := a.currentEngine(); eng != nil {
				ctxSync, cancel := context.WithTimeout(context.Background(), 2*time.Minute)
				defer cancel()
				_, _ = eng.SyncAllAccounts(ctxSync)
			}
		},
		func() {
			a.BringToFront()
			if a.ctx != nil {
				ctxUpd, cancel := context.WithTimeout(context.Background(), 15*time.Second)
				defer cancel()
				res, err := services.CheckForUpdates(ctxUpd)
				if err != nil {
					wailsRuntime.EventsEmit(a.ctx, "app:update-checked", services.UpdateCheckResult{
						HasUpdate:      false,
						CurrentVersion: models.AppVersion,
						CurrentBuild:   models.AppBuild,
						Message:        "ERROR:" + err.Error(),
					})
				} else if res.HasUpdate && res.Release != nil {
					wailsRuntime.EventsEmit(a.ctx, "app:update-available", res)
					a.stageUpdateInBackground(*res.Release)
				} else {
					wailsRuntime.EventsEmit(a.ctx, "app:update-checked", res)
				}
			}
		},
		func() {
			_ = a.ApplyStagedUpdateAndRestart()
		},
		func() {
			a.mu.Lock()
			a.forceQuit = true
			a.mu.Unlock()
			if a.ctx != nil {
				wailsRuntime.Quit(a.ctx)
			}
		},
	)
	a.refreshTrayUnread()

	// Kick off an immediate non-blocking background sync for real accounts shortly after launch
	hasReal := false
	for _, acc := range accs {
		if acc.IsEnabled && !acc.IsDemo {
			hasReal = true
			break
		}
	}
	if hasReal {
		go func() {
			select {
			case <-time.After(1500 * time.Millisecond):
			case <-ctx.Done():
				return
			}
			if eng := a.currentEngine(); eng != nil {
				syncCtx, cancel := context.WithTimeout(context.Background(), 3*time.Minute)
				defer cancel()
				_, _ = eng.SyncAllAccounts(syncCtx)
			}
		}()
	}
}

func (a *App) beforeClose(ctx context.Context) (prevent bool) {
	a.mu.Lock()
	quitting := a.forceQuit
	st := a.store
	a.mu.Unlock()
	if quitting || runtime.GOOS != "windows" {
		return false
	}
	if st != nil && st.LoadPreferences().CloseToTray {
		a.mu.Lock()
		a.windowHidden = true
		a.mu.Unlock()
		wailsRuntime.WindowHide(ctx)
		return true
	}
	return false
}

func (a *App) QuitApplication() {
	a.mu.Lock()
	a.forceQuit = true
	a.mu.Unlock()
	if a.ctx != nil {
		wailsRuntime.Quit(a.ctx)
	}
}

func (a *App) stopAutoSyncTimer() {
	a.mu.Lock()
	ticker := a.syncTicker
	stop := a.syncStop
	a.syncTicker = nil
	a.syncStop = nil
	a.mu.Unlock()
	if ticker != nil {
		ticker.Stop()
	}
	if stop != nil {
		close(stop)
	}
}

func (a *App) shutdown(ctx context.Context) {
	a.flushPendingRemoteMutation()
	stopSystemTray()
	a.stopAutoSyncTimer()
	a.mu.Lock()
	eng := a.engine
	st := a.store
	a.engine = nil
	a.store = nil
	a.mu.Unlock()
	if eng != nil {
		eng.StopIdleWatchers()
	}
	if st != nil {
		_ = st.Close()
	}
}

func (a *App) restartAutoSyncTimer() {
	a.stopAutoSyncTimer()
	a.mu.Lock()
	st := a.store
	eng := a.engine
	a.mu.Unlock()
	if st == nil || eng == nil {
		return
	}
	prefs := st.LoadPreferences()
	if prefs.AutoSyncInterval <= 0 {
		return
	}
	ticker := time.NewTicker(time.Duration(prefs.AutoSyncInterval) * time.Minute)
	stop := make(chan struct{})
	ch := ticker.C

	a.mu.Lock()
	prevTicker := a.syncTicker
	prevStop := a.syncStop
	a.syncTicker = ticker
	a.syncStop = stop
	a.mu.Unlock()
	if prevTicker != nil {
		prevTicker.Stop()
	}
	if prevStop != nil {
		close(prevStop)
	}

	go func() {
		for {
			select {
			case <-ch:
				ctx, cancel := context.WithTimeout(context.Background(), 2*time.Minute)
				_, _ = eng.SyncAllAccounts(ctx)
				cancel()
			case <-stop:
				return
			}
		}
	}()
}

// --- Bootstrap & Demo ---

type BootstrapPayload struct {
	Version         string                  `json:"version"`
	Accounts        []models.MailAccount    `json:"accounts"`
	Folders         []models.MailFolder     `json:"folders"`
	Preferences     models.AppPreferences   `json:"preferences"`
	Providers       []models.ProviderPreset `json:"providers"`
	MCP             models.MCPInfo          `json:"mcp"`
	UndoLabel       string                  `json:"undoLabel"`
	AttachmentCount int                     `json:"attachmentCount"`
	StarredCount    int                     `json:"starredCount"`
	TodoCount       int                     `json:"todoCount"`
}

func (a *App) GetBootstrap() (BootstrapPayload, error) {
	st := a.currentStore()
	if st == nil {
		return BootstrapPayload{}, fmt.Errorf("存储尚未初始化")
	}
	accs, err := st.FetchAccounts()
	if err != nil {
		return BootstrapPayload{}, err
	}
	folders, err := st.FetchFolders()
	if err != nil {
		return BootstrapPayload{}, err
	}
	undoLbl := ""
	a.mu.Lock()
	if len(a.undoStack) > 0 {
		undoLbl = a.undoStack[len(a.undoStack)-1].Description
	}
	a.mu.Unlock()
	prefs := st.LoadPreferences()
	if runtime.GOOS == "windows" {
		prefs.AutoStart = getWindowsAutoStart()
	}
	return BootstrapPayload{
		Version:         models.AppVersion,
		Accounts:        accs,
		Folders:         folders,
		Preferences:     prefs,
		Providers:       models.ProviderPresets,
		MCP:             a.GetMCPInfo(),
		UndoLabel:       undoLbl,
		AttachmentCount: st.CountAttachments(),
		StarredCount:    st.CountStarred(),
		TodoCount:       st.CountTodos(),
	}, nil
}

func (a *App) LoadDemoWorkspace() error {
	return store.SeedDemoWorkspace(a.store)
}

func (a *App) ExitDemoWorkspace() error {
	return a.store.DeleteDemoAccounts()
}

// --- Accounts & OAuth ---

func (a *App) DetectProvider(email string) models.DetectedProvider {
	return models.DetectProvider(email)
}

func (a *App) StartOAuthLogin(providerID, customClientID, customClientSecret string) (*models.OAuthTokenBundle, error) {
	ctx, cancel := context.WithTimeout(context.Background(), 3*time.Minute)
	defer cancel()
	return protocols.AuthorizeWithBrowser(ctx, providerID, customClientID, customClientSecret)
}

func (a *App) TestAccountConnection(acc models.MailAccount, password string, oauthAccessToken string) error {
	ctx, cancel := context.WithTimeout(context.Background(), 25*time.Second)
	defer cancel()
	return a.engine.TestConnection(ctx, acc, password, oauthAccessToken)
}

type SaveAccountRequest struct {
	Account     models.MailAccount       `json:"account"`
	Password    string                   `json:"password"`
	OAuthBundle *models.OAuthTokenBundle `json:"oauthBundle,omitempty"`
}

func (a *App) SaveAccount(req SaveAccountRequest) (models.MailAccount, error) {
	acc := req.Account
	if acc.ID == "" {
		acc.ID = uuid.NewString()
	}
	if acc.DisplayName == "" {
		acc.DisplayName = acc.EmailAddress
	}
	acc.IsEnabled = true
	acc.IsDemo = false

	if acc.AuthMethod == models.AuthOAuth2 && req.OAuthBundle != nil {
		if err := a.vault.SaveOAuthTokens(acc.ID, *req.OAuthBundle); err != nil {
			return acc, err
		}
	} else if req.Password != "" {
		if err := a.vault.SavePassword(acc.ID, req.Password); err != nil {
			return acc, err
		}
	}
	if err := a.store.UpsertAccount(acc); err != nil {
		return acc, err
	}
	// Automatically exit Demo mode when the user connects their first real mailbox
	if !acc.IsDemo {
		_ = a.store.DeleteDemoAccounts()
	}
	// Trigger initial sync in background
	go func(account models.MailAccount) {
		ctx, cancel := context.WithTimeout(context.Background(), 2*time.Minute)
		defer cancel()
		_, _ = a.engine.SyncAccount(ctx, account)
		a.engine.StartIdleWatchers()
	}(acc)
	return acc, nil
}

func (a *App) DeleteAccount(accountID string) error {
	if eng := a.currentEngine(); eng != nil {
		eng.StopIdleWatcher(accountID)
	}
	_ = a.vault.DeleteAccountSecrets(accountID)
	err := a.store.DeleteAccount(accountID)
	a.refreshTrayUnread()
	return err
}

func (a *App) CreateFolder(accountID, name string) (models.MailFolder, error) {
	accs, err := a.store.FetchAccounts()
	if err != nil {
		return models.MailFolder{}, err
	}
	for _, acc := range accs {
		if acc.ID == accountID {
			ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
			defer cancel()
			return a.engine.CreateFolder(ctx, acc, name)
		}
	}
	return models.MailFolder{}, fmt.Errorf("account not found")
}

func (a *App) RenameFolder(accountID, folderID, newName string) error {
	accs, err := a.store.FetchAccounts()
	if err != nil {
		return err
	}
	folders, err := a.store.FetchFolders()
	if err != nil {
		return err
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
		return fmt.Errorf("folder not found")
	}
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	return a.engine.RenameFolder(ctx, *targetAcc, *targetFolder, newName)
}

func (a *App) DeleteFolder(accountID, folderID string) error {
	accs, err := a.store.FetchAccounts()
	if err != nil {
		return err
	}
	folders, err := a.store.FetchFolders()
	if err != nil {
		return err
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
		return fmt.Errorf("folder not found")
	}
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	err = a.engine.DeleteFolder(ctx, *targetAcc, *targetFolder)
	a.refreshTrayUnread()
	return err
}

func (a *App) EmptyTrash(accountID string) (int, error) {
	n, err := a.store.EmptyTrash(accountID)
	a.refreshTrayUnread()
	if err == nil && a.engine != nil {
		go a.engine.PushRemoteEmptyTrash(accountID)
	}
	return n, err
}

func (a *App) SyncFolder(accountID, folderID string) (int, error) {
	accs, err := a.store.FetchAccounts()
	if err != nil {
		return 0, err
	}
	folders, err := a.store.FetchFolders()
	if err != nil {
		return 0, err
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
		return 0, fmt.Errorf("folder not found")
	}
	ctx, cancel := context.WithTimeout(context.Background(), 60*time.Second)
	defer cancel()
	return a.engine.SyncSingleFolder(ctx, *targetAcc, *targetFolder)
}

func (a *App) MarkAllRead(view, accountID, folderID string) (int, error) {
	st := a.currentStore()
	if st == nil {
		return 0, fmt.Errorf("存储尚未初始化")
	}
	unreadMsgs, _ := st.FetchUnreadForMarkAllRead(view, accountID, folderID)
	n, err := st.MarkAllRead(view, accountID, folderID)
	a.refreshTrayUnread()
	if err == nil && len(unreadMsgs) > 0 {
		if eng := a.currentEngine(); eng != nil {
			go eng.PushRemoteBatchFlags(unreadMsgs, `\Seen`, true)
		}
	}
	return n, err
}

func (a *App) LoadOlderMessages(accountID, folderID string) (int, error) {
	accs, err := a.store.FetchAccounts()
	if err != nil {
		return 0, err
	}
	folders, err := a.store.FetchFolders()
	if err != nil {
		return 0, err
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
		return 0, fmt.Errorf("folder not found")
	}
	ctx, cancel := context.WithTimeout(context.Background(), 90*time.Second)
	defer cancel()
	return a.engine.LoadOlderMessages(ctx, *targetAcc, *targetFolder)
}

func (a *App) SyncAllAccounts() (int, error) {
	ctx, cancel := context.WithTimeout(context.Background(), 3*time.Minute)
	defer cancel()
	return a.engine.SyncAllAccounts(ctx)
}

func (a *App) SyncAccount(accountID string) (int, error) {
	accs, err := a.store.FetchAccounts()
	if err != nil {
		return 0, err
	}
	for _, acc := range accs {
		if acc.ID == accountID {
			ctx, cancel := context.WithTimeout(context.Background(), 2*time.Minute)
			defer cancel()
			return a.engine.SyncAccount(ctx, acc)
		}
	}
	return 0, fmt.Errorf("未找到账号")
}

// --- Messages & Reader ---

type MessageListRequest struct {
	View          string `json:"view"` // unifiedInbox | unread | starred | todos | sent | drafts | archive | trash | folder
	AccountID     string `json:"accountId"`
	FolderID      string `json:"folderId"`
	SearchText    string `json:"searchText"`
	Filter        string `json:"filter"` // all | unread | starred | attachments
}

func (a *App) QueryMessages(req MessageListRequest) ([]models.MailMessage, error) {
	q := store.MessageQuery{
		AccountID:  req.AccountID,
		SearchText: req.SearchText,
		Limit:      2000,
	}
	switch req.View {
	case "unifiedInbox":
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
	case "folder":
		q.FolderID = req.FolderID
	default:
		q.FolderRole = models.RoleInbox
	}
	switch req.Filter {
	case "unread":
		q.UnreadOnly = true
	case "starred":
		q.StarredOnly = true
	case "attachments":
		q.HasAttachOnly = true
	}

	msgs, err := a.store.QueryMessages(q)
	if err != nil {
		return nil, err
	}
	for i := range msgs {
		msgs[i].Highlights = services.ExtractSmartHighlights(msgs[i].Subject, msgs[i].Snippet)
	}
	return msgs, nil
}

type MessageDetailResult struct {
	Message                 models.MailMessage `json:"message"`
	PreparedHTML            string             `json:"preparedHtml"`
	BlockedTrackerCount     int                `json:"blockedTrackerCount"`
	BlockedRemoteImageCount int                `json:"blockedRemoteImageCount"`
	UnsubscribeURL          string             `json:"unsubscribeUrl,omitempty"`
	SameSubjectCount        int                `json:"sameSubjectCount"`
	SameSenderCount         int                `json:"sameSenderCount"`
}

func (a *App) ensureBodyLoaded(msg *models.MailMessage) *models.MailMessage {
	if msg == nil || msg.IsBodyLoaded || msg.UID == 0 || a.engine == nil {
		return msg
	}
	ctx, cancel := context.WithTimeout(context.Background(), 25*time.Second)
	defer cancel()
	if hydrated, err := a.engine.FetchFullMessageBody(ctx, *msg); err == nil && hydrated != nil {
		return hydrated
	}
	return msg
}

func (a *App) getMessageDetailInternal(messageID string, allowRemoteImages bool) (*MessageDetailResult, error) {
	msg, err := a.store.FetchMessageDetail(messageID)
	if err != nil || msg == nil {
		return nil, err
	}
	msg = a.ensureBodyLoaded(msg)
	prefs := a.store.LoadPreferences()
	msg.Highlights = services.ExtractSmartHighlights(msg.Subject, msg.TextBody+"\n"+msg.Snippet)
	blockRemote := prefs.BlockRemoteImages && !allowRemoteImages
	preparedHTML, blockedTrackers, blockedRemote := services.PrepareReaderHTML(*msg, prefs.BlockTrackers, blockRemote)
	unsubURL := services.ExtractUnsubscribeURL(msg.HTMLBody, msg.TextBody)
	sameSubjCount, sameSenderCount := a.store.CountCorrespondence(msg)

	return &MessageDetailResult{
		Message:                 *msg,
		PreparedHTML:            preparedHTML,
		BlockedTrackerCount:     blockedTrackers,
		BlockedRemoteImageCount: blockedRemote,
		UnsubscribeURL:          unsubURL,
		SameSubjectCount:        sameSubjCount,
		SameSenderCount:         sameSenderCount,
	}, nil
}

func (a *App) GetMessageDetail(messageID string) (*MessageDetailResult, error) {
	return a.getMessageDetailInternal(messageID, false)
}

// GetMessageDetailWithImages loads the message detail allowing external images for this view without changing global prefs.
func (a *App) GetMessageDetailWithImages(messageID string) (*MessageDetailResult, error) {
	return a.getMessageDetailInternal(messageID, true)
}

type CorrespondenceResult struct {
	SameSubject []models.MailMessage `json:"sameSubject"`
	SameSender  []models.MailMessage `json:"sameSender"`
}

func (a *App) GetCorrespondence(messageID string) (CorrespondenceResult, error) {
	s1, s2, err := a.store.FetchCorrespondence(messageID)
	return CorrespondenceResult{SameSubject: s1, SameSender: s2}, err
}

type QuotedBuildResult struct {
	QuotedHTML        string                      `json:"quotedHtml"`
	QuotedPlain       string                      `json:"quotedPlain"`
	InlineAttachments []models.OutgoingAttachment `json:"inlineAttachments"`
	FileAttachments   []models.OutgoingAttachment `json:"fileAttachments"`
}

func (a *App) BuildQuotedReply(messageID, style string) (QuotedBuildResult, error) {
	msg, err := a.store.FetchMessageDetail(messageID)
	if err != nil || msg == nil {
		return QuotedBuildResult{}, fmt.Errorf("未找到原始邮件")
	}
	msg = a.ensureBodyLoaded(msg)
	qs := protocols.QuoteReply
	if style == "forward" {
		qs = protocols.QuoteForward
	}
	formattedDate := msg.Date.Format("2006年01月02日 15:04")
	qHTML := protocols.BuildQuotedBlockHTML(*msg, qs, formattedDate)
	qPlain := protocols.BuildQuotedPlainText(*msg, qs, formattedDate)

	var inlineAtts, fileAtts []models.OutgoingAttachment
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
	return QuotedBuildResult{
		QuotedHTML:        qHTML,
		QuotedPlain:       qPlain,
		InlineAttachments: inlineAtts,
		FileAttachments:   fileAtts,
	}, nil
}

func (a *App) ToggleRead(messageID string, isRead bool) error {
	msg, _ := a.store.FetchMessageDetail(messageID)
	if err := a.store.UpdateMessageRead(messageID, isRead); err != nil {
		return err
	}
	if msg != nil {
		a.engine.SyncFlagRemote(*msg, `\Seen`, isRead)
	}
	a.refreshTrayUnread()
	return nil
}

func (a *App) ToggleStar(messageID string, isStarred bool) error {
	msg, _ := a.store.FetchMessageDetail(messageID)
	if err := a.store.UpdateMessageStarred(messageID, isStarred); err != nil {
		return err
	}
	if msg != nil {
		a.engine.SyncFlagRemote(*msg, `\Flagged`, isStarred)
	}
	return nil
}

func (a *App) pushUndo(desc string, snaps []models.MailMessage, targetFolderID string, targetRole models.FolderRole) {
	a.mu.Lock()
	defer a.mu.Unlock()
	a.undoStack = append(a.undoStack, undoEntry{
		Description:    desc,
		Snapshots:      snaps,
		TargetFolderID: targetFolderID,
		TargetRole:     targetRole,
	})
	if len(a.undoStack) > 12 {
		a.undoStack = a.undoStack[len(a.undoStack)-12:]
	}
}

func (a *App) ArchiveMessage(messageID string) error {
	msg, err := a.store.FetchMessageDetail(messageID)
	if err != nil || msg == nil {
		return err
	}
	snap := *msg
	folders, _ := a.store.FetchFolders()
	destID := msg.AccountID + "::Archive"
	for _, f := range folders {
		if f.AccountID == msg.AccountID && f.Role == models.RoleArchive {
			destID = f.ID
			break
		}
	}
	a.pushUndo("撤销归档「"+msg.Subject+"」", []models.MailMessage{snap}, destID, models.RoleArchive)
	if err := a.store.MoveMessageFolder(messageID, destID, models.RoleArchive); err != nil {
		return err
	}
	a.refreshTrayUnread()
	eng := a.currentEngine()
	a.scheduleUndoableRemoteMutation(func() {
		if eng != nil {
			eng.PushRemoteMove([]models.MailMessage{snap}, destID, models.RoleArchive)
		}
	})
	return nil
}

func (a *App) DeleteMessage(messageID string) error {
	msg, err := a.store.FetchMessageDetail(messageID)
	if err != nil || msg == nil {
		return err
	}
	snap := *msg
	eng := a.currentEngine()
	if msg.FolderRole == models.RoleTrash {
		if err := a.store.DeleteMessageHard(messageID); err != nil {
			return err
		}
		a.refreshTrayUnread()
		if eng != nil {
			go eng.PushRemoteDelete([]models.MailMessage{snap})
		}
		return nil
	}
	folders, _ := a.store.FetchFolders()
	destID := msg.AccountID + "::Trash"
	for _, f := range folders {
		if f.AccountID == msg.AccountID && f.Role == models.RoleTrash {
			destID = f.ID
			break
		}
	}
	a.pushUndo("撤销删除「"+msg.Subject+"」", []models.MailMessage{snap}, destID, models.RoleTrash)
	if err := a.store.MoveMessageFolder(messageID, destID, models.RoleTrash); err != nil {
		return err
	}
	a.refreshTrayUnread()
	a.scheduleUndoableRemoteMutation(func() {
		if eng != nil {
			eng.PushRemoteDelete([]models.MailMessage{snap})
		}
	})
	return nil
}

func (a *App) MoveMessage(messageID, targetFolderID, targetRole string) error {
	msg, err := a.store.FetchMessageDetail(messageID)
	if err != nil || msg == nil {
		return err
	}
	snap := *msg
	a.pushUndo("撤销移动「"+msg.Subject+"」", []models.MailMessage{snap}, targetFolderID, models.FolderRole(targetRole))
	if err := a.store.MoveMessageFolder(messageID, targetFolderID, models.FolderRole(targetRole)); err != nil {
		return err
	}
	a.refreshTrayUnread()
	eng := a.currentEngine()
	a.scheduleUndoableRemoteMutation(func() {
		if eng != nil {
			eng.PushRemoteMove([]models.MailMessage{snap}, targetFolderID, models.FolderRole(targetRole))
		}
	})
	return nil
}

func (a *App) UndoLastAction() (string, error) {
	cancelled := a.cancelPendingRemoteMutation()
	a.mu.Lock()
	if len(a.undoStack) == 0 {
		a.mu.Unlock()
		return "", nil
	}
	last := a.undoStack[len(a.undoStack)-1]
	a.undoStack = a.undoStack[:len(a.undoStack)-1]
	st := a.store
	eng := a.engine
	a.mu.Unlock()
	if st == nil {
		return "", fmt.Errorf("存储尚未初始化")
	}
	if err := st.UpsertMessages(last.Snapshots); err != nil {
		return "", err
	}
	if !cancelled && eng != nil && (last.TargetFolderID != "" || last.TargetRole != "") {
		// Remote mutation already ran before Undo; issue compensating remote move back to original folder.
		go eng.PushRemoteRestore(last.Snapshots, last.TargetFolderID, last.TargetRole)
	}
	a.refreshTrayUnread()
	return "已" + last.Description, nil
}

func (a *App) UpdateMessageMeta(messageID, label, note, snoozeISO string) error {
	var snoozeUnix int64
	if strings.TrimSpace(snoozeISO) != "" {
		if t, err := time.Parse(time.RFC3339, snoozeISO); err == nil {
			snoozeUnix = t.Unix()
		}
	}
	return a.store.UpdateMessageMeta(messageID, &label, &note, &snoozeUnix)
}

func (a *App) SendEmail(req models.SendEmailRequest) error {
	ctx, cancel := context.WithTimeout(context.Background(), 45*time.Second)
	defer cancel()
	return a.engine.SendEmail(ctx, req)
}

func (a *App) SaveDraft(req models.SendEmailRequest) (string, error) {
	return a.engine.SaveDraft(req)
}

func (a *App) ComposeFullHTML(userHTML, userPlain, quotedHTML string) string {
	return protocols.ComposeFullHTML(userHTML, userPlain, quotedHTML)
}

// --- Attachments ---

func (a *App) GetAttachmentCatalog() ([]models.AttachmentCatalogItem, error) {
	return a.store.FetchAttachmentCatalog()
}

type AttachmentPreviewResult struct {
	ID          string `json:"id"`
	Filename    string `json:"filename"`
	MIMEType    string `json:"mimeType"`
	Size        int    `json:"size"`
	Kind        string `json:"kind"` // "image" | "text" | "unsupported"
	DataURL     string `json:"dataUrl,omitempty"`
	TextContent string `json:"textContent,omitempty"`
}

func (a *App) GetAttachmentPreview(attachmentID string) (*AttachmentPreviewResult, error) {
	att, err := a.store.FetchAttachmentBytes(attachmentID)
	if err != nil || att == nil {
		return nil, err
	}
	ext := strings.ToLower(filepath.Ext(att.Filename))
	mediaType, _, parseErr := mime.ParseMediaType(strings.TrimSpace(att.MIMEType))
	if parseErr != nil {
		mediaType = strings.ToLower(strings.TrimSpace(att.MIMEType))
	} else {
		mediaType = strings.ToLower(strings.TrimSpace(mediaType))
	}
	if mediaType == "image/jpg" {
		mediaType = "image/jpeg"
	}

	res := &AttachmentPreviewResult{
		ID:       att.ID,
		Filename: att.Filename,
		MIMEType: att.MIMEType,
		Size:     len(att.RawData),
		Kind:     "unsupported",
	}

	// Never serve SVG as an image data URL; render SVG safely as plain text (<= 512KB) or unsupported.
	if mediaType == "image/svg+xml" || ext == ".svg" {
		if len(att.RawData) <= 512*1024 {
			res.Kind = "text"
			res.TextContent = string(att.RawData)
		}
		return res, nil
	}

	safeRasterMIME := ""
	switch mediaType {
	case "image/png", "image/jpeg", "image/gif", "image/webp", "image/bmp":
		safeRasterMIME = mediaType
	case "", "application/octet-stream":
		switch ext {
		case ".png":
			safeRasterMIME = "image/png"
		case ".jpg", ".jpeg":
			safeRasterMIME = "image/jpeg"
		case ".gif":
			safeRasterMIME = "image/gif"
		case ".webp":
			safeRasterMIME = "image/webp"
		case ".bmp":
			safeRasterMIME = "image/bmp"
		}
	}
	if safeRasterMIME != "" && len(att.RawData) > 0 && len(att.RawData) <= 15*1024*1024 {
		res.Kind = "image"
		res.MIMEType = safeRasterMIME
		res.DataURL = fmt.Sprintf("data:%s;base64,%s", safeRasterMIME, base64.StdEncoding.EncodeToString(att.RawData))
		return res, nil
	}

	isText := strings.HasPrefix(mediaType, "text/") ||
		mediaType == "application/json" || mediaType == "application/xml" ||
		ext == ".txt" || ext == ".md" || ext == ".json" || ext == ".csv" || ext == ".log" ||
		ext == ".xml" || ext == ".yaml" || ext == ".yml" || ext == ".ini" || ext == ".conf" ||
		ext == ".html" || ext == ".css" || ext == ".js" || ext == ".ts" || ext == ".tsx" ||
		ext == ".go" || ext == ".py" || ext == ".swift" || ext == ".sql"
	if isText && len(att.RawData) <= 512*1024 {
		res.Kind = "text"
		res.TextContent = string(att.RawData)
		return res, nil
	}

	return res, nil
}

func (a *App) SaveAttachmentToDisk(attachmentID string) (string, error) {
	att, err := a.store.FetchAttachmentBytes(attachmentID)
	if err != nil {
		return "", err
	}
	dest, err := wailsRuntime.SaveFileDialog(a.ctx, wailsRuntime.SaveDialogOptions{
		DefaultFilename: att.Filename,
		Title:           "保存附件",
	})
	if err != nil || dest == "" {
		return "", err
	}
	if err := os.WriteFile(dest, att.RawData, 0o644); err != nil {
		return "", err
	}
	return dest, nil
}

func sanitizeFilename(name, fallback string) string {
	cleaned := strings.TrimSpace(name)
	for _, bad := range []string{"\\", "/", ":", "*", "?", "\"", "<", ">", "|", "\r", "\n"} {
		cleaned = strings.ReplaceAll(cleaned, bad, "_")
	}
	cleaned = strings.Trim(cleaned, ". ")
	if cleaned == "" {
		return fallback
	}
	if len([]rune(cleaned)) > 80 {
		cleaned = string([]rune(cleaned)[:80])
	}
	return cleaned
}

func (a *App) SaveAllAttachments(messageID string) (int, error) {
	msg, err := a.store.FetchMessageDetail(messageID)
	if err != nil {
		return 0, err
	}
	msg = a.ensureBodyLoaded(msg)
	var regular []models.MailAttachment
	for _, att := range msg.Attachments {
		if !att.IsInline {
			regular = append(regular, att)
		}
	}
	if len(regular) == 0 {
		return 0, nil
	}
	dir, err := wailsRuntime.OpenDirectoryDialog(a.ctx, wailsRuntime.OpenDialogOptions{
		Title: "选择保存全部附件的文件夹",
	})
	if err != nil || dir == "" {
		return 0, err
	}
	saved := 0
	for _, meta := range regular {
		att, err := a.store.FetchAttachmentBytes(meta.ID)
		if err != nil || len(att.RawData) == 0 {
			continue
		}
		base := sanitizeFilename(att.Filename, "attachment.bin")
		dest := filepath.Join(dir, base)
		if _, err := os.Stat(dest); err == nil {
			ext := filepath.Ext(base)
			stem := strings.TrimSuffix(base, ext)
			for i := 2; i < 1000; i++ {
				cand := filepath.Join(dir, fmt.Sprintf("%s (%d)%s", stem, i, ext))
				if _, err := os.Stat(cand); os.IsNotExist(err) {
					dest = cand
					break
				}
			}
		}
		if err := os.WriteFile(dest, att.RawData, 0o644); err == nil {
			saved++
		}
	}
	return saved, nil
}

func formatRFC2822Addr(addr models.EmailAddress) string {
	if strings.TrimSpace(addr.Name) == "" {
		return fmt.Sprintf("<%s>", addr.Address)
	}
	return fmt.Sprintf("%s <%s>", mime.QEncoding.Encode("utf-8", addr.Name), addr.Address)
}

func formatRFC2822AddrList(list []models.EmailAddress) string {
	out := make([]string, 0, len(list))
	for _, a := range list {
		if strings.TrimSpace(a.Address) != "" {
			out = append(out, formatRFC2822Addr(a))
		}
	}
	return strings.Join(out, ", ")
}

func wrapBase64(data []byte) string {
	enc := base64.StdEncoding.EncodeToString(data)
	var b strings.Builder
	for i := 0; i < len(enc); i += 76 {
		end := i + 76
		if end > len(enc) {
			end = len(enc)
		}
		b.WriteString(enc[i:end])
		b.WriteString("\r\n")
	}
	return b.String()
}

func (a *App) ExportMessageEML(messageID string) (string, error) {
	msg, err := a.store.FetchMessageDetail(messageID)
	if err != nil {
		return "", err
	}
	msg = a.ensureBodyLoaded(msg)
	defaultName := sanitizeFilename(msg.Subject, "email") + ".eml"
	dest, err := wailsRuntime.SaveFileDialog(a.ctx, wailsRuntime.SaveDialogOptions{
		DefaultFilename: defaultName,
		Title:           "导出邮件 (.eml)",
		Filters: []wailsRuntime.FileFilter{
			{DisplayName: "Email Message (*.eml)", Pattern: "*.eml"},
		},
	})
	if err != nil || dest == "" {
		return "", err
	}

	var b strings.Builder
	b.WriteString("From: " + formatRFC2822Addr(msg.From) + "\r\n")
	if toStr := formatRFC2822AddrList(msg.To); toStr != "" {
		b.WriteString("To: " + toStr + "\r\n")
	}
	if ccStr := formatRFC2822AddrList(msg.Cc); ccStr != "" {
		b.WriteString("Cc: " + ccStr + "\r\n")
	}
	b.WriteString("Subject: " + mime.QEncoding.Encode("utf-8", msg.Subject) + "\r\n")
	b.WriteString("Date: " + msg.Date.Format(time.RFC1123Z) + "\r\n")
	if msg.MessageIDHeader != "" {
		b.WriteString("Message-ID: " + msg.MessageIDHeader + "\r\n")
	}
	b.WriteString("MIME-Version: 1.0\r\n")

	var loadedAtts []*models.MailAttachment
	for _, meta := range msg.Attachments {
		if att, err := a.store.FetchAttachmentBytes(meta.ID); err == nil && len(att.RawData) > 0 {
			loadedAtts = append(loadedAtts, att)
		}
	}

	mixedBoundary := "unimail_mixed_" + uuid.NewString()[:12]
	altBoundary := "unimail_alt_" + uuid.NewString()[:12]

	writeBodyPart := func(target *strings.Builder) {
		if msg.HTMLBody != "" {
			target.WriteString(fmt.Sprintf("Content-Type: multipart/alternative; boundary=\"%s\"\r\n\r\n", altBoundary))
			target.WriteString(fmt.Sprintf("--%s\r\nContent-Type: text/plain; charset=utf-8\r\nContent-Transfer-Encoding: base64\r\n\r\n%s\r\n", altBoundary, wrapBase64([]byte(msg.TextBody))))
			target.WriteString(fmt.Sprintf("--%s\r\nContent-Type: text/html; charset=utf-8\r\nContent-Transfer-Encoding: base64\r\n\r\n%s\r\n", altBoundary, wrapBase64([]byte(msg.HTMLBody))))
			target.WriteString(fmt.Sprintf("--%s--\r\n", altBoundary))
		} else {
			target.WriteString("Content-Type: text/plain; charset=utf-8\r\nContent-Transfer-Encoding: base64\r\n\r\n")
			target.WriteString(wrapBase64([]byte(msg.TextBody)))
		}
	}

	if len(loadedAtts) > 0 {
		b.WriteString(fmt.Sprintf("Content-Type: multipart/mixed; boundary=\"%s\"\r\n\r\n", mixedBoundary))
		b.WriteString(fmt.Sprintf("--%s\r\n", mixedBoundary))
		writeBodyPart(&b)
		for _, att := range loadedAtts {
			mimeType := att.MIMEType
			if mimeType == "" {
				mimeType = "application/octet-stream"
			}
			encName := mime.QEncoding.Encode("utf-8", att.Filename)
			disp := "attachment"
			if att.IsInline {
				disp = "inline"
			}
			b.WriteString(fmt.Sprintf("\r\n--%s\r\n", mixedBoundary))
			b.WriteString(fmt.Sprintf("Content-Type: %s; name=\"%s\"\r\n", mimeType, encName))
			b.WriteString(fmt.Sprintf("Content-Disposition: %s; filename=\"%s\"\r\n", disp, encName))
			if att.ContentID != "" {
				b.WriteString(fmt.Sprintf("Content-ID: <%s>\r\n", strings.Trim(att.ContentID, "<>")))
			}
			b.WriteString("Content-Transfer-Encoding: base64\r\n\r\n")
			b.WriteString(wrapBase64(att.RawData))
		}
		b.WriteString(fmt.Sprintf("--%s--\r\n", mixedBoundary))
	} else {
		writeBodyPart(&b)
	}

	if err := os.WriteFile(dest, []byte(b.String()), 0o644); err != nil {
		return "", err
	}
	return dest, nil
}

// --- Rules, Contacts, Templates ---

func (a *App) GetRules() ([]models.MailRule, error) { return a.store.FetchRules() }

func (a *App) SaveRule(r models.MailRule) (models.MailRule, error) {
	if r.ID == "" {
		r.ID = uuid.NewString()
	}
	return r, a.store.UpsertRule(r)
}

func (a *App) DeleteRule(id string) error { return a.store.DeleteRule(id) }

func (a *App) RunRulesNow() (int, error) { return a.engine.RunRulesNow() }

func (a *App) GetContacts() ([]models.ContactSummary, error) { return a.store.FetchContacts() }

func (a *App) ToggleVIPContact(address string) (bool, error) {
	return a.store.ToggleVIPContact(address)
}

func (a *App) GetTemplates() ([]models.MailTemplate, error) {
	_ = a.store.EnsureBuiltInTemplates()
	return a.store.FetchTemplates()
}

func (a *App) SaveTemplate(t models.MailTemplate) (models.MailTemplate, error) {
	if t.ID == "" {
		t.ID = uuid.NewString()
	}
	return t, a.store.UpsertTemplate(t)
}

func (a *App) DeleteTemplate(id string) error { return a.store.DeleteTemplate(id) }

// --- Preferences & Privacy Lock ---

func (a *App) GetPreferences() models.AppPreferences {
	prefs := a.store.LoadPreferences()
	if runtime.GOOS == "windows" {
		prefs.AutoStart = getWindowsAutoStart()
	}
	return prefs
}

func (a *App) GetAutoStart() bool {
	return getWindowsAutoStart()
}

func (a *App) SetAutoStart(enabled bool) error {
	if err := setWindowsAutoStart(enabled); err != nil {
		return err
	}
	prefs := a.store.LoadPreferences()
	prefs.AutoStart = enabled
	return a.store.SavePreferences(prefs)
}

func (a *App) SavePreferences(prefs models.AppPreferences) error {
	if prefs.Language == "" {
		prefs.Language = "system"
	}
	if err := a.store.SavePreferences(prefs); err != nil {
		return err
	}
	if runtime.GOOS == "windows" {
		_ = setWindowsAutoStart(prefs.AutoStart)
	}
	SetTrayLanguage(prefs.Language)
	a.restartAutoSyncTimer()
	return nil
}

func (a *App) SetTrayLanguage(lang string) {
	SetTrayLanguage(lang)
}

func (a *App) SetPrivacyPIN(pin string) error {
	prefs := a.store.LoadPreferences()
	if strings.TrimSpace(pin) == "" {
		prefs.PrivacyPINHash = ""
		prefs.LockOnLaunch = false
	} else {
		prefs.PrivacyPINHash = security.HashPIN(pin)
	}
	return a.store.SavePreferences(prefs)
}

func (a *App) VerifyPrivacyPIN(pin string) bool {
	prefs := a.store.LoadPreferences()
	if prefs.PrivacyPINHash == "" {
		return true
	}
	return security.HashPIN(pin) == prefs.PrivacyPINHash
}

// --- Storage & Backup ---

func (a *App) GetStorageStatus() models.StorageStatus {
	accCnt, msgCnt, attCnt := a.store.Counts()
	var dbKB int64
	if st, err := os.Stat(a.store.DBPath()); err == nil {
		dbKB = st.Size() / 1024
	}
	return models.StorageStatus{
		ActiveDir:       a.dataDir,
		DefaultDir:      security.DefaultDataDir(),
		OneDriveDir:     security.DetectOneDriveDir(),
		DatabaseSizeKB:  dbKB,
		MessageCount:    msgCnt,
		AccountCount:    accCnt,
		AttachmentCount: attCnt,
		Backups:         security.ListBackups(a.dataDir),
	}
}

func (a *App) UpdateAccountMeta(accountID, displayName, color, signature string) error {
	accs, err := a.store.FetchAccounts()
	if err != nil {
		return err
	}
	for _, acc := range accs {
		if acc.ID == accountID {
			if strings.TrimSpace(displayName) != "" {
				acc.DisplayName = strings.TrimSpace(displayName)
			}
			if color != "" {
				acc.Color = models.AccountColor(color)
			}
			acc.Signature = signature
			return a.store.UpsertAccount(acc)
		}
	}
	return fmt.Errorf("未找到账号")
}

func (a *App) BatchAction(messageIDs []string, action string) (int, error) {
	if len(messageIDs) == 0 {
		return 0, nil
	}
	var snaps []models.MailMessage
	for _, id := range messageIDs {
		if m, _ := a.store.FetchMessageDetail(id); m != nil {
			snaps = append(snaps, *m)
		}
	}
	if action == "archive" {
		a.pushUndo(fmt.Sprintf("撤销批量操作 (%d 封)", len(snaps)), snaps, "", models.RoleArchive)
	} else if action == "delete" {
		a.pushUndo(fmt.Sprintf("撤销批量操作 (%d 封)", len(snaps)), snaps, "", models.RoleTrash)
	}
	folders, _ := a.store.FetchFolders()
	count := 0
	for _, m := range snaps {
		switch action {
		case "read":
			_ = a.store.UpdateMessageRead(m.ID, true)
			a.engine.SyncFlagRemote(m, `\Seen`, true)
		case "unread":
			_ = a.store.UpdateMessageRead(m.ID, false)
			a.engine.SyncFlagRemote(m, `\Seen`, false)
		case "star":
			_ = a.store.UpdateMessageStarred(m.ID, true)
			a.engine.SyncFlagRemote(m, `\Flagged`, true)
		case "archive":
			dest := m.AccountID + "::Archive"
			for _, f := range folders {
				if f.AccountID == m.AccountID && f.Role == models.RoleArchive {
					dest = f.ID
					break
				}
			}
			_ = a.store.MoveMessageFolder(m.ID, dest, models.RoleArchive)
		case "delete":
			if m.FolderRole == models.RoleTrash {
				_ = a.store.DeleteMessageHard(m.ID)
			} else {
				dest := m.AccountID + "::Trash"
				for _, f := range folders {
					if f.AccountID == m.AccountID && f.Role == models.RoleTrash {
						dest = f.ID
						break
					}
				}
				_ = a.store.MoveMessageFolder(m.ID, dest, models.RoleTrash)
			}
		}
		count++
	}
	a.refreshTrayUnread()
	eng := a.currentEngine()
	if action == "archive" && len(snaps) > 0 {
		batchSnaps := append([]models.MailMessage(nil), snaps...)
		a.scheduleUndoableRemoteMutation(func() {
			if eng != nil {
				eng.PushRemoteMove(batchSnaps, "", models.RoleArchive)
			}
		})
	} else if action == "delete" && len(snaps) > 0 {
		batchSnaps := append([]models.MailMessage(nil), snaps...)
		a.scheduleUndoableRemoteMutation(func() {
			if eng != nil {
				eng.PushRemoteDelete(batchSnaps)
			}
		})
	}
	return count, nil
}

func (a *App) ChooseAndMigrateStorageDir() (string, error) {
	dir, err := wailsRuntime.OpenDirectoryDialog(a.ctx, wailsRuntime.OpenDialogOptions{
		Title: "选择 UniMail 邮件数据存储目录",
	})
	if err != nil || dir == "" {
		return "", err
	}
	return a.MigrateStorageDirTo(dir)
}

func (a *App) MigrateStorageDirTo(targetDir string) (string, error) {
	targetDir = strings.TrimSpace(targetDir)
	if targetDir == "" {
		return "", fmt.Errorf("请先输入或选择目标目录")
	}
	// Safely stop auto-sync & IDLE watchers, checkpoint WAL & close live DB before copying
	a.stopAutoSyncTimer()
	a.mu.Lock()
	eng := a.engine
	st := a.store
	origDir := a.dataDir
	a.engine = nil
	a.store = nil
	a.mu.Unlock()

	if eng != nil {
		eng.StopIdleWatchers()
	}
	if st != nil {
		_ = st.CheckpointWAL()
		_ = st.Close()
	}
	if err := security.SetCustomDataDir(targetDir, true); err != nil {
		if a.openDataDir(origDir) == nil {
			if e := a.currentEngine(); e != nil {
				e.StartIdleWatchers()
			}
			a.restartAutoSyncTimer()
		}
		return "", err
	}
	if err := a.openDataDir(targetDir); err != nil {
		return "", err
	}
	if e := a.currentEngine(); e != nil {
		e.StartIdleWatchers()
	}
	a.restartAutoSyncTimer()
	return targetDir, nil
}

func (a *App) ResetStorageToDefault() (string, error) {
	def := security.DefaultDataDir()
	// Migrate FIRST while ActiveDataDir() still resolves to the custom directory!
	if _, err := a.MigrateStorageDirTo(def); err != nil {
		return "", err
	}
	// Then remove storage-pointer.json so future launches resolve directly to default directory.
	if err := security.ResetCustomDataDir(); err != nil {
		return "", err
	}
	return def, nil
}

func (a *App) UseOneDriveStorage() (string, error) {
	od := security.DetectOneDriveDir()
	if od == "" {
		return "", fmt.Errorf("未检测到本机 OneDrive 目录，请使用「浏览选择目录」指定任意云盘文件夹")
	}
	return a.MigrateStorageDirTo(od)
}

func (a *App) RestoreBackupNow(backupDir string) error {
	a.stopAutoSyncTimer()
	a.mu.Lock()
	eng := a.engine
	st := a.store
	curDir := a.dataDir
	a.engine = nil
	a.store = nil
	a.mu.Unlock()

	if eng != nil {
		eng.StopIdleWatchers()
	}
	if st != nil {
		_ = st.CheckpointWAL()
		_ = st.Close()
	}
	if err := security.RestoreBackupSnapshot(backupDir, curDir); err != nil {
		if a.openDataDir(curDir) == nil {
			if e := a.currentEngine(); e != nil {
				e.StartIdleWatchers()
			}
			a.restartAutoSyncTimer()
		}
		return err
	}
	if err := a.openDataDir(curDir); err != nil {
		return err
	}
	if e := a.currentEngine(); e != nil {
		e.StartIdleWatchers()
	}
	a.restartAutoSyncTimer()
	return nil
}

func (a *App) CreateBackupNow() (string, error) {
	return security.CreateBackupSnapshot(a.dataDir, a.store.BackupTo)
}

func (a *App) CompactDatabase() (map[string]int64, error) {
	before, after, err := a.store.CompactDatabase()
	if err != nil {
		return nil, err
	}
	saved := before - after
	if saved < 0 {
		saved = 0
	}
	return map[string]int64{
		"beforeBytes": before,
		"afterBytes":  after,
		"savedBytes":  saved,
	}, nil
}

func (a *App) OpenDataFolder() error {
	switch runtime.GOOS {
	case "windows":
		return exec.Command("explorer", a.dataDir).Start()
	case "darwin":
		return exec.Command("open", a.dataDir).Start()
	default:
		return exec.Command("xdg-open", a.dataDir).Start()
	}
}

func (a *App) stageUpdateInBackground(rel services.UpdateRelease) {
	a.updateMu.Lock()
	if a.stagedUpdateRelease != nil && a.stagedUpdateRelease.Version == rel.Version && a.stagedUpdatePath != "" {
		if _, err := os.Stat(a.stagedUpdatePath); err == nil {
			a.updateMu.Unlock()
			if a.ctx != nil {
				wailsRuntime.EventsEmit(a.ctx, "app:update-ready", services.UpdateCheckResult{
					HasUpdate:      true,
					CurrentVersion: models.AppVersion,
					CurrentBuild:   models.AppBuild,
					Release:        &rel,
					ReadyToRestart: true,
					Message:        fmt.Sprintf("UniMail v%s 已下载就绪，重启即可生效", rel.Version),
				})
			}
			return
		}
	}
	if a.stagingUpdate {
		a.updateMu.Unlock()
		return
	}
	a.stagingUpdate = true
	a.updateMu.Unlock()

	go func() {
		defer func() {
			a.updateMu.Lock()
			a.stagingUpdate = false
			a.updateMu.Unlock()
		}()
		ctx, cancel := context.WithTimeout(context.Background(), 3*time.Minute)
		defer cancel()
		stagedPath, isPortable, err := services.StageUpdateWithProgress(ctx, rel, func(p services.UpdateProgress) {
			if a.ctx != nil {
				wailsRuntime.EventsEmit(a.ctx, "app:update-progress", p)
			}
		})
		if err != nil {
			return
		}
		relCopy := rel
		a.updateMu.Lock()
		a.stagedUpdatePath = stagedPath
		a.stagedUpdatePortable = isPortable
		a.stagedUpdateRelease = &relCopy
		a.updateMu.Unlock()

		SetTrayUpdateReady(relCopy.Version)
		ShowTrayNotification(
			fmt.Sprintf("UniMail v%s 已下载就绪", relCopy.Version),
			"点击系统托盘或应用顶部横幅「立即重启更新」即可秒速升级",
		)

		if a.ctx != nil {
			wailsRuntime.EventsEmit(a.ctx, "app:update-ready", services.UpdateCheckResult{
				HasUpdate:      true,
				CurrentVersion: models.AppVersion,
				CurrentBuild:   models.AppBuild,
				Release:        &relCopy,
				ReadyToRestart: true,
				Message:        fmt.Sprintf("UniMail v%s 已下载就绪，重启即可生效", rel.Version),
			})
		}
	}()
}

func (a *App) startAutoUpdateChecker() {
	go func() {
		select {
		case <-time.After(5 * time.Second):
		case <-a.ctx.Done():
			return
		}
		for {
			ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
			res, err := services.CheckForUpdates(ctx)
			cancel()
			if err == nil && res.HasUpdate && res.Release != nil && a.ctx != nil {
				wailsRuntime.EventsEmit(a.ctx, "app:update-available", res)
				a.stageUpdateInBackground(*res.Release)
			}
			select {
			case <-time.After(6 * time.Hour):
			case <-a.ctx.Done():
				return
			}
		}
	}()
}

func (a *App) CheckForUpdates() (services.UpdateCheckResult, error) {
	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()
	res, err := services.CheckForUpdates(ctx)
	if err == nil && res.HasUpdate && res.Release != nil {
		a.updateMu.Lock()
		ready := a.stagedUpdateRelease != nil && a.stagedUpdateRelease.Version == res.Release.Version && a.stagedUpdatePath != ""
		a.updateMu.Unlock()
		res.ReadyToRestart = ready
		if a.ctx != nil {
			wailsRuntime.EventsEmit(a.ctx, "app:update-available", res)
		}
		if !ready {
			a.stageUpdateInBackground(*res.Release)
		}
	}
	return res, err
}

func (a *App) ApplyStagedUpdateAndRestart() error {
	a.updateMu.Lock()
	stagedPath := a.stagedUpdatePath
	isPortable := a.stagedUpdatePortable
	rel := a.stagedUpdateRelease
	a.updateMu.Unlock()

	if stagedPath == "" {
		ctx, cancel := context.WithTimeout(context.Background(), 3*time.Minute)
		defer cancel()
		checkRes, err := services.CheckForUpdates(ctx)
		if err != nil {
			return err
		}
		if !checkRes.HasUpdate || checkRes.Release == nil {
			return fmt.Errorf("当前已是最新版本")
		}
		stagedPath, isPortable, err = services.StageUpdateWithProgress(ctx, *checkRes.Release, func(p services.UpdateProgress) {
			if a.ctx != nil {
				wailsRuntime.EventsEmit(a.ctx, "app:update-progress", p)
			}
		})
		if err != nil {
			return err
		}
		rel = checkRes.Release
	}
	_ = rel
	if err := services.ApplyStagedUpdate(stagedPath, isPortable); err != nil {
		return err
	}
	go func() {
		time.Sleep(250 * time.Millisecond)
		a.QuitApplication()
	}()
	return nil
}

func (a *App) DownloadAndInstallUpdate(downloadURL, expectedSHA256 string) (string, error) {
	if err := services.ValidateUpdateURL(downloadURL); err != nil {
		return "", err
	}
	reqSHA := strings.ToLower(strings.TrimSpace(expectedSHA256))
	if reqSHA == "" {
		return "", fmt.Errorf("更新包缺少有效的 SHA-256 校验值，已拒绝安装")
	}

	a.updateMu.Lock()
	stagedPath := a.stagedUpdatePath
	isPortable := a.stagedUpdatePortable
	stagedRel := a.stagedUpdateRelease
	a.updateMu.Unlock()

	matchesStaged := false
	if stagedPath != "" && stagedRel != nil {
		if isPortable {
			matchesStaged = strings.TrimSpace(stagedRel.PortableURL) == strings.TrimSpace(downloadURL) &&
				strings.EqualFold(strings.TrimSpace(stagedRel.PortableSHA256), reqSHA)
		} else {
			matchesStaged = strings.TrimSpace(stagedRel.DownloadURL) == strings.TrimSpace(downloadURL) &&
				strings.EqualFold(strings.TrimSpace(stagedRel.SHA256), reqSHA)
		}
	}

	if matchesStaged {
		if _, err := os.Stat(stagedPath); err == nil {
			if err := services.ApplyStagedUpdate(stagedPath, isPortable); err != nil {
				return stagedPath, err
			}
			go func() {
				time.Sleep(250 * time.Millisecond)
				a.QuitApplication()
			}()
			return stagedPath, nil
		}
	}

	ctx, cancel := context.WithTimeout(context.Background(), 3*time.Minute)
	defer cancel()
	dest, err := services.DownloadAndLaunchInstaller(ctx, downloadURL, expectedSHA256)
	if err != nil {
		return dest, err
	}
	go func() {
		time.Sleep(350 * time.Millisecond)
		a.QuitApplication()
	}()
	return dest, nil
}

// --- Native MCP Info ---

func (a *App) GetMCPInfo() models.MCPInfo {
	exe, _ := os.Executable()
	exeDir := filepath.Dir(exe)
	binName := "unimail-mcp"
	if runtime.GOOS == "windows" {
		binName = "unimail-mcp.exe"
	}
	cand := filepath.Join(exeDir, binName)
	exists := false
	if st, err := os.Stat(cand); err == nil && !st.IsDir() {
		exists = true
	} else if runtime.GOOS == "windows" {
		localApp := os.Getenv("LOCALAPPDATA")
		if localApp != "" {
			cand = filepath.Join(localApp, "Programs", "UniMail", "unimail-mcp.exe")
			if st2, err2 := os.Stat(cand); err2 == nil && !st2.IsDir() {
				exists = true
			}
		} else {
			cand = `%LOCALAPPDATA%\Programs\UniMail\unimail-mcp.exe`
		}
	}

	cfg := map[string]any{
		"mcpServers": map[string]any{
			"unimail": map[string]any{
				"command": cand,
			},
		},
	}
	raw, _ := json.MarshalIndent(cfg, "", "  ")
	return models.MCPInfo{
		BinaryPath:   cand,
		BinaryExists: exists,
		ConfigJSON:   string(raw),
		ToolCount:    len(services.MCPToolSchemas()),
	}
}
