import Foundation

/// Standards-compliant MCP (Model Context Protocol, JSON-RPC 2.0) server core
/// allowing AI Agents (Antigravity, Claude Desktop, Cursor, Codex, etc.) to
/// query accounts, search/read emails, extract OTP codes, sync mailboxes,
/// manage templates, and send emails through UniMail.
public actor UniMailMCPHandler {
    private let store: MailStore
    private let engine: MailSyncEngine

    public init(store: MailStore, secretStore: SecretStore) {
        self.store = store
        self.engine = MailSyncEngine(store: store, secretStore: secretStore)
    }

    /// Processes a single JSON-RPC 2.0 line and returns the response JSON Data (or nil for notifications/empty lines).
    public func handleLine(_ line: String) async -> Data? {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        guard let rawData = trimmed.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: rawData) as? [String: Any] else {
            return makeErrorResponse(id: nil, code: -32700, message: "Parse error")
        }

        let id = json["id"]
        guard let method = json["method"] as? String else {
            return id == nil ? nil : makeErrorResponse(id: id, code: -32600, message: "Invalid Request")
        }

        // JSON-RPC 2.0 §4.1: any request without an `id` is a notification and MUST NOT receive a response
        if id == nil {
            return nil
        }

        let params = json["params"] as? [String: Any] ?? [:]

        switch method {
        case "initialize":
            let result: [String: Any] = [
                "protocolVersion": "2024-11-05",
                "capabilities": [
                    "tools": [:]
                ],
                "serverInfo": [
                    "name": "unimail-mcp",
                    "version": UniMailVersion.current
                ]
            ]
            return makeSuccessResponse(id: id, result: result)

        case "ping":
            return makeSuccessResponse(id: id, result: [:])

        case "tools/list":
            return makeSuccessResponse(id: id, result: ["tools": Self.toolSchemas()])

        case "tools/call":
            guard let toolName = params["name"] as? String else {
                return makeErrorResponse(id: id, code: -32602, message: "Missing tool name")
            }
            let args = params["arguments"] as? [String: Any] ?? [:]
            let toolResult = await callTool(name: toolName, args: args)
            return makeSuccessResponse(id: id, result: toolResult)

        default:
            return makeErrorResponse(id: id, code: -32601, message: "Method not found: \(method)")
        }
    }

    // MARK: - Tool Dispatcher

    private func callTool(name: String, args: [String: Any]) async -> [String: Any] {
        do {
            let payload: Any
            switch name {
            case "list_accounts":
                payload = try await toolListAccounts()
            case "list_messages":
                payload = try await toolListMessages(args: args)
            case "search_messages":
                payload = try await toolSearchMessages(args: args)
            case "read_message":
                payload = try await toolReadMessage(args: args)
            case "sync_accounts":
                payload = try await toolSyncAccounts(args: args)
            case "send_email":
                payload = try await toolSendEmail(args: args)
            case "mark_messages":
                payload = try await toolMarkMessages(args: args)
            case "list_templates":
                payload = try await toolListTemplates()
            case "save_template":
                payload = try await toolSaveTemplate(args: args)
            case "delete_template":
                payload = try await toolDeleteTemplate(args: args)
            case "set_email_label":
                payload = try await toolSetEmailLabel(args: args)
            case "set_email_snooze":
                payload = try await toolSetEmailSnooze(args: args)
            case "set_email_note":
                payload = try await toolSetEmailNote(args: args)
            case "list_todo_emails":
                payload = try await toolListTodoEmails(args: args)
            default:
                return toolError("Unknown tool: \(name)")
            }

            let text = encodePrettyJSON(payload)
            return [
                "content": [
                    ["type": "text", "text": text]
                ],
                "isError": false
            ]
        } catch {
            return toolError(error.localizedDescription)
        }
    }

    // MARK: - Concrete MCP Tools

    private func toolListAccounts() async throws -> [[String: Any]] {
        let accounts = try await store.fetchAccounts()
        let folders = try await store.fetchFolders()
        let iso = ISO8601DateFormatter()

        return accounts.map { acc in
            let accFolders = folders.filter { $0.accountId == acc.id }
            let inboxUnread = accFolders.first(where: { $0.role == .inbox })?.unreadCount ?? 0
            return [
                "id": acc.id.uuidString,
                "display_name": acc.displayName,
                "email_address": acc.emailAddress,
                "provider_id": acc.providerId,
                "auth_method": acc.authMethod.rawValue,
                "is_enabled": acc.isEnabled,
                "is_demo": acc.isDemo,
                "inbox_unread": inboxUnread,
                "folder_count": accFolders.count,
                "last_sync": acc.lastSyncDate.map { iso.string(from: $0) } ?? NSNull(),
                "last_error": acc.lastError ?? NSNull()
            ]
        }
    }

    private func toolListMessages(args: [String: Any]) async throws -> [[String: Any]] {
        let accountEmail = args["account_email"] as? String
        let roleRaw = args["folder_role"] as? String ?? "inbox"
        let unreadOnly = args["unread_only"] as? Bool ?? false
        let starredOnly = args["starred_only"] as? Bool ?? false
        let limit = min(100, max(1, args["limit"] as? Int ?? 20))

        let accounts = try await store.fetchAccounts()
        let accountId = try resolveAccountIdStrict(emailOrName: accountEmail, accounts: accounts)
        let role: FolderRole?
        if roleRaw == "all" {
            role = nil
        } else if let parsedRole = FolderRole(rawValue: roleRaw) {
            role = parsedRole
        } else {
            throw NSError(domain: "UniMailMCP", code: 10, userInfo: [
                NSLocalizedDescriptionKey: "无效的 folder_role「\(roleRaw)」，支持：inbox、sent、drafts、archive、trash、junk、all"
            ])
        }

        let messages = try await store.fetchMessages(
            folderRole: role,
            accountId: accountId,
            unreadOnly: unreadOnly,
            starredOnly: starredOnly,
            limit: limit
        )
        return formatMessageSummaries(messages, accounts: accounts)
    }

    private func toolSearchMessages(args: [String: Any]) async throws -> [[String: Any]] {
        guard let query = args["query"] as? String, !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw NSError(domain: "UniMailMCP", code: 1, userInfo: [NSLocalizedDescriptionKey: "query 参数不能为空"])
        }
        let accountEmail = args["account_email"] as? String
        let limit = min(100, max(1, args["limit"] as? Int ?? 20))

        let accounts = try await store.fetchAccounts()
        let accountId = try resolveAccountIdStrict(emailOrName: accountEmail, accounts: accounts)
        let messages = try await store.fetchMessages(accountId: accountId, searchQuery: query, limit: limit)
        return formatMessageSummaries(messages, accounts: accounts)
    }

    private func toolReadMessage(args: [String: Any]) async throws -> [String: Any] {
        guard let messageId = args["message_id"] as? String, !messageId.isEmpty else {
            throw NSError(domain: "UniMailMCP", code: 2, userInfo: [NSLocalizedDescriptionKey: "缺少 message_id 参数"])
        }
        guard let base = try await store.fetchMessageDetail(id: messageId) else {
            throw NSError(domain: "UniMailMCP", code: 3, userInfo: [NSLocalizedDescriptionKey: "未找到邮件：\(messageId)"])
        }

        let accounts = try await store.fetchAccounts()
        let folders = try await store.fetchFolders(accountId: base.accountId)
        let acc = accounts.first(where: { $0.id == base.accountId })
        let folder = folders.first(where: { $0.id == base.folderId })

        let detailed: MailMessage
        if let acc {
            detailed = try await engine.loadMessageDetail(messageId: messageId, account: acc, folder: folder) ?? base
        } else {
            detailed = base
        }

        let plainText = detailed.textBody ?? MIMEParser.stripHTML(detailed.htmlBody ?? detailed.snippet)
        let highlights = SmartContentExtractor.extract(subject: detailed.subject, text: plainText)
        let calendarInvite = CalendarInviteParser.extract(from: detailed)
        let iso = ISO8601DateFormatter()

        var out: [String: Any] = [
            "id": detailed.id,
            "account_email": acc?.emailAddress ?? "",
            "subject": detailed.subject,
            "from": detailed.from.formattedRFC5322,
            "to": detailed.to.map(\.formattedRFC5322),
            "cc": detailed.cc.map(\.formattedRFC5322),
            "date": iso.string(from: detailed.date),
            "is_read": detailed.isRead,
            "is_starred": detailed.isStarred,
            "color_label": detailed.colorLabel?.rawValue ?? "",
            "snooze_until": detailed.snoozeUntil.map { iso.string(from: $0) } ?? "",
            "private_note": detailed.privateNote ?? "",
            "text_body": plainText,
            "attachments": detailed.attachments.filter { !$0.isInline }.map { [
                "filename": $0.filename,
                "mime_type": $0.mimeType,
                "size": $0.size
            ] },
            "smart_highlights": highlights.map { [
                "kind": $0.kind.rawValue,
                "label": $0.label,
                "value": $0.copyValue
            ] }
        ]
        if let invite = calendarInvite {
            out["calendar_invite"] = [
                "summary": invite.summary,
                "start": invite.startDate.map { iso.string(from: $0) } ?? "",
                "end": invite.endDate.map { iso.string(from: $0) } ?? "",
                "is_all_day": invite.isAllDay,
                "location": invite.location ?? "",
                "organizer": invite.organizer ?? ""
            ]
        }
        return out
    }

    private func toolSyncAccounts(args: [String: Any]) async throws -> [[String: Any]] {
        let targetEmail = args["account_email"] as? String
        let accounts = try await store.fetchAccounts().filter(\.isEnabled)
        let filtered: [MailAccount]
        if let targetEmail, !targetEmail.isEmpty {
            filtered = accounts.filter {
                $0.emailAddress.caseInsensitiveCompare(targetEmail) == .orderedSame
                    || $0.displayName.localizedCaseInsensitiveContains(targetEmail)
            }
        } else {
            filtered = accounts
        }

        var report: [[String: Any]] = []
        for acc in filtered {
            do {
                let outcome = try await engine.syncAccount(acc)
                report.append([
                    "account_email": acc.emailAddress,
                    "status": "ok",
                    "new_unread_count": outcome.newUnreadInboxMessages.count,
                    "new_subjects": outcome.newUnreadInboxMessages.map(\.subject)
                ])
            } catch {
                report.append([
                    "account_email": acc.emailAddress,
                    "status": "error",
                    "error": error.localizedDescription
                ])
            }
        }
        return report
    }

    private func toolSendEmail(args: [String: Any]) async throws -> [String: Any] {
        let accounts = try await store.fetchAccounts()
        guard !accounts.isEmpty else {
            throw NSError(domain: "UniMailMCP", code: 4, userInfo: [NSLocalizedDescriptionKey: "UniMail 中尚未配置任何邮箱账号"])
        }

        let fromQuery = (args["from_account"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let account: MailAccount
        if let fromQuery, !fromQuery.isEmpty {
            guard let matched = accounts.first(where: {
                $0.emailAddress.caseInsensitiveCompare(fromQuery) == .orderedSame
                    || $0.displayName.localizedCaseInsensitiveContains(fromQuery)
                    || $0.id.uuidString.caseInsensitiveCompare(fromQuery) == .orderedSame
            }) else {
                let available = accounts.map(\.emailAddress).joined(separator: ", ")
                throw NSError(domain: "UniMailMCP", code: 11, userInfo: [
                    NSLocalizedDescriptionKey: "未找到匹配的发件账号「\(fromQuery)」，可用账号：\(available)"
                ])
            }
            account = matched
        } else {
            account = accounts[0]
        }

        let toRaw = (args["to"] as? [String]) ?? ((args["to"] as? String).map { [$0] } ?? [])
        let toList = toRaw.flatMap { MIMEParser.parseAddressList($0) }
        guard !toList.isEmpty else {
            throw NSError(domain: "UniMailMCP", code: 5, userInfo: [NSLocalizedDescriptionKey: "请至少提供一位有效收件人 (to)"])
        }

        let ccRaw = (args["cc"] as? [String]) ?? ((args["cc"] as? String).map { [$0] } ?? [])
        let bccRaw = (args["bcc"] as? [String]) ?? ((args["bcc"] as? String).map { [$0] } ?? [])
        let ccList = ccRaw.flatMap { MIMEParser.parseAddressList($0) }
        let bccList = bccRaw.flatMap { MIMEParser.parseAddressList($0) }

        var subject = args["subject"] as? String ?? ""
        var body = args["body"] as? String ?? ""

        // Optional template rendering by template_name
        if let tplName = args["template_name"] as? String, !tplName.isEmpty {
            let templates = try await store.fetchTemplates()
            guard let tpl = templates.first(where: { $0.name.localizedCaseInsensitiveContains(tplName) }) else {
                throw NSError(domain: "UniMailMCP", code: 6, userInfo: [NSLocalizedDescriptionKey: "未找到名为「\(tplName)」的邮件模板"])
            }
            let vars = args["template_variables"] as? [String: String] ?? [:]
            let rendered = tpl.rendered(
                senderName: account.displayName,
                recipientName: toList.first?.displayLabel,
                extraVariables: vars
            )
            if subject.isEmpty { subject = rendered.subject }
            if body.isEmpty { body = rendered.body }
        }

        let draft = OutgoingMessage(
            fromAccountId: account.id,
            to: toList,
            cc: ccList,
            bcc: bccList,
            subject: subject.isEmpty ? "（无主题）" : subject,
            textBody: body
        )
        try await engine.sendMessage(draft, account: account)
        return [
            "status": "sent",
            "from": account.emailAddress,
            "to": toList.map(\.address),
            "subject": draft.subject
        ]
    }

    private func toolMarkMessages(args: [String: Any]) async throws -> [String: Any] {
        guard let ids = args["message_ids"] as? [String], !ids.isEmpty else {
            throw NSError(domain: "UniMailMCP", code: 7, userInfo: [NSLocalizedDescriptionKey: "请提供 message_ids 数组"])
        }
        let accounts = try await store.fetchAccounts()
        let folders = try await store.fetchFolders()
        let accMap = Dictionary(uniqueKeysWithValues: accounts.map { ($0.id, $0) })
        let folderMap = Dictionary(uniqueKeysWithValues: folders.map { ($0.id, $0) })

        var targets: [MailMessage] = []
        for id in ids {
            if let m = try await store.fetchMessageDetail(id: id) {
                targets.append(m)
            }
        }
        guard !targets.isEmpty else {
            return ["updated": 0]
        }

        let isReadArg = args["is_read"] as? Bool
        let isStarredArg = args["is_starred"] as? Bool
        guard isReadArg != nil || isStarredArg != nil else {
            throw NSError(domain: "UniMailMCP", code: 12, userInfo: [
                NSLocalizedDescriptionKey: "请至少指定 is_read 或 is_starred 参数之一"
            ])
        }

        if let isRead = isReadArg {
            try await engine.batchSetRead(messages: targets, isRead: isRead, accountsById: accMap, foldersById: folderMap)
        }
        if let isStarred = isStarredArg {
            try await engine.batchSetStarred(messages: targets, isStarred: isStarred, accountsById: accMap, foldersById: folderMap)
        }
        return ["updated": targets.count]
    }

    private func toolListTemplates() async throws -> [[String: Any]] {
        let templates = try await store.fetchTemplates()
        return templates.map { tpl in
            [
                "id": tpl.id.uuidString,
                "name": tpl.name,
                "category": tpl.category,
                "subject": tpl.subject,
                "body": tpl.body,
                "is_built_in": tpl.isBuiltIn
            ]
        }
    }

    private func toolSaveTemplate(args: [String: Any]) async throws -> [String: Any] {
        guard let name = args["name"] as? String, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let subject = args["subject"] as? String,
              let body = args["body"] as? String else {
            throw NSError(domain: "UniMailMCP", code: 8, userInfo: [NSLocalizedDescriptionKey: "name、subject、body 参数必填"])
        }
        let category = (args["category"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let id = (args["id"] as? String).flatMap(UUID.init(uuidString:)) ?? UUID()
        let tpl = MailTemplate(
            id: id,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            category: (category?.isEmpty == false) ? category! : "自定义",
            subject: subject,
            body: body,
            isBuiltIn: false,
            updatedAt: Date()
        )
        try await store.upsertTemplate(tpl)
        return ["status": "saved", "id": tpl.id.uuidString, "name": tpl.name]
    }

    private func toolDeleteTemplate(args: [String: Any]) async throws -> [String: Any] {
        guard let idStr = args["id"] as? String, let uuid = UUID(uuidString: idStr) else {
            throw NSError(domain: "UniMailMCP", code: 9, userInfo: [NSLocalizedDescriptionKey: "请提供有效的模板 UUID (id)"])
        }
        try await store.deleteTemplate(id: uuid)
        return ["status": "deleted", "id": idStr]
    }

    // MARK: - Formatting & Schema Helpers

    private func resolveAccountIdStrict(emailOrName: String?, accounts: [MailAccount]) throws -> UUID? {
        guard let q = emailOrName?.trimmingCharacters(in: .whitespacesAndNewlines), !q.isEmpty else {
            return nil
        }
        guard let found = accounts.first(where: {
            $0.emailAddress.caseInsensitiveCompare(q) == .orderedSame
                || $0.displayName.localizedCaseInsensitiveContains(q)
                || $0.id.uuidString.caseInsensitiveCompare(q) == .orderedSame
        }) else {
            let available = accounts.map(\.emailAddress).joined(separator: ", ")
            throw NSError(domain: "UniMailMCP", code: 13, userInfo: [
                NSLocalizedDescriptionKey: "未找到匹配的账号「\(q)」，可用账号：\(available)"
            ])
        }
        return found.id
    }

    private func formatMessageSummaries(_ messages: [MailMessage], accounts: [MailAccount]) -> [[String: Any]] {
        let accMap = Dictionary(uniqueKeysWithValues: accounts.map { ($0.id, $0) })
        let iso = ISO8601DateFormatter()
        return messages.map { m in
            let highlights = SmartContentExtractor.extract(subject: m.subject, text: m.snippet)
            return [
                "id": m.id,
                "account_email": accMap[m.accountId]?.emailAddress ?? "",
                "account_name": accMap[m.accountId]?.displayName ?? "",
                "folder_role": m.folderRole.rawValue,
                "subject": m.subject,
                "from": m.from.formattedRFC5322,
                "date": iso.string(from: m.date),
                "snippet": m.snippet,
                "is_read": m.isRead,
                "is_starred": m.isStarred,
                "has_attachments": m.hasAttachments,
                "color_label": m.colorLabel?.rawValue ?? "",
                "snooze_until": m.snoozeUntil.map { iso.string(from: $0) } ?? "",
                "private_note": m.privateNote ?? "",
                "smart_highlights": highlights.map { ["kind": $0.kind.rawValue, "value": $0.copyValue] }
            ]
        }
    }

    private func toolSetEmailLabel(args: [String: Any]) async throws -> [String: Any] {
        guard let messageId = args["message_id"] as? String, !messageId.isEmpty else {
            throw NSError(domain: "UniMailMCP", code: 20, userInfo: [NSLocalizedDescriptionKey: "缺少 message_id 参数"])
        }
        guard try await store.fetchMessageDetail(id: messageId) != nil else {
            throw NSError(domain: "UniMailMCP", code: 21, userInfo: [NSLocalizedDescriptionKey: "未找到邮件：\(messageId)"])
        }
        let rawLabel = (args["label"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let label: MailLabelColor?
        if let rawLabel, !rawLabel.isEmpty, rawLabel != "none", rawLabel != "clear" {
            guard let parsed = MailLabelColor(rawValue: rawLabel) else {
                throw NSError(domain: "UniMailMCP", code: 22, userInfo: [
                    NSLocalizedDescriptionKey: "无效的颜色标签「\(rawLabel)」，支持：red / orange / green / blue / purple 或留空清除"
                ])
            }
            label = parsed
        } else {
            label = nil
        }
        try await store.setMessageLabel(id: messageId, label: label)
        return [
            "status": "updated",
            "message_id": messageId,
            "color_label": label?.rawValue ?? ""
        ]
    }

    private func toolSetEmailSnooze(args: [String: Any]) async throws -> [String: Any] {
        guard let messageId = args["message_id"] as? String, !messageId.isEmpty else {
            throw NSError(domain: "UniMailMCP", code: 23, userInfo: [NSLocalizedDescriptionKey: "缺少 message_id 参数"])
        }
        guard try await store.fetchMessageDetail(id: messageId) != nil else {
            throw NSError(domain: "UniMailMCP", code: 24, userInfo: [NSLocalizedDescriptionKey: "未找到邮件：\(messageId)"])
        }
        let iso = ISO8601DateFormatter()
        let rawUntil = (args["snooze_until_iso"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let targetDate: Date?
        if let rawUntil, !rawUntil.isEmpty {
            guard let parsed = iso.date(from: rawUntil) else {
                throw NSError(domain: "UniMailMCP", code: 25, userInfo: [
                    NSLocalizedDescriptionKey: "无效的 ISO-8601 时间格式：\(rawUntil)"
                ])
            }
            targetDate = parsed
        } else {
            targetDate = nil
        }
        try await store.setMessageSnooze(id: messageId, until: targetDate)
        return [
            "status": "updated",
            "message_id": messageId,
            "snooze_until": targetDate.map { iso.string(from: $0) } ?? ""
        ]
    }

    private func toolSetEmailNote(args: [String: Any]) async throws -> [String: Any] {
        guard let messageId = args["message_id"] as? String, !messageId.isEmpty else {
            throw NSError(domain: "UniMailMCP", code: 26, userInfo: [NSLocalizedDescriptionKey: "缺少 message_id 参数"])
        }
        guard try await store.fetchMessageDetail(id: messageId) != nil else {
            throw NSError(domain: "UniMailMCP", code: 27, userInfo: [NSLocalizedDescriptionKey: "未找到邮件：\(messageId)"])
        }
        let note = args["note"] as? String
        try await store.setMessageNote(id: messageId, note: note)
        return [
            "status": "updated",
            "message_id": messageId,
            "private_note": note?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        ]
    }

    private func toolListTodoEmails(args: [String: Any]) async throws -> [[String: Any]] {
        let accounts = try await store.fetchAccounts()
        let accountId = try resolveAccountIdStrict(emailOrName: args["account_email"] as? String, accounts: accounts)
        let limit = min(100, max(1, (args["limit"] as? Int) ?? 30))
        let messages = try await store.fetchTodoAndLabeledMessages(accountId: accountId, limit: limit)
        return formatMessageSummaries(messages, accounts: accounts)
    }

    private func makeSuccessResponse(id: Any?, result: Any) -> Data {
        let obj: [String: Any] = [
            "jsonrpc": "2.0",
            "id": id ?? NSNull(),
            "result": result
        ]
        return (try? JSONSerialization.data(withJSONObject: obj)) ?? Data()
    }

    private func makeErrorResponse(id: Any?, code: Int, message: String) -> Data {
        let obj: [String: Any] = [
            "jsonrpc": "2.0",
            "id": id ?? NSNull(),
            "error": ["code": code, "message": message]
        ]
        return (try? JSONSerialization.data(withJSONObject: obj)) ?? Data()
    }

    private func toolError(_ message: String) -> [String: Any] {
        [
            "content": [["type": "text", "text": "Error: \(message)"]],
            "isError": true
        ]
    }

    private func encodePrettyJSON(_ value: Any) -> String {
        guard JSONSerialization.isValidJSONObject(value),
              let data = try? JSONSerialization.data(withJSONObject: value, options: [.prettyPrinted, .sortedKeys]),
              let str = String(data: data, encoding: .utf8) else {
            return String(describing: value)
        }
        return str
    }

    public static func toolSchemas() -> [[String: Any]] {
        [
            [
                "name": "list_accounts",
                "description": "列出 UniMail 中已接入的全部邮箱账号、服务商、未读数与最近同步状态。",
                "inputSchema": ["type": "object", "properties": [:]]
            ],
            [
                "name": "list_messages",
                "description": "查询统一收件箱或指定邮箱账号/文件夹的邮件列表，支持筛选未读与星标邮件。",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "account_email": ["type": "string", "description": "可选，按邮箱地址或显示名称过滤"],
                        "folder_role": ["type": "string", "description": "inbox / sent / drafts / archive / trash / all（默认 inbox）"],
                        "unread_only": ["type": "boolean", "description": "仅返回未读邮件"],
                        "starred_only": ["type": "boolean", "description": "仅返回星标邮件"],
                        "limit": ["type": "integer", "description": "返回数量上限，默认 20，最大 100"]
                    ]
                ]
            ],
            [
                "name": "search_messages",
                "description": "跨所有邮箱账号全文检索主题、发件人、摘要与正文。",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "query": ["type": "string", "description": "搜索关键词"],
                        "account_email": ["type": "string", "description": "可选，限定单个邮箱账号"],
                        "limit": ["type": "integer", "description": "返回数量上限，默认 20"]
                    ],
                    "required": ["query"]
                ]
            ],
            [
                "name": "read_message",
                "description": "读取指定邮件的完整正文、附件清单，并自动提取验证码、快递单号和金额。",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "message_id": ["type": "string", "description": "list_messages 或 search_messages 返回的邮件 id"]
                    ],
                    "required": ["message_id"]
                ]
            ],
            [
                "name": "sync_accounts",
                "description": "立即触发 IMAP 增量同步，拉取全部或指定邮箱的最新邮件。",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "account_email": ["type": "string", "description": "可选，不传则同步全部已启用账号"]
                    ]
                ]
            ],
            [
                "name": "send_email",
                "description": "通过指定邮箱账号发送真实邮件，支持直接填写内容或套用 UniMail 内置/自定义模板。",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "from_account": ["type": "string", "description": "发件邮箱地址或显示名（可选，默认首个账号）"],
                        "to": ["type": "array", "items": ["type": "string"], "description": "收件人邮箱列表"],
                        "cc": ["type": "array", "items": ["type": "string"], "description": "抄送列表（可选）"],
                        "bcc": ["type": "array", "items": ["type": "string"], "description": "密送列表（可选）"],
                        "subject": ["type": "string", "description": "邮件主题（若使用模板可留空）"],
                        "body": ["type": "string", "description": "邮件正文（若使用模板可留空）"],
                        "template_name": ["type": "string", "description": "可选，套用已保存的模板名称"],
                        "template_variables": ["type": "object", "description": "可选，模板占位符键值映射，如 {\"项目名\": \"UniMail\"}"]
                    ],
                    "required": ["to"]
                ]
            ],
            [
                "name": "mark_messages",
                "description": "批量将指定邮件标记为已读/未读或星标/取消星标，并同步至 IMAP 服务器。",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "message_ids": ["type": "array", "items": ["type": "string"], "description": "要操作的邮件 id 列表"],
                        "is_read": ["type": "boolean", "description": "可选，true 标为已读，false 标为未读"],
                        "is_starred": ["type": "boolean", "description": "可选，true 添加星标，false 取消星标"]
                    ],
                    "required": ["message_ids"]
                ]
            ],
            [
                "name": "list_templates",
                "description": "列出 UniMail 中全部内置与自定义邮件发送模板。",
                "inputSchema": ["type": "object", "properties": [:]]
            ],
            [
                "name": "save_template",
                "description": "新增或更新自定义邮件发送模板，支持 {{日期}}、{{发件人}}、{{收件人}}、{{项目名}} 占位符。",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "id": ["type": "string", "description": "可选，传入已有模板 UUID 表示更新"],
                        "name": ["type": "string", "description": "模板名称"],
                        "category": ["type": "string", "description": "模板分类（默认：自定义）"],
                        "subject": ["type": "string", "description": "默认主题"],
                        "body": ["type": "string", "description": "正文内容"]
                    ],
                    "required": ["name", "subject", "body"]
                ]
            ],
            [
                "name": "delete_template",
                "description": "按 UUID 删除指定的邮件发送模板。",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "id": ["type": "string", "description": "模板 UUID"]
                    ],
                    "required": ["id"]
                ]
            ],
            [
                "name": "set_email_label",
                "description": "为指定邮件设置或清除彩色分类标签（red 重要 / orange 待办 / green 财务 / blue 工作 / purple 个人）。",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "message_id": ["type": "string", "description": "邮件 id"],
                        "label": ["type": "string", "description": "red / orange / green / blue / purple，留空或传 clear 表示清除"]
                    ],
                    "required": ["message_id"]
                ]
            ],
            [
                "name": "set_email_snooze",
                "description": "为指定邮件设置或清除稍后提醒（Snooze）时间。",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "message_id": ["type": "string", "description": "邮件 id"],
                        "snooze_until_iso": ["type": "string", "description": "ISO-8601 提醒时间（如 2026-12-02T09:00:00Z），留空表示清除提醒"]
                    ],
                    "required": ["message_id"]
                ]
            ],
            [
                "name": "set_email_note",
                "description": "为指定邮件写入或清除本地私人备注（仅本地可见，不发送给对方）。",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "message_id": ["type": "string", "description": "邮件 id"],
                        "note": ["type": "string", "description": "备注正文，留空表示清除"]
                    ],
                    "required": ["message_id"]
                ]
            ],
            [
                "name": "list_todo_emails",
                "description": "列出所有已设置稍后提醒、彩色分类标签或私人备注的待办邮件。",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "account_email": ["type": "string", "description": "可选，限定单个邮箱账号"],
                        "limit": ["type": "integer", "description": "返回数量上限，默认 30"]
                    ]
                ]
            ]
        ]
    }
}
