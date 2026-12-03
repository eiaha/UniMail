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
}

func TestUpdaterVersionComparison(t *testing.T) {
	if models.AppVersion != "3.6.0" || models.AppBuild != 29 {
		t.Fatalf("expected version 3.6.0 build 29, got %s build %d", models.AppVersion, models.AppBuild)
	}
	if models.DefaultPreferences().Language != "system" {
		t.Fatalf("expected default language to be system, got %q", models.DefaultPreferences().Language)
	}
	if !services.IsNewerVersion("3.6.1", 29, "3.6.0", 29) {
		t.Fatal("expected 3.6.1 > 3.6.0")
	}
	if !services.IsNewerVersion("3.6.0", 30, "3.6.0", 29) {
		t.Fatal("expected build 30 > build 29")
	}
	if services.IsNewerVersion("3.6.0", 29, "3.6.0", 29) {
		t.Fatal("expected same version & build not newer")
	}
	if services.IsNewerVersion("3.5.9", 99, "3.6.0", 29) {
		t.Fatal("expected older version not newer")
	}
}
