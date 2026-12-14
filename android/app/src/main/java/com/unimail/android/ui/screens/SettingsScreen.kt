package com.unimail.android.ui.screens

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.unimail.android.data.formatByteSize
import com.unimail.android.ui.UniMailUiState
import com.unimail.android.ui.UniMailViewModel
import com.unimail.android.ui.i18n.AppLang
import com.unimail.android.ui.theme.AllVisualVibes
import com.unimail.android.ui.theme.VisualVibeInfo
import com.unimail.android.ui.theme.accountColorCompose
import com.unimail.android.ui.theme.normalizeVisualVibeId

private enum class SettingsPickerSheet {
    APPEARANCE,
    DENSITY,
    PREVIEW_LINES,
    LANGUAGE,
    UNDO_SEND,
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SettingsScreen(
    state: UniMailUiState,
    viewModel: UniMailViewModel,
) {
    val prefs = state.bootstrap.preferences
    val storage = state.bootstrap.storageStatus
    val activeVibe = normalizeVisualVibeId(prefs.visualVibe)
    var activeSheet by remember { mutableStateOf<SettingsPickerSheet?>(null) }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(MaterialTheme.colorScheme.background),
    ) {
        TopAppBar(
            title = { Text("设置", fontWeight = FontWeight.Bold) },
            colors = TopAppBarDefaults.topAppBarColors(
                containerColor = MaterialTheme.colorScheme.background,
            ),
        )

        Column(
            modifier = Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 16.dp)
                .padding(top = 4.dp, bottom = 92.dp),
            verticalArrangement = Arrangement.spacedBy(18.dp),
        ) {
            // 1. Connected Accounts
            SettingsGroup(title = "邮箱账号 · ${state.bootstrap.accounts.size}") {
                state.bootstrap.accounts.forEachIndexed { index, acc ->
                    if (index > 0) SettingsInsetDivider()
                    val accColor = accountColorCompose(acc.color)
                    val label = state.disambiguatedLabel(acc.id)
                    val initialChar = label.trim().firstOrNull()?.uppercaseChar()?.toString() ?: "@"
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable { viewModel.openAddAccount(acc) }
                            .padding(horizontal = 14.dp, vertical = 12.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        Box(
                            modifier = Modifier
                                .size(34.dp)
                                .clip(CircleShape)
                                .background(accColor.copy(alpha = 0.15f)),
                            contentAlignment = Alignment.Center,
                        ) {
                            Text(
                                text = initialChar,
                                style = MaterialTheme.typography.titleSmall,
                                fontWeight = FontWeight.Bold,
                                color = accColor,
                            )
                        }
                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                text = label,
                                style = MaterialTheme.typography.bodyMedium,
                                fontWeight = FontWeight.Medium,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                            Text(
                                text = acc.emailAddress,
                                style = MaterialTheme.typography.bodySmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                        Icon(
                            imageVector = Icons.Outlined.ChevronRight,
                            contentDescription = null,
                            modifier = Modifier.size(18.dp),
                            tint = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.6f),
                        )
                    }
                }
                if (state.bootstrap.accounts.isNotEmpty()) {
                    SettingsInsetDivider()
                }
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable { viewModel.openAddAccount() }
                        .padding(horizontal = 14.dp, vertical = 12.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    Box(
                        modifier = Modifier
                            .size(34.dp)
                            .clip(CircleShape)
                            .background(MaterialTheme.colorScheme.primaryContainer),
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(
                            imageVector = Icons.Outlined.Add,
                            contentDescription = null,
                            modifier = Modifier.size(18.dp),
                            tint = MaterialTheme.colorScheme.primary,
                        )
                    }
                    Text(
                        text = "添加新邮箱账号",
                        style = MaterialTheme.typography.bodyMedium,
                        fontWeight = FontWeight.Medium,
                        color = MaterialTheme.colorScheme.primary,
                        modifier = Modifier.weight(1f),
                    )
                }
            }

            // 2. Theme & Appearance
            SettingsGroup(title = "主题与外观") {
                LazyRow(
                    contentPadding = PaddingValues(horizontal = 14.dp, vertical = 14.dp),
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    items(AllVisualVibes, key = { it.id }) { vibe ->
                        val selected = activeVibe == vibe.id
                        val title = when (state.lang) {
                            AppLang.ZH -> vibe.nameZh
                            AppLang.JA -> vibe.nameJa
                            AppLang.EN -> vibe.nameEn
                        }
                        ThemeMiniPreviewCard(
                            vibe = vibe,
                            title = title,
                            selected = selected,
                            onClick = { viewModel.updatePreferences { it.copy(visualVibe = vibe.id) } },
                        )
                    }
                }

                HorizontalDivider(
                    thickness = 0.5.dp,
                    color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.65f),
                )

                SettingsValueRow(
                    icon = Icons.Outlined.DarkMode,
                    tint = Color(0xFF6366F1),
                    title = "深色模式",
                    value = when (prefs.appearance) {
                        "light" -> "浅色"
                        "dark" -> "深色"
                        else -> "跟随系统"
                    },
                    onClick = { activeSheet = SettingsPickerSheet.APPEARANCE },
                )
                SettingsInsetDivider()
                SettingsValueRow(
                    icon = Icons.Outlined.ViewAgenda,
                    tint = Color(0xFF0D9488),
                    title = "列表密度",
                    value = when (prefs.listDensity) {
                        "compact" -> "紧凑"
                        "spacious" -> "宽松"
                        else -> "标准"
                    },
                    onClick = { activeSheet = SettingsPickerSheet.DENSITY },
                )
                SettingsInsetDivider()
                SettingsValueRow(
                    icon = Icons.Outlined.ViewHeadline,
                    tint = Color(0xFF2563EB),
                    title = "摘要预览",
                    value = if (prefs.listPreviewLines <= 0) "仅标题" else "${prefs.listPreviewLines} 行",
                    onClick = { activeSheet = SettingsPickerSheet.PREVIEW_LINES },
                )
                SettingsInsetDivider()
                SettingsValueRow(
                    icon = Icons.Outlined.Language,
                    tint = Color(0xFFEA580C),
                    title = "界面语言",
                    value = when (prefs.language) {
                        "zh-Hans" -> "简体中文"
                        "en" -> "English"
                        "ja" -> "日本語"
                        else -> "跟随系统"
                    },
                    onClick = { activeSheet = SettingsPickerSheet.LANGUAGE },
                )
            }

            // 3. Privacy & Outgoing Safety
            SettingsGroup(title = "隐私与发信") {
                SettingsValueRow(
                    icon = Icons.Outlined.Timer,
                    tint = Color(0xFFD97706),
                    title = "撤回发送",
                    value = when (prefs.undoSendDelay) {
                        0 -> "立即发送"
                        10 -> "10 秒可撤回"
                        else -> "5 秒可撤回"
                    },
                    onClick = { activeSheet = SettingsPickerSheet.UNDO_SEND },
                )
                SettingsInsetDivider()
                SettingsSwitchRow(
                    icon = Icons.Outlined.Fingerprint,
                    tint = Color(0xFF16A34A),
                    title = "生物识别隐私锁",
                    subtitle = "启动时验证指纹或面容",
                    checked = prefs.lockOnLaunch,
                    onCheckedChange = { enabled ->
                        viewModel.updatePreferences { it.copy(lockOnLaunch = enabled) }
                    },
                )
                AnimatedVisibility(visible = prefs.lockOnLaunch) {
                    Column {
                        SettingsInsetDivider()
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable { viewModel.lockPrivacyNow() }
                                .padding(horizontal = 14.dp, vertical = 12.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(12.dp),
                        ) {
                            SettingsIconBadge(icon = Icons.Outlined.Lock, tint = MaterialTheme.colorScheme.primary)
                            Text(
                                text = "立即测试锁定",
                                style = MaterialTheme.typography.bodyMedium,
                                fontWeight = FontWeight.Medium,
                                color = MaterialTheme.colorScheme.primary,
                                modifier = Modifier.weight(1f),
                            )
                            Icon(
                                imageVector = Icons.Outlined.ChevronRight,
                                contentDescription = null,
                                modifier = Modifier.size(18.dp),
                                tint = MaterialTheme.colorScheme.primary.copy(alpha = 0.7f),
                            )
                        }
                    }
                }
                SettingsInsetDivider()
                SettingsSwitchRow(
                    icon = Icons.Outlined.Shield,
                    tint = Color(0xFF0284C7),
                    title = "拦截追踪像素",
                    subtitle = "自动剥离 1×1 隐形追踪图",
                    checked = prefs.blockTrackers,
                    onCheckedChange = { enabled ->
                        viewModel.updatePreferences { it.copy(blockTrackers = enabled) }
                    },
                )
                SettingsInsetDivider()
                SettingsSwitchRow(
                    icon = Icons.Outlined.HideImage,
                    tint = Color(0xFF7C3AED),
                    title = "默认阻止远程图片",
                    subtitle = "读信时手动点击后再加载",
                    checked = prefs.blockRemoteImages,
                    onCheckedChange = { enabled ->
                        viewModel.updatePreferences { it.copy(blockRemoteImages = enabled) }
                    },
                )
            }

            // 4. Local Storage
            SettingsGroup(title = "本地存储") {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 14.dp, vertical = 12.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    SettingsIconBadge(icon = Icons.Outlined.Storage, tint = Color(0xFF475569))
                    Column(modifier = Modifier.weight(1f)) {
                        Text(
                            text = "SQLite 本地数据库 · ${formatByteSize(storage.databaseSizeKB * 1024)}",
                            style = MaterialTheme.typography.bodyMedium,
                            fontWeight = FontWeight.Medium,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                        Text(
                            text = "${storage.messageCount} 封邮件 · ${storage.attachmentCount} 个缓存附件",
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                    FilledTonalButton(
                        onClick = { viewModel.compactDatabase() },
                        enabled = !state.isCompactingStorage,
                        modifier = Modifier.height(34.dp),
                        contentPadding = PaddingValues(horizontal = 12.dp, vertical = 0.dp),
                    ) {
                        if (state.isCompactingStorage) {
                            CircularProgressIndicator(modifier = Modifier.size(14.dp), strokeWidth = 2.dp)
                        } else {
                            Text("清理优化", style = MaterialTheme.typography.labelMedium)
                        }
                    }
                }
            }

            // 5. Minimalist Centered Footer
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(top = 4.dp, bottom = 8.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(3.dp),
            ) {
                Text(
                    text = "UniMail v${state.bootstrap.version} (Build ${state.bootstrap.build})",
                    style = MaterialTheme.typography.labelMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                Text(
                    text = "本地优先 · Pure-Go SQLite · AES-256-GCM 加密",
                    style = MaterialTheme.typography.labelSmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.68f),
                )
            }
        }
    }

    when (activeSheet) {
        SettingsPickerSheet.APPEARANCE -> SettingsOptionSheet(
            title = "深色模式",
            options = listOf(
                Triple("system", "跟随系统", "自动匹配设备当前深浅色外观"),
                Triple("light", "浅色", "始终使用明亮通透的浅色界面"),
                Triple("dark", "深色", "始终使用低亮度护眼深色界面"),
            ),
            selected = prefs.appearance,
            onSelect = { k ->
                viewModel.updatePreferences { it.copy(appearance = k) }
                activeSheet = null
            },
            onDismiss = { activeSheet = null },
        )

        SettingsPickerSheet.DENSITY -> SettingsOptionSheet(
            title = "列表密度",
            options = listOf(
                Triple("compact", "紧凑", "单屏展示更多邮件列表条目"),
                Triple("comfortable", "标准", "均衡留白与阅读舒适度"),
                Triple("spacious", "宽松", "更舒展的行距与点击热区"),
            ),
            selected = prefs.listDensity,
            onSelect = { k ->
                viewModel.updatePreferences { it.copy(listDensity = k) }
                activeSheet = null
            },
            onDismiss = { activeSheet = null },
        )

        SettingsPickerSheet.PREVIEW_LINES -> SettingsOptionSheet(
            title = "摘要预览行数",
            options = listOf(
                Triple(0, "仅标题", "隐藏正文摘要，列表更精简"),
                Triple(1, "1 行", "展示单行邮件内容摘要"),
                Triple(2, "2 行", "展示两行邮件内容摘要"),
                Triple(3, "3 行", "尽可能多地展示邮件开头"),
            ),
            selected = prefs.listPreviewLines,
            onSelect = { lines ->
                viewModel.updatePreferences { it.copy(listPreviewLines = lines) }
                activeSheet = null
            },
            onDismiss = { activeSheet = null },
        )

        SettingsPickerSheet.LANGUAGE -> SettingsOptionSheet(
            title = "界面语言",
            options = listOf(
                Triple("system", "跟随系统", "自动使用手机系统语言"),
                Triple("zh-Hans", "简体中文", "始终以简体中文显示界面"),
                Triple("en", "English", "Display interface in English"),
                Triple("ja", "日本語", "日本語でインターフェースを表示"),
            ),
            selected = prefs.language,
            onSelect = { code ->
                viewModel.updatePreferences { it.copy(language = code) }
                activeSheet = null
            },
            onDismiss = { activeSheet = null },
        )

        SettingsPickerSheet.UNDO_SEND -> SettingsOptionSheet(
            title = "撤回发送倒计时",
            options = listOf(
                Triple(0, "立即发送", "点击发送后立即投递，不等待"),
                Triple(5, "5 秒可撤回", "发送后留出 5 秒反悔撤回窗口"),
                Triple(10, "10 秒可撤回", "重要邮件留出更充裕的检查时间"),
            ),
            selected = prefs.undoSendDelay,
            onSelect = { sec ->
                viewModel.updatePreferences { it.copy(undoSendDelay = sec) }
                activeSheet = null
            },
            onDismiss = { activeSheet = null },
        )

        null -> Unit
    }
}

@Composable
private fun ThemeMiniPreviewCard(
    vibe: VisualVibeInfo,
    title: String,
    selected: Boolean,
    onClick: () -> Unit,
) {
    val borderStroke = if (selected) {
        BorderStroke(2.dp, MaterialTheme.colorScheme.primary)
    } else {
        BorderStroke(0.75.dp, MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.85f))
    }

    Surface(
        shape = RoundedCornerShape(14.dp),
        color = MaterialTheme.colorScheme.surface,
        border = borderStroke,
        modifier = Modifier
            .width(86.dp)
            .clip(RoundedCornerShape(14.dp))
            .clickable(onClick = onClick),
    ) {
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(54.dp)
                    .background(vibe.previewSurface)
                    .padding(7.dp),
            ) {
                Column(verticalArrangement = Arrangement.spacedBy(5.dp)) {
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(14.dp)
                            .clip(RoundedCornerShape(4.dp))
                            .background(vibe.previewPrimary),
                    )
                    Box(
                        modifier = Modifier
                            .fillMaxWidth(0.76f)
                            .height(6.dp)
                            .clip(RoundedCornerShape(3.dp))
                            .background(vibe.previewAccent.copy(alpha = 0.28f)),
                    )
                    Box(
                        modifier = Modifier
                            .fillMaxWidth(0.54f)
                            .height(6.dp)
                            .clip(RoundedCornerShape(3.dp))
                            .background(vibe.previewAccent.copy(alpha = 0.14f)),
                    )
                }
                if (selected) {
                    Box(
                        modifier = Modifier
                            .align(Alignment.TopEnd)
                            .size(18.dp)
                            .clip(CircleShape)
                            .background(vibe.previewPrimary)
                            .border(1.5.dp, Color.White, CircleShape),
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(
                            imageVector = Icons.Outlined.Check,
                            contentDescription = null,
                            tint = Color.White,
                            modifier = Modifier.size(11.dp),
                        )
                    }
                }
            }
            Text(
                text = title,
                style = MaterialTheme.typography.labelSmall,
                fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
                color = if (selected) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurface,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.padding(horizontal = 4.dp, vertical = 7.dp),
            )
        }
    }
}

@Composable
private fun SettingsGroup(
    title: String,
    content: @Composable ColumnScope.() -> Unit,
) {
    Column(modifier = Modifier.fillMaxWidth()) {
        Text(
            text = title,
            style = MaterialTheme.typography.labelMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.padding(start = 8.dp, bottom = 6.dp),
        )
        Surface(
            shape = RoundedCornerShape(18.dp),
            color = MaterialTheme.colorScheme.surface,
            border = BorderStroke(0.75.dp, MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.75f)),
            modifier = Modifier.fillMaxWidth(),
        ) {
            Column(modifier = Modifier.fillMaxWidth(), content = content)
        }
    }
}

@Composable
private fun SettingsInsetDivider() {
    HorizontalDivider(
        modifier = Modifier.padding(start = 58.dp),
        thickness = 0.5.dp,
        color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.65f),
    )
}

@Composable
private fun SettingsIconBadge(
    icon: ImageVector,
    tint: Color,
) {
    Box(
        modifier = Modifier
            .size(32.dp)
            .clip(RoundedCornerShape(9.dp))
            .background(tint.copy(alpha = 0.13f)),
        contentAlignment = Alignment.Center,
    ) {
        Icon(
            imageVector = icon,
            contentDescription = null,
            tint = tint,
            modifier = Modifier.size(18.dp),
        )
    }
}

@Composable
private fun SettingsValueRow(
    icon: ImageVector,
    tint: Color,
    title: String,
    value: String,
    onClick: () -> Unit,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        SettingsIconBadge(icon = icon, tint = tint)
        Text(
            text = title,
            style = MaterialTheme.typography.bodyMedium,
            fontWeight = FontWeight.Medium,
            modifier = Modifier.weight(1f),
        )
        Text(
            text = value,
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        Icon(
            imageVector = Icons.Outlined.ChevronRight,
            contentDescription = null,
            modifier = Modifier.size(18.dp),
            tint = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.6f),
        )
    }
}

@Composable
private fun SettingsSwitchRow(
    icon: ImageVector,
    tint: Color,
    title: String,
    subtitle: String,
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable { onCheckedChange(!checked) }
            .padding(horizontal = 14.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        SettingsIconBadge(icon = icon, tint = tint)
        Column(modifier = Modifier.weight(1f).padding(end = 8.dp)) {
            Text(
                text = title,
                style = MaterialTheme.typography.bodyMedium,
                fontWeight = FontWeight.Medium,
            )
            Text(
                text = subtitle,
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
        Switch(checked = checked, onCheckedChange = onCheckedChange)
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun <T> SettingsOptionSheet(
    title: String,
    options: List<Triple<T, String, String>>,
    selected: T,
    onSelect: (T) -> Unit,
    onDismiss: () -> Unit,
) {
    ModalBottomSheet(onDismissRequest = onDismiss) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp)
                .padding(bottom = 28.dp),
            verticalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            Text(
                text = title,
                style = MaterialTheme.typography.titleMedium,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier.padding(horizontal = 6.dp, vertical = 4.dp),
            )
            options.forEach { (value, label, subtitle) ->
                val isSelected = value == selected
                Surface(
                    shape = RoundedCornerShape(14.dp),
                    color = if (isSelected) MaterialTheme.colorScheme.primaryContainer.copy(alpha = 0.55f)
                    else Color.Transparent,
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(14.dp))
                        .clickable { onSelect(value) },
                ) {
                    Row(
                        modifier = Modifier.padding(horizontal = 14.dp, vertical = 12.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(10.dp),
                    ) {
                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                text = label,
                                style = MaterialTheme.typography.bodyMedium,
                                fontWeight = if (isSelected) FontWeight.SemiBold else FontWeight.Medium,
                                color = if (isSelected) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurface,
                            )
                            if (subtitle.isNotBlank()) {
                                Text(
                                    text = subtitle,
                                    style = MaterialTheme.typography.bodySmall,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                )
                            }
                        }
                        if (isSelected) {
                            Icon(
                                imageVector = Icons.Outlined.Check,
                                contentDescription = null,
                                tint = MaterialTheme.colorScheme.primary,
                                modifier = Modifier.size(18.dp),
                            )
                        }
                    }
                }
            }
        }
    }
}
