package com.unimail.android.ui.screens

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.unit.dp
import com.unimail.android.data.MailAccount
import com.unimail.android.data.OAuthTokenBundle
import com.unimail.android.data.ProviderPreset
import com.unimail.android.ui.i18n.AppLang
import com.unimail.android.ui.i18n.L10n
import com.unimail.android.ui.theme.accountColorCompose

private val AccountColorOptions = listOf("blue", "red", "green", "orange", "purple", "teal", "indigo", "pink")

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
fun AddAccountSheet(
    lang: AppLang,
    presets: List<ProviderPreset>,
    editingAccount: MailAccount?,
    detectedPreset: ProviderPreset?,
    oauthBusy: Boolean,
    connectionTestBusy: Boolean,
    connectionTestResult: String?,
    onDetectProvider: (String) -> Unit,
    onStartOAuth: (providerId: String, clientId: String, clientSecret: String, onDone: (OAuthTokenBundle) -> Unit) -> Unit,
    onTestConnection: (MailAccount, String, String) -> Unit,
    onSaveAccount: (MailAccount, String, OAuthTokenBundle?) -> Unit,
    onUpdateAccountMeta: (String, String, String, String) -> Unit,
    onDeleteAccount: (String) -> Unit,
    onDismiss: () -> Unit,
) {
    val isEditing = editingAccount != null
    var selectedPreset by remember(editingAccount, presets) {
        mutableStateOf(
            if (editingAccount != null) presets.firstOrNull { it.id == editingAccount.providerId }
            else presets.firstOrNull()
        )
    }
    var email by remember(editingAccount) { mutableStateOf(editingAccount?.emailAddress.orEmpty()) }
    var displayName by remember(editingAccount) { mutableStateOf(editingAccount?.displayName.orEmpty()) }
    var password by remember(editingAccount) { mutableStateOf("") }
    var showPassword by remember { mutableStateOf(false) }
    var authMethod by remember(editingAccount) { mutableStateOf(editingAccount?.authMethod ?: "password") }
    var imapHost by remember(editingAccount) { mutableStateOf(editingAccount?.imapHost ?: selectedPreset?.imapHost.orEmpty()) }
    var imapPort by remember(editingAccount) { mutableStateOf((editingAccount?.imapPort ?: selectedPreset?.imapPort ?: 993).toString()) }
    var imapSecurity by remember(editingAccount) { mutableStateOf(editingAccount?.imapSecurity ?: selectedPreset?.imapSecurity ?: "implicitTLS") }
    var smtpHost by remember(editingAccount) { mutableStateOf(editingAccount?.smtpHost ?: selectedPreset?.smtpHost.orEmpty()) }
    var smtpPort by remember(editingAccount) { mutableStateOf((editingAccount?.smtpPort ?: selectedPreset?.smtpPort ?: 465).toString()) }
    var smtpSecurity by remember(editingAccount) { mutableStateOf(editingAccount?.smtpSecurity ?: selectedPreset?.smtpSecurity ?: "implicitTLS") }
    var requiresImapId by remember(editingAccount) { mutableStateOf(editingAccount?.requiresIMAPID ?: selectedPreset?.requiresIMAPID ?: false) }
    var color by remember(editingAccount) { mutableStateOf(editingAccount?.color ?: selectedPreset?.defaultColor ?: "blue") }
    var signature by remember(editingAccount) { mutableStateOf(editingAccount?.signature.orEmpty()) }
    var customClientId by remember(editingAccount) { mutableStateOf(editingAccount?.oauthClientId.orEmpty()) }
    var customClientSecret by remember { mutableStateOf("") }
    var oauthBundle by remember { mutableStateOf<OAuthTokenBundle?>(null) }
    var showAdvanced by remember { mutableStateOf(false) }
    var confirmDelete by remember { mutableStateOf(false) }

    fun applyPreset(p: ProviderPreset) {
        selectedPreset = p
        imapHost = p.imapHost
        imapPort = p.imapPort.toString()
        imapSecurity = p.imapSecurity
        smtpHost = p.smtpHost
        smtpPort = p.smtpPort.toString()
        smtpSecurity = p.smtpSecurity
        requiresImapId = p.requiresIMAPID
        color = p.defaultColor
        if (!p.supportsOAuth) authMethod = "password"
    }

    LaunchedEffect(detectedPreset) {
        if (!isEditing && detectedPreset != null && detectedPreset.id.isNotBlank()) {
            applyPreset(detectedPreset)
        }
    }

    fun buildAccountObject(): MailAccount = MailAccount(
        id = editingAccount?.id.orEmpty(),
        displayName = displayName.trim().ifBlank { email.trim() },
        emailAddress = email.trim(),
        providerId = selectedPreset?.id ?: editingAccount?.providerId ?: "custom",
        imapHost = imapHost.trim(),
        imapPort = imapPort.toIntOrNull() ?: 993,
        imapSecurity = imapSecurity,
        smtpHost = smtpHost.trim(),
        smtpPort = smtpPort.toIntOrNull() ?: 465,
        smtpSecurity = smtpSecurity,
        authMethod = authMethod,
        oauthProvider = if (authMethod == "oauth2") (selectedPreset?.id ?: "gmail") else "",
        oauthClientId = customClientId.trim(),
        requiresIMAPID = requiresImapId,
        signature = signature,
        color = color,
        isEnabled = true,
        isDemo = false,
    )

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 20.dp)
                .padding(bottom = 32.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                Text(
                    text = if (isEditing) L10n.t(lang, "编辑邮箱账号", "Edit Email Account")
                    else L10n.t(lang, "添加邮箱账号", "Add Email Account"),
                    style = MaterialTheme.typography.titleLarge,
                )
                if (isEditing) {
                    IconButton(onClick = { confirmDelete = true }) {
                        Icon(Icons.Outlined.DeleteOutline, contentDescription = "Delete Account", tint = MaterialTheme.colorScheme.error)
                    }
                }
            }

            // 14+ Provider Quick-Pick Grid
            if (!isEditing && presets.isNotEmpty()) {
                Text(
                    L10n.t(lang, "选择邮箱服务商（输入地址也可自动识别）", "Choose Provider (or enter email to auto-detect)"),
                    style = MaterialTheme.typography.labelMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                FlowRow(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalArrangement = Arrangement.spacedBy(4.dp),
                ) {
                    presets.forEach { preset ->
                        val active = selectedPreset?.id == preset.id
                        FilterChip(
                            selected = active,
                            onClick = { applyPreset(preset) },
                            label = { Text(preset.name, maxLines = 1) },
                            leadingIcon = if (preset.supportsOAuth) {
                                { Icon(Icons.Outlined.VerifiedUser, null, modifier = Modifier.size(16.dp)) }
                            } else null,
                        )
                    }
                }
            }

            // Email Address
            OutlinedTextField(
                value = email,
                onValueChange = {
                    email = it
                    if (!isEditing && it.contains("@") && it.substringAfter("@").contains(".")) {
                        onDetectProvider(it)
                    }
                },
                label = { Text(L10n.t(lang, "邮箱地址", "Email Address")) },
                placeholder = { Text("name@example.com") },
                singleLine = true,
                enabled = !isEditing,
                modifier = Modifier.fillMaxWidth(),
            )

            OutlinedTextField(
                value = displayName,
                onValueChange = { displayName = it },
                label = { Text(L10n.t(lang, "显示名称（发件人称呼）", "Display Name")) },
                placeholder = { Text(L10n.t(lang, "如：工作邮箱 / Alex", "e.g., Work / Alex")) },
                singleLine = true,
                modifier = Modifier.fillMaxWidth(),
            )

            // Account Color Picker
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(
                    L10n.t(lang, "账号标识色", "Account Color"),
                    style = MaterialTheme.typography.labelMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    AccountColorOptions.forEach { c ->
                        val col = accountColorCompose(c)
                        val selected = color == c
                        Box(
                            modifier = Modifier
                                .size(30.dp)
                                .clip(CircleShape)
                                .background(col)
                                .then(
                                    if (selected) Modifier.border(3.dp, MaterialTheme.colorScheme.onSurface, CircleShape)
                                    else Modifier
                                )
                                .clickable { color = c },
                            contentAlignment = Alignment.Center,
                        ) {
                            if (selected) {
                                Icon(Icons.Outlined.Check, null, tint = MaterialTheme.colorScheme.surface, modifier = Modifier.size(16.dp))
                            }
                        }
                    }
                }
            }

            if (!isEditing) {
                // Auth Method Toggle (when provider supports OAuth)
                if (selectedPreset?.supportsOAuth == true) {
                    SingleChoiceSegmentedButtonRow(modifier = Modifier.fillMaxWidth()) {
                        SegmentedButton(
                            selected = authMethod == "oauth2",
                            onClick = { authMethod = "oauth2" },
                            shape = SegmentedButtonDefaults.itemShape(0, 2),
                        ) { Text("OAuth 2.0 登录") }
                        SegmentedButton(
                            selected = authMethod == "password",
                            onClick = { authMethod = "password" },
                            shape = SegmentedButtonDefaults.itemShape(1, 2),
                        ) { Text("应用专用密码") }
                    }
                }

                if (authMethod == "oauth2") {
                    Surface(
                        shape = RoundedCornerShape(14.dp),
                        color = MaterialTheme.colorScheme.primaryContainer.copy(alpha = 0.45f),
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Column(
                            modifier = Modifier.padding(14.dp),
                            verticalArrangement = Arrangement.spacedBy(10.dp),
                        ) {
                            Text(
                                L10n.t(
                                    lang,
                                    "通过 Chrome Custom Tabs 进行安全 PKCE OAuth 2.0 授权",
                                    "Sign in securely via Chrome Custom Tabs (OAuth 2.0 PKCE)",
                                ),
                                style = MaterialTheme.typography.bodySmall,
                            )
                            Button(
                                onClick = {
                                    onStartOAuth(
                                        selectedPreset?.id ?: "gmail",
                                        customClientId.trim(),
                                        customClientSecret.trim(),
                                    ) { bundle ->
                                        oauthBundle = bundle
                                        if (email.isBlank() && bundle.email.isNotBlank()) {
                                            email = bundle.email
                                        }
                                    }
                                },
                                enabled = !oauthBusy,
                                modifier = Modifier.fillMaxWidth(),
                            ) {
                                if (oauthBusy) {
                                    CircularProgressIndicator(modifier = Modifier.size(16.dp), strokeWidth = 2.dp)
                                    Spacer(Modifier.width(8.dp))
                                } else {
                                    Icon(Icons.Outlined.OpenInBrowser, null, modifier = Modifier.size(18.dp))
                                    Spacer(Modifier.width(8.dp))
                                }
                                Text(
                                    if (oauthBundle != null) "✓ 已完成 OAuth 授权（可重新授权）"
                                    else "打开浏览器授权登录"
                                )
                            }
                            OutlinedTextField(
                                value = customClientId,
                                onValueChange = { customClientId = it },
                                label = { Text("自定义 OAuth Client ID（可选）") },
                                singleLine = true,
                                modifier = Modifier.fillMaxWidth(),
                            )
                        }
                    }
                } else {
                    OutlinedTextField(
                        value = password,
                        onValueChange = { password = it },
                        label = {
                            Text(
                                if (selectedPreset?.requiresAppPassword == true)
                                    L10n.t(lang, "授权码 / 应用专用密码", "App Password / Auth Code")
                                else L10n.t(lang, "邮箱密码", "Password")
                            )
                        },
                        visualTransformation = if (showPassword) VisualTransformation.None else PasswordVisualTransformation(),
                        trailingIcon = {
                            IconButton(onClick = { showPassword = !showPassword }) {
                                Icon(
                                    if (showPassword) Icons.Outlined.VisibilityOff else Icons.Outlined.Visibility,
                                    contentDescription = "Toggle password visibility",
                                )
                            }
                        },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth(),
                    )
                }

                // Provider Auth Guide
                val guideSteps = selectedPreset?.authGuideSteps.orEmpty()
                if (guideSteps.isNotEmpty()) {
                    Surface(
                        shape = RoundedCornerShape(12.dp),
                        color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.6f),
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Column(
                            modifier = Modifier.padding(12.dp),
                            verticalArrangement = Arrangement.spacedBy(4.dp),
                        ) {
                            Text(
                                selectedPreset?.authGuideTitle.orEmpty(),
                                style = MaterialTheme.typography.labelLarge,
                                color = MaterialTheme.colorScheme.primary,
                            )
                            guideSteps.forEachIndexed { idx, step ->
                                Text("${idx + 1}. $step", style = MaterialTheme.typography.bodySmall)
                            }
                            selectedPreset?.notes?.takeIf { it.isNotBlank() }?.let { note ->
                                Spacer(Modifier.height(2.dp))
                                Text(note, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                            }
                        }
                    }
                }

                // Advanced IMAP/SMTP server settings toggle
                TextButton(onClick = { showAdvanced = !showAdvanced }) {
                    Icon(if (showAdvanced) Icons.Outlined.ExpandLess else Icons.Outlined.ExpandMore, null)
                    Spacer(Modifier.width(4.dp))
                    Text(L10n.t(lang, "高级服务器配置 (IMAP / SMTP)", "Advanced Server Settings (IMAP / SMTP)"))
                }
                if (showAdvanced) {
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        OutlinedTextField(
                            value = imapHost,
                            onValueChange = { imapHost = it },
                            label = { Text("IMAP 主机") },
                            singleLine = true,
                            modifier = Modifier.weight(2f),
                        )
                        OutlinedTextField(
                            value = imapPort,
                            onValueChange = { imapPort = it },
                            label = { Text("端口") },
                            singleLine = true,
                            modifier = Modifier.weight(1f),
                        )
                    }
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        OutlinedTextField(
                            value = smtpHost,
                            onValueChange = { smtpHost = it },
                            label = { Text("SMTP 主机") },
                            singleLine = true,
                            modifier = Modifier.weight(2f),
                        )
                        OutlinedTextField(
                            value = smtpPort,
                            onValueChange = { smtpPort = it },
                            label = { Text("端口") },
                            singleLine = true,
                            modifier = Modifier.weight(1f),
                        )
                    }
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.SpaceBetween,
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Text("需要 IMAP ID 握手（如 163/126）", style = MaterialTheme.typography.bodySmall)
                        Switch(checked = requiresImapId, onCheckedChange = { requiresImapId = it })
                    }
                }
            }

            // Signature
            OutlinedTextField(
                value = signature,
                onValueChange = { signature = it },
                label = { Text(L10n.t(lang, "邮件签名（可选）", "Email Signature (Optional)")) },
                minLines = 2,
                maxLines = 4,
                modifier = Modifier.fillMaxWidth(),
            )

            // Connection Test Result Banner
            if (!connectionTestResult.isNullOrBlank()) {
                val isOk = connectionTestResult.startsWith("✓") || connectionTestResult.contains("成功")
                Surface(
                    shape = RoundedCornerShape(10.dp),
                    color = if (isOk) MaterialTheme.colorScheme.primaryContainer else MaterialTheme.colorScheme.errorContainer,
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Text(
                        connectionTestResult,
                        modifier = Modifier.padding(12.dp),
                        style = MaterialTheme.typography.bodySmall,
                        color = if (isOk) MaterialTheme.colorScheme.onPrimaryContainer else MaterialTheme.colorScheme.onErrorContainer,
                    )
                }
            }

            // Action Buttons
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                if (!isEditing) {
                    OutlinedButton(
                        onClick = {
                            onTestConnection(buildAccountObject(), password, oauthBundle?.accessToken.orEmpty())
                        },
                        enabled = !connectionTestBusy && email.contains("@") && imapHost.isNotBlank(),
                        modifier = Modifier.weight(1f),
                    ) {
                        if (connectionTestBusy) {
                            CircularProgressIndicator(modifier = Modifier.size(16.dp), strokeWidth = 2.dp)
                            Spacer(Modifier.width(6.dp))
                        }
                        Text(L10n.t(lang, "测试连接", "Test"))
                    }
                }
                Button(
                    onClick = {
                        if (editingAccount != null) {
                            onUpdateAccountMeta(editingAccount.id, displayName.trim(), color, signature)
                        } else {
                            onSaveAccount(buildAccountObject(), password, oauthBundle)
                        }
                    },
                    enabled = !connectionTestBusy && email.contains("@"),
                    modifier = Modifier.weight(1.2f),
                ) {
                    Text(if (isEditing) L10n.t(lang, "保存修改", "Save Changes") else L10n.t(lang, "保存并同步", "Save & Sync"))
                }
            }
        }
    }

    if (confirmDelete && editingAccount != null) {
        AlertDialog(
            onDismissRequest = { confirmDelete = false },
            title = { Text("移除邮箱账号") },
            text = { Text("确定要从本地移除「${editingAccount.emailAddress}」及其离线缓存邮件吗？服务器上的邮件不会被删除。") },
            confirmButton = {
                TextButton(
                    onClick = {
                        confirmDelete = false
                        onDeleteAccount(editingAccount.id)
                        onDismiss()
                    },
                    colors = ButtonDefaults.textButtonColors(contentColor = MaterialTheme.colorScheme.error),
                ) { Text("移除") }
            },
            dismissButton = {
                TextButton(onClick = { confirmDelete = false }) { Text("取消") }
            },
        )
    }
}
