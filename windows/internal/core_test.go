package internal_test

import (
	"context"
	"encoding/json"
	"errors"
	"strings"
	"testing"
	"time"

	"golang.org/x/text/encoding/simplifiedchinese"

	"unimail-windows/internal/models"
	"unimail-windows/internal/protocols"
	"unimail-windows/internal/security"
	"unimail-windows/internal/services"
	"unimail-windows/internal/store"
)

func TestModifiedUTF7RoundTrip(t *testing.T) {
	samples := []string{"INBOX", "已发送", "草稿箱", "已删除", "工作 & 项目/2026", "星标邮件"}
	for _, s := range samples {
		enc := protocols.ModifiedUTF7Encode(s)
		dec := protocols.ModifiedUTF7Decode(enc)
		if dec != s {
			t.Fatalf("ModifiedUTF7 roundtrip failed for %q: enc=%q dec=%q", s, enc, dec)
		}
	}
}

func TestGB18030MIMEDecoding(t *testing.T) {
	gbBody, err := simplifiedchinese.GB18030.NewEncoder().Bytes([]byte("你好，这是网易 163 邮箱 GB18030 测试正文！"))
	if err != nil {
		t.Fatal(err)
	}
	raw := "From: =?UTF-8?B?572R5piT5rWL6K+V?= <test@163.com>\r\n" +
		"Subject: =?UTF-8?B?5Lit5paH5Li76aKY5rWL6K+V?=\r\n" +
		"Content-Type: text/plain; charset=gb18030\r\n\r\n" +
		string(gbBody)
	parsed := protocols.ParseRawMessage("m1", []byte(raw))
	if parsed.Subject != "中文主题测试" {
		t.Fatalf("unexpected decoded subject: %q", parsed.Subject)
	}
	if !strings.Contains(parsed.TextBody, "网易 163 邮箱 GB18030") {
		t.Fatalf("unexpected GB18030 body: %q", parsed.TextBody)
	}
}

func TestSmartContentExtractor(t *testing.T) {
	hl := services.ExtractSmartHighlights(
		"【GitHub】您的登录安全验证码：849201",
		"顺丰单号 SF1698234109，实付金额 ¥499.00",
	)
	if len(hl) != 3 {
		t.Fatalf("expected 3 highlights, got %d: %+v", len(hl), hl)
	}
	if hl[0].CopyValue != "849201" || hl[1].CopyValue != "SF1698234109" || hl[2].CopyValue != "¥499.00" {
		t.Fatalf("unexpected highlight values: %+v", hl)
	}
}

func TestQuotedEmailHTMLPreservation(t *testing.T) {
	orig := models.MailMessage{
		Subject: "季度财务报表",
		From:    models.EmailAddress{Name: "财务部", Address: "fin@corp.cn"},
		To:      []models.EmailAddress{{Name: "Alex", Address: "alex@corp.cn"}},
		Date:    time.Now(),
		HTMLBody: `<!DOCTYPE html><html><head><style>.tbl{border:1px solid #ccc;}</style></head>` +
			`<body bgcolor="#fffef8" style="color:#222;"><table class="tbl"><tr><td>Q4</td><td>¥120,000</td></tr></table></body></html>`,
	}
	quoted := protocols.BuildQuotedBlockHTML(orig, protocols.QuoteReply, "2026年12月02日 17:00")
	if !strings.Contains(quoted, ".tbl{border:1px solid #ccc;}") {
		t.Fatalf("expected <style> block preserved")
	}
	if !strings.Contains(quoted, "background-color:#fffef8;") {
		t.Fatalf("expected body bgcolor preserved")
	}
	if !strings.Contains(quoted, "<table class=\"tbl\">") {
		t.Fatalf("expected HTML table preserved")
	}
}

func TestVaultSQLiteRulesAndMCP14Tools(t *testing.T) {
	tmp := t.TempDir()
	vault, err := security.NewVault(tmp)
	if err != nil {
		t.Fatal(err)
	}
	if err := vault.SavePassword("acc-1", "s3cr3t-auth-code"); err != nil {
		t.Fatal(err)
	}
	// Reload vault from disk to verify AES-256-GCM persistence
	vault2, err := security.NewVault(tmp)
	if err != nil {
		t.Fatal(err)
	}
	pw, ok := vault2.GetPassword("acc-1")
	if !ok || pw != "s3cr3t-auth-code" {
		t.Fatalf("vault roundtrip failed: ok=%v pw=%q", ok, pw)
	}

	st, err := store.Open(tmp)
	if err != nil {
		t.Fatal(err)
	}
	defer st.Close()

	if err := store.SeedDemoWorkspace(st); err != nil {
		t.Fatal(err)
	}

	eng := services.NewSyncEngine(st, vault2, nil)
	mcp := services.NewMCPHandler(st, eng)
	ctx := context.Background()

	// 1. Verify tools/list returns all 14 tools
	listResp := mcp.HandleLine(ctx, `{"jsonrpc":"2.0","id":1,"method":"tools/list"}`)
	var listObj struct {
		Result struct {
			Tools []map[string]any `json:"tools"`
		} `json:"result"`
	}
	if err := json.Unmarshal(listResp, &listObj); err != nil {
		t.Fatal(err)
	}
	if len(listObj.Result.Tools) != 14 {
		t.Fatalf("expected 14 MCP tools, got %d", len(listObj.Result.Tools))
	}

	// 2. Verify search_messages finds OTP email
	searchResp := mcp.HandleLine(ctx, `{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"search_messages","arguments":{"query":"849201"}}}`)
	if !strings.Contains(string(searchResp), "849201") {
		t.Fatalf("expected MCP search_messages to return 849201, got: %s", string(searchResp))
	}

	// 3. Verify rule matching & execution
	rule := models.MailRule{
		ID: "r1", Name: "标星京东发票", IsEnabled: true,
		MatchField: models.RuleFieldAny, MatchKeyword: "电子发票, 京东",
		Action: models.RuleActionStar,
	}
	if err := st.UpsertRule(rule); err != nil {
		t.Fatal(err)
	}
	affected, err := eng.RunRulesNow()
	if err != nil || affected == 0 {
		t.Fatalf("expected rule to affect >= 1 email, affected=%d err=%v", affected, err)
	}

	// 4. Verify atomic backup
	backupPath, err := security.CreateBackupSnapshot(tmp, st.BackupTo)
	if err != nil || backupPath == "" {
		t.Fatalf("backup failed: %v", err)
	}

	// 5. Verify v3.7.0 store helpers (unread badge, mark all read, folder CRUD, empty trash)
	if st.TotalInboxUnread() < 1 {
		t.Fatalf("expected unread demo messages > 0")
	}
	if n, err := st.MarkAllRead("unifiedInbox", "", ""); err != nil || n == 0 {
		t.Fatalf("expected MarkAllRead to mark messages, n=%d err=%v", n, err)
	}
	if st.TotalInboxUnread() != 0 {
		t.Fatalf("expected 0 inbox unread after MarkAllRead, got %d", st.TotalInboxUnread())
	}
	accs, _ := st.FetchAccounts()
	customF := models.MailFolder{ID: accs[0].ID + "::ProjectX", AccountID: accs[0].ID, IMAPName: "ProjectX", DisplayName: "ProjectX", Role: models.RoleCustom}
	if err := st.UpsertFolders([]models.MailFolder{customF}); err != nil {
		t.Fatal(err)
	}
	if err := st.RenameFolder(customF.ID, "ProjectY", "ProjectY"); err != nil {
		t.Fatal(err)
	}
	if err := st.DeleteFolder(accs[0].ID + "::ProjectY"); err != nil {
		t.Fatal(err)
	}
	if _, err := st.EmptyTrash(""); err != nil {
		t.Fatal(err)
	}

	// 6. Verify v3.8.0 smart search operators & bidirectional folder state reconciliation
	reconcileFolder := models.MailFolder{
		ID:          accs[0].ID + "::SyncCheck",
		AccountID:   accs[0].ID,
		IMAPName:    "SyncCheck",
		DisplayName: "SyncCheck",
		Role:        models.RoleCustom,
	}
	if err := st.UpsertFolders([]models.MailFolder{reconcileFolder}); err != nil {
		t.Fatal(err)
	}
	if err := st.UpsertMessages([]models.MailMessage{
		{
			ID:             reconcileFolder.ID + "::101",
			AccountID:      accs[0].ID,
			FolderID:       reconcileFolder.ID,
			FolderRole:     models.RoleCustom,
			UID:            101,
			Subject:        "Invoice Q4 Report",
			From:           models.EmailAddress{Name: "Billing", Address: "billing@acme.test"},
			Date:           time.Now(),
			IsRead:         false,
			IsStarred:      false,
			HasAttachments: true,
			IsBodyLoaded:   true,
		},
		{
			ID:           reconcileFolder.ID + "::102",
			AccountID:    accs[0].ID,
			FolderID:     reconcileFolder.ID,
			FolderRole:   models.RoleCustom,
			UID:          102,
			Subject:      "Deleted Remotely",
			From:         models.EmailAddress{Name: "Bot", Address: "bot@acme.test"},
			Date:         time.Now(),
			IsRead:       false,
			IsBodyLoaded: true,
		},
	}); err != nil {
		t.Fatal(err)
	}
	found, err := st.QueryMessages(store.MessageQuery{
		FolderID:   reconcileFolder.ID,
		SearchText: "from:billing@acme.test subject:Invoice is:unread has:attachment",
	})
	if err != nil || len(found) != 1 || found[0].UID != 101 {
		t.Fatalf("expected smart search operator match UID 101, got %d err=%v", len(found), err)
	}
	// Remote server deleted UID 102 and marked UID 101 read+starred
	changed, err := st.ReconcileFolderState(
		reconcileFolder.ID,
		map[uint32]bool{101: true},
		true,
		map[uint32][2]bool{101: {true, true}},
	)
	if err != nil || changed != 2 {
		t.Fatalf("expected 2 reconciled changes (1 delete + 1 flag sync), got %d err=%v", changed, err)
	}
	after, _ := st.QueryMessages(store.MessageQuery{FolderID: reconcileFolder.ID})
	if len(after) != 1 || !after[0].IsRead || !after[0].IsStarred {
		t.Fatalf("expected 1 read+starred message after reconciliation, got %+v", after)
	}
}

func TestUnsubscribeAndRemoteImageBlocking(t *testing.T) {
	html := `<html><body><p>Welcome!</p><img src="https://cdn.example.com/banner.png"><img width="1" height="1" src="https://track.example.com/pixel.gif"><a href="https://news.example.com/optout?u=1&amp;t=2">点击退订邮件</a></body></html>`
	u := services.ExtractUnsubscribeURL(html, "")
	if u != "https://news.example.com/optout?u=1&t=2" {
		t.Fatalf("unexpected unsubscribe url: %q", u)
	}
	uText := services.ExtractUnsubscribeURL("", "To unsubscribe visit https://example.org/unsubscribe/abc.")
	if uText != "https://example.org/unsubscribe/abc" {
		t.Fatalf("unexpected plain-text unsubscribe url: %q", uText)
	}

	msg := models.MailMessage{HTMLBody: html}
	outBlocked, trackers, remoteImgs := services.PrepareReaderHTML(msg, true, true)
	if trackers != 1 || remoteImgs != 1 {
		t.Fatalf("expected 1 tracker & 1 remote image blocked, got trackers=%d remote=%d", trackers, remoteImgs)
	}
	if strings.Contains(outBlocked, "cdn.example.com/banner.png") {
		t.Fatalf("expected remote image src to be replaced when blockRemoteImages=true")
	}
	outAllowed, _, remoteImgs2 := services.PrepareReaderHTML(msg, true, false)
	if remoteImgs2 != 0 || !strings.Contains(outAllowed, "cdn.example.com/banner.png") {
		t.Fatalf("expected remote image allowed when blockRemoteImages=false")
	}
}

func TestUpdaterVersionComparison(t *testing.T) {
	if models.AppVersion != "4.1.0" || models.AppBuild != 47 {
		t.Fatalf("expected version 4.1.0 build 47, got %s build %d", models.AppVersion, models.AppBuild)
	}
	prefs := models.DefaultPreferences()
	if prefs.Language != "system" {
		t.Fatalf("expected default language to be system, got %q", prefs.Language)
	}
	if prefs.UndoSendDelay != 5 {
		t.Fatalf("expected default UndoSendDelay to be 5, got %d", prefs.UndoSendDelay)
	}
	if !services.IsNewerVersion("4.1.1", 47, "4.1.0", 47) {
		t.Fatal("expected 4.1.1 > 4.1.0")
	}
	if !services.IsNewerVersion("4.1.0", 48, "4.1.0", 47) {
		t.Fatal("expected build 48 > build 47")
	}
	if services.IsNewerVersion("4.1.0", 47, "4.1.0", 47) {
		t.Fatal("expected same version & build not newer")
	}
	if services.IsNewerVersion("4.0.2", 99, "4.1.0", 47) {
		t.Fatal("expected older version not newer")
	}
}

func TestOutlookXOAuth2RetryableErrorDetection(t *testing.T) {
	outlookErr := errors.New("Outlook / Microsoft 365 服务器临时拒绝连接（NO User is authenticated but not connected.）")
	if !services.IsRetryableXOAuth2Error(outlookErr) {
		t.Fatalf("expected Outlook not connected error to be retryable")
	}
	if !services.IsRetryableXOAuth2Error(errors.New("XOAUTH2 认证失败: NO AUTHENTICATE failed")) {
		t.Fatalf("expected XOAUTH2 auth error to be retryable")
	}
	if services.IsRetryableXOAuth2Error(errors.New("connection refused")) {
		t.Fatalf("expected generic network error not to trigger OAuth force refresh")
	}
	spec := protocols.OAuthSpecForProvider("outlook")
	joined := strings.Join(spec.Scopes, " ")
	if !strings.Contains(joined, "https://outlook.office.com/IMAP.AccessAsUser.All") ||
		!strings.Contains(joined, "https://outlook.office.com/SMTP.Send") ||
		!strings.Contains(joined, "offline_access") {
		t.Fatalf("unexpected microsoft OAuth scopes: %s", joined)
	}
	if !services.IsMicrosoftIMAPAccount(models.MailAccount{ProviderID: "custom", IMAPHost: "outlook.office365.com"}) {
		t.Fatalf("expected outlook.office365.com to be matched for single-connection gate")
	}
	if services.IsMicrosoftIMAPAccount(models.MailAccount{ProviderID: "gmail", IMAPHost: "imap.gmail.com"}) {
		t.Fatalf("expected gmail not to be matched for Microsoft single-connection gate")
	}
}

func TestUnchangedFolderSkipAndDatabaseCompaction(t *testing.T) {
	// Unchanged non-INBOX folder with full local window must skip UID SEARCH
	if !services.ShouldSkipUnchangedFolderSearch(models.RoleSent, 7, 7, 90, 91, 40, 40, 300) {
		t.Fatal("expected unchanged Sent folder to skip UID SEARCH")
	}
	// New mail (UIDNEXT advanced) must search
	if services.ShouldSkipUnchangedFolderSearch(models.RoleSent, 7, 7, 90, 92, 40, 41, 300) {
		t.Fatal("expected new UIDNEXT to force UID SEARCH")
	}
	// UIDVALIDITY reset must search
	if services.ShouldSkipUnchangedFolderSearch(models.RoleSent, 7, 8, 90, 91, 40, 40, 300) {
		t.Fatal("expected UIDVALIDITY change to force UID SEARCH")
	}
	// INBOX is never skipped (flag reconciliation always required)
	if services.ShouldSkipUnchangedFolderSearch(models.RoleInbox, 7, 7, 90, 91, 40, 40, 500) {
		t.Fatal("expected INBOX never to skip")
	}
	// Incomplete local window must search
	if services.ShouldSkipUnchangedFolderSearch(models.RoleCustom, 7, 7, 90, 91, 10, 40, 200) {
		t.Fatal("expected incomplete local window to force UID SEARCH")
	}

	tmp := t.TempDir()
	st, err := store.Open(tmp)
	if err != nil {
		t.Fatal(err)
	}
	defer st.Close()
	st.CheckpointWALIfNeeded(1 << 20)
	if _, _, err := st.CompactDatabase(); err != nil {
		t.Fatalf("CompactDatabase failed: %v", err)
	}
}

func TestHTMLSanitizationAndSafeCID(t *testing.T) {
	malicious := `<html><head>` +
		`<meta http-equiv="refresh" content="0;url=https://evil.example/phish">` +
		`<base href="https://evil.example/">` +
		`<link rel="stylesheet" href="https://evil.example/x.css">` +
		`<style>.box{background-image:url(https://evil.example/bg.png);color:#222;}</style>` +
		`</head><body>` +
		`<script>alert('xss')</script>` +
		`<iframe src="https://evil.example/frame"></iframe>` +
		`<svg onload="alert(2)"><script>alert(3)</script></svg>` +
		`<form action="https://evil.example/steal"><input type="password"></form>` +
		`<img src="x" onerror="alert(4)">` +
		`<a href="javascript:alert(5)" onclick="alert(6)">Click</a>` +
		`<a href="https://safe.example/ok">Safe</a>` +
		`<img src="cid:good-logo">` +
		`<img src="cid:bad-svg">` +
		`<div style="background:url('https://evil.example/inline.png');color:red;">Hello</div>` +
		`</body></html>`

	msg := models.MailMessage{
		HTMLBody: malicious,
		Attachments: []models.MailAttachment{
			{ContentID: "good-logo", MIMEType: "image/png", RawData: []byte{0x89, 0x50, 0x4e, 0x47}},
			{ContentID: "bad-svg", MIMEType: "image/svg+xml", RawData: []byte(`<svg onload="alert(9)"/>`)},
		},
	}

	out, _, remoteBlocked := services.PrepareReaderHTML(msg, true, true)
	low := strings.ToLower(out)
	for _, forbidden := range []string{
		"<script", "<iframe", "<svg", "<meta", "<base", "<link", "<form",
		"onerror", "onload", "onclick", "javascript:", "evil.example/bg.png", "evil.example/inline.png",
		"data:image/svg",
	} {
		if strings.Contains(low, forbidden) {
			t.Fatalf("expected sanitized HTML to strip %q, got: %s", forbidden, out)
		}
	}
	if !strings.Contains(out, "data:image/png;base64,") {
		t.Fatalf("expected safe PNG cid: to be expanded, got: %s", out)
	}
	if !strings.Contains(out, "https://safe.example/ok") {
		t.Fatalf("expected safe https link to be preserved, got: %s", out)
	}
	if remoteBlocked < 2 {
		t.Fatalf("expected CSS remote url() images to be counted as blocked, got %d", remoteBlocked)
	}
}

func TestMIMEInlineTextBodyParsing(t *testing.T) {
	raw := "From: Sender <sender@example.com>\r\n" +
		"Subject: Inline Body Test\r\n" +
		"MIME-Version: 1.0\r\n" +
		"Content-Type: multipart/mixed; boundary=\"bnd123\"\r\n\r\n" +
		"--bnd123\r\n" +
		"Content-Type: text/plain; charset=utf-8\r\n" +
		"Content-Disposition: inline\r\n\r\n" +
		"Plain inline body content\r\n" +
		"--bnd123\r\n" +
		"Content-Type: text/html; charset=utf-8\r\n" +
		"Content-Disposition: inline\r\n\r\n" +
		"<p>HTML inline body content</p>\r\n" +
		"--bnd123\r\n" +
		"Content-Type: text/plain; charset=utf-8\r\n" +
		"Content-Disposition: attachment; filename=\"notes.txt\"\r\n\r\n" +
		"Attached file text\r\n" +
		"--bnd123--\r\n"

	parsed := protocols.ParseRawMessage("m-inline", []byte(raw))
	if !strings.Contains(parsed.TextBody, "Plain inline body content") {
		t.Fatalf("expected inline text/plain to be parsed as TextBody, got %q", parsed.TextBody)
	}
	if !strings.Contains(parsed.HTMLBody, "<p>HTML inline body content</p>") {
		t.Fatalf("expected inline text/html to be parsed as HTMLBody, got %q", parsed.HTMLBody)
	}
	if len(parsed.Attachments) != 1 || parsed.Attachments[0].Filename != "notes.txt" {
		t.Fatalf("expected exactly 1 attachment (notes.txt), got %+v", parsed.Attachments)
	}
}

func TestUpdaterFailClosedSecurity(t *testing.T) {
	ctx := context.Background()
	// 1. Fail-closed on empty SHA-256
	if _, _, err := services.StageUpdate(ctx, services.UpdateRelease{
		Version:     "4.0.1",
		DownloadURL: "https://unimail.51clb.com/UniMail-4.0.1-Setup.exe",
		SHA256:      "",
	}); err == nil {
		t.Fatal("expected StageUpdate to reject empty SHA-256")
	}
	if _, err := services.DownloadAndLaunchInstaller(ctx, "https://github.com/org/repo/releases/download/v4.0.1/UniMail-4.0.1-Setup.exe", ""); err == nil {
		t.Fatal("expected DownloadAndLaunchInstaller to reject empty SHA-256")
	}
	// 2. Reject untrusted host & non-HTTPS
	if err := services.ValidateUpdateURL("http://unimail.51clb.com/UniMail-4.0.1-Setup.exe"); err == nil {
		t.Fatal("expected ValidateUpdateURL to reject HTTP")
	}
	if err := services.ValidateUpdateURL("https://evil.example.com/UniMail-4.0.1-Setup.exe"); err == nil {
		t.Fatal("expected ValidateUpdateURL to reject untrusted host")
	}
	if err := services.ValidateUpdateURL("https://release-assets.githubusercontent.com/UniMail-4.0.1-Setup.exe"); err != nil {
		t.Fatalf("expected trusted github host to pass, got %v", err)
	}
	// 3. Reject non-semver version
	if _, _, err := services.StageUpdate(ctx, services.UpdateRelease{
		Version:     "..\\..\\evil",
		DownloadURL: "https://unimail.51clb.com/UniMail-4.0.1-Setup.exe",
		SHA256:      strings.Repeat("a", 64),
	}); err == nil {
		t.Fatal("expected StageUpdate to reject path-traversal version")
	}
}

func TestDraftRecipientsUpdateAndUIDReconciliation(t *testing.T) {
	tmp := t.TempDir()
	st, err := store.Open(tmp)
	if err != nil {
		t.Fatal(err)
	}
	defer st.Close()

	acc := models.MailAccount{
		ID: "acc-test", DisplayName: "Test", EmailAddress: "me@example.com", ProviderID: "custom",
		IMAPHost: "imap.example.com", IMAPPort: 993, IMAPSecurity: models.SecurityImplicitTLS,
		SMTPHost: "smtp.example.com", SMTPPort: 465, SMTPSecurity: models.SecurityImplicitTLS,
		IsEnabled: true,
	}
	if err := st.UpsertAccount(acc); err != nil {
		t.Fatal(err)
	}
	draftFolder := models.MailFolder{ID: "acc-test::Drafts", AccountID: acc.ID, IMAPName: "Drafts", DisplayName: "草稿箱", Role: models.RoleDrafts}
	archiveFolder := models.MailFolder{ID: "acc-test::Archive", AccountID: acc.ID, IMAPName: "Archive", DisplayName: "归档", Role: models.RoleArchive}
	if err := st.UpsertFolders([]models.MailFolder{draftFolder, archiveFolder}); err != nil {
		t.Fatal(err)
	}

	// 1. Re-saving edited draft must update To/Cc/Bcc/Date
	t1 := time.Now().Add(-10 * time.Minute).Truncate(time.Second)
	t2 := time.Now().Truncate(time.Second)
	draftID := draftFolder.ID + "::draft-abc"
	if err := st.UpsertMessages([]models.MailMessage{{
		ID: draftID, AccountID: acc.ID, FolderID: draftFolder.ID, FolderRole: models.RoleDrafts,
		UID: 0, Subject: "Draft v1", Date: t1, IsRead: true, IsBodyLoaded: true,
		To: []models.EmailAddress{{Address: "old@example.com"}},
	}}); err != nil {
		t.Fatal(err)
	}
	if err := st.UpsertMessages([]models.MailMessage{{
		ID: draftID, AccountID: acc.ID, FolderID: draftFolder.ID, FolderRole: models.RoleDrafts,
		UID: 0, Subject: "Draft v2", Date: t2, IsRead: true, IsBodyLoaded: true,
		To:  []models.EmailAddress{{Address: "new@example.com"}},
		Cc:  []models.EmailAddress{{Address: "cc@example.com"}},
		Bcc: []models.EmailAddress{{Address: "bcc@example.com"}},
	}}); err != nil {
		t.Fatal(err)
	}
	reloaded, err := st.FetchMessageDetail(draftID)
	if err != nil || reloaded == nil {
		t.Fatalf("failed to reload draft: %v", err)
	}
	if len(reloaded.To) != 1 || reloaded.To[0].Address != "new@example.com" || len(reloaded.Cc) != 1 || len(reloaded.Bcc) != 1 {
		t.Fatalf("expected updated draft recipients, got to=%+v cc=%+v bcc=%+v", reloaded.To, reloaded.Cc, reloaded.Bcc)
	}
	if reloaded.Date.Unix() != t2.Unix() {
		t.Fatalf("expected updated draft date %d, got %d", t2.Unix(), reloaded.Date.Unix())
	}

	// 2. Local Move clears uid=0 and real UID sync preserves label/note/snooze & removes placeholder
	snooze := time.Now().Add(2 * time.Hour).Truncate(time.Second)
	origMsg := models.MailMessage{
		ID: "acc-test::INBOX::42", AccountID: acc.ID, FolderID: "acc-test::INBOX", FolderRole: models.RoleInbox,
		UID: 42, MessageIDHeader: "<unique-42@example.com>", Subject: "Moved Mail", Date: t2,
		IsStarred: true, Label: "Important", Note: "Follow up", SnoozeUntil: &snooze, IsBodyLoaded: true,
	}
	if err := st.UpsertMessages([]models.MailMessage{origMsg}); err != nil {
		t.Fatal(err)
	}
	if err := st.MoveMessageFolder(origMsg.ID, archiveFolder.ID, models.RoleArchive); err != nil {
		t.Fatal(err)
	}
	if st.CountStarred() != 1 || st.CountTodos() != 1 {
		t.Fatalf("expected global starred=1 todo=1, got starred=%d todo=%d", st.CountStarred(), st.CountTodos())
	}
	// Sync brings real Archive UID 7 with same Message-ID
	syncedArchive := models.MailMessage{
		ID: archiveFolder.ID + "::7", AccountID: acc.ID, FolderID: archiveFolder.ID, FolderRole: models.RoleArchive,
		UID: 7, MessageIDHeader: "<unique-42@example.com>", Subject: "Moved Mail", Date: t2, IsBodyLoaded: false,
	}
	if err := st.UpsertMessages([]models.MailMessage{syncedArchive}); err != nil {
		t.Fatal(err)
	}
	inArchive, _ := st.QueryMessages(store.MessageQuery{FolderID: archiveFolder.ID})
	if len(inArchive) != 1 || inArchive[0].UID != 7 || inArchive[0].Label != "Important" || inArchive[0].Note != "Follow up" || inArchive[0].SnoozeUntil == nil {
		t.Fatalf("expected deduplicated archive message preserving metadata, got %+v", inArchive)
	}

	// 3. ReconcileFolderState clears legitimately empty remote folder only when searchSucceeded=true
	if ch, err := st.ReconcileFolderState(archiveFolder.ID, map[uint32]bool{}, false, nil); err != nil || ch != 0 {
		t.Fatalf("expected 0 changes when searchSucceeded=false, got %d err=%v", ch, err)
	}
	if ch, err := st.ReconcileFolderState(archiveFolder.ID, map[uint32]bool{}, true, nil); err != nil || ch != 1 {
		t.Fatalf("expected 1 deletion when empty folder searchSucceeded=true, got %d err=%v", ch, err)
	}
}
