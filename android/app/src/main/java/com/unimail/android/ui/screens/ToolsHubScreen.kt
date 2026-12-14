package com.unimail.android.ui.screens

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material.icons.automirrored.outlined.InsertDriveFile
import androidx.compose.material.icons.automirrored.outlined.OpenInNew
import androidx.compose.material.icons.automirrored.outlined.Rule
import androidx.compose.material.icons.automirrored.outlined.ScheduleSend
import androidx.compose.material.icons.automirrored.outlined.Send
import androidx.compose.material.icons.filled.Star
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.unimail.android.data.*
import com.unimail.android.ui.ToolsSection
import com.unimail.android.ui.UniMailUiState
import com.unimail.android.ui.UniMailViewModel
import com.unimail.android.ui.theme.accountColorCompose

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
fun ToolsHubScreen(
    state: UniMailUiState,
    viewModel: UniMailViewModel,
    onOpenMessageById: (String) -> Unit,
) {
    var openSection by remember { mutableStateOf<ToolsSection?>(null) }

    BackHandler(enabled = openSection != null) {
        openSection = null
    }

    if (openSection != null) {
        val currentSec = openSection!!
        val title = when (currentSec) {
            ToolsSection.ATTACHMENTS -> "已缓存附件中心"
            ToolsSection.RULES -> "自动分类规则"
            ToolsSection.TEMPLATES -> "邮件发送模板"
            ToolsSection.CONTACTS -> "通讯录与 VIP"
            ToolsSection.SCHEDULED -> "定时发送队列"
        }
        Column(modifier = Modifier.fillMaxSize()) {
            TopAppBar(
                navigationIcon = {
                    IconButton(onClick = { openSection = null }) {
                        Icon(Icons.AutoMirrored.Outlined.ArrowBack, contentDescription = "返回工具箱")
                    }
                },
                title = { Text(title, maxLines = 1, overflow = TextOverflow.Ellipsis) },
            )
            HorizontalDivider(thickness = 0.5.dp)
            Box(modifier = Modifier.weight(1f)) {
                when (currentSec) {
                    ToolsSection.ATTACHMENTS -> CachedAttachmentsTab(state, viewModel, onOpenMessageById)
                    ToolsSection.RULES -> AutoRulesTab(state, viewModel)
                    ToolsSection.TEMPLATES -> TemplatesTab(state, viewModel)
                    ToolsSection.CONTACTS -> ContactsTab(state, viewModel)
                    ToolsSection.SCHEDULED -> ScheduledSendsTab(state, viewModel)
                }
            }
        }
        return
    }

    // Mobile-First 2-Column Tools Hub Grid (Zero clipped horizontal tabs!)
    val counts = state.bootstrap.counts
    val toolCards = listOf(
        ToolHubCardItem(
            section = ToolsSection.ATTACHMENTS,
            icon = Icons.Outlined.FolderZip,
            tint = Color(0xFF0D9488),
            title = "已缓存附件",
            subtitle = "同内容分组 · 搜原邮件",
            count = counts.attachments,
        ),
        ToolHubCardItem(
            section = ToolsSection.RULES,
            icon = Icons.AutoMirrored.Outlined.Rule,
            tint = Color(0xFF4F46E5),
            title = "自动规则",
            subtitle = "保存前只读命中预览",
            count = state.bootstrap.rules.size,
        ),
        ToolHubCardItem(
            section = ToolsSection.TEMPLATES,
            icon = Icons.Outlined.Description,
            tint = Color(0xFFEA580C),
            title = "发送模板",
            subtitle = "示例预览 · 变量一键填",
            count = state.bootstrap.templates.size,
        ),
        ToolHubCardItem(
            section = ToolsSection.CONTACTS,
            icon = Icons.Outlined.Contacts,
            tint = Color(0xFF16A34A),
            title = "通讯录",
            subtitle = "VIP 标记 · vCard 导出",
            count = state.bootstrap.contacts.size,
        ),
        ToolHubCardItem(
            section = ToolsSection.SCHEDULED,
            icon = Icons.AutoMirrored.Outlined.ScheduleSend,
            tint = Color(0xFF2563EB),
            title = "定时发送",
            subtitle = "管理待发队列与立即发",
            count = counts.scheduledSends,
        ),
    )

    Column(modifier = Modifier.fillMaxSize()) {
        TopAppBar(
            title = { Text("效率工具") },
        )
        Column(
            modifier = Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 16.dp, vertical = 8.dp)
                .padding(bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            toolCards.chunked(2).forEach { rowItems ->
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    rowItems.forEach { card ->
                        Surface(
                            onClick = {
                                viewModel.selectToolsSection(card.section)
                                openSection = card.section
                            },
                            shape = RoundedCornerShape(16.dp),
                            color = MaterialTheme.colorScheme.surface,
                            tonalElevation = 1.dp,
                            modifier = Modifier
                                .weight(1f)
                                .border(0.75.dp, MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.6f), RoundedCornerShape(16.dp)),
                        ) {
                            Column(
                                modifier = Modifier.padding(14.dp),
                                verticalArrangement = Arrangement.spacedBy(10.dp),
                            ) {
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically,
                                ) {
                                    Box(
                                        modifier = Modifier
                                            .size(40.dp)
                                            .clip(RoundedCornerShape(11.dp))
                                            .background(card.tint.copy(alpha = 0.14f)),
                                        contentAlignment = Alignment.Center,
                                    ) {
                                        Icon(card.icon, contentDescription = null, tint = card.tint, modifier = Modifier.size(22.dp))
                                    }
                                    Surface(
                                        shape = RoundedCornerShape(10.dp),
                                        color = card.tint.copy(alpha = 0.12f),
                                    ) {
                                        Text(
                                            text = "${card.count}",
                                            style = MaterialTheme.typography.labelMedium,
                                            fontWeight = FontWeight.SemiBold,
                                            color = card.tint,
                                            modifier = Modifier.padding(horizontal = 8.dp, vertical = 2.dp),
                                        )
                                    }
                                }
                                Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                    Text(card.title, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, maxLines = 1)
                                    Text(
                                        card.subtitle,
                                        style = MaterialTheme.typography.labelSmall,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis,
                                    )
                                }
                            }
                        }
                    }
                    if (rowItems.size == 1) {
                        Spacer(modifier = Modifier.weight(1f))
                    }
                }
            }
        }
    }
}

private data class ToolHubCardItem(
    val section: ToolsSection,
    val icon: androidx.compose.ui.graphics.vector.ImageVector,
    val tint: Color,
    val title: String,
    val subtitle: String,
    val count: Int,
)

// ============================================================================
// 1. CACHED ATTACHMENT CENTER (#02, #03, #04, #16)
// ============================================================================

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
private fun CachedAttachmentsTab(
    state: UniMailUiState,
    viewModel: UniMailViewModel,
    onOpenMessageById: (String) -> Unit,
) {
    val catalog = state.attachmentCatalog
    var searchText by remember(state.attachmentSearchQuery) { mutableStateOf(state.attachmentSearchQuery) }
    var showAccountFilterSheet by remember { mutableStateOf(false) }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(horizontal = 14.dp, vertical = 10.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        // Explicit "已缓存" header + "搜索含附件的邮件" button (#04)
        Surface(
            shape = RoundedCornerShape(14.dp),
            color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.55f),
            modifier = Modifier.fillMaxWidth(),
        ) {
            Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text("已缓存附件中心", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
                        Text(
                            "展示已下载到本地缓存的附件（共 ${catalog.totalCachedInScope} 个）",
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                    FilledTonalButton(
                        onClick = { viewModel.searchMessagesWithAttachments() },
                        contentPadding = PaddingValues(horizontal = 10.dp, vertical = 4.dp),
                    ) {
                        Icon(Icons.Outlined.Search, null, modifier = Modifier.size(15.dp))
                        Spacer(Modifier.width(4.dp))
                        Text("搜索含附件的邮件", style = MaterialTheme.typography.labelSmall)
                    }
                }
            }
        }

        // Search input + SHA-256 content grouping toggle (#03)
        OutlinedTextField(
            value = searchText,
            onValueChange = {
                searchText = it
                viewModel.loadAttachmentCatalog(search = it)
            },
            placeholder = { Text("按文件名、发件人或原邮件主题搜索...") },
            leadingIcon = { Icon(Icons.Outlined.Search, null) },
            trailingIcon = if (searchText.isNotBlank()) {
                {
                    IconButton(onClick = {
                        searchText = ""
                        viewModel.loadAttachmentCatalog(search = "")
                    }) { Icon(Icons.Outlined.Clear, contentDescription = "Clear") }
                }
            } else null,
            singleLine = true,
            shape = RoundedCornerShape(12.dp),
            modifier = Modifier.fillMaxWidth(),
        )

        // Category Row (5 items fit 100% cleanly on mobile width — ZERO clipping!)
        FlowRow(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(6.dp),
            verticalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            listOf("" to "全部", "文档" to "文档", "图片" to "图片", "压缩包" to "压缩包", "其他" to "其他").forEach { (cat, label) ->
                val selected = state.attachmentCategoryFilter == cat
                Surface(
                    onClick = { viewModel.loadAttachmentCatalog(category = cat) },
                    shape = RoundedCornerShape(16.dp),
                    color = if (selected) MaterialTheme.colorScheme.primaryContainer else Color.Transparent,
                    border = if (!selected) BorderStroke(0.75.dp, MaterialTheme.colorScheme.outlineVariant) else null,
                ) {
                    Text(
                        label,
                        style = MaterialTheme.typography.labelSmall,
                        fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
                        color = if (selected) MaterialTheme.colorScheme.onPrimaryContainer else MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.padding(horizontal = 11.dp, vertical = 6.dp),
                    )
                }
            }
        }

        // Compact Account Picker Pill + Group-By-Content Switch (Zero horizontal overflow!)
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            if (state.bootstrap.accounts.size > 1) {
                Surface(
                    onClick = { showAccountFilterSheet = true },
                    shape = RoundedCornerShape(16.dp),
                    color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.65f),
                    modifier = Modifier.widthIn(max = 170.dp),
                ) {
                    Row(
                        modifier = Modifier.padding(horizontal = 10.dp, vertical = 6.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(4.dp),
                    ) {
                        Text(
                            if (state.attachmentAccountFilter.isBlank()) "全部账号"
                            else state.disambiguatedLabel(state.attachmentAccountFilter),
                            style = MaterialTheme.typography.labelSmall,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.weight(1f, fill = false),
                        )
                        Icon(Icons.Outlined.KeyboardArrowDown, null, modifier = Modifier.size(14.dp))
                    }
                }
            } else {
                Spacer(Modifier.width(1.dp))
            }

            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp),
                modifier = Modifier.clickable { viewModel.toggleGroupAttachmentsByContent(!state.groupAttachmentsByContent) },
            ) {
                Text("同内容分组", style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                Switch(
                    checked = state.groupAttachmentsByContent,
                    onCheckedChange = { viewModel.toggleGroupAttachmentsByContent(it) },
                )
            }
        }

        if (showAccountFilterSheet) {
            ModalBottomSheet(onDismissRequest = { showAccountFilterSheet = false }) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 16.dp)
                        .padding(bottom = 28.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    Text("按账号筛选已缓存附件", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
                    Surface(
                        onClick = {
                            viewModel.loadAttachmentCatalog(accountId = "")
                            showAccountFilterSheet = false
                        },
                        shape = RoundedCornerShape(12.dp),
                        color = if (state.attachmentAccountFilter.isBlank()) MaterialTheme.colorScheme.primaryContainer.copy(alpha = 0.5f) else Color.Transparent,
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Row(modifier = Modifier.padding(12.dp), horizontalArrangement = Arrangement.SpaceBetween) {
                            Text("全部账号")
                            if (state.attachmentAccountFilter.isBlank()) Icon(Icons.Outlined.Check, null, modifier = Modifier.size(18.dp))
                        }
                    }
                    state.bootstrap.accounts.forEach { acc ->
                        val selected = state.attachmentAccountFilter == acc.id
                        Surface(
                            onClick = {
                                viewModel.loadAttachmentCatalog(accountId = acc.id)
                                showAccountFilterSheet = false
                            },
                            shape = RoundedCornerShape(12.dp),
                            color = if (selected) MaterialTheme.colorScheme.primaryContainer.copy(alpha = 0.5f) else Color.Transparent,
                            modifier = Modifier.fillMaxWidth(),
                        ) {
                            Row(modifier = Modifier.padding(12.dp), horizontalArrangement = Arrangement.SpaceBetween) {
                                Text(state.disambiguatedLabel(acc.id))
                                if (selected) Icon(Icons.Outlined.Check, null, modifier = Modifier.size(18.dp))
                            }
                        }
                    }
                }
            }
        }

        // Content List / Zero-result explanation (#02)
        if (state.isLoadingAttachments) {
            Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                CircularProgressIndicator()
            }
        } else if (catalog.items.isEmpty()) {
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(24.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.Center,
            ) {
                Icon(Icons.Outlined.FolderZip, null, modifier = Modifier.size(48.dp), tint = MaterialTheme.colorScheme.primary.copy(alpha = 0.5f))
                Spacer(Modifier.height(10.dp))
                if (catalog.totalCachedInScope > 0 && (state.attachmentCategoryFilter.isNotBlank() || state.attachmentSearchQuery.isNotBlank())) {
                    // #02 Zero-result category explanation + "查看全部 N 个已缓存附件"
                    Text(
                        text = if (state.attachmentCategoryFilter.isNotBlank())
                            "当前分类「${state.attachmentCategoryFilter}」下暂无已缓存附件"
                        else "没有符合当前搜索条件的已缓存附件",
                        style = MaterialTheme.typography.titleSmall,
                    )
                    Spacer(Modifier.height(6.dp))
                    Text(
                        "该账号范围内共有 ${catalog.totalCachedInScope} 个其他已缓存附件。",
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    Spacer(Modifier.height(14.dp))
                    FilledTonalButton(
                        onClick = {
                            searchText = ""
                            viewModel.loadAttachmentCatalog(category = "", search = "")
                        }
                    ) {
                        Text("查看全部 ${catalog.totalCachedInScope} 个已缓存附件")
                    }
                } else {
                    Text("暂无已缓存附件", style = MaterialTheme.typography.titleSmall)
                    Spacer(Modifier.height(6.dp))
                    Text(
                        "阅读含附件的邮件后，附件会自动缓存于此；你也可以直接搜索服务器含附件邮件。",
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    Spacer(Modifier.height(14.dp))
                    OutlinedButton(onClick = { viewModel.searchMessagesWithAttachments() }) {
                        Text("搜索含附件的邮件")
                    }
                }
            }
        } else if (state.groupAttachmentsByContent) {
            // #03 SHA-256 Grouped View
            val groups = remember(catalog.items) {
                catalog.items.groupBy { it.contentFingerprint.ifBlank { it.id } }.values.toList()
            }
            LazyColumn(
                verticalArrangement = Arrangement.spacedBy(8.dp),
                contentPadding = PaddingValues(bottom = 84.dp),
            ) {
                items(groups, key = { it.first().contentFingerprint.ifBlank { it.first().id } }) { group ->
                    val primary = group.first()
                    var expanded by remember(primary.id) { mutableStateOf(false) }
                    Surface(
                        shape = RoundedCornerShape(14.dp),
                        color = MaterialTheme.colorScheme.surface,
                        tonalElevation = 1.dp,
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(10.dp),
                            ) {
                                Icon(Icons.AutoMirrored.Outlined.InsertDriveFile, null, tint = MaterialTheme.colorScheme.primary)
                                Column(modifier = Modifier.weight(1f)) {
                                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                        Text(primary.filename, style = MaterialTheme.typography.titleSmall, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false))
                                        if (group.size > 1) {
                                            Surface(shape = RoundedCornerShape(6.dp), color = MaterialTheme.colorScheme.primaryContainer) {
                                                Text(
                                                    "×${group.size} 份相同内容",
                                                    style = MaterialTheme.typography.labelSmall,
                                                    color = MaterialTheme.colorScheme.onPrimaryContainer,
                                                    modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp),
                                                )
                                            }
                                        }
                                    }
                                    Text(
                                        "${primary.category} · ${formatByteSize(primary.size)} · SHA-256 ${primary.contentFingerprint.take(8)}",
                                        style = MaterialTheme.typography.labelSmall,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    )
                                }
                                IconButton(onClick = { viewModel.openAttachment(primary.id, primary.filename, primary.mimeType, false) }) {
                                    Icon(Icons.AutoMirrored.Outlined.OpenInNew, contentDescription = "打开附件")
                                }
                                if (group.size > 1) {
                                    IconButton(onClick = { expanded = !expanded }) {
                                        Icon(if (expanded) Icons.Outlined.ExpandLess else Icons.Outlined.ExpandMore, contentDescription = "展开来源邮件")
                                    }
                                } else {
                                    IconButton(
                                        onClick = { onOpenMessageById(primary.messageId) },
                                        modifier = Modifier.semantics { contentDescription = "打开原邮件" },
                                    ) {
                                        Icon(Icons.Outlined.Email, contentDescription = "打开原邮件")
                                    }
                                }
                            }
                            if (expanded || group.size == 1) {
                                group.forEach { item ->
                                    Row(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .clip(RoundedCornerShape(8.dp))
                                            .clickable { onOpenMessageById(item.messageId) }
                                            .padding(horizontal = 8.dp, vertical = 4.dp)
                                            .semantics(mergeDescendants = true) { contentDescription = "打开原邮件" },
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                    ) {
                                        Text(
                                            "${state.disambiguatedLabel(item.accountId)} · ${item.messageSubject.ifBlank { "(无主题)" }}",
                                            style = MaterialTheme.typography.bodySmall,
                                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis,
                                            modifier = Modifier.weight(1f),
                                        )
                                        Text(formatMessageDateShort(item.messageDate), style = MaterialTheme.typography.labelSmall)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        } else {
            LazyColumn(
                verticalArrangement = Arrangement.spacedBy(8.dp),
                contentPadding = PaddingValues(bottom = 84.dp),
            ) {
                items(catalog.items, key = { it.id }) { item ->
                    val accColor = accountColorCompose(state.accountById(item.accountId)?.color ?: "blue")
                    Surface(
                        shape = RoundedCornerShape(14.dp),
                        color = MaterialTheme.colorScheme.surface,
                        tonalElevation = 1.dp,
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(10.dp),
                            ) {
                                Icon(Icons.Outlined.AttachFile, null, tint = MaterialTheme.colorScheme.primary)
                                Column(modifier = Modifier.weight(1f)) {
                                    Text(item.filename, style = MaterialTheme.typography.titleSmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                    Text(
                                        "${item.category} · ${formatByteSize(item.size)} · ${formatMessageDateShort(item.messageDate)}",
                                        style = MaterialTheme.typography.labelSmall,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    )
                                }
                                IconButton(onClick = { viewModel.openAttachment(item.id, item.filename, item.mimeType, false) }) {
                                    Icon(Icons.AutoMirrored.Outlined.OpenInNew, contentDescription = "打开附件")
                                }
                                IconButton(onClick = { viewModel.openAttachment(item.id, item.filename, item.mimeType, true) }) {
                                    Icon(Icons.Outlined.Share, contentDescription = "分享附件")
                                }
                            }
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
                                    Surface(shape = RoundedCornerShape(6.dp), color = accColor.copy(alpha = 0.14f)) {
                                        Text(
                                            state.disambiguatedLabel(item.accountId),
                                            style = MaterialTheme.typography.labelSmall,
                                            color = accColor,
                                            modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp),
                                        )
                                    }
                                    Text(
                                        item.messageSubject.ifBlank { "(无主题)" },
                                        style = MaterialTheme.typography.bodySmall,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis,
                                    )
                                }
                                // #16 TalkBack contentDescription "打开原邮件"
                                TextButton(
                                    onClick = { onOpenMessageById(item.messageId) },
                                    contentPadding = PaddingValues(horizontal = 8.dp, vertical = 2.dp),
                                    modifier = Modifier.semantics { contentDescription = "打开原邮件" },
                                ) {
                                    Text("打开原邮件", style = MaterialTheme.typography.labelSmall)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

// ============================================================================
// 2. AUTO RULES WITH LIVE READ-ONLY DRY-RUN PREVIEW (#01)
// ============================================================================

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun AutoRulesTab(
    state: UniMailUiState,
    viewModel: UniMailViewModel,
) {
    var editingRule by remember { mutableStateOf<MailRule?>(null) }
    var showRuleEditor by remember { mutableStateOf(false) }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(horizontal = 14.dp, vertical = 10.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Button(
                onClick = {
                    editingRule = null
                    viewModel.clearRulePreview()
                    showRuleEditor = true
                },
                modifier = Modifier.weight(1f),
            ) {
                Icon(Icons.Outlined.Add, null, modifier = Modifier.size(18.dp))
                Spacer(Modifier.width(4.dp))
                Text("新建自动规则")
            }
            FilledTonalButton(
                onClick = { viewModel.runRulesNow() },
                enabled = state.bootstrap.rules.isNotEmpty(),
            ) {
                Icon(Icons.Outlined.PlayArrow, null, modifier = Modifier.size(18.dp))
                Spacer(Modifier.width(4.dp))
                Text("立即运行")
            }
        }

        if (state.bootstrap.rules.isEmpty()) {
            Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                Text("尚未配置自动分类规则", color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        } else {
            LazyColumn(
                verticalArrangement = Arrangement.spacedBy(8.dp),
                contentPadding = PaddingValues(bottom = 84.dp),
            ) {
                items(state.bootstrap.rules, key = { it.id }) { rule ->
                    Surface(
                        shape = RoundedCornerShape(14.dp),
                        color = MaterialTheme.colorScheme.surface,
                        tonalElevation = 1.dp,
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable {
                                    editingRule = rule
                                    viewModel.previewRuleDebounced(rule)
                                    showRuleEditor = true
                                }
                                .padding(14.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(10.dp),
                        ) {
                            Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                Text(rule.name.ifBlank { "未命名规则" }, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold)
                                val modeText = if (rule.matchMode == "all") "匹配全部" else "匹配任一"
                                Text(
                                    "$modeText [${rule.matchField}]：${rule.matchKeyword} → ${ruleActionLabel(rule.action)}",
                                    style = MaterialTheme.typography.bodySmall,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                )
                            }
                            Switch(
                                checked = rule.isEnabled,
                                onCheckedChange = { enabled ->
                                    viewModel.saveRule(rule.copy(isEnabled = enabled))
                                },
                            )
                            IconButton(onClick = { viewModel.deleteRule(rule.id) }) {
                                Icon(Icons.Outlined.DeleteOutline, contentDescription = "Delete rule")
                            }
                        }
                    }
                }
            }
        }
    }

    if (showRuleEditor) {
        RuleEditorSheet(
            initial = editingRule,
            state = state,
            viewModel = viewModel,
            onSave = { rule ->
                viewModel.saveRule(rule)
                showRuleEditor = false
            },
            onDismiss = {
                viewModel.clearRulePreview()
                showRuleEditor = false
            },
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
private fun RuleEditorSheet(
    initial: MailRule?,
    state: UniMailUiState,
    viewModel: UniMailViewModel,
    onSave: (MailRule) -> Unit,
    onDismiss: () -> Unit,
) {
    var name by remember(initial) { mutableStateOf(initial?.name.orEmpty()) }
    var accountId by remember(initial) { mutableStateOf(initial?.accountId.orEmpty()) }
    var matchField by remember(initial) { mutableStateOf(initial?.matchField ?: "any") }
    var matchMode by remember(initial) { mutableStateOf(initial?.matchMode ?: "any") }
    var matchKeyword by remember(initial) { mutableStateOf(initial?.matchKeyword.orEmpty()) }
    var action by remember(initial) { mutableStateOf(initial?.action ?: "archive") }

    fun draftRule(): MailRule = MailRule(
        id = initial?.id.orEmpty(),
        name = name.trim().ifBlank { "规则：$matchKeyword" },
        isEnabled = initial?.isEnabled ?: true,
        accountId = accountId,
        matchField = matchField,
        matchMode = matchMode,
        matchKeyword = matchKeyword,
        action = action,
        createdAt = initial?.createdAt?.takeIf { it.isNotBlank() },
    )

    // #01 Trigger live debounced dry-run preview whenever criteria change
    LaunchedEffect(accountId, matchField, matchMode, matchKeyword) {
        viewModel.previewRuleDebounced(draftRule())
    }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 18.dp)
                .padding(bottom = 32.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Text(if (initial == null) "新建自动规则" else "编辑自动规则", style = MaterialTheme.typography.titleLarge)

            OutlinedTextField(
                value = name,
                onValueChange = { name = it },
                label = { Text("规则名称") },
                placeholder = { Text("例如：自动归档验证码与账单") },
                singleLine = true,
                modifier = Modifier.fillMaxWidth(),
            )

            // Match Mode (Any vs All) (#01)
            Text("多关键词匹配方式（逗号分隔）", style = MaterialTheme.typography.labelMedium)
            SingleChoiceSegmentedButtonRow(modifier = Modifier.fillMaxWidth()) {
                SegmentedButton(
                    selected = matchMode == "any",
                    onClick = { matchMode = "any" },
                    shape = SegmentedButtonDefaults.itemShape(0, 2),
                ) { Text("匹配任一关键词") }
                SegmentedButton(
                    selected = matchMode == "all",
                    onClick = { matchMode = "all" },
                    shape = SegmentedButtonDefaults.itemShape(1, 2),
                ) { Text("同时匹配全部") }
            }

            // Match Field
            FlowRow(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                listOf("any" to "全部字段", "from" to "发件人", "subject" to "主题", "body" to "正文").forEach { (k, lbl) ->
                    FilterChip(selected = matchField == k, onClick = { matchField = k }, label = { Text(lbl) })
                }
            }

            OutlinedTextField(
                value = matchKeyword,
                onValueChange = { matchKeyword = it },
                label = { Text("关键词（可用逗号分隔多个）") },
                placeholder = { Text("例如：发票, receipt, 账单") },
                singleLine = true,
                modifier = Modifier.fillMaxWidth(),
            )

            // Action
            Text("命中后执行动作", style = MaterialTheme.typography.labelMedium)
            FlowRow(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                listOf("mark_read", "star", "archive", "delete").forEach { act ->
                    FilterChip(selected = action == act, onClick = { action = act }, label = { Text(ruleActionLabel(act)) })
                }
            }

            // Account Scope
            if (state.bootstrap.accounts.size > 1) {
                Text("作用账号范围", style = MaterialTheme.typography.labelMedium)
                FlowRow(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalArrangement = Arrangement.spacedBy(4.dp),
                ) {
                    FilterChip(selected = accountId.isBlank(), onClick = { accountId = "" }, label = { Text("全部账号") })
                    state.bootstrap.accounts.forEach { acc ->
                        FilterChip(
                            selected = accountId == acc.id,
                            onClick = { accountId = acc.id },
                            label = { Text(state.disambiguatedLabel(acc.id)) },
                        )
                    }
                }
            }

            // #01 Real-Time Read-Only Dry-Run Preview Card
            Surface(
                shape = RoundedCornerShape(14.dp),
                color = MaterialTheme.colorScheme.primaryContainer.copy(alpha = 0.42f),
                modifier = Modifier.fillMaxWidth(),
            ) {
                Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text("只读试运行预览（不改动邮件）", style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.primary)
                        if (state.isPreviewingRule) {
                            CircularProgressIndicator(modifier = Modifier.size(16.dp), strokeWidth = 2.dp)
                        }
                    }
                    val preview = state.rulePreviewResult
                    if (matchKeyword.isBlank()) {
                        Text("输入关键词后将实时预览当前收件箱中的命中数量与样例邮件。", style = MaterialTheme.typography.bodySmall)
                    } else if (preview != null) {
                        Text(
                            "预计命中 ${preview.matchCount} 封邮件（模式：${if (preview.matchMode == "all") "全部命中" else "任一命中"}）",
                            style = MaterialTheme.typography.titleSmall,
                            fontWeight = FontWeight.SemiBold,
                        )
                        if (preview.matchedAccountIds.isNotEmpty()) {
                            Text(
                                "涉及账号：${preview.matchedAccountIds.joinToString("、") { state.disambiguatedLabel(it) }}",
                                style = MaterialTheme.typography.labelSmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                        }
                        preview.sampleMessages.take(5).forEach { sample ->
                            Text(
                                "• ${sample.from.displayName()} — ${sample.subject.ifBlank { "(无主题)" }}",
                                style = MaterialTheme.typography.bodySmall,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                    } else if (!state.isPreviewingRule) {
                        Text(
                            "暂未命中收件箱邮件，请尝试调整关键词或匹配范围。",
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                }
            }

            Button(
                onClick = { onSave(draftRule()) },
                enabled = matchKeyword.isNotBlank(),
                modifier = Modifier.fillMaxWidth(),
            ) {
                Text("保存规则")
            }
        }
    }
}

private fun ruleActionLabel(action: String): String = when (action) {
    "mark_read" -> "标为已读"
    "star" -> "加星标"
    "archive" -> "自动归档"
    "move_to_folder" -> "移动文件夹"
    "delete" -> "移至废纸篓"
    else -> action
}

// ============================================================================
// 3. TEMPLATES — READ-ONLY SAMPLE PREVIEW vs EDIT / EDIT COPY (#06, #08)
// ============================================================================

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun TemplatesTab(
    state: UniMailUiState,
    viewModel: UniMailViewModel,
) {
    var previewingTemplate by remember { mutableStateOf<MailTemplate?>(null) }
    var editingTemplate by remember { mutableStateOf<MailTemplate?>(null) }
    var showEditor by remember { mutableStateOf(false) }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(horizontal = 14.dp, vertical = 10.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Button(
            onClick = {
                editingTemplate = null
                showEditor = true
            },
            modifier = Modifier.fillMaxWidth(),
        ) {
            Icon(Icons.Outlined.Add, null, modifier = Modifier.size(18.dp))
            Spacer(Modifier.width(4.dp))
            Text("新建自定义模板")
        }

        LazyColumn(
            verticalArrangement = Arrangement.spacedBy(8.dp),
            contentPadding = PaddingValues(bottom = 84.dp),
        ) {
            items(state.bootstrap.templates, key = { it.id }) { tpl ->
                Surface(
                    onClick = { previewingTemplate = tpl },
                    shape = RoundedCornerShape(14.dp),
                    color = MaterialTheme.colorScheme.surface,
                    tonalElevation = 1.dp,
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                                Text(tpl.name, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold)
                                if (tpl.isBuiltIn) {
                                    Surface(shape = RoundedCornerShape(6.dp), color = MaterialTheme.colorScheme.secondaryContainer) {
                                        Text("内置", style = MaterialTheme.typography.labelSmall, modifier = Modifier.padding(horizontal = 6.dp, vertical = 1.dp))
                                    }
                                }
                            }
                            Text(tpl.category, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.primary)
                        }
                        Text(tpl.subject, style = MaterialTheme.typography.bodySmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        if (tpl.placeholders.isNotEmpty()) {
                            Text(
                                "变量：${tpl.placeholders.joinToString(" · ") { "{{$it}}" }}",
                                style = MaterialTheme.typography.labelSmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                    }
                }
            }
        }
    }

    // #06 Read-Only Sample Preview Sheet
    previewingTemplate?.let { tpl ->
        ModalBottomSheet(onDismissRequest = { previewingTemplate = null }) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = 18.dp)
                    .padding(bottom = 32.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text(tpl.name, style = MaterialTheme.typography.titleLarge)
                        Text(
                            if (tpl.isBuiltIn) "内置模板（只读示例预览）" else "自定义模板（只读示例预览）",
                            style = MaterialTheme.typography.labelSmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                    if (!tpl.isBuiltIn) {
                        IconButton(onClick = {
                            viewModel.deleteTemplate(tpl.id)
                            previewingTemplate = null
                        }) {
                            Icon(Icons.Outlined.DeleteOutline, contentDescription = "Delete template", tint = MaterialTheme.colorScheme.error)
                        }
                    }
                }

                Surface(
                    shape = RoundedCornerShape(14.dp),
                    color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.5f),
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text("主题示例：${tpl.sampleSubject.ifBlank { tpl.subject }}", style = MaterialTheme.typography.titleSmall)
                        HorizontalDivider()
                        Text(tpl.sampleBody.ifBlank { tpl.body }, style = MaterialTheme.typography.bodySmall)
                    }
                }

                Row(horizontalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.fillMaxWidth()) {
                    OutlinedButton(
                        onClick = {
                            // #06 Built-in protection: editing a built-in creates an editable copy
                            editingTemplate = if (tpl.isBuiltIn) {
                                tpl.copy(id = "", name = "${tpl.name}（副本）", isBuiltIn = false, category = "自定义")
                            } else tpl
                            previewingTemplate = null
                            showEditor = true
                        },
                        modifier = Modifier.weight(1f),
                    ) {
                        Text(if (tpl.isBuiltIn) "编辑副本" else "编辑模板")
                    }
                    Button(
                        onClick = {
                            previewingTemplate = null
                            viewModel.openNewCompose(template = tpl)
                        },
                        modifier = Modifier.weight(1f),
                    ) {
                        Text("使用此模板写信")
                    }
                }
            }
        }
    }

    if (showEditor) {
        TemplateEditorSheet(
            initial = editingTemplate,
            state = state,
            onSave = { tpl ->
                viewModel.saveTemplate(tpl)
                showEditor = false
            },
            onDismiss = { showEditor = false },
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
private fun TemplateEditorSheet(
    initial: MailTemplate?,
    state: UniMailUiState,
    onSave: (MailTemplate) -> Unit,
    onDismiss: () -> Unit,
) {
    var name by remember(initial) { mutableStateOf(initial?.name.orEmpty()) }
    var category by remember(initial) { mutableStateOf(initial?.category ?: "自定义") }
    var subject by remember(initial) { mutableStateOf(initial?.subject.orEmpty()) }
    var body by remember(initial) { mutableStateOf(initial?.body.orEmpty()) }
    var defaultAccountId by remember(initial) { mutableStateOf(initial?.defaultAccountId.orEmpty()) }
    var defaultSenderName by remember(initial) { mutableStateOf(initial?.defaultSenderName.orEmpty()) }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 18.dp)
                .padding(bottom = 32.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Text(if (initial?.id.isNullOrBlank()) "保存自定义模板" else "编辑模板", style = MaterialTheme.typography.titleLarge)
            OutlinedTextField(value = name, onValueChange = { name = it }, label = { Text("模板名称") }, singleLine = true, modifier = Modifier.fillMaxWidth())
            OutlinedTextField(value = category, onValueChange = { category = it }, label = { Text("分类") }, singleLine = true, modifier = Modifier.fillMaxWidth())
            OutlinedTextField(value = subject, onValueChange = { subject = it }, label = { Text("主题（支持 {{变量}}）") }, singleLine = true, modifier = Modifier.fillMaxWidth())
            OutlinedTextField(value = body, onValueChange = { body = it }, label = { Text("正文（支持 {{收件人}} {{日期}} {{发件人}} 等）") }, minLines = 5, modifier = Modifier.fillMaxWidth())

            // #08 Optional default account & default sign-off name
            if (state.bootstrap.accounts.isNotEmpty()) {
                Text("默认发件账号（可选）", style = MaterialTheme.typography.labelMedium)
                FlowRow(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalArrangement = Arrangement.spacedBy(4.dp),
                ) {
                    FilterChip(selected = defaultAccountId.isBlank(), onClick = { defaultAccountId = "" }, label = { Text("跟随当前") })
                    state.bootstrap.accounts.forEach { acc ->
                        FilterChip(
                            selected = defaultAccountId == acc.id,
                            onClick = { defaultAccountId = acc.id },
                            label = { Text(state.disambiguatedLabel(acc.id)) },
                        )
                    }
                }
            }
            OutlinedTextField(
                value = defaultSenderName,
                onValueChange = { defaultSenderName = it },
                label = { Text("默认落款称呼（可选，留空自动使用账号昵称）") },
                singleLine = true,
                modifier = Modifier.fillMaxWidth(),
            )

            Button(
                onClick = {
                    onSave(
                        MailTemplate(
                            id = initial?.id.orEmpty(),
                            name = name.trim(),
                            category = category.trim().ifBlank { "自定义" },
                            subject = subject,
                            body = body,
                            isBuiltIn = false,
                            defaultAccountId = defaultAccountId,
                            defaultSenderName = defaultSenderName.trim(),
                        )
                    )
                },
                enabled = name.isNotBlank() && (subject.isNotBlank() || body.isNotBlank()),
                modifier = Modifier.fillMaxWidth(),
            ) {
                Text("保存模板")
            }
        }
    }
}

// ============================================================================
// 4. CONTACTS & VCARD EXPORT
// ============================================================================

@Composable
private fun ContactsTab(
    state: UniMailUiState,
    viewModel: UniMailViewModel,
) {
    var search by remember { mutableStateOf("") }
    var vipOnly by remember { mutableStateOf(false) }
    var editingContact by remember { mutableStateOf<ContactSummary?>(null) }
    var showAddDialog by remember { mutableStateOf(false) }

    val filtered = remember(state.bootstrap.contacts, search, vipOnly) {
        val q = search.trim().lowercase()
        state.bootstrap.contacts.filter { c ->
            (!vipOnly || c.isVip) &&
                (q.isEmpty() || c.name.lowercase().contains(q) || c.address.lowercase().contains(q) || c.groupName.lowercase().contains(q))
        }
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(horizontal = 14.dp, vertical = 10.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
            Button(
                onClick = {
                    editingContact = null
                    showAddDialog = true
                },
                modifier = Modifier.weight(1f),
            ) {
                Icon(Icons.Outlined.PersonAdd, null, modifier = Modifier.size(18.dp))
                Spacer(Modifier.width(4.dp))
                Text("新增联系人")
            }
            OutlinedButton(onClick = { viewModel.exportContactsVCard() }) {
                Icon(Icons.Outlined.Share, null, modifier = Modifier.size(18.dp))
                Spacer(Modifier.width(4.dp))
                Text("导出 vCard")
            }
        }

        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            OutlinedTextField(
                value = search,
                onValueChange = { search = it },
                placeholder = { Text("搜索姓名、邮箱或分组") },
                leadingIcon = { Icon(Icons.Outlined.Search, null) },
                singleLine = true,
                shape = RoundedCornerShape(12.dp),
                modifier = Modifier.weight(1f),
            )
            FilterChip(selected = vipOnly, onClick = { vipOnly = !vipOnly }, label = { Text("仅 VIP") })
        }

        LazyColumn(
            verticalArrangement = Arrangement.spacedBy(8.dp),
            contentPadding = PaddingValues(bottom = 84.dp),
        ) {
            items(filtered, key = { it.id.ifBlank { it.address } }) { contact ->
                Surface(
                    onClick = {
                        editingContact = contact
                        showAddDialog = true
                    },
                    shape = RoundedCornerShape(14.dp),
                    color = MaterialTheme.colorScheme.surface,
                    tonalElevation = 1.dp,
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Row(
                        modifier = Modifier.padding(12.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(10.dp),
                    ) {
                        Box(
                            modifier = Modifier
                                .size(38.dp)
                                .clip(CircleShape)
                                .background(MaterialTheme.colorScheme.primaryContainer),
                            contentAlignment = Alignment.Center,
                        ) {
                            Text(
                                EmailAddress(contact.name, contact.address).initials(),
                                fontWeight = FontWeight.Bold,
                                color = MaterialTheme.colorScheme.onPrimaryContainer,
                            )
                        }
                        Column(modifier = Modifier.weight(1f)) {
                            Text(contact.name.ifBlank { contact.address }, style = MaterialTheme.typography.titleSmall)
                            Text("${contact.address} · ${contact.groupName}", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                        IconButton(onClick = { viewModel.toggleVipContact(contact.address) }) {
                            Icon(
                                if (contact.isVip) Icons.Filled.Star else Icons.Outlined.StarBorder,
                                contentDescription = "Toggle VIP",
                                tint = if (contact.isVip) Color(0xFFF59E0B) else MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                        }
                        if (contact.isSaved && contact.id.isNotBlank()) {
                            IconButton(onClick = { viewModel.deleteContact(contact.id) }) {
                                Icon(Icons.Outlined.DeleteOutline, contentDescription = "Delete contact")
                            }
                        }
                    }
                }
            }
        }
    }

    if (showAddDialog) {
        var cName by remember(editingContact) { mutableStateOf(editingContact?.name.orEmpty()) }
        var cAddr by remember(editingContact) { mutableStateOf(editingContact?.address.orEmpty()) }
        var cGroup by remember(editingContact) { mutableStateOf(editingContact?.groupName ?: "默认分组") }
        var cNote by remember(editingContact) { mutableStateOf(editingContact?.note.orEmpty()) }
        var cVip by remember(editingContact) { mutableStateOf(editingContact?.isVip ?: false) }

        AlertDialog(
            onDismissRequest = { showAddDialog = false },
            title = { Text(if (editingContact == null) "新增联系人" else "编辑联系人") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedTextField(value = cName, onValueChange = { cName = it }, label = { Text("姓名") }, singleLine = true)
                    OutlinedTextField(value = cAddr, onValueChange = { cAddr = it }, label = { Text("邮箱地址") }, singleLine = true)
                    OutlinedTextField(value = cGroup, onValueChange = { cGroup = it }, label = { Text("分组") }, singleLine = true)
                    OutlinedTextField(value = cNote, onValueChange = { cNote = it }, label = { Text("备注") }, maxLines = 2)
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween, modifier = Modifier.fillMaxWidth()) {
                        Text("VIP 重要联系人")
                        Switch(checked = cVip, onCheckedChange = { cVip = it })
                    }
                }
            },
            confirmButton = {
                TextButton(
                    onClick = {
                        viewModel.saveContact(
                            SaveContactRequest(
                                id = editingContact?.id.orEmpty(),
                                address = cAddr.trim(),
                                name = cName.trim(),
                                groupName = cGroup.trim().ifBlank { "默认分组" },
                                note = cNote.trim(),
                                isVip = cVip,
                            )
                        )
                        showAddDialog = false
                    },
                    enabled = cAddr.contains("@"),
                ) { Text("保存") }
            },
            dismissButton = {
                TextButton(onClick = { showAddDialog = false }) { Text("取消") }
            },
        )
    }
}

// ============================================================================
// 5. SCHEDULED SENDS
// ============================================================================

@Composable
private fun ScheduledSendsTab(
    state: UniMailUiState,
    viewModel: UniMailViewModel,
) {
    val jobs = state.bootstrap.scheduledSends
    if (jobs.isEmpty()) {
        Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            Text("当前没有待发送的定时邮件", color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        return
    }
    LazyColumn(
        modifier = Modifier
            .fillMaxSize()
            .padding(horizontal = 14.dp, vertical = 10.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
        contentPadding = PaddingValues(bottom = 84.dp),
    ) {
        items(jobs, key = { it.id }) { job ->
            Surface(
                shape = RoundedCornerShape(14.dp),
                color = MaterialTheme.colorScheme.surface,
                tonalElevation = 1.dp,
                modifier = Modifier.fillMaxWidth(),
            ) {
                Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(job.subject.ifBlank { "(无主题)" }, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold)
                    Text("收件人：${job.recipientSummary}", style = MaterialTheme.typography.bodySmall)
                    Text("预定发送：${formatMessageDateFull(job.scheduledAt)}", style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.primary)
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        FilledTonalButton(onClick = { viewModel.sendScheduledNow(job.id) }) {
                            Icon(Icons.AutoMirrored.Outlined.Send, null, modifier = Modifier.size(15.dp))
                            Spacer(Modifier.width(4.dp))
                            Text("立即发送")
                        }
                        OutlinedButton(onClick = { viewModel.cancelScheduledSend(job.id) }) {
                            Text("取消定时")
                        }
                    }
                }
            }
        }
    }
}
