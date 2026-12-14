package com.unimail.android

import com.unimail.android.data.*
import org.junit.Assert.*
import org.junit.Test

class UniMailModelsTest {

    @Test
    fun testBootstrapPayloadDeserializationAndNullCoercion() {
        val json = """
            {
              "version": "4.2.0",
              "build": 48,
              "accounts": [
                {
                  "id": "acc-1",
                  "displayName": "Gmail",
                  "emailAddress": "alice@gmail.com",
                  "providerId": "gmail",
                  "color": "red",
                  "isEnabled": true
                },
                {
                  "id": "acc-2",
                  "displayName": "Gmail",
                  "emailAddress": "work@gmail.com",
                  "providerId": "gmail",
                  "color": "blue",
                  "isEnabled": true
                }
              ],
              "disambiguatedLabels": {
                "acc-1": "Gmail (alice)",
                "acc-2": "Gmail (work)"
              },
              "preferredSignOffNames": {
                "acc-1": "Gmail",
                "acc-2": "Gmail"
              },
              "formattedSenderIdentities": {
                "acc-1": "Gmail <alice@gmail.com>",
                "acc-2": "Gmail <work@gmail.com>"
              },
              "folders": null,
              "counts": {
                "inboxUnread": 12,
                "starred": 3,
                "todos": 2,
                "attachments": 7,
                "accounts": 2,
                "messages": 42,
                "scheduledSends": 1
              },
              "rules": null,
              "templates": [],
              "preferences": {
                "language": "zh-Hans",
                "appearance": "dark",
                "visualVibe": "aurora",
                "listDensity": "comfortable",
                "listPreviewLines": 2,
                "undoSendDelay": 5,
                "blockTrackers": true,
                "lockOnLaunch": true
              },
              "storageStatus": {
                "databaseSizeKB": 512,
                "messageCount": 42,
                "accountCount": 2,
                "attachmentCount": 7,
                "backups": null
              },
              "undoLabel": "撤销归档「季度复盘」"
            }
        """.trimIndent()

        val payload = UniMailJson.decodeFromString<BootstrapPayload>(json)
        assertEquals("4.2.0", payload.version)
        assertEquals(48, payload.build)
        assertEquals(2, payload.accounts.size)
        assertEquals("Gmail (alice)", payload.disambiguatedLabels["acc-1"])
        assertEquals("Gmail (work)", payload.disambiguatedLabels["acc-2"])
        assertEquals(12, payload.counts.inboxUnread)
        assertEquals(7, payload.counts.attachments)
        assertTrue(payload.folders.isEmpty())
        assertTrue(payload.rules.isEmpty())
        assertEquals("aurora", payload.preferences.visualVibe)
        assertTrue(payload.preferences.lockOnLaunch)
        assertEquals(512L, payload.storageStatus.databaseSizeKB)
        assertEquals("撤销归档「季度复盘」", payload.undoLabel)
    }

    @Test
    fun testMessageDetailResultDeserialization() {
        val json = """
            {
              "message": {
                "id": "msg-1",
                "accountId": "acc-1",
                "subject": "订单确认与物流单号",
                "from": {"name": "顺丰速运", "address": "notify@sf-express.com"},
                "to": [{"name": "Alice", "address": "alice@gmail.com"}],
                "date": "2026-12-14T02:30:00Z",
                "snippet": "您的包裹已发出，运单号 SF1234567890",
                "isRead": false,
                "isStarred": true,
                "hasAttachments": true
              },
              "preparedHtml": "<p>最新回复内容</p><div class='gmail_quote'>历史引用</div>",
              "blockedTrackerCount": 2,
              "blockedTrackerDomains": ["track.example.com", "pixel.mailer.io"],
              "blockedRemoteImageCount": 3,
              "smartHighlights": [
                {
                  "id": "hl-1",
                  "kind": "tracking",
                  "label": "快递单号",
                  "copyValue": "SF1234567890",
                  "isSearchable": true
                }
              ],
              "calendarInvite": {
                "summary": "产品评审会",
                "startDate": "2026-12-15T10:00:00Z",
                "location": "会议室 A"
              },
              "unsubscribeTarget": {
                "url": "https://example.com/unsub",
                "isMailto": false,
                "hostDisplay": "example.com"
              },
              "splitReply": {
                "latestReply": "最新回复内容",
                "quotedHistory": "On Mon, Bob wrote:\n> 历史引用",
                "hasQuotedHistory": true
              },
              "hasQuotedHistory": true,
              "isPredominantlyChinese": true,
              "sameSubjectCount": 4,
              "sameSenderCount": 9
            }
        """.trimIndent()

        val detail = UniMailJson.decodeFromString<MessageDetailResult>(json)
        assertEquals("msg-1", detail.message.id)
        assertEquals(2, detail.blockedTrackerCount)
        assertEquals(3, detail.blockedRemoteImageCount)
        assertEquals(1, detail.smartHighlights.size)
        assertEquals("SF1234567890", detail.smartHighlights.first().copyValue)
        assertTrue(detail.smartHighlights.first().isSearchable)
        assertEquals("产品评审会", detail.calendarInvite?.summary)
        assertEquals("example.com", detail.unsubscribeTarget?.hostDisplay)
        assertEquals("最新回复内容", detail.splitReply.latestReply)
        assertTrue(detail.hasQuotedHistory)
        assertEquals(4, detail.sameSubjectCount)
        assertEquals(9, detail.sameSenderCount)
    }

    @Test
    fun testRulePreviewResultDeserialization() {
        val json = """
            {
              "matchCount": 3,
              "matchMode": "all",
              "keywords": ["发票", "报销"],
              "matchedAccountIds": ["acc-1", "acc-2"],
              "sampleMessages": [
                {
                  "id": "m-10",
                  "accountId": "acc-1",
                  "subject": "12月差旅发票与报销单",
                  "from": {"name": "财务部", "address": "finance@corp.com"}
                }
              ]
            }
        """.trimIndent()

        val preview = UniMailJson.decodeFromString<RulePreviewResult>(json)
        assertEquals(3, preview.matchCount)
        assertEquals("all", preview.matchMode)
        assertEquals(listOf("发票", "报销"), preview.keywords)
        assertEquals(listOf("acc-1", "acc-2"), preview.matchedAccountIds)
        assertEquals(1, preview.sampleMessages.size)
        assertEquals("12月差旅发票与报销单", preview.sampleMessages.first().subject)
    }

    @Test
    fun testAttachmentCatalogResultDeserialization() {
        val json = """
            {
              "items": [
                {
                  "id": "att-1",
                  "messageId": "msg-1",
                  "accountId": "acc-1",
                  "filename": "Q4-Report.pdf",
                  "mimeType": "application/pdf",
                  "size": 245760,
                  "category": "文档",
                  "messageSubject": "Q4 复盘材料",
                  "senderName": "李明",
                  "senderAddress": "liming@corp.com",
                  "messageDate": "2026-12-10T08:00:00Z",
                  "contentFingerprint": "a1b2c3d4e5f6"
                }
              ],
              "totalCachedInScope": 5
            }
        """.trimIndent()

        val catalog = UniMailJson.decodeFromString<AttachmentCatalogResult>(json)
        assertEquals(5, catalog.totalCachedInScope)
        assertEquals(1, catalog.items.size)
        assertEquals("a1b2c3d4e5f6", catalog.items.first().contentFingerprint)
        assertEquals("文档", catalog.items.first().category)
    }

    @Test
    fun testTemplatePlaceholderExtractionAndReplacement() {
        val subject = "关于 {{项目名}} 的进展同步（{{日期}}）"
        val body = "您好 {{客户姓名}}，\n请查阅 {{项目名}} 最新计划。\n此致\n{{发件人}}"

        val keys = extractTemplatePlaceholders(subject, body)
        assertEquals(listOf("项目名", "日期", "客户姓名", "发件人"), keys)

        val vars = mapOf(
            "项目名" to "UniMail Android",
            "客户姓名" to "张总",
            "日期" to "",
        )
        val renderedSubject = applyTemplateVariables(vars, subject)
        val renderedBody = applyTemplateVariables(vars, body)

        assertEquals("关于 UniMail Android 的进展同步（{{日期}}）", renderedSubject)
        assertTrue(renderedBody.contains("您好 张总"))
        assertTrue(renderedBody.contains("请查阅 UniMail Android 最新计划"))
        assertEquals(listOf("日期", "发件人"), extractTemplatePlaceholders(renderedSubject, renderedBody))
    }

    @Test
    fun testComposeSnapshotDiffGuardAndSenderIdentity() {
        val initial = ComposeDraftSnapshot(
            accountId = "acc-1",
            toText = "",
            subject = "会议纪要 - {{日期}}",
            body = "各位好，以下是本次会议纪要。",
        )
        val unedited = initial.copy(subject = "  会议纪要 - {{日期}}  ")
        assertFalse(unedited.hasChangesComparedTo(initial))

        val edited = initial.copy(body = "各位好，以下是本次会议纪要。\n1. 完成 Android 原生端构建。")
        assertTrue(edited.hasChangesComparedTo(initial))

        val sameNameAsEmail = MailAccount(displayName = "alex@example.com", emailAddress = "alex@example.com")
        assertEquals("alex@example.com", sameNameAsEmail.formattedSenderIdentity())
        assertEquals("alex", sameNameAsEmail.preferredSignOffName())

        val distinctName = MailAccount(displayName = "Alex Lin", emailAddress = "alex@example.com")
        assertEquals("Alex Lin <alex@example.com>", distinctName.formattedSenderIdentity())
        assertEquals("Alex Lin", distinctName.preferredSignOffName())

        val parsed = parseRecipients("Alice <alice@example.com>, bob@example.com；invalid-token")
        assertEquals(2, parsed.size)
        assertEquals("Alice", parsed[0].name)
        assertEquals("alice@example.com", parsed[0].address)
        assertEquals("bob@example.com", parsed[1].address)
    }

    @Test
    fun testNewRuleAndTemplateOmitEmptyTimestamps() {
        val draftRule = MailRule(name = "GitHub", matchKeyword = "GitHub")
        val ruleJson = UniMailJson.encodeToString(MailRule.serializer(), draftRule)
        assertFalse("Draft rule must not emit empty createdAt for Go time.Time", ruleJson.contains("\"createdAt\""))

        val draftTpl = MailTemplate(name = "Test", subject = "Hello", body = "World")
        val tplJson = UniMailJson.encodeToString(MailTemplate.serializer(), draftTpl)
        assertFalse("Draft template must not emit empty createdAt", tplJson.contains("\"createdAt\""))
        assertFalse("Draft template must not emit empty updatedAt", tplJson.contains("\"updatedAt\""))
    }
}
