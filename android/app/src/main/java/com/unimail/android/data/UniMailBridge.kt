package com.unimail.android.data

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.withContext
import kotlinx.serialization.encodeToString
import unimailmobile.Engine
import unimailmobile.EventListener
import unimailmobile.OAuthOpener
import unimailmobile.Unimailmobile
import java.io.Closeable

data class EngineEvent(
    val type: String,
    val payloadJson: String,
)

/**
 * Thread-safe coroutine bridge over the gomobile-compiled Go Engine (`unimailmobile.Engine`).
 * All native calls execute on [Dispatchers.IO] so the Android main thread never blocks.
 */
class UniMailBridge private constructor(
    private val engine: Engine,
    private val _events: MutableSharedFlow<EngineEvent>,
) : Closeable {

    val events: SharedFlow<EngineEvent> = _events.asSharedFlow()

    companion object {
        suspend fun open(dataDir: String): UniMailBridge = withContext(Dispatchers.IO) {
            val eventsFlow = MutableSharedFlow<EngineEvent>(extraBufferCapacity = 64)
            val listener = EventListener { eventType, payloadJSON ->
                eventsFlow.tryEmit(EngineEvent(eventType.orEmpty(), payloadJSON.orEmpty()))
            }
            val engine = Unimailmobile.newEngine(dataDir, listener)
            UniMailBridge(engine, eventsFlow)
        }
    }

    override fun close() {
        runCatching { engine.close() }
    }

    suspend fun getBootstrap(): BootstrapPayload = withContext(Dispatchers.IO) {
        val raw = engine.getBootstrapJSON()
        UniMailJson.decodeFromString(raw)
    }

    suspend fun loadDemoWorkspace() = withContext(Dispatchers.IO) {
        engine.loadDemoWorkspace()
    }

    suspend fun exitDemoWorkspace() = withContext(Dispatchers.IO) {
        engine.exitDemoWorkspace()
    }

    suspend fun detectProvider(email: String): ProviderPreset = withContext(Dispatchers.IO) {
        val raw = engine.detectProviderJSON(email)
        UniMailJson.decodeFromString(raw)
    }

    suspend fun startOAuthLogin(
        providerId: String,
        customClientId: String = "",
        customClientSecret: String = "",
        onOpenUrl: (String) -> Unit,
    ): OAuthTokenBundle = withContext(Dispatchers.IO) {
        val opener = OAuthOpener { rawURL ->
            if (!rawURL.isNullOrBlank()) {
                onOpenUrl(rawURL)
            }
        }
        val raw = engine.startOAuthLoginJSON(providerId, customClientId, customClientSecret, opener)
        UniMailJson.decodeFromString(raw)
    }

    suspend fun testAccountConnection(request: TestConnectionRequest) = withContext(Dispatchers.IO) {
        val payload = UniMailJson.encodeToString(request)
        engine.testAccountConnection(payload)
    }

    suspend fun saveAccount(request: SaveAccountRequest): MailAccount = withContext(Dispatchers.IO) {
        val payload = UniMailJson.encodeToString(request)
        val raw = engine.saveAccountJSON(payload)
        UniMailJson.decodeFromString(raw)
    }

    suspend fun updateAccountMeta(
        accountId: String,
        displayName: String,
        color: String,
        signature: String,
    ) = withContext(Dispatchers.IO) {
        engine.updateAccountMeta(accountId, displayName, color, signature)
    }

    suspend fun deleteAccount(accountId: String) = withContext(Dispatchers.IO) {
        engine.deleteAccount(accountId)
    }

    suspend fun syncAllAccounts(): Int = withContext(Dispatchers.IO) {
        engine.syncAllAccounts().toInt()
    }

    suspend fun syncAccount(accountId: String): Int = withContext(Dispatchers.IO) {
        engine.syncAccount(accountId).toInt()
    }

    suspend fun syncFolder(accountId: String, folderId: String): Int = withContext(Dispatchers.IO) {
        engine.syncFolder(accountId, folderId).toInt()
    }

    suspend fun loadOlderMessages(accountId: String, folderId: String): Int = withContext(Dispatchers.IO) {
        engine.loadOlderMessages(accountId, folderId).toInt()
    }

    suspend fun createFolder(accountId: String, name: String): MailFolder = withContext(Dispatchers.IO) {
        val raw = engine.createFolderJSON(accountId, name)
        UniMailJson.decodeFromString(raw)
    }

    suspend fun renameFolder(accountId: String, folderId: String, newName: String) = withContext(Dispatchers.IO) {
        engine.renameFolder(accountId, folderId, newName)
    }

    suspend fun deleteFolder(accountId: String, folderId: String) = withContext(Dispatchers.IO) {
        engine.deleteFolder(accountId, folderId)
    }

    suspend fun emptyTrash(accountId: String): Int = withContext(Dispatchers.IO) {
        engine.emptyTrash(accountId).toInt()
    }

    suspend fun markAllRead(view: String, accountId: String, folderId: String): Int = withContext(Dispatchers.IO) {
        engine.markAllRead(view, accountId, folderId).toInt()
    }

    suspend fun queryMessages(request: QueryMessagesRequest): QueryMessagesResponse = withContext(Dispatchers.IO) {
        val payload = UniMailJson.encodeToString(request)
        val raw = engine.queryMessagesJSON(payload)
        UniMailJson.decodeFromString(raw)
    }

    suspend fun getMessageDetail(
        messageId: String,
        allowRemoteImages: Boolean = false,
    ): MessageDetailResult = withContext(Dispatchers.IO) {
        val raw = engine.getMessageDetailJSON(messageId, allowRemoteImages)
        UniMailJson.decodeFromString(raw)
    }

    suspend fun getCorrespondence(messageId: String): CorrespondenceResult = withContext(Dispatchers.IO) {
        val raw = engine.getCorrespondenceJSON(messageId)
        UniMailJson.decodeFromString(raw)
    }

    suspend fun buildQuotedReply(messageId: String, style: String): QuotedBuildResult = withContext(Dispatchers.IO) {
        val raw = engine.buildQuotedReplyJSON(messageId, style)
        UniMailJson.decodeFromString(raw)
    }

    suspend fun toggleRead(messageId: String, isRead: Boolean) = withContext(Dispatchers.IO) {
        engine.toggleRead(messageId, isRead)
    }

    suspend fun toggleStar(messageId: String, isStarred: Boolean) = withContext(Dispatchers.IO) {
        engine.toggleStar(messageId, isStarred)
    }

    suspend fun archiveMessage(messageId: String) = withContext(Dispatchers.IO) {
        engine.archiveMessage(messageId)
    }

    suspend fun deleteMessage(messageId: String) = withContext(Dispatchers.IO) {
        engine.deleteMessage(messageId)
    }

    suspend fun moveMessage(messageId: String, targetFolderId: String, targetRole: String) = withContext(Dispatchers.IO) {
        engine.moveMessage(messageId, targetFolderId, targetRole)
    }

    suspend fun batchAction(request: BatchActionRequest): Int = withContext(Dispatchers.IO) {
        val payload = UniMailJson.encodeToString(request)
        engine.batchAction(payload).toInt()
    }

    suspend fun undoLastAction(): String = withContext(Dispatchers.IO) {
        engine.undoLastAction().orEmpty()
    }

    suspend fun updateMessageMeta(
        messageId: String,
        label: String,
        note: String,
        snoozeIso: String,
    ) = withContext(Dispatchers.IO) {
        engine.updateMessageMeta(messageId, label, note, snoozeIso)
    }

    suspend fun sendEmail(request: SendEmailRequest) = withContext(Dispatchers.IO) {
        val payload = UniMailJson.encodeToString(request)
        engine.sendEmail(payload)
    }

    suspend fun saveDraft(request: SendEmailRequest): String = withContext(Dispatchers.IO) {
        val payload = UniMailJson.encodeToString(request)
        engine.saveDraft(payload).orEmpty()
    }

    suspend fun blockSender(messageId: String, entireDomain: Boolean) = withContext(Dispatchers.IO) {
        engine.blockSender(messageId, entireDomain)
    }

    suspend fun getRules(): List<MailRule> = withContext(Dispatchers.IO) {
        val raw = engine.getRulesJSON()
        UniMailJson.decodeFromString(raw)
    }

    suspend fun previewRule(rule: MailRule): RulePreviewResult = withContext(Dispatchers.IO) {
        val normalized = rule.copy(createdAt = rule.createdAt?.takeIf { it.isNotBlank() })
        val payload = UniMailJson.encodeToString(normalized)
        val raw = engine.previewRuleJSON(payload)
        UniMailJson.decodeFromString(raw)
    }

    suspend fun saveRule(rule: MailRule): MailRule = withContext(Dispatchers.IO) {
        val normalized = rule.copy(createdAt = rule.createdAt?.takeIf { it.isNotBlank() })
        val payload = UniMailJson.encodeToString(normalized)
        val raw = engine.saveRuleJSON(payload)
        UniMailJson.decodeFromString(raw)
    }

    suspend fun deleteRule(id: String) = withContext(Dispatchers.IO) {
        engine.deleteRule(id)
    }

    suspend fun runRulesNow(): Int = withContext(Dispatchers.IO) {
        engine.runRulesNow().toInt()
    }

    suspend fun getAttachments(
        accountId: String = "",
        category: String = "",
        search: String = "",
    ): AttachmentCatalogResult = withContext(Dispatchers.IO) {
        val raw = engine.getAttachmentsJSON(accountId, category, search)
        UniMailJson.decodeFromString(raw)
    }

    suspend fun getAttachmentBytes(attachmentId: String): ByteArray = withContext(Dispatchers.IO) {
        engine.getAttachmentBytes(attachmentId) ?: ByteArray(0)
    }

    suspend fun saveAttachmentToPath(attachmentId: String, destPath: String): String = withContext(Dispatchers.IO) {
        engine.saveAttachmentToPath(attachmentId, destPath).orEmpty()
    }

    suspend fun getTemplates(): List<MailTemplate> = withContext(Dispatchers.IO) {
        val raw = engine.getTemplatesJSON()
        UniMailJson.decodeFromString(raw)
    }

    suspend fun saveTemplate(template: MailTemplate): MailTemplate = withContext(Dispatchers.IO) {
        val normalized = template.copy(
            createdAt = template.createdAt?.takeIf { it.isNotBlank() },
            updatedAt = template.updatedAt?.takeIf { it.isNotBlank() },
        )
        val payload = UniMailJson.encodeToString(normalized)
        val raw = engine.saveTemplateJSON(payload)
        UniMailJson.decodeFromString(raw)
    }

    suspend fun deleteTemplate(id: String) = withContext(Dispatchers.IO) {
        engine.deleteTemplate(id)
    }

    suspend fun getContacts(): List<ContactSummary> = withContext(Dispatchers.IO) {
        val raw = engine.getContactsJSON()
        UniMailJson.decodeFromString(raw)
    }

    suspend fun saveContact(request: SaveContactRequest): ContactSummary = withContext(Dispatchers.IO) {
        val payload = UniMailJson.encodeToString(request)
        val raw = engine.saveContactJSON(payload)
        UniMailJson.decodeFromString(raw)
    }

    suspend fun deleteContact(id: String) = withContext(Dispatchers.IO) {
        engine.deleteContact(id)
    }

    suspend fun toggleVipContact(address: String): Boolean = withContext(Dispatchers.IO) {
        engine.toggleVIPContact(address)
    }

    suspend fun exportContactsVCard(): String = withContext(Dispatchers.IO) {
        engine.exportContactsVCard().orEmpty()
    }

    suspend fun getSavedSearches(): List<SavedSearch> = withContext(Dispatchers.IO) {
        val raw = engine.getSavedSearchesJSON()
        UniMailJson.decodeFromString(raw)
    }

    suspend fun saveSearch(name: String, query: String): SavedSearch = withContext(Dispatchers.IO) {
        val raw = engine.saveSearchJSON(name, query)
        UniMailJson.decodeFromString(raw)
    }

    suspend fun deleteSavedSearch(id: String) = withContext(Dispatchers.IO) {
        engine.deleteSavedSearch(id)
    }

    suspend fun getScheduledSends(): List<ScheduledSend> = withContext(Dispatchers.IO) {
        val raw = engine.getScheduledSendsJSON()
        UniMailJson.decodeFromString(raw)
    }

    suspend fun scheduleSend(request: ScheduleSendRequest): ScheduledSend = withContext(Dispatchers.IO) {
        val payload = UniMailJson.encodeToString(request)
        val raw = engine.scheduleSendJSON(payload)
        UniMailJson.decodeFromString(raw)
    }

    suspend fun cancelScheduledSend(id: String) = withContext(Dispatchers.IO) {
        engine.cancelScheduledSend(id)
    }

    suspend fun sendScheduledNow(id: String) = withContext(Dispatchers.IO) {
        engine.sendScheduledNow(id)
    }

    suspend fun getPreferences(): AppPreferences = withContext(Dispatchers.IO) {
        val raw = engine.getPreferencesJSON()
        UniMailJson.decodeFromString(raw)
    }

    suspend fun savePreferences(prefs: AppPreferences) = withContext(Dispatchers.IO) {
        val payload = UniMailJson.encodeToString(prefs)
        engine.savePreferencesJSON(payload)
    }

    suspend fun getStorageStatus(): StorageStatus = withContext(Dispatchers.IO) {
        val raw = engine.getStorageStatusJSON()
        UniMailJson.decodeFromString(raw)
    }

    suspend fun compactDatabase(): CompactResult = withContext(Dispatchers.IO) {
        val raw = engine.compactDatabaseJSON()
        UniMailJson.decodeFromString(raw)
    }
}
