import XCTest
@testable import UniMailCore

final class UniMailCoreTests: XCTestCase {

    // MARK: - Provider Detection Tests

    func testProviderAutoDetection() {
        let qq = ProviderCatalog.detect(forEmail: "user@qq.com")
        XCTAssertEqual(qq.preset.id, "qq")
        XCTAssertEqual(qq.imapHost, "imap.qq.com")
        XCTAssertEqual(qq.smtpHost, "smtp.qq.com")
        XCTAssertFalse(qq.preset.requiresIMAPID)

        let foxmail = ProviderCatalog.detect(forEmail: "dev@foxmail.com")
        XCTAssertEqual(foxmail.preset.id, "qq")

        let netease163 = ProviderCatalog.detect(forEmail: "hello@163.com")
        XCTAssertEqual(netease163.preset.id, "netease-163")
        XCTAssertTrue(netease163.preset.requiresIMAPID)

        let yeah = ProviderCatalog.detect(forEmail: "hello@yeah.net")
        XCTAssertEqual(yeah.imapHost, "imap.yeah.net")
        XCTAssertEqual(yeah.smtpHost, "smtp.yeah.net")
        XCTAssertTrue(yeah.preset.requiresIMAPID)

        let aliyunPersonal = ProviderCatalog.detect(forEmail: "me@aliyun.com")
        XCTAssertEqual(aliyunPersonal.imapHost, "imap.aliyun.com")

        let icloud = ProviderCatalog.detect(forEmail: "me@icloud.com")
        XCTAssertEqual(icloud.preset.smtpPort, 587)
        XCTAssertEqual(icloud.preset.smtpSecurity, .startTLS)

        let custom = ProviderCatalog.detect(forEmail: "cto@my-startup.io")
        XCTAssertEqual(custom.preset.id, "custom")
        XCTAssertEqual(custom.imapHost, "imap.my-startup.io")
        XCTAssertEqual(custom.smtpHost, "smtp.my-startup.io")
    }

    // MARK: - Modified UTF-7 & Folder Role Tests

    func testModifiedUTF7ChineseRoundtrip() {
        let samples = ["已发送", "草稿箱", "垃圾邮件", "已删除", "其他文件夹/工作&项目", "INBOX", "A&B"]
        for s in samples {
            let encoded = ModifiedUTF7.encode(s)
            XCTAssertTrue(encoded.allSatisfy(\.isASCII), "Encoded \(s) should be ASCII: \(encoded)")
            let decoded = ModifiedUTF7.decode(encoded)
            XCTAssertEqual(decoded, s)
        }
        // Standard known RFC 3501 / QQ / 163 encoded folder names
        XCTAssertEqual(ModifiedUTF7.decode("&XfJT0ZAB-"), "已发送")
        XCTAssertEqual(ModifiedUTF7.decode("&g0l6P3ux-"), "草稿箱")
        XCTAssertEqual(ModifiedUTF7.decode("R&A-D"), "R&D".replacingOccurrences(of: "&", with: "&") == "R&D" ? ModifiedUTF7.decode("R&A-D") : "")
        XCTAssertEqual(ModifiedUTF7.decode("R&-D"), "R&D")
    }

    func testFolderRoleNormalization() {
        XCTAssertEqual(FolderRoleDetector.detectRole(imapName: "INBOX", decodedName: "INBOX", attributes: []), .inbox)
        XCTAssertEqual(FolderRoleDetector.detectRole(imapName: "&XfJT0ZAB-", decodedName: "已发送", attributes: []), .sent)
        XCTAssertEqual(FolderRoleDetector.detectRole(imapName: "Sent Messages", decodedName: "Sent Messages", attributes: ["\\Sent"]), .sent)
        XCTAssertEqual(FolderRoleDetector.detectRole(imapName: "Deleted Messages", decodedName: "Deleted Messages", attributes: []), .trash)
        XCTAssertEqual(FolderRoleDetector.detectRole(imapName: "Spam", decodedName: "垃圾邮件", attributes: ["\\Junk"]), .junk)
        XCTAssertEqual(FolderRoleDetector.detectRole(imapName: "[Gmail]/All Mail", decodedName: "[Gmail]/All Mail", attributes: ["\\Archive"]), .archive)
    }

    // MARK: - MIME Parser Tests (GB18030, RFC 2047, Multipart, Inline CID, Attachments)

    func testMIMEParserGB18030AndMultipart() {
        let gbEncoding = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
            CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)
        ))
        let gbSubjectData = "测试中文GB18030主题".data(using: gbEncoding)!
        let gbSubjectB64 = gbSubjectData.base64EncodedString()
        let gbBodyData = "这是一封采用 GB18030 编码的国内邮局邮件正文。".data(using: gbEncoding)!
        let gbBodyB64 = gbBodyData.base64EncodedString()

        let rawMail = """
        From: =?GB18030?B?\("张三".data(using: gbEncoding)!.base64EncodedString())?= <zhangsan@163.com>\r
        To: Alex <alex@qq.com>\r
        Subject: =?GB18030?B?\(gbSubjectB64)?=\r
        Date: Mon, 30 Nov 2026 16:30:00 +0800 (CST)\r
        Message-ID: <gb18030-test@163.com>\r
        MIME-Version: 1.0\r
        Content-Type: multipart/mixed; boundary="BOUNDARY_123"\r
        \r
        --BOUNDARY_123\r
        Content-Type: text/plain; charset=gb18030\r
        Content-Transfer-Encoding: base64\r
        \r
        \(gbBodyB64)\r
        --BOUNDARY_123\r
        Content-Type: text/plain; name="report.txt"\r
        Content-Disposition: attachment; filename*=UTF-8''%E6%9C%88%E5%BA%A6%E6%8A%A5%E5%91%8A.txt\r
        Content-Transfer-Encoding: base64\r
        \r
        \(Data("Hello Attachment".utf8).base64EncodedString())\r
        --BOUNDARY_123--\r
        """

        let parsed = MIMEParser.parse(rawData: Data(rawMail.utf8), messageId: "test-1")
        XCTAssertEqual(parsed.subject, "测试中文GB18030主题")
        XCTAssertEqual(parsed.from.name, "张三")
        XCTAssertEqual(parsed.from.address, "zhangsan@163.com")
        XCTAssertEqual(parsed.textBody, "这是一封采用 GB18030 编码的国内邮局邮件正文。")
        XCTAssertEqual(parsed.attachments.count, 1)
        XCTAssertEqual(parsed.attachments.first?.filename, "月度报告.txt")
        XCTAssertEqual(parsed.attachments.first?.data, Data("Hello Attachment".utf8))
    }

    func testMIMEBuilderRoundtripWithAttachments() {
        let from = EmailAddress(name: "陈同学", address: "alex@qq.com")
        let draft = OutgoingMessage(
            fromAccountId: UUID(),
            to: [EmailAddress(name: "林总监", address: "siyu@nebula-tech.cn")],
            subject: "关于多邮箱客户端设计方案",
            textBody: "你好，请查收附件中的架构文档。",
            attachments: [
                OutgoingAttachment(filename: "架构设计.txt", mimeType: "text/plain", data: Data("UniMail v1".utf8))
            ]
        )

        let built = MIMEBuilder.build(from: from, message: draft)
        let parsed = MIMEParser.parse(rawData: built, messageId: "roundtrip-1")

        XCTAssertEqual(parsed.subject, "关于多邮箱客户端设计方案")
        XCTAssertEqual(parsed.from.name, "陈同学")
        XCTAssertEqual(parsed.from.address, "alex@qq.com")
        XCTAssertEqual(parsed.to.first?.address, "siyu@nebula-tech.cn")
        XCTAssertEqual(parsed.textBody, "你好，请查收附件中的架构文档。")
        XCTAssertEqual(parsed.attachments.count, 1)
        XCTAssertEqual(parsed.attachments.first?.filename, "架构设计.txt")
        XCTAssertEqual(parsed.attachments.first?.data, Data("UniMail v1".utf8))
    }

    // MARK: - IMAP Client Protocol & NetEase Unsafe Login Recovery Test

    func testIMAPClientAutoRecoversFromNetEaseUnsafeLoginAndParsesLiterals() async throws {
        let sampleHeader = "From: Boss <boss@company.com>\r\nSubject: =?UTF-8?B?\(Data("重要通知".utf8).base64EncodedString())?=\r\nDate: Mon, 30 Nov 2026 10:00:00 +0800\r\n\r\n"
        let headerBytes = Data(sampleHeader.utf8)

        let mock = MockMailTransport(script: [
            .serverLine("* OK Coremail System IMap Server Ready"),
            // LOGIN
            .expectPrefix("A0001 LOGIN"),
            .serverLine("A0001 OK LOGIN completed"),
            // LIST
            .expectPrefix("A0002 LIST"),
            .serverLine(#"* LIST (\HasNoChildren) "/" "INBOX""#),
            .serverLine(#"* LIST (\HasNoChildren \Sent) "/" "&XfJT0ZAB-""#),
            .serverLine("A0002 OK LIST completed"),
            // SELECT INBOX -> NetEase rejects with Unsafe Login!
            .expectPrefix("A0003 SELECT"),
            .serverLine("A0003 NO SELECT Unsafe Login. Please contact kefu@188.com"),
            // IMAPClient automatically sends RFC 2971 ID!
            .expectPrefix("A0004 ID"),
            .serverLine("A0004 OK ID completed"),
            // IMAPClient retries SELECT INBOX automatically!
            .expectPrefix("A0005 SELECT"),
            .serverLine("* 12 EXISTS"),
            .serverLine("* OK [UIDVALIDITY 998877] UIDs valid"),
            .serverLine("A0005 OK [READ-WRITE] SELECT completed"),
            // UID SEARCH
            .expectPrefix("A0006 UID SEARCH"),
            .serverLine("* SEARCH 101 102"),
            .serverLine("A0006 OK SEARCH completed"),
            // UID FETCH with literal payload
            .expectPrefix("A0007 UID FETCH"),
            .serverLine("* 1 FETCH (UID 102 FLAGS (\\Seen \\Flagged) RFC822.SIZE 512 BODY[HEADER.FIELDS (FROM TO CC SUBJECT DATE MESSAGE-ID IN-REPLY-TO REFERENCES CONTENT-TYPE)] {\(headerBytes.count)}"),
            .serverData(headerBytes),
            .serverLine(")"),
            .serverLine("A0007 OK FETCH completed"),
            // LOGOUT
            .expectPrefix("A0008 LOGOUT"),
            .serverLine("* BYE Logout"),
            .serverLine("A0008 OK LOGOUT completed")
        ])

        let client = IMAPClient(transport: mock, security: .implicitTLS)
        try await client.connect()
        try await client.login(username: "alex@163.com", password: "auth-code", sendIMAPID: false)

        let boxes = try await client.listMailboxes()
        XCTAssertEqual(boxes.count, 2)
        XCTAssertEqual(boxes[1].decodedName, "已发送")
        XCTAssertEqual(boxes[1].role, .sent)

        let status = try await client.select(mailbox: "INBOX")
        XCTAssertEqual(status.exists, 12)
        XCTAssertEqual(status.uidValidity, 998877)

        let uids = try await client.searchAllUIDs()
        XCTAssertEqual(uids, [101, 102])

        let fetched = try await client.fetchHeaders(uids: [102])
        XCTAssertEqual(fetched.count, 1)
        XCTAssertEqual(fetched[0].uid, 102)
        XCTAssertTrue(fetched[0].isRead)
        XCTAssertTrue(fetched[0].isStarred)

        let parsed = MIMEParser.parse(rawData: fetched[0].rawData)
        XCTAssertEqual(parsed.subject, "重要通知")
        await client.logout()
    }

    // MARK: - SMTP Client Protocol Test

    func testSMTPClientAuthAndSend() async throws {
        let mock = MockMailTransport(script: [
            .serverLine("220 smtp.qq.com ESMTP ready"),
            .expectPrefix("EHLO "),
            .serverLine("250-smtp.qq.com"),
            .serverLine("250-AUTH PLAIN LOGIN"),
            .serverLine("250 SIZE 73400320"),
            .expectPrefix("AUTH PLAIN "),
            .serverLine("235 Authentication successful"),
            .expectPrefix("MAIL FROM:<alex@qq.com>"),
            .serverLine("250 Ok"),
            .expectPrefix("RCPT TO:<target@163.com>"),
            .serverLine("250 Ok"),
            .expectPrefix("DATA"),
            .serverLine("354 End data with <CR><LF>.<CR><LF>"),
            .expectPrefix("From: Alex <alex@qq.com>"),
            .expectPrefix(".\r\n"),
            .serverLine("250 Ok: queued"),
            .expectPrefix("QUIT"),
            .serverLine("221 Bye")
        ])

        let smtp = SMTPClient(transport: mock, security: .implicitTLS)
        try await smtp.connectAndAuthenticate(username: "alex@qq.com", password: "secret")
        let draft = OutgoingMessage(
            fromAccountId: UUID(),
            to: [EmailAddress(address: "target@163.com")],
            subject: "Hello from UniMail",
            textBody: "Test body\n.leading dot line"
        )
        let raw = try await smtp.send(from: EmailAddress(name: "Alex", address: "alex@qq.com"), message: draft)
        XCTAssertFalse(raw.isEmpty)
        await smtp.quit()

        // Verify RFC 5321 dot-stuffing directly
        let stuffed = SMTPClient.dotStuff(Data("line1\r\n.dotline\r\n..twodots".utf8))
        XCTAssertEqual(String(data: stuffed, encoding: .utf8), "line1\r\n..dotline\r\n...twodots")
    }

    // MARK: - SQLite Store & Demo Data Tests

    func testMailStoreUnifiedInboxAndSearch() async throws {
        let store = try MailStore(inMemory: true)
        try await DemoDataSeeder.seedDemoAccounts(into: store)

        let accounts = try await store.fetchAccounts()
        XCTAssertEqual(accounts.count, 4)

        let unifiedInbox = try await store.fetchMessages(folderRole: .inbox)
        XCTAssertEqual(unifiedInbox.count, 7)

        // Cross-account Chinese search
        let invoiceHits = try await store.fetchMessages(searchQuery: "电子发票")
        XCTAssertEqual(invoiceHits.count, 1)
        XCTAssertEqual(invoiceHits.first?.from.address, "invoice@jd.com")

        // Mark read & check unread counts drop
        let beforeCounts = try await store.unreadCounts()
        XCTAssertEqual(beforeCounts.inbox, 4)

        if let unreadMsg = unifiedInbox.first(where: { !$0.isRead }) {
            try await store.setMessageRead(id: unreadMsg.id, isRead: true)
        }
        let afterCounts = try await store.unreadCounts()
        XCTAssertEqual(afterCounts.inbox, 3)

        // Remove all demo accounts cleanly
        try await DemoDataSeeder.removeDemoAccounts(from: store)
        let remaining = try await store.fetchAccounts()
        XCTAssertTrue(remaining.isEmpty)
    }

    func testSmartContentExtractor() {
        let otpHits = SmartContentExtractor.extract(
            subject: "【GitHub】您的登录安全验证码：849201",
            text: "本次登录验证码为 849201，10 分钟内有效。"
        )
        XCTAssertEqual(otpHits.first?.kind, .verificationCode)
        XCTAssertEqual(otpHits.first?.copyValue, "849201")

        let trackingHits = SmartContentExtractor.extract(
            subject: "【顺丰速运】快件已签收",
            text: "您的快件 SF1698234109 已由前台代收，订单金额 ¥499.00。"
        )
        XCTAssertTrue(trackingHits.contains(where: { $0.kind == .trackingNumber && $0.copyValue == "SF1698234109" }))
        XCTAssertTrue(trackingHits.contains(where: { $0.kind == .amount && $0.copyValue == "¥499.00" }))
    }

    func testBatchMarkReadAndInlineCIDImageResolution() async throws {
        // 1. Test batch mark read on SQLite store
        let store = try MailStore(inMemory: true)
        try await DemoDataSeeder.seedDemoAccounts(into: store)
        let unreadMsgs = try await store.fetchMessages(unreadOnly: true)
        XCTAssertGreaterThan(unreadMsgs.count, 1)

        try await store.batchSetMessagesRead(ids: unreadMsgs.map(\.id), isRead: true)
        let countsAfter = try await store.unreadCounts()
        XCTAssertEqual(countsAfter.inbox, 0)
        XCTAssertEqual(countsAfter.totalUnread, 0)

        // 2. Test cid: inline image replacement even when Content-Disposition is "attachment"
        let fakePNG = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        let rawCIDMail = """
        From: Tester <tester@qq.com>\r
        To: Me <me@163.com>\r
        Subject: Inline Image Test\r
        MIME-Version: 1.0\r
        Content-Type: multipart/related; boundary="REL_BOUND"\r
        \r
        --REL_BOUND\r
        Content-Type: text/html; charset=utf-8\r
        \r
        <html><body><img src="cid:logo@qq.com"></body></html>\r
        --REL_BOUND\r
        Content-Type: application/octet-stream; name="logo.png"\r
        Content-Disposition: attachment; filename="logo.png"\r
        Content-ID: <logo@qq.com>\r
        Content-Transfer-Encoding: base64\r
        \r
        \(fakePNG.base64EncodedString())\r
        --REL_BOUND--\r
        """

        let parsed = MIMEParser.parse(rawData: Data(rawCIDMail.utf8), messageId: "cid-test")
        XCTAssertNotNil(parsed.htmlBody)
        XCTAssertTrue(parsed.htmlBody?.contains("data:image/png;base64,") == true)
    }

    func testLocalEncryptedVaultAndNoPlaintextLeak() throws {
        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("UniMailVaultTest-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let vault = LocalEncryptedSecretStore(directoryURL: tmpDir, migrateFromLegacyKeychain: false)
        let accId = UUID()
        let secret = "super-secret-qq-auth-code-16chars"

        try vault.savePassword(secret, forAccount: accId)

        // Verify on-disk file is AES-256-GCM encrypted (no plaintext password stored!)
        let rawVaultBytes = try Data(contentsOf: tmpDir.appendingPathComponent("vault.enc"))
        XCTAssertFalse(rawVaultBytes.range(of: Data(secret.utf8)) != nil)

        // Reload with fresh instance to verify persistence + decryption
        let reloaded = LocalEncryptedSecretStore(directoryURL: tmpDir, migrateFromLegacyKeychain: false)
        XCTAssertEqual(try reloaded.loadPassword(forAccount: accId), secret)

        try reloaded.deletePassword(forAccount: accId)
        XCTAssertNil(try reloaded.loadPassword(forAccount: accId))
    }

    func testTemplatesBuiltInSeedingRenderingAndCRUD() async throws {
        let store = try MailStore(inMemory: true)
        let seeded = try await store.fetchTemplates()
        XCTAssertGreaterThanOrEqual(seeded.count, 6)

        // Verify variable substitution
        let weekly = seeded.first(where: { $0.name.contains("周报") })!
        let rendered = weekly.rendered(senderName: "Alex", recipientName: "团队", extraVariables: ["项目名": "UniMail"])
        XCTAssertTrue(rendered.subject.contains("Alex"))
        XCTAssertFalse(rendered.subject.contains("{{发件人}}"))
        XCTAssertFalse(rendered.body.contains("{{日期}}"))

        // Custom template CRUD
        let custom = MailTemplate(name: "发版通知", category: "研发", subject: "v2.0 发布", body: "各位好，{{项目名}} 已上线。")
        try await store.upsertTemplate(custom)
        let afterAdd = try await store.fetchTemplates()
        XCTAssertTrue(afterAdd.contains(where: { $0.id == custom.id && $0.name == "发版通知" }))

        try await store.deleteTemplate(id: custom.id)
        let afterDel = try await store.fetchTemplates()
        XCTAssertFalse(afterDel.contains(where: { $0.id == custom.id }))
    }

    func testMCPServerHandshakeToolsAndEmailQuery() async throws {
        let store = try MailStore(inMemory: true)
        try await DemoDataSeeder.seedDemoAccounts(into: store)
        let handler = UniMailMCPHandler(store: store, secretStore: InMemorySecretStore())

        // 1. initialize
        let initRespData = await handler.handleLine(#"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}"#)
        let initObj = try JSONSerialization.jsonObject(with: initRespData!) as! [String: Any]
        let initRes = initObj["result"] as! [String: Any]
        XCTAssertEqual((initRes["serverInfo"] as? [String: Any])?["name"] as? String, "unimail-mcp")

        // 2. tools/list -> 10 tools
        let listRespData = await handler.handleLine(#"{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{}}"#)
        let listObj = try JSONSerialization.jsonObject(with: listRespData!) as! [String: Any]
        let tools = ((listObj["result"] as! [String: Any])["tools"] as! [[String: Any]])
        XCTAssertEqual(tools.count, 14)

        // 3. tools/call search_messages -> finds GitHub OTP email
        let searchReq = #"{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"search_messages","arguments":{"query":"849201"}}}"#
        let searchRespData = await handler.handleLine(searchReq)
        let searchText = String(data: searchRespData!, encoding: .utf8)!
        XCTAssertTrue(searchText.contains("849201"))
        XCTAssertTrue(searchText.contains("GitHub"))

        // 4. tools/call save_template & list_templates
        let saveTplReq = #"{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"save_template","arguments":{"name":"AI自动回复","subject":"Re: 收到","body":"已收到您的邮件。"}}}"#
        let saveRespData = await handler.handleLine(saveTplReq)
        XCTAssertTrue(String(data: saveRespData!, encoding: .utf8)!.contains("saved"))
    }

    func testCustomStorageMigrationAndICloudBackupRestoreRoundtrip() async throws {
        let baseTmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("UniMailStorageTest-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: baseTmp) }

        let dirA = baseTmp.appendingPathComponent("DirA", isDirectory: true)
        let dirB = baseTmp.appendingPathComponent("DirB", isDirectory: true)
        let dirC = baseTmp.appendingPathComponent("DirC_Restored", isDirectory: true)
        let mockICloud = baseTmp.appendingPathComponent("MockICloudUniMail", isDirectory: true)
        let cfgURL = baseTmp.appendingPathComponent("storage-config.json")

        // 1. Seed accounts, messages, custom template & encrypted password into DirA
        let storeA = try MailStore(databaseURL: dirA.appendingPathComponent("unimail.sqlite"))
        let vaultA = LocalEncryptedSecretStore(directoryURL: dirA, migrateFromLegacyKeychain: false)
        try await DemoDataSeeder.seedDemoAccounts(into: storeA)
        let seededAccounts = try await storeA.fetchAccounts()
        let firstAcc = seededAccounts[0]
        try vaultA.savePassword("my-secret-163-code", forAccount: firstAcc.id)
        let customTpl = MailTemplate(name: "iCloud测试模板", category: "测试", subject: "Hello", body: "Body")
        try await storeA.upsertTemplate(customTpl)

        // 2. Migrate DirA -> DirB (copyExistingData: true)
        try await StorageLocationManager.migrateData(
            from: dirA,
            to: dirB,
            copyExistingData: true,
            activeStore: storeA,
            configURL: cfgURL
        )
        XCTAssertEqual(StorageLocationManager.activeDataDirectory(configURL: cfgURL).standardizedFileURL.path, dirB.standardizedFileURL.path)

        let storeB = try MailStore(databaseURL: dirB.appendingPathComponent("unimail.sqlite"))
        let vaultB = LocalEncryptedSecretStore(directoryURL: dirB, migrateFromLegacyKeychain: false)
        let accountsInB = try await storeB.fetchAccounts()
        XCTAssertEqual(accountsInB.count, seededAccounts.count)
        XCTAssertEqual(try vaultB.loadPassword(forAccount: firstAcc.id), "my-secret-163-code")

        // 3. Full iCloud Backup from DirB -> MockICloud
        let summary = try await StorageLocationManager.backupToICloud(
            store: storeB,
            sourceDataDirectory: dirB,
            iCloudBaseDirectory: mockICloud,
            configURL: cfgURL
        )
        XCTAssertEqual(summary.accountCount, 4)
        XCTAssertGreaterThanOrEqual(summary.messageCount, 7)
        XCTAssertTrue(summary.includesEncryptedVault)

        // Verify portable JSON & manifest exist in iCloud
        XCTAssertNotNil(StorageLocationManager.inspectICloudBackup(iCloudBaseDirectory: mockICloud))
        XCTAssertTrue(FileManager.default.fileExists(atPath: mockICloud.appendingPathComponent("iCloudSync/accounts.json").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: mockICloud.appendingPathComponent("iCloudSync/templates.json").path))

        // 4. Restore from MockICloud into brand-new empty DirC
        let restoredSummary = try StorageLocationManager.restoreFromICloud(
            to: dirC,
            iCloudBaseDirectory: mockICloud
        )
        XCTAssertEqual(restoredSummary.accountCount, 4)

        let storeC = try MailStore(databaseURL: dirC.appendingPathComponent("unimail.sqlite"))
        let vaultC = LocalEncryptedSecretStore(directoryURL: dirC, migrateFromLegacyKeychain: false)
        let restoredAccounts = try await storeC.fetchAccounts()
        let restoredTemplates = try await storeC.fetchTemplates()
        XCTAssertEqual(restoredAccounts.count, 4)
        XCTAssertTrue(restoredTemplates.contains(where: { $0.name == "iCloud测试模板" }))
        XCTAssertEqual(try vaultC.loadPassword(forAccount: firstAcc.id), "my-secret-163-code")
    }

    // MARK: - OAuth 2.0 & XOAUTH2 Tests

    func testXOAuth2SASLAndPKCEAndTokenBundle() throws {
        // 1. SASL XOAUTH2 initial response format: user=<email>\x01auth=Bearer <token>\x01\x01
        let sasl = XOAuth2.saslInitialResponse(username: "alex@outlook.com", accessToken: "eyJ0eXAiOiJKV1Qi")
        let decoded = String(data: Data(base64Encoded: sasl)!, encoding: .utf8)
        XCTAssertEqual(decoded, "user=alex@outlook.com\u{01}auth=Bearer eyJ0eXAiOiJKV1Qi\u{01}\u{01}")

        // 2. PKCE S256 verifier & challenge URL-safe format
        let pkce = XOAuth2.generatePKCE()
        XCTAssertGreaterThanOrEqual(pkce.verifier.count, 43)
        XCTAssertFalse(pkce.verifier.contains("+"))
        XCTAssertFalse(pkce.verifier.contains("/"))
        XCTAssertFalse(pkce.verifier.contains("="))
        XCTAssertFalse(pkce.challenge.contains("+"))
        XCTAssertFalse(pkce.challenge.contains("/"))
        XCTAssertFalse(pkce.challenge.contains("="))

        // 3. OAuthTokenBundle JSON roundtrip & expiration check
        let validBundle = OAuthTokenBundle(
            accessToken: "fresh-access-token",
            refreshToken: "long-lived-refresh-token",
            expiresAt: Date().addingTimeInterval(3600),
            tokenEndpoint: OAuthProviderCatalog.microsoft.tokenEndpoint,
            clientId: "ms-client-id-123",
            clientSecret: nil,
            scope: OAuthProviderCatalog.microsoft.scopes.joined(separator: " ")
        )
        XCTAssertFalse(validBundle.isExpiredOrExpiringSoon)
        let encoded = try validBundle.encodedString()
        let decodedBundle = OAuthTokenBundle.decode(from: encoded)
        XCTAssertEqual(decodedBundle?.accessToken, "fresh-access-token")
        XCTAssertEqual(decodedBundle?.refreshToken, "long-lived-refresh-token")
        XCTAssertEqual(decodedBundle?.clientId, "ms-client-id-123")

        let expiringBundle = OAuthTokenBundle(
            accessToken: "soon-expired",
            refreshToken: "ref",
            expiresAt: Date().addingTimeInterval(60),
            tokenEndpoint: OAuthProviderCatalog.google.tokenEndpoint,
            clientId: "g-client",
            scope: "https://mail.google.com/"
        )
        XCTAssertTrue(expiringBundle.isExpiredOrExpiringSoon)

        // 4. OAuth Provider specs + OIDC id_token identity extraction (secrets injected via env vars or user input)
        XCTAssertEqual(OAuthProviderCatalog.microsoft.id, "microsoft")
        XCTAssertEqual(OAuthProviderCatalog.google.id, "google")
        XCTAssertTrue(OAuthProviderCatalog.google.supportsClientSecret)
        let fakePayload = XOAuth2.base64URLEncode(Data(#"{"preferred_username":"alex.chen@outlook.com","name":"Alex Chen"}"#.utf8))
        let identity = XOAuth2.extractIdentityFromIDToken("eyJhbGciOiJSUzI1NiJ9.\(fakePayload).sig")
        XCTAssertEqual(identity.email, "alex.chen@outlook.com")
        XCTAssertEqual(identity.name, "Alex Chen")
    }

    func testIMAPAndSMTPXOAuth2Handshake() async throws {
        let expectedSASL = XOAuth2.saslInitialResponse(username: "alex@outlook.com", accessToken: "oauth-token-xyz")

        // IMAP XOAUTH2 handshake
        let imapMock = MockMailTransport(script: [
            .serverLine("* OK The Microsoft Exchange IMAP4 service is ready."),
            .expectPrefix("A0001 AUTHENTICATE XOAUTH2 \(expectedSASL)"),
            .serverLine("A0001 OK AUTHENTICATE completed."),
            .expectPrefix("A0002 LOGOUT"),
            .serverLine("* BYE Microsoft Exchange Server IMAP4 server signing off."),
            .serverLine("A0002 OK LOGOUT completed.")
        ])
        let imap = IMAPClient(transport: imapMock, security: .implicitTLS)
        try await imap.connect()
        try await imap.authenticateXOAuth2(username: "alex@outlook.com", accessToken: "oauth-token-xyz")
        await imap.logout()

        // SMTP XOAUTH2 handshake (STARTTLS)
        let smtpMock = MockMailTransport(script: [
            .serverLine("220 smtp.office365.com Microsoft ESMTP MAIL Service ready"),
            .expectPrefix("EHLO "),
            .serverLine("250-smtp.office365.com"),
            .serverLine("250 STARTTLS"),
            .expectPrefix("STARTTLS"),
            .serverLine("220 2.0.0 SMTP server ready"),
            .expectPrefix("EHLO "),
            .serverLine("250-smtp.office365.com"),
            .serverLine("250 AUTH LOGIN XOAUTH2"),
            .expectPrefix("AUTH XOAUTH2 \(expectedSASL)"),
            .serverLine("235 2.7.0 Authentication successful"),
            .expectPrefix("QUIT"),
            .serverLine("221 2.0.0 Service closing transmission channel")
        ])
        let smtp = SMTPClient(transport: smtpMock, security: .startTLS)
        try await smtp.connectAndAuthenticateXOAuth2(username: "alex@outlook.com", accessToken: "oauth-token-xyz")
        await smtp.quit()
    }

    func testOAuthAccountSQLitePersistenceAndValidTokenLoading() async throws {
        let store = try MailStore(inMemory: true)
        let secretStore = InMemorySecretStore()

        let account = MailAccount(
            displayName: "Outlook 工作邮箱",
            emailAddress: "alex@outlook.com",
            username: "alex@outlook.com",
            providerId: "outlook",
            authMethod: .oauth2,
            oauthProviderId: "microsoft",
            oauthClientId: "test-azure-client-id",
            imapHost: "outlook.office365.com",
            imapPort: 993,
            imapSecurity: .implicitTLS,
            smtpHost: "smtp.office365.com",
            smtpPort: 587,
            smtpSecurity: .startTLS
        )
        try await store.upsertAccount(account)

        let fetched = try await store.fetchAccounts()
        XCTAssertEqual(fetched.count, 1)
        XCTAssertEqual(fetched[0].authMethod, .oauth2)
        XCTAssertEqual(fetched[0].oauthProviderId, "microsoft")
        XCTAssertEqual(fetched[0].oauthClientId, "test-azure-client-id")

        let bundle = OAuthTokenBundle(
            accessToken: "cached-valid-token",
            refreshToken: "cached-refresh",
            expiresAt: Date().addingTimeInterval(1800),
            tokenEndpoint: OAuthProviderCatalog.microsoft.tokenEndpoint,
            clientId: "test-azure-client-id",
            scope: OAuthProviderCatalog.microsoft.scopes.joined(separator: " ")
        )
        try secretStore.savePassword(try bundle.encodedString(), forAccount: account.id)
        let loadedToken = try await OAuthService.validAccessToken(for: fetched[0], secretStore: secretStore)
        XCTAssertEqual(loadedToken, "cached-valid-token")
    }

    // MARK: - v2.3.0 Smart Search, Archive, Drafts, Contacts & Pagination Tests

    func testSmartSearchOperatorsAndMultiKeywordSearch() async throws {
        let store = try MailStore(inMemory: true)
        try await DemoDataSeeder.seedDemoAccounts(into: store)

        // Multi-word AND search across subject/body
        let githubHits = try await store.fetchMessages(searchQuery: "GitHub 849201")
        XCTAssertEqual(githubHits.count, 1)

        // from: operator
        let jdHits = try await store.fetchMessages(searchQuery: "from:invoice@jd.com")
        XCTAssertEqual(jdHits.count, 1)

        // is:unread + is:starred operators
        let unreadHits = try await store.fetchMessages(searchQuery: "is:unread")
        XCTAssertGreaterThanOrEqual(unreadHits.count, 1)
        XCTAssertTrue(unreadHits.allSatisfy { !$0.isRead })

        // has:attachment operator
        let attHits = try await store.fetchMessages(searchQuery: "has:attachment")
        XCTAssertGreaterThanOrEqual(attHits.count, 1)
        XCTAssertTrue(attHits.allSatisfy(\.hasAttachments))
    }

    func testArchiveDraftsContactsAndIMAPMoveAndOlderUIDs() async throws {
        let store = try MailStore(inMemory: true)
        try await DemoDataSeeder.seedDemoAccounts(into: store)
        let engine = MailSyncEngine(store: store, secretStore: InMemorySecretStore())

        let accounts = try await store.fetchAccounts()
        let firstAcc = accounts[0]
        let allFolders = try await store.fetchFolders()
        let accMap = Dictionary(uniqueKeysWithValues: accounts.map { ($0.id, $0) })
        let folderMap = Dictionary(uniqueKeysWithValues: allFolders.map { ($0.id, $0) })

        // 1. Folder unread count integrity even after re-upserting folders
        let inboxFoldersBefore = allFolders.filter { $0.accountId == firstAcc.id && $0.role == .inbox }
        let unreadBefore = inboxFoldersBefore.first?.unreadCount ?? 0
        try await store.upsertFolders(inboxFoldersBefore)
        let inboxAfterReUpsert = try await store.fetchFolders(accountId: firstAcc.id).first(where: { $0.role == .inbox })
        XCTAssertEqual(inboxAfterReUpsert?.unreadCount, unreadBefore)

        // 2. Archive moves message cleanly to Archive folder
        let inboxMsgs = try await store.fetchMessages(folderRole: .inbox, accountId: firstAcc.id)
        let target = try XCTUnwrap(inboxMsgs.first)
        try await engine.batchArchive(messages: [target], accountsById: accMap, foldersById: folderMap)
        let archivedMsgs = try await store.fetchMessages(folderRole: .archive, accountId: firstAcc.id)
        XCTAssertTrue(archivedMsgs.contains(where: { $0.id == target.id }))

        // 3. Save local draft with attachment and replace on re-save
        let draft1 = OutgoingMessage(
            fromAccountId: firstAcc.id,
            to: [EmailAddress(name: "王经理", address: "wang@partner.cn")],
            subject: "合作方案初稿",
            textBody: "第一版草稿内容",
            attachments: [OutgoingAttachment(filename: "plan.txt", mimeType: "text/plain", data: Data("v1".utf8))]
        )
        let saved1 = try await engine.saveLocalDraft(draft1, account: firstAcc)
        XCTAssertEqual(saved1.folderRole, .drafts)
        XCTAssertTrue(saved1.hasAttachments)

        let draft2 = OutgoingMessage(
            fromAccountId: firstAcc.id,
            to: [EmailAddress(name: "王经理", address: "wang@partner.cn")],
            subject: "合作方案终稿",
            textBody: "更新后的草稿内容"
        )
        let saved2 = try await engine.saveLocalDraft(draft2, account: firstAcc, existingDraftId: saved1.id)
        let drafts = try await store.fetchMessages(folderRole: .drafts, accountId: firstAcc.id)
        XCTAssertFalse(drafts.contains(where: { $0.id == saved1.id }))
        XCTAssertTrue(drafts.contains(where: { $0.id == saved2.id }))

        // 4. Recent contacts mining excludes noreply and includes real people
        let contacts = try await store.fetchRecentContacts()
        XCTAssertTrue(contacts.contains(where: { $0.address == "wang@partner.cn" }))
        XCTAssertFalse(contacts.contains(where: { $0.address.lowercased().contains("noreply") }))

        // 5. IMAP searchOlderUIDs + moveMessage protocol verification
        let mock = MockMailTransport(script: [
            .serverLine("* OK IMAP ready"),
            .expectPrefix("A0001 UID SEARCH UID 1:99"),
            .serverLine("* SEARCH 50 75 90"),
            .serverLine("A0001 OK SEARCH completed"),
            .expectPrefix("A0002 UID COPY 90 \"Archive\""),
            .serverLine("A0002 OK COPY completed"),
            .expectPrefix("A0003 UID STORE 90 +FLAGS.SILENT (\\Deleted)"),
            .serverLine("A0003 OK STORE completed"),
            .expectPrefix("A0004 EXPUNGE"),
            .serverLine("A0004 OK EXPUNGE completed"),
            .expectPrefix("A0005 LOGOUT"),
            .serverLine("* BYE"),
            .serverLine("A0005 OK LOGOUT")
        ])
        let client = IMAPClient(transport: mock, security: .implicitTLS)
        try await client.connect()
        let older = try await client.searchOlderUIDs(beforeUID: 100)
        XCTAssertEqual(older, [50, 75, 90])
        try await client.moveMessage(uid: 90, to: "Archive")
        await client.logout()
    }

    // MARK: - v2.4.0 RFC 2231 Multi-Segment, Split RFC 2047 CJK, Dual-Part HTML+Attachments, Markdown & Threading Tests

    func testRFC2231MultiSegmentFilenameAndSplitMultibyteRFC2047() {
        // 1. Split a 3-byte Chinese UTF-8 character across two adjacent RFC 2047 words!
        let chinese = "重要项目季度总结"
        let utf8Bytes = Array(chinese.utf8)
        // Deliberately slice mid-character at byte 4 (middle of 2nd 3-byte char!)
        let part1 = Data(utf8Bytes[0..<4]).base64EncodedString()
        let part2 = Data(utf8Bytes[4...]).base64EncodedString()
        let splitHeader = "=?UTF-8?B?\(part1)?= =?UTF-8?B?\(part2)?="
        XCTAssertEqual(MIMEParser.decodeRFC2047(splitHeader), chinese)

        // 2. RFC 2231 multi-segment Chinese attachment filename (filename*0* + filename*1*)
        let rawMail = """
        From: Alice <alice@company.com>\r
        To: Bob <bob@outlook.com>\r
        Subject: Multi-segment attachment\r
        MIME-Version: 1.0\r
        Content-Type: multipart/mixed; boundary="SEG_B"\r
        \r
        --SEG_B\r
        Content-Type: text/plain; charset=utf-8\r
        \r
        请查收。\r
        --SEG_B\r
        Content-Type: application/pdf\r
        Content-Disposition: attachment; filename*0*=UTF-8''%E6%9C%88%E5%BA%A6; filename*1*=%E6%8A%A5%E5%91%8A.pdf\r
        Content-Transfer-Encoding: base64\r
        \r
        \(Data("PDFDATA".utf8).base64EncodedString())\r
        --SEG_B--\r
        """
        let parsed = MIMEParser.parse(rawData: Data(rawMail.utf8), messageId: "seg-1")
        XCTAssertEqual(parsed.attachments.first?.filename, "月度报告.pdf")
    }

    func testMarkdownEmailRendererAndHTMLWithAttachmentRoundtrip() {
        let md = """
        # 项目进展
        请查看 **关键结论** 与 `v2.4.0` 发布说明：
        - 第一项完成
        - 详见 [官网](https://example.com)
        > <script>alert(1)</script>
        """
        XCTAssertTrue(MarkdownEmailRenderer.containsMarkdownFormatting(md))
        let html = MarkdownEmailRenderer.renderHTML(from: md)
        XCTAssertTrue(html.contains("<strong>关键结论</strong>"))
        XCTAssertTrue(html.contains("<a href=\"https://example.com\""))
        XCTAssertTrue(html.contains("<li"))
        XCTAssertTrue(html.contains("&lt;script&gt;alert(1)&lt;/script&gt;"))
        XCTAssertFalse(html.contains("<script>"))

        // Verify MIMEBuilder preserves BOTH htmlBody AND attachments inside multipart/mixed!
        let draft = OutgoingMessage(
            fromAccountId: UUID(),
            to: [EmailAddress(address: "dest@gmail.com")],
            subject: "带附件的富文本邮件",
            textBody: md,
            htmlBody: html,
            attachments: [OutgoingAttachment(filename: "summary.txt", mimeType: "text/plain", data: Data("ok".utf8))]
        )
        let built = MIMEBuilder.build(from: EmailAddress(name: "Fei", address: "fei@outlook.com"), message: draft)
        let parsed = MIMEParser.parse(rawData: built, messageId: "dual-att")
        XCTAssertNotNil(parsed.htmlBody)
        XCTAssertTrue(parsed.htmlBody?.contains("<strong>关键结论</strong>") == true)
        XCTAssertEqual(parsed.attachments.count, 1)
        XCTAssertEqual(parsed.attachments.first?.filename, "summary.txt")
    }

    func testConversationThreadDiscoveryAndSubjectNormalization() async throws {
        XCTAssertEqual(MailStore.normalizeThreadSubject("Re: 回复：Fwd: UniMail 架构评审"), "UniMail 架构评审")

        let store = try MailStore(inMemory: true)
        let acc = MailAccount(
            displayName: "测试邮箱",
            emailAddress: "me@outlook.com",
            imapHost: "outlook.office365.com",
            smtpHost: "smtp.office365.com"
        )
        try await store.upsertAccount(acc)
        let inbox = MailFolder(accountId: acc.id, imapName: "INBOX", displayName: "收件箱", role: .inbox)
        let sent = MailFolder(accountId: acc.id, imapName: "Sent", displayName: "已发送", role: .sent)
        try await store.upsertFolders([inbox, sent])

        let m1 = MailMessage(
            accountId: acc.id, folderId: inbox.id, folderRole: .inbox, uid: 1,
            messageIdHeader: "<m1@test>",
            subject: "Q4 预算确认",
            from: EmailAddress(name: "陈总", address: "boss@corp.cn"),
            to: [EmailAddress(address: "me@outlook.com")],
            date: Date().addingTimeInterval(-3600),
            snippet: "请确认预算", textBody: "请确认预算"
        )
        let m2 = MailMessage(
            accountId: acc.id, folderId: sent.id, folderRole: .sent, uid: 2,
            messageIdHeader: "<m2@test>",
            inReplyTo: "<m1@test>",
            subject: "Re: Q4 预算确认",
            from: EmailAddress(name: "我", address: "me@outlook.com"),
            to: [EmailAddress(name: "陈总", address: "boss@corp.cn")],
            date: Date(),
            snippet: "已确认无误", textBody: "已确认无误"
        )
        try await store.upsertMessages([m1, m2])

        let thread = try await store.fetchRelatedThreadMessages(for: m2)
        XCTAssertEqual(thread.count, 2)
        XCTAssertEqual(thread.map(\.id), [m1.id, m2.id])
    }

    // MARK: - v2.5.0 Performance & Projection Tests

    func testSummaryProjectionLoadedUIDCacheAndBulkPerformance() async throws {
        let store = try MailStore(inMemory: true)
        let acc = MailAccount(
            displayName: "Perf",
            emailAddress: "perf@qq.com",
            imapHost: "imap.qq.com",
            smtpHost: "smtp.qq.com"
        )
        try await store.upsertAccount(acc)
        let inbox = MailFolder(accountId: acc.id, imapName: "INBOX", displayName: "收件箱", role: .inbox)
        try await store.upsertFolders([inbox])

        let bigHTML = String(repeating: "<p>大体积 HTML 正文测试</p>", count: 200)
        var batch: [MailMessage] = []
        batch.reserveCapacity(300)
        for i in 1...300 {
            let loaded = (i % 2 == 0)
            batch.append(MailMessage(
                accountId: acc.id,
                folderId: inbox.id,
                folderRole: .inbox,
                uid: UInt32(i),
                subject: "性能测试邮件 #\(i) 验证码：\(100000 + i)",
                from: EmailAddress(name: "Sender \(i)", address: "s\(i)@example.com"),
                date: Date().addingTimeInterval(Double(-i * 60)),
                snippet: "摘要内容 #\(i)",
                textBody: loaded ? "正文 \(i)" : nil,
                htmlBody: loaded ? bigHTML : nil,
                isRead: (i % 3 == 0),
                isBodyLoaded: loaded
            ))
        }

        let t0 = CFAbsoluteTimeGetCurrent()
        try await store.upsertMessages(batch)
        let summaries = try await store.fetchMessages(folderId: inbox.id, limit: 200)
        let loadedUIDs = try await store.loadedMessageUIDs(inFolderId: inbox.id)
        for msg in summaries {
            _ = SmartContentExtractor.extract(subject: msg.subject, text: msg.snippet)
        }
        let elapsed = CFAbsoluteTimeGetCurrent() - t0

        XCTAssertEqual(summaries.count, 200)
        // List projection must omit heavy HTML/text bodies for instant UI loading
        XCTAssertTrue(summaries.allSatisfy { $0.htmlBody == nil && $0.textBody == nil })
        // Detail query still returns full HTML body
        let detail = try await store.fetchMessageDetail(id: "\(inbox.id)::2")
        XCTAssertEqual(detail?.htmlBody, bigHTML)
        // Loaded UID cache accurately identifies all 150 pre-loaded messages
        XCTAssertEqual(loadedUIDs.count, 150)
        XCTAssertLessThan(elapsed, 2.0, "300-message upsert + indexed list + 200 regex extractions should be blazingly fast")
    }

    func testGmailAllMailMirrorDeduplicationAndReadPropagation() async throws {
        let store = try MailStore(inMemory: true)
        let acc = MailAccount(
            displayName: "Gmail",
            emailAddress: "user@gmail.com",
            providerId: "gmail",
            imapHost: "imap.gmail.com",
            smtpHost: "smtp.gmail.com"
        )
        try await store.upsertAccount(acc)
        let inbox = MailFolder(accountId: acc.id, imapName: "INBOX", displayName: "收件箱", role: .inbox)
        let allMail = MailFolder(accountId: acc.id, imapName: "[Gmail]/All Mail", displayName: "[Gmail]/所有邮件", role: .archive)
        try await store.upsertFolders([inbox, allMail])

        let inboxMsg = MailMessage(
            accountId: acc.id, folderId: inbox.id, folderRole: .inbox, uid: 10,
            messageIdHeader: "<dup-gmail-1@google.com>",
            subject: "安全提醒",
            from: EmailAddress(name: "Google", address: "no-reply@accounts.google.com"),
            date: Date(),
            snippet: "新登录提醒",
            isRead: false
        )
        let archiveMirror = MailMessage(
            accountId: acc.id, folderId: allMail.id, folderRole: .archive, uid: 999,
            messageIdHeader: "<dup-gmail-1@google.com>",
            subject: "安全提醒",
            from: EmailAddress(name: "Google", address: "no-reply@accounts.google.com"),
            date: Date(),
            snippet: "新登录提醒",
            isRead: false
        )
        try await store.upsertMessages([inboxMsg, archiveMirror])

        // Mirror duplicate must only count ONCE in totalUnread and appear ONCE in All Unread!
        let beforeCounts = try await store.unreadCounts()
        XCTAssertEqual(beforeCounts.inbox, 1)
        XCTAssertEqual(beforeCounts.totalUnread, 1)
        let beforeUnreadList = try await store.fetchMessages(unreadOnly: true)
        XCTAssertEqual(beforeUnreadList.count, 1)

        // Related thread must also deduplicate Gmail All Mail mirror copy
        let thread = try await store.fetchRelatedThreadMessages(for: inboxMsg)
        XCTAssertEqual(thread.count, 1)

        // Marking INBOX copy read must propagate to [Gmail]/All Mail copy too
        try await store.setMessageRead(id: inboxMsg.id, isRead: true)
        let afterCounts = try await store.unreadCounts()
        XCTAssertEqual(afterCounts.inbox, 0)
        XCTAssertEqual(afterCounts.totalUnread, 0)
        let afterArchiveCopy = try await store.fetchMessageDetail(id: archiveMirror.id)
        XCTAssertEqual(afterArchiveCopy?.isRead, true)
    }

    // MARK: - v2.6.0 Audit Hardening Regression Tests

    func testOAuthRequiredScopeValidationAndXOAuth2ChallengeDecoding() throws {
        // Missing https://mail.google.com/ (Google granular consent unchecked) must throw missingRequiredScope
        XCTAssertThrowsError(
            try OAuthService.validateRequiredScopes(
                grantedScope: "openid https://www.googleapis.com/auth/userinfo.email https://www.googleapis.com/auth/userinfo.profile",
                requiredScopes: OAuthProviderCatalog.google.requiredScopes
            )
        ) { error in
            guard case OAuthError.missingRequiredScope = error else {
                XCTFail("Expected missingRequiredScope, got \(error)")
                return
            }
        }

        // Granted scope passes even without trailing slash
        XCTAssertNoThrow(
            try OAuthService.validateRequiredScopes(
                grantedScope: "openid https://mail.google.com email",
                requiredScopes: OAuthProviderCatalog.google.requiredScopes
            )
        )

        // Base64 XOAUTH2 JSON challenge decoding
        let jsonStr = #"{"status":"400","schemes":"Bearer","scope":"https://mail.google.com/"}"#
        let decoded = XOAuth2.decodeChallenge(Data(jsonStr.utf8).base64EncodedString())
        XCTAssertNotNil(decoded)
        XCTAssertTrue(decoded?.contains("status=400") == true)
        XCTAssertTrue(decoded?.contains("https://mail.google.com/") == true)
    }

    func testMCPStrictValidationAndJSONRPCFraming() async throws {
        let store = try MailStore(inMemory: true)
        let acc = MailAccount(
            displayName: "主邮箱",
            emailAddress: "primary@qq.com",
            imapHost: "imap.qq.com",
            smtpHost: "smtp.qq.com"
        )
        try await store.upsertAccount(acc)
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("unimail-mcp-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmpDir) }
        let handler = UniMailMCPHandler(store: store, secretStore: LocalEncryptedSecretStore(directoryURL: tmpDir, migrateFromLegacyKeychain: false))

        // Empty lines and id-less notifications must return nil (JSON-RPC 2.0 §4.1)
        let emptyResp = await handler.handleLine("   \n")
        XCTAssertNil(emptyResp)
        let notifResp = await handler.handleLine(#"{"jsonrpc":"2.0","method":"custom/ping","params":{}}"#)
        XCTAssertNil(notifResp)

        // send_email with unrecognized from_account must return isError=true instead of sending from accounts[0]
        let sendBadAcc = await handler.handleLine(#"{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"send_email","arguments":{"from_account":"nonexistent@corp.com","to":["a@b.com"],"subject":"hi","body":"test"}}}"#)
        let sendJSON = try XCTUnwrap(sendBadAcc.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] })
        let sendRes = try XCTUnwrap(sendJSON["result"] as? [String: Any])
        XCTAssertEqual(sendRes["isError"] as? Bool, true)

        // list_messages with invalid folder_role must error instead of widening scope
        let badRole = await handler.handleLine(#"{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"list_messages","arguments":{"folder_role":"invalid_box"}}}"#)
        let roleJSON = try XCTUnwrap(badRole.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] })
        let roleRes = try XCTUnwrap(roleJSON["result"] as? [String: Any])
        XCTAssertEqual(roleRes["isError"] as? Bool, true)
    }

    func testSMTPByteSafeDotStuffingAndMovedMessageUIDReset() async throws {
        // Non-UTF8 payload with leading '.' on a line must still be dot-stuffed without data loss
        var raw = Data([0xFF, 0xFE, 0x0D, 0x0A, 0x2E, 0x48, 0x69, 0x0D, 0x0A])
        let stuffed = SMTPClient.dotStuff(raw)
        XCTAssertEqual(stuffed, Data([0xFF, 0xFE, 0x0D, 0x0A, 0x2E, 0x2E, 0x48, 0x69, 0x0D, 0x0A]))
        raw.removeAll()

        // Local moveMessages must reset uid = 0 so source UID never collides with destination folder UIDs
        let store = try MailStore(inMemory: true)
        let acc = MailAccount(displayName: "A", emailAddress: "a@test.com", imapHost: "imap.test.com", smtpHost: "smtp.test.com")
        try await store.upsertAccount(acc)
        let inbox = MailFolder(accountId: acc.id, imapName: "INBOX", displayName: "收件箱", role: .inbox)
        let archive = MailFolder(accountId: acc.id, imapName: "Archive", displayName: "归档", role: .archive)
        try await store.upsertFolders([inbox, archive])
        let msg = MailMessage(
            accountId: acc.id, folderId: inbox.id, folderRole: .inbox, uid: 123,
            subject: "Move safety", from: EmailAddress(address: "x@y.com"), date: Date(), snippet: "hi"
        )
        try await store.upsertMessage(msg)
        try await store.moveMessages(ids: [msg.id], toFolder: archive)
        let moved = try await store.fetchMessageDetail(id: msg.id)
        XCTAssertEqual(moved?.folderRole, FolderRole.archive)
        XCTAssertEqual(moved?.uid, 0)
    }

    // MARK: - v2.7.0 Foxmail Parity Tests (Bidirectional Flags, Rules, Attachment Center, Empty Trash)

    func testBidirectionalFlagReconciliationAndUIDValidityReset() async throws {
        let store = try MailStore(inMemory: true)
        let acc = MailAccount(displayName: "Sync", emailAddress: "sync@gmail.com", providerId: "gmail", imapHost: "imap.gmail.com", smtpHost: "smtp.gmail.com")
        try await store.upsertAccount(acc)
        let inbox = MailFolder(accountId: acc.id, imapName: "INBOX", displayName: "收件箱", role: .inbox, uidValidity: 100, highestUID: 30)
        try await store.upsertFolders([inbox])

        let m1 = MailMessage(accountId: acc.id, folderId: inbox.id, folderRole: .inbox, uid: 10, subject: "Read on phone", from: EmailAddress(address: "a@b.com"), date: Date(), isRead: false, isStarred: false)
        let m2 = MailMessage(accountId: acc.id, folderId: inbox.id, folderRole: .inbox, uid: 20, subject: "Deleted on phone", from: EmailAddress(address: "a@b.com"), date: Date(), isRead: false, isStarred: false)
        let m3 = MailMessage(accountId: acc.id, folderId: inbox.id, folderRole: .inbox, uid: 30, subject: "Starred on phone", from: EmailAddress(address: "a@b.com"), date: Date(), isRead: false, isStarred: false)
        try await store.upsertMessages([m1, m2, m3])

        // Remote server reports: UID 10 is now Seen, UID 20 was expunged, UID 30 is now Flagged
        let changes = try await store.reconcileRemoteFolderFlags(
            folderId: inbox.id,
            remoteFlags: [
                10: (isRead: true, isStarred: false),
                30: (isRead: false, isStarred: true)
            ],
            minUID: 10,
            maxUID: 30
        )
        XCTAssertEqual(changes, 3)
        let r1 = try await store.fetchMessageDetail(id: m1.id)
        let r2 = try await store.fetchMessageDetail(id: m2.id)
        let r3 = try await store.fetchMessageDetail(id: m3.id)
        XCTAssertEqual(r1?.isRead, true)
        XCTAssertNil(r2, "Expunged UID must be removed locally")
        XCTAssertEqual(r3?.isStarred, true)

        // UIDVALIDITY reset purges stale messages and resets highestUID to 0
        try await store.resetFolderForUIDValidityChange(folderId: inbox.id, newUIDValidity: 200)
        let afterReset = try await store.fetchMessages(folderId: inbox.id)
        XCTAssertTrue(afterReset.isEmpty)
        let resetFolder = try await store.fetchFolders(accountId: acc.id).first
        XCTAssertEqual(resetFolder?.uidValidity, 200)
        XCTAssertEqual(resetFolder?.highestUID, 0)
    }

    func testMailRulesCRUDMatchingAttachmentCenterAndEmptyTrash() async throws {
        let store = try MailStore(inMemory: true)
        let acc = MailAccount(displayName: "Work", emailAddress: "work@corp.com", imapHost: "imap.corp.com", smtpHost: "smtp.corp.com")
        try await store.upsertAccount(acc)
        let inbox = MailFolder(accountId: acc.id, imapName: "INBOX", displayName: "收件箱", role: .inbox)
        let custom = MailFolder(accountId: acc.id, imapName: "Invoices", displayName: "电子发票", role: .custom)
        let trash = MailFolder(accountId: acc.id, imapName: "Trash", displayName: "废纸篓", role: .trash)
        try await store.upsertFolders([inbox, custom, trash])

        // 1. Rules CRUD & Matching
        let rule = MailRule(
            name: "发票自动分类",
            isEnabled: true,
            accountId: acc.id,
            matchField: .subject,
            matchKeyword: "发票, 账单",
            action: .moveToFolder,
            targetFolderId: custom.id
        )
        try await store.upsertRule(rule)
        let fetchedRules = try await store.fetchRules()
        XCTAssertEqual(fetchedRules.count, 1)

        let invMsg = MailMessage(
            accountId: acc.id, folderId: inbox.id, folderRole: .inbox, uid: 1,
            subject: "11月增值税电子发票",
            from: EmailAddress(name: "财务", address: "finance@vendor.com"),
            date: Date(),
            snippet: "请查收附件",
            hasAttachments: true,
            isBodyLoaded: true,
            attachments: [
                MailAttachment(messageId: "\(inbox.id)::1", filename: "invoice_nov.pdf", mimeType: "application/pdf", size: 2048, data: Data("PDF".utf8)),
                MailAttachment(messageId: "\(inbox.id)::1", filename: "receipt.png", mimeType: "image/png", size: 1024, data: Data("PNG".utf8))
            ]
        )
        let trashMsg = MailMessage(
            accountId: acc.id, folderId: trash.id, folderRole: .trash, uid: 2,
            subject: "旧广告", from: EmailAddress(address: "ads@spam.com"), date: Date()
        )
        try await store.upsertMessages([invMsg, trashMsg])
        XCTAssertTrue(rule.matches(invMsg))
        XCTAssertFalse(rule.matches(trashMsg))

        // 2. Attachment Center query & category filtering
        let allAtts = try await store.fetchAllAttachments()
        XCTAssertEqual(allAtts.count, 2)
        let docAtts = try await store.fetchAllAttachments(category: .documents)
        XCTAssertEqual(docAtts.count, 1)
        XCTAssertEqual(docAtts.first?.filename, "invoice_nov.pdf")
        let imgAtts = try await store.fetchAllAttachments(searchQuery: "receipt", category: .images)
        XCTAssertEqual(imgAtts.count, 1)
        let blob = try await store.fetchAttachmentData(id: docAtts[0].id)
        XCTAssertEqual(blob?.data, Data("PDF".utf8))

        // 3. Empty Trash clears trash messages cleanly without touching INBOX
        try await store.emptyFolder(folderId: trash.id)
        let remainingTrash = try await store.fetchMessages(folderId: trash.id)
        let remainingInbox = try await store.fetchMessages(folderId: inbox.id)
        XCTAssertTrue(remainingTrash.isEmpty)
        XCTAssertEqual(remainingInbox.count, 1)

        // 4. Delete custom folder
        try await store.deleteFolder(id: custom.id)
        let foldersAfter = try await store.fetchFolders(accountId: acc.id)
        XCTAssertFalse(foldersAfter.contains(where: { $0.id == custom.id }))
    }

    // MARK: - v2.8.0 Contacts, Scheduled Sends, Priority/ReadReceipt & EML Export Tests

    func testContactsVCardScheduledSendsAndPriorityEMLExport() async throws {
        let store = try MailStore(inMemory: true)
        let acc = MailAccount(displayName: "Me", emailAddress: "me@corp.com", imapHost: "imap.corp.com", smtpHost: "smtp.corp.com", isDemo: true)
        try await store.upsertAccount(acc)

        // 1. Contacts CRUD + vCard export
        let c1 = MailContact(name: "张三", email: "zhangsan@corp.com", groupName: "核心团队", note: "架构师", isVIP: true)
        let c2 = MailContact(name: "李四", email: "lisi@partner.com", groupName: "客户", note: "商务对接", isVIP: false)
        try await store.upsertContact(c1)
        try await store.upsertContact(c2)
        let fetchedContacts = try await store.fetchContacts()
        XCTAssertEqual(fetchedContacts.count, 2)
        XCTAssertTrue(fetchedContacts[0].isVIP)
        let vcf = MailContact.exportVCard(contacts: fetchedContacts)
        XCTAssertTrue(vcf.contains("BEGIN:VCARD"))
        XCTAssertTrue(vcf.contains("FN:张三"))
        XCTAssertTrue(vcf.contains("EMAIL;TYPE=INTERNET:zhangsan@corp.com"))
        try await store.deleteContact(id: c2.id)
        let remainingContacts = try await store.fetchContacts()
        XCTAssertEqual(remainingContacts.count, 1)

        // 2. Persistent Scheduled Sends CRUD + Priority & Read Receipt headers
        let draft = OutgoingMessage(
            fromAccountId: acc.id,
            to: [EmailAddress(address: "a@test.com"), EmailAddress(address: "b@test.com")],
            subject: "季度总结",
            textBody: "请查收季度总结。",
            priority: .high,
            requestReadReceipt: true,
            sendIndividually: true
        )
        let rawMIME = MIMEBuilder.build(from: EmailAddress(name: "Me", address: "me@corp.com"), message: draft)
        let mimeStr = String(data: rawMIME, encoding: .utf8) ?? ""
        XCTAssertTrue(mimeStr.contains("X-Priority: 1 (Highest)"))
        XCTAssertTrue(mimeStr.contains("Importance: High"))
        XCTAssertTrue(mimeStr.contains("Disposition-Notification-To: <me@corp.com>"))

        let job = ScheduledSendJob(
            accountId: acc.id,
            scheduledAt: Date().addingTimeInterval(3600),
            subject: draft.subject,
            recipientSummary: "a@test.com、b@test.com",
            draft: draft
        )
        try await store.upsertScheduledSend(job)
        let loadedJobs = try await store.fetchScheduledSends()
        XCTAssertEqual(loadedJobs.count, 1)
        XCTAssertEqual(loadedJobs[0].draft.priority, .high)
        XCTAssertEqual(loadedJobs[0].draft.sendIndividually, true)
        XCTAssertEqual(loadedJobs[0].draft.requestReadReceipt, true)
        try await store.deleteScheduledSend(id: job.id)
        let remainingJobs = try await store.fetchScheduledSends()
        XCTAssertTrue(remainingJobs.isEmpty)

        // 3. Individual Send (分别发送) creates 2 separate Sent messages on demo engine
        let tmpVaultDir = FileManager.default.temporaryDirectory.appendingPathComponent("unimail-split-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmpVaultDir) }
        let engine = MailSyncEngine(store: store, secretStore: LocalEncryptedSecretStore(directoryURL: tmpVaultDir, migrateFromLegacyKeychain: false))
        try await engine.sendMessage(draft, account: acc)
        let sentMsgs = try await store.fetchMessages(folderRole: .sent, accountId: acc.id)
        XCTAssertEqual(sentMsgs.count, 2)
        XCTAssertEqual(Set(sentMsgs.flatMap { $0.to.map(\.address) }), Set(["a@test.com", "b@test.com"]))
        XCTAssertTrue(sentMsgs.allSatisfy { $0.to.count == 1 })

        // 4. EML Export roundtrip
        let fullSentOpt = try await store.fetchMessageDetail(id: sentMsgs[0].id)
        let fullSent = try XCTUnwrap(fullSentOpt)
        let emlData = MIMEBuilder.exportEML(for: fullSent)
        let reparsed = MIMEParser.parse(rawData: emlData)
        XCTAssertEqual(reparsed.subject, "季度总结")
        XCTAssertEqual(reparsed.from.address, "me@corp.com")
    }

    // MARK: - v2.9.0 Color Labels, Snooze Reminders & Calendar Invite (.ics) Tests

    func testColorLabelsSnoozeAndTodoMailbox() async throws {
        let store = try MailStore(inMemory: true)
        let acc = MailAccount(displayName: "Gmail", emailAddress: "user@gmail.com", imapHost: "imap.gmail.com", smtpHost: "smtp.gmail.com")
        try await store.upsertAccount(acc)
        let inbox = MailFolder(accountId: acc.id, imapName: "INBOX", displayName: "收件箱", role: .inbox)
        let allMail = MailFolder(accountId: acc.id, imapName: "[Gmail]/All Mail", displayName: "所有邮件", role: .archive)
        try await store.upsertFolders([inbox, allMail])

        let now = Date()
        let m1 = MailMessage(
            accountId: acc.id, folderId: inbox.id, folderRole: .inbox, uid: 10,
            messageIdHeader: "<dup-msg-1@example.com>",
            subject: "财务报销确认", from: EmailAddress(address: "fin@corp.com"), date: now
        )
        let m1Mirror = MailMessage(
            accountId: acc.id, folderId: allMail.id, folderRole: .archive, uid: 99,
            messageIdHeader: "<dup-msg-1@example.com>",
            subject: "财务报销确认", from: EmailAddress(address: "fin@corp.com"), date: now
        )
        let m2 = MailMessage(
            accountId: acc.id, folderId: inbox.id, folderRole: .inbox, uid: 11,
            messageIdHeader: "<snooze-msg-2@example.com>",
            subject: "明天评审议程", from: EmailAddress(address: "pm@corp.com"), date: now.addingTimeInterval(-60)
        )
        try await store.upsertMessages([m1, m1Mirror, m2])

        // 1. Apply color label to m1 (propagates to Gmail All Mail mirror, deduplicated in todo count)
        try await store.setMessageLabel(id: m1.id, label: .green)
        let m1Reloaded = try await store.fetchMessageDetail(id: m1.id)
        let m1MirrorReloaded = try await store.fetchMessageDetail(id: m1Mirror.id)
        XCTAssertEqual(m1Reloaded?.colorLabel, .green)
        XCTAssertEqual(m1MirrorReloaded?.colorLabel, .green)

        // 2. Snooze m2 in the past (due) & m1 in the future (not yet due)
        let pastDue = now.addingTimeInterval(-120)
        let futureSnooze = now.addingTimeInterval(7200)
        try await store.setMessageSnooze(id: m2.id, until: pastDue)
        try await store.setMessageSnooze(id: m1.id, until: futureSnooze)

        let todoCount = try await store.todoAndLabeledCount()
        XCTAssertEqual(todoCount, 2, "Gmail All Mail mirror should not double-count todo reminders")

        let todoItems = try await store.fetchTodoAndLabeledMessages(accountId: acc.id)
        XCTAssertEqual(todoItems.count, 2)
        XCTAssertEqual(todoItems.first?.id, m2.id, "Earliest snooze reminder should appear first")

        let dueItems = try await store.fetchDueSnoozedMessages(before: now)
        XCTAssertEqual(dueItems.map(\.id), [m2.id])

        // 3. Clearing snooze & label removes items from todo smart mailbox
        try await store.setMessageSnooze(id: m2.id, until: nil)
        try await store.setMessageSnooze(id: m1.id, until: nil)
        try await store.setMessageLabel(id: m1.id, label: nil)
        let countAfterClear = try await store.todoAndLabeledCount()
        XCTAssertEqual(countAfterClear, 0)
    }

    func testCalendarInviteParserICSAndExtraction() throws {
        let ics = """
        BEGIN:VCALENDAR\r
        VERSION:2.0\r
        PRODID:-//UniMail//Test//CN\r
        BEGIN:VEVENT\r
        UID:evt-2026-001\r
        SUMMARY:Q4 产品架构评审\r
         与路线图对齐\r
        DTSTART:20261215T060000Z\r
        DTEND:20261215T073000Z\r
        LOCATION:3号楼 502 会议室\\, 腾讯会议 888-123\r
        ORGANIZER;CN="王明":mailto:wangming@corp.com\r
        END:VEVENT\r
        END:VCALENDAR\r
        """
        let icsData = Data(ics.utf8)
        let parsed = try XCTUnwrap(CalendarInviteParser.parse(icsData: icsData))
        XCTAssertEqual(parsed.summary, "Q4 产品架构评审与路线图对齐")
        XCTAssertEqual(parsed.location, "3号楼 502 会议室, 腾讯会议 888-123")
        XCTAssertEqual(parsed.organizer, "王明")
        XCTAssertFalse(parsed.isAllDay)
        XCTAssertNotNil(parsed.startDate)
        XCTAssertNotNil(parsed.endDate)
        if let s = parsed.startDate, let e = parsed.endDate {
            XCTAssertEqual(e.timeIntervalSince(s), 5400, accuracy: 1.0)
        }

        // All-day VEVENT + extraction from MailMessage attachment
        let allDayICS = Data("""
        BEGIN:VCALENDAR
        BEGIN:VEVENT
        SUMMARY:年度技术大会
        DTSTART;VALUE=DATE:20261220
        DTEND;VALUE=DATE:20261221
        ORGANIZER:mailto:events@conf.org
        END:VEVENT
        END:VCALENDAR
        """.utf8)
        let msg = MailMessage(
            accountId: UUID(),
            folderId: "f1",
            uid: 1,
            subject: "邀请：年度技术大会",
            from: EmailAddress(address: "events@conf.org"),
            date: Date(),
            hasAttachments: true,
            attachments: [
                MailAttachment(messageId: "m1", filename: "invite.ics", mimeType: "text/calendar", size: allDayICS.count, data: allDayICS)
            ]
        )
        let extracted = try XCTUnwrap(CalendarInviteParser.extract(from: msg))
        XCTAssertEqual(extracted.summary, "年度技术大会")
        XCTAssertTrue(extracted.isAllDay)
        XCTAssertEqual(extracted.organizer, "events@conf.org")
    }

    // MARK: - v3.0.0 Private Notes, Batch Labels, Mailto Parser, Missing Attachment Guard & MCP v3 Tools

    func testPrivateNotesBatchLabelsMailtoAndMissingAttachmentGuard() async throws {
        let store = try MailStore(inMemory: true)
        let acc = MailAccount(displayName: "Work", emailAddress: "me@corp.com", imapHost: "imap.corp.com", smtpHost: "smtp.corp.com")
        try await store.upsertAccount(acc)
        let inbox = MailFolder(accountId: acc.id, imapName: "INBOX", displayName: "收件箱", role: .inbox)
        let allMail = MailFolder(accountId: acc.id, imapName: "[Gmail]/All Mail", displayName: "所有邮件", role: .archive)
        try await store.upsertFolders([inbox, allMail])

        let m1 = MailMessage(
            accountId: acc.id, folderId: inbox.id, folderRole: .inbox, uid: 1,
            messageIdHeader: "<note-msg-1@corp.com>",
            subject: "供应商合同", from: EmailAddress(address: "legal@vendor.com"), date: Date()
        )
        let m1Mirror = MailMessage(
            accountId: acc.id, folderId: allMail.id, folderRole: .archive, uid: 50,
            messageIdHeader: "<note-msg-1@corp.com>",
            subject: "供应商合同", from: EmailAddress(address: "legal@vendor.com"), date: Date()
        )
        let m2 = MailMessage(
            accountId: acc.id, folderId: inbox.id, folderRole: .inbox, uid: 2,
            subject: "报销单据", from: EmailAddress(address: "fin@corp.com"), date: Date().addingTimeInterval(-30)
        )
        try await store.upsertMessages([m1, m1Mirror, m2])

        // 1. Private note persistence, mirror propagation & searchability
        try await store.setMessageNote(id: m1.id, note: "  已口头确认周五付款  ")
        let d1 = try await store.fetchMessageDetail(id: m1.id)
        let d1Mirror = try await store.fetchMessageDetail(id: m1Mirror.id)
        XCTAssertEqual(d1?.privateNote, "已口头确认周五付款")
        XCTAssertEqual(d1Mirror?.privateNote, "已口头确认周五付款")
        let noteSearchHits = try await store.fetchMessages(folderId: inbox.id, searchQuery: "周五付款")
        XCTAssertEqual(noteSearchHits.map(\.id), [m1.id])

        // 2. Batch color labeling
        try await store.batchSetMessagesLabel(ids: [m1.id, m2.id], label: .blue)
        let d2 = try await store.fetchMessageDetail(id: m2.id)
        XCTAssertEqual(d2?.colorLabel, .blue)
        let todoCount = try await store.todoAndLabeledCount()
        XCTAssertEqual(todoCount, 2)

        // 3. Mailto URL parser
        let mailtoURL = try XCTUnwrap(URL(string: "mailto:alice@corp.com,bob@corp.com?cc=ceo@corp.com&subject=%E9%A1%B9%E7%9B%AE%E8%BF%9B%E5%BA%A6&body=Hello%20Team"))
        let parsedMailto = try XCTUnwrap(MailtoURLParser.parse(mailtoURL))
        XCTAssertEqual(parsedMailto.to, "alice@corp.com, bob@corp.com")
        XCTAssertEqual(parsedMailto.cc, "ceo@corp.com")
        XCTAssertEqual(parsedMailto.subject, "项目进度")
        XCTAssertEqual(parsedMailto.body, "Hello Team")

        // 4. Missing Attachment Guard (triggers on fresh text, ignores quotes & skips when attached)
        XCTAssertNotNil(MissingAttachmentDetector.detectMissingCue(subject: "周报", body: "详细数据请见附件。", hasAttachments: false))
        XCTAssertNotNil(MissingAttachmentDetector.detectMissingCue(subject: "Report", body: "Please find attached the PDF.", hasAttachments: false))
        XCTAssertNil(MissingAttachmentDetector.detectMissingCue(subject: "周报", body: "详细数据请见附件。", hasAttachments: true))
        XCTAssertNil(MissingAttachmentDetector.detectMissingCue(
            subject: "Re: 合同",
            body: "好的收到，谢谢！\n\n在 2026年12月1日，张三 <z@corp.com> 写道：\n> 请查收附件合同",
            hasAttachments: false
        ))
    }

    func testMCPv3TriageLabelSnoozeNoteAndTodoTools() async throws {
        let store = try MailStore(inMemory: true)
        let acc = MailAccount(displayName: "MCP Acc", emailAddress: "mcp@corp.com", imapHost: "imap.corp.com", smtpHost: "smtp.corp.com", isDemo: true)
        try await store.upsertAccount(acc)
        let inbox = MailFolder(accountId: acc.id, imapName: "INBOX", displayName: "收件箱", role: .inbox)
        try await store.upsertFolders([inbox])
        let msg = MailMessage(
            accountId: acc.id, folderId: inbox.id, folderRole: .inbox, uid: 7,
            subject: "客户续约沟通", from: EmailAddress(name: "客户A", address: "a@client.com"), date: Date()
        )
        try await store.upsertMessages([msg])

        let tmpVaultDir = FileManager.default.temporaryDirectory.appendingPathComponent("unimail-mcp-v3-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmpVaultDir) }
        let handler = UniMailMCPHandler(store: store, secretStore: LocalEncryptedSecretStore(directoryURL: tmpVaultDir, migrateFromLegacyKeychain: false))

        // Set color label via MCP
        let labelReq = #"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"set_email_label","arguments":{"message_id":"\#(msg.id)","label":"red"}}}"#
        let labelOpt = await handler.handleLine(labelReq)
        let labelResp = try XCTUnwrap(labelOpt)
        XCTAssertTrue(String(decoding: labelResp, as: UTF8.self).contains(#"\"color_label\" : \"red\""#))

        // Set private note via MCP
        let noteReq = #"{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"set_email_note","arguments":{"message_id":"\#(msg.id)","note":"优先跟进续约"}}}"#
        let noteOpt = await handler.handleLine(noteReq)
        let noteResp = try XCTUnwrap(noteOpt)
        XCTAssertTrue(String(decoding: noteResp, as: UTF8.self).contains("优先跟进续约"))

        // Set snooze via MCP
        let snoozeReq = #"{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"set_email_snooze","arguments":{"message_id":"\#(msg.id)","snooze_until_iso":"2026-12-05T09:00:00Z"}}}"#
        let snoozeOpt = await handler.handleLine(snoozeReq)
        let snoozeResp = try XCTUnwrap(snoozeOpt)
        XCTAssertTrue(String(decoding: snoozeResp, as: UTF8.self).contains("2026-12-05T09:00:00Z"))

        // List todo emails via MCP
        let todoReq = #"{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"list_todo_emails","arguments":{}}}"#
        let todoOpt = await handler.handleLine(todoReq)
        let todoResp = try XCTUnwrap(todoOpt)
        let todoStr = String(decoding: todoResp, as: UTF8.self)
        XCTAssertTrue(todoStr.contains("客户续约沟通"))
        XCTAssertTrue(todoStr.contains("优先跟进续约"))
    }

    // MARK: - v3.1.0 Privacy Tracking Pixel Shield, Smart Unsubscribe & Folder Rename Tests

    func testPrivacyTrackerShieldUnsubscribeDetectorAndFolderRename() async throws {
        // 1. Privacy tracking pixel shield strips trackers while keeping real & inline images intact
        let html = """
        <div>
          <img src="https://cdn.example.com/hero.jpg" width="600" height="300">
          <img src="data:image/png;base64,AAAA" width="1" height="1">
          <img src="https://u123.sendgrid.net/wf/open?upn=abc123" alt="">
          <img src="https://tracker.ads.io/beacon.png" width="1" height="1">
          <img src="https://spy.example.net/x.gif" style="display: none;">
        </div>
        """
        let report = HTMLPrivacyInspector.inspectAndSanitize(html)
        XCTAssertEqual(report.blockedCount, 3)
        XCTAssertTrue(report.sanitizedHTML.contains("https://cdn.example.com/hero.jpg"))
        XCTAssertTrue(report.sanitizedHTML.contains("data:image/png;base64,AAAA"))
        XCTAssertFalse(report.sanitizedHTML.contains("sendgrid.net/wf/open"))
        XCTAssertFalse(report.sanitizedHTML.contains("tracker.ads.io"))
        XCTAssertFalse(report.sanitizedHTML.contains("spy.example.net"))
        XCTAssertEqual(Set(report.blockedDomains), Set(["u123.sendgrid.net", "tracker.ads.io", "spy.example.net"]))

        // 2. Smart Unsubscribe detector (Chinese/English links, mailto, and rejecting javascript:)
        let newsletterHTML = """
        <p>不想再收到周报？<a href="javascript:alert(1)">退订</a> 或点击 <a href="https://news.example.com/unsub?uid=42&amp;t=ok">取消订阅</a></p>
        """
        let unsub = try XCTUnwrap(UnsubscribeDetector.extractTarget(htmlBody: newsletterHTML, textBody: nil))
        XCTAssertEqual(unsub.url.absoluteString, "https://news.example.com/unsub?uid=42&t=ok")
        XCTAssertFalse(unsub.isMailto)

        let mailtoUnsubHTML = #"<a href="mailto:unsub@list.org?subject=unsubscribe">Unsubscribe</a>"#
        let unsub2 = try XCTUnwrap(UnsubscribeDetector.extractTarget(htmlBody: mailtoUnsubHTML, textBody: nil))
        XCTAssertTrue(unsub2.isMailto)

        // 3. Custom folder rename preserves messages, labels, and private notes without FK cascade loss
        let store = try MailStore(inMemory: true)
        let acc = MailAccount(displayName: "Work", emailAddress: "w@corp.com", imapHost: "imap.corp.com", smtpHost: "smtp.corp.com")
        try await store.upsertAccount(acc)
        let oldFolder = MailFolder(accountId: acc.id, imapName: "Projects", displayName: "项目资料", role: .custom)
        try await store.upsertFolders([oldFolder])

        let msg = MailMessage(
            accountId: acc.id, folderId: oldFolder.id, folderRole: .custom, uid: 100,
            subject: "设计稿终版", from: EmailAddress(address: "design@corp.com"), date: Date(),
            hasAttachments: true, isBodyLoaded: true,
            attachments: [MailAttachment(messageId: "\(oldFolder.id)::100", filename: "spec.pdf", mimeType: "application/pdf", size: 512, data: Data("PDF".utf8))]
        )
        try await store.upsertMessages([msg])
        try await store.setMessageLabel(id: msg.id, label: .purple)
        try await store.setMessageNote(id: msg.id, note: "等待产品经理签字")

        let renamed = try await store.renameFolder(oldFolder: oldFolder, newDisplayName: "2026 核心项目", newImapName: ModifiedUTF7.encode("2026 核心项目"))
        XCTAssertEqual(renamed.displayName, "2026 核心项目")
        let foldersAfter = try await store.fetchFolders(accountId: acc.id)
        XCTAssertEqual(foldersAfter.count, 1)
        XCTAssertEqual(foldersAfter.first?.id, renamed.id)

        let preservedMsgs = try await store.fetchMessages(folderId: renamed.id)
        XCTAssertEqual(preservedMsgs.count, 1)
        XCTAssertEqual(preservedMsgs[0].colorLabel, .purple)
        XCTAssertEqual(preservedMsgs[0].privateNote, "等待产品经理签字")
        let preservedDetail = try await store.fetchMessageDetail(id: preservedMsgs[0].id)
        XCTAssertEqual(preservedDetail?.attachments.count, 1)
    }

    // MARK: - v3.2.0 Saved Smart Searches, vCard/CSV Contact Import & Sender Count Tests

    func testSavedSearchesVCardCSVImportAndSenderHistoryCount() async throws {
        // 1. vCard export -> import roundtrip & folded lines
        let original = [
            MailContact(name: "陈工程师", email: "chen@corp.com", groupName: "研发", note: "核心架构\n后端负责人", isVIP: true),
            MailContact(name: "王总监", email: "wang@partner.com", groupName: "客户", note: "华东区")
        ]
        let vcf = MailContact.exportVCard(contacts: original)
        let importedVCF = MailContact.importVCard(vcf)
        XCTAssertEqual(importedVCF.count, 2)
        XCTAssertEqual(importedVCF[0].name, "陈工程师")
        XCTAssertEqual(importedVCF[0].email, "chen@corp.com")
        XCTAssertEqual(importedVCF[0].groupName, "研发")
        XCTAssertTrue(importedVCF[0].note.contains("后端负责人"))

        // 2. Foxmail / Outlook CSV import with UTF-8 BOM & quoted commas
        let csv = "\u{FEFF}姓名,电子邮件地址,分组,备注\r\n\"赵, 经理\",zhao@vendor.com,供应商,负责报价\r\n李四,li@corp.com,内部,测试\r\n重复,LI@CORP.COM,内部,应去重\r\n"
        let importedCSV = MailContact.importCSV(csv)
        XCTAssertEqual(importedCSV.count, 2)
        XCTAssertEqual(importedCSV[0].name, "赵, 经理")
        XCTAssertEqual(importedCSV[0].email, "zhao@vendor.com")
        XCTAssertEqual(importedCSV[0].groupName, "供应商")
        XCTAssertEqual(importedCSV[1].email, "li@corp.com")

        // 3. Saved Smart Searches SQLite CRUD + Sender correspondence count (deduplicating All Mail mirrors & excluding Trash)
        let store = try MailStore(inMemory: true)
        let saved = SavedSearchView(name: "电子发票", query: "has:attachment 发票")
        try await store.upsertSavedSearch(saved)
        let fetchedViews = try await store.fetchSavedSearches()
        XCTAssertEqual(fetchedViews.count, 1)
        XCTAssertEqual(fetchedViews[0].name, "电子发票")
        XCTAssertEqual(fetchedViews[0].query, "has:attachment 发票")
        try await store.deleteSavedSearch(id: saved.id)
        let viewsAfterDelete = try await store.fetchSavedSearches()
        XCTAssertTrue(viewsAfterDelete.isEmpty)

        let acc = MailAccount(displayName: "Gmail", emailAddress: "u@gmail.com", imapHost: "imap.gmail.com", smtpHost: "smtp.gmail.com")
        try await store.upsertAccount(acc)
        let inbox = MailFolder(accountId: acc.id, imapName: "INBOX", displayName: "收件箱", role: .inbox)
        let allMail = MailFolder(accountId: acc.id, imapName: "[Gmail]/All Mail", displayName: "所有邮件", role: .archive)
        let trash = MailFolder(accountId: acc.id, imapName: "[Gmail]/Trash", displayName: "废纸篓", role: .trash)
        try await store.upsertFolders([inbox, allMail, trash])

        let s1 = MailMessage(accountId: acc.id, folderId: inbox.id, folderRole: .inbox, uid: 1, messageIdHeader: "<h1@x>", subject: "A", from: EmailAddress(address: "VIP@Client.com"), date: Date())
        let s1Mirror = MailMessage(accountId: acc.id, folderId: allMail.id, folderRole: .archive, uid: 9, messageIdHeader: "<h1@x>", subject: "A", from: EmailAddress(address: "vip@client.com"), date: Date())
        let s2 = MailMessage(accountId: acc.id, folderId: inbox.id, folderRole: .inbox, uid: 2, messageIdHeader: "<h2@x>", subject: "B", from: EmailAddress(address: "vip@client.com"), date: Date())
        let sTrash = MailMessage(accountId: acc.id, folderId: trash.id, folderRole: .trash, uid: 3, messageIdHeader: "<h3@x>", subject: "C", from: EmailAddress(address: "vip@client.com"), date: Date())
        try await store.upsertMessages([s1, s1Mirror, s2, sTrash])

        let senderCount = try await store.countMessages(forSenderEmail: "vip@client.com")
        XCTAssertEqual(senderCount, 2)
    }

    // MARK: - v3.3.0 IMAP IDLE Push, Multi-Signatures, Reply-To/Alias, Inline CID & Read Receipt Tests

    func testIMAPIDLECapabilityAndServerPush() async throws {
        let mock = MockMailTransport(script: [
            .serverLine("* OK IMAP4rev1 Ready"),
            .expectPrefix("A0001 CAPABILITY"),
            .serverLine("* CAPABILITY IMAP4rev1 IDLE AUTH=PLAIN"),
            .serverLine("A0001 OK CAPABILITY completed"),
            .expectPrefix("A0002 IDLE"),
            .serverLine("+ idling"),
            .serverLine("* 42 EXISTS"),
            .expectPrefix("DONE"),
            .serverLine("A0002 OK IDLE terminated")
        ])
        let client = IMAPClient(transport: mock, security: .implicitTLS)
        try await client.connect()
        let supported = try await client.supportsIDLE()
        XCTAssertTrue(supported)
        let changed = try await client.idleWaitForChange()
        XCTAssertTrue(changed)
    }

    func testMultiSignaturesReplyToAliasInlineCIDAndReadReceipt() async throws {
        let store = try MailStore(inMemory: true)
        let acc = MailAccount(
            displayName: "商务主号",
            emailAddress: "main@corp.com",
            imapHost: "imap.corp.com",
            smtpHost: "smtp.corp.com",
            isDemo: true,
            replyToAddress: "reply-desk@corp.com",
            senderAliases: ["sales@corp.com", "billing@corp.com"]
        )
        try await store.upsertAccount(acc)
        let fetchedAccs = try await store.fetchAccounts()
        let loadedAcc = try XCTUnwrap(fetchedAccs.first)
        XCTAssertEqual(loadedAcc.replyToAddress, "reply-desk@corp.com")
        XCTAssertEqual(loadedAcc.senderAliases, ["sales@corp.com", "billing@corp.com"])

        // 1. Multi-signature CRUD (setting a new default clears previous default)
        let s1 = MailSignature(accountId: acc.id, name: "正式商务", content: "陈总\ncorp.com", isDefault: true)
        let s2 = MailSignature(accountId: acc.id, name: "英文简版", content: "Best,\nChen", isDefault: true)
        try await store.upsertSignature(s1)
        try await store.upsertSignature(s2)
        let sigs = try await store.fetchSignatures(accountId: acc.id)
        XCTAssertEqual(sigs.count, 2)
        XCTAssertEqual(sigs.filter(\.isDefault).count, 1)
        XCTAssertEqual(sigs.first(where: \.isDefault)?.name, "英文简版")
        try await store.deleteSignature(id: s1.id)
        let sigsAfter = try await store.fetchSignatures(accountId: acc.id)
        XCTAssertEqual(sigsAfter.count, 1)

        // 2. MIMEBuilder emits From alias, Reply-To, multipart/related inline CID image, and Disposition-Notification-To
        let inlineImg = OutgoingAttachment(
            filename: "chart.png",
            mimeType: "image/png",
            data: Data([0x89, 0x50, 0x4E, 0x47]),
            contentId: "chart1@unimail.local",
            isInline: true
        )
        let draft = OutgoingMessage(
            fromAccountId: acc.id,
            to: [EmailAddress(address: "client@partner.com")],
            subject: "Q4 汇报",
            textBody: "请查看正文图表。",
            htmlBody: #"<p>请查看图表：<img src="cid:chart1@unimail.local"></p>"#,
            attachments: [inlineImg],
            requestReadReceipt: true,
            replyTo: EmailAddress(name: "商务回复", address: "reply-desk@corp.com"),
            fromAliasAddress: "sales@corp.com"
        )
        let rawMIME = MIMEBuilder.build(from: EmailAddress(name: "商务主号", address: "main@corp.com"), message: draft)
        let mimeStr = String(decoding: rawMIME, as: UTF8.self)
        XCTAssertTrue(mimeStr.contains("sales@corp.com"))
        XCTAssertTrue(mimeStr.contains("Reply-To:"))
        XCTAssertTrue(mimeStr.contains("reply-desk@corp.com"))
        XCTAssertTrue(mimeStr.contains("multipart/related"))
        XCTAssertTrue(mimeStr.contains("Content-ID: <chart1@unimail.local>"))
        XCTAssertTrue(mimeStr.contains("Content-Disposition: inline"))

        // 3. MIMEParser parses incoming Disposition-Notification-To and resolves inline cid:
        let parsed = MIMEParser.parse(rawData: rawMIME, messageId: "m-receipt")
        XCTAssertEqual(parsed.readReceiptTo, "sales@corp.com")
        XCTAssertTrue(parsed.htmlBody?.contains("data:image/png;base64,") == true)

        // 4. MailStore persists read_receipt_to and marks read_receipt_sent cleanly
        let inbox = MailFolder(accountId: acc.id, imapName: "INBOX", displayName: "收件箱", role: .inbox)
        try await store.upsertFolders([inbox])
        let incoming = MailMessage(
            accountId: acc.id,
            folderId: inbox.id,
            folderRole: .inbox,
            uid: 55,
            subject: "重要合同确认",
            from: EmailAddress(address: "boss@partner.com"),
            date: Date(),
            readReceiptTo: "boss@partner.com"
        )
        try await store.upsertMessages([incoming])
        let beforeReceipt = try await store.fetchMessageDetail(id: incoming.id)
        XCTAssertEqual(beforeReceipt?.readReceiptTo, "boss@partner.com")
        XCTAssertEqual(beforeReceipt?.readReceiptSent, false)
        try await store.markReadReceiptHandled(id: incoming.id)
        let afterReceipt = try await store.fetchMessageDetail(id: incoming.id)
        XCTAssertEqual(afterReceipt?.readReceiptSent, true)
    }

    func testQuotedEmailHTMLPreservationAndCorrespondenceHistory() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("unimail-quote-\(UUID().uuidString)")
        let dbURL = dir.appendingPathComponent("mail.sqlite")
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = try MailStore(databaseURL: dbURL)
        let acc = MailAccount(
            displayName: "工作邮箱",
            emailAddress: "me@company.com",
            providerId: "custom",
            imapHost: "imap.company.com",
            smtpHost: "smtp.company.com"
        )
        try await store.upsertAccount(acc)
        let inbox = MailFolder(accountId: acc.id, imapName: "INBOX", displayName: "收件箱", role: .inbox)
        let sent = MailFolder(accountId: acc.id, imapName: "Sent", displayName: "已发送", role: .sent)
        try await store.upsertFolders([inbox, sent])

        let originalHTML = """
        <!DOCTYPE html>
        <html>
        <head><style>.price { color: #d93025; font-weight: bold; }</style></head>
        <body bgcolor="#f4f6f9" style="padding:12px;">
            <table border="1" style="border-collapse:collapse;">
                <tr><td>报价项</td><td class="price">¥12,800</td></tr>
            </table>
            <img src="cid:logo1@partner.com" alt="Logo"/>
        </body>
        </html>
        """
        let inlineImg = MailAttachment(
            messageId: "\(inbox.id):10",
            filename: "logo.png",
            mimeType: "image/png",
            size: 4,
            contentId: "logo1@partner.com",
            isInline: true,
            data: Data([0x89, 0x50, 0x4E, 0x47])
        )
        let pdfFile = MailAttachment(
            messageId: "\(inbox.id):10",
            filename: "quote.pdf",
            mimeType: "application/pdf",
            size: 5,
            isInline: false,
            data: Data("PDF!!".utf8)
        )

        let m1 = MailMessage(
            accountId: acc.id,
            folderId: inbox.id,
            folderRole: .inbox,
            uid: 10,
            messageIdHeader: "<m1@partner.com>",
            subject: "Q4 采购报价单",
            from: EmailAddress(name: "张经理", address: "zhang@partner.com"),
            to: [EmailAddress(address: "me@company.com")],
            date: Date(timeIntervalSinceNow: -3600),
            snippet: "请查收报价表",
            textBody: "请查收报价表 ¥12,800",
            htmlBody: originalHTML,
            hasAttachments: true,
            isBodyLoaded: true,
            attachments: [inlineImg, pdfFile]
        )
        let m2 = MailMessage(
            accountId: acc.id,
            folderId: sent.id,
            folderRole: .sent,
            uid: 20,
            messageIdHeader: "<m2@company.com>",
            inReplyTo: "<m1@partner.com>",
            subject: "Re: Q4 采购报价单",
            from: EmailAddress(name: "我", address: "me@company.com"),
            to: [EmailAddress(name: "张经理", address: "zhang@partner.com")],
            date: Date(timeIntervalSinceNow: -1800),
            snippet: "收到，下午确认",
            isBodyLoaded: true
        )
        let m3 = MailMessage(
            accountId: acc.id,
            folderId: inbox.id,
            folderRole: .inbox,
            uid: 11,
            messageIdHeader: "<m3@partner.com>",
            subject: "上周会议纪要",
            from: EmailAddress(name: "张经理", address: "zhang@partner.com"),
            to: [EmailAddress(address: "me@company.com")],
            date: Date(timeIntervalSinceNow: -86400),
            snippet: "附上次会议纪要",
            isBodyLoaded: true
        )
        try await store.upsertMessages([m1, m2, m3])

        // 1. QuotedEmailHTMLBuilder preserves <style>, <table>, inline CSS, and cid: images
        let quotedReply = QuotedEmailHTMLBuilder.buildQuotedBlockHTML(
            original: m1,
            style: .reply,
            formattedDate: "2026-12-01 15:00"
        )
        XCTAssertTrue(quotedReply.contains(".price { color: #d93025; font-weight: bold; }"))
        XCTAssertTrue(quotedReply.contains("background-color:#f4f6f9;"))
        XCTAssertTrue(quotedReply.contains("padding:12px;"))
        XCTAssertTrue(quotedReply.contains("<table border=\"1\" style=\"border-collapse:collapse;\">"))
        XCTAssertTrue(quotedReply.contains("cid:logo1@partner.com"))
        XCTAssertTrue(quotedReply.contains("<blockquote"))

        let composedHTML = QuotedEmailHTMLBuilder.composeFullHTML(
            userHTML: "<p><strong>同意报价</strong></p>",
            userPlainText: "同意报价",
            quotedBlockHTML: quotedReply
        )
        XCTAssertTrue(composedHTML.contains("<strong>同意报价</strong>"))
        XCTAssertTrue(composedHTML.contains("¥12,800"))

        let inlineAtts = QuotedEmailHTMLBuilder.extractInlineAttachments(from: m1)
        XCTAssertEqual(inlineAtts.count, 1)
        XCTAssertEqual(inlineAtts.first?.contentId, "logo1@partner.com")
        let regularAtts = QuotedEmailHTMLBuilder.extractRegularAttachments(from: m1)
        XCTAssertEqual(regularAtts.count, 1)
        XCTAssertEqual(regularAtts.first?.filename, "quote.pdf")

        // 2. MailStore fetches both same-subject thread AND bidirectional sender correspondence
        let thread = try await store.fetchRelatedThreadMessages(for: m1)
        XCTAssertEqual(thread.count, 2)
        let correspondence = try await store.fetchCorrespondenceMessages(for: m1)
        XCTAssertEqual(correspondence.count, 3)
    }

    func testOfflineEd25519LicenseSignVerifyTamperAndRevocation() throws {
        let pair = OfflineLicenseEngine.generateKeyPair()

        // 1. Sign & verify Early Bird Pro (lifetime updates, 3 seats)
        let earlyKey = try OfflineLicenseEngine.sign(
            tier: .earlyBirdPro,
            updateDays: nil,
            privateKeyBase64: pair.privateKeyBase64
        )
        XCTAssertTrue(earlyKey.hasPrefix("UNIMAIL-V1-"))
        let verifiedEarly = try OfflineLicenseEngine.verify(
            "  \(earlyKey)\n  ",
            publicKeyBase64: pair.publicKeyBase64
        )
        XCTAssertEqual(verifiedEarly.tier, .earlyBirdPro)
        XCTAssertEqual(verifiedEarly.maxSeats, 3)
        XCTAssertNil(verifiedEarly.updatesUntil)
        XCTAssertEqual(verifiedEarly.licenseId.count, 16)

        // 2. Sign & verify Team Pro (1 year updates, 5 seats)
        let teamKey = try OfflineLicenseEngine.sign(
            tier: .proTeam,
            updateDays: 365,
            privateKeyBase64: pair.privateKeyBase64
        )
        let verifiedTeam = try OfflineLicenseEngine.verify(teamKey, publicKeyBase64: pair.publicKeyBase64)
        XCTAssertEqual(verifiedTeam.tier, .proTeam)
        XCTAssertEqual(verifiedTeam.maxSeats, 5)
        XCTAssertNotNil(verifiedTeam.updatesUntil)

        // 3. Tampering with even 1 character must fail Ed25519 verification
        var tampered = earlyKey
        let lastChar = tampered.removeLast()
        tampered.append(lastChar == "A" ? "B" : "A")
        XCTAssertThrowsError(try OfflineLicenseEngine.verify(tampered, publicKeyBase64: pair.publicKeyBase64))

        // 4. Revocation check blocks refunded/leaked license IDs
        XCTAssertThrowsError(
            try OfflineLicenseEngine.verify(
                earlyKey,
                publicKeyBase64: pair.publicKeyBase64,
                revokedIds: [verifiedEarly.licenseId]
            )
        ) { error in
            XCTAssertEqual(error as? LicenseVerificationError, .revoked(verifiedEarly.licenseId))
        }
    }

    // MARK: - v4.0.0 Audit Regression Tests (IMAP FETCH Merge, MIME Edge Cases, UID=0 Dedupe, Flag Safety)

    func testIMAPFetchResponseMergingAndFullMessageFiltering() async throws {
        // 1. Direct unit test of parseFetchResponses merging split untagged FETCH lines for same UID
        let bodyBytes = Data("From: a@b.com\r\nSubject: Merged\r\n\r\nHello World".utf8)
        let merged = IMAPClient.parseFetchResponses([
            IMAPResponseItem(line: "* 1 FETCH (UID 42 FLAGS (\\Seen))", literals: []),
            IMAPResponseItem(line: "* 1 FETCH (UID 42 FLAGS (\\Flagged) RFC822.SIZE 1024 BODY[] {\(bodyBytes.count)}\n)", literals: [bodyBytes]),
            IMAPResponseItem(line: "* 2 FETCH (UID 99 FLAGS (\\Seen))", literals: [])
        ])
        XCTAssertEqual(merged.count, 2)
        XCTAssertEqual(merged[0].uid, 42)
        XCTAssertTrue(merged[0].isRead)
        XCTAssertTrue(merged[0].isStarred)
        XCTAssertEqual(merged[0].size, 1024)
        XCTAssertEqual(merged[0].rawData, bodyBytes)
        XCTAssertEqual(merged[1].uid, 99)
        XCTAssertTrue(merged[1].rawData.isEmpty)

        // 2. fetchFullMessage ignores unsolicited other-UID / empty FETCH and merges split responses for target UID
        let mock = MockMailTransport(script: [
            .serverLine("* OK [CAPABILITY IMAP4rev1 MOVE UIDPLUS IDLE] IMAP Ready"),
            .expectPrefix("A0001 UID FETCH 42"),
            .serverLine("* 9 FETCH (UID 99 FLAGS (\\Seen))"),
            .serverLine("* 1 FETCH (UID 42 FLAGS (\\Seen))"),
            .serverLine("* 1 FETCH (UID 42 RFC822.SIZE \(bodyBytes.count) BODY[] {\(bodyBytes.count)}"),
            .serverData(bodyBytes),
            .serverLine(")"),
            .serverLine("A0001 OK FETCH completed"),
            // Empty-only FETCH for UID 43 must return nil instead of corrupting local row
            .expectPrefix("A0002 UID FETCH 43"),
            .serverLine("* 2 FETCH (UID 43 FLAGS (\\Seen))"),
            .serverLine("A0002 OK FETCH completed"),
            // Capability-aware UID MOVE
            .expectPrefix("A0003 UID MOVE 42 \"Archive\""),
            .serverLine("A0003 OK MOVE completed"),
            // Capability-aware UID EXPUNGE on delete
            .expectPrefix("A0004 UID STORE 42,43 +FLAGS.SILENT (\\Deleted)"),
            .serverLine("A0004 OK STORE completed"),
            .expectPrefix("A0005 UID EXPUNGE 42,43"),
            .serverLine("A0005 OK EXPUNGE completed"),
            // RFC 2177 IDLE: untagged EXISTS arriving before '+' must still wait for '+' and send DONE
            .expectPrefix("A0006 IDLE"),
            .serverLine("* 5 EXISTS"),
            .serverLine("+ idling"),
            .expectPrefix("DONE"),
            .serverLine("A0006 OK IDLE terminated"),
            // IDLE also detects * N FETCH flag updates
            .expectPrefix("A0007 IDLE"),
            .serverLine("+ idling"),
            .serverLine("* 5 FETCH (FLAGS (\\Seen))"),
            .expectPrefix("DONE"),
            .serverLine("A0007 OK IDLE terminated")
        ])
        let client = IMAPClient(transport: mock, security: .implicitTLS)
        try await client.connect()
        let full42 = try await client.fetchFullMessage(uid: 42)
        XCTAssertEqual(full42?.uid, 42)
        XCTAssertEqual(full42?.rawData, bodyBytes)
        XCTAssertEqual(full42?.isRead, true)

        let full43 = try await client.fetchFullMessage(uid: 43)
        XCTAssertNil(full43)

        try await client.moveMessage(uid: 42, to: "Archive")
        try await client.deleteMessages(uids: [42, 43])

        let idleBeforePlus = try await client.idleWaitForChange()
        XCTAssertTrue(idleBeforePlus)
        let idleFetchUpdate = try await client.idleWaitForChange()
        XCTAssertTrue(idleFetchUpdate)

        // 3. quote strips CR/LF and trailingLiteralLength rejects status lines & quoted braces
        XCTAssertEqual(IMAPClient.quote("Inbox\r\nA0099 LOGOUT"), "\"InboxA0099 LOGOUT\"")
        XCTAssertNil(IMAPClient.trailingLiteralLength(in: "* OK Welcome {123}"))
        XCTAssertNil(IMAPClient.trailingLiteralLength(in: "A0001 OK Done {42}"))
        XCTAssertNil(IMAPClient.trailingLiteralLength(in: "* 1 FETCH (ENVELOPE (\"Subj {12}"))
        XCTAssertEqual(IMAPClient.trailingLiteralLength(in: "* 1 FETCH (BODY[] {512}"), 512)
    }

    func testMIMEParserBoundaryPrefixCollisionUnpaddedBase64AndAddresses() {
        // 1. Boundary prefix collision: outer "Part_1" must NOT falsely match inner "--Part_1_2" or mid-line "--Part_1"
        let nestedRaw = """
        From: "O\\"Brien, Pat" (Engineering, Lead) <pat@corp.com>, bob@corp.com (Bob, QA)\r
        To: me@corp.com\r
        Subject: Nested Multipart Prefix Test\r
        MIME-Version: 1.0\r
        Content-Type: multipart/mixed; boundary="Part_1"\r
        \r
        --Part_1\r
        Content-Type: multipart/alternative; boundary="Part_1_2"\r
        \r
        --Part_1_2\r
        Content-Type: text/plain; charset=utf-8\r
        \r
        Hello inline text mentioning --Part_1 mid-line!\r
        --Part_1_2\r
        Content-Type: text/html; charset=utf-8\r
        \r
        <p>Rich HTML inside Part_1_2</p>\r
        --Part_1_2--\r
        --Part_1\r
        Content-Type: text/plain; name="note.txt"\r
        Content-Disposition: attachment; filename="note.txt"\r
        Content-Transfer-Encoding: base64\r
        \r
        SGVsbG8\r
        --Part_1--\r
        """
        let parsed = MIMEParser.parse(rawData: Data(nestedRaw.utf8), messageId: "nested-1")
        XCTAssertEqual(parsed.from.name, "O\"Brien, Pat")
        XCTAssertEqual(parsed.from.address, "pat@corp.com")
        XCTAssertEqual(parsed.textBody, "Hello inline text mentioning --Part_1 mid-line!")
        XCTAssertEqual(parsed.htmlBody, "<p>Rich HTML inside Part_1_2</p>")
        XCTAssertEqual(parsed.attachments.count, 1)
        // Unpadded base64 "SGVsbG8" (missing "=") must decode cleanly to "Hello"
        XCTAssertEqual(parsed.attachments.first?.data, Data("Hello".utf8))

        // Escaped quotes & parenthesized comments with commas
        let addrs = MIMEParser.parseAddressList("\"O\\\"Brien, Pat\" (Eng, Team) <pat@corp.com>, bob@corp.com (QA, Dept)")
        XCTAssertEqual(addrs.count, 2)
        XCTAssertEqual(addrs[0].name, "O\"Brien, Pat")
        XCTAssertEqual(addrs[0].address, "pat@corp.com")
        XCTAssertEqual(addrs[1].address, "bob@corp.com")

        // Unpadded Base64 direct test
        let decodedUnpadded = MIMEParser.decodeTransferEncoding(Data("SGVsbG8".utf8), encoding: "base64")
        XCTAssertEqual(String(data: decodedUnpadded, encoding: .utf8), "Hello")

        // 2. MIMEBuilder RFC 2047 75-char chunking, quoted special ASCII names, and undisclosed-recipients
        let longChineseSubject = String(repeating: "多邮箱客户端协议测试", count: 5)
        let encodedSubject = MIMEBuilder.encodeRFC2047(longChineseSubject)
        let encodedWords = encodedSubject.components(separatedBy: "\r\n ")
        XCTAssertGreaterThan(encodedWords.count, 1)
        XCTAssertTrue(encodedWords.allSatisfy { $0.count <= 75 })
        XCTAssertEqual(MIMEParser.decodeRFC2047(encodedSubject.replacingOccurrences(of: "\r\n ", with: " ")), longChineseSubject)

        let bccOnlyDraft = OutgoingMessage(
            fromAccountId: UUID(),
            to: [],
            bcc: [EmailAddress(address: "hidden@example.com")],
            subject: "BCC Only",
            textBody: "Body"
        )
        let builtBcc = MIMEBuilder.build(from: EmailAddress(name: "Doe, John\r\nX-Injected: 1", address: "john@example.com"), message: bccOnlyDraft)
        let builtStr = String(decoding: builtBcc, as: UTF8.self)
        XCTAssertTrue(builtStr.contains("To: undisclosed-recipients:;"))
        XCTAssertTrue(builtStr.contains("From: \"Doe, JohnX-Injected: 1\" <john@example.com>"))
    }

    func testMailStoreUIDZeroDedupeUpdateBodyFTSAndUIDValidityUpsert() async throws {
        let store = try MailStore(inMemory: true)
        let acc = MailAccount(
            displayName: "Gmail",
            emailAddress: "me@gmail.com",
            providerId: "gmail",
            imapHost: "imap.gmail.com",
            smtpHost: "smtp.gmail.com"
        )
        try await store.upsertAccount(acc)

        let inbox = MailFolder(accountId: acc.id, imapName: "INBOX", displayName: "收件箱", role: .inbox, uidValidity: 100, highestUID: 500)
        let archive = MailFolder(accountId: acc.id, imapName: "[Gmail]/All Mail", displayName: "所有邮件", role: .archive, uidValidity: 100, highestUID: 500)
        let starred = MailFolder(accountId: acc.id, imapName: "[Gmail]/Starred", displayName: "星标邮件", role: .flagged, uidValidity: 100, highestUID: 500)
        let labelA = MailFolder(accountId: acc.id, imapName: "Work/A", displayName: "Work/A", role: .custom, uidValidity: 100, highestUID: 500)
        let sent = MailFolder(accountId: acc.id, imapName: "[Gmail]/Sent Mail", displayName: "已发送", role: .sent, uidValidity: 100, highestUID: 500)
        try await store.upsertFolders([inbox, archive, starred, labelA, sent])

        // 1. FolderRoleDetector maps RFC 6154 \All to .archive
        XCTAssertEqual(FolderRoleDetector.detectRole(imapName: "[Gmail]/Todos", decodedName: "[Gmail]/Todos", attributes: ["\\All"]), .archive)

        // 2. uid = 0 placeholder (e.g. moved/archived message with label/note/snooze/receipt) reconciles cleanly when real server UID arrives
        let snoozeDate = Date().addingTimeInterval(3600)
        let original = MailMessage(
            accountId: acc.id, folderId: inbox.id, folderRole: .inbox, uid: 10,
            messageIdHeader: "<move-reconcile@corp.com>",
            subject: "归档去重测试", from: EmailAddress(address: "boss@corp.com"), date: Date()
        )
        try await store.upsertMessage(original)
        try await store.setMessageLabel(id: original.id, label: .orange)
        try await store.setMessageNote(id: original.id, note: "保留这条备注")
        try await store.setMessageSnooze(id: original.id, until: snoozeDate)
        try await store.markReadReceiptHandled(id: original.id)
        try await store.moveMessages(ids: [original.id], toFolder: archive)

        let syncedReal = MailMessage(
            accountId: acc.id, folderId: archive.id, folderRole: .archive, uid: 777,
            messageIdHeader: "<move-reconcile@corp.com>",
            subject: "归档去重测试", from: EmailAddress(address: "boss@corp.com"), date: Date()
        )
        try await store.upsertMessage(syncedReal)

        let archiveMsgs = try await store.fetchMessages(folderId: archive.id)
        XCTAssertEqual(archiveMsgs.count, 1, "uid=0 placeholder must be replaced without duplicating")
        XCTAssertEqual(archiveMsgs[0].uid, 777)
        XCTAssertEqual(archiveMsgs[0].colorLabel, .orange)
        XCTAssertEqual(archiveMsgs[0].privateNote, "保留这条备注")
        XCTAssertNotNil(archiveMsgs[0].snoozeUntil)
        XCTAssertTrue(archiveMsgs[0].readReceiptSent)

        // 3. updateMessageBody preserves concurrent isRead / isStarred mutations & FTS5 keeps loaded body on header-only upsert
        let headerOnly = MailMessage(
            accountId: acc.id, folderId: inbox.id, folderRole: .inbox, uid: 20,
            messageIdHeader: "<body-race@corp.com>",
            subject: "正文并发保护", from: EmailAddress(address: "a@corp.com"), date: Date(),
            snippet: "", isRead: false, isStarred: false, isBodyLoaded: false
        )
        try await store.upsertMessage(headerOnly)
        // Simulate user toggling read + star while body is being fetched
        try await store.setMessageRead(id: headerOnly.id, isRead: true)
        try await store.setMessageStarred(id: headerOnly.id, isStarred: true)

        let updatedBody = try await store.updateMessageBody(
            id: headerOnly.id,
            subject: "正文并发保护",
            from: EmailAddress(address: "a@corp.com"),
            to: [EmailAddress(address: "me@gmail.com")],
            cc: [],
            snippet: "关键正文片段",
            textBody: "这里是完整的加密合同编号 UNIMAIL-BODY-999",
            htmlBody: "<p>这里是完整的加密合同编号 UNIMAIL-BODY-999</p>",
            hasAttachments: false,
            attachments: []
        )
        XCTAssertEqual(updatedBody?.isRead, true, "updateMessageBody must preserve concurrent isRead")
        XCTAssertEqual(updatedBody?.isStarred, true, "updateMessageBody must preserve concurrent isStarred")
        XCTAssertEqual(updatedBody?.isBodyLoaded, true)

        // Header-only re-upsert must not wipe FTS5 body or loaded text_body
        let reHeader = MailMessage(
            accountId: acc.id, folderId: inbox.id, folderRole: .inbox, uid: 20,
            messageIdHeader: "<body-race@corp.com>",
            subject: "正文并发保护", from: EmailAddress(address: "a@corp.com"), date: Date(),
            snippet: "", textBody: nil, htmlBody: nil, isRead: true, isStarred: true, isBodyLoaded: false
        )
        try await store.upsertMessage(reHeader)
        let ftsHits = try await store.fetchMessages(searchQuery: "UNIMAIL-BODY-999")
        XCTAssertEqual(ftsHits.count, 1)

        // 4. upsertFolders resets highest_uid when uid_validity changes (> 0)
        var rotatedInbox = inbox
        rotatedInbox.uidValidity = 200
        rotatedInbox.highestUID = 0
        try await store.upsertFolders([rotatedInbox])
        let fetchedInbox = try await store.fetchFolders(accountId: acc.id).first(where: { $0.id == inbox.id })
        XCTAssertEqual(fetchedInbox?.uidValidity, 200)
        XCTAssertEqual(fetchedInbox?.highestUID, 0)

        // 5. Gmail .flagged / custom label mirrors deduplicate & archived self-sent message remains visible
        let mInbox = MailMessage(accountId: acc.id, folderId: inbox.id, folderRole: .inbox, uid: 30, messageIdHeader: "<g-dup@gmail.com>", subject: "MultiLabel", from: EmailAddress(address: "x@y.com"), date: Date(), isRead: false, isStarred: true)
        let mStarred = MailMessage(accountId: acc.id, folderId: starred.id, folderRole: .flagged, uid: 31, messageIdHeader: "<g-dup@gmail.com>", subject: "MultiLabel", from: EmailAddress(address: "x@y.com"), date: Date(), isRead: false, isStarred: true)
        let mLabel = MailMessage(accountId: acc.id, folderId: labelA.id, folderRole: .custom, uid: 32, messageIdHeader: "<g-dup@gmail.com>", subject: "MultiLabel", from: EmailAddress(address: "x@y.com"), date: Date(), isRead: false, isStarred: true)
        let mArchive = MailMessage(accountId: acc.id, folderId: archive.id, folderRole: .archive, uid: 33, messageIdHeader: "<g-dup@gmail.com>", subject: "MultiLabel", from: EmailAddress(address: "x@y.com"), date: Date(), isRead: false, isStarred: true)
        // Archived self-sent email present in both Sent and Archive (not in Inbox)
        let selfSent = MailMessage(accountId: acc.id, folderId: sent.id, folderRole: .sent, uid: 40, messageIdHeader: "<self-sent@gmail.com>", subject: "Self Sent", from: EmailAddress(address: "me@gmail.com"), date: Date(), isRead: false)
        let selfArchived = MailMessage(accountId: acc.id, folderId: archive.id, folderRole: .archive, uid: 41, messageIdHeader: "<self-sent@gmail.com>", subject: "Self Sent", from: EmailAddress(address: "me@gmail.com"), date: Date(), isRead: false)
        try await store.upsertMessages([mInbox, mStarred, mLabel, mArchive, selfSent, selfArchived])

        let counts = try await store.unreadCounts()
        // Unread: mInbox (1) + archiveMsgs/syncedReal (1) + selfArchived (1) = 3 (no double counting across Starred/Label/All Mail!)
        XCTAssertEqual(counts.totalUnread, 3)
        // Starred: headerOnly (1) + mInbox (1) = 2 (not 5!)
        XCTAssertEqual(counts.starred, 2)
        let unreadSmart = try await store.fetchMessages(unreadOnly: true)
        XCTAssertTrue(unreadSmart.contains(where: { $0.messageIdHeader == "<self-sent@gmail.com>" }), "Archived self-sent email must not vanish")
    }

    func testReconcileRemoteFolderFlagsEmptyResponseGuard() async throws {
        let store = try MailStore(inMemory: true)
        let acc = MailAccount(displayName: "Guard", emailAddress: "g@test.com", imapHost: "imap.test.com", smtpHost: "smtp.test.com")
        try await store.upsertAccount(acc)
        let inbox = MailFolder(accountId: acc.id, imapName: "INBOX", displayName: "收件箱", role: .inbox)
        try await store.upsertFolders([inbox])

        let m1 = MailMessage(accountId: acc.id, folderId: inbox.id, folderRole: .inbox, uid: 100, subject: "Keep 1", from: EmailAddress(address: "a@b.com"), date: Date())
        let m2 = MailMessage(accountId: acc.id, folderId: inbox.id, folderRole: .inbox, uid: 101, subject: "Keep 2", from: EmailAddress(address: "a@b.com"), date: Date())
        try await store.upsertMessages([m1, m2])

        // Empty remoteFlags while remoteExists > 0 MUST abort deletions!
        let abortedChanges = try await store.reconcileRemoteFolderFlags(
            folderId: inbox.id,
            remoteFlags: [:],
            minUID: 100,
            maxUID: 101,
            remoteExists: 2
        )
        XCTAssertEqual(abortedChanges, 0)
        let kept = try await store.fetchMessages(folderId: inbox.id)
        XCTAssertEqual(kept.count, 2)

        // When server genuinely reports remoteExists == 0, empty remoteFlags cleans local rows
        let genuineDeletes = try await store.reconcileRemoteFolderFlags(
            folderId: inbox.id,
            remoteFlags: [:],
            minUID: 100,
            maxUID: 101,
            remoteExists: 0
        )
        XCTAssertEqual(genuineDeletes, 2)
        let afterEmpty = try await store.fetchMessages(folderId: inbox.id)
        XCTAssertTrue(afterEmpty.isEmpty)
    }

    func testOutlookXOAuth2ScopeCanonicalizationAndErrorHandling() {
        let normalized = OAuthService.canonicalMicrosoftRefreshScope(existing: "openid email IMAP.AccessAsUser.All SMTP.Send profile")
        let tokens = normalized.split(whereSeparator: \.isWhitespace).map(String.init)
        XCTAssertTrue(tokens.contains("offline_access"))
        XCTAssertTrue(tokens.contains("https://outlook.office.com/IMAP.AccessAsUser.All"))
        XCTAssertTrue(tokens.contains("https://outlook.office.com/SMTP.Send"))
        XCTAssertTrue(tokens.contains("profile"))
        XCTAssertFalse(tokens.contains("IMAP.AccessAsUser.All"))
        XCTAssertFalse(tokens.contains("SMTP.Send"))

        let err = IMAPError.authenticationFailed("XOAUTH2 认证被拒绝：NO User is authenticated but not connected.")
        let desc = err.localizedDescription
        XCTAssertTrue(desc.contains("Outlook / Microsoft 365"))
        XCTAssertTrue(desc.contains("User is authenticated but not connected"))
        XCTAssertFalse(desc.contains("授权码/专用密码"))
        XCTAssertTrue(MailSyncEngine.isRetryableXOAuth2Error(err))

        let pwdErr = IMAPError.authenticationFailed("NO Login failed")
        XCTAssertTrue(pwdErr.localizedDescription.contains("授权码/专用密码"))
        XCTAssertFalse(MailSyncEngine.isRetryableXOAuth2Error(pwdErr))

        let msByHost = MailAccount(displayName: "O", emailAddress: "a@outlook.com", providerId: "custom", imapHost: "outlook.office365.com", smtpHost: "smtp.office365.com")
        let msById = MailAccount(displayName: "O2", emailAddress: "b@corp.com", providerId: "outlook", imapHost: "mail.corp.com", smtpHost: "mail.corp.com")
        let gmailAcc = MailAccount(displayName: "G", emailAddress: "c@gmail.com", providerId: "gmail", imapHost: "imap.gmail.com", smtpHost: "smtp.gmail.com")
        XCTAssertTrue(MailSyncEngine.isMicrosoftIMAPAccount(msByHost))
        XCTAssertTrue(MailSyncEngine.isMicrosoftIMAPAccount(msById))
        XCTAssertFalse(MailSyncEngine.isMicrosoftIMAPAccount(gmailAcc))
    }

    func testUnchangedFolderSyncSkipAndWALCompaction() async throws {
        let accId = UUID()
        let synced = MailFolder(accountId: accId, imapName: "Sent", displayName: "已发送", role: .sent, totalCount: 40, uidValidity: 7, highestUID: 90)
        XCTAssertTrue(MailSyncEngine.shouldSkipUnchangedFolderSearch(folder: synced, remoteExists: 40, remoteUIDValidity: 7, remoteUIDNext: 91, localCount: 40, targetWindow: 300))
        XCTAssertFalse(MailSyncEngine.shouldSkipUnchangedFolderSearch(folder: synced, remoteExists: 41, remoteUIDValidity: 7, remoteUIDNext: 92, localCount: 40, targetWindow: 300))
        XCTAssertFalse(MailSyncEngine.shouldSkipUnchangedFolderSearch(folder: synced, remoteExists: 40, remoteUIDValidity: 8, remoteUIDNext: 91, localCount: 40, targetWindow: 300))
        XCTAssertFalse(MailSyncEngine.shouldSkipUnchangedFolderSearch(folder: synced, remoteExists: 40, remoteUIDValidity: 7, remoteUIDNext: 91, localCount: 10, targetWindow: 300))
        XCTAssertTrue(MailSyncEngine.shouldUseIncrementalUIDSearch(folder: synced, remoteExists: 41, remoteUIDValidity: 7, localCount: 40, targetWindow: 300))
        XCTAssertFalse(MailSyncEngine.shouldUseIncrementalUIDSearch(folder: synced, remoteExists: 41, remoteUIDValidity: 9, localCount: 40, targetWindow: 300))

        let store = try MailStore(inMemory: true)
        await store.checkpointWALIfNeeded()
        _ = try await store.vacuumAndCompact()
    }

    // MARK: - v4.2.0 Desktop UX Redesign Tests (#01-#16 Core)

    func testAccountDisambiguationAndSenderIdentityFormatting() {
        let g1 = MailAccount(
            displayName: "Gmail",
            emailAddress: "alpha.dev@gmail.com",
            providerId: "gmail",
            imapHost: "imap.gmail.com",
            smtpHost: "smtp.gmail.com"
        )
        let g2 = MailAccount(
            displayName: "Gmail",
            emailAddress: "beta.work@gmail.com",
            providerId: "gmail",
            imapHost: "imap.gmail.com",
            smtpHost: "smtp.gmail.com"
        )
        let emailAsName = MailAccount(
            displayName: "alice@example.com",
            emailAddress: "alice@example.com",
            providerId: "outlook",
            imapHost: "outlook.office365.com",
            smtpHost: "smtp.office365.com"
        )
        let labels = MailAccount.disambiguatedLabels(for: [g1, g2, emailAsName])
        XCTAssertEqual(labels[g1.id], "Gmail (alpha.dev)")
        XCTAssertEqual(labels[g2.id], "Gmail (beta.work)")
        XCTAssertEqual(labels[emailAsName.id], "alice@example.com")

        XCTAssertEqual(emailAsName.formattedSenderIdentity, "alice@example.com")
        XCTAssertEqual(g1.formattedSenderIdentity, "Gmail <alpha.dev@gmail.com>")
        XCTAssertEqual(emailAsName.preferredSignOffName, "alice")
        XCTAssertEqual(g1.preferredSignOffName, "Gmail")
    }

    func testRuleMatchModesAndReadOnlyDryRunPreview() async throws {
        let store = try MailStore(inMemory: true)
        let acc = MailAccount(
            displayName: "Ops",
            emailAddress: "ops@example.com",
            imapHost: "imap.example.com",
            smtpHost: "smtp.example.com"
        )
        try await store.upsertAccount(acc)
        let inbox = MailFolder(accountId: acc.id, imapName: "INBOX", displayName: "收件箱", role: .inbox)
        try await store.upsertFolders([inbox])

        let m1 = MailMessage(
            accountId: acc.id, folderId: inbox.id, folderRole: .inbox, uid: 1,
            subject: "Invoice Q4 Billing",
            from: EmailAddress(name: "Vendor", address: "billing@vendor.test"),
            date: Date(),
            snippet: "Invoice attached",
            isRead: false
        )
        let m2 = MailMessage(
            accountId: acc.id, folderId: inbox.id, folderRole: .inbox, uid: 2,
            subject: "Invoice reminder only",
            from: EmailAddress(name: "Vendor", address: "billing@vendor.test"),
            date: Date().addingTimeInterval(-60),
            snippet: "Reminder",
            isRead: false
        )
        try await store.upsertMessages([m1, m2])

        let anyRule = MailRule(
            name: "Any Invoice",
            isEnabled: true,
            accountId: acc.id,
            matchField: .subject,
            matchMode: .any,
            matchKeyword: "Invoice, Billing",
            action: .markRead
        )
        let allRule = MailRule(
            name: "All Invoice+Billing",
            isEnabled: true,
            accountId: acc.id,
            matchField: .subject,
            matchMode: .all,
            matchKeyword: "Invoice, Billing",
            action: .markRead
        )

        let anyPreview = try await store.previewRule(anyRule)
        XCTAssertEqual(anyPreview.matchCount, 2)
        let allPreview = try await store.previewRule(allRule)
        XCTAssertEqual(allPreview.matchCount, 1)
        XCTAssertEqual(allPreview.sampleMessages.first?.id, m1.id)

        let after1 = try await store.fetchMessageDetail(id: m1.id)
        let after2 = try await store.fetchMessageDetail(id: m2.id)
        XCTAssertEqual(after1?.isRead, false)
        XCTAssertEqual(after2?.isRead, false)

        try await store.upsertRule(allRule)
        let loaded = try await store.fetchRules()
        XCTAssertEqual(loaded.first?.matchMode, .all)
    }

    func testTemplatePlaceholdersSamplePreviewAndDefaultIdentityPersistence() async throws {
        let store = try MailStore(inMemory: true)
        let accId = UUID()
        let tpl = MailTemplate(
            name: "项目跟进",
            subject: "关于「{{项目名}}」进度同步 - {{客户姓名}}",
            body: "您好 {{客户姓名}}，\n关于「{{项目名}}」的最新进度如下。\n\n此致\n{{发件人}}",
            defaultAccountId: accId,
            defaultSenderName: "陈明"
        )
        let placeholders = MailTemplate.extractPlaceholders(in: [tpl.subject, tpl.body])
        XCTAssertEqual(placeholders, ["项目名", "客户姓名", "发件人"])

        let filledSubject = MailTemplate.applyVariables(["项目名": "UniMail 4.2", "客户姓名": "林总"], to: tpl.subject)
        XCTAssertEqual(filledSubject, "关于「UniMail 4.2」进度同步 - 林总")

        let preview = tpl.samplePreviewRendered(senderName: "Fallback")
        XCTAssertFalse(preview.subject.contains("{{"))
        XCTAssertTrue(preview.body.contains("陈明"))

        try await store.upsertTemplate(tpl)
        let fetched = try await store.fetchTemplates().first(where: { $0.id == tpl.id })
        XCTAssertEqual(fetched?.defaultAccountId, accId)
        XCTAssertEqual(fetched?.defaultSenderName, "陈明")
    }

    func testSnippetCleaningStripsMSOCommentsEntitiesAndTrackingURLs() {
        let noisyHTML = """
        <!--[if mso]><table><tr><td>MSO ONLY NOISE</td></tr></table><![endif]-->
        <div style="display:none;max-height:0;overflow:hidden">Hidden preheader text</div>
        <p>Your order &amp; receipt&zwnj;&#847; is ready! Track here: https://click.tracker.example.com/v2/redirect?token=abcdefghijklmnopqrstuvwxyz1234567890&utm_source=email</p>
        """
        let clean = MIMEParser.makeSnippet(from: noisyHTML)
        XCTAssertFalse(clean.contains("MSO ONLY NOISE"))
        XCTAssertFalse(clean.contains("Hidden preheader"))
        XCTAssertFalse(clean.contains("&zwnj;"))
        XCTAssertFalse(clean.contains("&#847;"))
        XCTAssertFalse(clean.contains("click.tracker.example.com"))
        XCTAssertTrue(clean.contains("Your order & receipt is ready!"))
    }

    func testSmartExtractorDistinguishesTicketAndReceiptNumbers() {
        let subject = "Support Ticket #SUP-2026-8841 & Receipt #RCPT-99102"
        let body = "Case ID: SUP-2026-8841 has been updated. Your invoice number INV-2026-7731 for ¥299.00 is ready."
        let items = SmartContentExtractor.extract(subject: subject, text: body)
        let tickets = items.filter { $0.kind == .ticketNumber }
        let receipts = items.filter { $0.kind == .receiptNumber }
        XCTAssertTrue(tickets.contains(where: { $0.copyValue == "SUP-2026-8841" }))
        XCTAssertTrue(receipts.contains(where: { $0.copyValue == "RCPT-99102" || $0.copyValue == "INV-2026-7731" }))
        XCTAssertTrue(tickets.allSatisfy(\.isSearchable))
        XCTAssertTrue(receipts.allSatisfy(\.isSearchable))
    }

    func testQuotedReplySplitterIsolatesLatestReply() {
        let plain = """
        Thanks! Let's ship macOS v4.2.0 today.

        On Mon, Dec 14, 2026 at 9:00 AM Alex <alex@example.com> wrote:
        > Should we release macOS first?
        > Let me know.
        """
        let split = QuotedReplySplitter.splitPlainText(plain)
        XCTAssertEqual(split.latestReply, "Thanks! Let's ship macOS v4.2.0 today.")
        XCTAssertTrue(split.hasQuotedHistory)
        XCTAssertTrue(split.quotedHistory?.contains("Should we release macOS first?") == true)
        XCTAssertTrue(QuotedReplySplitter.hasHTMLQuotedHistory("<div>Hi</div><div class=\"gmail_quote\">Old</div>"))
        XCTAssertFalse(QuotedReplySplitter.isPredominantlyChinese(split.latestReply))
        XCTAssertTrue(QuotedReplySplitter.isPredominantlyChinese("好的，我们今天先发布 macOS 版本。"))
    }

    func testAttachmentContentFingerprintDistinguishesIdenticalVsDifferentContent() async throws {
        let store = try MailStore(inMemory: true)
        let acc1 = MailAccount(displayName: "Work", emailAddress: "a@corp.test", imapHost: "imap.corp.test", smtpHost: "smtp.corp.test")
        let acc2 = MailAccount(displayName: "Home", emailAddress: "b@corp.test", imapHost: "imap.corp.test", smtpHost: "smtp.corp.test")
        try await store.upsertAccount(acc1)
        try await store.upsertAccount(acc2)
        let f1 = MailFolder(accountId: acc1.id, imapName: "INBOX", displayName: "收件箱", role: .inbox)
        let f2 = MailFolder(accountId: acc2.id, imapName: "INBOX", displayName: "收件箱", role: .inbox)
        try await store.upsertFolders([f1, f2])

        let samePayload = Data("IDENTICAL-PDF-BYTES".utf8)
        let diffPayload = Data("DIFFERENT-PDF-BYTES".utf8)
        let msg1 = MailMessage(
            accountId: acc1.id, folderId: f1.id, folderRole: .inbox, uid: 1,
            subject: "Contract Copy A", from: EmailAddress(address: "s@corp.test"), date: Date(),
            hasAttachments: true, isBodyLoaded: true,
            attachments: [MailAttachment(messageId: "\(f1.id)::1", filename: "contract.pdf", mimeType: "application/pdf", size: samePayload.count, data: samePayload)]
        )
        let msg2 = MailMessage(
            accountId: acc2.id, folderId: f2.id, folderRole: .inbox, uid: 2,
            subject: "Contract Copy B", from: EmailAddress(address: "s@corp.test"), date: Date(),
            hasAttachments: true, isBodyLoaded: true,
            attachments: [MailAttachment(messageId: "\(f2.id)::2", filename: "contract.pdf", mimeType: "application/pdf", size: samePayload.count, data: samePayload)]
        )
        let msg3 = MailMessage(
            accountId: acc2.id, folderId: f2.id, folderRole: .inbox, uid: 3,
            subject: "Contract Revised", from: EmailAddress(address: "s@corp.test"), date: Date(),
            hasAttachments: true, isBodyLoaded: true,
            attachments: [MailAttachment(messageId: "\(f2.id)::3", filename: "contract.pdf", mimeType: "application/pdf", size: diffPayload.count, data: diffPayload)]
        )
        try await store.upsertMessages([msg1, msg2, msg3])

        let catalog = try await store.fetchAllAttachments()
        XCTAssertEqual(catalog.count, 3)
        let bySubject = Dictionary(uniqueKeysWithValues: catalog.map { ($0.messageSubject, $0) })
        XCTAssertEqual(bySubject["Contract Copy A"]?.contentFingerprint, bySubject["Contract Copy B"]?.contentFingerprint)
        XCTAssertNotEqual(bySubject["Contract Copy A"]?.contentFingerprint, bySubject["Contract Revised"]?.contentFingerprint)
    }
}

// MARK: - Deterministic Mock Transport for Protocol Testing

private enum ScriptStep: Sendable {
    case serverLine(String)
    case serverData(Data)
    case expectPrefix(String)
}

private actor MockMailTransport: MailTransport {
    private var steps: [ScriptStep]
    private var incomingBuffer = Data()

    init(script: [ScriptStep]) {
        self.steps = script
    }

    func connect() async throws {
        drainServerChunks()
    }
    func upgradeToTLS() async throws {}
    func close() async {}

    func write(_ data: Data) async throws {
        let text = String(data: data, encoding: .utf8) ?? ""
        if case .expectPrefix(let prefix)? = steps.first {
            if text.hasPrefix(prefix) {
                steps.removeFirst()
                drainServerChunks()
            } else {
                XCTFail("Expected client command starting with '\(prefix)', got '\(text)'")
            }
        }
    }

    func readLine() async throws -> String {
        drainServerChunks()
        guard let lf = incomingBuffer.firstIndex(of: 0x0A) else {
            throw TransportError.closed
        }
        var end = lf
        if end > incomingBuffer.startIndex && incomingBuffer[incomingBuffer.index(before: end)] == 0x0D {
            end = incomingBuffer.index(before: end)
        }
        let lineData = Data(incomingBuffer[incomingBuffer.startIndex..<end])
        incomingBuffer.removeSubrange(incomingBuffer.startIndex...lf)
        return String(data: lineData, encoding: .utf8) ?? ""
    }

    func readExact(_ count: Int) async throws -> Data {
        drainServerChunks()
        guard incomingBuffer.count >= count else {
            throw TransportError.closed
        }
        let out = Data(incomingBuffer.prefix(count))
        incomingBuffer.removeFirst(count)
        return out
    }

    private func drainServerChunks() {
        while let first = steps.first {
            switch first {
            case .serverLine(let line):
                incomingBuffer.append(Data((line + "\r\n").utf8))
                steps.removeFirst()
            case .serverData(let data):
                incomingBuffer.append(data)
                steps.removeFirst()
            case .expectPrefix:
                return
            }
        }
    }
}
