package com.unimail.android.ui.screens

import android.annotation.SuppressLint
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.isSystemInDarkTheme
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
import androidx.compose.material.icons.automirrored.outlined.Forward
import androidx.compose.material.icons.automirrored.outlined.Label
import androidx.compose.material.icons.automirrored.outlined.Reply
import androidx.compose.material.icons.automirrored.outlined.ReplyAll
import androidx.compose.material.icons.automirrored.outlined.Send
import androidx.compose.material.icons.automirrored.outlined.StickyNote2
import androidx.compose.material.icons.filled.Star
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import com.unimail.android.data.*
import com.unimail.android.ui.ComposeMode
import com.unimail.android.ui.UniMailUiState
import com.unimail.android.ui.UniMailViewModel
import com.unimail.android.ui.theme.accountColorCompose
import com.unimail.android.ui.theme.labelColorCompose
import java.time.Instant
import java.time.temporal.ChronoUnit

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
fun MessageDetailScreen(
    state: UniMailUiState,
    viewModel: UniMailViewModel,
    onBack: () -> Unit,
) {
    val detail = state.messageDetail
    val message = detail?.message
    val clipboard = LocalClipboardManager.current

    var foldQuotedHistory by remember(message?.id) { mutableStateOf(true) }
    var showTranslateSheet by remember(message?.id) { mutableStateOf(false) }
    var showAttachmentsSheet by remember(message?.id) { mutableStateOf(false) }
    var showCalendarSheet by remember(message?.id) { mutableStateOf(false) }
    var showTrackerDomains by remember(message?.id) { mutableStateOf(false) }
    var showUnsubscribeConfirm by remember { mutableStateOf(false) }
    var showNoteDialog by remember { mutableStateOf(false) }
    var showLabelDialog by remember { mutableStateOf(false) }
    var showSnoozeDialog by remember { mutableStateOf(false) }
    var showMoreActionsSheet by remember { mutableStateOf(false) }
    var showRecipientsDetail by remember { mutableStateOf(false) }

    var isQuickReplyExpanded by remember(message?.id) { mutableStateOf(false) }
    var quickReplyText by remember(message?.id) { mutableStateOf("") }
    var quickReplyAccountId by remember(message?.id) {
        mutableStateOf(message?.accountId ?: state.bootstrap.accounts.firstOrNull()?.id.orEmpty())
    }
    var showQuickReplyAccountSheet by remember { mutableStateOf(false) }

    val isDark = when (state.bootstrap.preferences.appearance) {
        "dark" -> true
        "light" -> false
        else -> isSystemInDarkTheme()
    }

    Scaffold(
        topBar = {
            TopAppBar(
                navigationIcon = {
                    IconButton(onClick = onBack) {
                        Icon(Icons.AutoMirrored.Outlined.ArrowBack, contentDescription = "返回")
                    }
                },
                title = {},
                actions = {
                    if (message != null) {
                        IconButton(onClick = { viewModel.toggleStar(message) }) {
                            Icon(
                                if (message.isStarred) Icons.Filled.Star else Icons.Outlined.StarBorder,
                                contentDescription = "星标",
                                tint = if (message.isStarred) Color(0xFFF59E0B) else LocalContentColor.current,
                            )
                        }
                        IconButton(onClick = { viewModel.archiveMessage(message) }) {
                            Icon(Icons.Outlined.Archive, contentDescription = "归档")
                        }
                        IconButton(onClick = { viewModel.deleteMessage(message) }) {
                            Icon(Icons.Outlined.DeleteOutline, contentDescription = "删除")
                        }
                        IconButton(onClick = { showMoreActionsSheet = true }) {
                            Icon(Icons.Outlined.MoreVert, contentDescription = "更多操作")
                        }
                    }
                },
            )
        },
        bottomBar = {
            // Slim 1-row Quick-Reply Bar (~56dp at rest; expands cleanly when user taps to reply)
            if (message != null) {
                Surface(
                    tonalElevation = 2.dp,
                    shadowElevation = 4.dp,
                    modifier = Modifier.imePadding(),
                ) {
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .navigationBarsPadding()
                            .padding(horizontal = 12.dp, vertical = 7.dp),
                        verticalArrangement = Arrangement.spacedBy(6.dp),
                    ) {
                        if (!isQuickReplyExpanded && quickReplyText.isBlank()) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(8.dp),
                            ) {
                                Surface(
                                    onClick = { isQuickReplyExpanded = true },
                                    shape = RoundedCornerShape(20.dp),
                                    color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.65f),
                                    modifier = Modifier
                                        .weight(1f)
                                        .height(40.dp),
                                ) {
                                    Row(
                                        modifier = Modifier.padding(horizontal = 14.dp),
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                                    ) {
                                        Icon(
                                            Icons.AutoMirrored.Outlined.Reply,
                                            contentDescription = null,
                                            modifier = Modifier.size(16.dp),
                                            tint = MaterialTheme.colorScheme.onSurfaceVariant,
                                        )
                                        Text(
                                            text = "快速回复 ${message.from.displayName()}...",
                                            style = MaterialTheme.typography.bodySmall,
                                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis,
                                        )
                                    }
                                }
                                IconButton(
                                    onClick = { viewModel.openReplyOrForward(message, ComposeMode.REPLY_ALL) },
                                    modifier = Modifier.size(38.dp),
                                ) {
                                    Icon(Icons.AutoMirrored.Outlined.ReplyAll, contentDescription = "全部回复", modifier = Modifier.size(20.dp))
                                }
                                IconButton(
                                    onClick = { viewModel.openReplyOrForward(message, ComposeMode.FORWARD) },
                                    modifier = Modifier.size(38.dp),
                                ) {
                                    Icon(Icons.AutoMirrored.Outlined.Forward, contentDescription = "转发", modifier = Modifier.size(20.dp))
                                }
                            }
                        } else {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.SpaceBetween,
                            ) {
                                val activeAcc = state.accountById(quickReplyAccountId)
                                val accColor = accountColorCompose(activeAcc?.color ?: "blue")
                                Surface(
                                    onClick = { showQuickReplyAccountSheet = true },
                                    shape = RoundedCornerShape(14.dp),
                                    color = accColor.copy(alpha = 0.14f),
                                    modifier = Modifier.widthIn(max = 200.dp),
                                ) {
                                    Row(
                                        modifier = Modifier.padding(horizontal = 9.dp, vertical = 4.dp),
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(5.dp),
                                    ) {
                                        Box(modifier = Modifier.size(7.dp).clip(CircleShape).background(accColor))
                                        Text(
                                            "发件：${state.disambiguatedLabel(quickReplyAccountId)}",
                                            style = MaterialTheme.typography.labelSmall,
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis,
                                        )
                                        Icon(Icons.Outlined.KeyboardArrowDown, null, modifier = Modifier.size(14.dp))
                                    }
                                }
                                Row(horizontalArrangement = Arrangement.spacedBy(2.dp), verticalAlignment = Alignment.CenterVertically) {
                                    TextButton(
                                        onClick = { viewModel.openReplyOrForward(message, ComposeMode.REPLY) },
                                        contentPadding = PaddingValues(horizontal = 8.dp, vertical = 2.dp),
                                    ) { Text("完整回复", style = MaterialTheme.typography.labelSmall) }
                                    IconButton(
                                        onClick = { isQuickReplyExpanded = false },
                                        modifier = Modifier.size(28.dp),
                                    ) { Icon(Icons.Outlined.KeyboardArrowDown, contentDescription = "收起回复栏", modifier = Modifier.size(18.dp)) }
                                }
                            }
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(8.dp),
                            ) {
                                OutlinedTextField(
                                    value = quickReplyText,
                                    onValueChange = { quickReplyText = it },
                                    placeholder = { Text("回复 ${message.from.displayName()}...", style = MaterialTheme.typography.bodySmall) },
                                    maxLines = 3,
                                    shape = RoundedCornerShape(18.dp),
                                    modifier = Modifier.weight(1f),
                                )
                                FilledIconButton(
                                    onClick = {
                                        viewModel.sendQuickReply(message, quickReplyAccountId, quickReplyText)
                                        quickReplyText = ""
                                        isQuickReplyExpanded = false
                                    },
                                    enabled = quickReplyText.isNotBlank(),
                                ) {
                                    Icon(Icons.AutoMirrored.Outlined.Send, contentDescription = "发送回复")
                                }
                            }
                        }
                    }
                }
            }
        },
    ) { innerPadding ->
        if (state.isLoadingDetail || detail == null || message == null) {
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(innerPadding),
                contentAlignment = Alignment.Center,
            ) {
                CircularProgressIndicator()
            }
            return@Scaffold
        }

        val acc = state.accountById(message.accountId)
        val accColor = accountColorCompose(acc?.color ?: "blue")
        val visibleAttachments = message.attachments.filter { !it.isInline }
        val totalCorr = maxOf(detail.sameSubjectCount, detail.sameSenderCount)
        val isTodoItem = !message.snoozeUntil.isNullOrBlank() || message.label.isNotBlank() || message.note.isNotBlank()

        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding)
                .verticalScroll(rememberScrollState()),
        ) {
            // Compact Editorial Header (Subject + 1-Line Sender Strip — Zero Card Bloat so Body Shows Above the Fold!)
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 4.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Text(
                    text = message.subject.ifBlank { "(无主题)" },
                    style = MaterialTheme.typography.titleLarge,
                    fontWeight = FontWeight.Bold,
                    maxLines = 3,
                    overflow = TextOverflow.Ellipsis,
                )

                // Single Compact Tappable Sender Row
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(10.dp))
                        .clickable { showRecipientsDetail = !showRecipientsDetail }
                        .padding(vertical = 2.dp),
                    verticalArrangement = Arrangement.spacedBy(4.dp),
                ) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(10.dp),
                    ) {
                        Box(
                            modifier = Modifier
                                .size(34.dp)
                                .clip(CircleShape)
                                .background(accColor.copy(alpha = 0.16f)),
                            contentAlignment = Alignment.Center,
                        ) {
                            Text(
                                message.from.initials(),
                                style = MaterialTheme.typography.labelMedium,
                                color = accColor,
                                fontWeight = FontWeight.Bold,
                            )
                        }
                        Column(modifier = Modifier.weight(1f)) {
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(6.dp),
                            ) {
                                Text(
                                    message.from.displayName(),
                                    style = MaterialTheme.typography.titleSmall,
                                    fontWeight = FontWeight.SemiBold,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                    modifier = Modifier.weight(1f, fill = false),
                                )
                                Text(
                                    formatMessageDateShort(message.date),
                                    style = MaterialTheme.typography.labelSmall,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                )
                            }
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(5.dp),
                            ) {
                                Box(modifier = Modifier.size(6.dp).clip(CircleShape).background(accColor))
                                Text(
                                    "${state.disambiguatedLabel(message.accountId)} · ${message.from.address}",
                                    style = MaterialTheme.typography.labelSmall,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                    modifier = Modifier.weight(1f, fill = false),
                                )
                                Icon(
                                    if (showRecipientsDetail) Icons.Outlined.ExpandLess else Icons.Outlined.ExpandMore,
                                    contentDescription = "展开收件人详情",
                                    modifier = Modifier.size(14.dp),
                                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                                )
                            }
                        }
                    }

                    AnimatedVisibility(visible = showRecipientsDetail) {
                        Surface(
                            shape = RoundedCornerShape(10.dp),
                            color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.5f),
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(top = 4.dp),
                        ) {
                            Column(
                                modifier = Modifier.padding(10.dp),
                                verticalArrangement = Arrangement.spacedBy(3.dp),
                            ) {
                                Text("时间：${formatMessageDateFull(message.date)}", style = MaterialTheme.typography.labelSmall)
                                Text("发件人：${message.from.formatted()}", style = MaterialTheme.typography.labelSmall)
                                if (message.to.isNotEmpty()) {
                                    Text("收件人：${message.to.joinToString(", ") { it.formatted() }}", style = MaterialTheme.typography.labelSmall)
                                }
                                if (message.cc.isNotEmpty()) {
                                    Text("抄送：${message.cc.joinToString(", ") { it.formatted() }}", style = MaterialTheme.typography.labelSmall)
                                }
                            }
                        }
                    }
                }

                // Ultra-Compact Inline Pill Strip (FlowRow — wraps cleanly, ZERO overflow, ~30dp tall so Body Starts Immediately!)
                FlowRow(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    if (isTodoItem) {
                        ReaderCompactPill(
                            text = "标记完成",
                            icon = Icons.Outlined.TaskAlt,
                            containerColor = Color(0xFF10B981).copy(alpha = 0.14f),
                            contentColor = Color(0xFF047857),
                            onClick = { viewModel.completeTodo(message) },
                        )
                    }
                    if (message.label.isNotBlank()) {
                        val lc = labelColorCompose(message.label)
                        ReaderCompactPill(
                            text = message.label,
                            containerColor = lc.copy(alpha = 0.14f),
                            contentColor = lc,
                            onClick = { showLabelDialog = true },
                        )
                    }
                    if (!message.snoozeUntil.isNullOrBlank()) {
                        ReaderCompactPill(
                            text = "提醒 ${formatMessageDateShort(message.snoozeUntil)}",
                            icon = Icons.Outlined.Alarm,
                            containerColor = MaterialTheme.colorScheme.tertiaryContainer.copy(alpha = 0.7f),
                            contentColor = MaterialTheme.colorScheme.onTertiaryContainer,
                            onClick = { showSnoozeDialog = true },
                        )
                    }
                    if (message.note.isNotBlank()) {
                        ReaderCompactPill(
                            text = "备注：${message.note.take(14)}${if (message.note.length > 14) "…" else ""}",
                            icon = Icons.AutoMirrored.Outlined.StickyNote2,
                            containerColor = MaterialTheme.colorScheme.tertiaryContainer.copy(alpha = 0.55f),
                            contentColor = MaterialTheme.colorScheme.onTertiaryContainer,
                            onClick = { showNoteDialog = true },
                        )
                    }
                    if (visibleAttachments.isNotEmpty()) {
                        ReaderCompactPill(
                            text = "附件 (${visibleAttachments.size})",
                            icon = Icons.Outlined.AttachFile,
                            containerColor = MaterialTheme.colorScheme.primaryContainer.copy(alpha = 0.65f),
                            contentColor = MaterialTheme.colorScheme.onPrimaryContainer,
                            onClick = { showAttachmentsSheet = true },
                        )
                    }
                    detail.calendarInvite?.let { inv ->
                        ReaderCompactPill(
                            text = inv.summary.ifBlank { "日程邀请" }.take(14),
                            icon = Icons.Outlined.Event,
                            containerColor = MaterialTheme.colorScheme.secondaryContainer.copy(alpha = 0.75f),
                            contentColor = MaterialTheme.colorScheme.onSecondaryContainer,
                            onClick = { showCalendarSheet = true },
                        )
                    }
                    if (totalCorr > 1) {
                        ReaderCompactPill(
                            text = "往来 ($totalCorr)",
                            icon = Icons.Outlined.Forum,
                            containerColor = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.8f),
                            contentColor = MaterialTheme.colorScheme.onSurfaceVariant,
                            onClick = { viewModel.openCorrespondence(message) },
                        )
                    }
                    if (detail.hasQuotedHistory) {
                        ReaderCompactPill(
                            text = if (foldQuotedHistory) "展开引用" else "折叠引用",
                            icon = if (foldQuotedHistory) Icons.Outlined.UnfoldMore else Icons.Outlined.UnfoldLess,
                            containerColor = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.8f),
                            contentColor = MaterialTheme.colorScheme.onSurfaceVariant,
                            onClick = { foldQuotedHistory = !foldQuotedHistory },
                        )
                    }
                    ReaderCompactPill(
                        text = if (detail.hasQuotedHistory) "译最新回复" else "翻译",
                        icon = Icons.Outlined.Translate,
                        containerColor = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.8f),
                        contentColor = MaterialTheme.colorScheme.onSurfaceVariant,
                        onClick = { showTranslateSheet = true },
                    )
                    if (detail.blockedRemoteImageCount > 0) {
                        ReaderCompactPill(
                            text = "加载图片 (${detail.blockedRemoteImageCount})",
                            icon = Icons.Outlined.Image,
                            containerColor = MaterialTheme.colorScheme.primaryContainer.copy(alpha = 0.65f),
                            contentColor = MaterialTheme.colorScheme.onPrimaryContainer,
                            onClick = { viewModel.loadRemoteImagesForCurrent() },
                        )
                    }
                    if (detail.blockedTrackerCount > 0) {
                        ReaderCompactPill(
                            text = "防追踪 (${detail.blockedTrackerCount})",
                            icon = Icons.Outlined.Shield,
                            containerColor = Color(0xFF10B981).copy(alpha = 0.14f),
                            contentColor = Color(0xFF047857),
                            onClick = { showTrackerDomains = !showTrackerDomains },
                        )
                    }
                    if (detail.unsubscribeTarget != null) {
                        ReaderCompactPill(
                            text = "退订",
                            icon = Icons.Outlined.Unsubscribe,
                            containerColor = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.7f),
                            contentColor = MaterialTheme.colorScheme.onSurfaceVariant,
                            onClick = { showUnsubscribeConfirm = true },
                        )
                    }
                    // #13 Compact Smart Highlights (1-tap copy + inline search icon when searchable!)
                    detail.smartHighlights.forEach { h ->
                        val chipLabel = if (h.copyValue.isBlank() || h.label.contains(h.copyValue)) h.label else "${h.label} ${h.copyValue}"
                        Surface(
                            shape = RoundedCornerShape(14.dp),
                            color = MaterialTheme.colorScheme.primaryContainer.copy(alpha = 0.75f),
                        ) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Row(
                                    modifier = Modifier
                                        .clickable {
                                            clipboard.setText(AnnotatedString(h.copyValue))
                                            viewModel.emitToast("已复制 ${h.copyValue}")
                                        }
                                        .padding(horizontal = 8.dp, vertical = 4.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(4.dp),
                                ) {
                                    Icon(Icons.Outlined.ContentCopy, null, modifier = Modifier.size(12.dp), tint = MaterialTheme.colorScheme.primary)
                                    Text(
                                        chipLabel,
                                        style = MaterialTheme.typography.labelSmall,
                                        fontWeight = FontWeight.Medium,
                                        color = MaterialTheme.colorScheme.onPrimaryContainer,
                                        maxLines = 1,
                                    )
                                }
                                if (h.isSearchable) {
                                    Box(modifier = Modifier.width(0.75.dp).height(14.dp).background(MaterialTheme.colorScheme.primary.copy(alpha = 0.28f)))
                                    Row(
                                        modifier = Modifier
                                            .clickable { viewModel.searchRelatedCorrespondence(h.copyValue) }
                                            .padding(horizontal = 7.dp, vertical = 4.dp),
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(2.dp),
                                    ) {
                                        Icon(Icons.Outlined.Search, contentDescription = "查往来", modifier = Modifier.size(12.dp), tint = MaterialTheme.colorScheme.primary)
                                        Text("往来", style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.primary)
                                    }
                                }
                            }
                        }
                    }
                }

                AnimatedVisibility(visible = showTrackerDomains && detail.blockedTrackerDomains.isNotEmpty()) {
                    Text(
                        "已拦截追踪域名：${detail.blockedTrackerDomains.joinToString(" · ")}",
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            }

            HorizontalDivider(
                modifier = Modifier.padding(top = 6.dp),
                thickness = 0.5.dp,
                color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.65f),
            )

            // EMAIL BODY FIRST — Clean Edge-to-Edge Reading Canvas Occupying ~70% of Screen 1!
            val effectivePlainFallback = if (foldQuotedHistory && detail.hasQuotedHistory && detail.splitReply.latestReply.isNotBlank()) {
                detail.splitReply.latestReply
            } else {
                message.textBody.ifBlank { message.snippet }
            }
            SafeEmailWebView(
                preparedHtml = detail.preparedHtml,
                plainFallback = effectivePlainFallback,
                isDark = isDark,
                foldQuotedHistory = foldQuotedHistory && detail.hasQuotedHistory,
                bgColor = MaterialTheme.colorScheme.background,
                textColor = MaterialTheme.colorScheme.onBackground,
                linkColor = MaterialTheme.colorScheme.primary,
                onOpenUrl = { viewModel.emitOpenExternalUrl(it) },
            )

            if (foldQuotedHistory && detail.hasQuotedHistory) {
                Surface(
                    shape = RoundedCornerShape(12.dp),
                    color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.6f),
                    modifier = Modifier
                        .padding(horizontal = 16.dp, vertical = 4.dp)
                        .clip(RoundedCornerShape(12.dp))
                        .clickable { foldQuotedHistory = false },
                ) {
                    Row(
                        modifier = Modifier.padding(horizontal = 10.dp, vertical = 6.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(5.dp),
                    ) {
                        Icon(
                            Icons.Outlined.UnfoldMore,
                            contentDescription = null,
                            modifier = Modifier.size(14.dp),
                            tint = MaterialTheme.colorScheme.primary,
                        )
                        Text(
                            "⋯ 历史引用已折叠 · 点击展开",
                            style = MaterialTheme.typography.labelSmall,
                            color = MaterialTheme.colorScheme.primary,
                        )
                    }
                }
            }

            // Secondary Cards Below Body (Calendar & Attachments remain effortlessly accessible when scrolling down)
            if (detail.calendarInvite != null || visibleAttachments.isNotEmpty()) {
                HorizontalDivider(thickness = 0.5.dp, color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.5f))
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 16.dp, vertical = 12.dp),
                    verticalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    detail.calendarInvite?.let { invite ->
                        Surface(
                            shape = RoundedCornerShape(12.dp),
                            color = MaterialTheme.colorScheme.secondaryContainer.copy(alpha = 0.5f),
                            modifier = Modifier.fillMaxWidth(),
                        ) {
                            Row(
                                modifier = Modifier.padding(12.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(10.dp),
                            ) {
                                Icon(Icons.Outlined.Event, null, tint = MaterialTheme.colorScheme.primary, modifier = Modifier.size(22.dp))
                                Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                    Text(invite.summary.ifBlank { "日历日程邀请" }, style = MaterialTheme.typography.titleSmall)
                                    if (!invite.startDate.isNullOrBlank()) {
                                        Text(formatMessageDateFull(invite.startDate), style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                    }
                                    if (invite.location.isNotBlank()) {
                                        Text(invite.location, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                    }
                                }
                                FilledTonalButton(
                                    onClick = { viewModel.openCalendarInviteIcs(invite) },
                                    contentPadding = PaddingValues(horizontal = 10.dp, vertical = 4.dp),
                                ) { Text("打开日历", style = MaterialTheme.typography.labelSmall) }
                            }
                        }
                    }

                    if (visibleAttachments.isNotEmpty()) {
                        Text("附件 (${visibleAttachments.size})", style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        visibleAttachments.forEach { att ->
                            Surface(
                                shape = RoundedCornerShape(10.dp),
                                color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.45f),
                                modifier = Modifier.fillMaxWidth(),
                            ) {
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .clickable { viewModel.openAttachment(att.id, att.filename, att.mimeType, shareOnly = false) }
                                        .padding(horizontal = 12.dp, vertical = 9.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                                ) {
                                    Icon(Icons.Outlined.AttachFile, null, modifier = Modifier.size(18.dp), tint = MaterialTheme.colorScheme.primary)
                                    Column(modifier = Modifier.weight(1f)) {
                                        Text(att.filename, style = MaterialTheme.typography.bodySmall, fontWeight = FontWeight.Medium, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                        Text(formatByteSize(att.size), style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                    }
                                    IconButton(
                                        onClick = { viewModel.openAttachment(att.id, att.filename, att.mimeType, shareOnly = true) },
                                        modifier = Modifier.size(32.dp),
                                    ) {
                                        Icon(Icons.Outlined.Share, contentDescription = "分享附件", modifier = Modifier.size(18.dp))
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Spacer(Modifier.height(12.dp))
        }
    }

    // Mobile-Native More Actions BottomSheet (replaces tiny desktop DropdownMenu)
    if (showMoreActionsSheet && message != null) {
        ModalBottomSheet(onDismissRequest = { showMoreActionsSheet = false }) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp)
                    .padding(bottom = 28.dp),
                verticalArrangement = Arrangement.spacedBy(2.dp),
            ) {
                Text("邮件操作", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, modifier = Modifier.padding(horizontal = 8.dp, vertical = 6.dp))
                DetailSheetActionRow(Icons.AutoMirrored.Outlined.Reply, "回复") {
                    showMoreActionsSheet = false
                    viewModel.openReplyOrForward(message, ComposeMode.REPLY)
                }
                DetailSheetActionRow(Icons.AutoMirrored.Outlined.ReplyAll, "全部回复") {
                    showMoreActionsSheet = false
                    viewModel.openReplyOrForward(message, ComposeMode.REPLY_ALL)
                }
                DetailSheetActionRow(Icons.AutoMirrored.Outlined.Forward, "转发") {
                    showMoreActionsSheet = false
                    viewModel.openReplyOrForward(message, ComposeMode.FORWARD)
                }
                HorizontalDivider(modifier = Modifier.padding(vertical = 4.dp))
                val isTodoInSheet = !message.snoozeUntil.isNullOrBlank() || message.label.isNotBlank() || message.note.isNotBlank()
                if (isTodoInSheet) {
                    DetailSheetActionRow(Icons.Outlined.TaskAlt, "标记待办已完成（移出待办）") {
                        showMoreActionsSheet = false
                        viewModel.completeTodo(message)
                    }
                }
                DetailSheetActionRow(Icons.Outlined.MarkEmailUnread, if (message.isRead) "标为未读" else "标为已读") {
                    showMoreActionsSheet = false
                    viewModel.toggleRead(message)
                }
                DetailSheetActionRow(Icons.Outlined.Alarm, "稍后提醒 / 加入待办") {
                    showMoreActionsSheet = false
                    showSnoozeDialog = true
                }
                DetailSheetActionRow(Icons.AutoMirrored.Outlined.Label, "颜色标签") {
                    showMoreActionsSheet = false
                    showLabelDialog = true
                }
                DetailSheetActionRow(Icons.AutoMirrored.Outlined.StickyNote2, "私人备注（仅本地可见）") {
                    showMoreActionsSheet = false
                    showNoteDialog = true
                }
                DetailSheetActionRow(Icons.Outlined.Forum, "查看往来历史") {
                    showMoreActionsSheet = false
                    viewModel.openCorrespondence(message)
                }
                HorizontalDivider(modifier = Modifier.padding(vertical = 4.dp))
                DetailSheetActionRow(Icons.Outlined.Block, "屏蔽该发件人", isDestructive = true) {
                    showMoreActionsSheet = false
                    viewModel.blockSender(message.id, entireDomain = false)
                }
                DetailSheetActionRow(Icons.Outlined.DomainDisabled, "屏蔽整个发件域名", isDestructive = true) {
                    showMoreActionsSheet = false
                    viewModel.blockSender(message.id, entireDomain = true)
                }
            }
        }
    }

    // Mobile-Native Attachments BottomSheet
    if (showAttachmentsSheet && message != null) {
        val visibleAttachments = message.attachments.filter { !it.isInline }
        ModalBottomSheet(onDismissRequest = { showAttachmentsSheet = false }) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp)
                    .padding(bottom = 28.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Text("邮件附件 (${visibleAttachments.size})", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
                visibleAttachments.forEach { att ->
                    Surface(
                        shape = RoundedCornerShape(12.dp),
                        color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.5f),
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable {
                                    showAttachmentsSheet = false
                                    viewModel.openAttachment(att.id, att.filename, att.mimeType, shareOnly = false)
                                }
                                .padding(12.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(10.dp),
                        ) {
                            Icon(Icons.Outlined.AttachFile, null, tint = MaterialTheme.colorScheme.primary)
                            Column(modifier = Modifier.weight(1f)) {
                                Text(att.filename, style = MaterialTheme.typography.bodyMedium, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                Text(formatByteSize(att.size), style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                            }
                            IconButton(onClick = {
                                showAttachmentsSheet = false
                                viewModel.openAttachment(att.id, att.filename, att.mimeType, shareOnly = true)
                            }) {
                                Icon(Icons.Outlined.Share, contentDescription = "分享附件")
                            }
                        }
                    }
                }
            }
        }
    }

    // Mobile-Native Calendar Invite BottomSheet
    if (showCalendarSheet && detail?.calendarInvite != null) {
        val invite = detail.calendarInvite
        ModalBottomSheet(onDismissRequest = { showCalendarSheet = false }) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 20.dp)
                    .padding(bottom = 28.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Icon(Icons.Outlined.Event, null, tint = MaterialTheme.colorScheme.primary, modifier = Modifier.size(26.dp))
                    Text(invite.summary.ifBlank { "日历日程邀请" }, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                }
                if (!invite.startDate.isNullOrBlank()) {
                    Text("时间：${formatMessageDateFull(invite.startDate)}", style = MaterialTheme.typography.bodyMedium)
                }
                if (invite.location.isNotBlank()) {
                    Text("地点：${invite.location}", style = MaterialTheme.typography.bodyMedium)
                }
                if (invite.organizer.isNotBlank()) {
                    Text("组织者：${invite.organizer}", style = MaterialTheme.typography.bodyMedium)
                }
                Spacer(Modifier.height(6.dp))
                Button(
                    onClick = {
                        showCalendarSheet = false
                        viewModel.openCalendarInviteIcs(invite)
                    },
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Icon(Icons.Outlined.CalendarMonth, null, modifier = Modifier.size(18.dp))
                    Spacer(Modifier.width(6.dp))
                    Text("导入系统日历")
                }
            }
        }
    }

    // #12 Translate Latest Reply Only BottomSheet
    if (showTranslateSheet && detail != null && message != null) {
        val latestText = detail.splitReply.latestReply.ifBlank { message.textBody.ifBlank { message.snippet } }
        ModalBottomSheet(onDismissRequest = { showTranslateSheet = false }) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 20.dp)
                    .padding(bottom = 28.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                Text(
                    if (detail.hasQuotedHistory) "仅翻译最新回复（历史引用已隔离）" else "正文翻译助手",
                    style = MaterialTheme.typography.titleMedium,
                    fontWeight = FontWeight.SemiBold,
                )
                Surface(
                    shape = RoundedCornerShape(12.dp),
                    color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.55f),
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(max = 260.dp),
                ) {
                    Text(
                        latestText,
                        style = MaterialTheme.typography.bodySmall,
                        modifier = Modifier
                            .verticalScroll(rememberScrollState())
                            .padding(12.dp),
                    )
                }
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.fillMaxWidth()) {
                    Button(
                        onClick = {
                            showTranslateSheet = false
                            viewModel.emitTranslateIntent(latestText)
                        },
                        modifier = Modifier.weight(1f),
                    ) {
                        Icon(Icons.Outlined.Translate, null, modifier = Modifier.size(16.dp))
                        Spacer(Modifier.width(6.dp))
                        Text("调用系统翻译")
                    }
                    OutlinedButton(
                        onClick = {
                            clipboard.setText(AnnotatedString(latestText))
                            viewModel.emitToast("已复制最新回复正文")
                            showTranslateSheet = false
                        },
                        modifier = Modifier.weight(1f),
                    ) {
                        Icon(Icons.Outlined.ContentCopy, null, modifier = Modifier.size(16.dp))
                        Spacer(Modifier.width(6.dp))
                        Text("复制最新回复")
                    }
                }
            }
        }
    }

    // Quick-Reply Sender Account BottomSheet (#10)
    if (showQuickReplyAccountSheet) {
        ModalBottomSheet(onDismissRequest = { showQuickReplyAccountSheet = false }) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp)
                    .padding(bottom = 28.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                Text("选择快速回复发件账号", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, modifier = Modifier.padding(bottom = 4.dp))
                state.bootstrap.accounts.forEach { acc ->
                    val accColor = accountColorCompose(acc.color)
                    val selected = acc.id == quickReplyAccountId
                    Surface(
                        onClick = {
                            quickReplyAccountId = acc.id
                            showQuickReplyAccountSheet = false
                        },
                        shape = RoundedCornerShape(12.dp),
                        color = if (selected) accColor.copy(alpha = 0.14f) else Color.Transparent,
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Row(
                            modifier = Modifier.padding(horizontal = 12.dp, vertical = 10.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(10.dp),
                        ) {
                            Box(modifier = Modifier.size(9.dp).clip(CircleShape).background(accColor))
                            Column(modifier = Modifier.weight(1f)) {
                                Text(state.disambiguatedLabel(acc.id), style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.Medium)
                                Text(acc.emailAddress, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                            }
                            if (selected) Icon(Icons.Outlined.Check, null, tint = accColor, modifier = Modifier.size(18.dp))
                        }
                    }
                }
            }
        }
    }

    // #09 & #14 Correspondence History Modal Sheet
    if (state.showCorrespondenceSheet && message != null) {
        CorrespondenceHistorySheet(
            currentMessage = message,
            state = state,
            onSelectMessage = { target ->
                viewModel.closeCorrespondenceSheet()
                viewModel.openMessage(target.id)
            },
            onDismiss = { viewModel.closeCorrespondenceSheet() },
        )
    }

    // Unsubscribe confirmation dialog
    if (showUnsubscribeConfirm && detail?.unsubscribeTarget != null) {
        val target = detail.unsubscribeTarget
        AlertDialog(
            onDismissRequest = { showUnsubscribeConfirm = false },
            title = { Text("确认退订邮件列表") },
            text = { Text("将打开来自 ${target.hostDisplay.ifBlank { target.url }} 的退订链接。确认继续吗？") },
            confirmButton = {
                TextButton(onClick = {
                    showUnsubscribeConfirm = false
                    viewModel.emitOpenExternalUrl(target.url)
                }) { Text("前往退订") }
            },
            dismissButton = {
                TextButton(onClick = { showUnsubscribeConfirm = false }) { Text("取消") }
            },
        )
    }

    // Private Note Dialog
    if (showNoteDialog && message != null) {
        var noteInput by remember(message.id) { mutableStateOf(message.note) }
        AlertDialog(
            onDismissRequest = { showNoteDialog = false },
            title = { Text("私人备注（仅本地可见）") },
            text = {
                OutlinedTextField(
                    value = noteInput,
                    onValueChange = { noteInput = it },
                    placeholder = { Text("输入备忘、跟进要点...") },
                    minLines = 3,
                    modifier = Modifier.fillMaxWidth(),
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    viewModel.updateMessageMeta(message.id, message.label, noteInput.trim(), message.snoozeUntil.orEmpty())
                    showNoteDialog = false
                }) { Text("保存") }
            },
            dismissButton = {
                TextButton(onClick = { showNoteDialog = false }) { Text("取消") }
            },
        )
    }

    // Color Label Dialog
    if (showLabelDialog && message != null) {
        AlertDialog(
            onDismissRequest = { showLabelDialog = false },
            title = { Text("设置颜色标签") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    listOf("", "重要", "待跟进", "工作", "财务", "项目").forEach { lbl ->
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(10.dp))
                                .clickable {
                                    viewModel.updateMessageMeta(message.id, lbl, message.note, message.snoozeUntil.orEmpty())
                                    showLabelDialog = false
                                }
                                .padding(horizontal = 12.dp, vertical = 10.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(10.dp),
                        ) {
                            Box(
                                modifier = Modifier
                                    .size(12.dp)
                                    .clip(CircleShape)
                                    .background(if (lbl.isEmpty()) MaterialTheme.colorScheme.outlineVariant else labelColorCompose(lbl))
                            )
                            Text(lbl.ifEmpty { "清除标签" }, modifier = Modifier.weight(1f))
                            if (message.label == lbl) {
                                Icon(Icons.Outlined.Check, null, modifier = Modifier.size(18.dp))
                            }
                        }
                    }
                }
            },
            confirmButton = {
                TextButton(onClick = { showLabelDialog = false }) { Text("关闭") }
            },
        )
    }

    // Snooze / Reminder Dialog
    if (showSnoozeDialog && message != null) {
        val now = Instant.now()
        val options = listOf(
            "3 小时后" to now.plus(3, ChronoUnit.HOURS).toString(),
            "明天上午" to now.plus(1, ChronoUnit.DAYS).toString(),
            "3 天后" to now.plus(3, ChronoUnit.DAYS).toString(),
            "下周" to now.plus(7, ChronoUnit.DAYS).toString(),
            "清除待办提醒" to "",
        )
        AlertDialog(
            onDismissRequest = { showSnoozeDialog = false },
            title = { Text("设置稍后提醒（加入待办）") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    options.forEach { (title, iso) ->
                        Surface(
                            onClick = {
                                viewModel.updateMessageMeta(message.id, message.label, message.note, iso)
                                showSnoozeDialog = false
                            },
                            shape = RoundedCornerShape(10.dp),
                            color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.5f),
                            modifier = Modifier.fillMaxWidth(),
                        ) {
                            Text(title, modifier = Modifier.padding(horizontal = 14.dp, vertical = 12.dp))
                        }
                    }
                }
            },
            confirmButton = {
                TextButton(onClick = { showSnoozeDialog = false }) { Text("取消") }
            },
        )
    }
}

@SuppressLint("SetJavaScriptEnabled")
@Composable
private fun SafeEmailWebView(
    preparedHtml: String,
    plainFallback: String,
    isDark: Boolean,
    foldQuotedHistory: Boolean,
    bgColor: Color,
    textColor: Color,
    linkColor: Color,
    onOpenUrl: (String) -> Unit,
) {
    val bgHex = String.format("#%06X", 0xFFFFFF and bgColor.toArgb())
    val fgHex = String.format("#%06X", 0xFFFFFF and textColor.toArgb())
    val linkHex = String.format("#%06X", 0xFFFFFF and linkColor.toArgb())

    val quoteCss = if (foldQuotedHistory) {
        """
        .gmail_quote, .yahoo_quoted, #divRplyFwdMsg, #appendonsend, .unimail-quoted-body, blockquote {
            display: none !important;
        }
        """.trimIndent()
    } else ""

    val bodyContent = if (preparedHtml.isNotBlank()) {
        preparedHtml
    } else {
        "<pre style=\"white-space:pre-wrap;font-family:inherit;\">${
            plainFallback
                .replace("&", "&amp;")
                .replace("<", "&lt;")
                .replace(">", "&gt;")
        }</pre>"
    }

    val fullHtml = remember(bodyContent, bgHex, fgHex, linkHex, quoteCss, isDark) {
        """
        <!DOCTYPE html>
        <html>
        <head>
        <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=3.0">
        <style>
            html, body {
                margin: 0;
                padding: 8px 2px;
                background-color: $bgHex !important;
                color: $fgHex !important;
                font-family: -apple-system, Roboto, "Noto Sans CJK SC", sans-serif;
                font-size: 15px;
                line-height: 1.65;
                word-wrap: break-word;
                overflow-wrap: break-word;
            }
            img { max-width: 100% !important; height: auto !important; border-radius: 6px; }
            table { max-width: 100% !important; }
            a { color: $linkHex !important; }
            blockquote {
                margin: 8px 0;
                padding-left: 12px;
                border-left: 3px solid ${if (isDark) "#475569" else "#CBD5E1"};
                opacity: 0.85;
            }
            $quoteCss
        </style>
        </head>
        <body>$bodyContent</body>
        </html>
        """.trimIndent()
    }

    AndroidView(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 340.dp)
            .padding(horizontal = 12.dp, vertical = 6.dp),
        factory = { context ->
                WebView(context).apply {
                    settings.javaScriptEnabled = false
                    settings.allowFileAccess = false
                    settings.allowContentAccess = false
                    settings.builtInZoomControls = true
                    settings.displayZoomControls = false
                    settings.loadWithOverviewMode = true
                    settings.useWideViewPort = false
                    setBackgroundColor(bgColor.toArgb())
                    webViewClient = object : WebViewClient() {
                        override fun shouldOverrideUrlLoading(view: WebView?, request: WebResourceRequest?): Boolean {
                            val url = request?.url?.toString().orEmpty()
                            if (url.startsWith("http://") || url.startsWith("https://") || url.startsWith("mailto:")) {
                                onOpenUrl(url)
                                return true
                            }
                            return true
                        }
                    }
                }
            },
        update = { webView ->
            webView.setBackgroundColor(bgColor.toArgb())
            if (webView.tag != fullHtml) {
                webView.tag = fullHtml
                webView.loadDataWithBaseURL(null, fullHtml, "text/html", "UTF-8", null)
            }
        },
    )
}

@Composable
private fun ReaderCompactPill(
    text: String,
    icon: androidx.compose.ui.graphics.vector.ImageVector? = null,
    containerColor: Color,
    contentColor: Color,
    onClick: () -> Unit,
) {
    Surface(
        shape = RoundedCornerShape(14.dp),
        color = containerColor,
        modifier = Modifier
            .clip(RoundedCornerShape(14.dp))
            .clickable(onClick = onClick),
    ) {
        Row(
            modifier = Modifier.padding(horizontal = 9.dp, vertical = 5.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            if (icon != null) {
                Icon(icon, contentDescription = null, modifier = Modifier.size(13.dp), tint = contentColor)
            }
            Text(
                text = text,
                style = MaterialTheme.typography.labelSmall,
                fontWeight = FontWeight.Medium,
                color = contentColor,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

@Composable
private fun DetailSheetActionRow(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    label: String,
    isDestructive: Boolean = false,
    onClick: () -> Unit,
) {
    val tint = if (isDestructive) MaterialTheme.colorScheme.error else MaterialTheme.colorScheme.onSurface
    Surface(
        onClick = onClick,
        shape = RoundedCornerShape(12.dp),
        color = Color.Transparent,
        modifier = Modifier.fillMaxWidth(),
    ) {
        Row(
            modifier = Modifier.padding(horizontal = 10.dp, vertical = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Icon(icon, contentDescription = null, tint = if (isDestructive) tint else MaterialTheme.colorScheme.primary, modifier = Modifier.size(20.dp))
            Text(label, style = MaterialTheme.typography.bodyMedium, color = tint)
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun CorrespondenceHistorySheet(
    currentMessage: MailMessage,
    state: UniMailUiState,
    onSelectMessage: (MailMessage) -> Unit,
    onDismiss: () -> Unit,
) {
    var selectedTab by remember { mutableIntStateOf(0) } // 0 = Same Subject, 1 = Same Sender
    val res = state.correspondenceResult
    val threadMessages = res?.threadMessages.orEmpty()
    val senderMessages = res?.correspondenceMessages.orEmpty()
    val activeList = if (selectedTab == 0) threadMessages else senderMessages
    val searchTerm = state.correspondenceSearchTerm.trim().lowercase()

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(max = 560.dp)
                .padding(horizontal = 16.dp)
                .padding(bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text("邮件往来历史", style = MaterialTheme.typography.titleLarge)
                // #09 Jump to Latest Reply button
                val latestMsg = activeList.firstOrNull()
                if (latestMsg != null && latestMsg.id != currentMessage.id) {
                    FilledTonalButton(
                        onClick = { onSelectMessage(latestMsg) },
                        contentPadding = PaddingValues(horizontal = 12.dp, vertical = 4.dp),
                    ) {
                        Icon(Icons.Outlined.VerticalAlignTop, null, modifier = Modifier.size(16.dp))
                        Spacer(Modifier.width(4.dp))
                        Text("跳到最新回复", style = MaterialTheme.typography.labelMedium)
                    }
                }
            }

            TabRow(selectedTabIndex = selectedTab) {
                Tab(
                    selected = selectedTab == 0,
                    onClick = { selectedTab = 0 },
                    text = { Text("同主题往来 (${threadMessages.size})") },
                )
                Tab(
                    selected = selectedTab == 1,
                    onClick = { selectedTab = 1 },
                    text = { Text("该发件人全部 (${senderMessages.size})") },
                )
            }

            if (state.isLoadingCorrespondence) {
                Box(modifier = Modifier.fillMaxWidth().height(160.dp), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator()
                }
            } else if (activeList.isEmpty()) {
                Box(modifier = Modifier.fillMaxWidth().height(140.dp), contentAlignment = Alignment.Center) {
                    Text("暂无更多往来记录", color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            } else {
                LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    items(activeList, key = { it.id }) { item ->
                        val isCurrent = item.id == currentMessage.id
                        val isSent = item.folderRole == "sent"
                        val directionLabel = if (isSent) "发出" else "收到"
                        val isHit = searchTerm.isNotEmpty() && (
                            item.subject.lowercase().contains(searchTerm) ||
                                item.snippet.lowercase().contains(searchTerm) ||
                                item.from.displayName().lowercase().contains(searchTerm) ||
                                item.from.address.lowercase().contains(searchTerm)
                            )
                        val talkBackDesc = "$directionLabel，${item.from.displayName()}，${formatMessageDateFull(item.date)}，主题：${item.subject.ifBlank { "无主题" }}" +
                            (if (isCurrent) "，当前正在阅读" else "") +
                            (if (isHit) "，搜索命中" else "")

                        // #14 Individually focusable TalkBack-accessible row
                        Surface(
                            onClick = { onSelectMessage(item) },
                            shape = RoundedCornerShape(12.dp),
                            color = if (isCurrent) MaterialTheme.colorScheme.primaryContainer.copy(alpha = 0.55f)
                            else MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.45f),
                            modifier = Modifier
                                .fillMaxWidth()
                                .semantics(mergeDescendants = true) {
                                    contentDescription = talkBackDesc
                                },
                        ) {
                            Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically,
                                ) {
                                    Row(
                                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                                        verticalAlignment = Alignment.CenterVertically,
                                        modifier = Modifier.weight(1f),
                                    ) {
                                        Surface(
                                            shape = RoundedCornerShape(4.dp),
                                            color = if (isSent) MaterialTheme.colorScheme.secondaryContainer else MaterialTheme.colorScheme.primaryContainer,
                                        ) {
                                            Text(
                                                directionLabel,
                                                style = MaterialTheme.typography.labelSmall,
                                                modifier = Modifier.padding(horizontal = 5.dp, vertical = 1.dp),
                                            )
                                        }
                                        Text(
                                            item.from.displayName(),
                                            style = MaterialTheme.typography.titleSmall,
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis,
                                        )
                                        if (isHit) {
                                            Surface(shape = RoundedCornerShape(4.dp), color = Color(0xFFFEF08A)) {
                                                Text(
                                                    "命中",
                                                    style = MaterialTheme.typography.labelSmall,
                                                    color = Color(0xFF854D0E),
                                                    modifier = Modifier.padding(horizontal = 5.dp, vertical = 1.dp),
                                                )
                                            }
                                        }
                                        if (isCurrent) {
                                            Text("当前", style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.primary)
                                        }
                                    }
                                    Text(
                                        formatMessageDateShort(item.date),
                                        style = MaterialTheme.typography.labelSmall,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    )
                                }
                                Text(
                                    item.subject.ifBlank { "(无主题)" },
                                    style = MaterialTheme.typography.bodyMedium,
                                    fontWeight = FontWeight.Medium,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                                if (item.snippet.isNotBlank()) {
                                    Text(
                                        item.snippet,
                                        style = MaterialTheme.typography.bodySmall,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                        maxLines = 2,
                                        overflow = TextOverflow.Ellipsis,
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
