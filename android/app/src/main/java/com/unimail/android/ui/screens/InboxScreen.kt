package com.unimail.android.ui.screens

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material.icons.automirrored.outlined.Send
import androidx.compose.material.icons.filled.Star
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.border
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.unimail.android.data.*
import com.unimail.android.ui.MainTab
import com.unimail.android.ui.ToolsSection
import com.unimail.android.ui.UniMailUiState
import com.unimail.android.ui.UniMailViewModel
import com.unimail.android.ui.i18n.L10n
import com.unimail.android.ui.theme.accountColorCompose
import com.unimail.android.ui.theme.labelColorCompose
import kotlinx.coroutines.launch

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
fun InboxScreen(
    state: UniMailUiState,
    viewModel: UniMailViewModel,
    drawerState: DrawerState,
    onOpenMessage: (MailMessage) -> Unit,
    onCompose: () -> Unit,
) {
    val scope = rememberCoroutineScope()
    val lang = state.lang

    var showSearchBar by remember { mutableStateOf(false) }
    var showSortSheet by remember { mutableStateOf(false) }
    var showAccountSheet by remember { mutableStateOf(false) }
    var showSaveSearchDialog by remember { mutableStateOf(false) }
    var saveSearchName by remember { mutableStateOf("") }
    var showCreateFolderAccount by remember { mutableStateOf<MailAccount?>(null) }
    var folderDialogInput by remember { mutableStateOf("") }
    var renamingFolder by remember { mutableStateOf<MailFolder?>(null) }

    LaunchedEffect(state.searchQuery) {
        if (state.searchQuery.isNotBlank()) showSearchBar = true
    }

    ModalNavigationDrawer(
        drawerState = drawerState,
        drawerContent = {
            InboxDrawerContent(
                state = state,
                onSelectView = { view, accId, folderId, folderName ->
                    viewModel.selectView(view, accId, folderId, folderName)
                    scope.launch { drawerState.close() }
                },
                onApplySavedSearch = { saved ->
                    viewModel.applySavedSearch(saved)
                    scope.launch { drawerState.close() }
                },
                onDeleteSavedSearch = { viewModel.deleteSavedSearch(it) },
                onAddAccount = {
                    scope.launch { drawerState.close() }
                    viewModel.openAddAccount()
                },
                onEditAccount = { acc ->
                    scope.launch { drawerState.close() }
                    viewModel.openAddAccount(acc)
                },
                onCreateFolder = { acc ->
                    folderDialogInput = ""
                    showCreateFolderAccount = acc
                },
                onRenameFolder = { folder ->
                    folderDialogInput = folder.displayName
                    renamingFolder = folder
                },
                onDeleteFolder = { folder ->
                    viewModel.deleteFolder(folder.accountId, folder.id)
                },
                onOpenTool = { section ->
                    viewModel.selectToolsSection(section)
                    scope.launch { drawerState.close() }
                },
                onExitDemo = {
                    viewModel.exitDemoWorkspace()
                    scope.launch { drawerState.close() }
                },
            )
        },
    ) {
        Column(modifier = Modifier.fillMaxSize()) {
            // Top App Bar or Batch Multi-Select Bar
            if (state.isMultiSelectMode) {
                TopAppBar(
                    navigationIcon = {
                        IconButton(onClick = { viewModel.clearMultiSelect() }) {
                            Icon(Icons.Outlined.Close, contentDescription = "Cancel selection")
                        }
                    },
                    title = { Text("已选 ${state.selectedMessageIds.size} 封") },
                    actions = {
                        IconButton(onClick = { viewModel.selectAllVisibleMessages() }) {
                            Icon(Icons.Outlined.SelectAll, contentDescription = "Select all")
                        }
                        IconButton(onClick = { viewModel.performBatchAction("read") }) {
                            Icon(Icons.Outlined.MarkEmailRead, contentDescription = "Mark read")
                        }
                        IconButton(onClick = { viewModel.performBatchAction("star") }) {
                            Icon(Icons.Outlined.StarOutline, contentDescription = "Star")
                        }
                        IconButton(onClick = { viewModel.performBatchAction("archive") }) {
                            Icon(Icons.Outlined.Archive, contentDescription = "Archive")
                        }
                        IconButton(onClick = { viewModel.performBatchAction("delete") }) {
                            Icon(Icons.Outlined.DeleteOutline, contentDescription = "Delete")
                        }
                    },
                    colors = TopAppBarDefaults.topAppBarColors(
                        containerColor = MaterialTheme.colorScheme.primaryContainer,
                        titleContentColor = MaterialTheme.colorScheme.onPrimaryContainer,
                    ),
                )
            } else {
                TopAppBar(
                    navigationIcon = {
                        IconButton(onClick = { scope.launch { drawerState.open() } }) {
                            Icon(Icons.Outlined.Menu, contentDescription = "Open menu")
                        }
                    },
                    title = {
                        Column {
                            Text(
                                text = L10n.viewTitle(lang, state.currentView, state.selectedFolderName),
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                            if (state.selectedAccountId.isNotBlank()) {
                                Text(
                                    text = state.disambiguatedLabel(state.selectedAccountId),
                                    style = MaterialTheme.typography.labelSmall,
                                    color = MaterialTheme.colorScheme.primary,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                            }
                        }
                    },
                    actions = {
                        IconButton(onClick = {
                            showSearchBar = !showSearchBar
                            if (!showSearchBar && state.searchQuery.isNotBlank()) {
                                viewModel.updateSearchQuery("", immediate = true)
                            }
                        }) {
                            Icon(
                                if (showSearchBar) Icons.Outlined.SearchOff else Icons.Outlined.Search,
                                contentDescription = "Search",
                            )
                        }
                        IconButton(onClick = { viewModel.syncCurrentScope() }) {
                            if (state.isSyncing) {
                                CircularProgressIndicator(modifier = Modifier.size(18.dp), strokeWidth = 2.dp)
                            } else {
                                Icon(Icons.Outlined.Refresh, contentDescription = "Sync")
                            }
                        }
                        IconButton(onClick = { showSortSheet = true }) {
                            Icon(Icons.Outlined.MoreVert, contentDescription = "More options")
                        }
                    },
                )
            }

            // #04 Return-to-Attachment-Center Context Bar
            AnimatedVisibility(visible = state.attachmentSearchReturnContext != null) {
                Surface(
                    color = MaterialTheme.colorScheme.secondaryContainer,
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 14.dp, vertical = 8.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.SpaceBetween,
                    ) {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                            modifier = Modifier.weight(1f),
                        ) {
                            Icon(Icons.Outlined.AttachFile, null, modifier = Modifier.size(18.dp))
                            Text(
                                "正在从附件中心搜索含附件的邮件",
                                style = MaterialTheme.typography.labelMedium,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                        Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                            FilledTonalButton(
                                onClick = { viewModel.returnToAttachmentsFromSearch() },
                                contentPadding = PaddingValues(horizontal = 10.dp, vertical = 4.dp),
                            ) {
                                Icon(Icons.AutoMirrored.Outlined.ArrowBack, null, modifier = Modifier.size(14.dp))
                                Spacer(Modifier.width(4.dp))
                                Text("返回附件中心", style = MaterialTheme.typography.labelSmall)
                            }
                            IconButton(
                                onClick = { viewModel.dismissAttachmentSearchReturnContext() },
                                modifier = Modifier.size(28.dp),
                            ) {
                                Icon(Icons.Outlined.Close, contentDescription = "Close banner", modifier = Modifier.size(16.dp))
                            }
                        }
                    }
                }
            }

            // Integrated Search Bar + Operator Chips
            AnimatedVisibility(visible = showSearchBar) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 14.dp, vertical = 6.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    OutlinedTextField(
                        value = state.searchQuery,
                        onValueChange = { viewModel.updateSearchQuery(it) },
                        placeholder = { Text("搜索主题、发件人，支持 from: has:attachment is:unread") },
                        leadingIcon = { Icon(Icons.Outlined.Search, null) },
                        trailingIcon = {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                if (state.searchQuery.isNotBlank()) {
                                    IconButton(onClick = {
                                        saveSearchName = state.searchQuery.take(24)
                                        showSaveSearchDialog = true
                                    }) {
                                        Icon(Icons.Outlined.BookmarkAdd, contentDescription = "Save search")
                                    }
                                    IconButton(onClick = { viewModel.updateSearchQuery("", immediate = true) }) {
                                        Icon(Icons.Outlined.Clear, contentDescription = "Clear search")
                                    }
                                }
                            }
                        },
                        singleLine = true,
                        shape = RoundedCornerShape(14.dp),
                        modifier = Modifier.fillMaxWidth(),
                    )
                    FlowRow(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                        verticalArrangement = Arrangement.spacedBy(4.dp),
                    ) {
                        listOf("is:unread", "has:attachment", "is:starred", "from:", "subject:").forEach { op ->
                            AssistChip(
                                onClick = {
                                    val next = if (state.searchQuery.contains(op)) state.searchQuery
                                    else "${state.searchQuery.trim()} $op".trim()
                                    viewModel.updateSearchQuery(next, immediate = !op.endsWith(":"))
                                },
                                label = { Text(op, style = MaterialTheme.typography.labelSmall) },
                            )
                        }
                    }
                }
            }

            // Mobile-Native Zero-Overflow Filter Bar: Account BottomSheet Trigger + 4 Compact Tabs
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 12.dp, vertical = 6.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                if (state.bootstrap.accounts.size > 1) {
                    val activeAcc = if (state.selectedAccountId.isBlank()) null else state.accountById(state.selectedAccountId)
                    val accColor = if (activeAcc != null) accountColorCompose(activeAcc.color) else MaterialTheme.colorScheme.primary
                    Surface(
                        onClick = { showAccountSheet = true },
                        shape = RoundedCornerShape(18.dp),
                        color = if (activeAcc != null) accColor.copy(alpha = 0.14f) else MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.7f),
                        modifier = Modifier.widthIn(max = 132.dp),
                    ) {
                        Row(
                            modifier = Modifier.padding(horizontal = 9.dp, vertical = 6.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(4.dp),
                        ) {
                            Box(
                                modifier = Modifier
                                    .size(7.dp)
                                    .clip(CircleShape)
                                    .background(accColor)
                            )
                            Text(
                                text = if (activeAcc != null) state.disambiguatedLabel(activeAcc.id) else "全部账号",
                                style = MaterialTheme.typography.labelSmall,
                                fontWeight = FontWeight.Medium,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier.weight(1f, fill = false),
                            )
                            Icon(
                                Icons.Outlined.KeyboardArrowDown,
                                contentDescription = "切换账号",
                                modifier = Modifier.size(14.dp),
                                tint = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                        }
                    }
                }

                // 4 compact filter pills that ALWAYS fit inside phone screen width (zero horizontal clipping!)
                Row(
                    modifier = Modifier.weight(1f),
                    horizontalArrangement = Arrangement.spacedBy(4.dp, Alignment.End),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    listOf(
                        "all" to "全部",
                        "unread" to "未读",
                        "starred" to "星标",
                        "attachments" to "附件",
                    ).forEach { (key, label) ->
                        val selected = state.quickFilter == key
                        Surface(
                            onClick = { viewModel.selectQuickFilter(key) },
                            shape = RoundedCornerShape(16.dp),
                            color = if (selected) MaterialTheme.colorScheme.primaryContainer else Color.Transparent,
                            border = if (!selected) BorderStroke(0.75.dp, MaterialTheme.colorScheme.outlineVariant) else null,
                        ) {
                            Text(
                                text = label,
                                style = MaterialTheme.typography.labelSmall,
                                fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
                                color = if (selected) MaterialTheme.colorScheme.onPrimaryContainer else MaterialTheme.colorScheme.onSurfaceVariant,
                                maxLines = 1,
                                modifier = Modifier.padding(horizontal = 9.dp, vertical = 6.dp),
                            )
                        }
                    }
                }
            }
            HorizontalDivider(thickness = 0.5.dp, color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.55f))

            // Message List with Pull-To-Refresh
            PullToRefreshBox(
                isRefreshing = state.isSyncing,
                onRefresh = { viewModel.syncCurrentScope() },
                modifier = Modifier.weight(1f),
            ) {
                if (state.messages.isEmpty() && !state.isLoadingMessages) {
                    InboxEmptyState(
                        isTodoView = state.currentView == "todos",
                        hasActiveSearch = state.searchQuery.isNotBlank() || state.quickFilter != "all",
                        onClearTodoSearch = { viewModel.clearSearchAndShowAllTodos() },
                        onClearSearch = {
                            viewModel.updateSearchQuery("", immediate = true)
                            viewModel.selectQuickFilter("all")
                        },
                        onCompose = onCompose,
                    )
                } else {
                    LazyColumn(
                        modifier = Modifier.fillMaxSize(),
                        contentPadding = PaddingValues(bottom = 96.dp),
                    ) {
                        items(state.messages, key = { it.id }) { msg ->
                            SwipeableMessageRow(
                                message = msg,
                                state = state,
                                isSelected = msg.id in state.selectedMessageIds,
                                showSearchCorrespondenceChip = state.searchQuery.isNotBlank(),
                                isTodoView = state.currentView == "todos",
                                onClick = {
                                    if (state.isMultiSelectMode) {
                                        viewModel.toggleMessageSelection(msg.id)
                                    } else if (msg.folderRole == "drafts") {
                                        viewModel.openDraft(msg)
                                    } else {
                                        onOpenMessage(msg)
                                    }
                                },
                                onLongClick = { viewModel.toggleMessageSelection(msg.id) },
                                onToggleStar = { viewModel.toggleStar(msg) },
                                onArchive = { viewModel.archiveMessage(msg) },
                                onDelete = { viewModel.deleteMessage(msg) },
                                onCompleteTodo = { viewModel.completeTodo(msg) },
                                onOpenCorrespondence = { viewModel.openCorrespondence(msg) },
                            )
                            HorizontalDivider(
                                thickness = 0.5.dp,
                                color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.6f),
                            )
                        }
                        if (state.messages.isNotEmpty() && !state.isDemoMode) {
                            item(key = "load_older_footer") {
                                Box(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(vertical = 16.dp),
                                    contentAlignment = Alignment.Center,
                                ) {
                                    OutlinedButton(onClick = { viewModel.loadOlderMessages() }) {
                                        Icon(Icons.Outlined.History, null, modifier = Modifier.size(16.dp))
                                        Spacer(Modifier.width(6.dp))
                                        Text("加载更早邮件")
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Mobile-Native Account Filter Bottom Sheet (#10 Disambiguated)
    if (showAccountSheet) {
        ModalBottomSheet(onDismissRequest = { showAccountSheet = false }) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp)
                    .padding(bottom = 28.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                Text("筛选邮箱账号", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, modifier = Modifier.padding(bottom = 6.dp))
                Surface(
                    onClick = {
                        viewModel.selectAccountFilter("")
                        showAccountSheet = false
                    },
                    shape = RoundedCornerShape(12.dp),
                    color = if (state.selectedAccountId.isBlank()) MaterialTheme.colorScheme.primaryContainer.copy(alpha = 0.55f) else Color.Transparent,
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Row(
                        modifier = Modifier.padding(horizontal = 14.dp, vertical = 12.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        Icon(Icons.Outlined.AllInbox, null, modifier = Modifier.size(20.dp), tint = MaterialTheme.colorScheme.primary)
                        Text("全部邮箱账号", style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.Medium, modifier = Modifier.weight(1f))
                        if (state.selectedAccountId.isBlank()) {
                            Icon(Icons.Outlined.Check, null, tint = MaterialTheme.colorScheme.primary, modifier = Modifier.size(18.dp))
                        }
                    }
                }
                state.bootstrap.accounts.forEach { acc ->
                    val accColor = accountColorCompose(acc.color)
                    val selected = state.selectedAccountId == acc.id
                    Surface(
                        onClick = {
                            viewModel.selectAccountFilter(acc.id)
                            showAccountSheet = false
                        },
                        shape = RoundedCornerShape(12.dp),
                        color = if (selected) accColor.copy(alpha = 0.14f) else Color.Transparent,
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Row(
                            modifier = Modifier.padding(horizontal = 14.dp, vertical = 10.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(12.dp),
                        ) {
                            Box(modifier = Modifier.size(10.dp).clip(CircleShape).background(accColor))
                            Column(modifier = Modifier.weight(1f)) {
                                Text(state.disambiguatedLabel(acc.id), style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.Medium, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                Text(acc.emailAddress, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            }
                            if (selected) {
                                Icon(Icons.Outlined.Check, null, tint = accColor, modifier = Modifier.size(18.dp))
                            }
                        }
                    }
                }
            }
        }
    }

    // Mobile-Native Sort & View Actions Bottom Sheet
    if (showSortSheet) {
        ModalBottomSheet(onDismissRequest = { showSortSheet = false }) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp)
                    .padding(bottom = 28.dp),
                verticalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                Text("列表操作与排序", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, modifier = Modifier.padding(bottom = 6.dp))
                if (state.currentView == "todos" && state.messages.isNotEmpty()) {
                    Surface(
                        onClick = {
                            showSortSheet = false
                            viewModel.completeAllTodos()
                        },
                        shape = RoundedCornerShape(12.dp),
                        color = Color.Transparent,
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Row(modifier = Modifier.padding(horizontal = 12.dp, vertical = 12.dp), horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Outlined.TaskAlt, null, tint = Color(0xFF047857))
                            Text("将当前待办全部标记完成", style = MaterialTheme.typography.bodyMedium, color = Color(0xFF047857))
                        }
                    }
                }
                Surface(
                    onClick = {
                        showSortSheet = false
                        viewModel.markAllRead()
                    },
                    shape = RoundedCornerShape(12.dp),
                    color = Color.Transparent,
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Row(modifier = Modifier.padding(horizontal = 12.dp, vertical = 12.dp), horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
                        Icon(Icons.Outlined.DoneAll, null, tint = MaterialTheme.colorScheme.primary)
                        Text("将当前列表全部标为已读", style = MaterialTheme.typography.bodyMedium)
                    }
                }
                if (state.currentView == "trash") {
                    Surface(
                        onClick = {
                            showSortSheet = false
                            viewModel.emptyTrash()
                        },
                        shape = RoundedCornerShape(12.dp),
                        color = Color.Transparent,
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Row(modifier = Modifier.padding(horizontal = 12.dp, vertical = 12.dp), horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Outlined.DeleteSweep, null, tint = MaterialTheme.colorScheme.error)
                            Text("清空废纸篓", style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.error)
                        }
                    }
                }
                HorizontalDivider(modifier = Modifier.padding(vertical = 6.dp))
                Text("排序方式", style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(horizontal = 12.dp, vertical = 4.dp))
                listOf(
                    "newest" to "按最新时间",
                    "oldest" to "按最早时间",
                    "unreadFirst" to "未读优先",
                    "sender" to "按发件人",
                    "subject" to "按主题",
                ).forEach { (key, label) ->
                    val selected = state.sortOrder == key
                    Surface(
                        onClick = {
                            showSortSheet = false
                            viewModel.selectSortOrder(key)
                        },
                        shape = RoundedCornerShape(12.dp),
                        color = if (selected) MaterialTheme.colorScheme.primaryContainer.copy(alpha = 0.5f) else Color.Transparent,
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Row(
                            modifier = Modifier.padding(horizontal = 12.dp, vertical = 11.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.SpaceBetween,
                        ) {
                            Text(label, style = MaterialTheme.typography.bodyMedium, fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal)
                            if (selected) {
                                Icon(Icons.Outlined.Check, null, tint = MaterialTheme.colorScheme.primary, modifier = Modifier.size(18.dp))
                            }
                        }
                    }
                }
            }
        }
    }

    // Save Smart Search Dialog
    if (showSaveSearchDialog) {
        AlertDialog(
            onDismissRequest = { showSaveSearchDialog = false },
            title = { Text("保存为智能搜索") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("条件：${state.searchQuery}", style = MaterialTheme.typography.bodySmall)
                    OutlinedTextField(
                        value = saveSearchName,
                        onValueChange = { saveSearchName = it },
                        label = { Text("智能搜索名称") },
                        singleLine = true,
                    )
                }
            },
            confirmButton = {
                TextButton(
                    onClick = {
                        viewModel.saveCurrentSearch(saveSearchName)
                        showSaveSearchDialog = false
                    },
                    enabled = saveSearchName.isNotBlank(),
                ) { Text("保存") }
            },
            dismissButton = {
                TextButton(onClick = { showSaveSearchDialog = false }) { Text("取消") }
            },
        )
    }

    // Create Custom Folder Dialog
    showCreateFolderAccount?.let { acc ->
        AlertDialog(
            onDismissRequest = { showCreateFolderAccount = null },
            title = { Text("新建文件夹 (${state.disambiguatedLabel(acc.id)})") },
            text = {
                OutlinedTextField(
                    value = folderDialogInput,
                    onValueChange = { folderDialogInput = it },
                    label = { Text("文件夹名称") },
                    singleLine = true,
                )
            },
            confirmButton = {
                TextButton(
                    onClick = {
                        viewModel.createFolder(acc.id, folderDialogInput)
                        showCreateFolderAccount = null
                    },
                    enabled = folderDialogInput.isNotBlank(),
                ) { Text("创建") }
            },
            dismissButton = {
                TextButton(onClick = { showCreateFolderAccount = null }) { Text("取消") }
            },
        )
    }

    // Rename Custom Folder Dialog
    renamingFolder?.let { folder ->
        AlertDialog(
            onDismissRequest = { renamingFolder = null },
            title = { Text("重命名文件夹") },
            text = {
                OutlinedTextField(
                    value = folderDialogInput,
                    onValueChange = { folderDialogInput = it },
                    label = { Text("新名称") },
                    singleLine = true,
                )
            },
            confirmButton = {
                TextButton(
                    onClick = {
                        viewModel.renameFolder(folder.accountId, folder.id, folderDialogInput)
                        renamingFolder = null
                    },
                    enabled = folderDialogInput.isNotBlank(),
                ) { Text("保存") }
            },
            dismissButton = {
                TextButton(onClick = { renamingFolder = null }) { Text("取消") }
            },
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class, ExperimentalFoundationApi::class, ExperimentalLayoutApi::class)
@Composable
private fun SwipeableMessageRow(
    message: MailMessage,
    state: UniMailUiState,
    isSelected: Boolean,
    showSearchCorrespondenceChip: Boolean,
    isTodoView: Boolean = false,
    onClick: () -> Unit,
    onLongClick: () -> Unit,
    onToggleStar: () -> Unit,
    onArchive: () -> Unit,
    onDelete: () -> Unit,
    onCompleteTodo: () -> Unit = {},
    onOpenCorrespondence: () -> Unit,
) {
    val dismissState = rememberSwipeToDismissBoxState(
        confirmValueChange = { value ->
            when (value) {
                SwipeToDismissBoxValue.StartToEnd -> {
                    if (isTodoView) onCompleteTodo() else onArchive()
                    false
                }
                SwipeToDismissBoxValue.EndToStart -> {
                    onDelete()
                    false
                }
                SwipeToDismissBoxValue.Settled -> false
            }
        }
    )

    val prefs = state.bootstrap.preferences
    val verticalPadding = when (prefs.listDensity) {
        "compact" -> 8.dp
        "spacious" -> 16.dp
        else -> 12.dp
    }
    val account = state.accountById(message.accountId)
    val accColor = accountColorCompose(account?.color ?: "blue")

    SwipeToDismissBox(
        state = dismissState,
        backgroundContent = {
            val direction = dismissState.dismissDirection
            val bgColor = when (direction) {
                SwipeToDismissBoxValue.StartToEnd -> Color(0xFF16A34A)
                SwipeToDismissBoxValue.EndToStart -> MaterialTheme.colorScheme.error
                else -> Color.Transparent
            }
            val align = if (direction == SwipeToDismissBoxValue.StartToEnd) Alignment.CenterStart else Alignment.CenterEnd
            val icon = when (direction) {
                SwipeToDismissBoxValue.StartToEnd -> if (isTodoView) Icons.Outlined.TaskAlt else Icons.Outlined.Archive
                else -> Icons.Outlined.DeleteOutline
            }
            val text = when (direction) {
                SwipeToDismissBoxValue.StartToEnd -> if (isTodoView) "标记完成" else "归档"
                else -> "删除"
            }
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .background(bgColor)
                    .padding(horizontal = 20.dp),
                contentAlignment = align,
            ) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Icon(icon, contentDescription = text, tint = Color.White)
                    Text(text, color = Color.White, fontWeight = FontWeight.Medium)
                }
            }
        },
    ) {
        val rowBg = when {
            isSelected -> MaterialTheme.colorScheme.primaryContainer.copy(alpha = 0.45f)
            !message.isRead -> MaterialTheme.colorScheme.surface
            else -> MaterialTheme.colorScheme.background
        }
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .background(rowBg)
                .combinedClickable(onClick = onClick, onLongClick = onLongClick)
                .padding(horizontal = 14.dp, vertical = verticalPadding),
            verticalAlignment = Alignment.Top,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            // Avatar or Selection Check
            if (prefs.showListAvatars || state.isMultiSelectMode) {
                Box(
                    modifier = Modifier
                        .padding(top = 2.dp)
                        .size(40.dp)
                        .clip(CircleShape)
                        .background(if (isSelected) MaterialTheme.colorScheme.primary else accColor.copy(alpha = 0.16f)),
                    contentAlignment = Alignment.Center,
                ) {
                    if (isSelected) {
                        Icon(Icons.Outlined.Check, null, tint = MaterialTheme.colorScheme.onPrimary, modifier = Modifier.size(20.dp))
                    } else {
                        Text(
                            text = message.from.initials(),
                            color = accColor,
                            style = MaterialTheme.typography.titleSmall,
                            fontWeight = FontWeight.Bold,
                        )
                    }
                }
            }

            Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                // Row 1: Sender + Unread Dot + Date
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.SpaceBetween,
                ) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                        modifier = Modifier.weight(1f),
                    ) {
                        if (!message.isRead) {
                            Box(
                                modifier = Modifier
                                    .size(8.dp)
                                    .clip(CircleShape)
                                    .background(MaterialTheme.colorScheme.primary)
                            )
                        }
                        Text(
                            text = message.from.displayName(),
                            style = MaterialTheme.typography.titleSmall,
                            fontWeight = if (!message.isRead) FontWeight.Bold else FontWeight.Medium,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.weight(1f, fill = false),
                        )
                        if (message.threadCount > 1) {
                            Surface(
                                shape = RoundedCornerShape(6.dp),
                                color = MaterialTheme.colorScheme.surfaceVariant,
                            ) {
                                Text(
                                    text = "${message.threadCount}",
                                    style = MaterialTheme.typography.labelSmall,
                                    modifier = Modifier.padding(horizontal = 5.dp, vertical = 1.dp),
                                )
                            }
                        }
                    }
                    Text(
                        text = formatMessageDateShort(message.date),
                        style = MaterialTheme.typography.labelSmall,
                        color = if (!message.isRead) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }

                // Row 2: Subject + Star
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        text = message.subject.ifBlank { "(无主题)" },
                        style = MaterialTheme.typography.bodyMedium,
                        fontWeight = if (!message.isRead) FontWeight.SemiBold else FontWeight.Normal,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f),
                    )
                    IconButton(
                        onClick = onToggleStar,
                        modifier = Modifier.size(28.dp),
                    ) {
                        Icon(
                            imageVector = if (message.isStarred) Icons.Filled.Star else Icons.Outlined.StarBorder,
                            contentDescription = "Toggle star",
                            tint = if (message.isStarred) Color(0xFFF59E0B) else MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.6f),
                            modifier = Modifier.size(18.dp),
                        )
                    }
                }

                // Row 3: Cleaned Snippet (#11)
                if (prefs.listPreviewLines > 0 && message.snippet.isNotBlank()) {
                    Text(
                        text = message.snippet,
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = prefs.listPreviewLines.coerceIn(1, 3),
                        overflow = TextOverflow.Ellipsis,
                    )
                }

                // Row 4: Badges (FlowRow — wraps cleanly, zero horizontal clipping!)
                FlowRow(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                    verticalArrangement = Arrangement.spacedBy(4.dp),
                ) {
                    if (prefs.showAccountBadges && state.bootstrap.accounts.size > 1) {
                        Surface(
                            shape = RoundedCornerShape(6.dp),
                            color = accColor.copy(alpha = 0.12f),
                        ) {
                            Row(
                                modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(4.dp),
                            ) {
                                Box(
                                    modifier = Modifier
                                        .size(6.dp)
                                        .clip(CircleShape)
                                        .background(accColor)
                                )
                                Text(
                                    text = state.disambiguatedLabel(message.accountId),
                                    style = MaterialTheme.typography.labelSmall,
                                    color = accColor,
                                )
                            }
                        }
                    }

                    if (message.hasAttachments) {
                        Icon(
                            Icons.Outlined.AttachFile,
                            contentDescription = "Has attachments",
                            tint = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.size(14.dp),
                        )
                    }

                    if (message.label.isNotBlank()) {
                        val lc = labelColorCompose(message.label)
                        Surface(shape = RoundedCornerShape(6.dp), color = lc.copy(alpha = 0.16f)) {
                            Text(
                                text = message.label,
                                style = MaterialTheme.typography.labelSmall,
                                color = lc,
                                modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp),
                            )
                        }
                    }

                    if (!message.snoozeUntil.isNullOrBlank()) {
                        Surface(
                            shape = RoundedCornerShape(6.dp),
                            color = MaterialTheme.colorScheme.tertiaryContainer,
                        ) {
                            Row(
                                modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(3.dp),
                            ) {
                                Icon(Icons.Outlined.Alarm, null, modifier = Modifier.size(11.dp))
                                Text(
                                    text = formatMessageDateShort(message.snoozeUntil),
                                    style = MaterialTheme.typography.labelSmall,
                                )
                            }
                        }
                    }

                    if (prefs.showListHighlights && message.highlights.isNotEmpty()) {
                        val h = message.highlights.first()
                        Surface(
                            shape = RoundedCornerShape(6.dp),
                            color = MaterialTheme.colorScheme.primaryContainer.copy(alpha = 0.7f),
                        ) {
                            Text(
                                text = if (h.copyValue.isBlank() || h.label.contains(h.copyValue)) h.label else "${h.label}: ${h.copyValue}",
                                style = MaterialTheme.typography.labelSmall,
                                color = MaterialTheme.colorScheme.onPrimaryContainer,
                                modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp),
                            )
                        }
                    }

                    // #09 Direct "查看本次往来" chip on search results
                    if (showSearchCorrespondenceChip) {
                        Surface(
                            onClick = onOpenCorrespondence,
                            shape = RoundedCornerShape(8.dp),
                            color = MaterialTheme.colorScheme.secondaryContainer,
                        ) {
                            Row(
                                modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(4.dp),
                            ) {
                                Icon(Icons.Outlined.Forum, null, modifier = Modifier.size(12.dp))
                                Text("查看本次往来", style = MaterialTheme.typography.labelSmall)
                            }
                        }
                    }

                    if (isTodoView) {
                        Surface(
                            shape = RoundedCornerShape(8.dp),
                            color = Color(0xFF10B981).copy(alpha = 0.14f),
                            modifier = Modifier
                                .clip(RoundedCornerShape(8.dp))
                                .clickable(onClick = onCompleteTodo),
                        ) {
                            Row(
                                modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(4.dp),
                            ) {
                                Icon(Icons.Outlined.TaskAlt, null, modifier = Modifier.size(13.dp), tint = Color(0xFF047857))
                                Text(
                                    text = "标记完成",
                                    style = MaterialTheme.typography.labelSmall,
                                    fontWeight = FontWeight.Medium,
                                    color = Color(0xFF047857),
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun InboxEmptyState(
    isTodoView: Boolean,
    hasActiveSearch: Boolean,
    onClearTodoSearch: () -> Unit,
    onClearSearch: () -> Unit,
    onCompose: () -> Unit,
) {
    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(32.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        Icon(
            imageVector = if (isTodoView) Icons.Outlined.TaskAlt else Icons.Outlined.Inbox,
            contentDescription = null,
            tint = MaterialTheme.colorScheme.primary.copy(alpha = 0.55f),
            modifier = Modifier.size(54.dp),
        )
        Spacer(Modifier.height(14.dp))
        when {
            // #15 Search-Aware To-Do empty state
            isTodoView && hasActiveSearch -> {
                Text("待办中没有符合当前搜索的邮件", style = MaterialTheme.typography.titleMedium)
                Spacer(Modifier.height(6.dp))
                Text(
                    "你可以清除搜索关键词，查看全部已设置提醒的待办邮件。",
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                Spacer(Modifier.height(16.dp))
                FilledTonalButton(onClick = onClearTodoSearch) {
                    Text("查看全部待办")
                }
            }
            isTodoView -> {
                Text("暂无待办提醒", style = MaterialTheme.typography.titleMedium)
                Spacer(Modifier.height(6.dp))
                Text(
                    "在任意邮件详情中点击「稍后提醒」即可将其加入待办清单。",
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            hasActiveSearch -> {
                Text("没有找到匹配的邮件", style = MaterialTheme.typography.titleMedium)
                Spacer(Modifier.height(12.dp))
                FilledTonalButton(onClick = onClearSearch) {
                    Text("清除筛选条件")
                }
            }
            else -> {
                Text("这里还没有邮件", style = MaterialTheme.typography.titleMedium)
                Spacer(Modifier.height(12.dp))
                OutlinedButton(onClick = onCompose) {
                    Icon(Icons.Outlined.Edit, null, modifier = Modifier.size(16.dp))
                    Spacer(Modifier.width(6.dp))
                    Text("写一封新邮件")
                }
            }
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun InboxDrawerContent(
    state: UniMailUiState,
    onSelectView: (view: String, accountId: String, folderId: String, folderName: String) -> Unit,
    onApplySavedSearch: (SavedSearch) -> Unit,
    onDeleteSavedSearch: (String) -> Unit,
    onAddAccount: () -> Unit,
    onEditAccount: (MailAccount) -> Unit,
    onCreateFolder: (MailAccount) -> Unit,
    onRenameFolder: (MailFolder) -> Unit,
    onDeleteFolder: (MailFolder) -> Unit,
    onOpenTool: (ToolsSection) -> Unit,
    onExitDemo: () -> Unit,
) {
    val expandedAccounts = remember { mutableStateMapOf<String, Boolean>() }
    val counts = state.bootstrap.counts
    val lang = state.lang

    ModalDrawerSheet(modifier = Modifier.width(310.dp)) {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .padding(vertical = 12.dp),
        ) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 18.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                Text("UniMail", style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold)
                Text(
                    "v${state.bootstrap.version}",
                    style = MaterialTheme.typography.labelSmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }

            if (state.isDemoMode) {
                Surface(
                    shape = RoundedCornerShape(12.dp),
                    color = MaterialTheme.colorScheme.tertiaryContainer,
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 14.dp, vertical = 4.dp),
                ) {
                    Row(
                        modifier = Modifier.padding(horizontal = 12.dp, vertical = 8.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.SpaceBetween,
                    ) {
                        Text("4 账号演示模式", style = MaterialTheme.typography.labelMedium)
                        TextButton(onClick = onExitDemo, contentPadding = PaddingValues(horizontal = 8.dp)) {
                            Text("退出演示", style = MaterialTheme.typography.labelSmall)
                        }
                    }
                }
            }

            // Smart Mailboxes
            DrawerSectionHeader("统一邮箱")
            DrawerNavItem(Icons.Outlined.Inbox, "统一收件箱", counts.inboxUnread, state.currentView == "unifiedInbox") {
                onSelectView("unifiedInbox", "", "", "")
            }
            DrawerNavItem(Icons.Outlined.MarkEmailUnread, "未读邮件", counts.inboxUnread, state.currentView == "unread") {
                onSelectView("unread", "", "", "")
            }
            DrawerNavItem(Icons.Outlined.StarOutline, "星标邮件", counts.starred, state.currentView == "starred") {
                onSelectView("starred", "", "", "")
            }
            DrawerNavItem(Icons.Outlined.Alarm, "待办提醒", counts.todos, state.currentView == "todos") {
                onSelectView("todos", "", "", "")
            }
            DrawerNavItem(Icons.AutoMirrored.Outlined.Send, "已发送", 0, state.currentView == "sent") {
                onSelectView("sent", "", "", "")
            }
            DrawerNavItem(Icons.Outlined.Drafts, "草稿箱", 0, state.currentView == "drafts") {
                onSelectView("drafts", "", "", "")
            }
            DrawerNavItem(Icons.Outlined.Archive, "归档", 0, state.currentView == "archive") {
                onSelectView("archive", "", "", "")
            }
            DrawerNavItem(Icons.Outlined.DeleteOutline, "废纸篓", 0, state.currentView == "trash") {
                onSelectView("trash", "", "", "")
            }

            // Saved Smart Searches
            if (state.bootstrap.savedSearches.isNotEmpty()) {
                HorizontalDivider(modifier = Modifier.padding(vertical = 8.dp))
                DrawerSectionHeader("智能搜索")
                state.bootstrap.savedSearches.forEach { saved ->
                    NavigationDrawerItem(
                        icon = { Icon(Icons.Outlined.SavedSearch, null, modifier = Modifier.size(20.dp)) },
                        label = {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.SpaceBetween,
                            ) {
                                Text(saved.name, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
                                IconButton(onClick = { onDeleteSavedSearch(saved.id) }, modifier = Modifier.size(28.dp)) {
                                    Icon(Icons.Outlined.Close, contentDescription = "Delete saved search", modifier = Modifier.size(16.dp))
                                }
                            }
                        },
                        selected = state.searchQuery == saved.query && state.currentView == "all",
                        onClick = { onApplySavedSearch(saved) },
                        modifier = Modifier.padding(horizontal = 12.dp),
                    )
                }
            }

            // Accounts + Expandable Folders (#10 Disambiguated)
            HorizontalDivider(modifier = Modifier.padding(vertical = 8.dp))
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 18.dp, vertical = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                Text("邮箱账号", style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                TextButton(onClick = onAddAccount, contentPadding = PaddingValues(horizontal = 8.dp)) {
                    Icon(Icons.Outlined.Add, null, modifier = Modifier.size(16.dp))
                    Spacer(Modifier.width(2.dp))
                    Text("添加", style = MaterialTheme.typography.labelMedium)
                }
            }

            state.bootstrap.accounts.forEach { acc ->
                val expanded = expandedAccounts[acc.id] == true
                val accColor = accountColorCompose(acc.color)
                val folders = state.bootstrap.foldersByAccount[acc.id].orEmpty()

                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 12.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    IconButton(
                        onClick = { expandedAccounts[acc.id] = !expanded },
                        modifier = Modifier.size(32.dp),
                    ) {
                        Icon(
                            if (expanded) Icons.Outlined.ExpandMore else Icons.Outlined.ChevronRight,
                            contentDescription = "Expand folders",
                            modifier = Modifier.size(18.dp),
                        )
                    }
                    Box(
                        modifier = Modifier
                            .size(10.dp)
                            .clip(CircleShape)
                            .background(accColor)
                    )
                    Spacer(Modifier.width(8.dp))
                    Column(
                        modifier = Modifier
                            .weight(1f)
                            .combinedClickable(
                                onClick = { onSelectView("unifiedInbox", acc.id, "", "") },
                                onLongClick = { onEditAccount(acc) },
                            )
                            .padding(vertical = 6.dp),
                    ) {
                        Text(
                            text = state.disambiguatedLabel(acc.id),
                            style = MaterialTheme.typography.bodyMedium,
                            fontWeight = FontWeight.Medium,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                        Text(
                            text = acc.emailAddress,
                            style = MaterialTheme.typography.labelSmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                    IconButton(onClick = { onEditAccount(acc) }, modifier = Modifier.size(30.dp)) {
                        Icon(Icons.Outlined.Settings, contentDescription = "Edit account", modifier = Modifier.size(16.dp))
                    }
                }

                if (expanded) {
                    folders.forEach { folder ->
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(start = 42.dp, end = 12.dp, top = 2.dp, bottom = 2.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            TextButton(
                                onClick = {
                                    onSelectView(
                                        "folder",
                                        acc.id,
                                        folder.id,
                                        L10n.folderDisplayName(lang, folder.role, folder.displayName),
                                    )
                                },
                                modifier = Modifier.weight(1f),
                                contentPadding = PaddingValues(horizontal = 8.dp, vertical = 4.dp),
                            ) {
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically,
                                ) {
                                    Text(
                                        L10n.folderDisplayName(lang, folder.role, folder.displayName),
                                        style = MaterialTheme.typography.bodySmall,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis,
                                    )
                                    if (folder.unreadCount > 0) {
                                        Text(
                                            "${folder.unreadCount}",
                                            style = MaterialTheme.typography.labelSmall,
                                            color = MaterialTheme.colorScheme.primary,
                                        )
                                    }
                                }
                            }
                            if (folder.role == "custom") {
                                IconButton(onClick = { onRenameFolder(folder) }, modifier = Modifier.size(26.dp)) {
                                    Icon(Icons.Outlined.Edit, contentDescription = "Rename", modifier = Modifier.size(14.dp))
                                }
                                IconButton(onClick = { onDeleteFolder(folder) }, modifier = Modifier.size(26.dp)) {
                                    Icon(Icons.Outlined.DeleteOutline, contentDescription = "Delete", modifier = Modifier.size(14.dp))
                                }
                            }
                        }
                    }
                    TextButton(
                        onClick = { onCreateFolder(acc) },
                        modifier = Modifier.padding(start = 46.dp),
                    ) {
                        Icon(Icons.Outlined.CreateNewFolder, null, modifier = Modifier.size(15.dp))
                        Spacer(Modifier.width(4.dp))
                        Text("新建自定义文件夹", style = MaterialTheme.typography.labelSmall)
                    }
                }
            }
            Spacer(Modifier.height(16.dp))
        }
    }
}

@Composable
private fun DrawerSectionHeader(title: String) {
    Text(
        text = title,
        style = MaterialTheme.typography.labelMedium,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        modifier = Modifier.padding(horizontal = 18.dp, vertical = 6.dp),
    )
}

@Composable
private fun DrawerNavItem(
    icon: ImageVector,
    label: String,
    badgeCount: Int,
    selected: Boolean,
    onClick: () -> Unit,
) {
    NavigationDrawerItem(
        icon = { Icon(icon, contentDescription = null, modifier = Modifier.size(20.dp)) },
        label = { Text(label, maxLines = 1, overflow = TextOverflow.Ellipsis) },
        badge = if (badgeCount > 0) {
            { Text(badgeCount.toString(), style = MaterialTheme.typography.labelSmall) }
        } else null,
        selected = selected,
        onClick = onClick,
        modifier = Modifier.padding(horizontal = 12.dp, vertical = 1.dp),
    )
}
