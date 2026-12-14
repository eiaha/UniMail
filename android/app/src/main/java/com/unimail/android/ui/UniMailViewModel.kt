package com.unimail.android.ui

import android.app.Application
import android.net.Uri
import android.util.Base64
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.unimail.android.data.*
import com.unimail.android.ui.i18n.AppLang
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File
import java.time.Instant

enum class MainTab { INBOX, TODOS, TOOLS, SETTINGS }
enum class ToolsSection { RULES, ATTACHMENTS, TEMPLATES, CONTACTS, SCHEDULED }

enum class ComposeMode { NEW, REPLY, REPLY_ALL, FORWARD, DRAFT }

data class ComposeLaunchState(
    val mode: ComposeMode = ComposeMode.NEW,
    val accountId: String = "",
    val toText: String = "",
    val ccText: String = "",
    val bccText: String = "",
    val subject: String = "",
    val bodyText: String = "",
    val quotedHtml: String = "",
    val inReplyTo: String = "",
    val references: String = "",
    val draftMessageId: String = "",
    val attachments: List<OutgoingAttachment> = emptyList(),
    val initialTemplate: MailTemplate? = null,
    val prefilledFromMailto: Boolean = false,
)

data class PendingUndoSend(
    val request: SendEmailRequest,
    val subject: String,
    val remainingSeconds: Int,
)

data class AttachmentSearchReturnContext(
    val accountFilter: String,
    val categoryFilter: String,
    val searchText: String,
)

sealed class UiEffect {
    data class OpenCustomTab(val url: String) : UiEffect()
    data class ShareFile(val file: File, val mimeType: String, val chooserTitle: String) : UiEffect()
    data class OpenFile(val file: File, val mimeType: String) : UiEffect()
    data class OpenExternalUrl(val url: String) : UiEffect()
    data class OpenTranslateIntent(val text: String) : UiEffect()
    data class ShowToast(val message: String) : UiEffect()
    data class ShowUndoSnackbar(val message: String) : UiEffect()
}

data class UniMailUiState(
    val isInitializing: Boolean = true,
    val initError: String? = null,
    val isSyncing: Boolean = false,
    val syncStatusText: String = "",
    val bootstrap: BootstrapPayload = BootstrapPayload(),

    // Privacy lock
    val isPrivacyLocked: Boolean = false,

    // Navigation & List State
    val activeTab: MainTab = MainTab.INBOX,
    val activeToolsSection: ToolsSection = ToolsSection.ATTACHMENTS,
    val currentView: String = "unifiedInbox",
    val selectedAccountId: String = "", // "" means all accounts
    val selectedFolderId: String = "",
    val selectedFolderName: String = "",
    val quickFilter: String = "all", // all | unread | starred | attachments
    val searchQuery: String = "",
    val sortOrder: String = "newest", // newest | oldest | unreadFirst | sender | subject
    val messages: List<MailMessage> = emptyList(),
    val isLoadingMessages: Boolean = false,
    val selectedMessageIds: Set<String> = emptySet(),
    val isMultiSelectMode: Boolean = false,

    // Attachment Center return context (#04)
    val attachmentSearchReturnContext: AttachmentSearchReturnContext? = null,

    // Reader & Correspondence (#09, #12, #13)
    val openMessageId: String? = null,
    val messageDetail: MessageDetailResult? = null,
    val isLoadingDetail: Boolean = false,
    val allowRemoteImagesForCurrent: Boolean = false,
    val showCorrespondenceSheet: Boolean = false,
    val correspondenceResult: CorrespondenceResult? = null,
    val correspondenceSearchTerm: String = "",
    val isLoadingCorrespondence: Boolean = false,

    // Compose (#05, #07, #08)
    val composeState: ComposeLaunchState? = null,
    val pendingUndoSend: PendingUndoSend? = null,

    // Add / Edit Account
    val showAddAccountSheet: Boolean = false,
    val editingAccount: MailAccount? = null,
    val detectedPreset: ProviderPreset? = null,
    val oauthBusy: Boolean = false,
    val connectionTestBusy: Boolean = false,
    val connectionTestResult: String? = null,

    // Tools: Attachment Center (#02, #03, #04, #16)
    val attachmentCatalog: AttachmentCatalogResult = AttachmentCatalogResult(),
    val attachmentAccountFilter: String = "",
    val attachmentCategoryFilter: String = "",
    val attachmentSearchQuery: String = "",
    val groupAttachmentsByContent: Boolean = false,
    val isLoadingAttachments: Boolean = false,

    // Tools: Rules Dry-Run Preview (#01)
    val rulePreviewResult: RulePreviewResult? = null,
    val isPreviewingRule: Boolean = false,

    // Storage compact status
    val isCompactingStorage: Boolean = false,
) {
    val lang: AppLang
        get() = AppLang.resolve(bootstrap.preferences.language)

    val hasAccounts: Boolean
        get() = bootstrap.accounts.isNotEmpty()

    val isDemoMode: Boolean
        get() = bootstrap.accounts.any { it.isDemo }

    fun disambiguatedLabel(accountId: String): String {
        bootstrap.disambiguatedLabels[accountId]?.let { if (it.isNotBlank()) return it }
        val acc = bootstrap.accounts.firstOrNull { it.id == accountId } ?: return ""
        return acc.displayName.ifBlank { acc.emailAddress }
    }

    fun formattedSenderIdentity(accountId: String): String {
        bootstrap.formattedSenderIdentities[accountId]?.let { if (it.isNotBlank()) return it }
        val acc = bootstrap.accounts.firstOrNull { it.id == accountId } ?: return ""
        return acc.formattedSenderIdentity()
    }

    fun preferredSignOffName(accountId: String): String {
        bootstrap.preferredSignOffNames[accountId]?.let { if (it.isNotBlank()) return it }
        val acc = bootstrap.accounts.firstOrNull { it.id == accountId } ?: return "Alex"
        return acc.preferredSignOffName()
    }

    fun accountById(accountId: String): MailAccount? =
        bootstrap.accounts.firstOrNull { it.id == accountId }
}

class UniMailViewModel(application: Application) : AndroidViewModel(application) {

    private val _uiState = MutableStateFlow(UniMailUiState())
    val uiState: StateFlow<UniMailUiState> = _uiState.asStateFlow()

    private val _effects = MutableSharedFlow<UiEffect>(extraBufferCapacity = 32)
    val effects: SharedFlow<UiEffect> = _effects.asSharedFlow()

    private var bridge: UniMailBridge? = null
    private var rulePreviewJob: Job? = null
    private var undoSendJob: Job? = null
    private var searchDebounceJob: Job? = null

    init {
        initializeEngine()
    }

    private fun initializeEngine() {
        viewModelScope.launch {
            _uiState.update { it.copy(isInitializing = true, initError = null) }
            try {
                val dataDir = File(getApplication<Application>().filesDir, "unimail_core").absolutePath
                val opened = UniMailBridge.open(dataDir)
                bridge = opened

                launch {
                    opened.events.collect { event ->
                        when (event.type) {
                            "mail:synced", "mail:new-arrivals", "mail:scheduled-sent" -> {
                                refreshBootstrapAndMessages()
                            }
                            "mail:sync-status" -> {
                                _uiState.update { it.copy(syncStatusText = event.payloadJson) }
                            }
                        }
                    }
                }

                val boot = opened.getBootstrap()
                _uiState.update {
                    it.copy(
                        isInitializing = false,
                        bootstrap = boot,
                        isPrivacyLocked = boot.preferences.lockOnLaunch,
                    )
                }
                if (boot.accounts.isNotEmpty()) {
                    loadMessages()
                    loadAttachmentCatalog()
                }
            } catch (t: Throwable) {
                _uiState.update {
                    it.copy(
                        isInitializing = false,
                        initError = t.message ?: t.toString(),
                    )
                }
            }
        }
    }

    override fun onCleared() {
        super.onCleared()
        undoSendJob?.cancel()
        rulePreviewJob?.cancel()
        bridge?.close()
        bridge = null
    }

    fun unlockPrivacy() {
        _uiState.update { it.copy(isPrivacyLocked = false) }
    }

    fun lockPrivacyNow() {
        _uiState.update { it.copy(isPrivacyLocked = true) }
    }

    // --- Bootstrap & Demo ---

    fun refreshBootstrapAndMessages() {
        val b = bridge ?: return
        viewModelScope.launch {
            runCatching { b.getBootstrap() }.onSuccess { boot ->
                _uiState.update { it.copy(bootstrap = boot) }
                if (boot.accounts.isNotEmpty()) {
                    loadMessages()
                } else {
                    _uiState.update { it.copy(messages = emptyList(), openMessageId = null, messageDetail = null) }
                }
            }
        }
    }

    fun loadDemoWorkspace() {
        val b = bridge ?: return
        viewModelScope.launch {
            _uiState.update { it.copy(isSyncing = true) }
            try {
                b.loadDemoWorkspace()
                val boot = b.getBootstrap()
                _uiState.update {
                    it.copy(
                        isSyncing = false,
                        bootstrap = boot,
                        activeTab = MainTab.INBOX,
                        currentView = "unifiedInbox",
                        selectedAccountId = "",
                        selectedFolderId = "",
                        searchQuery = "",
                        quickFilter = "all",
                    )
                }
                loadMessages()
                loadAttachmentCatalog()
                _effects.tryEmit(UiEffect.ShowToast("已加载 4 账号演示工作区"))
            } catch (t: Throwable) {
                _uiState.update { it.copy(isSyncing = false) }
                _effects.tryEmit(UiEffect.ShowToast("加载演示失败: ${t.message}"))
            }
        }
    }

    fun exitDemoWorkspace() {
        val b = bridge ?: return
        viewModelScope.launch {
            runCatching { b.exitDemoWorkspace() }.onSuccess {
                refreshBootstrapAndMessages()
                _effects.tryEmit(UiEffect.ShowToast("已退出演示工作区"))
            }
        }
    }

    // --- Navigation & Filtering ---

    fun selectTab(tab: MainTab) {
        _uiState.update { state ->
            when (tab) {
                MainTab.TODOS -> state.copy(
                    activeTab = tab,
                    currentView = "todos",
                    selectedFolderId = "",
                    selectedFolderName = "",
                    isMultiSelectMode = false,
                    selectedMessageIds = emptySet(),
                    openMessageId = null,
                    messageDetail = null,
                )
                MainTab.INBOX -> state.copy(
                    activeTab = tab,
                    currentView = if (state.currentView == "todos") "unifiedInbox" else state.currentView,
                    isMultiSelectMode = false,
                    selectedMessageIds = emptySet(),
                    openMessageId = null,
                    messageDetail = null,
                )
                MainTab.TOOLS -> state.copy(
                    activeTab = tab,
                    openMessageId = null,
                    messageDetail = null,
                )
                MainTab.SETTINGS -> state.copy(
                    activeTab = tab,
                    openMessageId = null,
                    messageDetail = null,
                )
            }
        }
        when (tab) {
            MainTab.INBOX, MainTab.TODOS -> loadMessages()
            MainTab.TOOLS -> {
                if (_uiState.value.activeToolsSection == ToolsSection.ATTACHMENTS) {
                    loadAttachmentCatalog()
                }
            }
            MainTab.SETTINGS -> refreshBootstrapAndMessages()
        }
    }

    fun selectToolsSection(section: ToolsSection) {
        _uiState.update { it.copy(activeTab = MainTab.TOOLS, activeToolsSection = section) }
        if (section == ToolsSection.ATTACHMENTS) {
            loadAttachmentCatalog()
        }
    }

    fun selectView(view: String, accountId: String = _uiState.value.selectedAccountId, folderId: String = "", folderName: String = "") {
        _uiState.update {
            it.copy(
                activeTab = if (view == "todos") MainTab.TODOS else MainTab.INBOX,
                currentView = view,
                selectedAccountId = accountId,
                selectedFolderId = folderId,
                selectedFolderName = folderName,
                isMultiSelectMode = false,
                selectedMessageIds = emptySet(),
                openMessageId = null,
                messageDetail = null,
            )
        }
        loadMessages()
    }

    fun selectAccountFilter(accountId: String) {
        _uiState.update {
            it.copy(
                selectedAccountId = accountId,
                selectedFolderId = if (it.currentView == "folder") "" else it.selectedFolderId,
                currentView = if (it.currentView == "folder") "unifiedInbox" else it.currentView,
            )
        }
        loadMessages()
    }

    fun selectQuickFilter(filter: String) {
        _uiState.update { it.copy(quickFilter = filter) }
        loadMessages()
    }

    fun selectSortOrder(sort: String) {
        _uiState.update { it.copy(sortOrder = sort) }
        loadMessages()
    }

    fun updateSearchQuery(query: String, immediate: Boolean = false) {
        _uiState.update { it.copy(searchQuery = query) }
        searchDebounceJob?.cancel()
        if (immediate) {
            loadMessages()
        } else {
            searchDebounceJob = viewModelScope.launch {
                delay(220)
                loadMessages()
            }
        }
    }

    fun clearSearchAndShowAllTodos() {
        _uiState.update {
            it.copy(
                activeTab = MainTab.TODOS,
                currentView = "todos",
                searchQuery = "",
                quickFilter = "all",
                selectedAccountId = "",
            )
        }
        loadMessages()
    }

    fun applySavedSearch(savedSearch: SavedSearch) {
        _uiState.update {
            it.copy(
                activeTab = MainTab.INBOX,
                currentView = "all",
                searchQuery = savedSearch.query,
                quickFilter = "all",
                selectedFolderId = "",
                selectedFolderName = "",
            )
        }
        loadMessages()
    }

    fun saveCurrentSearch(name: String) {
        val b = bridge ?: return
        val q = _uiState.value.searchQuery.trim()
        if (q.isEmpty() || name.isBlank()) return
        viewModelScope.launch {
            runCatching { b.saveSearch(name.trim(), q) }
                .onSuccess {
                    refreshBootstrapAndMessages()
                    _effects.tryEmit(UiEffect.ShowToast("已保存智能搜索「$name」"))
                }
                .onFailure { _effects.tryEmit(UiEffect.ShowToast("保存失败: ${it.message}")) }
        }
    }

    fun deleteSavedSearch(id: String) {
        val b = bridge ?: return
        viewModelScope.launch {
            runCatching { b.deleteSavedSearch(id) }.onSuccess { refreshBootstrapAndMessages() }
        }
    }

    fun loadMessages() {
        val b = bridge ?: return
        val state = _uiState.value
        viewModelScope.launch {
            _uiState.update { it.copy(isLoadingMessages = true) }
            try {
                val resp = b.queryMessages(
                    QueryMessagesRequest(
                        view = state.currentView,
                        accountId = state.selectedAccountId,
                        folderId = state.selectedFolderId,
                        quickFilter = state.quickFilter,
                        searchQuery = state.searchQuery,
                        sortOrder = state.sortOrder,
                        limit = 500,
                    )
                )
                _uiState.update { it.copy(messages = resp.messages, isLoadingMessages = false) }
            } catch (t: Throwable) {
                _uiState.update { it.copy(isLoadingMessages = false) }
                _effects.tryEmit(UiEffect.ShowToast("加载邮件失败: ${t.message}"))
            }
        }
    }

    // --- Sync & Folders ---

    fun syncCurrentScope() {
        val b = bridge ?: return
        val state = _uiState.value
        viewModelScope.launch {
            _uiState.update { it.copy(isSyncing = true) }
            try {
                val count = when {
                    state.currentView == "folder" && state.selectedAccountId.isNotEmpty() && state.selectedFolderId.isNotEmpty() ->
                        b.syncFolder(state.selectedAccountId, state.selectedFolderId)
                    state.selectedAccountId.isNotEmpty() ->
                        b.syncAccount(state.selectedAccountId)
                    else ->
                        b.syncAllAccounts()
                }
                val boot = b.getBootstrap()
                _uiState.update { it.copy(isSyncing = false, bootstrap = boot) }
                loadMessages()
                _effects.tryEmit(UiEffect.ShowToast(if (count > 0) "已同步 $count 封新邮件" else "已是最新"))
            } catch (t: Throwable) {
                _uiState.update { it.copy(isSyncing = false) }
                _effects.tryEmit(UiEffect.ShowToast("同步失败: ${t.message}"))
            }
        }
    }

    fun loadOlderMessages() {
        val b = bridge ?: return
        val state = _uiState.value
        val accId = state.selectedAccountId.ifBlank { state.bootstrap.accounts.firstOrNull()?.id.orEmpty() }
        val folderId = state.selectedFolderId.ifBlank {
            state.bootstrap.foldersByAccount[accId]?.firstOrNull { it.role == "inbox" }?.id.orEmpty()
        }
        if (accId.isBlank() || folderId.isBlank()) return
        viewModelScope.launch {
            _uiState.update { it.copy(isSyncing = true) }
            runCatching { b.loadOlderMessages(accId, folderId) }
                .onSuccess { n ->
                    _uiState.update { it.copy(isSyncing = false) }
                    refreshBootstrapAndMessages()
                    _effects.tryEmit(UiEffect.ShowToast(if (n > 0) "已加载 $n 封更早邮件" else "没有更早的邮件"))
                }
                .onFailure {
                    _uiState.update { it.copy(isSyncing = false) }
                    _effects.tryEmit(UiEffect.ShowToast("加载历史失败: ${it.message}"))
                }
        }
    }

    fun createFolder(accountId: String, name: String) {
        val b = bridge ?: return
        if (name.isBlank()) return
        viewModelScope.launch {
            runCatching { b.createFolder(accountId, name.trim()) }
                .onSuccess {
                    refreshBootstrapAndMessages()
                    _effects.tryEmit(UiEffect.ShowToast("已创建文件夹「${name.trim()}」"))
                }
                .onFailure { _effects.tryEmit(UiEffect.ShowToast("创建文件夹失败: ${it.message}")) }
        }
    }

    fun renameFolder(accountId: String, folderId: String, newName: String) {
        val b = bridge ?: return
        if (newName.isBlank()) return
        viewModelScope.launch {
            runCatching { b.renameFolder(accountId, folderId, newName.trim()) }
                .onSuccess {
                    refreshBootstrapAndMessages()
                    _effects.tryEmit(UiEffect.ShowToast("已重命名为「${newName.trim()}」"))
                }
                .onFailure { _effects.tryEmit(UiEffect.ShowToast("重命名失败: ${it.message}")) }
        }
    }

    fun deleteFolder(accountId: String, folderId: String) {
        val b = bridge ?: return
        viewModelScope.launch {
            runCatching { b.deleteFolder(accountId, folderId) }
                .onSuccess {
                    if (_uiState.value.selectedFolderId == folderId) {
                        selectView("unifiedInbox")
                    }
                    refreshBootstrapAndMessages()
                    _effects.tryEmit(UiEffect.ShowToast("已删除文件夹"))
                }
                .onFailure { _effects.tryEmit(UiEffect.ShowToast("删除失败: ${it.message}")) }
        }
    }

    fun emptyTrash(accountId: String = _uiState.value.selectedAccountId) {
        val b = bridge ?: return
        viewModelScope.launch {
            runCatching { b.emptyTrash(accountId) }
                .onSuccess { n ->
                    refreshBootstrapAndMessages()
                    _effects.tryEmit(UiEffect.ShowToast("已清空废纸篓 ($n 封)"))
                }
                .onFailure { _effects.tryEmit(UiEffect.ShowToast("清空失败: ${it.message}")) }
        }
    }

    fun markAllRead() {
        val b = bridge ?: return
        val s = _uiState.value
        viewModelScope.launch {
            runCatching { b.markAllRead(s.currentView, s.selectedAccountId, s.selectedFolderId) }
                .onSuccess { n ->
                    refreshBootstrapAndMessages()
                    _effects.tryEmit(UiEffect.ShowToast("已将 $n 封邮件标记为已读"))
                }
        }
    }

    // --- Accounts & OAuth 2.0 ---

    fun openAddAccount(editing: MailAccount? = null) {
        _uiState.update {
            it.copy(
                showAddAccountSheet = true,
                editingAccount = editing,
                detectedPreset = null,
                connectionTestResult = null,
            )
        }
    }

    fun closeAddAccount() {
        _uiState.update {
            it.copy(
                showAddAccountSheet = false,
                editingAccount = null,
                connectionTestResult = null,
                oauthBusy = false,
            )
        }
    }

    fun detectProviderForEmail(email: String) {
        val b = bridge ?: return
        if (!email.contains("@")) return
        viewModelScope.launch {
            runCatching { b.detectProvider(email.trim()) }.onSuccess { preset ->
                _uiState.update { it.copy(detectedPreset = preset) }
            }
        }
    }

    fun startOAuthLogin(
        providerId: String,
        customClientId: String = "",
        customClientSecret: String = "",
        onBundleReady: (OAuthTokenBundle) -> Unit,
    ) {
        val b = bridge ?: return
        viewModelScope.launch {
            _uiState.update { it.copy(oauthBusy = true, connectionTestResult = null) }
            try {
                val bundle = b.startOAuthLogin(providerId, customClientId, customClientSecret) { rawUrl ->
                    _effects.tryEmit(UiEffect.OpenCustomTab(rawUrl))
                }
                _uiState.update { it.copy(oauthBusy = false, connectionTestResult = "OAuth 2.0 授权成功") }
                onBundleReady(bundle)
            } catch (t: Throwable) {
                _uiState.update {
                    it.copy(
                        oauthBusy = false,
                        connectionTestResult = "OAuth 授权失败: ${t.message}",
                    )
                }
            }
        }
    }

    fun testAccountConnection(account: MailAccount, password: String, oauthAccessToken: String = "") {
        val b = bridge ?: return
        viewModelScope.launch {
            _uiState.update { it.copy(connectionTestBusy = true, connectionTestResult = null) }
            try {
                b.testAccountConnection(TestConnectionRequest(account, password, oauthAccessToken))
                _uiState.update { it.copy(connectionTestBusy = false, connectionTestResult = "✓ IMAP/SMTP 连接测试通过") }
            } catch (t: Throwable) {
                _uiState.update { it.copy(connectionTestBusy = false, connectionTestResult = "连接失败: ${t.message}") }
            }
        }
    }

    fun saveAccount(account: MailAccount, password: String, oauthBundle: OAuthTokenBundle? = null) {
        val b = bridge ?: return
        viewModelScope.launch {
            _uiState.update { it.copy(connectionTestBusy = true) }
            try {
                b.saveAccount(SaveAccountRequest(account, password, oauthBundle))
                _uiState.update {
                    it.copy(
                        connectionTestBusy = false,
                        showAddAccountSheet = false,
                        editingAccount = null,
                        connectionTestResult = null,
                    )
                }
                refreshBootstrapAndMessages()
                _effects.tryEmit(UiEffect.ShowToast("已保存邮箱账号「${account.displayName.ifBlank { account.emailAddress }}」"))
            } catch (t: Throwable) {
                _uiState.update {
                    it.copy(
                        connectionTestBusy = false,
                        connectionTestResult = "保存失败: ${t.message}",
                    )
                }
            }
        }
    }

    fun updateAccountMeta(accountId: String, displayName: String, color: String, signature: String) {
        val b = bridge ?: return
        viewModelScope.launch {
            runCatching { b.updateAccountMeta(accountId, displayName, color, signature) }
                .onSuccess {
                    _uiState.update { it.copy(showAddAccountSheet = false, editingAccount = null) }
                    refreshBootstrapAndMessages()
                    _effects.tryEmit(UiEffect.ShowToast("已更新账号信息"))
                }
                .onFailure { _effects.tryEmit(UiEffect.ShowToast("更新失败: ${it.message}")) }
        }
    }

    fun deleteAccount(accountId: String) {
        val b = bridge ?: return
        viewModelScope.launch {
            runCatching { b.deleteAccount(accountId) }
                .onSuccess {
                    if (_uiState.value.selectedAccountId == accountId) {
                        _uiState.update { it.copy(selectedAccountId = "") }
                    }
                    refreshBootstrapAndMessages()
                    _effects.tryEmit(UiEffect.ShowToast("已移除邮箱账号"))
                }
                .onFailure { _effects.tryEmit(UiEffect.ShowToast("移除失败: ${it.message}")) }
        }
    }

    // --- Message Detail, Correspondence (#09), Related Search (#13) ---

    fun openMessage(messageId: String, allowRemoteImages: Boolean = false) {
        val b = bridge ?: return
        viewModelScope.launch {
            _uiState.update {
                it.copy(
                    openMessageId = messageId,
                    isLoadingDetail = true,
                    allowRemoteImagesForCurrent = allowRemoteImages,
                )
            }
            try {
                val detail = b.getMessageDetail(messageId, allowRemoteImages)
                _uiState.update {
                    it.copy(
                        messageDetail = detail,
                        isLoadingDetail = false,
                    )
                }
                if (!detail.message.isRead && _uiState.value.bootstrap.preferences.autoMarkReadDelay >= 0) {
                    b.toggleRead(messageId, true)
                    refreshBootstrapAndMessages()
                }
            } catch (t: Throwable) {
                _uiState.update { it.copy(isLoadingDetail = false) }
                _effects.tryEmit(UiEffect.ShowToast("无法打开邮件: ${t.message}"))
            }
        }
    }

    fun closeMessageDetail() {
        _uiState.update {
            it.copy(
                openMessageId = null,
                messageDetail = null,
                showCorrespondenceSheet = false,
            )
        }
    }

    fun loadRemoteImagesForCurrent() {
        val id = _uiState.value.openMessageId ?: return
        openMessage(id, allowRemoteImages = true)
    }

    fun openCorrespondence(message: MailMessage) {
        val b = bridge ?: return
        val currentSearch = _uiState.value.searchQuery.trim()
        viewModelScope.launch {
            _uiState.update {
                it.copy(
                    showCorrespondenceSheet = true,
                    isLoadingCorrespondence = true,
                    correspondenceSearchTerm = currentSearch,
                )
            }
            runCatching { b.getCorrespondence(message.id) }
                .onSuccess { res ->
                    _uiState.update {
                        it.copy(
                            correspondenceResult = res,
                            isLoadingCorrespondence = false,
                        )
                    }
                }
                .onFailure {
                    _uiState.update { it.copy(isLoadingCorrespondence = false) }
                    _effects.tryEmit(UiEffect.ShowToast("加载往来记录失败: ${it.message}"))
                }
        }
    }

    fun closeCorrespondenceSheet() {
        _uiState.update { it.copy(showCorrespondenceSheet = false) }
    }

    /** #13: Search related correspondence by smart highlight value (tracking/ticket/receipt/etc.) */
    fun searchRelatedCorrespondence(query: String) {
        val trimmed = query.trim()
        if (trimmed.isEmpty()) return
        _uiState.update {
            it.copy(
                activeTab = MainTab.INBOX,
                currentView = "all",
                selectedAccountId = "",
                selectedFolderId = "",
                selectedFolderName = "",
                quickFilter = "all",
                searchQuery = trimmed,
                openMessageId = null,
                messageDetail = null,
                showCorrespondenceSheet = false,
            )
        }
        loadMessages()
    }

    // --- Message Mutations & Batch Multi-Select ---

    fun toggleRead(message: MailMessage) {
        val b = bridge ?: return
        val next = !message.isRead
        viewModelScope.launch {
            runCatching { b.toggleRead(message.id, next) }.onSuccess {
                refreshBootstrapAndMessages()
                if (_uiState.value.openMessageId == message.id) {
                    openMessage(message.id, _uiState.value.allowRemoteImagesForCurrent)
                }
            }
        }
    }

    fun toggleStar(message: MailMessage) {
        val b = bridge ?: return
        val next = !message.isStarred
        viewModelScope.launch {
            runCatching { b.toggleStar(message.id, next) }.onSuccess {
                refreshBootstrapAndMessages()
                if (_uiState.value.openMessageId == message.id) {
                    openMessage(message.id, _uiState.value.allowRemoteImagesForCurrent)
                }
            }
        }
    }

    fun archiveMessage(message: MailMessage) {
        val b = bridge ?: return
        viewModelScope.launch {
            runCatching { b.archiveMessage(message.id) }.onSuccess {
                if (_uiState.value.openMessageId == message.id) {
                    closeMessageDetail()
                }
                refreshBootstrapAndMessages()
                _effects.tryEmit(UiEffect.ShowUndoSnackbar("已归档「${message.subject.ifBlank { "(无主题)" }}」"))
            }
        }
    }

    fun deleteMessage(message: MailMessage) {
        val b = bridge ?: return
        viewModelScope.launch {
            runCatching { b.deleteMessage(message.id) }.onSuccess {
                if (_uiState.value.openMessageId == message.id) {
                    closeMessageDetail()
                }
                refreshBootstrapAndMessages()
                if (message.folderRole == "trash") {
                    _effects.tryEmit(UiEffect.ShowToast("已彻底删除邮件"))
                } else {
                    _effects.tryEmit(UiEffect.ShowUndoSnackbar("已删除「${message.subject.ifBlank { "(无主题)" }}」"))
                }
            }
        }
    }

    fun moveMessage(messageId: String, targetFolderId: String, targetRole: String) {
        val b = bridge ?: return
        viewModelScope.launch {
            runCatching { b.moveMessage(messageId, targetFolderId, targetRole) }.onSuccess {
                refreshBootstrapAndMessages()
                _effects.tryEmit(UiEffect.ShowUndoSnackbar("已移动邮件"))
            }
        }
    }

    fun undoLastAction() {
        val b = bridge ?: return
        viewModelScope.launch {
            runCatching { b.undoLastAction() }.onSuccess { desc ->
                refreshBootstrapAndMessages()
                if (desc.isNotBlank()) {
                    _effects.tryEmit(UiEffect.ShowToast(desc))
                }
            }
        }
    }

    fun updateMessageMeta(messageId: String, label: String, note: String, snoozeIso: String) {
        val b = bridge ?: return
        viewModelScope.launch {
            runCatching { b.updateMessageMeta(messageId, label, note, snoozeIso) }.onSuccess {
                refreshBootstrapAndMessages()
                if (_uiState.value.openMessageId == messageId) {
                    openMessage(messageId, _uiState.value.allowRemoteImagesForCurrent)
                }
                _effects.tryEmit(UiEffect.ShowToast("已更新邮件标记"))
            }
        }
    }

    fun completeTodo(message: MailMessage) {
        val b = bridge ?: return
        viewModelScope.launch {
            runCatching { b.updateMessageMeta(message.id, "", "", "") }
                .onSuccess {
                    refreshBootstrapAndMessages()
                    if (_uiState.value.openMessageId == message.id) {
                        openMessage(message.id, _uiState.value.allowRemoteImagesForCurrent)
                    }
                    _effects.tryEmit(UiEffect.ShowToast("已完成待办（邮件仍保留在收件箱）"))
                }
                .onFailure { _effects.tryEmit(UiEffect.ShowToast("操作失败: ${it.message}")) }
        }
    }

    fun completeAllTodos() {
        val b = bridge ?: return
        val todoItems = _uiState.value.messages
        if (todoItems.isEmpty()) return
        viewModelScope.launch {
            runCatching {
                todoItems.forEach { msg -> b.updateMessageMeta(msg.id, "", "", "") }
            }.onSuccess {
                refreshBootstrapAndMessages()
                _effects.tryEmit(UiEffect.ShowToast("已将 ${todoItems.size} 项待办全部标记完成"))
            }.onFailure {
                _effects.tryEmit(UiEffect.ShowToast("操作失败: ${it.message}"))
            }
        }
    }

    fun blockSender(messageId: String, entireDomain: Boolean) {
        val b = bridge ?: return
        viewModelScope.launch {
            runCatching { b.blockSender(messageId, entireDomain) }.onSuccess {
                closeMessageDetail()
                refreshBootstrapAndMessages()
                _effects.tryEmit(UiEffect.ShowToast(if (entireDomain) "已屏蔽该域名发件人" else "已屏蔽该发件人"))
            }
        }
    }

    fun toggleMessageSelection(messageId: String) {
        _uiState.update { state ->
            val next = state.selectedMessageIds.toMutableSet()
            if (!next.add(messageId)) next.remove(messageId)
            state.copy(
                selectedMessageIds = next,
                isMultiSelectMode = next.isNotEmpty(),
            )
        }
    }

    fun clearMultiSelect() {
        _uiState.update { it.copy(selectedMessageIds = emptySet(), isMultiSelectMode = false) }
    }

    fun selectAllVisibleMessages() {
        _uiState.update { state ->
            state.copy(
                selectedMessageIds = state.messages.map { it.id }.toSet(),
                isMultiSelectMode = state.messages.isNotEmpty(),
            )
        }
    }

    fun performBatchAction(action: String, targetFolderId: String = "", targetRole: String = "") {
        val b = bridge ?: return
        val ids = _uiState.value.selectedMessageIds.toList()
        if (ids.isEmpty()) return
        viewModelScope.launch {
            runCatching { b.batchAction(BatchActionRequest(ids, action, targetFolderId, targetRole)) }
                .onSuccess { count ->
                    clearMultiSelect()
                    refreshBootstrapAndMessages()
                    if (action in setOf("archive", "delete", "move")) {
                        _effects.tryEmit(UiEffect.ShowUndoSnackbar("已批量处理 $count 封邮件"))
                    } else {
                        _effects.tryEmit(UiEffect.ShowToast("已批量更新 $count 封邮件"))
                    }
                }
        }
    }

    // --- Compose, Quick Reply, Undo Send, Scheduled Send ---

    fun openNewCompose(template: MailTemplate? = null, mailtoUri: Uri? = null) {
        val state = _uiState.value
        val defaultAccId = template?.defaultAccountId?.takeIf { id -> state.bootstrap.accounts.any { it.id == id } }
            ?: state.selectedAccountId.takeIf { id -> state.bootstrap.accounts.any { it.id == id } }
            ?: state.bootstrap.accounts.firstOrNull()?.id.orEmpty()

        var toText = ""
        var ccText = ""
        var subject = ""
        var body = ""

        if (mailtoUri != null && mailtoUri.scheme.equals("mailto", ignoreCase = true)) {
            toText = mailtoUri.schemeSpecificPart.substringBefore('?').trim()
            val queryPart = mailtoUri.schemeSpecificPart.substringAfter('?', "")
            if (queryPart.isNotEmpty()) {
                val parsed = Uri.parse("http://localhost/?$queryPart")
                parsed.getQueryParameter("subject")?.let { subject = it }
                parsed.getQueryParameter("body")?.let { body = it }
                parsed.getQueryParameter("cc")?.let { ccText = it }
            }
        } else if (template != null) {
            val senderName = template.defaultSenderName.ifBlank { state.preferredSignOffName(defaultAccId) }
            val today = java.time.LocalDate.now().format(java.time.format.DateTimeFormatter.ofPattern("yyyy年M月d日"))
            val autoVars = mapOf("日期" to today, "date" to today, "发件人" to senderName, "sender" to senderName)
            subject = applyTemplateVariables(autoVars, template.subject)
            body = applyTemplateVariables(autoVars, template.body)
        } else {
            val sig = state.accountById(defaultAccId)?.signature.orEmpty()
            if (sig.isNotBlank()) {
                body = "\n\n-- \n$sig"
            }
        }

        _uiState.update {
            it.copy(
                composeState = ComposeLaunchState(
                    mode = ComposeMode.NEW,
                    accountId = defaultAccId,
                    toText = toText,
                    ccText = ccText,
                    subject = subject,
                    bodyText = body,
                    initialTemplate = template,
                    prefilledFromMailto = mailtoUri != null,
                )
            )
        }
    }

    fun openReplyOrForward(message: MailMessage, mode: ComposeMode) {
        val b = bridge ?: return
        viewModelScope.launch {
            val style = if (mode == ComposeMode.FORWARD) "forward" else "reply"
            val quoted = runCatching { b.buildQuotedReply(message.id, style) }.getOrNull()
            val acc = _uiState.value.accountById(message.accountId)
            val myAddr = acc?.emailAddress?.lowercase().orEmpty()

            val toList = when (mode) {
                ComposeMode.FORWARD -> emptyList()
                ComposeMode.REPLY -> listOf(message.from)
                ComposeMode.REPLY_ALL -> {
                    (listOf(message.from) + message.to)
                        .distinctBy { it.address.lowercase() }
                        .filter { it.address.lowercase() != myAddr }
                }
                else -> message.to
            }
            val ccList = when (mode) {
                ComposeMode.REPLY_ALL -> message.cc.filter { it.address.lowercase() != myAddr }
                else -> emptyList()
            }
            val prefix = if (mode == ComposeMode.FORWARD) "Fwd: " else "Re: "
            val cleanSubj = message.subject.trim()
            val subj = if (cleanSubj.startsWith(prefix, ignoreCase = true)) cleanSubj else "$prefix$cleanSubj"

            val sig = acc?.signature.orEmpty()
            val sigBlock = if (sig.isNotBlank()) "\n\n-- \n$sig" else ""
            val quotedPlain = quoted?.quotedPlain.orEmpty()
            val body = if (quotedPlain.isNotBlank()) "$sigBlock\n\n$quotedPlain" else sigBlock

            val refs = listOf(message.references, message.messageIdHeader)
                .filter { it.isNotBlank() }
                .joinToString(" ")

            _uiState.update {
                it.copy(
                    composeState = ComposeLaunchState(
                        mode = mode,
                        accountId = message.accountId,
                        toText = toList.joinToString(", ") { a -> a.formatted() },
                        ccText = ccList.joinToString(", ") { a -> a.formatted() },
                        subject = subj,
                        bodyText = body,
                        quotedHtml = quoted?.quotedHtml.orEmpty(),
                        inReplyTo = message.messageIdHeader,
                        references = refs,
                        attachments = quoted?.fileAttachments.orEmpty(),
                    )
                )
            }
        }
    }

    fun openDraft(message: MailMessage) {
        _uiState.update {
            it.copy(
                composeState = ComposeLaunchState(
                    mode = ComposeMode.DRAFT,
                    accountId = message.accountId,
                    toText = message.to.joinToString(", ") { a -> a.formatted() },
                    ccText = message.cc.joinToString(", ") { a -> a.formatted() },
                    bccText = message.bcc.joinToString(", ") { a -> a.formatted() },
                    subject = message.subject,
                    bodyText = message.textBody.ifBlank { message.snippet },
                    inReplyTo = message.inReplyTo,
                    references = message.references,
                    draftMessageId = message.id,
                )
            )
        }
    }

    fun closeCompose() {
        _uiState.update { it.copy(composeState = null) }
    }

    fun sendEmailWithUndoSupport(request: SendEmailRequest) {
        val delaySec = _uiState.value.bootstrap.preferences.undoSendDelay
        _uiState.update { it.copy(composeState = null) }

        if (delaySec <= 0) {
            dispatchSendNow(request)
            return
        }

        undoSendJob?.cancel()
        _uiState.update {
            it.copy(
                pendingUndoSend = PendingUndoSend(
                    request = request,
                    subject = request.subject.ifBlank { "(无主题)" },
                    remainingSeconds = delaySec,
                )
            )
        }
        undoSendJob = viewModelScope.launch {
            var remaining = delaySec
            while (remaining > 0) {
                delay(1000)
                remaining -= 1
                _uiState.update { state ->
                    state.copy(pendingUndoSend = state.pendingUndoSend?.copy(remainingSeconds = remaining))
                }
            }
            _uiState.update { it.copy(pendingUndoSend = null) }
            dispatchSendNow(request)
        }
    }

    fun cancelPendingUndoSend() {
        val pending = _uiState.value.pendingUndoSend ?: return
        undoSendJob?.cancel()
        _uiState.update {
            it.copy(
                pendingUndoSend = null,
                composeState = ComposeLaunchState(
                    mode = ComposeMode.NEW,
                    accountId = pending.request.accountId,
                    toText = pending.request.to.joinToString(", ") { a -> a.formatted() },
                    ccText = pending.request.cc.joinToString(", ") { a -> a.formatted() },
                    bccText = pending.request.bcc.joinToString(", ") { a -> a.formatted() },
                    subject = pending.request.subject,
                    bodyText = pending.request.textBody,
                    inReplyTo = pending.request.inReplyTo,
                    references = pending.request.references,
                    draftMessageId = pending.request.draftMessageId,
                    attachments = pending.request.attachments,
                ),
            )
        }
        _effects.tryEmit(UiEffect.ShowToast("已撤回发送，返回草稿编辑"))
    }

    fun flushPendingUndoSendNow() {
        val pending = _uiState.value.pendingUndoSend ?: return
        undoSendJob?.cancel()
        _uiState.update { it.copy(pendingUndoSend = null) }
        dispatchSendNow(pending.request)
    }

    private fun dispatchSendNow(request: SendEmailRequest) {
        val b = bridge ?: return
        viewModelScope.launch {
            runCatching { b.sendEmail(request) }
                .onSuccess {
                    refreshBootstrapAndMessages()
                    _effects.tryEmit(UiEffect.ShowToast("邮件已发送"))
                }
                .onFailure {
                    _effects.tryEmit(UiEffect.ShowToast("发送失败: ${it.message}"))
                }
        }
    }

    fun sendQuickReply(original: MailMessage, fromAccountId: String, replyText: String) {
        val text = replyText.trim()
        if (text.isEmpty()) return
        val subj = if (original.subject.startsWith("Re:", ignoreCase = true)) original.subject else "Re: ${original.subject}"
        val refs = listOf(original.references, original.messageIdHeader).filter { it.isNotBlank() }.joinToString(" ")
        val req = SendEmailRequest(
            accountId = fromAccountId,
            to = listOf(original.from),
            subject = subj,
            textBody = text,
            inReplyTo = original.messageIdHeader,
            references = refs,
        )
        sendEmailWithUndoSupport(req)
    }

    fun saveDraft(request: SendEmailRequest) {
        val b = bridge ?: return
        viewModelScope.launch {
            runCatching { b.saveDraft(request) }
                .onSuccess {
                    _uiState.update { it.copy(composeState = null) }
                    refreshBootstrapAndMessages()
                    _effects.tryEmit(UiEffect.ShowToast("已保存到草稿箱"))
                }
                .onFailure { _effects.tryEmit(UiEffect.ShowToast("保存草稿失败: ${it.message}")) }
        }
    }

    fun scheduleSend(request: SendEmailRequest, scheduledAt: Instant) {
        val b = bridge ?: return
        viewModelScope.launch {
            runCatching {
                b.scheduleSend(
                    ScheduleSendRequest(
                        accountId = request.accountId,
                        scheduledAtIso = scheduledAt.toString(),
                        request = request,
                        existingDraftId = request.draftMessageId,
                    )
                )
            }.onSuccess {
                _uiState.update { it.copy(composeState = null) }
                refreshBootstrapAndMessages()
                _effects.tryEmit(UiEffect.ShowToast("已安排定时发送"))
            }.onFailure {
                _effects.tryEmit(UiEffect.ShowToast("定时发送失败: ${it.message}"))
            }
        }
    }

    fun cancelScheduledSend(id: String) {
        val b = bridge ?: return
        viewModelScope.launch {
            runCatching { b.cancelScheduledSend(id) }.onSuccess {
                refreshBootstrapAndMessages()
                _effects.tryEmit(UiEffect.ShowToast("已取消定时发送"))
            }
        }
    }

    fun sendScheduledNow(id: String) {
        val b = bridge ?: return
        viewModelScope.launch {
            runCatching { b.sendScheduledNow(id) }
                .onSuccess {
                    refreshBootstrapAndMessages()
                    _effects.tryEmit(UiEffect.ShowToast("定时邮件已立即发送"))
                }
                .onFailure { _effects.tryEmit(UiEffect.ShowToast("发送失败: ${it.message}")) }
        }
    }

    // --- Rules (#01 Live Debounced Dry-Run Preview) ---

    fun previewRuleDebounced(rule: MailRule) {
        val b = bridge ?: return
        rulePreviewJob?.cancel()
        if (rule.matchKeyword.isBlank()) {
            _uiState.update { it.copy(rulePreviewResult = null, isPreviewingRule = false) }
            return
        }
        rulePreviewJob = viewModelScope.launch {
            _uiState.update { it.copy(isPreviewingRule = true) }
            delay(250)
            runCatching { b.previewRule(rule) }
                .onSuccess { res ->
                    _uiState.update { it.copy(rulePreviewResult = res, isPreviewingRule = false) }
                }
                .onFailure { err ->
                    android.util.Log.w("UniMail", "previewRule failed: ${err.message}")
                    _uiState.update { it.copy(isPreviewingRule = false) }
                }
        }
    }

    fun clearRulePreview() {
        rulePreviewJob?.cancel()
        _uiState.update { it.copy(rulePreviewResult = null, isPreviewingRule = false) }
    }

    fun saveRule(rule: MailRule) {
        val b = bridge ?: return
        viewModelScope.launch {
            runCatching { b.saveRule(rule) }
                .onSuccess {
                    refreshBootstrapAndMessages()
                    _effects.tryEmit(UiEffect.ShowToast("已保存规则「${rule.name}」"))
                }
                .onFailure { _effects.tryEmit(UiEffect.ShowToast("保存规则失败: ${it.message}")) }
        }
    }

    fun deleteRule(id: String) {
        val b = bridge ?: return
        viewModelScope.launch {
            runCatching { b.deleteRule(id) }.onSuccess {
                refreshBootstrapAndMessages()
                _effects.tryEmit(UiEffect.ShowToast("已删除规则"))
            }
        }
    }

    fun runRulesNow() {
        val b = bridge ?: return
        viewModelScope.launch {
            runCatching { b.runRulesNow() }
                .onSuccess { affected ->
                    refreshBootstrapAndMessages()
                    _effects.tryEmit(UiEffect.ShowToast("规则执行完成，共处理 $affected 封邮件"))
                }
                .onFailure { _effects.tryEmit(UiEffect.ShowToast("执行规则失败: ${it.message}")) }
        }
    }

    // --- Cached Attachment Center (#02, #03, #04, #16) ---

    fun loadAttachmentCatalog(
        accountId: String = _uiState.value.attachmentAccountFilter,
        category: String = _uiState.value.attachmentCategoryFilter,
        search: String = _uiState.value.attachmentSearchQuery,
    ) {
        val b = bridge ?: return
        _uiState.update {
            it.copy(
                attachmentAccountFilter = accountId,
                attachmentCategoryFilter = category,
                attachmentSearchQuery = search,
                isLoadingAttachments = true,
            )
        }
        viewModelScope.launch {
            runCatching { b.getAttachments(accountId, category, search) }
                .onSuccess { catalog ->
                    _uiState.update { it.copy(attachmentCatalog = catalog, isLoadingAttachments = false) }
                }
                .onFailure {
                    _uiState.update { it.copy(isLoadingAttachments = false) }
                }
        }
    }

    fun toggleGroupAttachmentsByContent(enabled: Boolean) {
        _uiState.update { it.copy(groupAttachmentsByContent = enabled) }
    }

    /** #04: Jump from Cached Attachment Center to mail search with return context banner */
    fun searchMessagesWithAttachments() {
        val state = _uiState.value
        val ctx = AttachmentSearchReturnContext(
            accountFilter = state.attachmentAccountFilter,
            categoryFilter = state.attachmentCategoryFilter,
            searchText = state.attachmentSearchQuery,
        )
        _uiState.update {
            it.copy(
                activeTab = MainTab.INBOX,
                currentView = "all",
                selectedAccountId = state.attachmentAccountFilter,
                selectedFolderId = "",
                selectedFolderName = "",
                quickFilter = "all",
                searchQuery = "has:attachment",
                attachmentSearchReturnContext = ctx,
            )
        }
        loadMessages()
    }

    /** #04: Return back to Cached Attachment Center restoring previous filters */
    fun returnToAttachmentsFromSearch() {
        val ctx = _uiState.value.attachmentSearchReturnContext
        _uiState.update {
            it.copy(
                activeTab = MainTab.TOOLS,
                activeToolsSection = ToolsSection.ATTACHMENTS,
                attachmentSearchReturnContext = null,
                searchQuery = "",
                currentView = "unifiedInbox",
            )
        }
        if (ctx != null) {
            loadAttachmentCatalog(ctx.accountFilter, ctx.categoryFilter, ctx.searchText)
        } else {
            loadAttachmentCatalog()
        }
    }

    fun dismissAttachmentSearchReturnContext() {
        _uiState.update { it.copy(attachmentSearchReturnContext = null) }
    }

    fun openAttachment(attachmentId: String, filename: String, mimeType: String, shareOnly: Boolean = false) {
        val b = bridge ?: return
        viewModelScope.launch {
            try {
                val file = withContext(Dispatchers.IO) {
                    val dir = File(getApplication<Application>().cacheDir, "shared").apply { mkdirs() }
                    val safeName = filename.ifBlank { "attachment.bin" }.replace(Regex("[/\\\\:*?\"<>|]"), "_")
                    val dest = File(dir, safeName)
                    b.saveAttachmentToPath(attachmentId, dest.absolutePath)
                    dest
                }
                val resolvedMime = mimeType.ifBlank { "application/octet-stream" }
                if (shareOnly) {
                    _effects.tryEmit(UiEffect.ShareFile(file, resolvedMime, filename))
                } else {
                    _effects.tryEmit(UiEffect.OpenFile(file, resolvedMime))
                }
            } catch (t: Throwable) {
                _effects.tryEmit(UiEffect.ShowToast("无法打开附件: ${t.message}"))
            }
        }
    }

    fun openCalendarInviteIcs(invite: CalendarInviteInfo) {
        viewModelScope.launch {
            try {
                val file = withContext(Dispatchers.IO) {
                    val dir = File(getApplication<Application>().cacheDir, "shared").apply { mkdirs() }
                    val dest = File(dir, "invite.ics")
                    val content = invite.rawIcs.ifBlank {
                        buildString {
                            appendLine("BEGIN:VCALENDAR")
                            appendLine("VERSION:2.0")
                            appendLine("BEGIN:VEVENT")
                            appendLine("SUMMARY:${invite.summary}")
                            if (invite.location.isNotBlank()) appendLine("LOCATION:${invite.location}")
                            appendLine("END:VEVENT")
                            appendLine("END:VCALENDAR")
                        }
                    }
                    dest.writeText(content)
                    dest
                }
                _effects.tryEmit(UiEffect.OpenFile(file, "text/calendar"))
            } catch (t: Throwable) {
                _effects.tryEmit(UiEffect.ShowToast("无法打开日历邀请: ${t.message}"))
            }
        }
    }

    // --- Templates (#05, #06, #08) ---

    fun saveTemplate(template: MailTemplate) {
        val b = bridge ?: return
        viewModelScope.launch {
            runCatching { b.saveTemplate(template) }
                .onSuccess {
                    refreshBootstrapAndMessages()
                    _effects.tryEmit(UiEffect.ShowToast("已保存模板「${template.name}」"))
                }
                .onFailure { _effects.tryEmit(UiEffect.ShowToast("保存模板失败: ${it.message}")) }
        }
    }

    fun deleteTemplate(id: String) {
        val b = bridge ?: return
        viewModelScope.launch {
            runCatching { b.deleteTemplate(id) }
                .onSuccess {
                    refreshBootstrapAndMessages()
                    _effects.tryEmit(UiEffect.ShowToast("已删除模板"))
                }
                .onFailure { _effects.tryEmit(UiEffect.ShowToast("删除失败: ${it.message}")) }
        }
    }

    // --- Contacts & vCard ---

    fun saveContact(request: SaveContactRequest) {
        val b = bridge ?: return
        viewModelScope.launch {
            runCatching { b.saveContact(request) }
                .onSuccess {
                    refreshBootstrapAndMessages()
                    _effects.tryEmit(UiEffect.ShowToast("已保存联系人"))
                }
                .onFailure { _effects.tryEmit(UiEffect.ShowToast("保存联系人失败: ${it.message}")) }
        }
    }

    fun deleteContact(id: String) {
        val b = bridge ?: return
        viewModelScope.launch {
            runCatching { b.deleteContact(id) }.onSuccess {
                refreshBootstrapAndMessages()
                _effects.tryEmit(UiEffect.ShowToast("已删除联系人"))
            }
        }
    }

    fun toggleVipContact(address: String) {
        val b = bridge ?: return
        viewModelScope.launch {
            runCatching { b.toggleVipContact(address) }.onSuccess { isVip ->
                refreshBootstrapAndMessages()
                _effects.tryEmit(UiEffect.ShowToast(if (isVip) "已设为 VIP 联系人" else "已取消 VIP"))
            }
        }
    }

    fun exportContactsVCard() {
        val b = bridge ?: return
        viewModelScope.launch {
            try {
                val vcard = b.exportContactsVCard()
                val file = withContext(Dispatchers.IO) {
                    val dir = File(getApplication<Application>().cacheDir, "shared").apply { mkdirs() }
                    val dest = File(dir, "UniMail-Contacts.vcf")
                    dest.writeText(vcard)
                    dest
                }
                _effects.tryEmit(UiEffect.ShareFile(file, "text/vcard", "导出通讯录 vCard"))
            } catch (t: Throwable) {
                _effects.tryEmit(UiEffect.ShowToast("导出 vCard 失败: ${t.message}"))
            }
        }
    }

    // --- Preferences & Storage ---

    fun updatePreferences(transform: (AppPreferences) -> AppPreferences) {
        val b = bridge ?: return
        val updated = transform(_uiState.value.bootstrap.preferences)
        _uiState.update { it.copy(bootstrap = it.bootstrap.copy(preferences = updated)) }
        viewModelScope.launch {
            runCatching { b.savePreferences(updated) }
                .onFailure { _effects.tryEmit(UiEffect.ShowToast("保存设置失败: ${it.message}")) }
        }
    }

    fun compactDatabase() {
        val b = bridge ?: return
        viewModelScope.launch {
            _uiState.update { it.copy(isCompactingStorage = true) }
            runCatching { b.compactDatabase() }
                .onSuccess { res ->
                    _uiState.update { it.copy(isCompactingStorage = false) }
                    refreshBootstrapAndMessages()
                    _effects.tryEmit(
                        UiEffect.ShowToast(
                            "压缩完成：释放 ${formatByteSize(res.savedBytes)}，当前 ${formatByteSize(res.afterBytes)}"
                        )
                    )
                }
                .onFailure {
                    _uiState.update { it.copy(isCompactingStorage = false) }
                    _effects.tryEmit(UiEffect.ShowToast("压缩失败: ${it.message}"))
                }
        }
    }

    fun readOutgoingAttachmentFromUri(uri: Uri, onReady: (OutgoingAttachment) -> Unit) {
        viewModelScope.launch {
            try {
                val resolver = getApplication<Application>().contentResolver
                val result = withContext(Dispatchers.IO) {
                    val mime = resolver.getType(uri) ?: "application/octet-stream"
                    var name = "attachment"
                    resolver.query(uri, null, null, null, null)?.use { cursor ->
                        val idx = cursor.getColumnIndex(android.provider.OpenableColumns.DISPLAY_NAME)
                        if (idx >= 0 && cursor.moveToFirst()) {
                            name = cursor.getString(idx) ?: name
                        }
                    }
                    val bytes = resolver.openInputStream(uri)?.use { it.readBytes() } ?: ByteArray(0)
                    OutgoingAttachment(
                        filename = name,
                        mimeType = mime,
                        dataBase64 = Base64.encodeToString(bytes, Base64.NO_WRAP),
                    )
                }
                onReady(result)
            } catch (t: Throwable) {
                _effects.tryEmit(UiEffect.ShowToast("读取附件失败: ${t.message}"))
            }
        }
    }

    fun emitOpenExternalUrl(url: String) {
        _effects.tryEmit(UiEffect.OpenExternalUrl(url))
    }

    fun emitTranslateIntent(text: String) {
        _effects.tryEmit(UiEffect.OpenTranslateIntent(text))
    }

    fun emitToast(message: String) {
        _effects.tryEmit(UiEffect.ShowToast(message))
    }
}
