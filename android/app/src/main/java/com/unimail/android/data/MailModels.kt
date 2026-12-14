package com.unimail.android.data

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.time.Instant
import java.time.LocalDate
import java.time.OffsetDateTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

val UniMailJson = Json {
    ignoreUnknownKeys = true
    isLenient = true
    encodeDefaults = true
    coerceInputValues = true
    explicitNulls = false
}

@Serializable
data class BootstrapCounts(
    val inboxUnread: Int = 0,
    val starred: Int = 0,
    val todos: Int = 0,
    val attachments: Int = 0,
    val accounts: Int = 0,
    val messages: Int = 0,
    val scheduledSends: Int = 0,
)

@Serializable
data class BootstrapPayload(
    val version: String = "4.2.0",
    val build: Int = 48,
    val accounts: List<MailAccount> = emptyList(),
    val disambiguatedLabels: Map<String, String> = emptyMap(),
    val preferredSignOffNames: Map<String, String> = emptyMap(),
    val formattedSenderIdentities: Map<String, String> = emptyMap(),
    val folders: List<MailFolder> = emptyList(),
    val foldersByAccount: Map<String, List<MailFolder>> = emptyMap(),
    val counts: BootstrapCounts = BootstrapCounts(),
    val rules: List<MailRule> = emptyList(),
    val templates: List<MailTemplate> = emptyList(),
    val contacts: List<ContactSummary> = emptyList(),
    val savedSearches: List<SavedSearch> = emptyList(),
    val scheduledSends: List<ScheduledSend> = emptyList(),
    val preferences: AppPreferences = AppPreferences(),
    val presets: List<ProviderPreset> = emptyList(),
    val storageStatus: StorageStatus = StorageStatus(),
    val undoLabel: String = "",
)

@Serializable
data class EmailAddress(
    val name: String = "",
    val address: String = "",
) {
    fun displayName(): String = name.trim().ifEmpty { address.trim() }

    fun formatted(): String {
        val n = name.trim()
        val a = address.trim()
        if (n.isEmpty() || n.equals(a, ignoreCase = true)) return a
        return "$n <$a>"
    }

    fun initials(): String {
        val src = name.trim().ifEmpty { address.trim() }
        if (src.isEmpty()) return "?"
        val first = src.first()
        if (first.code > 127) return first.toString()
        val parts = src.split(Regex("[\\s._@-]+")).filter { it.isNotEmpty() }
        return if (parts.size >= 2) {
            "${parts[0].first().uppercaseChar()}${parts[1].first().uppercaseChar()}"
        } else {
            first.uppercaseChar().toString()
        }
    }
}

@Serializable
data class MailAccount(
    val id: String = "",
    val displayName: String = "",
    val emailAddress: String = "",
    val providerId: String = "custom",
    val imapHost: String = "",
    val imapPort: Int = 993,
    val imapSecurity: String = "implicitTLS",
    val smtpHost: String = "",
    val smtpPort: Int = 465,
    val smtpSecurity: String = "implicitTLS",
    val authMethod: String = "password",
    val oauthProvider: String = "",
    val oauthClientId: String = "",
    val requiresIMAPID: Boolean = false,
    val signature: String = "",
    val color: String = "blue",
    val isEnabled: Boolean = true,
    val isDemo: Boolean = false,
    val lastSyncDate: String? = null,
    val lastError: String = "",
) {
    fun emailLocalPart(): String {
        val trimmed = emailAddress.trim()
        val at = trimmed.indexOf('@')
        return if (at > 0) trimmed.substring(0, at) else trimmed
    }

    fun preferredSignOffName(): String {
        val trimmed = displayName.trim()
        if (trimmed.isNotEmpty() && !trimmed.contains("@")) return trimmed
        return emailLocalPart()
    }

    fun formattedSenderIdentity(): String {
        val n = displayName.trim()
        val a = emailAddress.trim()
        if (n.isEmpty() || n.equals(a, ignoreCase = true)) return a
        return "$n <$a>"
    }
}

@Serializable
data class MailFolder(
    val id: String = "",
    val accountId: String = "",
    val imapName: String = "",
    val displayName: String = "",
    val role: String = "custom",
    val unreadCount: Int = 0,
    val totalCount: Int = 0,
)

@Serializable
data class MailAttachment(
    val id: String = "",
    val messageId: String = "",
    val filename: String = "",
    val mimeType: String = "application/octet-stream",
    val size: Int = 0,
    val contentId: String = "",
    val isInline: Boolean = false,
    val dataBase64: String = "",
)

@Serializable
data class OutgoingAttachment(
    val filename: String = "",
    val mimeType: String = "application/octet-stream",
    val dataBase64: String = "",
    val contentId: String = "",
    val isInline: Boolean = false,
)

@Serializable
data class SmartHighlight(
    val id: String = "",
    val kind: String = "", // otp | tracking | ticket | receipt | amount
    val label: String = "",
    val copyValue: String = "",
    val isSearchable: Boolean = false,
)

@Serializable
data class CalendarInviteInfo(
    val summary: String = "",
    val startDate: String? = null,
    val endDate: String? = null,
    val isAllDay: Boolean = false,
    val location: String = "",
    val organizer: String = "",
    val rawIcs: String = "",
)

@Serializable
data class UnsubscribeTarget(
    val url: String = "",
    val isMailto: Boolean = false,
    val hostDisplay: String = "",
)

@Serializable
data class SplitReplyContent(
    val latestReply: String = "",
    val quotedHistory: String = "",
    val hasQuotedHistory: Boolean = false,
)

@Serializable
data class MailMessage(
    val id: String = "",
    val accountId: String = "",
    val folderId: String = "",
    val folderRole: String = "inbox",
    val uid: Long = 0,
    val messageIdHeader: String = "",
    val inReplyTo: String = "",
    val references: String = "",
    val subject: String = "",
    val from: EmailAddress = EmailAddress(),
    val to: List<EmailAddress> = emptyList(),
    val cc: List<EmailAddress> = emptyList(),
    val bcc: List<EmailAddress> = emptyList(),
    val date: String = "",
    val snippet: String = "",
    val textBody: String = "",
    val htmlBody: String = "",
    val isRead: Boolean = false,
    val isStarred: Boolean = false,
    val hasAttachments: Boolean = false,
    val isBodyLoaded: Boolean = false,
    val size: Int = 0,
    val label: String = "",
    val note: String = "",
    val snoozeUntil: String? = null,
    val attachments: List<MailAttachment> = emptyList(),
    val highlights: List<SmartHighlight> = emptyList(),
    val threadCount: Int = 1,
)

@Serializable
data class QueryMessagesRequest(
    val view: String = "unifiedInbox",
    val accountId: String = "",
    val folderId: String = "",
    val quickFilter: String = "all",
    val searchQuery: String = "",
    val sortOrder: String = "newest",
    val limit: Int = 500,
)

@Serializable
data class QueryMessagesResponse(
    val messages: List<MailMessage> = emptyList(),
    val total: Int = 0,
)

@Serializable
data class MessageDetailResult(
    val message: MailMessage = MailMessage(),
    val preparedHtml: String = "",
    val blockedTrackerCount: Int = 0,
    val blockedTrackerDomains: List<String> = emptyList(),
    val blockedRemoteImageCount: Int = 0,
    val smartHighlights: List<SmartHighlight> = emptyList(),
    val calendarInvite: CalendarInviteInfo? = null,
    val unsubscribeTarget: UnsubscribeTarget? = null,
    val unsubscribeUrl: String = "",
    val splitReply: SplitReplyContent = SplitReplyContent(),
    val hasQuotedHistory: Boolean = false,
    val isPredominantlyChinese: Boolean = false,
    val sameSubjectCount: Int = 0,
    val sameSenderCount: Int = 0,
)

@Serializable
data class CorrespondenceResult(
    val threadMessages: List<MailMessage> = emptyList(),
    val correspondenceMessages: List<MailMessage> = emptyList(),
)

@Serializable
data class QuotedBuildResult(
    val quotedHtml: String = "",
    val quotedPlain: String = "",
    val inlineAttachments: List<OutgoingAttachment> = emptyList(),
    val fileAttachments: List<OutgoingAttachment> = emptyList(),
)

@Serializable
data class MailRule(
    val id: String = "",
    val name: String = "",
    val isEnabled: Boolean = true,
    val accountId: String = "",
    val matchField: String = "any", // any | from | subject | body
    val matchMode: String = "any",  // any | all
    val matchKeyword: String = "",
    val action: String = "archive", // mark_read | star | archive | move_to_folder | delete
    val targetFolderId: String = "",
    val createdAt: String? = null,
)

@Serializable
data class RulePreviewResult(
    val matchCount: Int = 0,
    val matchMode: String = "any",
    val keywords: List<String> = emptyList(),
    val matchedAccountIds: List<String> = emptyList(),
    val sampleMessages: List<MailMessage> = emptyList(),
)

@Serializable
data class AttachmentCatalogItem(
    val id: String = "",
    val messageId: String = "",
    val accountId: String = "",
    val filename: String = "",
    val mimeType: String = "",
    val size: Int = 0,
    val category: String = "",
    val messageSubject: String = "",
    val senderName: String = "",
    val senderAddress: String = "",
    val messageDate: String = "",
    val contentFingerprint: String = "",
)

@Serializable
data class AttachmentCatalogResult(
    val items: List<AttachmentCatalogItem> = emptyList(),
    val totalCachedInScope: Int = 0,
)

@Serializable
data class MailTemplate(
    val id: String = "",
    val name: String = "",
    val category: String = "自定义",
    val subject: String = "",
    val body: String = "",
    val isBuiltIn: Boolean = false,
    val defaultAccountId: String = "",
    val defaultSenderName: String = "",
    val placeholders: List<String> = emptyList(),
    val sampleSubject: String = "",
    val sampleBody: String = "",
    val createdAt: String? = null,
    val updatedAt: String? = null,
)

@Serializable
data class ContactSummary(
    val id: String = "",
    val address: String = "",
    val name: String = "",
    val groupName: String = "默认分组",
    val note: String = "",
    val messageCount: Int = 0,
    val lastMessageAt: String? = null,
    val accountIds: List<String> = emptyList(),
    val isVip: Boolean = false,
    val isSaved: Boolean = false,
)

@Serializable
data class SaveContactRequest(
    val id: String = "",
    val address: String = "",
    val name: String = "",
    val groupName: String = "默认分组",
    val note: String = "",
    val isVip: Boolean = false,
)

@Serializable
data class SavedSearch(
    val id: String = "",
    val name: String = "",
    val query: String = "",
    val icon: String = "search",
    val createdAt: String? = null,
)

@Serializable
data class SendEmailRequest(
    val accountId: String = "",
    val to: List<EmailAddress> = emptyList(),
    val cc: List<EmailAddress> = emptyList(),
    val bcc: List<EmailAddress> = emptyList(),
    val subject: String = "",
    val textBody: String = "",
    val htmlBody: String = "",
    val inReplyTo: String = "",
    val references: String = "",
    val attachments: List<OutgoingAttachment> = emptyList(),
    val draftMessageId: String = "",
)

@Serializable
data class ScheduledSend(
    val id: String = "",
    val accountId: String = "",
    val scheduledAt: String = "",
    val subject: String = "",
    val recipientSummary: String = "",
    val request: SendEmailRequest = SendEmailRequest(),
    val existingDraftId: String = "",
    val createdAt: String? = null,
)

@Serializable
data class ScheduleSendRequest(
    val id: String = "",
    val accountId: String = "",
    val scheduledAtIso: String = "",
    val scheduledAtUnix: Long = 0,
    val request: SendEmailRequest = SendEmailRequest(),
    val existingDraftId: String = "",
)

@Serializable
data class AppPreferences(
    val language: String = "system",
    val appearance: String = "system",
    val visualVibe: String = "swiss",
    val listDensity: String = "comfortable",
    val listPreviewLines: Int = 1,
    val listTitleFirst: String = "sender",
    val listDateGrouping: Boolean = true,
    val listConversationFold: Boolean = false,
    val showListAvatars: Boolean = true,
    val showListHighlights: Boolean = true,
    val showAccountBadges: Boolean = true,
    val autoMarkReadDelay: Int = 2,
    val autoSyncInterval: Int = 3,
    val undoSendDelay: Int = 5,
    val blockTrackers: Boolean = true,
    val blockRemoteImages: Boolean = false,
    val closeToTray: Boolean = false,
    val autoStart: Boolean = false,
    val lockOnLaunch: Boolean = false,
    val privacyPinHash: String = "",
)

@Serializable
data class ProviderPreset(
    val id: String = "",
    val name: String = "",
    val shortBadge: String = "",
    val domains: List<String> = emptyList(),
    val imapHost: String = "",
    val imapPort: Int = 993,
    val imapSecurity: String = "implicitTLS",
    val smtpHost: String = "",
    val smtpPort: Int = 465,
    val smtpSecurity: String = "implicitTLS",
    val requiresIMAPID: Boolean = false,
    val requiresAppPassword: Boolean = false,
    val supportsOAuth: Boolean = false,
    val defaultColor: String = "blue",
    val authGuideTitle: String = "",
    val authGuideSteps: List<String> = emptyList(),
    val notes: String = "",
)

@Serializable
data class StorageStatus(
    val activeDir: String = "",
    val defaultDir: String = "",
    val databaseSizeKB: Long = 0,
    val messageCount: Int = 0,
    val accountCount: Int = 0,
    val attachmentCount: Int = 0,
    val backups: List<String> = emptyList(),
)

@Serializable
data class CompactResult(
    val beforeBytes: Long = 0,
    val afterBytes: Long = 0,
    val savedBytes: Long = 0,
)

@Serializable
data class OAuthTokenBundle(
    val accessToken: String = "",
    val refreshToken: String = "",
    val expiresAt: String? = null,
    val scope: String = "",
    val tokenType: String = "",
    val clientId: String = "",
    val clientSecret: String = "",
    val providerId: String = "",
    val email: String = "",
)

@Serializable
data class TestConnectionRequest(
    val account: MailAccount,
    val password: String = "",
    val oauthAccessToken: String = "",
)

@Serializable
data class SaveAccountRequest(
    val account: MailAccount,
    val password: String = "",
    val oauthBundle: OAuthTokenBundle? = null,
)

@Serializable
data class BatchActionRequest(
    val messageIds: List<String>,
    val action: String, // read | unread | star | unstar | archive | delete | move
    val targetFolderId: String = "",
    val targetRole: String = "",
)

// --- Template & Compose Helper Logic (#05, #07, #08) ---

private val TemplatePlaceholderRegex = Regex("""\{\{\s*([^{}\r\n]+?)\s*\}\}""")

fun extractTemplatePlaceholders(vararg texts: String): List<String> {
    val ordered = mutableListOf<String>()
    val seen = mutableSetOf<String>()
    for (text in texts) {
        TemplatePlaceholderRegex.findAll(text).forEach { match ->
            val key = match.groupValues.getOrNull(1)?.trim().orEmpty()
            if (key.isNotEmpty() && seen.add(key)) {
                ordered.add(key)
            }
        }
    }
    return ordered
}

fun applyTemplateVariables(vars: Map<String, String>, text: String): String {
    if (vars.isEmpty() || !text.contains("{{")) return text
    return TemplatePlaceholderRegex.replace(text) { match ->
        val key = match.groupValues.getOrNull(1)?.trim().orEmpty()
        val replacement = vars[key]
        if (!replacement.isNullOrEmpty()) replacement else match.value
    }
}

/**
 * Snapshot used to determine whether the user actually modified a compose form (#07).
 * Closing an unedited template or blank compose exits immediately without prompting to save a draft.
 */
data class ComposeDraftSnapshot(
    val accountId: String = "",
    val toText: String = "",
    val ccText: String = "",
    val bccText: String = "",
    val subject: String = "",
    val body: String = "",
    val attachmentCount: Int = 0,
    val priority: String = "normal",
    val requestReadReceipt: Boolean = false,
) {
    fun hasChangesComparedTo(initial: ComposeDraftSnapshot): Boolean {
        return accountId != initial.accountId ||
            toText.trim() != initial.toText.trim() ||
            ccText.trim() != initial.ccText.trim() ||
            bccText.trim() != initial.bccText.trim() ||
            subject.trim() != initial.subject.trim() ||
            body.trim() != initial.body.trim() ||
            attachmentCount != initial.attachmentCount ||
            priority != initial.priority ||
            requestReadReceipt != initial.requestReadReceipt
    }
}

fun parseRecipients(raw: String): List<EmailAddress> {
    if (raw.isBlank()) return emptyList()
    return raw.split(",", ";", "，", "；", "\n")
        .map { it.trim() }
        .filter { it.isNotEmpty() }
        .mapNotNull { token ->
            val angleStart = token.indexOf('<')
            val angleEnd = token.indexOf('>')
            if (angleStart >= 0 && angleEnd > angleStart) {
                val name = token.substring(0, angleStart).trim().trim('"')
                val addr = token.substring(angleStart + 1, angleEnd).trim()
                if (addr.contains("@")) EmailAddress(name = name, address = addr) else null
            } else if (token.contains("@")) {
                EmailAddress(name = "", address = token)
            } else {
                null
            }
        }
}

fun formatByteSize(bytes: Long): String {
    if (bytes < 1024L) return "$bytes B"
    val kb = bytes / 1024.0
    if (kb < 1024.0) return String.format(Locale.US, "%.1f KB", kb)
    val mb = kb / 1024.0
    return String.format(Locale.US, "%.1f MB", mb)
}

fun formatByteSize(bytes: Int): String = formatByteSize(bytes.toLong())

fun parseIsoInstant(iso: String?): Instant? {
    if (iso.isNullOrBlank()) return null
    return try {
        OffsetDateTime.parse(iso).toInstant()
    } catch (_: Exception) {
        try {
            Instant.parse(iso)
        } catch (_: Exception) {
            null
        }
    }
}

fun formatMessageDateShort(iso: String?): String {
    val instant = parseIsoInstant(iso) ?: return ""
    val zone = ZoneId.systemDefault()
    val zdt = instant.atZone(zone)
    val today = LocalDate.now(zone)
    val msgDate = zdt.toLocalDate()
    return when {
        msgDate == today -> zdt.format(DateTimeFormatter.ofPattern("HH:mm"))
        msgDate == today.minusDays(1) -> "昨天"
        msgDate.year == today.year -> zdt.format(DateTimeFormatter.ofPattern("M/d"))
        else -> zdt.format(DateTimeFormatter.ofPattern("yyyy/M/d"))
    }
}

fun formatMessageDateFull(iso: String?): String {
    val instant = parseIsoInstant(iso) ?: return iso.orEmpty()
    val zdt = instant.atZone(ZoneId.systemDefault())
    return zdt.format(DateTimeFormatter.ofPattern("yyyy年M月d日 HH:mm"))
}
