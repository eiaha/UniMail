package com.unimail.android.ui.theme

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.ColorScheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp

data class VisualVibeInfo(
    val id: String,
    val nameZh: String,
    val nameEn: String,
    val nameJa: String,
    val previewPrimary: Color,
    val previewSurface: Color,
    val previewAccent: Color,
)

val AllVisualVibes: List<VisualVibeInfo> = listOf(
    VisualVibeInfo("swiss", "瑞士极简", "Swiss Minimal", "スイスミニマル", Color(0xFF0057FF), Color(0xFFF6F7F9), Color(0xFF111827)),
    VisualVibeInfo("frost", "冰霜极简", "Frost", "フロスト", Color(0xFF0284C7), Color(0xFFF0F9FF), Color(0xFF38BDF8)),
    VisualVibeInfo("obsidian", "黑曜石金", "Obsidian", "オブシディアン", Color(0xFFD97706), Color(0xFF1C1917), Color(0xFFF59E0B)),
    VisualVibeInfo("warmPaper", "暖纸书卷", "Warm Paper", "ウォームペーパー", Color(0xFFB45309), Color(0xFFFAF6EE), Color(0xFFD97706)),
    VisualVibeInfo("indigoGlow", "靛蓝微光", "Indigo Glow", "インディゴ", Color(0xFF4F46E5), Color(0xFFEEF2FF), Color(0xFF818CF8)),
    VisualVibeInfo("sageZen", "鼠尾草禅意", "Sage Zen", "セージゼン", Color(0xFF2F6F5E), Color(0xFFF3F8F5), Color(0xFF52A38C)),
    VisualVibeInfo("cyberMono", "赛博单色", "Cyber Mono", "サイバーモノ", Color(0xFF18181B), Color(0xFFF4F4F5), Color(0xFF10B981)),
    VisualVibeInfo("aurora", "极光紫罗兰", "Aurora", "オーロラ", Color(0xFF7C3AED), Color(0xFFF5F3FF), Color(0xFF06B6D4)),
)

fun normalizeVisualVibeId(raw: String): String = when (raw.trim()) {
    "swiss", "frost", "obsidian", "warmPaper", "indigoGlow", "sageZen", "cyberMono", "aurora" -> raw.trim()
    "inkBamboo" -> "sageZen"
    "sakuraCream" -> "frost"
    "amberSunset" -> "obsidian"
    "oceanMidnight" -> "indigoGlow"
    else -> "swiss"
}

private fun ColorScheme.withHarmonizedContainers(dark: Boolean): ColorScheme = copy(
    onBackground = onSurface,
    secondaryContainer = primaryContainer,
    onSecondaryContainer = onPrimaryContainer,
    tertiaryContainer = surfaceVariant,
    onTertiaryContainer = onSurface,
    surfaceTint = Color.Transparent,
    surfaceContainerLowest = surface,
    surfaceContainerLow = surface,
    surfaceContainer = if (dark) surfaceVariant else background,
    surfaceContainerHigh = surfaceVariant,
    surfaceContainerHighest = surfaceVariant,
    outline = outlineVariant,
)

private fun schemeForVibe(vibe: String, dark: Boolean): ColorScheme {
    val base = when (normalizeVisualVibeId(vibe)) {
        "frost" -> if (dark) {
            darkColorScheme(
                primary = Color(0xFF38BDF8),
                onPrimary = Color(0xFF062538),
                primaryContainer = Color(0xFF0C4A6E),
                onPrimaryContainer = Color(0xFFE0F2FE),
                secondary = Color(0xFF7DD3FC),
                background = Color(0xFF0B131B),
                surface = Color(0xFF101B26),
                surfaceVariant = Color(0xFF1B2B3A),
                onSurface = Color(0xFFEBF5FF),
                onSurfaceVariant = Color(0xFF9FB8CE),
                outlineVariant = Color(0xFF24384B),
            )
        } else {
            lightColorScheme(
                primary = Color(0xFF0284C7),
                onPrimary = Color.White,
                primaryContainer = Color(0xFFE0F2FE),
                onPrimaryContainer = Color(0xFF075985),
                secondary = Color(0xFF0EA5E9),
                background = Color(0xFFF4F9FD),
                surface = Color(0xFFFFFFFF),
                surfaceVariant = Color(0xFFE7F2FA),
                onSurface = Color(0xFF0F172A),
                onSurfaceVariant = Color(0xFF475569),
                outlineVariant = Color(0xFFD5E6F2),
            )
        }

        "obsidian" -> if (dark) {
            darkColorScheme(
                primary = Color(0xFFF59E0B),
                onPrimary = Color(0xFF241600),
                primaryContainer = Color(0xFF452B06),
                onPrimaryContainer = Color(0xFFFEF3C7),
                secondary = Color(0xFFFBBF24),
                background = Color(0xFF0E0D0C),
                surface = Color(0xFF171514),
                surfaceVariant = Color(0xFF262220),
                onSurface = Color(0xFFF5F3EF),
                onSurfaceVariant = Color(0xFFB3ABA2),
                outlineVariant = Color(0xFF342E2A),
            )
        } else {
            lightColorScheme(
                primary = Color(0xFFB45309),
                onPrimary = Color.White,
                primaryContainer = Color(0xFFFEF3C7),
                onPrimaryContainer = Color(0xFF78350F),
                secondary = Color(0xFFD97706),
                background = Color(0xFFF8F6F2),
                surface = Color(0xFFFFFFFF),
                surfaceVariant = Color(0xFFEDE8DF),
                onSurface = Color(0xFF1C1917),
                onSurfaceVariant = Color(0xFF57534E),
                outlineVariant = Color(0xFFE0D9CE),
            )
        }

        "warmPaper" -> if (dark) {
            darkColorScheme(
                primary = Color(0xFFE0A458),
                onPrimary = Color(0xFF281905),
                primaryContainer = Color(0xFF4C3415),
                onPrimaryContainer = Color(0xFFFCECD4),
                secondary = Color(0xFFC89B6E),
                background = Color(0xFF181512),
                surface = Color(0xFF211C18),
                surfaceVariant = Color(0xFF2F2821),
                onSurface = Color(0xFFF4EDE2),
                onSurfaceVariant = Color(0xFFB8A997),
                outlineVariant = Color(0xFF3E352C),
            )
        } else {
            lightColorScheme(
                primary = Color(0xFF9A5B13),
                onPrimary = Color.White,
                primaryContainer = Color(0xFFF6E6CD),
                onPrimaryContainer = Color(0xFF5C3304),
                secondary = Color(0xFFB77932),
                background = Color(0xFFFAF6EE),
                surface = Color(0xFFFFFCF7),
                surfaceVariant = Color(0xFFF1E9DB),
                onSurface = Color(0xFF292118),
                onSurfaceVariant = Color(0xFF645646),
                outlineVariant = Color(0xFFE5DAC8),
            )
        }

        "indigoGlow" -> if (dark) {
            darkColorScheme(
                primary = Color(0xFF818CF8),
                onPrimary = Color(0xFF141340),
                primaryContainer = Color(0xFF2E2A72),
                onPrimaryContainer = Color(0xFFE0E7FF),
                secondary = Color(0xFFA5B4FC),
                background = Color(0xFF0C0D1A),
                surface = Color(0xFF131528),
                surfaceVariant = Color(0xFF1E213D),
                onSurface = Color(0xFFEEF0FF),
                onSurfaceVariant = Color(0xFFA2A8D3),
                outlineVariant = Color(0xFF2B2F52),
            )
        } else {
            lightColorScheme(
                primary = Color(0xFF4F46E5),
                onPrimary = Color.White,
                primaryContainer = Color(0xFFE0E7FF),
                onPrimaryContainer = Color(0xFF312E81),
                secondary = Color(0xFF6366F1),
                background = Color(0xFFF5F6FF),
                surface = Color(0xFFFFFFFF),
                surfaceVariant = Color(0xFFE9ECFC),
                onSurface = Color(0xFF11132A),
                onSurfaceVariant = Color(0xFF4F5478),
                outlineVariant = Color(0xFFDADFF6),
            )
        }

        "sageZen" -> if (dark) {
            darkColorScheme(
                primary = Color(0xFF6EE7B7),
                onPrimary = Color(0xFF062C1E),
                primaryContainer = Color(0xFF1B4A3A),
                onPrimaryContainer = Color(0xFFD1FAE5),
                secondary = Color(0xFF86EFAC),
                background = Color(0xFF0E1512),
                surface = Color(0xFF141E1A),
                surfaceVariant = Color(0xFF202F29),
                onSurface = Color(0xFFE8F3EE),
                onSurfaceVariant = Color(0xFF9EB5AA),
                outlineVariant = Color(0xFF2B3E36),
            )
        } else {
            lightColorScheme(
                primary = Color(0xFF2F6F5E),
                onPrimary = Color.White,
                primaryContainer = Color(0xFFD9F0E7),
                onPrimaryContainer = Color(0xFF134135),
                secondary = Color(0xFF4D8B78),
                background = Color(0xFFF4F8F5),
                surface = Color(0xFFFFFFFF),
                surfaceVariant = Color(0xFFE6EFEA),
                onSurface = Color(0xFF15221D),
                onSurfaceVariant = Color(0xFF4D625A),
                outlineVariant = Color(0xFFD3E2DA),
            )
        }

        "cyberMono" -> if (dark) {
            darkColorScheme(
                primary = Color(0xFF10B981),
                onPrimary = Color(0xFF021F14),
                primaryContainer = Color(0xFF0E3A2C),
                onPrimaryContainer = Color(0xFFD1FAE5),
                secondary = Color(0xFFA1A1AA),
                background = Color(0xFF09090B),
                surface = Color(0xFF121215),
                surfaceVariant = Color(0xFF1E1E24),
                onSurface = Color(0xFFF4F4F5),
                onSurfaceVariant = Color(0xFFA1A1AA),
                outlineVariant = Color(0xFF2A2A32),
            )
        } else {
            lightColorScheme(
                primary = Color(0xFF18181B),
                onPrimary = Color.White,
                primaryContainer = Color(0xFFE4E4E7),
                onPrimaryContainer = Color(0xFF18181B),
                secondary = Color(0xFF059669),
                background = Color(0xFFF4F4F5),
                surface = Color(0xFFFFFFFF),
                surfaceVariant = Color(0xFFEAEAEF),
                onSurface = Color(0xFF09090B),
                onSurfaceVariant = Color(0xFF52525B),
                outlineVariant = Color(0xFFD4D4D8),
            )
        }

        "aurora" -> if (dark) {
            darkColorScheme(
                primary = Color(0xFFA78BFA),
                onPrimary = Color(0xFF220E4F),
                primaryContainer = Color(0xFF42218A),
                onPrimaryContainer = Color(0xFFEDE9FE),
                secondary = Color(0xFF22D3EE),
                background = Color(0xFF0F0B1A),
                surface = Color(0xFF171226),
                surfaceVariant = Color(0xFF241C3A),
                onSurface = Color(0xFFF3EEFF),
                onSurfaceVariant = Color(0xFFB2A4D4),
                outlineVariant = Color(0xFF332852),
            )
        } else {
            lightColorScheme(
                primary = Color(0xFF7C3AED),
                onPrimary = Color.White,
                primaryContainer = Color(0xFFEDE9FE),
                onPrimaryContainer = Color(0xFF4C1D95),
                secondary = Color(0xFF0891B2),
                background = Color(0xFFF7F5FF),
                surface = Color(0xFFFFFFFF),
                surfaceVariant = Color(0xFFEDE9FA),
                onSurface = Color(0xFF1B132B),
                onSurfaceVariant = Color(0xFF5A4E78),
                outlineVariant = Color(0xFFDFD8F5),
            )
        }

        else -> if (dark) { // swiss
            darkColorScheme(
                primary = Color(0xFF4D8BFF),
                onPrimary = Color(0xFF041C47),
                primaryContainer = Color(0xFF143678),
                onPrimaryContainer = Color(0xFFDCE8FF),
                secondary = Color(0xFF94A3B8),
                background = Color(0xFF0D1016),
                surface = Color(0xFF151922),
                surfaceVariant = Color(0xFF202634),
                onSurface = Color(0xFFF1F5F9),
                onSurfaceVariant = Color(0xFF9CA8BA),
                outlineVariant = Color(0xFF2B3345),
            )
        } else {
            lightColorScheme(
                primary = Color(0xFF0057FF),
                onPrimary = Color.White,
                primaryContainer = Color(0xFFDFE9FF),
                onPrimaryContainer = Color(0xFF002E8A),
                secondary = Color(0xFF475569),
                background = Color(0xFFF6F7F9),
                surface = Color(0xFFFFFFFF),
                surfaceVariant = Color(0xFFECEFF4),
                onSurface = Color(0xFF0F172A),
                onSurfaceVariant = Color(0xFF4B5563),
                outlineVariant = Color(0xFFDFE3EA),
            )
        }
    }
    return base.withHarmonizedContainers(dark)
}

private val UniMailTypography = Typography(
    headlineMedium = TextStyle(fontWeight = FontWeight.Bold, fontSize = 24.sp, lineHeight = 30.sp),
    headlineSmall = TextStyle(fontWeight = FontWeight.SemiBold, fontSize = 20.sp, lineHeight = 26.sp),
    titleLarge = TextStyle(fontWeight = FontWeight.SemiBold, fontSize = 18.sp, lineHeight = 24.sp),
    titleMedium = TextStyle(fontWeight = FontWeight.SemiBold, fontSize = 15.sp, lineHeight = 20.sp),
    titleSmall = TextStyle(fontWeight = FontWeight.Medium, fontSize = 14.sp, lineHeight = 18.sp),
    bodyLarge = TextStyle(fontWeight = FontWeight.Normal, fontSize = 15.sp, lineHeight = 22.sp),
    bodyMedium = TextStyle(fontWeight = FontWeight.Normal, fontSize = 14.sp, lineHeight = 20.sp),
    bodySmall = TextStyle(fontWeight = FontWeight.Normal, fontSize = 12.sp, lineHeight = 16.sp),
    labelMedium = TextStyle(fontWeight = FontWeight.Medium, fontSize = 12.sp, lineHeight = 16.sp),
    labelSmall = TextStyle(fontWeight = FontWeight.Medium, fontSize = 11.sp, lineHeight = 14.sp),
)

@Composable
fun UniMailTheme(
    visualVibe: String = "swiss",
    appearance: String = "system",
    content: @Composable () -> Unit,
) {
    val darkTheme = when (appearance) {
        "dark" -> true
        "light" -> false
        else -> isSystemInDarkTheme()
    }
    val vibe = normalizeVisualVibeId(visualVibe)
    val scheme = schemeForVibe(vibe, darkTheme)
    val typography = if (vibe == "cyberMono") {
        UniMailTypography.copy(
            titleMedium = UniMailTypography.titleMedium.copy(fontFamily = FontFamily.Monospace),
            labelMedium = UniMailTypography.labelMedium.copy(fontFamily = FontFamily.Monospace),
        )
    } else {
        UniMailTypography
    }

    MaterialTheme(
        colorScheme = scheme,
        typography = typography,
        content = content,
    )
}

fun accountColorCompose(name: String): Color = when (name.lowercase()) {
    "red" -> Color(0xFFDC2626)
    "green" -> Color(0xFF16A34A)
    "orange" -> Color(0xFFEA580C)
    "purple" -> Color(0xFF9333EA)
    "teal" -> Color(0xFF0D9488)
    "indigo" -> Color(0xFF4F46E5)
    "pink" -> Color(0xFFDB2777)
    else -> Color(0xFF2563EB)
}

fun labelColorCompose(label: String): Color = when (label.lowercase()) {
    "red", "紧急", "重要" -> Color(0xFFEF4444)
    "orange", "待跟进" -> Color(0xFFF97316)
    "green", "已完成", "财务" -> Color(0xFF10B981)
    "purple", "项目" -> Color(0xFF8B5CF6)
    "blue", "工作" -> Color(0xFF3B82F6)
    else -> Color(0xFF64748B)
}
