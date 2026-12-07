package internal_test

import (
	"context"
	"encoding/json"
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
	if err := st.DeleteFolder(customF.ID); err != nil {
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
	if models.AppVersion != "3.9.2" || models.AppBuild != 43 {
		t.Fatalf("expected version 3.9.2 build 43, got %s build %d", models.AppVersion, models.AppBuild)
	}
	prefs := models.DefaultPreferences()
	if prefs.Language != "system" {
		t.Fatalf("expected default language to be system, got %q", prefs.Language)
	}
	if prefs.UndoSendDelay != 5 {
		t.Fatalf("expected default UndoSendDelay to be 5, got %d", prefs.UndoSendDelay)
	}
	if !services.IsNewerVersion("3.9.3", 43, "3.9.2", 43) {
		t.Fatal("expected 3.9.3 > 3.9.2")
	}
	if !services.IsNewerVersion("3.9.2", 44, "3.9.2", 43) {
		t.Fatal("expected build 44 > build 43")
	}
	if services.IsNewerVersion("3.9.2", 43, "3.9.2", 43) {
		t.Fatal("expected same version & build not newer")
	}
	if services.IsNewerVersion("3.9.1", 99, "3.9.2", 43) {
		t.Fatal("expected older version not newer")
	}
}
