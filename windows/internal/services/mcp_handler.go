package services

import (
	"context"
	"encoding/json"
	"fmt"
	"strings"
	"time"

	"github.com/google/uuid"

	"unimail-windows/internal/models"
	"unimail-windows/internal/store"
)

// MCPHandler implements JSON-RPC 2.0 Model Context Protocol (2024-11-05) with 1:1 14-tool parity.
type MCPHandler struct {
	store  *store.MailStore
	engine *SyncEngine
}

func NewMCPHandler(st *store.MailStore, eng *SyncEngine) *MCPHandler {
	return &MCPHandler{store: st, engine: eng}
}

func (h *MCPHandler) HandleLine(ctx context.Context, line string) []byte {
	trimmed := strings.TrimSpace(line)
	if trimmed == "" {
		return nil
	}
	var req struct {
		JSONRPC string         `json:"jsonrpc"`
		ID      any            `json:"id"`
		Method  string         `json:"method"`
		Params  map[string]any `json:"params"`
	}
	if err := json.Unmarshal([]byte(trimmed), &req); err != nil {
		return mcpErr(nil, -32700, "Parse error")
	}
	if req.Method == "" {
		if req.ID == nil {
			return nil
		}
		return mcpErr(req.ID, -32600, "Invalid Request")
	}
	if req.ID == nil {
		// JSON-RPC 2.0 notification
		return nil
	}

	switch req.Method {
	case "initialize":
		return mcpOK(req.ID, map[string]any{
			"protocolVersion": "2024-11-05",
			"capabilities":    map[string]any{"tools": map[string]any{}},
			"serverInfo": map[string]any{
				"name":    "unimail-mcp",
				"version": models.AppVersion,
			},
		})
	case "ping":
		return mcpOK(req.ID, map[string]any{})
	case "tools/list":
		return mcpOK(req.ID, map[string]any{"tools": MCPToolSchemas()})
	case "tools/call":
		name, _ := req.Params["name"].(string)
		if name == "" {
			return mcpErr(req.ID, -32602, "Missing tool name")
		}
		args, _ := req.Params["arguments"].(map[string]any)
		if args == nil {
			args = map[string]any{}
		}
		res := h.dispatchTool(ctx, name, args)
		return mcpOK(req.ID, res)
	default:
		return mcpErr(req.ID, -32601, "Method not found: "+req.Method)
	}
}

func (h *MCPHandler) dispatchTool(ctx context.Context, name string, args map[string]any) map[string]any {
	var (
		payload any
		err     error
	)
	switch name {
	case "list_accounts":
		payload, err = h.toolListAccounts()
	case "list_messages":
		payload, err = h.toolListMessages(args)
	case "search_messages":
		payload, err = h.toolSearchMessages(args)
	case "read_message":
		payload, err = h.toolReadMessage(args)
	case "sync_accounts":
		payload, err = h.toolSyncAccounts(ctx, args)
	case "send_email":
		payload, err = h.toolSendEmail(ctx, args)
	case "mark_messages":
		payload, err = h.toolMarkMessages(args)
	case "list_templates":
		payload, err = h.toolListTemplates()
	case "save_template":
		payload, err = h.toolSaveTemplate(args)
	case "delete_template":
		payload, err = h.toolDeleteTemplate(args)
	case "set_email_label":
		payload, err = h.toolSetEmailLabel(args)
	case "set_email_snooze":
		payload, err = h.toolSetEmailSnooze(args)
	case "set_email_note":
		payload, err = h.toolSetEmailNote(args)
	case "list_todo_emails":
		payload, err = h.toolListTodoEmails(args)
	default:
		return mcpToolError("Unknown tool: " + name)
	}
	if err != nil {
		return mcpToolError(err.Error())
	}
	pretty, _ := json.MarshalIndent(payload, "", "  ")
	return map[string]any{
		"content": []map[string]any{{"type": "text", "text": string(pretty)}},
		"isError": false,
	}
}

func (h *MCPHandler) toolListAccounts() (any, error) {
	accounts, err := h.store.FetchAccounts()
	if err != nil {
		return nil, err
	}
	folders, _ := h.store.FetchFolders()
	out := make([]map[string]any, 0, len(accounts))
	for _, a := range accounts {
		unread := 0
		fCnt := 0
		for _, f := range folders {
			if f.AccountID == a.ID {
				fCnt++
				if f.Role == models.RoleInbox {
					unread = f.UnreadCount
				}
			}
		}
		var lastSync any = nil
		if a.LastSyncDate != nil {
			lastSync = a.LastSyncDate.Format(time.RFC3339)
		}
		out = append(out, map[string]any{
			"id":            a.ID,
			"display_name":  a.DisplayName,
			"email_address": a.EmailAddress,
			"provider_id":   a.ProviderID,
			"auth_method":   string(a.AuthMethod),
			"is_enabled":    a.IsEnabled,
			"is_demo":       a.IsDemo,
			"inbox_unread":  unread,
			"folder_count":  fCnt,
			"last_sync":     lastSync,
			"last_error":    a.LastError,
		})
	}
	return out, nil
}

func (h *MCPHandler) resolveAccountID(emailOrName string) (string, error) {
	q := strings.ToLower(strings.TrimSpace(emailOrName))
	if q == "" {
		return "", nil
	}
	accounts, err := h.store.FetchAccounts()
	if err != nil {
		return "", err
	}
	for _, a := range accounts {
		if strings.ToLower(a.EmailAddress) == q || strings.ToLower(a.DisplayName) == q || a.ID == emailOrName {
			return a.ID, nil
		}
	}
	return "", fmt.Errorf("未找到匹配的邮箱账号: %s", emailOrName)
}

func (h *MCPHandler) toolListMessages(args map[string]any) (any, error) {
	accID, err := h.resolveAccountID(strArg(args, "account_email"))
	if err != nil {
		return nil, err
	}
	roleStr := strArg(args, "folder_role")
	if roleStr == "" {
		roleStr = "inbox"
	}
	var role models.FolderRole
	if roleStr != "all" {
		role = models.FolderRole(roleStr)
	}
	limit := intArg(args, "limit", 20)
	if limit > 100 {
		limit = 100
	}
	msgs, err := h.store.QueryMessages(store.MessageQuery{
		AccountID:   accID,
		FolderRole:  role,
		UnreadOnly:  boolArg(args, "unread_only"),
		StarredOnly: boolArg(args, "starred_only"),
		Limit:       limit,
	})
	if err != nil {
		return nil, err
	}
	return summarizeMessages(msgs), nil
}

func (h *MCPHandler) toolSearchMessages(args map[string]any) (any, error) {
	query := strArg(args, "query")
	if query == "" {
		return nil, fmt.Errorf("query 参数不能为空")
	}
	accID, err := h.resolveAccountID(strArg(args, "account_email"))
	if err != nil {
		return nil, err
	}
	msgs, err := h.store.QueryMessages(store.MessageQuery{
		AccountID:  accID,
		SearchText: query,
		Limit:      intArg(args, "limit", 25),
	})
	if err != nil {
		return nil, err
	}
	return summarizeMessages(msgs), nil
}

func (h *MCPHandler) toolReadMessage(args map[string]any) (any, error) {
	id := strArg(args, "message_id")
	if id == "" {
		return nil, fmt.Errorf("message_id 参数不能为空")
	}
	msg, err := h.store.FetchMessageDetail(id)
	if err != nil || msg == nil {
		return nil, fmt.Errorf("未找到邮件: %s", id)
	}
	hl := ExtractSmartHighlights(msg.Subject, msg.TextBody+"\n"+msg.Snippet)
	atts := make([]map[string]any, 0, len(msg.Attachments))
	for _, a := range msg.Attachments {
		atts = append(atts, map[string]any{"id": a.ID, "filename": a.Filename, "mime_type": a.MIMEType, "size": a.Size, "is_inline": a.IsInline})
	}
	return map[string]any{
		"id":          msg.ID,
		"account_id":  msg.AccountID,
		"subject":     msg.Subject,
		"from":        msg.From,
		"to":          msg.To,
		"cc":          msg.Cc,
		"date":        msg.Date.Format(time.RFC3339),
		"is_read":     msg.IsRead,
		"is_starred":  msg.IsStarred,
		"label":       msg.Label,
		"note":        msg.Note,
		"text_body":   msg.TextBody,
		"highlights":  hl,
		"attachments": atts,
	}, nil
}

func (h *MCPHandler) toolSyncAccounts(ctx context.Context, args map[string]any) (any, error) {
	accID, err := h.resolveAccountID(strArg(args, "account_email"))
	if err != nil {
		return nil, err
	}
	if accID != "" {
		accounts, _ := h.store.FetchAccounts()
		for _, a := range accounts {
			if a.ID == accID {
				n, err := h.engine.SyncAccount(ctx, a)
				return map[string]any{"synced_account": a.EmailAddress, "new_messages": n}, err
			}
		}
	}
	n, err := h.engine.SyncAllAccounts(ctx)
	return map[string]any{"new_messages": n}, err
}

func (h *MCPHandler) toolSendEmail(ctx context.Context, args map[string]any) (any, error) {
	accID, err := h.resolveAccountID(strArg(args, "account_email"))
	if err != nil {
		return nil, err
	}
	if accID == "" {
		accounts, _ := h.store.FetchAccounts()
		if len(accounts) == 0 {
			return nil, fmt.Errorf("尚未配置任何邮箱账号")
		}
		accID = accounts[0].ID
	}
	toRaw := strArg(args, "to")
	if toRaw == "" {
		return nil, fmt.Errorf("to 收件人不能为空")
	}
	toAddrs := parseLooseAddresses(toRaw)
	ccAddrs := parseLooseAddresses(strArg(args, "cc"))
	req := models.SendEmailRequest{
		AccountID: accID,
		To:        toAddrs,
		Cc:        ccAddrs,
		Subject:   strArg(args, "subject"),
		TextBody:  strArg(args, "body"),
		HTMLBody:  strArg(args, "html_body"),
	}
	if err := h.engine.SendEmail(ctx, req); err != nil {
		return nil, err
	}
	return map[string]any{"status": "sent", "to": toAddrs, "subject": req.Subject}, nil
}

func (h *MCPHandler) toolMarkMessages(args map[string]any) (any, error) {
	action := strArg(args, "action")
	var ids []string
	if rawList, ok := args["message_ids"].([]any); ok {
		for _, v := range rawList {
			if s, ok := v.(string); ok && s != "" {
				ids = append(ids, s)
			}
		}
	}
	if single := strArg(args, "message_id"); single != "" {
		ids = append(ids, single)
	}
	if len(ids) == 0 {
		return nil, fmt.Errorf("请提供 message_ids")
	}
	folders, _ := h.store.FetchFolders()
	updated := 0
	for _, id := range ids {
		msg, _ := h.store.FetchMessageDetail(id)
		if msg == nil {
			continue
		}
		switch action {
		case "read":
			_ = h.store.UpdateMessageRead(id, true)
			h.engine.SyncFlagRemote(*msg, `\Seen`, true)
		case "unread":
			_ = h.store.UpdateMessageRead(id, false)
			h.engine.SyncFlagRemote(*msg, `\Seen`, false)
		case "star":
			_ = h.store.UpdateMessageStarred(id, true)
			h.engine.SyncFlagRemote(*msg, `\Flagged`, true)
		case "unstar":
			_ = h.store.UpdateMessageStarred(id, false)
			h.engine.SyncFlagRemote(*msg, `\Flagged`, false)
		case "archive":
			if f := findFolderByRole(folders, msg.AccountID, models.RoleArchive); f != nil {
				_ = h.store.MoveMessageFolder(id, f.ID, models.RoleArchive)
			} else {
				_ = h.store.MoveMessageFolder(id, msg.AccountID+"::Archive", models.RoleArchive)
			}
		case "delete":
			if f := findFolderByRole(folders, msg.AccountID, models.RoleTrash); f != nil {
				_ = h.store.MoveMessageFolder(id, f.ID, models.RoleTrash)
			} else {
				_ = h.store.MoveMessageFolder(id, msg.AccountID+"::Trash", models.RoleTrash)
			}
		default:
			return nil, fmt.Errorf("不支持的操作 action: %s", action)
		}
		updated++
	}
	return map[string]any{"action": action, "updated_count": updated}, nil
}

func (h *MCPHandler) toolListTemplates() (any, error) {
	_ = h.store.EnsureBuiltInTemplates()
	return h.store.FetchTemplates()
}

func (h *MCPHandler) toolSaveTemplate(args map[string]any) (any, error) {
	name := strArg(args, "name")
	if name == "" {
		return nil, fmt.Errorf("模板名称 name 不能为空")
	}
	id := strArg(args, "id")
	if id == "" {
		id = uuid.NewString()
	}
	cat := strArg(args, "category")
	if cat == "" {
		cat = "自定义"
	}
	tpl := models.MailTemplate{
		ID:       id,
		Name:     name,
		Category: cat,
		Subject:  strArg(args, "subject"),
		Body:     strArg(args, "body"),
	}
	if err := h.store.UpsertTemplate(tpl); err != nil {
		return nil, err
	}
	return tpl, nil
}

func (h *MCPHandler) toolDeleteTemplate(args map[string]any) (any, error) {
	id := strArg(args, "id")
	if id == "" {
		return nil, fmt.Errorf("模板 id 不能为空")
	}
	if err := h.store.DeleteTemplate(id); err != nil {
		return nil, err
	}
	return map[string]any{"deleted": id}, nil
}

func (h *MCPHandler) toolSetEmailLabel(args map[string]any) (any, error) {
	id := strArg(args, "message_id")
	if id == "" {
		return nil, fmt.Errorf("message_id 不能为空")
	}
	lbl := strArg(args, "label")
	if err := h.store.UpdateMessageMeta(id, &lbl, nil, nil); err != nil {
		return nil, err
	}
	return map[string]any{"message_id": id, "label": lbl}, nil
}

func (h *MCPHandler) toolSetEmailSnooze(args map[string]any) (any, error) {
	id := strArg(args, "message_id")
	if id == "" {
		return nil, fmt.Errorf("message_id 不能为空")
	}
	var unix int64
	if raw := strArg(args, "snooze_until"); raw != "" {
		t, err := time.Parse(time.RFC3339, raw)
		if err != nil {
			return nil, fmt.Errorf("snooze_until 需为 ISO8601/RFC3339 格式: %w", err)
		}
		unix = t.Unix()
	}
	if err := h.store.UpdateMessageMeta(id, nil, nil, &unix); err != nil {
		return nil, err
	}
	return map[string]any{"message_id": id, "snooze_until": unix}, nil
}

func (h *MCPHandler) toolSetEmailNote(args map[string]any) (any, error) {
	id := strArg(args, "message_id")
	if id == "" {
		return nil, fmt.Errorf("message_id 不能为空")
	}
	note := strArg(args, "note")
	if err := h.store.UpdateMessageMeta(id, nil, &note, nil); err != nil {
		return nil, err
	}
	return map[string]any{"message_id": id, "note": note}, nil
}

func (h *MCPHandler) toolListTodoEmails(args map[string]any) (any, error) {
	msgs, err := h.store.QueryMessages(store.MessageQuery{
		TodoOnly: true,
		Limit:    intArg(args, "limit", 50),
	})
	if err != nil {
		return nil, err
	}
	return summarizeMessages(msgs), nil
}

func summarizeMessages(msgs []models.MailMessage) []map[string]any {
	out := make([]map[string]any, 0, len(msgs))
	for _, m := range msgs {
		out = append(out, map[string]any{
			"id":              m.ID,
			"account_id":      m.AccountID,
			"folder_role":     string(m.FolderRole),
			"subject":         m.Subject,
			"from":            m.From,
			"date":            m.Date.Format(time.RFC3339),
			"snippet":         m.Snippet,
			"is_read":         m.IsRead,
			"is_starred":      m.IsStarred,
			"has_attachments": m.HasAttachments,
			"label":           m.Label,
			"note":            m.Note,
			"highlights":      ExtractSmartHighlights(m.Subject, m.Snippet),
		})
	}
	return out
}

func MCPToolSchemas() []map[string]any {
	schema := func(name, desc string, props map[string]any, req []string) map[string]any {
		if props == nil {
			props = map[string]any{}
		}
		if req == nil {
			req = []string{}
		}
		return map[string]any{
			"name":        name,
			"description": desc,
			"inputSchema": map[string]any{
				"type":       "object",
				"properties": props,
				"required":   req,
			},
		}
	}
	return []map[string]any{
		schema("list_accounts", "列出 UniMail 中配置的所有邮箱账号及未读统计", nil, nil),
		schema("list_messages", "按账号、文件夹角色或未读/星标条件列出邮件摘要", map[string]any{
			"account_email": map[string]any{"type": "string"},
			"folder_role":   map[string]any{"type": "string", "description": "inbox|sent|drafts|archive|trash|all"},
			"unread_only":   map[string]any{"type": "boolean"},
			"starred_only":  map[string]any{"type": "boolean"},
			"limit":         map[string]any{"type": "integer"},
		}, nil),
		schema("search_messages", "跨所有邮箱全文检索发件人、主题、正文与备注", map[string]any{
			"query":         map[string]any{"type": "string"},
			"account_email": map[string]any{"type": "string"},
			"limit":         map[string]any{"type": "integer"},
		}, []string{"query"}),
		schema("read_message", "读取指定邮件完整正文、附件列表与自动提取的验证码/运单/金额", map[string]any{
			"message_id": map[string]any{"type": "string"},
		}, []string{"message_id"}),
		schema("sync_accounts", "触发实时 IMAP 邮件同步", map[string]any{
			"account_email": map[string]any{"type": "string"},
		}, nil),
		schema("send_email", "通过已配置邮箱直接发送邮件", map[string]any{
			"account_email": map[string]any{"type": "string"},
			"to":            map[string]any{"type": "string"},
			"cc":            map[string]any{"type": "string"},
			"subject":       map[string]any{"type": "string"},
			"body":          map[string]any{"type": "string"},
			"html_body":     map[string]any{"type": "string"},
		}, []string{"to", "subject", "body"}),
		schema("mark_messages", "批量标记邮件已读/未读/星标/归档/删除", map[string]any{
			"message_ids": map[string]any{"type": "array", "items": map[string]any{"type": "string"}},
			"action":      map[string]any{"type": "string", "description": "read|unread|star|unstar|archive|delete"},
		}, []string{"message_ids", "action"}),
		schema("list_templates", "获取所有内置与自定义发信模板", nil, nil),
		schema("save_template", "创建或更新发信模板", map[string]any{
			"id":       map[string]any{"type": "string"},
			"name":     map[string]any{"type": "string"},
			"category": map[string]any{"type": "string"},
			"subject":  map[string]any{"type": "string"},
			"body":     map[string]any{"type": "string"},
		}, []string{"name", "subject", "body"}),
		schema("delete_template", "删除指定发信模板", map[string]any{"id": map[string]any{"type": "string"}}, []string{"id"}),
		schema("set_email_label", "为邮件设置或清除自定义标签", map[string]any{
			"message_id": map[string]any{"type": "string"},
			"label":      map[string]any{"type": "string"},
		}, []string{"message_id"}),
		schema("set_email_snooze", "为邮件设置待办提醒时间（RFC3339）或传空清除", map[string]any{
			"message_id":   map[string]any{"type": "string"},
			"snooze_until": map[string]any{"type": "string"},
		}, []string{"message_id"}),
		schema("set_email_note", "为邮件添加或修改私人备注", map[string]any{
			"message_id": map[string]any{"type": "string"},
			"note":       map[string]any{"type": "string"},
		}, []string{"message_id"}),
		schema("list_todo_emails", "列出所有含提醒、标签或备注的待办邮件", map[string]any{
			"limit": map[string]any{"type": "integer"},
		}, nil),
	}
}

func mcpOK(id any, result any) []byte {
	b, _ := json.Marshal(map[string]any{"jsonrpc": "2.0", "id": id, "result": result})
	return b
}

func mcpErr(id any, code int, msg string) []byte {
	b, _ := json.Marshal(map[string]any{"jsonrpc": "2.0", "id": id, "error": map[string]any{"code": code, "message": msg}})
	return b
}

func mcpToolError(msg string) map[string]any {
	return map[string]any{
		"content": []map[string]any{{"type": "text", "text": msg}},
		"isError": true,
	}
}

func strArg(m map[string]any, key string) string {
	v, _ := m[key].(string)
	return strings.TrimSpace(v)
}

func boolArg(m map[string]any, key string) bool {
	v, _ := m[key].(bool)
	return v
}

func intArg(m map[string]any, key string, def int) int {
	if v, ok := m[key].(float64); ok && int(v) > 0 {
		return int(v)
	}
	return def
}

func parseLooseAddresses(raw string) []models.EmailAddress {
	raw = strings.NewReplacer("；", ",", ";", ",", "，", ",").Replace(raw)
	parts := strings.Split(raw, ",")
	var out []models.EmailAddress
	for _, p := range parts {
		t := strings.TrimSpace(p)
		if t != "" && strings.Contains(t, "@") {
			out = append(out, models.EmailAddress{Address: t})
		}
	}
	return out
}
