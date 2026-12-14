package unimailmobile

import (
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"os"
	"path/filepath"
	"reflect"
	"strings"
	"testing"
	"time"

	"unimail-mobilecore/internal/models"
	"unimail-mobilecore/internal/protocols"
	"unimail-mobilecore/internal/services"
)

type testEventListener struct {
	events []string
}

func (l *testEventListener) OnEvent(eventType string, payloadJSON string) {
	l.events = append(l.events, eventType)
}

func TestGomobileSignatureCompliance(t *testing.T) {
	isAllowed := func(rt reflect.Type) bool {
		if rt == nil {
			return true
		}
		switch rt.Kind() {
		case reflect.String, reflect.Bool, reflect.Int, reflect.Int8, reflect.Int16, reflect.Int32, reflect.Int64, reflect.Float32, reflect.Float64:
			return true
		case reflect.Slice:
			return rt.Elem().Kind() == reflect.Uint8 // []byte only
		case reflect.Interface:
			if rt.Implements(reflect.TypeOf((*error)(nil)).Elem()) {
				return true
			}
			return rt == reflect.TypeOf((*EventListener)(nil)).Elem() || rt == reflect.TypeOf((*OAuthOpener)(nil)).Elem()
		case reflect.Ptr:
			return rt == reflect.TypeOf((*Engine)(nil))
		}
		return false
	}

	et := reflect.TypeOf((*Engine)(nil))
	for i := 0; i < et.NumMethod(); i++ {
		m := et.Method(i)
		for p := 1; p < m.Type.NumIn(); p++ {
			if !isAllowed(m.Type.In(p)) {
				t.Fatalf("Engine.%s param %d has non-gomobile type %v", m.Name, p, m.Type.In(p))
			}
		}
		for r := 0; r < m.Type.NumOut(); r++ {
			if !isAllowed(m.Type.Out(r)) {
				t.Fatalf("Engine.%s return %d has non-gomobile type %v", m.Name, r, m.Type.Out(r))
			}
		}
	}
}

func TestSnippetNoiseCleanerV42(t *testing.T) {
	noisy := `<!--[if mso]><table><tr><td>MSO ONLY</td></tr></table><![endif]-->` +
		`<head><style>.a{color:red;}</style></head>` +
		`<div style="display:none;max-height:0px;">Hidden preheader text</div>` +
		`<p>Hello&nbsp;&zwnj;&#847;&#x200c;` + "\u200b\u034f\u00ad\ufeff" +
		`World! Track here: (https://click.tracker.example.com/v1/redirect?token=abcdefghijklmnopqrstuvwxyz1234567890)</p>`

	snippet := protocols.MakeSnippet(noisy)
	for _, forbidden := range []string{"MSO ONLY", "Hidden preheader", "color:red", "&zwnj;", "&#847;", "\u200b", "\u034f", "click.tracker.example.com"} {
		if strings.Contains(snippet, forbidden) {
			t.Fatalf("expected snippet to strip %q, got %q", forbidden, snippet)
		}
	}
	if !strings.Contains(snippet, "Hello") || !strings.Contains(snippet, "World!") {
		t.Fatalf("expected clean prose preserved, got %q", snippet)
	}
}

func TestDisambiguateAccountsAndIdentity(t *testing.T) {
	accs := []models.MailAccount{
		{ID: "a1", DisplayName: "Gmail", EmailAddress: "alpha@gmail.com"},
		{ID: "a2", DisplayName: "Gmail", EmailAddress: "beta@gmail.com"},
		{ID: "a3", DisplayName: "work@corp.cn", EmailAddress: "work@corp.cn"},
		{ID: "a4", DisplayName: "Alex Chen", EmailAddress: "alex@nebula.cn"},
	}
	labels := models.DisambiguateAccounts(accs)
	if labels["a1"] != "Gmail (alpha)" || labels["a2"] != "Gmail (beta)" {
		t.Fatalf("expected disambiguated Gmail labels, got %+v", labels)
	}
	if labels["a3"] != "work@corp.cn" {
		t.Fatalf("expected raw email displayName not duplicated, got %q", labels["a3"])
	}
	if labels["a4"] != "Alex Chen" {
		t.Fatalf("expected unique displayName unchanged, got %q", labels["a4"])
	}
	if got := models.PreferredSignOffName(accs[2]); got != "work" {
		t.Fatalf("expected PreferredSignOffName 'work', got %q", got)
	}
	if got := models.FormattedSenderIdentity(accs[2]); got != "work@corp.cn" {
		t.Fatalf("expected FormattedSenderIdentity without duplication, got %q", got)
	}
	if got := models.FormattedSenderIdentity(accs[3]); got != "Alex Chen <alex@nebula.cn>" {
		t.Fatalf("expected FormattedSenderIdentity 'Alex Chen <alex@nebula.cn>', got %q", got)
	}
}

func TestSmartHighlightsTicketAndReceipt(t *testing.T) {
	hl := services.ExtractSmartHighlights(
		"Re: Support Ticket #TK-20261214 / 验证码 654321",
		"运单 SF1698234109 已发货，收据号 RC-884210，总额 ¥499.00",
	)
	byKind := map[models.SmartHighlightKind]models.SmartHighlight{}
	for _, h := range hl {
		byKind[h.Kind] = h
	}
	if byKind[models.HighlightVerificationCode].CopyValue != "654321" || byKind[models.HighlightVerificationCode].IsSearchable {
		t.Fatalf("unexpected otp highlight: %+v", byKind[models.HighlightVerificationCode])
	}
	if byKind[models.HighlightTrackingNumber].CopyValue != "SF1698234109" || !byKind[models.HighlightTrackingNumber].IsSearchable {
		t.Fatalf("unexpected tracking highlight: %+v", byKind[models.HighlightTrackingNumber])
	}
	if byKind[models.HighlightTicketNumber].CopyValue != "TK-20261214" || !byKind[models.HighlightTicketNumber].IsSearchable {
		t.Fatalf("unexpected ticket highlight: %+v", byKind[models.HighlightTicketNumber])
	}
	if byKind[models.HighlightReceiptNumber].CopyValue != "RC-884210" || !byKind[models.HighlightReceiptNumber].IsSearchable {
		t.Fatalf("unexpected receipt highlight: %+v", byKind[models.HighlightReceiptNumber])
	}
	if byKind[models.HighlightAmount].CopyValue != "¥499.00" || byKind[models.HighlightAmount].IsSearchable {
		t.Fatalf("unexpected amount highlight: %+v", byKind[models.HighlightAmount])
	}
}

func TestQuotedReplySplitterV42(t *testing.T) {
	body := "收到，方案没问题。\n\n在 2026年12月13日，Alex <alex@example.com> 写道：\n> 请确认排期\n> 谢谢！"
	split := services.SplitPlainTextReply(body)
	if !split.HasQuotedHistory {
		t.Fatalf("expected quoted history detected")
	}
	if split.LatestReply != "收到，方案没问题。" {
		t.Fatalf("unexpected latestReply: %q", split.LatestReply)
	}
	if !strings.Contains(split.QuotedHistory, "请确认排期") {
		t.Fatalf("unexpected quotedHistory: %q", split.QuotedHistory)
	}
	if !services.IsPredominantlyChinese(split.LatestReply) {
		t.Fatalf("expected Chinese detection true")
	}
	if services.IsPredominantlyChinese("Hello world, this is an English email.") {
		t.Fatalf("expected English detection false")
	}
	if !services.HasHTMLQuotedHistory(`<div>Hi</div><div class="gmail_quote">Old</div>`) {
		t.Fatalf("expected gmail_quote detected")
	}
}

func TestMobileCoreEndToEndV42(t *testing.T) {
	tmp := t.TempDir()
	listener := &testEventListener{}
	eng, err := NewEngine(tmp, listener)
	if err != nil {
		t.Fatalf("NewEngine failed: %v", err)
	}
	defer eng.Close()

	// 1. Load Demo Workspace & Bootstrap
	if err := eng.LoadDemoWorkspace(); err != nil {
		t.Fatalf("LoadDemoWorkspace failed: %v", err)
	}
	bootRaw, err := eng.GetBootstrapJSON()
	if err != nil {
		t.Fatalf("GetBootstrapJSON failed: %v", err)
	}
	var boot bootstrapPayload
	if err := json.Unmarshal([]byte(bootRaw), &boot); err != nil {
		t.Fatalf("unmarshal bootstrap: %v", err)
	}
	if boot.Version != "4.2.0" {
		t.Fatalf("expected version 4.2.0, got %q", boot.Version)
	}
	if len(boot.Accounts) != 4 || len(boot.DisambiguatedLabels) != 4 {
		t.Fatalf("expected 4 demo accounts & labels, got %d / %d", len(boot.Accounts), len(boot.DisambiguatedLabels))
	}
	if len(boot.Templates) < 6 || len(boot.Presets) < 10 {
		t.Fatalf("expected built-in templates & presets, got %d / %d", len(boot.Templates), len(boot.Presets))
	}

	// 2. QueryMessagesJSON (with thread counts, highlights, sortOrder)
	qRaw, err := eng.QueryMessagesJSON(`{"view":"unifiedInbox","sortOrder":"newest","limit":50}`)
	if err != nil {
		t.Fatalf("QueryMessagesJSON failed: %v", err)
	}
	var qRes queryMessagesResponse
	if err := json.Unmarshal([]byte(qRaw), &qRes); err != nil {
		t.Fatalf("unmarshal query: %v", err)
	}
	if qRes.Total < 7 {
		t.Fatalf("expected >= 7 demo inbox messages, got %d", qRes.Total)
	}
	foundThread2 := false
	for _, m := range qRes.Messages {
		if m.ID == "demo-aliyun::INBOX::1001" && m.ThreadCount >= 2 {
			foundThread2 = true
		}
	}
	if !foundThread2 {
		t.Fatalf("expected threadCount >= 2 for Q4 architecture review thread")
	}

	// 3. GetMessageDetailJSON (ticket + receipt + splitReply + calendarInvite)
	detailRaw, err := eng.GetMessageDetailJSON("demo-aliyun::INBOX::1000", false)
	if err != nil {
		t.Fatalf("GetMessageDetailJSON failed: %v", err)
	}
	var detail messageDetailResponse
	if err := json.Unmarshal([]byte(detailRaw), &detail); err != nil {
		t.Fatalf("unmarshal detail: %v", err)
	}
	if !detail.HasQuotedHistory || !detail.SplitReply.HasQuotedHistory {
		t.Fatalf("expected splitReply.hasQuotedHistory=true on demo-aliyun::INBOX::1000")
	}
	if !detail.IsPredominantlyChinese {
		t.Fatalf("expected isPredominantlyChinese=true")
	}
	hasTicket, hasReceipt := false, false
	for _, h := range detail.SmartHighlights {
		if h.Kind == models.HighlightTicketNumber && h.CopyValue == "TK-20261214" && h.IsSearchable {
			hasTicket = true
		}
		if h.Kind == models.HighlightReceiptNumber && h.CopyValue == "RC-884210" && h.IsSearchable {
			hasReceipt = true
		}
	}
	if !hasTicket || !hasReceipt {
		t.Fatalf("expected ticket & receipt highlights, got %+v", detail.SmartHighlights)
	}

	// Check calendar invite parsing on demo-aliyun::INBOX::1001
	calDetailRaw, err := eng.GetMessageDetailJSON("demo-aliyun::INBOX::1001", false)
	if err != nil {
		t.Fatalf("GetMessageDetailJSON(1001) failed: %v", err)
	}
	var calDetail messageDetailResponse
	_ = json.Unmarshal([]byte(calDetailRaw), &calDetail)
	if calDetail.CalendarInvite == nil || !strings.Contains(calDetail.CalendarInvite.Summary, "架构评审会") {
		t.Fatalf("expected parsed CalendarInvite, got %+v", calDetail.CalendarInvite)
	}

	// 4. GetCorrespondenceJSON & BuildQuotedReplyJSON
	corrRaw, err := eng.GetCorrespondenceJSON("demo-aliyun::INBOX::1001")
	if err != nil {
		t.Fatalf("GetCorrespondenceJSON failed: %v", err)
	}
	var corr correspondenceResponse
	_ = json.Unmarshal([]byte(corrRaw), &corr)
	if len(corr.ThreadMessages) < 2 {
		t.Fatalf("expected >= 2 threadMessages, got %d", len(corr.ThreadMessages))
	}
	quotedRaw, err := eng.BuildQuotedReplyJSON("demo-aliyun::INBOX::1001", "forward")
	if err != nil {
		t.Fatalf("BuildQuotedReplyJSON failed: %v", err)
	}
	if !strings.Contains(quotedRaw, "转发邮件") {
		t.Fatalf("expected forward quote header in BuildQuotedReplyJSON")
	}

	// 5. #01 PreviewRuleJSON: read-only + any vs all semantics
	beforeStarred := eng.store.CountStarred()
	prevAnyRaw, err := eng.PreviewRuleJSON(`{"name":"Draft Rule","isEnabled":false,"matchField":"any","matchMode":"any","matchKeyword":"GitHub, 京东","action":"delete"}`)
	if err != nil {
		t.Fatalf("PreviewRuleJSON(any) failed: %v", err)
	}
	var prevAny models.RulePreviewResult
	_ = json.Unmarshal([]byte(prevAnyRaw), &prevAny)
	if prevAny.MatchCount != 2 || prevAny.MatchMode != models.RuleMatchAny || len(prevAny.MatchedAccountIDs) != 2 {
		t.Fatalf("expected 2 matches across 2 accounts for ANY rule, got %+v", prevAny)
	}

	prevAllRaw, err := eng.PreviewRuleJSON(`{"name":"Strict Rule","isEnabled":false,"matchField":"any","matchMode":"all","matchKeyword":"GitHub, 849201","action":"star"}`)
	if err != nil {
		t.Fatalf("PreviewRuleJSON(all) failed: %v", err)
	}
	var prevAll models.RulePreviewResult
	_ = json.Unmarshal([]byte(prevAllRaw), &prevAll)
	if prevAll.MatchCount != 1 || prevAll.MatchMode != models.RuleMatchAll {
		t.Fatalf("expected 1 match for ALL rule, got %+v", prevAll)
	}
	// Verify dry-run did NOT mutate any message
	if eng.store.CountStarred() != beforeStarred {
		t.Fatalf("PreviewRuleJSON mutated store!")
	}
	savedRuleRaw, err := eng.SaveRuleJSON(`{"name":"Saved ALL Rule","isEnabled":true,"matchField":"any","matchMode":"all","matchKeyword":"顺丰, SF1698234109","action":"star"}`)
	if err != nil {
		t.Fatalf("SaveRuleJSON failed: %v", err)
	}
	var savedRule models.MailRule
	_ = json.Unmarshal([]byte(savedRuleRaw), &savedRule)
	if savedRule.MatchMode != models.RuleMatchAll {
		t.Fatalf("expected persisted MatchMode=all, got %q", savedRule.MatchMode)
	}
	affected, err := eng.RunRulesNow()
	if err != nil || affected < 1 {
		t.Fatalf("expected RunRulesNow to affect >= 1 message, affected=%d err=%v", affected, err)
	}

	// 6. #02 & #03 GetAttachmentsJSON (SHA-256 fingerprint + zero-result totalCachedInScope)
	attRaw, err := eng.GetAttachmentsJSON("", "", "")
	if err != nil {
		t.Fatalf("GetAttachmentsJSON failed: %v", err)
	}
	var attRes models.AttachmentCatalogResult
	_ = json.Unmarshal([]byte(attRaw), &attRes)
	if attRes.TotalCachedInScope < 2 || len(attRes.Items) < 2 {
		t.Fatalf("expected >= 2 demo attachments, got %+v", attRes)
	}
	attBytes, err := eng.GetAttachmentBytes("att-demo-1")
	if err != nil || len(attBytes) == 0 {
		t.Fatalf("GetAttachmentBytes failed: %v", err)
	}
	expectedSum := sha256.Sum256(attBytes)
	expectedHex := hex.EncodeToString(expectedSum[:])
	foundFP := false
	for _, it := range attRes.Items {
		if it.ID == "att-demo-1" && it.ContentFingerprint == expectedHex {
			foundFP = true
		}
	}
	if !foundFP {
		t.Fatalf("expected SHA-256 contentFingerprint %s for att-demo-1", expectedHex)
	}
	// Zero-result search still reports TotalCachedInScope > 0 (#02)
	attEmptyRaw, err := eng.GetAttachmentsJSON("", "", "no-such-attachment-xyz")
	if err != nil {
		t.Fatalf("GetAttachmentsJSON empty search failed: %v", err)
	}
	var attEmpty models.AttachmentCatalogResult
	_ = json.Unmarshal([]byte(attEmptyRaw), &attEmpty)
	if len(attEmpty.Items) != 0 || attEmpty.TotalCachedInScope < 2 {
		t.Fatalf("expected 0 items with TotalCachedInScope >= 2, got %+v", attEmpty)
	}
	savedPath, err := eng.SaveAttachmentToPath("att-demo-1", filepath.Join(tmp, "exports"))
	if err != nil {
		t.Fatalf("SaveAttachmentToPath failed: %v", err)
	}
	if _, err := os.Stat(savedPath); err != nil {
		t.Fatalf("expected saved attachment file at %s", savedPath)
	}

	// 7. #05 / #06 / #08 Templates with defaultAccountId, defaultSenderName, placeholders & sample preview
	tplRaw, err := eng.SaveTemplateJSON(`{
		"name": "客户报价单",
		"category": "商务",
		"subject": "【报价】{{项目名}} - {{发件人}}",
		"body": "您好 {{收件人}}，关于 {{项目名}} 的报价有效期至 {{截止日}}。\n{{发件人}}",
		"defaultAccountId": "demo-aliyun",
		"defaultSenderName": "Alex (星云科技)"
	}`)
	if err != nil {
		t.Fatalf("SaveTemplateJSON failed: %v", err)
	}
	var savedTpl models.MailTemplate
	_ = json.Unmarshal([]byte(tplRaw), &savedTpl)
	if savedTpl.DefaultAccountID != "demo-aliyun" || savedTpl.DefaultSenderName != "Alex (星云科技)" {
		t.Fatalf("expected default identity saved, got %+v", savedTpl)
	}
	if len(savedTpl.Placeholders) != 4 {
		t.Fatalf("expected 4 unique placeholders, got %+v", savedTpl.Placeholders)
	}
	if !strings.Contains(savedTpl.SampleSubject, "Alex (星云科技)") || !strings.Contains(savedTpl.SampleBody, "示例截止日") {
		t.Fatalf("unexpected sample preview: subj=%q body=%q", savedTpl.SampleSubject, savedTpl.SampleBody)
	}

	// 8. Contacts CRUD + VIP + vCard export
	savedContactRaw, err := eng.SaveContactJSON(`{"name":"张总","email":"ceo@partner.cn","groupName":"核心客户","note":"Q4 合作","isVip":true}`)
	if err != nil {
		t.Fatalf("SaveContactJSON failed: %v", err)
	}
	var savedContact models.ContactSummary
	_ = json.Unmarshal([]byte(savedContactRaw), &savedContact)
	if savedContact.ID == "" || !savedContact.IsVIP || !savedContact.IsSaved {
		t.Fatalf("unexpected saved contact: %+v", savedContact)
	}
	vcard, err := eng.ExportContactsVCard()
	if err != nil || !strings.Contains(vcard, "FN:张总") || !strings.Contains(vcard, "ceo@partner.cn") {
		t.Fatalf("unexpected vCard output: %q err=%v", vcard, err)
	}
	isVIP, err := eng.ToggleVIPContact("ceo@partner.cn")
	if err != nil || isVIP {
		t.Fatalf("expected VIP toggled off, got %v err=%v", isVIP, err)
	}
	if err := eng.DeleteContact(savedContact.ID); err != nil {
		t.Fatalf("DeleteContact failed: %v", err)
	}

	// 9. Saved Searches CRUD
	ssRaw, err := eng.SaveSearchJSON("未读带附件", "is:unread has:attachment")
	if err != nil {
		t.Fatalf("SaveSearchJSON failed: %v", err)
	}
	var ss models.SavedSearch
	_ = json.Unmarshal([]byte(ssRaw), &ss)
	listSSRaw, err := eng.GetSavedSearchesJSON()
	if err != nil || !strings.Contains(listSSRaw, ss.ID) {
		t.Fatalf("expected saved search in list, got %s err=%v", listSSRaw, err)
	}
	if err := eng.DeleteSavedSearch(ss.ID); err != nil {
		t.Fatalf("DeleteSavedSearch failed: %v", err)
	}

	// 10. Scheduled Sends CRUD + SendScheduledNow (Demo Account)
	schedReq := map[string]any{
		"accountId":      "demo-aliyun",
		"scheduledAtIso": time.Now().Add(2 * time.Hour).UTC().Format(time.RFC3339),
		"request": map[string]any{
			"accountId": "demo-aliyun",
			"to":        []map[string]string{{"name": "Bob", "address": "bob@example.com"}},
			"subject":   "定时周报测试",
			"textBody":  "Hello Bob",
		},
	}
	schedReqBytes, _ := json.Marshal(schedReq)
	jobRaw, err := eng.ScheduleSendJSON(string(schedReqBytes))
	if err != nil {
		t.Fatalf("ScheduleSendJSON failed: %v", err)
	}
	var job models.ScheduledSend
	_ = json.Unmarshal([]byte(jobRaw), &job)
	if job.ID == "" || job.RecipientSummary != "Bob" {
		t.Fatalf("unexpected scheduled job: %+v", job)
	}
	if err := eng.SendScheduledNow(job.ID); err != nil {
		t.Fatalf("SendScheduledNow failed: %v", err)
	}
	remJobsRaw, _ := eng.GetScheduledSendsJSON()
	if strings.Contains(remJobsRaw, job.ID) {
		t.Fatalf("expected scheduled job deleted after SendScheduledNow")
	}

	// 11. Archive + UndoLastAction + BatchAction + BlockSender
	if err := eng.ArchiveMessage("demo-163::INBOX::2002"); err != nil {
		t.Fatalf("ArchiveMessage failed: %v", err)
	}
	undoMsg, err := eng.UndoLastAction()
	if err != nil || !strings.Contains(undoMsg, "撤销归档") {
		t.Fatalf("UndoLastAction failed: msg=%q err=%v", undoMsg, err)
	}
	if err := eng.BlockSender("demo-qq::INBOX::3000", true); err != nil {
		t.Fatalf("BlockSender failed: %v", err)
	}

	// 12. Preferences & CompactDatabaseJSON
	if err := eng.SavePreferencesJSON(`{"language":"zh-Hans","appearance":"dark","visualVibe":"aurora","blockTrackers":true,"blockRemoteImages":true}`); err != nil {
		t.Fatalf("SavePreferencesJSON failed: %v", err)
	}
	prefsRaw, _ := eng.GetPreferencesJSON()
	if !strings.Contains(prefsRaw, `"visualVibe":"aurora"`) {
		t.Fatalf("expected updated preferences, got %s", prefsRaw)
	}
	compactRaw, err := eng.CompactDatabaseJSON()
	if err != nil || !strings.Contains(compactRaw, "afterBytes") {
		t.Fatalf("CompactDatabaseJSON failed: %s err=%v", compactRaw, err)
	}

	// 13. ExitDemoWorkspace
	if err := eng.ExitDemoWorkspace(); err != nil {
		t.Fatalf("ExitDemoWorkspace failed: %v", err)
	}
	statusRaw, err := eng.GetStorageStatusJSON()
	if err != nil || !strings.Contains(statusRaw, `"accountCount":0`) {
		t.Fatalf("expected 0 accounts after ExitDemoWorkspace, got %s err=%v", statusRaw, err)
	}
}
