package com.unimail.android.ui.screens

import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ScheduleSend
import androidx.compose.material.icons.automirrored.outlined.Send
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.unimail.android.data.*
import com.unimail.android.ui.ComposeLaunchState
import com.unimail.android.ui.ComposeMode
import com.unimail.android.ui.UniMailUiState
import com.unimail.android.ui.UniMailViewModel
import com.unimail.android.ui.theme.accountColorCompose
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import java.time.temporal.ChronoUnit

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
fun ComposeScreen(
    launch: ComposeLaunchState,
    state: UniMailUiState,
    viewModel: UniMailViewModel,
    onClose: () -> Unit,
) {
    var accountId by remember(launch) { mutableStateOf(launch.accountId.ifBlank { state.bootstrap.accounts.firstOrNull()?.id.orEmpty() }) }
    var toText by remember(launch) { mutableStateOf(launch.toText) }
    var ccText by remember(launch) { mutableStateOf(launch.ccText) }
    var bccText by remember(launch) { mutableStateOf(launch.bccText) }
    var showCcBcc by remember(launch) { mutableStateOf(launch.ccText.isNotBlank() || launch.bccText.isNotBlank()) }
    var subject by remember(launch) { mutableStateOf(launch.subject) }
    var bodyText by remember(launch) { mutableStateOf(launch.bodyText) }
    var attachments by remember(launch) { mutableStateOf(launch.attachments) }
    var priority by remember(launch) { mutableStateOf("normal") } // normal | high | low
    var requestReadReceipt by remember(launch) { mutableStateOf(false) }

    // #08 Track previous automatic sign-off so switching sender updates template sign-off seamlessly
    var lastAutoSignOff by remember(launch) {
        mutableStateOf(
            launch.initialTemplate?.defaultSenderName?.ifBlank { state.preferredSignOffName(accountId) }
                ?: state.preferredSignOffName(accountId)
        )
    }

    // #07 Initial snapshot diff guard — closing an unedited template/compose exits immediately without Save Draft prompt
    var initialSnapshot by remember(launch) {
        mutableStateOf(
            ComposeDraftSnapshot(
                accountId = launch.accountId.ifBlank { state.bootstrap.accounts.firstOrNull()?.id.orEmpty() },
                toText = launch.toText,
                ccText = launch.ccText,
                bccText = launch.bccText,
                subject = launch.subject,
                body = launch.bodyText,
                attachmentCount = launch.attachments.size,
                priority = "normal",
                requestReadReceipt = false,
            )
        )
    }

    fun currentSnapshot(): ComposeDraftSnapshot = ComposeDraftSnapshot(
        accountId = accountId,
        toText = toText,
        ccText = ccText,
        bccText = bccText,
        subject = subject,
        body = bodyText,
        attachmentCount = attachments.size,
        priority = priority,
        requestReadReceipt = requestReadReceipt,
    )

    // #05 Dynamic {{var}} placeholder detection across Subject + Body
    val detectedPlaceholders by remember(subject, bodyText) {
        derivedStateOf { extractTemplatePlaceholders(subject, bodyText) }
    }
    val placeholderInputs = remember { mutableStateMapOf<String, String>() }

    var showAccountMenu by remember { mutableStateOf(false) }
    var showTemplatePicker by remember { mutableStateOf(false) }
    var showScheduleDialog by remember { mutableStateOf(false) }
    var showDiscardDialog by remember { mutableStateOf(false) }
    var pendingUnfilledSendAction by remember { mutableStateOf<(() -> Unit)?>(null) }

    val filePickerLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.OpenMultipleDocuments()
    ) { uris ->
        uris.forEach { uri ->
            viewModel.readOutgoingAttachmentFromUri(uri) { att ->
                attachments = attachments + att
            }
        }
    }

    fun buildSendRequest(): SendEmailRequest {
        val finalSubject = if (priority == "high" && !subject.startsWith("[重要]")) {
            "[重要] $subject"
        } else subject
        val finalBody = buildString {
            append(bodyText)
            if (requestReadReceipt) {
                append("\n\n[已请求已读回执]")
            }
        }
        return SendEmailRequest(
            accountId = accountId,
            to = parseRecipients(toText),
            cc = parseRecipients(ccText),
            bcc = parseRecipients(bccText),
            subject = finalSubject.trim(),
            textBody = finalBody,
            htmlBody = "",
            inReplyTo = launch.inReplyTo,
            references = launch.references,
            attachments = attachments,
            draftMessageId = launch.draftMessageId,
        )
    }

    fun handleCloseRequest() {
        if (currentSnapshot().hasChangesComparedTo(initialSnapshot)) {
            showDiscardDialog = true
        } else {
            onClose()
        }
    }

    fun guardPlaceholdersThen(action: () -> Unit) {
        if (parseRecipients(toText).isEmpty()) {
            viewModel.emitToast("请至少填写一位有效的收件人邮箱")
            return
        }
        if (detectedPlaceholders.isNotEmpty()) {
            pendingUnfilledSendAction = action
        } else {
            action()
        }
    }

    BackHandler { handleCloseRequest() }

    Scaffold(
        topBar = {
            TopAppBar(
                navigationIcon = {
                    IconButton(onClick = { handleCloseRequest() }) {
                        Icon(Icons.Outlined.Close, contentDescription = "Close compose")
                    }
                },
                title = {
                    Text(
                        when (launch.mode) {
                            ComposeMode.REPLY -> "回复邮件"
                            ComposeMode.REPLY_ALL -> "全部回复"
                            ComposeMode.FORWARD -> "转发邮件"
                            ComposeMode.DRAFT -> "编辑草稿"
                            ComposeMode.NEW -> "撰写新邮件"
                        }
                    )
                },
                actions = {
                    IconButton(onClick = { showTemplatePicker = true }) {
                        Icon(Icons.Outlined.Description, contentDescription = "Insert template")
                    }
                    IconButton(onClick = { filePickerLauncher.launch(arrayOf("*/*")) }) {
                        Icon(Icons.Outlined.AttachFile, contentDescription = "Attach files")
                    }
                    IconButton(onClick = { guardPlaceholdersThen { showScheduleDialog = true } }) {
                        Icon(Icons.AutoMirrored.Outlined.ScheduleSend, contentDescription = "Schedule send")
                    }
                    IconButton(
                        onClick = {
                            guardPlaceholdersThen {
                                viewModel.sendEmailWithUndoSupport(buildSendRequest())
                            }
                        }
                    ) {
                        Icon(Icons.AutoMirrored.Outlined.Send, contentDescription = "Send", tint = MaterialTheme.colorScheme.primary)
                    }
                },
            )
        },
    ) { innerPadding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding)
                .imePadding()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 16.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            // Clean Sender Identity Picker (#08 no email <email> duplication, #10 disambiguated)
            Box(modifier = Modifier.fillMaxWidth()) {
                val activeAcc = state.accountById(accountId)
                val accColor = accountColorCompose(activeAcc?.color ?: "blue")
                Surface(
                    onClick = { showAccountMenu = true },
                    shape = RoundedCornerShape(12.dp),
                    color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.55f),
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Row(
                        modifier = Modifier.padding(horizontal = 14.dp, vertical = 12.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(10.dp),
                    ) {
                        Text("发件人", style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        Box(
                            modifier = Modifier
                                .size(9.dp)
                                .clip(CircleShape)
                                .background(accColor)
                        )
                        Text(
                            text = state.formattedSenderIdentity(accountId).ifBlank { "选择发件账号" },
                            style = MaterialTheme.typography.bodyMedium,
                            fontWeight = FontWeight.Medium,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.weight(1f),
                        )
                        Icon(Icons.Outlined.ArrowDropDown, null)
                    }
                }
                DropdownMenu(expanded = showAccountMenu, onDismissRequest = { showAccountMenu = false }) {
                    state.bootstrap.accounts.forEach { acc ->
                        DropdownMenuItem(
                            text = {
                                Column {
                                    Text(state.disambiguatedLabel(acc.id), fontWeight = FontWeight.Medium)
                                    Text(
                                        state.formattedSenderIdentity(acc.id),
                                        style = MaterialTheme.typography.labelSmall,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    )
                                }
                            },
                            leadingIcon = {
                                Box(
                                    modifier = Modifier
                                        .size(10.dp)
                                        .clip(CircleShape)
                                        .background(accountColorCompose(acc.color))
                                )
                            },
                            onClick = {
                                showAccountMenu = false
                                val oldSignOff = lastAutoSignOff
                                val newSignOff = state.preferredSignOffName(acc.id)
                                accountId = acc.id
                                // #08 Auto-update sign-off name in template body when switching sender
                                if (oldSignOff.isNotBlank() && newSignOff.isNotBlank() && oldSignOff != newSignOff) {
                                    if (bodyText.contains(oldSignOff)) {
                                        bodyText = bodyText.replace(oldSignOff, newSignOff)
                                    }
                                    lastAutoSignOff = newSignOff
                                }
                            },
                        )
                    }
                }
            }

            // Recipients
            OutlinedTextField(
                value = toText,
                onValueChange = { toText = it },
                label = { Text("收件人 (To)") },
                placeholder = { Text("多个地址请用逗号分隔") },
                trailingIcon = {
                    TextButton(onClick = { showCcBcc = !showCcBcc }) {
                        Text(if (showCcBcc) "隐藏抄送" else "抄送/密送", style = MaterialTheme.typography.labelSmall)
                    }
                },
                singleLine = true,
                modifier = Modifier.fillMaxWidth(),
            )

            AnimatedVisibility(visible = showCcBcc) {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedTextField(
                        value = ccText,
                        onValueChange = { ccText = it },
                        label = { Text("抄送 (Cc)") },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth(),
                    )
                    OutlinedTextField(
                        value = bccText,
                        onValueChange = { bccText = it },
                        label = { Text("密送 (Bcc)") },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth(),
                    )
                }
            }

            // Subject
            OutlinedTextField(
                value = subject,
                onValueChange = { subject = it },
                label = { Text("主题") },
                singleLine = true,
                modifier = Modifier.fillMaxWidth(),
            )

            // Options row: Priority + Read Receipt + Template button (wraps cleanly, zero horizontal overflow)
            FlowRow(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                FilterChip(
                    selected = priority == "high",
                    onClick = { priority = if (priority == "high") "normal" else "high" },
                    leadingIcon = { Icon(Icons.Outlined.PriorityHigh, null, modifier = Modifier.size(16.dp)) },
                    label = { Text("高优先级") },
                )
                FilterChip(
                    selected = requestReadReceipt,
                    onClick = { requestReadReceipt = !requestReadReceipt },
                    leadingIcon = { Icon(Icons.Outlined.MarkEmailRead, null, modifier = Modifier.size(16.dp)) },
                    label = { Text("请求已读回执") },
                )
                AssistChip(
                    onClick = { showTemplatePicker = true },
                    leadingIcon = { Icon(Icons.Outlined.Description, null, modifier = Modifier.size(16.dp)) },
                    label = { Text("套用模板") },
                )
            }

            // #05 Consolidated {{var}} Variable Fill Card
            AnimatedVisibility(visible = detectedPlaceholders.isNotEmpty()) {
                Surface(
                    shape = RoundedCornerShape(14.dp),
                    color = MaterialTheme.colorScheme.primaryContainer.copy(alpha = 0.45f),
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                Icon(Icons.Outlined.AutoFixHigh, null, modifier = Modifier.size(18.dp), tint = MaterialTheme.colorScheme.primary)
                                Text(
                                    "检测到 ${detectedPlaceholders.size} 个待填模板变量",
                                    style = MaterialTheme.typography.titleSmall,
                                    color = MaterialTheme.colorScheme.primary,
                                )
                            }
                            FilledTonalButton(
                                onClick = {
                                    val filledMap = detectedPlaceholders.associateWith { placeholderInputs[it].orEmpty().trim() }
                                        .filterValues { it.isNotEmpty() }
                                    if (filledMap.isEmpty()) {
                                        viewModel.emitToast("请先填写至少一个变量值")
                                    } else {
                                        subject = applyTemplateVariables(filledMap, subject)
                                        bodyText = applyTemplateVariables(filledMap, bodyText)
                                        filledMap.keys.forEach { placeholderInputs.remove(it) }
                                    }
                                },
                                contentPadding = PaddingValues(horizontal = 12.dp, vertical = 4.dp),
                            ) {
                                Text("一键填入", style = MaterialTheme.typography.labelMedium)
                            }
                        }
                        detectedPlaceholders.forEach { key ->
                            OutlinedTextField(
                                value = placeholderInputs[key].orEmpty(),
                                onValueChange = { placeholderInputs[key] = it },
                                label = { Text("{{$key}}") },
                                singleLine = true,
                                modifier = Modifier.fillMaxWidth(),
                            )
                        }
                    }
                }
            }

            // Attachments strip
            if (attachments.isNotEmpty()) {
                FlowRow(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalArrangement = Arrangement.spacedBy(4.dp),
                ) {
                    attachments.forEachIndexed { idx, att ->
                        InputChip(
                            selected = true,
                            onClick = { attachments = attachments.toMutableList().apply { removeAt(idx) } },
                            label = { Text(att.filename, maxLines = 1, overflow = TextOverflow.Ellipsis) },
                            leadingIcon = { Icon(Icons.Outlined.AttachFile, null, modifier = Modifier.size(15.dp)) },
                            trailingIcon = { Icon(Icons.Outlined.Close, contentDescription = "Remove", modifier = Modifier.size(15.dp)) },
                        )
                    }
                }
            }

            // Body Editor
            OutlinedTextField(
                value = bodyText,
                onValueChange = { bodyText = it },
                placeholder = { Text("输入邮件正文...") },
                minLines = 10,
                modifier = Modifier.fillMaxWidth(),
            )

            // Bottom quick action bar
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                TextButton(onClick = { viewModel.saveDraft(buildSendRequest()) }) {
                    Icon(Icons.Outlined.Save, null, modifier = Modifier.size(16.dp))
                    Spacer(Modifier.width(4.dp))
                    Text("存草稿")
                }
                Button(
                    onClick = {
                        guardPlaceholdersThen {
                            viewModel.sendEmailWithUndoSupport(buildSendRequest())
                        }
                    }
                ) {
                    Icon(Icons.AutoMirrored.Outlined.Send, null, modifier = Modifier.size(16.dp))
                    Spacer(Modifier.width(6.dp))
                    Text("发送邮件")
                }
            }
        }
    }

    // Template Picker Bottom Sheet
    if (showTemplatePicker) {
        ModalBottomSheet(onDismissRequest = { showTemplatePicker = false }) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = 16.dp)
                    .padding(bottom = 28.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Text("选择邮件模板", style = MaterialTheme.typography.titleLarge)
                state.bootstrap.templates.forEach { tpl ->
                    Surface(
                        onClick = {
                            val wasUnedited = !currentSnapshot().hasChangesComparedTo(initialSnapshot)
                            val targetAccId = tpl.defaultAccountId.takeIf { id -> state.bootstrap.accounts.any { it.id == id } } ?: accountId
                            val senderName = tpl.defaultSenderName.ifBlank { state.preferredSignOffName(targetAccId) }
                            val today = LocalDate.now().format(java.time.format.DateTimeFormatter.ofPattern("yyyy年M月d日"))
                            val vars = mapOf("日期" to today, "date" to today, "发件人" to senderName, "sender" to senderName)
                            accountId = targetAccId
                            subject = applyTemplateVariables(vars, tpl.subject)
                            bodyText = applyTemplateVariables(vars, tpl.body)
                            lastAutoSignOff = senderName
                            if (wasUnedited) {
                                // #07 Keep unedited template clean so closing immediately doesn't prompt Save Draft
                                initialSnapshot = currentSnapshot()
                            }
                            showTemplatePicker = false
                        },
                        shape = RoundedCornerShape(12.dp),
                        color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.5f),
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                            ) {
                                Text(tpl.name, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold)
                                Text(tpl.category, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.primary)
                            }
                            Text(
                                tpl.subject,
                                style = MaterialTheme.typography.bodySmall,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                    }
                }
            }
        }
    }

    // #05 Pre-send confirmation if unfilled {{...}} remain
    pendingUnfilledSendAction?.let { action ->
        AlertDialog(
            onDismissRequest = { pendingUnfilledSendAction = null },
            title = { Text("存在未填写的模板变量") },
            text = {
                Text("邮件中仍包含未替换的变量：${detectedPlaceholders.joinToString("、") { "{{$it}}" }}。\n\n建议返回上方变量卡片填完再发送，或确认直接发送。")
            },
            confirmButton = {
                TextButton(onClick = {
                    pendingUnfilledSendAction = null
                    action()
                }) { Text("仍然发送") }
            },
            dismissButton = {
                TextButton(onClick = { pendingUnfilledSendAction = null }) { Text("返回填写") }
            },
        )
    }

    // #07 Save Draft / Discard confirmation (ONLY shown if user actually edited)
    if (showDiscardDialog) {
        AlertDialog(
            onDismissRequest = { showDiscardDialog = false },
            title = { Text("保存草稿？") },
            text = { Text("当前邮件有尚未保存的更改，是否保存到草稿箱？") },
            confirmButton = {
                TextButton(onClick = {
                    showDiscardDialog = false
                    viewModel.saveDraft(buildSendRequest())
                }) { Text("保存草稿") }
            },
            dismissButton = {
                Row {
                    TextButton(
                        onClick = {
                            showDiscardDialog = false
                            onClose()
                        },
                        colors = ButtonDefaults.textButtonColors(contentColor = MaterialTheme.colorScheme.error),
                    ) { Text("放弃更改") }
                    TextButton(onClick = { showDiscardDialog = false }) { Text("继续编辑") }
                }
            },
        )
    }

    // Scheduled Send Dialog
    if (showScheduleDialog) {
        val zone = ZoneId.systemDefault()
        val now = Instant.now()
        val tomorrow9 = LocalDate.now(zone).plusDays(1).atTime(LocalTime.of(9, 0)).atZone(zone).toInstant()
        val options = listOf(
            "1 小时后" to now.plus(1, ChronoUnit.HOURS),
            "3 小时后" to now.plus(3, ChronoUnit.HOURS),
            "明天上午 09:00" to tomorrow9,
            "3 天后此时" to now.plus(3, ChronoUnit.DAYS),
        )
        AlertDialog(
            onDismissRequest = { showScheduleDialog = false },
            title = { Text("选择定时发送时间") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    options.forEach { (label, target) ->
                        Surface(
                            onClick = {
                                showScheduleDialog = false
                                viewModel.scheduleSend(buildSendRequest(), target)
                            },
                            shape = RoundedCornerShape(10.dp),
                            color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.55f),
                            modifier = Modifier.fillMaxWidth(),
                        ) {
                            Text(label, modifier = Modifier.padding(horizontal = 14.dp, vertical = 12.dp))
                        }
                    }
                }
            },
            confirmButton = {
                TextButton(onClick = { showScheduleDialog = false }) { Text("取消") }
            },
        )
    }
}
