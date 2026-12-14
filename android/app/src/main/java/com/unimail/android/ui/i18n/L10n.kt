package com.unimail.android.ui.i18n

import java.util.Locale

enum class AppLang(val code: String, val displayLabel: String) {
    ZH("zh-Hans", "简体中文"),
    EN("en", "English"),
    JA("ja", "日本語");

    companion object {
        fun resolve(prefCode: String): AppLang = when (prefCode) {
            "zh-Hans", "zh" -> ZH
            "en" -> EN
            "ja" -> JA
            else -> {
                val sys = Locale.getDefault().language.lowercase()
                when {
                    sys.startsWith("ja") -> JA
                    else -> ZH
                }
            }
        }
    }
}

object L10n {
    fun t(lang: AppLang, zh: String, en: String, ja: String = en): String = when (lang) {
        AppLang.ZH -> zh
        AppLang.EN -> en
        AppLang.JA -> ja
    }

    fun folderDisplayName(lang: AppLang, role: String, fallback: String): String = when (role) {
        "inbox" -> t(lang, "收件箱", "Inbox", "受信トレイ")
        "sent" -> t(lang, "已发送", "Sent", "送信済み")
        "drafts" -> t(lang, "草稿箱", "Drafts", "下書き")
        "archive" -> t(lang, "归档", "Archive", "アーカイブ")
        "trash" -> t(lang, "废纸篓", "Trash", "ゴミ箱")
        "junk" -> t(lang, "垃圾邮件", "Junk", "迷惑メール")
        else -> fallback.ifBlank { t(lang, "自定义文件夹", "Custom Folder", "カスタムフォルダ") }
    }

    fun viewTitle(lang: AppLang, view: String, folderName: String = ""): String = when (view) {
        "unifiedInbox", "inbox" -> t(lang, "统一收件箱", "Unified Inbox", "統合受信トレイ")
        "unread" -> t(lang, "未读邮件", "Unread", "未読")
        "starred" -> t(lang, "星标邮件", "Starred", "スター付き")
        "todos" -> t(lang, "待办提醒", "To-Do Reminders", "To-Do リマインダー")
        "sent" -> t(lang, "已发送", "Sent", "送信済み")
        "drafts" -> t(lang, "草稿箱", "Drafts", "下書き")
        "archive" -> t(lang, "已归档", "Archive", "アーカイブ")
        "trash" -> t(lang, "废纸篓", "Trash", "ゴミ箱")
        "junk" -> t(lang, "垃圾邮件", "Junk", "迷惑メール")
        "all", "search" -> t(lang, "全部邮件", "All Mail", "すべてのメール")
        "folder" -> folderName.ifBlank { t(lang, "文件夹", "Folder", "フォルダ") }
        else -> t(lang, "收件箱", "Inbox", "受信トレイ")
    }
}
