package services

import (
	"context"
	"encoding/base64"
	"errors"
	"fmt"
	"strings"
	"sync"
	"time"

	"github.com/google/uuid"

	"unimail-mobilecore/internal/models"
	"unimail-mobilecore/internal/protocols"
	"unimail-mobilecore/internal/security"
	"unimail-mobilecore/internal/store"
)

type SyncEngine struct {
	store           *store.MailStore
	vault           *security.Vault
	onNotify        func(event string, payload any)
	mu              sync.Mutex
	idleStops       map[string]context.CancelFunc
	activeIdleConns map[string]*protocols.IMAPClient
	preemptedIdle   map[string]bool
	msGates         map[string]chan struct{}
	syncing         map[string]bool
	oauthMu         map[string]*sync.Mutex
}

func NewSyncEngine(st *store.MailStore, v *security.Vault, onNotify func(string, any)) *SyncEngine {
	return &SyncEngine{
		store:           st,
		vault:           v,
		onNotify:        onNotify,
		idleStops:       make(map[string]context.CancelFunc),
		activeIdleConns: make(map[string]*protocols.IMAPClient),
		preemptedIdle:   make(map[string]bool),
		msGates:         make(map[string]chan struct{}),
		syncing:         make(map[string]bool),
		oauthMu:         make(map[string]*sync.Mutex),
	}
}

func IsMicrosoftIMAPAccount(acc models.MailAccount) bool {
	p := strings.ToLower(strings.TrimSpace(acc.ProviderID))
	switch p {
	case "outlook", "office365", "microsoft", "hotmail", "live":
		return true
	}
	host := strings.ToLower(strings.TrimSpace(acc.IMAPHost))
	return strings.Contains(host, "office365.com") ||
		strings.Contains(host, "outlook.com") ||
		strings.Contains(host, "hotmail.com") ||
		strings.Contains(host, "live.com")
}

func (e *SyncEngine) getMicrosoftGate(accountID string) chan struct{} {
	e.mu.Lock()
	defer e.mu.Unlock()
	if e.msGates == nil {
		e.msGates = make(map[string]chan struct{})
	}
	ch, ok := e.msGates[accountID]
	if !ok {
		ch = make(chan struct{}, 1)
		e.msGates[accountID] = ch
	}
	return ch
}

func (e *SyncEngine) acquireMicrosoftGate(ctx context.Context, accountID string) (func(), error) {
	gate := e.getMicrosoftGate(accountID)
	select {
	case gate <- struct{}{}:
		var once sync.Once
		return func() {
			once.Do(func() { <-gate })
		}, nil
	case <-ctx.Done():
		return nil, ctx.Err()
	}
}

func (e *SyncEngine) waitMicrosoftGateFree(ctx context.Context, accountID string) error {
	gate := e.getMicrosoftGate(accountID)
	select {
	case gate <- struct{}{}:
		<-gate
		return nil
	case <-ctx.Done():
		return ctx.Err()
	}
}

func (e *SyncEngine) preemptMicrosoftIdle(ctx context.Context, accountID string) {
	e.mu.Lock()
	idleCli := e.activeIdleConns[accountID]
	if idleCli != nil {
		delete(e.activeIdleConns, accountID)
		if e.preemptedIdle == nil {
			e.preemptedIdle = make(map[string]bool)
		}
		e.preemptedIdle[accountID] = true
	}
	e.mu.Unlock()
	if idleCli != nil {
		_ = idleCli.ForceClose()
		// Brief cool-down so Exchange Online releases the closed IDLE session slot
		_ = sleepWithContext(ctx, 350*time.Millisecond)
	}
}

func (e *SyncEngine) getOAuthLock(accountID string) *sync.Mutex {
	e.mu.Lock()
	defer e.mu.Unlock()
	if e.oauthMu == nil {
		e.oauthMu = make(map[string]*sync.Mutex)
	}
	m, ok := e.oauthMu[accountID]
	if !ok {
		m = &sync.Mutex{}
		e.oauthMu[accountID] = m
	}
	return m
}

// ShouldSkipUnchangedFolderSearch returns true when EXAMINE metadata proves a non-INBOX/Archive
// folder has no new UIDs and our local window is already complete (avoids redundant UID SEARCH ALL).
func ShouldSkipUnchangedFolderSearch(
	role models.FolderRole,
	storedUIDValidity, remoteUIDValidity, maxLocalUID, remoteUIDNext uint32,
	localCount, remoteExists, windowLimit int,
) bool {
	if role == models.RoleInbox || role == models.RoleArchive {
		return false
	}
	if storedUIDValidity == 0 || remoteUIDValidity == 0 || storedUIDValidity != remoteUIDValidity {
		return false
	}
	if remoteExists == 0 && localCount == 0 {
		return true
	}
	if maxLocalUID == 0 {
		return false
	}
	expectedWindow := remoteExists
	if expectedWindow > windowLimit {
		expectedWindow = windowLimit
	}
	if localCount < expectedWindow {
		return false
	}
	if remoteUIDNext > 0 && remoteUIDNext <= maxLocalUID+1 {
		return true
	}
	return false
}

func (e *SyncEngine) checkUIDValidity(folderID string, uidValidity uint32) {
	if uidValidity == 0 {
		return
	}
	stored := e.store.GetFolderUIDValidity(folderID)
	if stored > 0 && stored != uidValidity {
		_ = e.store.ResetFolderForUIDValidityChange(folderID, uidValidity)
	} else if stored == 0 {
		_ = e.store.SetFolderUIDValidity(folderID, uidValidity)
	}
}

func (e *SyncEngine) emit(event string, payload any) {
	if e.onNotify != nil {
		e.onNotify(event, payload)
	}
}

func IsRetryableXOAuth2Error(err error) bool {
	if err == nil {
		return false
	}
	lower := strings.ToLower(err.Error())
	return strings.Contains(lower, "user is authenticated but not connected") ||
		strings.Contains(lower, "xoauth2") ||
		strings.Contains(lower, "authenticate") ||
		strings.Contains(lower, "not connected") ||
		strings.Contains(lower, "535")
}

func isOutlookNotConnectedError(err error) bool {
	if err == nil {
		return false
	}
	return strings.Contains(strings.ToLower(err.Error()), "user is authenticated but not connected")
}

func sleepWithContext(ctx context.Context, d time.Duration) error {
	t := time.NewTimer(d)
	defer t.Stop()
	select {
	case <-ctx.Done():
		return ctx.Err()
	case <-t.C:
		return nil
	}
}

func (e *SyncEngine) resolveAuth(ctx context.Context, acc models.MailAccount) (password string, oauthToken string, err error) {
	pw, tok, _, err := e.resolveAuthWithOptions(ctx, acc, false)
	return pw, tok, err
}

func (e *SyncEngine) resolveAuthWithOptions(ctx context.Context, acc models.MailAccount, forceRefresh bool) (password string, oauthToken string, tokenEmail string, err error) {
	if acc.AuthMethod == models.AuthOAuth2 {
		accLock := e.getOAuthLock(acc.ID)
		accLock.Lock()
		defer accLock.Unlock()

		bundle, ok := e.vault.GetOAuthTokens(acc.ID)
		if !ok {
			return "", "", "", fmt.Errorf("未找到账号 %s 的 OAuth 令牌，请重新授权", acc.EmailAddress)
		}
		if forceRefresh || bundle.IsExpired() {
			if bundle.RefreshToken == "" {
				return "", "", "", fmt.Errorf("账号 %s 的 OAuth 令牌已过期，请重新授权", acc.EmailAddress)
			}
			refreshed, refErr := protocols.RefreshOAuthToken(ctx, *bundle)
			if refErr != nil {
				return "", "", "", fmt.Errorf("刷新账号 %s 的 OAuth 令牌失败: %w", acc.EmailAddress, refErr)
			}
			if saveErr := e.vault.SaveOAuthTokens(acc.ID, *refreshed); saveErr != nil {
				return "", "", "", fmt.Errorf("保存刷新后的 OAuth 令牌失败: %w", saveErr)
			}
			bundle = refreshed
		}
		return "", bundle.AccessToken, strings.TrimSpace(bundle.Email), nil
	}
	pw, ok := e.vault.GetPassword(acc.ID)
	if !ok {
		return "", "", "", fmt.Errorf("未找到账号 %s 的本地加密密码", acc.EmailAddress)
	}
	return pw, "", "", nil
}

func (e *SyncEngine) connectIMAP(ctx context.Context, acc models.MailAccount) (*protocols.IMAPClient, error) {
	return e.connectIMAPInternal(ctx, acc, false)
}

func (e *SyncEngine) connectIMAPInternal(ctx context.Context, acc models.MailAccount, forIdle bool) (*protocols.IMAPClient, error) {
	var releaseGate func()
	if !forIdle && IsMicrosoftIMAPAccount(acc) {
		rel, err := e.acquireMicrosoftGate(ctx, acc.ID)
		if err != nil {
			return nil, err
		}
		releaseGate = rel
		e.preemptMicrosoftIdle(ctx, acc.ID)
	}

	cleanupGate := func() {
		if releaseGate != nil {
			releaseGate()
			releaseGate = nil
		}
	}

	pw, tok, _, err := e.resolveAuthWithOptions(ctx, acc, false)
	if err != nil {
		cleanupGate()
		return nil, err
	}
	cli, err := protocols.DialIMAP(ctx, acc.IMAPHost, acc.IMAPPort, acc.IMAPSecurity)
	if err != nil {
		cleanupGate()
		return nil, err
	}
	if acc.AuthMethod == models.AuthOAuth2 {
		err = cli.AuthenticateXOAuth2(acc.EmailAddress, tok)
	} else {
		err = cli.Login(acc.EmailAddress, pw, acc.RequiresIMAPID)
	}
	if err == nil {
		if releaseGate != nil {
			cli.SetOnClose(releaseGate)
		}
		return cli, nil
	}
	_ = cli.ForceClose()

	// Exchange Online (outlook.office365.com) periodically returns transient
	// `NO User is authenticated but not connected.` due to backend mailbox routing hiccups,
	// short-term session throttling, or truncated refresh scopes.
	// Refresh the OAuth token ONCE, then reuse it across up to 4 fresh TLS sockets with
	// progressive backoff (5 total attempts) without hammering Microsoft's token endpoint.
	if acc.AuthMethod != models.AuthOAuth2 || !IsRetryableXOAuth2Error(err) {
		cleanupGate()
		return nil, err
	}
	if waitErr := sleepWithContext(ctx, 1000*time.Millisecond); waitErr != nil {
		cleanupGate()
		return nil, waitErr
	}
	_, freshTok, tokenEmail, refErr := e.resolveAuthWithOptions(ctx, acc, true)
	if refErr != nil {
		cleanupGate()
		return nil, refErr
	}

	alternateUser := acc.EmailAddress
	if tokenEmail != "" && strings.Contains(tokenEmail, "@") && !strings.EqualFold(tokenEmail, acc.EmailAddress) {
		alternateUser = tokenEmail
	}

	retryBackoffs := []time.Duration{
		0,
		1800 * time.Millisecond,
		2600 * time.Millisecond,
		3500 * time.Millisecond,
	}
	lastErr := err
	for idx, waitDur := range retryBackoffs {
		if waitDur > 0 {
			if waitErr := sleepWithContext(ctx, waitDur); waitErr != nil {
				cleanupGate()
				return nil, waitErr
			}
		}
		attemptUser := acc.EmailAddress
		if idx == 0 {
			attemptUser = alternateUser
		}
		retryCli, dialErr := protocols.DialIMAP(ctx, acc.IMAPHost, acc.IMAPPort, acc.IMAPSecurity)
		if dialErr != nil {
			lastErr = dialErr
			continue
		}
		retryErr := retryCli.AuthenticateXOAuth2(attemptUser, freshTok)
		if retryErr == nil {
			if releaseGate != nil {
				retryCli.SetOnClose(releaseGate)
			}
			return retryCli, nil
		}
		_ = retryCli.ForceClose()
		lastErr = retryErr
		if !isOutlookNotConnectedError(retryErr) {
			cleanupGate()
			return nil, retryErr
		}
	}

	cleanupGate()
	return nil, lastErr
}

func (e *SyncEngine) TestConnection(ctx context.Context, acc models.MailAccount, rawPassword, oauthToken string) error {
	cli, err := protocols.DialIMAP(ctx, acc.IMAPHost, acc.IMAPPort, acc.IMAPSecurity)
	if err != nil {
		return err
	}
	defer cli.Close()
	if acc.AuthMethod == models.AuthOAuth2 && oauthToken != "" {
		return cli.AuthenticateXOAuth2(acc.EmailAddress, oauthToken)
	}
	return cli.Login(acc.EmailAddress, rawPassword, acc.RequiresIMAPID)
}

func (e *SyncEngine) SyncAllAccounts(ctx context.Context) (int, error) {
	accounts, err := e.store.FetchAccounts()
	if err != nil {
		return 0, err
	}
	var (
		wg       sync.WaitGroup
		resMu    sync.Mutex
		totalNew int
		lastErr  error
	)
	for _, acc := range accounts {
		if !acc.IsEnabled || acc.IsDemo {
			continue
		}
		wg.Add(1)
		go func(a models.MailAccount) {
			defer wg.Done()
			n, syncErr := e.SyncAccount(ctx, a)
			resMu.Lock()
			totalNew += n
			if syncErr != nil {
				lastErr = syncErr
			}
			resMu.Unlock()
		}(acc)
	}
	wg.Wait()
	return totalNew, lastErr
}

func (e *SyncEngine) SyncAccount(ctx context.Context, acc models.MailAccount) (int, error) {
	if acc.IsDemo {
		return 0, nil
	}
	e.mu.Lock()
	if e.syncing[acc.ID] {
		e.mu.Unlock()
		return 0, nil
	}
	e.syncing[acc.ID] = true
	e.mu.Unlock()
	defer func() {
		e.mu.Lock()
		delete(e.syncing, acc.ID)
		e.mu.Unlock()
	}()

	e.emit("mail:sync-status", map[string]any{"accountId": acc.ID, "status": "syncing", "error": ""})

	cli, err := e.connectIMAP(ctx, acc)
	if err != nil {
		_ = e.store.UpdateAccountSyncStatus(acc.ID, nil, err.Error())
		e.emit("mail:sync-status", map[string]any{"accountId": acc.ID, "status": "error", "error": err.Error()})
		return 0, err
	}
	defer func() {
		if cli != nil {
			_ = cli.Close()
		}
	}()

	folders, err := cli.ListFolders(acc.ID)
	if err != nil {
		_ = e.store.UpdateAccountSyncStatus(acc.ID, nil, err.Error())
		e.emit("mail:sync-status", map[string]any{"accountId": acc.ID, "status": "error", "error": err.Error()})
		return 0, err
	}
	if err := e.store.UpsertFolders(folders); err != nil {
		return 0, err
	}

	rules, _ := e.store.FetchRules()
	newCount := 0
	latestSubject := ""

	// Prioritize INBOX first so new mail appears immediately within 1-2s, then standard + custom folders
	ordered := make([]models.MailFolder, 0, len(folders))
	for _, f := range folders {
		if f.Role == models.RoleInbox {
			ordered = append(ordered, f)
		}
	}
	for _, f := range folders {
		if f.Role == models.RoleSent || f.Role == models.RoleDrafts || f.Role == models.RoleArchive || f.Role == models.RoleAllMail || f.Role == models.RoleTrash || f.Role == models.RoleJunk {
			ordered = append(ordered, f)
		}
	}
	customCount := 0
	for _, f := range folders {
		if f.Role == models.RoleCustom && customCount < 80 {
			ordered = append(ordered, f)
			customCount++
		}
	}

	reconciledTotal := 0
	for _, f := range ordered {
		if ctx.Err() != nil {
			break
		}
		if err := cli.Examine(f.IMAPName); err != nil {
			continue
		}
		storedValidity := e.store.GetFolderUIDValidity(f.ID)
		remoteValidity := cli.LastUIDValidity()
		remoteExists := cli.LastExists()
		remoteUIDNext := cli.LastUIDNext()
		e.checkUIDValidity(f.ID, remoteValidity)

		existing := e.store.ExistingUIDs(f.ID)
		windowLimit := 500
		if f.Role != models.RoleInbox {
			windowLimit = 300
		}
		if f.Role == models.RoleCustom {
			windowLimit = 200
		}
		var maxLocalUID uint32
		for u := range existing {
			if u > maxLocalUID {
				maxLocalUID = u
			}
		}
		if ShouldSkipUnchangedFolderSearch(f.Role, storedValidity, remoteValidity, maxLocalUID, remoteUIDNext, len(existing), remoteExists, windowLimit) {
			continue
		}

		uids, err := cli.UIDSearchAll()
		if err != nil {
			continue
		}
		liveUIDs := make(map[uint32]bool, len(uids))
		for _, u := range uids {
			liveUIDs[u] = true
		}

		// True set-difference header-first sync (1 KB/email = 1000x faster, never times out on huge mailboxes!)
		winStart := len(uids) - windowLimit
		if winStart < 0 {
			winStart = 0
		}
		var toFetch []uint32
		for _, u := range uids[winStart:] {
			if !existing[u] {
				toFetch = append(toFetch, u)
			}
		}

		folderHadErr := false
		if len(toFetch) > 0 {
			// Reverse order so newest emails appear in the VERY FIRST chunk (instant gratification!)
			for i, j := 0, len(toFetch)-1; i < j; i, j = i+1, j-1 {
				toFetch[i], toFetch[j] = toFetch[j], toFetch[i]
			}
			const chunkSize = 50
			for start := 0; start < len(toFetch); start += chunkSize {
				if ctx.Err() != nil {
					break
				}
				end := start + chunkSize
				if end > len(toFetch) {
					end = len(toFetch)
				}
				chunk := toFetch[start:end]
				rawMsgs, fetchErr := cli.UIDFetchHeaders(chunk)
				gotUIDs := make(map[uint32]bool, len(rawMsgs))
				for _, rm := range rawMsgs {
					gotUIDs[rm.UID] = true
				}
				if fetchErr != nil {
					folderHadErr = true
					_ = cli.Close()
					cli = nil
					if reCli, rErr := e.connectIMAP(ctx, acc); rErr == nil {
						cli = reCli
						if cli.Examine(f.IMAPName) == nil {
							var retryUIDs []uint32
							for _, u := range chunk {
								if !gotUIDs[u] {
									retryUIDs = append(retryUIDs, u)
								}
							}
							// Retry missing UIDs in smaller chunks of 10
							for rs := 0; rs < len(retryUIDs) && ctx.Err() == nil; rs += 10 {
								re := rs + 10
								if re > len(retryUIDs) {
									re = len(retryUIDs)
								}
								if retryMsgs, sErr := cli.UIDFetchHeaders(retryUIDs[rs:re]); sErr == nil && len(retryMsgs) > 0 {
									rawMsgs = append(rawMsgs, retryMsgs...)
								}
							}
						}
					}
				}
				var batch []models.MailMessage
				var ruleReadMsgs, ruleStarMsgs, ruleDeleteMsgs []models.MailMessage
				type ruleMoveItem struct {
					orig       models.MailMessage
					targetID   string
					targetRole models.FolderRole
				}
				var ruleMoves []ruleMoveItem
				for _, rm := range rawMsgs {
					msg := buildHeaderMessage(acc.ID, f, rm)
					if f.Role == models.RoleInbox {
						orig := msg
						e.applyRulesToIncoming(&msg, rules, folders)
						if msg.IsRead && !orig.IsRead {
							ruleReadMsgs = append(ruleReadMsgs, orig)
						}
						if msg.IsStarred && !orig.IsStarred {
							ruleStarMsgs = append(ruleStarMsgs, orig)
						}
						if msg.FolderID != orig.FolderID || msg.FolderRole != orig.FolderRole {
							if msg.FolderRole == models.RoleTrash {
								ruleDeleteMsgs = append(ruleDeleteMsgs, orig)
							} else {
								ruleMoves = append(ruleMoves, ruleMoveItem{orig: orig, targetID: msg.FolderID, targetRole: msg.FolderRole})
							}
							msg.UID = 0
						}
						if latestSubject == "" {
							latestSubject = msg.Subject
						}
					}
					batch = append(batch, msg)
				}
				if len(batch) > 0 {
					if err := e.store.UpsertMessages(batch); err == nil {
						newCount += len(batch)
						e.emit("mail:synced", map[string]any{"accountId": acc.ID, "newCount": len(batch)})
					}
				}
				if len(ruleReadMsgs) > 0 {
					go e.PushRemoteBatchFlags(ruleReadMsgs, `\Seen`, true)
				}
				if len(ruleStarMsgs) > 0 {
					go e.PushRemoteBatchFlags(ruleStarMsgs, `\Flagged`, true)
				}
				if len(ruleDeleteMsgs) > 0 {
					go e.PushRemoteDelete(ruleDeleteMsgs)
				}
				for _, mv := range ruleMoves {
					mv := mv
					go e.PushRemoteMove([]models.MailMessage{mv.orig}, mv.targetID, mv.targetRole)
				}
				if cli == nil {
					break
				}
			}
		}

		// Never prefetch full bodies for unread messages during background sync (prevents any server-side \Seen quirk
		// and keeps sync lightning-fast; full bodies hydrate on demand in read-only EXAMINE mode when opened).

		// Bidirectional reconciliation: mirror remote deletions & \Seen/\Flagged changes from phone/Mac/webmail
		if len(existing) > 0 && !folderHadErr && cli != nil {
			flagWindowStart := len(uids) - 200
			if flagWindowStart < 0 {
				flagWindowStart = 0
			}
			flagMap := make(map[uint32][2]bool)
			if len(uids) > 0 {
				if remoteFlags, fErr := cli.UIDFetchFlags(uids[flagWindowStart:]); fErr == nil {
					for u, fl := range remoteFlags {
						flagMap[u] = [2]bool{fl.IsRead, fl.IsStarred}
					}
				}
			}
			if ch, rErr := e.store.ReconcileFolderState(f.ID, liveUIDs, true, flagMap); rErr == nil && ch > 0 {
				reconciledTotal += ch
			}
		}
		if cli == nil {
			break
		}
	}

	now := time.Now()
	_ = e.store.UpdateAccountSyncStatus(acc.ID, &now, "")
	e.store.CheckpointWALIfNeeded(1 << 20)
	e.emit("mail:sync-status", map[string]any{"accountId": acc.ID, "status": "done", "error": ""})
	e.emit("mail:synced", map[string]any{"accountId": acc.ID, "newCount": newCount, "reconciled": reconciledTotal})
	if newCount > 0 {
		e.emit("mail:new-arrivals", map[string]any{
			"accountName":   acc.DisplayName,
			"accountEmail":  acc.EmailAddress,
			"count":         newCount,
			"latestSubject": latestSubject,
		})
	}
	return newCount, nil
}

func buildHeaderMessage(accountID string, folder models.MailFolder, rm protocols.IMAPRawMessage) models.MailMessage {
	msgID := fmt.Sprintf("%s::%d", folder.ID, rm.UID)
	raw := rm.Raw
	if !strings.HasSuffix(string(raw), "\r\n\r\n") && !strings.HasSuffix(string(raw), "\n\n") {
		raw = append(append([]byte{}, raw...), '\r', '\n', '\r', '\n')
	}
	parsed := protocols.ParseRawMessage(msgID, raw)
	hasAttHint := strings.Contains(strings.ToLower(string(raw)), "multipart/mixed")
	return models.MailMessage{
		ID:              msgID,
		AccountID:       accountID,
		FolderID:        folder.ID,
		FolderRole:      folder.Role,
		UID:             rm.UID,
		MessageIDHeader: parsed.MessageIDHeader,
		InReplyTo:       parsed.InReplyTo,
		References:      parsed.References,
		Subject:         parsed.Subject,
		From:            parsed.From,
		To:              parsed.To,
		Cc:              parsed.Cc,
		Date:            parsed.Date,
		Snippet:         parsed.Snippet,
		IsRead:          rm.IsRead,
		IsStarred:       rm.IsStarred,
		HasAttachments:  hasAttHint,
		IsBodyLoaded:    false,
		Size:            rm.Size,
	}
}

func buildFullMessage(accountID string, folder models.MailFolder, rm protocols.IMAPRawMessage) models.MailMessage {
	msgID := fmt.Sprintf("%s::%d", folder.ID, rm.UID)
	parsed := protocols.ParseRawMessage(msgID, rm.Raw)
	return models.MailMessage{
		ID:              msgID,
		AccountID:       accountID,
		FolderID:        folder.ID,
		FolderRole:      folder.Role,
		UID:             rm.UID,
		MessageIDHeader: parsed.MessageIDHeader,
		InReplyTo:       parsed.InReplyTo,
		References:      parsed.References,
		Subject:         parsed.Subject,
		From:            parsed.From,
		To:              parsed.To,
		Cc:              parsed.Cc,
		Date:            parsed.Date,
		Snippet:         parsed.Snippet,
		TextBody:        parsed.TextBody,
		HTMLBody:        parsed.HTMLBody,
		IsRead:          rm.IsRead,
		IsStarred:       rm.IsStarred,
		HasAttachments:  len(parsed.Attachments) > 0,
		IsBodyLoaded:    true,
		Size:            rm.Size,
		Attachments:     parsed.Attachments,
	}
}

// FetchFullMessageBody lazily downloads and persists the complete RFC 2822 body & attachments when opening a header-synced email.
func (e *SyncEngine) FetchFullMessageBody(ctx context.Context, msg models.MailMessage) (*models.MailMessage, error) {
	if msg.IsBodyLoaded || msg.UID == 0 {
		return &msg, nil
	}
	accs, err := e.store.FetchAccounts()
	if err != nil {
		return &msg, err
	}
	var acc *models.MailAccount
	for i := range accs {
		if accs[i].ID == msg.AccountID {
			acc = &accs[i]
			break
		}
	}
	if acc == nil || acc.IsDemo {
		return &msg, nil
	}
	folders, _ := e.store.FetchFolders()
	var folder *models.MailFolder
	for i := range folders {
		if folders[i].ID == msg.FolderID {
			folder = &folders[i]
			break
		}
	}
	if folder == nil {
		return &msg, nil
	}
	cli, err := e.connectIMAP(ctx, *acc)
	if err != nil {
		return &msg, err
	}
	defer cli.Close()
	if err := cli.Examine(folder.IMAPName); err != nil {
		return &msg, err
	}
	raws, err := cli.UIDFetchMessages([]uint32{msg.UID})
	if err != nil || len(raws) == 0 {
		return &msg, err
	}
	full := buildFullMessage(acc.ID, *folder, raws[0])
	// Preserve user's local metadata & current flags
	full.Label = msg.Label
	full.Note = msg.Note
	full.SnoozeUntil = msg.SnoozeUntil
	full.IsRead = msg.IsRead
	full.IsStarred = msg.IsStarred
	if err := e.store.UpsertMessages([]models.MailMessage{full}); err != nil {
		return &full, err
	}
	// Reload from store so inline attachment DataB64 fields are populated consistently
	if reloaded, rErr := e.store.FetchMessageDetail(msg.ID); rErr == nil && reloaded != nil {
		return reloaded, nil
	}
	return &full, nil
}

// SyncSingleFolder performs an on-demand header-first sync & flag reconciliation for a specific folder (e.g. custom IMAP subfolders).
func (e *SyncEngine) SyncSingleFolder(ctx context.Context, acc models.MailAccount, folder models.MailFolder) (int, error) {
	if acc.IsDemo {
		return 0, nil
	}
	cli, err := e.connectIMAP(ctx, acc)
	if err != nil {
		return 0, err
	}
	defer cli.Close()
	if err := cli.Examine(folder.IMAPName); err != nil {
		return 0, err
	}
	e.checkUIDValidity(folder.ID, cli.LastUIDValidity())
	uids, err := cli.UIDSearchAll()
	if err != nil {
		return 0, err
	}
	liveUIDs := make(map[uint32]bool, len(uids))
	for _, u := range uids {
		liveUIDs[u] = true
	}
	existing := e.store.ExistingUIDs(folder.ID)
	winStart := len(uids) - 300
	if winStart < 0 {
		winStart = 0
	}
	var toFetch []uint32
	for _, u := range uids[winStart:] {
		if !existing[u] {
			toFetch = append(toFetch, u)
		}
	}
	fetched := 0
	if len(toFetch) > 0 {
		for i, j := 0, len(toFetch)-1; i < j; i, j = i+1, j-1 {
			toFetch[i], toFetch[j] = toFetch[j], toFetch[i]
		}
		for start := 0; start < len(toFetch); start += 50 {
			if ctx.Err() != nil {
				break
			}
			end := start + 50
			if end > len(toFetch) {
				end = len(toFetch)
			}
			rawMsgs, _ := cli.UIDFetchHeaders(toFetch[start:end])
			var batch []models.MailMessage
			for _, rm := range rawMsgs {
				batch = append(batch, buildHeaderMessage(acc.ID, folder, rm))
			}
			if len(batch) > 0 && e.store.UpsertMessages(batch) == nil {
				fetched += len(batch)
				e.emit("mail:synced", map[string]any{"accountId": acc.ID, "newCount": len(batch)})
			}
		}
	}
	if len(existing) > 0 {
		flagWindowStart := len(uids) - 200
		if flagWindowStart < 0 {
			flagWindowStart = 0
		}
		flagMap := make(map[uint32][2]bool)
		if len(uids) > 0 {
			if remoteFlags, fErr := cli.UIDFetchFlags(uids[flagWindowStart:]); fErr == nil {
				for u, fl := range remoteFlags {
					flagMap[u] = [2]bool{fl.IsRead, fl.IsStarred}
				}
			}
		}
		_, _ = e.store.ReconcileFolderState(folder.ID, liveUIDs, true, flagMap)
	}
	return fetched, nil
}

// LoadOlderMessages fetches the next 200 older messages below the folder's current LowestUID using fast header sync.
func (e *SyncEngine) LoadOlderMessages(ctx context.Context, acc models.MailAccount, folder models.MailFolder) (int, error) {
	if acc.IsDemo {
		return 0, nil
	}
	cli, err := e.connectIMAP(ctx, acc)
	if err != nil {
		return 0, err
	}
	defer cli.Close()
	if err := cli.Examine(folder.IMAPName); err != nil {
		return 0, err
	}
	e.checkUIDValidity(folder.ID, cli.LastUIDValidity())
	uids, err := cli.UIDSearchAll()
	if err != nil || len(uids) == 0 {
		return 0, err
	}
	lowest := e.store.LowestUID(folder.ID)
	var older []uint32
	for _, u := range uids {
		if lowest == 0 || u < lowest {
			older = append(older, u)
		}
	}
	if len(older) == 0 {
		return 0, nil
	}
	start := len(older) - 200
	if start < 0 {
		start = 0
	}
	toFetch := older[start:]
	for i, j := 0, len(toFetch)-1; i < j; i, j = i+1, j-1 {
		toFetch[i], toFetch[j] = toFetch[j], toFetch[i]
	}
	totalFetched := 0
	for s := 0; s < len(toFetch); s += 50 {
		if ctx.Err() != nil {
			break
		}
		eIdx := s + 50
		if eIdx > len(toFetch) {
			eIdx = len(toFetch)
		}
		rawMsgs, _ := cli.UIDFetchHeaders(toFetch[s:eIdx])
		var batch []models.MailMessage
		for _, rm := range rawMsgs {
			batch = append(batch, buildHeaderMessage(acc.ID, folder, rm))
		}
		if len(batch) > 0 && e.store.UpsertMessages(batch) == nil {
			totalFetched += len(batch)
			e.emit("mail:synced", map[string]any{"accountId": acc.ID, "newCount": len(batch)})
		}
	}
	return totalFetched, nil
}

func (e *SyncEngine) CreateFolder(ctx context.Context, acc models.MailAccount, name string) (models.MailFolder, error) {
	name = strings.TrimSpace(name)
	if name == "" {
		return models.MailFolder{}, fmt.Errorf("folder name cannot be empty")
	}
	imapName := protocols.ModifiedUTF7Encode(name)
	if !acc.IsDemo {
		cli, err := e.connectIMAP(ctx, acc)
		if err != nil {
			return models.MailFolder{}, err
		}
		defer cli.Close()
		if err := cli.CreateMailbox(name); err != nil {
			return models.MailFolder{}, err
		}
	}
	folder := models.MailFolder{
		ID:          acc.ID + "::" + imapName,
		AccountID:   acc.ID,
		IMAPName:    imapName,
		DisplayName: name,
		Role:        models.RoleCustom,
	}
	if err := e.store.UpsertFolders([]models.MailFolder{folder}); err != nil {
		return folder, err
	}
	return folder, nil
}

func (e *SyncEngine) RenameFolder(ctx context.Context, acc models.MailAccount, folder models.MailFolder, newName string) error {
	newName = strings.TrimSpace(newName)
	if newName == "" {
		return fmt.Errorf("folder name cannot be empty")
	}
	if !acc.IsDemo {
		cli, err := e.connectIMAP(ctx, acc)
		if err != nil {
			return err
		}
		defer cli.Close()
		if err := cli.RenameMailbox(folder.IMAPName, newName); err != nil {
			return err
		}
	}
	return e.store.RenameFolder(folder.ID, protocols.ModifiedUTF7Encode(newName), newName)
}

func (e *SyncEngine) DeleteFolder(ctx context.Context, acc models.MailAccount, folder models.MailFolder) error {
	if !acc.IsDemo {
		cli, err := e.connectIMAP(ctx, acc)
		if err != nil {
			return err
		}
		defer cli.Close()
		if err := cli.DeleteMailbox(folder.IMAPName); err != nil {
			return err
		}
	}
	return e.store.DeleteFolder(folder.ID)
}

func (e *SyncEngine) applyRulesToIncoming(msg *models.MailMessage, rules []models.MailRule, folders []models.MailFolder) {
	for _, r := range rules {
		if !r.Matches(*msg) {
			continue
		}
		switch r.Action {
		case models.RuleActionMarkRead:
			msg.IsRead = true
		case models.RuleActionStar:
			msg.IsStarred = true
		case models.RuleActionArchive:
			if f := findFolderByRole(folders, msg.AccountID, models.RoleArchive); f != nil {
				msg.FolderID = f.ID
				msg.FolderRole = models.RoleArchive
			} else {
				msg.FolderRole = models.RoleArchive
			}
		case models.RuleActionDelete:
			if f := findFolderByRole(folders, msg.AccountID, models.RoleTrash); f != nil {
				msg.FolderID = f.ID
				msg.FolderRole = models.RoleTrash
			} else {
				msg.FolderRole = models.RoleTrash
			}
		case models.RuleActionMoveToFolder:
			if r.TargetFolderID != "" {
				for _, f := range folders {
					if f.ID == r.TargetFolderID {
						msg.FolderID = f.ID
						msg.FolderRole = f.Role
						break
					}
				}
			}
		}
	}
}

// RunRulesNow evaluates all enabled rules against existing inbox messages and mirrors changes to IMAP.
func (e *SyncEngine) RunRulesNow() (int, error) {
	rules, err := e.store.FetchRules()
	if err != nil {
		return 0, err
	}
	folders, _ := e.store.FetchFolders()
	msgs, err := e.store.QueryMessages(store.MessageQuery{FolderRole: models.RoleInbox, IncludeBodies: true, Limit: 500})
	if err != nil {
		return 0, err
	}
	affected := 0
	var readPush, starPush, deletePush []models.MailMessage
	type moveItem struct {
		orig       models.MailMessage
		targetID   string
		targetRole models.FolderRole
	}
	var moves []moveItem

	for _, m := range msgs {
		orig := m
		e.applyRulesToIncoming(&m, rules, folders)
		if m.IsRead != orig.IsRead || m.IsStarred != orig.IsStarred || m.FolderID != orig.FolderID || m.FolderRole != orig.FolderRole {
			if m.IsRead && !orig.IsRead {
				readPush = append(readPush, orig)
			}
			if m.IsStarred && !orig.IsStarred {
				starPush = append(starPush, orig)
			}
			if m.FolderID != orig.FolderID || m.FolderRole != orig.FolderRole {
				if m.FolderRole == models.RoleTrash {
					deletePush = append(deletePush, orig)
				} else {
					moves = append(moves, moveItem{orig: orig, targetID: m.FolderID, targetRole: m.FolderRole})
				}
				_ = e.store.MoveMessageFolder(m.ID, m.FolderID, m.FolderRole)
				m.UID = 0
			}
			_ = e.store.UpsertMessages([]models.MailMessage{m})
			affected++
		}
	}
	if len(readPush) > 0 {
		go e.PushRemoteBatchFlags(readPush, `\Seen`, true)
	}
	if len(starPush) > 0 {
		go e.PushRemoteBatchFlags(starPush, `\Flagged`, true)
	}
	if len(deletePush) > 0 {
		go e.PushRemoteDelete(deletePush)
	}
	for _, mv := range moves {
		mv := mv
		go e.PushRemoteMove([]models.MailMessage{mv.orig}, mv.targetID, mv.targetRole)
	}
	return affected, nil
}

func (e *SyncEngine) StartIdleWatchers() {
	accounts, err := e.store.FetchAccounts()
	if err != nil {
		return
	}
	e.mu.Lock()
	defer e.mu.Unlock()
	for _, acc := range accounts {
		if !acc.IsEnabled || acc.IsDemo {
			continue
		}
		if _, exists := e.idleStops[acc.ID]; exists {
			continue
		}
		ctx, cancel := context.WithCancel(context.Background())
		e.idleStops[acc.ID] = cancel
		go e.idleLoop(ctx, acc)
	}
}

func (e *SyncEngine) StopIdleWatcher(accountID string) {
	e.mu.Lock()
	cancel, ok := e.idleStops[accountID]
	if ok {
		delete(e.idleStops, accountID)
	}
	idleCli := e.activeIdleConns[accountID]
	delete(e.activeIdleConns, accountID)
	e.mu.Unlock()
	if ok && cancel != nil {
		cancel()
	}
	if idleCli != nil {
		_ = idleCli.ForceClose()
	}
}

func (e *SyncEngine) StopIdleWatchers() {
	e.mu.Lock()
	var conns []*protocols.IMAPClient
	for id, cancel := range e.idleStops {
		cancel()
		delete(e.idleStops, id)
	}
	for id, c := range e.activeIdleConns {
		if c != nil {
			conns = append(conns, c)
		}
		delete(e.activeIdleConns, id)
	}
	e.mu.Unlock()
	for _, c := range conns {
		_ = c.ForceClose()
	}
}

// SyncInboxFast performs an ultra-fast INBOX-only sync for IMAP IDLE push notifications
// (<1s latency, avoids scanning 8-80 secondary folders on every new-mail push).
func (e *SyncEngine) SyncInboxFast(ctx context.Context, acc models.MailAccount) (int, error) {
	if acc.IsDemo {
		return 0, nil
	}
	folders, _ := e.store.FetchFolders()
	inbox := findFolderByRole(folders, acc.ID, models.RoleInbox)
	if inbox == nil {
		return e.SyncAccount(ctx, acc)
	}

	e.mu.Lock()
	if e.syncing[acc.ID] {
		e.mu.Unlock()
		return 0, nil
	}
	e.syncing[acc.ID] = true
	e.mu.Unlock()
	defer func() {
		e.mu.Lock()
		delete(e.syncing, acc.ID)
		e.mu.Unlock()
	}()

	cli, err := e.connectIMAP(ctx, acc)
	if err != nil {
		return 0, err
	}
	defer func() {
		if cli != nil {
			_ = cli.Close()
		}
	}()

	if err := cli.Examine(inbox.IMAPName); err != nil {
		return 0, err
	}
	storedValidity := e.store.GetFolderUIDValidity(inbox.ID)
	remoteValidity := cli.LastUIDValidity()
	e.checkUIDValidity(inbox.ID, remoteValidity)

	existing := e.store.ExistingUIDs(inbox.ID)
	var maxLocalUID uint32
	for u := range existing {
		if u > maxLocalUID {
			maxLocalUID = u
		}
	}

	var uids []uint32
	// Gaps from any earlier partial sync are healed by the periodic full SyncAccount; IDLE fast-path only needs new UIDs.
	incremental := storedValidity > 0 && storedValidity == remoteValidity && maxLocalUID > 0
	if incremental {
		uids, err = cli.UIDSearchAfter(maxLocalUID)
	} else {
		uids, err = cli.UIDSearchAll()
	}
	if err != nil {
		return 0, err
	}

	winStart := len(uids) - 500
	if winStart < 0 {
		winStart = 0
	}
	var toFetch []uint32
	for _, u := range uids[winStart:] {
		if !existing[u] {
			toFetch = append(toFetch, u)
		}
	}

	rules, _ := e.store.FetchRules()
	newCount := 0
	latestSubject := ""
	if len(toFetch) > 0 {
		for i, j := 0, len(toFetch)-1; i < j; i, j = i+1, j-1 {
			toFetch[i], toFetch[j] = toFetch[j], toFetch[i]
		}
		for start := 0; start < len(toFetch) && ctx.Err() == nil; start += 50 {
			end := start + 50
			if end > len(toFetch) {
				end = len(toFetch)
			}
			rawMsgs, fetchErr := cli.UIDFetchHeaders(toFetch[start:end])
			if fetchErr != nil && len(rawMsgs) == 0 {
				break
			}
			var batch []models.MailMessage
			for _, rm := range rawMsgs {
				msg := buildHeaderMessage(acc.ID, *inbox, rm)
				e.applyRulesToIncoming(&msg, rules, folders)
				if latestSubject == "" {
					latestSubject = msg.Subject
				}
				batch = append(batch, msg)
			}
			if len(batch) > 0 {
				if err := e.store.UpsertMessages(batch); err == nil {
					newCount += len(batch)
					e.emit("mail:synced", map[string]any{"accountId": acc.ID, "newCount": len(batch)})
				}
			}
		}
	}

	now := time.Now()
	_ = e.store.UpdateAccountSyncStatus(acc.ID, &now, "")
	e.store.CheckpointWALIfNeeded(1 << 20)
	e.emit("mail:sync-status", map[string]any{"accountId": acc.ID, "status": "done", "error": ""})
	if newCount > 0 {
		e.emit("mail:new-arrivals", map[string]any{
			"accountId":     acc.ID,
			"accountEmail":  acc.EmailAddress,
			"count":         newCount,
			"latestSubject": latestSubject,
		})
	}
	return newCount, nil
}

func (e *SyncEngine) idleLoop(ctx context.Context, acc models.MailAccount) {
	isMS := IsMicrosoftIMAPAccount(acc)
	backoff := 10 * time.Second
	const maxBackoff = 5 * time.Minute
	sleepBackoff := func() bool {
		wait := backoff
		if backoff < maxBackoff {
			backoff *= 2
			if backoff > maxBackoff {
				backoff = maxBackoff
			}
		}
		select {
		case <-ctx.Done():
			return false
		case <-time.After(wait):
			return true
		}
	}

	clearIdleConn := func(c *protocols.IMAPClient) {
		if !isMS {
			return
		}
		e.mu.Lock()
		if e.activeIdleConns[acc.ID] == c {
			delete(e.activeIdleConns, acc.ID)
		}
		e.mu.Unlock()
	}

	consumePreempted := func() bool {
		if !isMS {
			return false
		}
		e.mu.Lock()
		was := e.preemptedIdle[acc.ID]
		delete(e.preemptedIdle, acc.ID)
		e.mu.Unlock()
		return was
	}

	for {
		if ctx.Err() != nil {
			return
		}
		if isMS {
			if err := e.waitMicrosoftGateFree(ctx, acc.ID); err != nil {
				return
			}
		}
		cli, err := e.connectIMAPInternal(ctx, acc, true)
		if err != nil {
			if isOutlookNotConnectedError(err) && backoff < 30*time.Second {
				backoff = 30 * time.Second
			}
			if !sleepBackoff() {
				return
			}
			continue
		}
		if isMS {
			e.mu.Lock()
			e.activeIdleConns[acc.ID] = cli
			e.mu.Unlock()
		}
		if err := cli.Examine("INBOX"); err != nil {
			clearIdleConn(cli)
			_ = cli.Close()
			if consumePreempted() {
				_ = e.waitMicrosoftGateFree(ctx, acc.ID)
				if sleepWithContext(ctx, 3*time.Second) != nil {
					return
				}
				continue
			}
			if !sleepBackoff() {
				return
			}
			continue
		}
		unsupported := false
		for ctx.Err() == nil {
			notified, err := cli.WaitIdle(ctx, 12*time.Minute)
			if err != nil {
				if errors.Is(err, protocols.ErrIdleUnsupported) {
					unsupported = true
				}
				break
			}
			backoff = 10 * time.Second
			if notified {
				if isMS {
					// Release the IDLE connection BEFORE triggering INBOX fast sync so Exchange Online never sees 2 concurrent sessions!
					clearIdleConn(cli)
					_ = cli.Close()
					cli = nil
					_ = sleepWithContext(ctx, 300*time.Millisecond)
					_, _ = e.SyncInboxFast(ctx, acc)
					break
				}
				_, _ = e.SyncInboxFast(ctx, acc)
			}
		}
		if cli != nil {
			clearIdleConn(cli)
			_ = cli.Close()
		}
		if unsupported {
			// Server returned BAD/NO on IDLE; stop IDLE loop so periodic auto-sync handles this account cleanly
			e.StopIdleWatcher(acc.ID)
			return
		}
		if ctx.Err() != nil {
			return
		}
		if consumePreempted() {
			if err := e.waitMicrosoftGateFree(ctx, acc.ID); err != nil {
				return
			}
			if sleepWithContext(ctx, 3*time.Second) != nil {
				return
			}
			continue
		}
		if !sleepBackoff() {
			return
		}
	}
}

func providerAutoSavesSent(acc models.MailAccount) bool {
	p := strings.ToLower(strings.TrimSpace(acc.ProviderID))
	switch p {
	case "gmail", "google", "outlook", "microsoft", "hotmail", "live", "office365":
		return true
	}
	host := strings.ToLower(strings.TrimSpace(acc.SMTPHost))
	return strings.Contains(host, "gmail.com") ||
		strings.Contains(host, "googlemail.com") ||
		strings.Contains(host, "office365.com") ||
		strings.Contains(host, "outlook.com")
}

func (e *SyncEngine) SendEmail(ctx context.Context, req models.SendEmailRequest) error {
	accounts, err := e.store.FetchAccounts()
	if err != nil {
		return err
	}
	var acc *models.MailAccount
	for i := range accounts {
		if accounts[i].ID == req.AccountID {
			acc = &accounts[i]
			break
		}
	}
	if acc == nil {
		return fmt.Errorf("未找到发件账号")
	}

	var rawMIME []byte
	if acc.IsDemo {
		rawMIME = protocols.BuildOutgoingMIME(*acc, req)
	} else {
		pw, tok, err := e.resolveAuth(ctx, *acc)
		if err != nil {
			return err
		}
		rawMIME, err = protocols.SendSMTPMessage(ctx, *acc, pw, tok, req)
		if err != nil && acc.AuthMethod == models.AuthOAuth2 && IsRetryableXOAuth2Error(err) {
			if waitErr := sleepWithContext(ctx, 1200*time.Millisecond); waitErr == nil {
				if _, freshTok, _, refErr := e.resolveAuthWithOptions(ctx, *acc, true); refErr == nil {
					rawMIME, err = protocols.SendSMTPMessage(ctx, *acc, pw, freshTok, req)
				}
			}
		}
		if err != nil {
			return err
		}
	}

	// Delete associated draft if any
	if req.DraftMessageID != "" {
		_ = e.store.DeleteMessageHard(req.DraftMessageID)
	}

	// Store copy in local Sent folder
	folders, _ := e.store.FetchFolders()
	sentFolder := findFolderByRole(folders, acc.ID, models.RoleSent)
	folderID := acc.ID + "::Sent"
	if sentFolder != nil {
		folderID = sentFolder.ID
	}
	sentID := fmt.Sprintf("%s::local-%s", folderID, uuid.NewString()[:8])
	atts := make([]models.MailAttachment, 0, len(req.Attachments))
	for i, a := range req.Attachments {
		raw := a.RawData
		if len(raw) == 0 && a.DataB64 != "" {
			raw, _ = base64.StdEncoding.DecodeString(a.DataB64)
		}
		atts = append(atts, models.MailAttachment{
			ID:        fmt.Sprintf("%s::att-%d", sentID, i+1),
			MessageID: sentID,
			Filename:  a.Filename,
			MIMEType:  a.MIMEType,
			Size:      len(raw),
			ContentID: a.ContentID,
			IsInline:  a.IsInline,
			RawData:   raw,
		})
	}

	plain := req.TextBody
	if plain == "" && req.HTMLBody != "" {
		plain = protocols.StripHTML(req.HTMLBody)
	}
	sentMsg := models.MailMessage{
		ID:              sentID,
		AccountID:       acc.ID,
		FolderID:        folderID,
		FolderRole:      models.RoleSent,
		UID:             0,
		MessageIDHeader: protocols.ExtractMessageIDHeader(rawMIME),
		Subject:         req.Subject,
		From:            models.EmailAddress{Name: acc.DisplayName, Address: acc.EmailAddress},
		To:              req.To,
		Cc:              req.Cc,
		Bcc:             req.Bcc,
		Date:            time.Now(),
		Snippet:         protocols.MakeSnippet(plain),
		TextBody:        plain,
		HTMLBody:        req.HTMLBody,
		IsRead:          true,
		HasAttachments:  len(atts) > 0,
		IsBodyLoaded:    true,
		Size:            len(rawMIME),
		Attachments:     atts,
	}
	_ = e.store.UpsertMessages([]models.MailMessage{sentMsg})

	// Best-effort IMAP APPEND to remote Sent folder (skip Gmail/Outlook which auto-save SMTP-sent mail)
	if !acc.IsDemo && sentFolder != nil && !providerAutoSavesSent(*acc) {
		go func(account models.MailAccount, mailbox string, raw []byte) {
			bgCtx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
			defer cancel()
			if cli, err := e.connectIMAP(bgCtx, account); err == nil {
				_ = cli.Append(mailbox, `\Seen`, raw)
				_ = cli.Close()
			}
		}(*acc, sentFolder.IMAPName, rawMIME)
	}
	return nil
}

func (e *SyncEngine) SaveDraft(req models.SendEmailRequest) (string, error) {
	accounts, err := e.store.FetchAccounts()
	if err != nil {
		return "", err
	}
	var acc *models.MailAccount
	for i := range accounts {
		if accounts[i].ID == req.AccountID {
			acc = &accounts[i]
			break
		}
	}
	if acc == nil && len(accounts) > 0 {
		acc = &accounts[0]
	}
	if acc == nil {
		return "", fmt.Errorf("请先添加账号")
	}
	folders, _ := e.store.FetchFolders()
	draftFolder := findFolderByRole(folders, acc.ID, models.RoleDrafts)
	folderID := acc.ID + "::Drafts"
	if draftFolder != nil {
		folderID = draftFolder.ID
	}
	draftID := req.DraftMessageID
	if draftID == "" {
		draftID = fmt.Sprintf("%s::draft-%s", folderID, uuid.NewString()[:8])
	}
	plain := req.TextBody
	if plain == "" && req.HTMLBody != "" {
		plain = protocols.StripHTML(req.HTMLBody)
	}
	msg := models.MailMessage{
		ID:           draftID,
		AccountID:    acc.ID,
		FolderID:     folderID,
		FolderRole:   models.RoleDrafts,
		UID:          0,
		Subject:      req.Subject,
		From:         models.EmailAddress{Name: acc.DisplayName, Address: acc.EmailAddress},
		To:           req.To,
		Cc:           req.Cc,
		Bcc:          req.Bcc,
		Date:         time.Now(),
		Snippet:      protocols.MakeSnippet(plain),
		TextBody:     plain,
		HTMLBody:     req.HTMLBody,
		IsRead:       true,
		IsBodyLoaded: true,
		Size:         len(plain) + len(req.HTMLBody),
	}
	if err := e.store.UpsertMessages([]models.MailMessage{msg}); err != nil {
		return "", err
	}
	return draftID, nil
}

func (e *SyncEngine) SyncFlagRemote(msg models.MailMessage, flag string, add bool) {
	if msg.UID == 0 || strings.Contains(msg.ID, "::local-") || strings.Contains(msg.ID, "::draft-") {
		return
	}
	accounts, err := e.store.FetchAccounts()
	if err != nil {
		return
	}
	var acc *models.MailAccount
	for i := range accounts {
		if accounts[i].ID == msg.AccountID {
			acc = &accounts[i]
			break
		}
	}
	if acc == nil || acc.IsDemo {
		return
	}
	folders, _ := e.store.FetchFolders()
	mailbox := "INBOX"
	for _, f := range folders {
		if f.ID == msg.FolderID {
			mailbox = f.IMAPName
			break
		}
	}
	go func() {
		ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
		defer cancel()
		if cli, err := e.connectIMAP(ctx, *acc); err == nil {
			if cli.Select(mailbox) == nil {
				_ = cli.UIDStoreFlag(msg.UID, flag, add)
			}
			_ = cli.Close()
		}
	}()
}

func (e *SyncEngine) PushRemoteMove(msgs []models.MailMessage, targetFolderID string, targetRole models.FolderRole) {
	if len(msgs) == 0 {
		return
	}
	accounts, err := e.store.FetchAccounts()
	if err != nil {
		return
	}
	folders, _ := e.store.FetchFolders()
	accMap := make(map[string]models.MailAccount, len(accounts))
	for _, a := range accounts {
		accMap[a.ID] = a
	}
	folderMap := make(map[string]models.MailFolder, len(folders))
	for _, f := range folders {
		folderMap[f.ID] = f
	}

	type groupKey struct {
		accountID string
		folderID  string
	}
	groups := make(map[groupKey][]uint32)
	for _, m := range msgs {
		if m.UID == 0 || strings.Contains(m.ID, "::local-") || strings.Contains(m.ID, "::draft-") {
			continue
		}
		acc, ok := accMap[m.AccountID]
		if !ok || acc.IsDemo {
			continue
		}
		k := groupKey{accountID: m.AccountID, folderID: m.FolderID}
		groups[k] = append(groups[k], m.UID)
	}

	for k, uids := range groups {
		acc := accMap[k.accountID]
		srcMailbox := "INBOX"
		if sf, ok := folderMap[k.folderID]; ok && sf.IMAPName != "" {
			srcMailbox = sf.IMAPName
		}
		destMailbox := ""
		if targetFolderID != "" {
			if tf, ok := folderMap[targetFolderID]; ok && tf.AccountID == acc.ID && tf.IMAPName != "" {
				destMailbox = tf.IMAPName
			}
		}
		if destMailbox == "" && targetRole != "" {
			if tf := findFolderByRole(folders, acc.ID, targetRole); tf != nil && tf.IMAPName != "" {
				destMailbox = tf.IMAPName
			}
		}
		if destMailbox == "" || strings.EqualFold(srcMailbox, destMailbox) {
			continue
		}
		ctx, cancel := context.WithTimeout(context.Background(), 35*time.Second)
		if cli, err := e.connectIMAP(ctx, acc); err == nil {
			if cli.Select(srcMailbox) == nil {
				_ = cli.UIDBatchMoveOrCopyDelete(uids, destMailbox)
			}
			_ = cli.Close()
		}
		cancel()
	}
}

func (e *SyncEngine) PushRemoteBatchFlags(msgs []models.MailMessage, flag string, add bool) {
	if len(msgs) == 0 {
		return
	}
	accounts, err := e.store.FetchAccounts()
	if err != nil {
		return
	}
	folders, _ := e.store.FetchFolders()
	accMap := make(map[string]models.MailAccount, len(accounts))
	for _, a := range accounts {
		accMap[a.ID] = a
	}
	folderMap := make(map[string]models.MailFolder, len(folders))
	for _, f := range folders {
		folderMap[f.ID] = f
	}
	type groupKey struct {
		accountID string
		folderID  string
	}
	groups := make(map[groupKey][]uint32)
	for _, m := range msgs {
		if m.UID == 0 || strings.Contains(m.ID, "::local-") || strings.Contains(m.ID, "::draft-") {
			continue
		}
		acc, ok := accMap[m.AccountID]
		if !ok || acc.IsDemo {
			continue
		}
		k := groupKey{accountID: m.AccountID, folderID: m.FolderID}
		groups[k] = append(groups[k], m.UID)
	}
	for k, uids := range groups {
		acc := accMap[k.accountID]
		mailbox := "INBOX"
		if sf, ok := folderMap[k.folderID]; ok && sf.IMAPName != "" {
			mailbox = sf.IMAPName
		}
		ctx, cancel := context.WithTimeout(context.Background(), 35*time.Second)
		if cli, err := e.connectIMAP(ctx, acc); err == nil {
			if cli.Select(mailbox) == nil {
				for start := 0; start < len(uids); start += 100 {
					end := start + 100
					if end > len(uids) {
						end = len(uids)
					}
					_ = cli.UIDBatchStoreFlag(uids[start:end], flag, add)
				}
			}
			_ = cli.Close()
		}
		cancel()
	}
}

// PushRemoteRestore performs a compensating remote move back to each snapshot's original folder
// when UndoLastAction is triggered after the 5-second undoable timer already pushed a remote move/delete.
func (e *SyncEngine) PushRemoteRestore(snaps []models.MailMessage, currentFolderID string, currentRole models.FolderRole) {
	if len(snaps) == 0 {
		return
	}
	accounts, err := e.store.FetchAccounts()
	if err != nil {
		return
	}
	folders, _ := e.store.FetchFolders()
	accMap := make(map[string]models.MailAccount, len(accounts))
	for _, a := range accounts {
		accMap[a.ID] = a
	}
	folderMap := make(map[string]models.MailFolder, len(folders))
	for _, f := range folders {
		folderMap[f.ID] = f
	}
	for _, snap := range snaps {
		if snap.MessageIDHeader == "" || snap.UID == 0 {
			continue
		}
		acc, ok := accMap[snap.AccountID]
		if !ok || acc.IsDemo {
			continue
		}
		srcMailbox := ""
		if currentFolderID != "" {
			if cf, ok := folderMap[currentFolderID]; ok && cf.AccountID == acc.ID {
				srcMailbox = cf.IMAPName
			}
		}
		if srcMailbox == "" && currentRole != "" {
			if cf := findFolderByRole(folders, acc.ID, currentRole); cf != nil {
				srcMailbox = cf.IMAPName
			}
		}
		destMailbox := ""
		if df, ok := folderMap[snap.FolderID]; ok && df.AccountID == acc.ID {
			destMailbox = df.IMAPName
		}
		if destMailbox == "" && snap.FolderRole != "" {
			if df := findFolderByRole(folders, acc.ID, snap.FolderRole); df != nil {
				destMailbox = df.IMAPName
			}
		}
		if srcMailbox == "" || destMailbox == "" || strings.EqualFold(srcMailbox, destMailbox) {
			continue
		}
		ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
		if cli, err := e.connectIMAP(ctx, acc); err == nil {
			if cli.Select(srcMailbox) == nil {
				if foundUIDs, sErr := cli.UIDSearchHeader("Message-ID", snap.MessageIDHeader); sErr == nil && len(foundUIDs) > 0 {
					_ = cli.UIDBatchMoveOrCopyDelete(foundUIDs, destMailbox)
				}
			}
			_ = cli.Close()
		}
		cancel()
	}
}

func (e *SyncEngine) PushRemoteDelete(msgs []models.MailMessage) {
	if len(msgs) == 0 {
		return
	}
	accounts, err := e.store.FetchAccounts()
	if err != nil {
		return
	}
	folders, _ := e.store.FetchFolders()
	accMap := make(map[string]models.MailAccount, len(accounts))
	for _, a := range accounts {
		accMap[a.ID] = a
	}
	folderMap := make(map[string]models.MailFolder, len(folders))
	for _, f := range folders {
		folderMap[f.ID] = f
	}

	type groupKey struct {
		accountID  string
		folderID   string
		folderRole models.FolderRole
	}
	groups := make(map[groupKey][]uint32)
	for _, m := range msgs {
		if m.UID == 0 || strings.Contains(m.ID, "::local-") || strings.Contains(m.ID, "::draft-") {
			continue
		}
		acc, ok := accMap[m.AccountID]
		if !ok || acc.IsDemo {
			continue
		}
		k := groupKey{accountID: m.AccountID, folderID: m.FolderID, folderRole: m.FolderRole}
		groups[k] = append(groups[k], m.UID)
	}

	for k, uids := range groups {
		acc := accMap[k.accountID]
		srcMailbox := "INBOX"
		if sf, ok := folderMap[k.folderID]; ok && sf.IMAPName != "" {
			srcMailbox = sf.IMAPName
		}
		trashFolder := findFolderByRole(folders, acc.ID, models.RoleTrash)
		isAlreadyInTrash := k.folderRole == models.RoleTrash || (trashFolder != nil && strings.EqualFold(srcMailbox, trashFolder.IMAPName))

		// Never silently escalate soft delete to permanent delete when Trash folder cannot be identified.
		if !isAlreadyInTrash && (trashFolder == nil || trashFolder.IMAPName == "") {
			continue
		}

		ctx, cancel := context.WithTimeout(context.Background(), 35*time.Second)
		if cli, err := e.connectIMAP(ctx, acc); err == nil {
			if cli.Select(srcMailbox) == nil {
				if isAlreadyInTrash {
					_ = cli.UIDDeletePermanent(uids)
				} else {
					// Never fall back to UIDDeletePermanent if moving to Trash fails!
					_ = cli.UIDBatchMoveOrCopyDelete(uids, trashFolder.IMAPName)
				}
			}
			_ = cli.Close()
		}
		cancel()
	}
}

func (e *SyncEngine) PushRemoteEmptyTrash(accountID string) {
	accounts, err := e.store.FetchAccounts()
	if err != nil {
		return
	}
	folders, _ := e.store.FetchFolders()
	for _, acc := range accounts {
		if acc.IsDemo || !acc.IsEnabled {
			continue
		}
		if accountID != "" && acc.ID != accountID {
			continue
		}
		var targets []string
		for _, f := range folders {
			if f.AccountID == acc.ID && (f.Role == models.RoleTrash || f.Role == models.RoleJunk) && f.IMAPName != "" {
				targets = append(targets, f.IMAPName)
			}
		}
		if len(targets) == 0 {
			continue
		}
		ctx, cancel := context.WithTimeout(context.Background(), 35*time.Second)
		if cli, err := e.connectIMAP(ctx, acc); err == nil {
			for _, mb := range targets {
				if cli.Select(mb) == nil {
					_ = cli.ExpungeAll()
				}
			}
			_ = cli.Close()
		}
		cancel()
	}
}

func findFolderByRole(folders []models.MailFolder, accountID string, role models.FolderRole) *models.MailFolder {
	for i := range folders {
		if folders[i].AccountID == accountID && folders[i].Role == role {
			return &folders[i]
		}
	}
	return nil
}
