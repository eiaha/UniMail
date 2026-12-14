package com.unimail.android.ui.screens

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Add
import androidx.compose.material.icons.outlined.AutoAwesome
import androidx.compose.material.icons.outlined.Lock
import androidx.compose.material.icons.outlined.MarkEmailRead
import androidx.compose.material.icons.outlined.Shield
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.unimail.android.R
import com.unimail.android.ui.i18n.AppLang
import com.unimail.android.ui.i18n.L10n

@Composable
fun OnboardingScreen(
    lang: AppLang,
    isBusy: Boolean,
    onAddAccount: () -> Unit,
    onLoadDemo: () -> Unit,
) {
    val cs = MaterialTheme.colorScheme
    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(
                Brush.verticalGradient(
                    colors = listOf(cs.background, cs.surfaceVariant.copy(alpha = 0.45f), cs.background)
                )
            )
            .safeDrawingPadding()
    ) {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 24.dp, vertical = 32.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.Center,
        ) {
            Image(
                painter = painterResource(id = R.drawable.unimail_logo),
                contentDescription = "UniMail Logo",
                modifier = Modifier
                    .size(88.dp)
                    .clip(RoundedCornerShape(22.dp)),
            )
            Spacer(modifier = Modifier.height(20.dp))
            Text(
                text = "UniMail",
                style = MaterialTheme.typography.headlineMedium,
                color = cs.onBackground,
            )
            Spacer(modifier = Modifier.height(6.dp))
            Text(
                text = L10n.t(
                    lang,
                    "本地优先、多账号统一的极速邮件工作台",
                    "Local-first, unified multi-account email workspace",
                    "ローカル優先の統合マルチアカウントメール環境",
                ),
                style = MaterialTheme.typography.bodyLarge,
                color = cs.onSurfaceVariant,
                textAlign = TextAlign.Center,
            )

            Spacer(modifier = Modifier.height(28.dp))

            Column(
                modifier = Modifier.fillMaxWidth(),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                FeatureHighlightCard(
                    icon = Icons.Outlined.MarkEmailRead,
                    title = L10n.t(lang, "14+ 邮箱一键接入与统一视图", "14+ Providers & Unified Inbox", "14以上のメールサービスに対応"),
                    desc = L10n.t(
                        lang,
                        "支持 QQ、网易 163/126、Gmail、Outlook、iCloud、企业邮箱及 OAuth 2.0 / IMAP。",
                        "QQ, 163, Gmail, Outlook, iCloud, custom IMAP/SMTP & OAuth 2.0 PKCE.",
                        "Gmail、Outlook、iCloud、IMAP/SMTP・OAuth 2.0 に対応。",
                    ),
                )
                FeatureHighlightCard(
                    icon = Icons.Outlined.Shield,
                    title = L10n.t(lang, "端侧加密存储与追踪像素拦截", "Encrypted Vault & Tracker Shield", "暗号化保管庫とトラッカー保護"),
                    desc = L10n.t(
                        lang,
                        "凭据采用 AES-256-GCM 本地加密，内置追踪像素屏蔽、智能摘要与历史引用折叠。",
                        "AES-256-GCM credential vault, tracker blocking, smart highlights & quote folding.",
                        "AES-256-GCM 暗号化とトラッキング保護を内蔵。",
                    ),
                )
                FeatureHighlightCard(
                    icon = Icons.Outlined.Lock,
                    title = L10n.t(lang, "生物识别隐私锁 & 8 套视觉主题", "Biometric Lock & 8 Visual Themes", "生体認証ロックと8つのテーマ"),
                    desc = L10n.t(
                        lang,
                        "纯本地 SQLite 引擎，零云端中转，随时离线检索往来邮件与已缓存附件。",
                        "Pure local SQLite core with zero cloud relay, offline search & cached attachments.",
                        "ローカル SQLite エンジンでオフライン検索も高速。",
                    ),
                )
            }

            Spacer(modifier = Modifier.height(32.dp))

            Button(
                onClick = onAddAccount,
                enabled = !isBusy,
                modifier = Modifier
                    .fillMaxWidth()
                    .height(52.dp),
                shape = RoundedCornerShape(14.dp),
            ) {
                Icon(Icons.Outlined.Add, contentDescription = null)
                Spacer(Modifier.width(8.dp))
                Text(
                    L10n.t(lang, "添加我的第一个邮箱", "Add My First Email Account", "最初のメールアカウントを追加"),
                    fontWeight = FontWeight.SemiBold,
                )
            }

            Spacer(modifier = Modifier.height(12.dp))

            OutlinedButton(
                onClick = onLoadDemo,
                enabled = !isBusy,
                modifier = Modifier
                    .fillMaxWidth()
                    .height(52.dp),
                shape = RoundedCornerShape(14.dp),
            ) {
                if (isBusy) {
                    CircularProgressIndicator(modifier = Modifier.size(18.dp), strokeWidth = 2.dp)
                } else {
                    Icon(Icons.Outlined.AutoAwesome, contentDescription = null)
                }
                Spacer(Modifier.width(8.dp))
                Text(
                    L10n.t(lang, "加载 4 账号演示体验", "Load 4-Account Demo Workspace", "4アカウントのデモを読み込む"),
                    fontWeight = FontWeight.Medium,
                )
            }

            Spacer(modifier = Modifier.height(16.dp))
            Text(
                text = "UniMail Android · Go Core v4.2.0",
                style = MaterialTheme.typography.labelSmall,
                color = cs.onSurfaceVariant.copy(alpha = 0.7f),
            )
        }
    }
}

@Composable
private fun FeatureHighlightCard(
    icon: ImageVector,
    title: String,
    desc: String,
) {
    Surface(
        shape = RoundedCornerShape(16.dp),
        color = MaterialTheme.colorScheme.surface,
        tonalElevation = 1.dp,
        modifier = Modifier.fillMaxWidth(),
    ) {
        Row(
            modifier = Modifier.padding(16.dp),
            verticalAlignment = Alignment.Top,
            horizontalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            Surface(
                shape = RoundedCornerShape(12.dp),
                color = MaterialTheme.colorScheme.primaryContainer,
                modifier = Modifier.size(40.dp),
            ) {
                Box(contentAlignment = Alignment.Center) {
                    Icon(
                        imageVector = icon,
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.onPrimaryContainer,
                        modifier = Modifier.size(20.dp),
                    )
                }
            }
            Column(modifier = Modifier.weight(1f)) {
                Text(title, style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.onSurface)
                Spacer(Modifier.height(3.dp))
                Text(desc, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
    }
}
