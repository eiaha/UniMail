import Foundation
import SwiftUI
import UniMailCore

// MARK: - Language Preference & System Detection

enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case system = "system"
    case zhHans = "zh-Hans"
    case en = "en"
    case ja = "ja"

    var id: String { rawValue }

    @MainActor
    var displayName: String {
        switch self {
        case .system:
            return L10n.shared.tr("跟随系统", "Follow System", "システムに従う")
        case .zhHans:
            return "简体中文"
        case .en:
            return "English"
        case .ja:
            return "日本語"
        }
    }

    var nativeMenuLabel: String {
        switch self {
        case .system: return "Follow System / 跟随系统 / システム"
        case .zhHans: return "简体中文"
        case .en: return "English"
        case .ja: return "日本語"
        }
    }

    var shortCode: String {
        switch self {
        case .system: return "Auto"
        case .zhHans: return "中文"
        case .en: return "EN"
        case .ja: return "日本語"
        }
    }
}

enum ResolvedLanguage: String, Sendable {
    case zhHans = "zh-Hans"
    case en = "en"
    case ja = "ja"

    var localeIdentifier: String {
        switch self {
        case .zhHans: return "zh_CN"
        case .en: return "en_US"
        case .ja: return "ja_JP"
        }
    }

    var shortLabel: String {
        switch self {
        case .zhHans: return "中文"
        case .en: return "EN"
        case .ja: return "日本語"
        }
    }

    static func detectSystem() -> ResolvedLanguage {
        let preferred = Locale.preferredLanguages.first?.lowercased() ?? "en"
        if preferred.hasPrefix("zh") {
            return .zhHans
        }
        if preferred.hasPrefix("ja") {
            return .ja
        }
        return .en
    }
}

// MARK: - Live Observable Localization Manager

@MainActor
@Observable
final class L10n {
    static let shared = L10n()

    private static let storageKey = "unimail.appLanguage"

    var preference: AppLanguage {
        didSet {
            UserDefaults.standard.set(preference.rawValue, forKey: Self.storageKey)
        }
    }

    private init() {
        if let raw = UserDefaults.standard.string(forKey: Self.storageKey),
           let saved = AppLanguage(rawValue: raw) {
            self.preference = saved
        } else {
            self.preference = .system
        }
    }

    /// Reading `resolved` inside SwiftUI `body` registers `@Observable` tracking on `preference`
    /// and instantaneously re-renders the entire UI without restarting.
    var resolved: ResolvedLanguage {
        switch preference {
        case .system:
            return ResolvedLanguage.detectSystem()
        case .zhHans:
            return .zhHans
        case .en:
            return .en
        case .ja:
            return .ja
        }
    }

    var locale: Locale {
        Locale(identifier: resolved.localeIdentifier)
    }

    var languageMenuTitle: String {
        switch resolved {
        case .zhHans: return "语言 / Language"
        case .en: return "Language / 语言"
        case .ja: return "言語 / Language"
        }
    }

    func tr(_ zh: String, _ en: String, _ ja: String) -> String {
        switch resolved {
        case .zhHans: return zh
        case .en: return en
        case .ja: return ja
        }
    }

    func t(_ zh: String) -> String {
        switch resolved {
        case .zhHans:
            return zh
        case .en:
            return Self.dictionary[zh]?.en ?? zh
        case .ja:
            return Self.dictionary[zh]?.ja ?? zh
        }
    }

    // MARK: - Comprehensive Canonical ZH -> (EN, JA) Dictionary

    private static let dictionary: [String: (en: String, ja: String)] = [
        // Common Actions & Buttons
        "关闭": ("Close", "閉じる"),
        "取消": ("Cancel", "キャンセル"),
        "保存": ("Save", "保存"),
        "删除": ("Delete", "削除"),
        "编辑": ("Edit", "編集"),
        "移除": ("Remove", "削除"),
        "创建": ("Create", "作成"),
        "新建": ("New", "新規"),
        "刷新": ("Refresh", "更新"),
        "打开": ("Open", "開く"),
        "另存为": ("Save As", "別名で保存"),
        "另存为…": ("Save As…", "別名で保存…"),
        "复制": ("Copy", "コピー"),
        "粘贴": ("Paste", "ペースト"),
        "清空": ("Clear", "クリア"),
        "清除": ("Clear", "クリア"),
        "忽略": ("Ignore", "無視"),
        "全部": ("All", "すべて"),
        "更多": ("More", "詳細"),
        "收起": ("Less", "折りたたむ"),
        "插入": ("Insert", "挿入"),
        "恢复默认": ("Reset Defaults", "デフォルトに戻す"),
        "保存并同步": ("Save & Sync", "保存して同期"),
        "测试连通性": ("Test Connection", "接続テスト"),
        "检测中…": ("Testing…", "テスト中…"),
        "处理中…": ("Processing…", "処理中…"),
        "正在处理…": ("Processing…", "処理中…"),
        "下载中…": ("Downloading…", "ダウンロード中…"),
        "正在下载…": ("Downloading…", "ダウンロード中…"),
        "下载并安装": ("Download & Install", "ダウンロードしてインストール"),
        "检查更新": ("Check for Updates", "アップデートを確認"),
        "检查更新…": ("Check for Updates…", "アップデートを確認…"),
        "检查中…": ("Checking…", "確認中…"),
        "未知": ("Unknown", "不明"),
        "（无）": ("(None)", "（なし）"),
        "（无主题）": ("(No Subject)", "（件名なし）"),
        "当前": ("Current", "現在"),
        "浅色": ("Light", "ライト"),
        "深色": ("Dark", "ダーク"),
        "跟随系统": ("Follow System", "システムに従う"),
        "使用中": ("Active", "使用中"),
        "演示": ("Demo", "デモ"),
        "演示账号": ("Demo Account", "デモアカウント"),
        "退出演示": ("Exit Demo", "デモ終了"),
        "清除全部演示账号与邮件": ("Clear all demo accounts and messages", "すべてのデモアカウントとメールを削除"),

        // App Menu & Commands
        "新建邮件": ("New Message", "新規メール"),
        "打开本地 .eml 邮件文件…": ("Open Local .eml File…", "ローカル .eml ファイルを開く…"),
        "快捷命令面板…": ("Command Palette…", "コマンドパレット…"),
        "搜索邮件": ("Search Mail", "メールを検索"),
        "在当前邮件正文中查找": ("Find in Message", "メール本文を検索"),
        "添加邮箱账号…": ("Add Mail Account…", "メールアカウントを追加…"),
        "同步全部邮箱": ("Sync All Accounts", "すべてのアカウントを同期"),
        "邮件": ("Message", "メッセージ"),
        "回复": ("Reply", "返信"),
        "全部回复": ("Reply All", "全員に返信"),
        "转发": ("Forward", "転送"),
        "在独立窗口打开当前邮件": ("Open Message in New Window", "別ウィンドウで開く"),
        "切换已读 / 未读": ("Toggle Read / Unread", "既読 / 未読を切り替え"),
        "切换星标": ("Toggle Star", "スターを切り替え"),
        "归档当前邮件": ("Archive Message", "メッセージをアーカイブ"),
        "删除当前邮件": ("Delete Message", "メッセージを削除"),
        "撤销删除/归档": ("Undo Delete / Archive", "削除・アーカイブを取り消す"),
        "下一封邮件": ("Next Message", "次のメッセージ"),
        "上一封邮件": ("Previous Message", "前のメッセージ"),
        "聚焦快速回复": ("Focus Quick Reply", "クイック返信にフォーカス"),
        "前往": ("Go", "移動"),
        "统一收件箱": ("Unified Inbox", "統合受信トレイ"),
        "全部未读": ("All Unread", "すべての未読"),
        "未读邮件": ("Unread", "未読"),
        "星标邮件": ("Starred", "スター付き"),
        "已发送": ("Sent", "送信済み"),
        "草稿箱": ("Drafts", "下書き"),
        "归档": ("Archive", "アーカイブ"),
        "废纸篓": ("Trash", "ゴミ箱"),
        "待办提醒": ("Reminders", "リマインダー"),
        "待办提醒与颜色标签": ("Reminders & Labels", "リマインダーとラベル"),
        "视图": ("View", "表示"),
        "进入沉浸专注阅读": ("Enter Focus Reading Mode", "集中閲覧モードに入る"),
        "退出沉浸专注阅读": ("Exit Focus Reading Mode", "集中閲覧モードを終了"),
        "快捷键速查指南": ("Keyboard Shortcuts Guide", "キーボードショートカット一覧"),
        "立即隐私锁定": ("Lock UniMail Now", "今すぐプライバシーロック"),
        "放大正文字号": ("Increase Reader Font Size", "文字サイズを大きくする"),
        "缩小正文字号": ("Decrease Reader Font Size", "文字サイズを小さくする"),
        "重置默认字号": ("Reset Reader Font Size", "文字サイズをリセット"),
        "UniMail 使用帮助与指南": ("UniMail Help & Guide", "UniMail ヘルプとガイド"),
        "主题与外观画廊": ("Theme & Appearance Gallery", "テーマ＆外観ギャラリー"),
        "键盘快捷键速查": ("Keyboard Shortcuts", "キーボードショートカット"),
        "打开 UniMail 主窗口": ("Open UniMail Main Window", "UniMail メインウィンドウを開く"),
        "撰写新邮件": ("Compose New Message", "新規メールを作成"),
        "立即同步全部邮箱": ("Sync All Accounts Now", "今すぐ全アカウントを同期"),
        "退出 UniMail": ("Quit UniMail", "UniMail を終了"),

        // Top Chrome Bar & Preferences Menu
        "收起侧边栏": ("Hide Sidebar", "サイドバーを隠す"),
        "展开侧边栏": ("Show Sidebar", "サイドバーを表示"),
        "同步全部邮箱 (⌘R)": ("Sync All Accounts (⌘R)", "すべて同期 (⌘R)"),
        "新建邮件 (⌘N)": ("New Message (⌘N)", "新規作成 (⌘N)"),
        "快捷命令面板 (⌘K)": ("Command Palette (⌘K)", "コマンドパレット (⌘K)"),
        "添加邮箱账号 (⌘⇧A)": ("Add Mail Account (⌘⇧A)", "アカウント追加 (⌘⇧A)"),
        "主题与外观": ("Theme & Appearance", "テーマと外観"),
        "打开主题与外观画廊（8 套预览）…": ("Open Theme Gallery (8 Themes)…", "テーマギャラリーを開く（8種類）…"),
        "明暗外观与密度": ("Appearance & Density", "外観と表示密度"),
        "按同主题会话折叠（开）": ("Group by Conversation (On)", "スレッド表示（オン）"),
        "按同主题会话折叠（关）": ("Group by Conversation (Off)", "スレッド表示（オフ）"),
        "自动收信与提醒": ("Auto-Sync & Notifications", "自動同期と通知"),
        "IMAP IDLE 实时推送（开）": ("IMAP IDLE Push (On)", "IMAP IDLE リアルタイム通知（オン）"),
        "IMAP IDLE 实时推送（关）": ("IMAP IDLE Push (Off)", "IMAP IDLE リアルタイム通知（オフ）"),
        "新邮件系统通知（开）": ("New Mail Notifications (On)", "新着メール通知（オン）"),
        "新邮件系统通知（关）": ("New Mail Notifications (Off)", "新着メール通知（オフ）"),
        "Dock 未读角标（开）": ("Dock Unread Badge (On)", "Dock 未読バッジ（オン）"),
        "Dock 未读角标（关）": ("Dock Unread Badge (Off)", "Dock 未読バッジ（オフ）"),
        "自动加载邮件图片（开）": ("Auto-Load Remote Images (On)", "リモート画像を自動読み込み（オン）"),
        "自动加载邮件图片（关）": ("Auto-Load Remote Images (Off)", "リモート画像を自動読み込み（オフ）"),
        "屏蔽隐藏追踪像素（开）": ("Block Tracking Pixels (On)", "トラッキングピクセルをブロック（オン）"),
        "屏蔽隐藏追踪像素（关）": ("Block Tracking Pixels (Off)", "トラッキングピクセルをブロック（オフ）"),
        "立即锁定 UniMail (⌘⌃L)": ("Lock UniMail Now (⌘⌃L)", "今すぐロック (⌘⌃L)"),
        "启动时自动锁定（开）": ("Lock on Launch (On)", "起動時に自動ロック（オン）"),
        "启动时自动锁定（关）": ("Lock on Launch (Off)", "起動時に自動ロック（オフ）"),
        "UniMail Pro 已激活": ("UniMail Pro Activated", "UniMail Pro 有効化済み"),
        "升级 / 激活 UniMail Pro…": ("Upgrade / Activate UniMail Pro…", "UniMail Pro にアップグレード / 有効化…"),
        "打开本地 .eml 邮件文件… (⌘O)": ("Open Local .eml File… (⌘O)", "ローカル .eml を開く… (⌘O)"),
        "UniMail 使用帮助与指南 (⌘?)": ("UniMail Help & Guide (⌘?)", "ヘルプとガイド (⌘?)"),
        "键盘快捷键速查 (⌘⇧/)": ("Keyboard Shortcuts (⌘⇧/)", "ショートカット一覧 (⌘⇧/)"),
        "外观氛围、自动收信与偏好设置": ("Themes, Language, Sync & Preferences", "テーマ・言語・同期・環境設定"),
        "立即发送": ("Send Now", "今すぐ送信"),
        "撤销发送": ("Undo Send", "送信を取り消す"),
        "撤销 ⌘Z": ("Undo ⌘Z", "取り消す ⌘Z"),
        "UniMail 已隐私锁定": ("UniMail is Locked", "UniMail はロックされています"),

        // Sidebar & Welcome Onboarding
        "轻量、原生、高兼容的 macOS 多邮箱统一客户端": (
            "Lightweight, native, high-compatibility unified email client for macOS",
            "軽量・ネイティブ・高互換性の macOS 統合メールクライアント"
        ),
        "14+ 国内外邮箱一键适配": ("14+ Global & Domestic Providers", "14以上の主要メールに対応"),
        "内置 QQ、163/126、阿里/腾讯/飞书企业邮、iCloud、Outlook / Gmail OAuth 2.0 一键登录": (
            "Built-in presets for Gmail & Outlook OAuth 2.0, iCloud, Fastmail, Zoho, QQ, 163/126, and enterprise mail",
            "Gmail・Outlook OAuth 2.0、iCloud、Fastmail、Zoho、QQ・163/126・法人メールをワンクリック設定"
        ),
        "专治国内邮箱协议兼容坑": ("Battle-Tested Protocol Compatibility", "堅牢なメールプロトコル互換性"),
        "内置网易 RFC 2971 IMAP ID、Modified UTF-7 中文文件夹与 GB18030/GBK 防乱码": (
            "Native RFC 2971 IMAP ID, Modified UTF-7 folder names, and full CJK/UTF-8 encoding decoding",
            "RFC 2971 IMAP ID、Modified UTF-7 フォルダ名、日本語・中国語文字コードに完全対応"
        ),
        "统一收件箱 + 色彩身份区分": ("Unified Inbox + Color Identities", "統合受信トレイ＋カラー識別"),
        "所有邮箱聚合扫读，回复自动匹配原收件账号，不再来回切换多个客户端": (
            "Read all accounts in one calm inbox; replies automatically match the original receiving account",
            "すべての受信トレイを一元閲覧。返信時は元の受信アカウントを自動選択します"
        ),
        "AES-256 加密库 + iCloud 云盘同步": ("AES-256 Vault + iCloud Drive Sync", "AES-256 暗号化＋iCloud Drive 同期"),
        "免钥匙串弹窗干扰，支持自定义保存目录迁移、iCloud 备份与原生 MCP AI Agent 接入": (
            "Zero Keychain prompt spam, custom storage migration, iCloud Drive backups, and native MCP AI Agent",
            "キーチェーン警告なし。保存先移行、iCloud バックアップ、ネイティブ MCP AI Agent に対応"
        ),
        "添加我的第一个邮箱": ("Add My First Account", "最初のメールアカウントを追加"),
        "加载 4 账号演示体验": ("Try 4-Account Interactive Demo", "4アカウントのデモを体験"),
        "统一收件": ("Mailboxes", "メールボックス"),
        "智能筛选": ("Smart Filters", "スマートフィルタ"),
        "效率工具": ("Workspace Tools", "ワークスペースツール"),
        "附件中心": ("Attachments", "添付ファイル"),
        "自动规则": ("Auto Rules", "自動ルール"),
        "通讯录": ("Contacts", "連絡先"),
        "定时发送": ("Scheduled", "予約送信"),
        "发送模板": ("Templates", "テンプレート"),
        "主题外观": ("Themes", "テーマと外観"),
        "存储与 iCloud": ("Storage & iCloud", "ストレージ & iCloud"),
        "MCP · AI Agent": ("MCP · AI Agent", "MCP · AI Agent"),
        "Pro 授权": ("Pro License", "Pro ライセンス"),
        "升级 Pro": ("Upgrade to Pro", "Pro にアップグレード"),
        "使用帮助": ("Help Center", "ヘルプセンター"),
        "将当前收件箱全部标为已读": ("Mark All Inbox Messages as Read", "受信トレイをすべて既読にする"),
        "全部标为已读": ("Mark All as Read", "すべて既読にする"),
        "清空全部废纸篓…": ("Empty All Trash…", "すべてのゴミ箱を空にする…"),
        "应用此智能筛选": ("Apply Smart Filter", "このスマートフィルタを適用"),
        "删除智能筛选": ("Delete Smart Filter", "スマートフィルタを削除"),
        "实时推送与收信频率": ("Real-Time Push & Sync Interval", "リアルタイム通知と同期頻度"),
        "IMAP IDLE 实时秒推（开）": ("IMAP IDLE Real-Time Push (On)", "IMAP IDLE リアルタイム受信（オン）"),
        "IMAP IDLE 实时秒推（关）": ("IMAP IDLE Real-Time Push (Off)", "IMAP IDLE リアルタイム受信（オフ）"),
        "立即同步全部邮箱 (⌘R)": ("Sync All Accounts Now (⌘R)", "今すぐすべて同期 (⌘R)"),
        "正在收信…": ("Syncing…", "同期中…"),
        "点击调整自动收信频率或立即同步": ("Click to adjust sync interval or sync now", "クリックして同期頻度を変更または今すぐ同期"),
        "确定清空全部废纸篓吗？": ("Empty All Trash Folders?", "すべてのゴミ箱を空にしますか？"),
        "永久清空": ("Empty Permanently", "完全に空にする"),
        "清空后将同时从本地和邮箱服务器永久删除这些邮件，无法撤销。": (
            "These messages will be permanently deleted locally and on the server. This cannot be undone.",
            "ローカルとメールサーバーから完全に削除されます。この操作は取り消せません。"
        ),
        "新建自定义文件夹": ("New Custom Folder", "カスタムフォルダを作成"),
        "文件夹名称（例如：重要合同）": ("Folder name (e.g. Contracts)", "フォルダ名（例：重要書類）"),
        "重命名自定义文件夹": ("Rename Custom Folder", "フォルダ名を変更"),
        "新文件夹名称": ("New folder name", "新しいフォルダ名"),
        "确定重命名": ("Rename", "名前を変更"),
        "收起文件夹": ("Collapse Folders", "フォルダを折りたたむ"),
        "展开文件夹": ("Expand Folders", "フォルダを展開"),
        "点击查看同步错误并重试": ("Click to inspect sync error and retry", "クリックして同期エラーを確認し再試行"),
        "编辑 / 重新授权": ("Edit / Re-authorize", "編集 / 再認証"),
        "立即重试": ("Retry Now", "今すぐ再試行"),
        "立即同步此邮箱": ("Sync This Account Now", "このアカウントを同期"),
        "将该邮箱全部标为已读": ("Mark Account as Read", "このアカウントをすべて既読に"),
        "新建文件夹…": ("New Folder…", "新規フォルダ…"),
        "编辑服务器与颜色设置…": ("Edit Server & Color Settings…", "サーバーとカラー設定を編集…"),
        "移除账号": ("Remove Account", "アカウントを削除"),
        "重命名文件夹…": ("Rename Folder…", "フォルダ名を変更…"),
        "删除自定义文件夹": ("Delete Custom Folder", "カスタムフォルダを削除"),

        // Message List
        "搜索邮件… (⌘F)": ("Search mail… (/ or ⌘F)", "メールを検索… (/ または ⌘F)"),
        "支持多关键词搜索，以及 from:发件人、subject:主题、has:attachment、is:unread": (
            "Supports multiple keywords and operators: from:, subject:, has:attachment, is:unread",
            "複数キーワードおよび from:、subject:、has:attachment、is:unread に対応"
        ),
        "将当前搜索条件保存为侧边栏「智能筛选」": ("Save current search as a sidebar Smart Filter", "現在の検索条件をサイドバーのスマートフィルタに保存"),
        "退出批量多选模式": ("Exit Multi-Select Mode", "複数選択モードを終了"),
        "批量多选管理邮件": ("Multi-Select Messages", "複数選択モード"),
        "列表展示与排序选项": ("List Display & Sort Options", "リスト表示と並び替え設定"),
        "未读": ("Unread", "未読"),
        "含附件": ("Attachments", "添付あり"),
        "星标": ("Starred", "スター付き"),
        "清空废纸篓": ("Empty Trash", "ゴミ箱を空にする"),
        "暂无邮件": ("No Messages", "メールはありません"),
        "没有找到匹配邮件": ("No Matching Messages", "一致するメールが見つかりません"),
        "按 ⌘R 同步全部邮箱，或切换顶部筛选条件": (
            "Press ⌘R to sync all accounts, or switch filters above",
            "⌘R で同期するか、上部のフィルタを切り替えてください"
        ),
        "尝试更换关键词或清除顶部账号筛选": (
            "Try different keywords or clear active filters",
            "別のキーワードを試すか、フィルタをクリアしてください"
        ),
        "清除搜索条件": ("Clear Search", "検索をクリア"),
        "正在从服务器拉取更早邮件…": ("Loading older messages from server…", "サーバーから古いメールを読み込み中…"),
        "加载更早的历史邮件": ("Load Older Messages", "さらに古いメールを読み込む"),
        "取消全选": ("Deselect All", "選択解除"),
        "已读": ("Read", "既読"),
        "标签": ("Label", "ラベル"),
        "导出": ("Export", "書き出し"),
        "清除颜色标签": ("Clear Color Label", "カラーラベルを解除"),
        "确定永久清空废纸篓吗？": ("Permanently Empty Trash?", "ゴミ箱を完全に空にしますか？"),
        "将同时清除本地和邮箱服务器上的废纸篓邮件，无法撤销。": (
            "Trash messages will be permanently deleted locally and on the server. This cannot be undone.",
            "ローカルとサーバー上のゴミ箱メールを完全に削除します。取り消せません。"
        ),
        "保存为侧边栏智能筛选": ("Save as Smart Filter", "スマートフィルタとして保存"),
        "筛选名称（例如：电子发票）": ("Filter name (e.g. Invoices)", "フィルタ名（例：請求書）"),
        "标记为未读 (⌘⇧U)": ("Mark as Unread (u / ⌘⇧U)", "未読にする (u / ⌘⇧U)"),
        "标记为已读 (⌘⇧U)": ("Mark as Read (u / ⌘⇧U)", "既読にする (u / ⌘⇧U)"),
        "取消星标 (⌘⇧L)": ("Remove Star (s / ⌘⇧L)", "スターを外す (s / ⌘⇧L)"),
        "添加星标 (⌘⇧L)": ("Add Star (s / ⌘⇧L)", "スターを付ける (s / ⌘⇧L)"),
        "已设待办提醒": ("Reminder Set", "リマインダー設定済み"),
        "含私人备忘": ("Has Private Note", "プライベートメモあり"),
        "继续编辑此草稿": ("Resume editing this draft", "この下書きを編集"),
        "归档邮件 (⌘E)": ("Archive (e / ⌘E)", "アーカイブ (e / ⌘E)"),
        "标为未读 (⌘⇧U)": ("Mark Unread (u / ⌘⇧U)", "未読にする (u / ⌘⇧U)"),
        "标为已读 (⌘⇧U)": ("Mark Read (u / ⌘⇧U)", "既読にする (u / ⌘⇧U)"),
        "删除邮件 (可 ⌘Z 撤销)": ("Delete (Undo with ⌘Z)", "削除 (⌘Z で取消可能)"),
        "继续编辑草稿": ("Resume Draft", "下書きを編集"),
        "在独立窗口打开": ("Open in New Window", "別ウィンドウで開く"),
        "标记为未读": ("Mark as Unread", "未読にする"),
        "标记为已读": ("Mark as Read", "既読にする"),
        "取消星标": ("Remove Star", "スターを外す"),
        "添加星标": ("Add Star", "スターを付ける"),
        "标记颜色标签": ("Color Label", "カラーラベル"),
        "稍后提醒 (Snooze)": ("Snooze / Remind Later", "スヌーズ（後で通知）"),
        "清除待办提醒": ("Clear Reminder", "リマインダーを解除"),
        "归档邮件": ("Archive Message", "アーカイブ"),
        "移动到文件夹": ("Move to Folder", "フォルダに移動"),
        "批量选择此邮件": ("Select in Batch Mode", "複数選択モードで選択"),
        "作为 .eml 附件转发": ("Forward as .eml Attachment", ".eml 添付として転送"),
        "筛选此发件人的全部邮件": ("Filter All Messages from Sender", "この差出人のメールを絞り込む"),
        "复制发件人邮箱": ("Copy Sender Address", "差出人アドレスをコピー"),
        "发件人邮箱": ("Sender Address", "差出人アドレス"),
        "导出为 .eml 文件": ("Export as .eml File", ".eml ファイルとして書き出す"),
        "拉黑 / 拒收": ("Block Sender", "送信者をブロック"),
        "拒收此发件人": ("Block This Sender", "この差出人をブロック"),
        "拒收整个发件域名": ("Block Entire Domain", "このドメイン全体をブロック"),
        "删除邮件": ("Delete Message", "メッセージを削除"),
        "列表展示选项": ("List Display Options", "リスト表示オプション"),
        "列表密度": ("List Density", "リスト密度"),
        "正文摘要行数": ("Preview Lines", "プレビュー行数"),
        "关": ("Off", "オフ"),
        "1 行": ("1 line", "1行"),
        "2 行": ("2 lines", "2行"),
        "3 行": ("3 lines", "3行"),
        "首行突出显示": ("Primary Line", "1行目の表示"),
        "发件人优先": ("Sender First", "差出人優先"),
        "主题优先": ("Subject First", "件名優先"),
        "选中自动标已读": ("Auto Mark as Read", "自動で既読にする"),
        "按日期分组（今天 / 昨天）": ("Group by Date (Today / Yesterday)", "日付ごとにグループ化"),
        "按同主题会话折叠": ("Group by Conversation", "スレッドごとにまとめる"),
        "显示发件人头像（关=Foxmail 双按钮）": ("Show Avatars (Off = Quick Gutter)", "アバターを表示（オフ＝クイック操作）"),
        "显示验证码 / 快递快捷胶囊": ("Show OTP / Tracking Smart Pills", "認証コード・追跡番号チップを表示"),
        "统一收件箱显示邮箱角标": ("Show Account Badge in Unified Inbox", "統合受信トレイにアカウントバッジを表示"),

        // Message Detail
        "放大字号 (⌘+)": ("Zoom In (⌘+)", "文字を拡大 (⌘+)"),
        "缩小字号 (⌘-)": ("Zoom Out (⌘-)", "文字を縮小 (⌘-)"),
        "重置默认字号 (⌘0)": ("Reset Size (⌘0)", "標準サイズに戻す (⌘0)"),
        "HTML 排版": ("HTML Rendering", "HTML 表示"),
        "切换为深色自适应": ("Switch to Adaptive Dark Mode", "ダークモードに自動適応"),
        "切换为原始白底纸张": ("Switch to Original Light Paper", "元の白背景で表示"),
        "在浏览器中查看原 HTML": ("Open Original HTML in Browser", "ブラウザで元の HTML を開く"),
        "在正文中查找 (⌘⌥F)": ("Find in Message (⌘⌥F)", "本文内を検索 (⌘⌥F)"),
        "编辑私人备注": ("Edit Private Note", "プライベートメモを編集"),
        "添加私人备注": ("Add Private Note", "プライベートメモを追加"),
        "导出为 .eml 邮件文件": ("Export as .eml File", ".eml ファイルとして書き出す"),
        "将发件人存入通讯录": ("Save Sender to Contacts", "差出人を連絡先に保存"),
        "邮件正文": ("Message Body", "メール本文"),
        "复制邮件纯文本": ("Copy Plain Text Body", "プレーンテキストをコピー"),
        "打印 / 导出 PDF (⌘P)": ("Print / Export PDF (⌘P)", "印刷 / PDF 書き出し (⌘P)"),
        "查看邮件技术信息": ("Inspect Technical Info", "技術情報を表示"),
        "查看邮件原始源码 (MIME)": ("View Raw Source (MIME)", "元のソース (MIME) を表示"),
        "拉黑 / 拒收发件人": ("Block Sender", "差出人をブロック"),
        "字号缩放、排版切换与更多操作": ("Font size, rendering & more actions", "文字サイズ・表示切替・その他の操作"),
        "上一封邮件 (⌘↑)": ("Previous Message (k / ⌘↑)", "前のメッセージ (k / ⌘↑)"),
        "下一封邮件 (⌘↓)": ("Next Message (j / ⌘↓)", "次のメッセージ (j / ⌘↓)"),
        "在独立窗口打开此邮件 (⌘⇧O)": ("Open in Standalone Window (⌘⇧O)", "別ウィンドウで開く (⌘⇧O)"),
        "退出沉浸专注阅读 (⌘\\)": ("Exit Focus Mode (⌘\\)", "集中閲覧を終了 (⌘\\)"),
        "进入沉浸专注阅读 (⌘\\)": ("Enter Focus Mode (⌘\\)", "集中閲覧モード (⌘\\)"),
        "在当前邮件正文中查找关键词…": ("Find text in this message…", "このメール本文内を検索…"),
        "上一个匹配": ("Previous Match", "前の一致"),
        "下一个匹配 (Enter)": ("Next Match (Enter)", "次の一致 (Enter)"),
        "展开邮件头部与附件": ("Expand header and attachments", "ヘッダーと添付を展開"),
        "收起邮件头部，扩大正文阅读区域": ("Collapse header for more reading space", "ヘッダーを折りたたんで本文を広く表示"),
        "清除此颜色标签": ("Remove color label", "このカラーラベルを解除"),
        "私人邮件备注（仅本地可见）": ("Private Email Note (Local Only)", "プライベートメモ（ローカル専用）"),
        "保存备注": ("Save Note", "メモを保存"),
        "点击查看发件人名片与往来邮件": ("Click for sender card & correspondence", "クリックして差出人カードと履歴を表示"),
        "查看与 TA 的全部往来邮件": ("View All Correspondence", "この相手とのメール履歴を表示"),
        "写信": ("Compose", "作成"),
        "取消 VIP": ("Remove VIP", "VIP 解除"),
        "设为 VIP 联系人": ("Mark as VIP", "VIP に設定"),
        "拒收": ("Block", "ブロック"),
        "退订": ("Unsubscribe", "配信停止"),
        "发件人": ("From", "差出人"),
        "收件人": ("To", "宛先"),
        "抄送": ("Cc", "Cc"),
        "密送": ("Bcc", "Bcc"),
        "主题": ("Subject", "件名"),
        "发送已读回执": ("Send Read Receipt", "開封確認を送信"),
        "全部保存": ("Save All", "すべて保存"),
        "已按隐私设置暂停加载外部图片。": ("Remote images paused for your privacy.", "プライバシー保護のため外部画像の読み込みを停止しています。"),
        "加载本封图片": ("Load Images", "画像を読み込む"),
        "正在从服务器拉取正文、图片与附件…": ("Fetching body, images, and attachments…", "本文・画像・添付ファイルを取得中…"),
        "邮件原始源码": ("Raw MIME Source", "メールの生ソース"),
        "确认退订此发件人的订阅邮件？": ("Unsubscribe from this sender?", "この差出人の配信を停止しますか？"),
        "前往退订": ("Unsubscribe", "配信停止へ進む"),
        "选择一封邮件开始阅读": ("Select a Message to Read", "読むメールを選択してください"),
        "试试按 ⌘K 切换视觉氛围，或按 ? 查看全部单键与组合快捷键": (
            "Press ⌘K for Command Palette, or ? for single-key & keyboard shortcuts",
            "⌘K でコマンドパレット、? でキーボードショートカット一覧を表示できます"
        ),
        "命令与风格": ("Commands & Themes", "コマンド＆テーマ"),
        "专注阅读": ("Focus Mode", "集中閲覧"),
        "写新邮件": ("Compose", "新規作成"),
        "复制图片": ("Copy Image", "画像をコピー"),
        "保存到本地": ("Save to Disk", "保存"),
        "携带当前输入内容，在完整写信窗口中回复": ("Expand to full compose window with current draft", "現在の入力内容を保持して作成ウィンドウで開く"),
        "发送": ("Send", "送信"),
        "默认邮箱": ("Default Account", "デフォルトアカウント"),
        "⌘↩ 发送 · ⌘E 归档 · ⌘\\ 专注阅读": ("⌘↩ Send · e Archive · ⌘\\ Focus", "⌘↩ 送信 · e アーカイブ · ⌘\\ 集中閲覧"),
        "直接保存图片到本地": ("Save image to disk", "画像をローカルに保存"),
        "另存为本地文件": ("Save file to disk", "ローカルに保存"),
        "用默认应用打开": ("Open with Default App", "デフォルトアプリで開く"),
        "点击直接预览打开，右侧按钮或右键另存为本地": ("Click to open, or use save button / right-click to save", "クリックで開く・右ボタンまたは右クリックで保存"),
        "邮件技术信息与信头": ("Technical Info & Headers", "メール技術情報とヘッダー"),
        "内部 ID": ("Internal ID", "内部 ID"),
        "所属账号": ("Account", "アカウント"),
        "IMAP 文件夹": ("IMAP Folder", "IMAP フォルダ"),
        "邮件大小": ("Size", "サイズ"),
        "正文格式": ("Format", "形式"),
        "纯文本": ("Plain Text", "プレーンテキスト"),
        "附件数量": ("Attachments", "添付数"),
        "日历邀请": ("Calendar Invite", "カレンダー招待"),
        "导入 macOS 日历": ("Add to Apple Calendar", "macOS カレンダーに追加"),
        "时间详见日历邀请": ("See invite for time details", "日時は招待内容をご確認ください"),
        "本地邮件预览 (.eml)": ("Local Email Preview (.eml)", "ローカルメールプレビュー (.eml)"),
        "邮件原始源码 (RFC 5322 / MIME)": ("Raw Email Source (RFC 5322 / MIME)", "元のメールソース (RFC 5322 / MIME)"),
        "复制源码": ("Copy Source", "ソースをコピー"),
        "导出 .eml": ("Export .eml", ".eml 書き出し"),
        "往来邮件": ("History", "関連メール"),
        "同主题": ("Thread", "同スレッド"),
        "收起列表": ("Collapse", "折りたたむ"),
        "展开查看": ("Expand", "展開して表示"),
        "在新的独立窗口打开此邮件": ("Open this message in a standalone window", "新しいウィンドウで開く"),

        // Compose Sheet
        "自定义模板": ("Custom Templates", "カスタムテンプレート"),
        "内置常用模板": ("Built-in Templates", "組み込みテンプレート"),
        "管理全部模板…": ("Manage All Templates…", "すべてのテンプレートを管理…"),
        "套用模板": ("Templates", "テンプレート"),
        "存为模板": ("Save Template", "テンプレート保存"),
        "保存当前内容为自定义模板": ("Save Draft as Custom Template", "現在の内容をテンプレートとして保存"),
        "输入模板名称（如：月度汇报）": ("Template name (e.g. Monthly Report)", "テンプレート名（例：月次報告）"),
        "自定义": ("Custom", "カスタム"),
        "发件账号": ("From Account", "送信アカウント"),
        "主邮箱": ("Primary", "メイン"),
        "选择发件别名地址": ("Select sender alias address", "送信エイリアスを選択"),
        "输入收件人邮箱，回车或逗号确认": ("Enter recipient emails, press Enter or comma", "宛先メールを入力（Enter またはカンマで確定）"),
        "隐藏抄送": ("Hide Cc/Bcc", "Cc/Bcc を隠す"),
        "抄送 / 密送": ("Cc / Bcc", "Cc / Bcc"),
        "可选，输入抄送邮箱后回车或逗号确认": ("Optional Cc addresses, press Enter or comma", "任意：Cc アドレスを入力"),
        "可选，输入密送邮箱后回车或逗号确认": ("Optional Bcc addresses, press Enter or comma", "任意：Bcc アドレスを入力"),
        "输入邮件主题": ("Enter subject", "件名を入力"),
        "小号 (12pt)": ("Small (12pt)", "小 (12pt)"),
        "标准 (14pt)": ("Normal (14pt)", "標準 (14pt)"),
        "较大 (17pt)": ("Large (17pt)", "大 (17pt)"),
        "大标题 (21pt)": ("Heading (21pt)", "見出し (21pt)"),
        "正文字号": ("Font Size", "文字サイズ"),
        "粗体 (⌘B)": ("Bold (⌘B)", "太字 (⌘B)"),
        "斜体 (⌘I)": ("Italic (⌘I)", "斜体 (⌘I)"),
        "下划线 (⌘U)": ("Underline (⌘U)", "下線 (⌘U)"),
        "删除线": ("Strikethrough", "取り消し線"),
        "默认文字色": ("Default Color", "デフォルト色"),
        "强调红": ("Crimson Red", "レッド"),
        "商务蓝": ("Business Blue", "ブルー"),
        "森林绿": ("Forest Green", "グリーン"),
        "琥珀橙": ("Amber Orange", "オレンジ"),
        "典雅紫": ("Royal Purple", "パープル"),
        "柔和灰": ("Muted Gray", "グレー"),
        "文字颜色": ("Text Color", "文字色"),
        "清除高亮": ("Clear Highlight", "ハイライトを解除"),
        "荧光黄高亮": ("Yellow Highlight", "イエロー"),
        "浅绿高亮": ("Green Highlight", "グリーン"),
        "浅蓝高亮": ("Blue Highlight", "ブルー"),
        "浅粉高亮": ("Pink Highlight", "ピンク"),
        "文字背景高亮": ("Text Highlight", "背景ハイライト"),
        "左对齐": ("Align Left", "左揃え"),
        "居中对齐": ("Align Center", "中央揃え"),
        "右对齐": ("Align Right", "右揃え"),
        "项目符号列表": ("Bullet List", "箇条書き"),
        "插入 2 × 3 表格": ("Insert 2 × 3 Table", "2 × 3 の表を挿入"),
        "插入 3 × 3 表格": ("Insert 3 × 3 Table", "3 × 3 の表を挿入"),
        "插入 4 × 4 表格": ("Insert 4 × 4 Table", "4 × 4 の表を挿入"),
        "在正文中插入表格": ("Insert table into body", "本文に表を挿入"),
        "插入超链接": ("Insert Link", "リンクを挿入"),
        "显示文字（如：项目文档）": ("Link text (e.g. Project Doc)", "表示テキスト（例：資料）"),
        "链接地址（https://...）": ("URL (https://...)", "URL (https://...)"),
        "正文内嵌图片（图文混排）": ("Insert inline image", "本文に画像を挿入"),
        "插入粗体 (**文本**)": ("Insert Bold (**text**)", "太字を挿入 (**text**)"),
        "插入斜体 (*文本*)": ("Insert Italic (*text*)", "斜体を挿入 (*text*)"),
        "插入行内代码 (`code`)": ("Insert Inline Code (`code`)", "インラインコード (`code`)"),
        "插入项目列表": ("Insert Bullet List", "箇条書きを挿入"),
        "插入引用块": ("Insert Blockquote", "引用を挿入"),
        "返回编辑": ("Edit", "編集に戻る"),
        "排版预览": ("Preview", "プレビュー"),
        "富文本": ("Rich Text", "リッチテキスト"),
        "当前为所见即所得富文本模式（点击切换 Markdown）": ("Rich Text mode (click to switch to Markdown)", "リッチテキストモード（クリックで Markdown へ）"),
        "当前为 Markdown 模式（点击切换所见即所得富文本）": ("Markdown mode (click to switch to Rich Text)", "Markdown モード（クリックでリッチテキストへ）"),
        "原始邮件内容": ("Original Message", "元のメッセージ"),
        "原格式保留": ("Format Preserved", "元の書式を保持"),
        "发送时包含原邮件": ("Include Original", "元のメールを含める"),
        "添加附件": ("Attach", "添付"),
        "粘贴截图": ("Paste Image", "スクショ貼付"),
        "将剪贴板中的截图直接附加为 PNG 图片 (⌘⇧V)": ("Attach clipboard screenshot as PNG (⌘⇧V)", "クリップボードの画像を PNG 添付 (⌘⇧V)"),
        "分别发送（群发单显）": ("Send Individually (Undisclosed)", "個別送信（宛先を非公開）"),
        "请求已读回执": ("Request Read Receipt", "開封確認を要求"),
        "邮件优先级": ("Priority", "優先度"),
        "分别发送": ("Individual", "個別送信"),
        "重要": ("High", "重要"),
        "已读回执": ("Receipt", "開封確認"),
        "分别发送（群发单显）、邮件优先级与已读回执": ("Send individually, priority & read receipt", "個別送信・優先度・開封確認"),
        "超过 20MB，部分邮局可能拒收": ("Over 20 MB — some servers may reject", "20MB 超：一部サーバーで拒否される可能性があります"),
        "存草稿": ("Save Draft", "下書き保存"),
        "定时": ("Schedule", "予約"),
        "定时发送邮件": ("Schedule Send", "送信を予約"),
        "1 小时后": ("In 1 Hour", "1時間後"),
        "今晚 20:00": ("Tonight 20:00", "今夜 20:00"),
        "明早 09:00": ("Tomorrow 09:00", "明朝 09:00"),
        "发送时间": ("Send Time", "送信日時"),
        "确认定时发送": ("Confirm Schedule", "予約を確定"),
        "发送中…": ("Sending…", "送信中…"),
        "发送邮件 (⌘↩)": ("Send (⌘↩)", "送信 (⌘↩)"),
        "松开鼠标添加文件为邮件附件": ("Drop files to attach to this email", "ドロップしてファイルを添付"),
        "是否将当前内容保存为草稿？": ("Save changes as a draft?", "変更を下書きとして保存しますか？"),
        "保存至草稿箱": ("Save to Drafts", "下書きに保存"),
        "放弃修改": ("Discard", "破棄"),
        "继续编辑": ("Keep Editing", "編集を続ける"),
        "保存后可随时在侧边栏「草稿箱」中重新打开继续编写。": (
            "You can reopen saved drafts anytime from Drafts in the sidebar.",
            "保存した下書きはサイドバーの「下書き」からいつでも再開できます。"
        ),
        "邮件主题为空，确定直接发送吗？": ("Send with an empty subject?", "件名が空のまま送信しますか？"),
        "仍然发送": ("Send Anyway", "そのまま送信"),
        "返回补充主题": ("Add Subject", "件名を入力する"),
        "忘记添加附件？": ("Did you forget an attachment?", "添付ファイルを忘れていませんか？"),
        "选择要内嵌到正文的本地图片": ("Select an inline image to insert", "本文に挿入する画像を選択"),
        "剪贴板中没有图片（可先用 ⌃⌘⇧4 截屏到剪贴板，再点「粘贴截图」）": (
            "No image in clipboard (use ⌃⌘⇧4 to capture a screenshot first)",
            "クリップボードに画像がありません（⌃⌘⇧4 でスクリーンショットを取得してください）"
        ),
        "请输入有效的收件人邮箱地址": ("Please enter at least one valid recipient address", "有効な宛先メールアドレスを入力してください"),
        "邮箱与同步": ("Accounts & Sync", "アカウントと同期"),
        "已接入邮箱账号": ("Connected Accounts", "接続済みアカウント"),
        "集中管理全部 IMAP / SMTP 邮箱连接、颜色标识与协议兼容选项": (
            "Manage IMAP/SMTP connections, account colors, and protocol options",
            "すべての IMAP/SMTP 接続・カラー識別・プロトコル設定を一元管理"
        ),
        "添加邮箱": ("Add Account", "アカウント追加"),
        "自动收信频率": ("Auto-Sync Interval", "自動同期頻度"),
        "撤销发送延迟": ("Undo Send Delay", "送信取り消し猶予"),
        "收到新邮件时发送系统通知": ("Deliver system notifications for new mail", "新着メールをシステム通知で知らせる"),
        "在程序坞图标显示未读红点角标": ("Show unread count badge on Dock icon", "Dock アイコンに未読件数を表示"),
        "尚未添加任何邮箱账号": ("No mail accounts added yet", "メールアカウントがまだ追加されていません"),
        "签名档": ("Signatures", "署名"),
        "不使用签名": ("No Signature", "署名なし"),
        "签名名称（如：正式商务 / 内部简短 / 英文）": ("Signature name (e.g. Formal / Brief)", "署名名（例：ビジネス / 簡略）"),
        "设为该账号默认签名": ("Set as default signature for this account", "このアカウントの既定の署名にする"),
        "插入示例": ("Insert Sample", "サンプルを挿入"),
        "正式商务": ("Formal", "ビジネス"),
        "套用到本封": ("Apply Now", "このメールに適用"),
        "默认签名": ("Default Signature", "既定の署名"),
        "邮箱格式有误，请点击 × 删除后重新输入": ("Invalid email format — click × to remove and re-enter", "メールアドレスの形式が正しくありません"),
        "继续添加…": ("Add more…", "追加…"),

        // Add Account Sheet
        "添加邮箱账号": ("Add Mail Account", "メールアカウントを追加"),
        "编辑邮箱": ("Edit Account", "アカウントを編集"),
        "国内邮箱": ("China Mail", "中国メール"),
        "企业邮": ("Enterprise", "法人メール"),
        "海外邮箱": ("Global Mail", "グローバル"),
        "其他": ("Other", "その他"),
        "IMAP ID 兼容": ("IMAP ID Ready", "IMAP ID 対応"),
        "支持任意 IMAP / SMTP 或 OAuth 2.0 邮局": ("Supports any IMAP / SMTP or OAuth 2.0 mail server", "任意の IMAP / SMTP・OAuth 2.0 サーバーに対応"),
        "邮箱地址": ("Email Address", "メールアドレス"),
        "例如：name@outlook.com、name@gmail.com": ("e.g. name@outlook.com, name@gmail.com", "例：name@outlook.com, name@gmail.com"),
        "例如：name@qq.com、name@163.com、work@company.com": ("e.g. name@icloud.com, work@company.com", "例：name@icloud.com, work@company.com"),
        "账号名称（可选）": ("Account Name (Optional)", "アカウント表示名（任意）"),
        "例如：主力 QQ、Outlook 个人、公司企业邮": ("e.g. Personal Gmail, Work Outlook", "例：個人 Gmail、会社メール"),
        "账号识别色": ("Account Color", "識別カラー"),
        "点击展开分步获取指引": ("Click to expand step-by-step setup guide", "クリックして手順ガイドを表示"),
        "高级服务器与加密设置": ("Advanced Server & Encryption Settings", "詳細サーバー・暗号化設定"),
        "登录名": ("Username", "ユーザー名"),
        "默认同邮箱地址": ("Same as email by default", "既定はメールアドレスと同じ"),
        "端口": ("Port", "ポート"),
        "发送 RFC 2971 IMAP ID 身份声明": ("Send RFC 2971 IMAP ID identification", "RFC 2971 IMAP ID を送信"),
        "解决网易 163 / 126 / Yeah 等邮局报 Unsafe Login 拦截": ("Fixes 'Unsafe Login' blocks on NetEase 163 / 126 / Yeah", "NetEase 163/126 などの Unsafe Login エラーを回避"),
        "自定义回复地址 (Reply-To，可选)": ("Custom Reply-To Address (Optional)", "カスタム返信先 (Reply-To、任意)"),
        "例如：support@company.com（对方点回复时自动发往此地址）": ("e.g. support@company.com", "例：support@company.com"),
        "发件别名列表（可选，逗号分隔）": ("Sender Aliases (Optional, comma-separated)", "送信エイリアス（任意・カンマ区切り）"),
        "例如：sales@company.com, billing@company.com": ("e.g. sales@company.com, billing@company.com", "例：sales@company.com, billing@company.com"),
        "IMAP 收信": ("IMAP Incoming", "IMAP 受信"),
        "SMTP 发信": ("SMTP Outgoing", "SMTP 送信"),
        "授权码 / 专用密码": ("App Password / Auth Code", "アプリパスワード / 認証コード"),
        "邮箱密码": ("Password", "パスワード"),
        "收起指引": ("Hide Guide", "ガイドを隠す"),
        "如何获取授权码？": ("How to get an App Password?", "認証コードの取得方法は？"),
        "留空则继续沿用当前加密凭据库中的密码": ("Leave blank to keep existing encrypted password", "空欄のままにすると現在のパスワードを維持します"),
        "粘贴邮箱网页端生成的客户端授权码": ("Paste the client app password from webmail settings", "ウェブメールで発行したアプリパスワードを貼り付け"),
        "请输入邮箱登录密码": ("Enter your email password", "メールパスワードを入力"),
        "OAuth Client ID（自动记住以便下次复用）": ("OAuth Client ID (remembered automatically)", "OAuth Client ID（自動記憶）"),
        "使用内置应用": ("Use Built-in App", "組み込みアプリを使用"),
        "收起申请步骤": ("Hide Setup Steps", "手順を隠す"),
        "免费获取 Client ID": ("How to get Client ID", "Client ID の取得方法"),
        "粘贴微软 Entra ID 应用的 Client ID（如 3a4b5c...）": ("Paste Microsoft Entra ID Client ID", "Microsoft Entra ID の Client ID を貼り付け"),
        "粘贴 OAuth 桌面应用的 Client ID": ("Paste OAuth Desktop Client ID", "OAuth デスクトップアプリの Client ID を貼り付け"),
        "Client Secret（Google 桌面端必填 / 其他可选）": ("Client Secret (Required for Google / Optional otherwise)", "Client Secret（Google は必須 / その他は任意）"),
        "粘贴 OAuth Client Secret（如 GOCSPX-...）": ("Paste OAuth Client Secret (e.g. GOCSPX-...)", "OAuth Client Secret を貼り付け"),
        "已通过浏览器完成 OAuth 2.0 授权": ("Authorized via Browser OAuth 2.0", "ブラウザで OAuth 2.0 認証済み"),
        "已获得长期 Refresh Token，过期自动静默刷新": ("Refresh Token stored — auto-refreshes silently", "リフレッシュトークン取得済み（自動更新）"),
        "已获取 Access Token": ("Access Token acquired", "アクセストークン取得済み"),
        "重新授权": ("Re-authorize", "再認証"),
        "等待浏览器授权回调中…": ("Waiting for browser callback…", "ブラウザからの認証コールバックを待機中…"),
        "前往微软浏览器一键授权登录": ("Sign in with Microsoft in Browser", "ブラウザで Microsoft にサインイン"),
        "前往 Google 浏览器一键授权登录": ("Sign in with Google in Browser", "ブラウザで Google にサインイン"),
        "打开浏览器完成 OAuth 2.0 登录": ("Open Browser for OAuth 2.0 Sign-In", "ブラウザで OAuth 2.0 サインイン"),
        "已内置官方 OAuth 2.0 授权配置，登录后自动填入邮箱并静默续期": (
            "Built-in OAuth 2.0 ready — auto-fills email & refreshes silently",
            "組み込み OAuth 2.0 設定済み・自動入力＆自動更新"
        ),
        "自定义 Client ID": ("Custom Client ID", "カスタム Client ID"),

        // Theme Gallery
        "挑选 8 套全界面氛围主题，实时预览三栏配色、卡片圆角与字体风格": (
            "Choose from 8 full-window visual themes with live 3-column color, corner & typography previews",
            "8種類のテーマから選択し、3カラム配色・角丸・フォントスタイルをリアルタイムプレビュー"
        ),
        "外观模式": ("Appearance", "外観モード"),
        "阅读字号": ("Reader Font", "本文サイズ"),
        "预览卡片明暗": ("Preview Mode", "プレビュー"),
        "点击任意卡片立即切换全窗口主题": ("Click any card to switch immediately", "カードをクリックして即座にテーマ切替"),
        "当前使用": ("Active", "使用中"),
        "季度产品路线图": ("Q3 Product Roadmap", "四半期ロードマップ"),
        "界面语言": ("Language", "表示言語"),

        // Storage & iCloud
        "存储与 iCloud 同步": ("Storage & iCloud Sync", "ストレージと iCloud 同期"),
        "自定义本地邮件数据库目录，或将全部邮箱账号、加密凭据与数据安全备份至 iCloud 云盘": (
            "Choose a custom local storage directory or back up accounts, encrypted vault & mail to iCloud Drive",
            "ローカル保存先の変更や、アカウント・暗号化認証情報・メールデータの iCloud Drive バックアップを管理"
        ),
        "从 iCloud 恢复": ("Restore from iCloud", "iCloud から復元"),
        "从 iCloud 恢复全部": ("Restore All from iCloud", "iCloud からすべて復元"),
        "立即保存至 iCloud": ("Back Up to iCloud Now", "今すぐ iCloud に保存"),
        "本地保存目录": ("Local Storage Directory", "ローカル保存ディレクトリ"),
        "iCloud 主目录": ("iCloud Live", "iCloud メイン"),
        "自定义目录": ("Custom", "カスタム"),
        "系统默认": ("Default", "システム既定"),
        "在访达中打开当前目录": ("Reveal current directory in Finder", "Finder で現在のフォルダを表示"),
        "更改保存目录": ("Change Storage Location", "保存先フォルダを変更"),
        "切换后可选择迁移全部邮箱、加密凭据、模板与离线邮件，MCP 同步生效": (
            "Migrate all accounts, encrypted credentials, templates & offline mail seamlessly (MCP updates automatically)",
            "全アカウント・暗号化認証情報・テンプレート・メールを移行でき、MCP にも自動反映されます"
        ),
        "选择目录…": ("Choose Folder…", "フォルダを選択…"),
        "iCloud 云盘保存": ("iCloud Drive Backup", "iCloud Drive バックアップ"),
        "iCloud 云盘已就绪": ("iCloud Drive Ready", "iCloud Drive 利用可能"),
        "未开启 iCloud 云盘": ("iCloud Drive Unavailable", "iCloud Drive 未設定"),
        "· 含 AES-256 加密凭据": ("· Includes AES-256 Vault", "· AES-256 暗号化認証情報を含む"),
        "尚未在 iCloud 云盘创建备份": ("No iCloud Drive backup yet", "iCloud Drive にバックアップはまだありません"),
        "点击「立即保存至 iCloud」即可完整备份所有已添加邮箱、凭据与本地邮件数据": (
            "Click 'Back Up to iCloud Now' to snapshot all accounts, encrypted credentials, and local messages",
            "「今すぐ iCloud に保存」をクリックすると全アカウント・認証情報・メールをバックアップできます"
        ),
        "在访达中查看 iCloud Drive/UniMail": ("Reveal iCloud Drive/UniMail in Finder", "Finder で iCloud Drive/UniMail を開く"),
        "邮箱变动时自动保存至 iCloud": ("Auto-Back Up to iCloud on Changes", "アカウント変更時に自動バックアップ"),
        "添加或更新邮箱账号后自动生成无损快照存入 iCloud Drive/UniMail": (
            "Automatically save a lossless snapshot to iCloud Drive/UniMail when accounts change",
            "アカウント追加・更新時に iCloud Drive/UniMail へ自動でスナップショットを保存します"
        ),
        "直接以 iCloud 云盘作为实时主目录": ("Use iCloud Drive as Live Directory", "iCloud Drive をリアルタイム保存先に設定"),
        "设为实时目录": ("Set as Live Folder", "リアルタイムに設定"),
        "是否迁移现有邮件与邮箱数据？": ("Migrate Existing Mail & Account Data?", "既存のメールとアカウントデータを移行しますか？"),
        "迁移数据并切换（推荐）": ("Migrate & Switch (Recommended)", "データを移行して切替（推奨）"),
        "仅切换目录（不迁移）": ("Switch Only (No Migration)", "フォルダのみ切替（移行しない）"),
        "确认从 iCloud 恢复全部数据？": ("Restore All Data from iCloud?", "iCloud からすべてのデータを復元しますか？"),
        "立即恢复并覆盖当前数据": ("Restore & Replace Current Data", "復元して現在のデータを上書き"),
        "将从 iCloud Drive/UniMail 恢复全部已添加邮箱账号、加密凭据、发送模板与本地邮件库，并替换当前本地目录中的数据。": (
            "All accounts, encrypted credentials, templates, and local mail will be restored from iCloud Drive/UniMail, replacing local data.",
            "iCloud Drive/UniMail から全アカウント・暗号化認証情報・テンプレート・メールを復元し、現在のローカルデータを置き換えます。"
        ),
        "选择 UniMail 邮件数据保存目录": ("Choose UniMail Storage Directory", "UniMail の保存フォルダを選択"),
        "选择此目录": ("Choose Folder", "このフォルダを選択"),
        "所选目录与当前保存目录相同": ("Selected folder is already the active storage directory", "選択したフォルダは現在の保存先と同じです"),

        // Templates & MCP
        "邮件发送模板": ("Email Templates", "メールテンプレート"),
        "内置与自定义模板库 · 支持 {{日期}}、{{发件人}}、{{收件人}} 等动态变量自动替换": (
            "Built-in & custom templates with dynamic variables like {{日期}}, {{发件人}}, {{收件人}}",
            "組み込み＆カスタムテンプレート · {{日期}}、{{发件人}}、{{收件人}} などの変数自動置換に対応"
        ),
        "新建模板": ("New Template", "新規テンプレート"),
        "模板库": ("Templates", "テンプレート一覧"),
        "内置": ("Built-in", "組み込み"),
        "（无默认主题）": ("(No default subject)", "（既定件名なし）"),
        "新建自定义模板": ("New Custom Template", "新規カスタムテンプレート"),
        "选择或新建模板": ("Select or Create Template", "テンプレートを選択または作成"),
        "保存后可在写信窗口与 MCP 工具中直接套用": ("Available immediately in Compose and MCP tools once saved", "保存後すぐに作成ウィンドウと MCP ツールで利用できます"),
        "修改后点击右下角「更新模板」立即生效": ("Click 'Update Template' below to apply changes", "編集後、右下の「テンプレートを更新」をクリックして保存"),
        "用此模板写信": ("Compose with Template", "このテンプレートで作成"),
        "模板名称": ("Template Name", "テンプレート名"),
        "例如：项目进度同步": ("e.g. Weekly Status Update", "例：週次進捗報告"),
        "分类标签": ("Category", "カテゴリ"),
        "工作沟通 / 商务 / 自定义": ("Work / Business / Custom", "仕事 / ビジネス / カスタム"),
        "默认主题": ("Default Subject", "既定の件名"),
        "支持变量：{{日期}}、{{发件人}}、{{收件人}}、{{项目名}}": ("Supports variables: {{日期}}, {{发件人}}, {{收件人}}, {{项目名}}", "変数対応：{{日期}}、{{发件人}}、{{收件人}}、{{项目名}}"),
        "快速插入变量：": ("Insert Variable:", "変数を挿入："),
        "删除模板": ("Delete Template", "テンプレートを削除"),
        "保存新模板": ("Save Template", "テンプレートを保存"),
        "更新模板": ("Update Template", "テンプレートを更新"),

        "MCP · AI Agent 接入": ("MCP · AI Agent Integration", "MCP · AI Agent 連携"),
        "内置原生 stdio MCP Server（JSON-RPC 2.0）· 开放 14 个邮件自动化工具": (
            "Built-in native stdio MCP Server (JSON-RPC 2.0) exposing 14 email automation tools",
            "ネイティブ stdio MCP サーバー（JSON-RPC 2.0）内蔵 · 14個のメール自動化ツールを提供"
        ),
        "自检握手": ("Test Handshake", "接続テスト"),
        "已复制 JSON": ("JSON Copied", "JSON をコピー済み"),
        "已复制": ("Copied", "コピー済み"),
        "一键复制配置": ("Copy JSON Config", "JSON 設定をコピー"),
        "原生 MCP Server 属于 UniMail Pro 专业权益": ("Native MCP Server is a UniMail Pro feature", "ネイティブ MCP サーバーは UniMail Pro の機能です"),
        "一次性买断 Pro 后即可长期稳定使用全部 14 个 AI Agent 工具，当前可先预览接入配置。": (
            "Unlock all 14 AI Agent tools permanently with a one-time Pro license.",
            "買い切り版 Pro で14個の AI Agent ツールを永続的に利用できます。"
        ),
        "升级 / 激活 Pro": ("Upgrade / Activate Pro", "Pro にアップグレード"),
        "原生 stdio MCP Server（JSON-RPC 2.0）": ("Native stdio MCP Server (JSON-RPC 2.0)", "ネイティブ stdio MCP サーバー (JSON-RPC 2.0)"),
        "可直接接入 Antigravity、Claude Desktop、Cursor、Codex 等 AI Agent，共享 UniMail 本地数据库与加密凭据库，零弹窗安全调用。": (
            "Connect directly to Antigravity, Claude Desktop, Cursor, or Codex. Shares UniMail's local DB & encrypted vault with zero prompts.",
            "Antigravity、Claude Desktop、Cursor、Codex などの AI Agent と直接連携。ローカル DB と暗号化認証情報を安全に共有します。"
        ),
        "客户端 MCP 配置（复制粘贴到 Agent 配置即可接入）": ("Client MCP Configuration (paste into your AI Agent config)", "クライアント MCP 設定（Agent 設定に貼り付けて連携）"),
        "运行 MCP 握手自检": ("Run MCP Handshake Self-Test", "MCP ハンドシェイク診断を実行"),
        "全部本地执行 · 隐私零外泄": ("100% Local Execution · Zero Cloud Leakage", "完全ローカル実行・プライバシー保護"),
        "正在握手检测…": ("Testing handshake…", "ハンドシェイク確認中…"),
        "MCP 配置 JSON": ("MCP Config JSON", "MCP 設定 JSON"),

        // Rules, Attachments, Contacts, Scheduled Sends
        "邮箱": ("Account", "アカウント"),
        "全部邮箱": ("All Accounts", "すべてのアカウント"),
        "搜索文件名、邮件主题或发件人…": ("Search filename, subject, or sender…", "ファイル名・件名・差出人を検索…"),
        "正在检索本地缓存附件…": ("Indexing cached attachments…", "ローカル添付ファイルを検索中…"),
        "暂无符合条件的附件": ("No Matching Attachments", "条件に一致する添付ファイルはありません"),
        "打开包含附件的邮件后，附件会自动缓存至本地并按文档、图片、压缩包智能归类在此处。": (
            "Attachments are automatically cached and categorized here as you open emails.",
            "添付ファイル付きメールを開くと自動的にキャッシュされ、種類別に分類されます。"
        ),
        "无法读取附件数据": ("Unable to load attachment data", "添付データを読み込めませんでした"),
        "跳转至原邮件": ("Jump to Original Message", "元のメールへ移動"),
        "邮件自动规则": ("Automatic Mail Rules", "メール自動ルール"),
        "新邮件同步到达时按条件自动标记已读、加星标或归档至指定文件夹": (
            "Automatically mark read, star, archive, or move incoming messages matching your criteria",
            "新着メールを条件に応じて自動で既読・スター・アーカイブ・フォルダ移動します"
        ),
        "执行中…": ("Running…", "実行中…"),
        "立即对收件箱执行": ("Run on Inbox Now", "今すぐ受信トレイに実行"),
        "新建自动规则": ("Create New Rule", "新規ルールを作成"),
        "支持逗号分隔多个关键词": ("Comma-separated keywords supported", "カンマ区切りで複数キーワード指定可"),
        "规则名称": ("Rule Name", "ルール名"),
        "例如：账单自动归档": ("e.g. Auto-archive invoices", "例：請求書を自動アーカイブ"),
        "适用邮箱": ("Account Scope", "対象アカウント"),
        "匹配字段": ("Match Field", "対象フィールド"),
        "包含关键词": ("Contains Keywords", "キーワードを含む"),
        "如：发票, 账单, newsletter": ("e.g. invoice, receipt, newsletter", "例：請求書, 領収書, newsletter"),
        "触发动作": ("Action", "実行アクション"),
        "目标文件夹": ("Target Folder", "移動先フォルダ"),
        "请选择目标文件夹": ("Select target folder", "移動先フォルダを選択"),
        "添加规则": ("Add Rule", "ルールを追加"),
        "已配置的规则": ("Configured Rules", "設定済みルール"),
        "尚未配置自动规则": ("No Auto Rules Yet", "自動ルールがまだありません"),
        "可创建规则自动将推广邮件标为已读、给重要客户邮件加星标，或按关键词自动归档。": (
            "Create rules to automatically mark newsletters read, star VIP clients, or file receipts.",
            "メルマガの自動既読や重要顧客へのスター付与、キーワード別アーカイブを設定できます。"
        ),
        "删除规则": ("Delete Rule", "ルールを削除"),
        "常用联系人": ("General", "よく使う連絡先"),
        "导入历史往来": ("Import Recent", "履歴から取込"),
        "导入 vCard/CSV": ("Import vCard/CSV", "vCard/CSV 取込"),
        "导出 vCard": ("Export vCard", "vCard 書き出し"),
        "新增 / 更新联系人": ("Add / Update Contact", "連絡先を追加 / 更新"),
        "姓名 / 称呼": ("Name", "名前"),
        "邮箱地址 *": ("Email Address *", "メールアドレス *"),
        "分组（如：同事、客户）": ("Group (e.g. Team, Clients)", "グループ（例：同僚、顧客）"),
        "备注（选填）": ("Notes (Optional)", "メモ（任意）"),
        "VIP 联系人": ("VIP Contact", "VIP 連絡先"),
        "保存联系人": ("Save Contact", "連絡先を保存"),
        "搜索姓名、邮箱、分组或备注…": ("Search name, email, group, or notes…", "名前・メール・グループ・メモを検索…"),
        "群发单显：每人仅看到自己的邮箱地址": ("Individual Send: each recipient only sees their own address", "個別送信：各受信者には自分のアドレスのみ表示されます"),
        "暂无联系人": ("No Contacts Yet", "連絡先がありません"),
        "可在上方手动添加，或点击右上角「导入历史往来」 / 「导入 vCard/CSV」一键批量建立通讯录。": (
            "Add contacts above, or import from recent correspondence or vCard/CSV.",
            "上から追加するか、右上の履歴取込・vCard/CSV インポートで一括登録できます。"
        ),
        "删除联系人": ("Delete Contact", "連絡先を削除"),
        "历史往来": ("Recent", "履歴"),
        "历史联系人已全部在通讯录中": ("All recent correspondents are already in Contacts", "履歴の連絡先はすでにすべて登録済みです"),
        "导入通讯录 (.vcf / .csv)": ("Import Contacts (.vcf / .csv)", "連絡先をインポート (.vcf / .csv)"),
        "未在文件中识别到有效的联系人邮箱": ("No valid contact emails found in file", "有効なメールアドレスが見つかりませんでした"),
        "定时发送队列": ("Scheduled Sends", "予約送信キュー"),
        "新建定时邮件": ("New Scheduled Email", "新規予約メール"),
        "当前没有待发送的定时邮件": ("No Scheduled Messages", "予約中のメールはありません"),
        "在写信窗口点击右下角「定时」按钮，即可预约未来任意时间自动发出，支持群发单显与随时撤回修改。": (
            "Click 'Schedule' in Compose to send emails at any future time. Cancel or edit anytime.",
            "作成ウィンドウ右下の「予約」から送信日時を指定できます。いつでも編集・取消が可能です。"
        ),
        "群发单显": ("Individual", "個別送信"),
        "取消并编辑": ("Cancel & Edit", "キャンセルして編集"),

        // Help Center & Shortcuts
        "搜索帮助主题或快捷键…": ("Search help topics or shortcuts…", "ヘルプやショートカットを検索…"),
        "所有独立工具均直接在右侧工作区展开，随时点击左侧收件箱返回邮件浏览。": (
            "All workspace tools open right here — click any mailbox on the left to return to your mail.",
            "すべてのツールは右ペインで開きます。左のメールボックスをクリックするとメール閲覧に戻ります。"
        ),
        "功能使用指南": ("User Guide", "機能ガイド"),
        "键盘快捷键速查表": ("Keyboard Shortcuts Reference", "キーボードショートカット一覧"),
        "已开启自动检测更新（启动时及每 6 小时检查一次官网最新版本）": (
            "Automatic update checks enabled (on launch and every 6 hours)",
            "自動アップデート確認が有効です（起動時および6時間ごとに確認）"
        ),
        "UniMail 键盘流快捷键": ("UniMail Keyboard Shortcuts", "UniMail キーボードショートカット"),
        "单键快捷操作（非输入状态）": ("Single-Key Power Shortcuts (Outside Text Fields)", "単キーショートカット（入力欄以外）"),
        "全局与组合键": ("Global & Modifier Shortcuts", "グローバル・修飾キー"),

        // Inbox Zero
        "Inbox Zero · 全部未读已清空": ("Inbox Zero · All Caught Up", "Inbox Zero · 未読はすべて処理済み"),
        "所有邮箱的未读消息都已处理完毕，享受此刻的专注与宁静。": (
            "Every unread message across all accounts is handled. Enjoy the calm.",
            "すべてのアカウントの未読メールを処理しました。静かな時間をお楽しみください。"
        ),
        "查看全部邮件": ("Show All Messages", "すべてのメールを表示"),

        // Command Palette
        "输入命令、邮件关键词或切换邮箱…（↑↓ 选择，↩ 执行）": (
            "Type a command, search mail, or switch account… (↑↓ select, ↩ run)",
            "コマンド・メール検索・アカウント切替を入力…（↑↓ 選択、↩ 実行）"
        ),
        "没有匹配的快捷指令或邮件": ("No matching commands or messages", "一致するコマンドやメールが見つかりません"),

        // License
        "升级 UniMail Pro": ("Upgrade to UniMail Pro", "UniMail Pro にアップグレード"),
        "感谢支持独立开发！您已永久解锁全部专业功能与离线授权权益": (
            "Thank you for supporting indie development! All Pro features are permanently unlocked.",
            "個人開発へのご支援ありがとうございます！すべての Pro 機能が永続的に有効です。"
        ),
        "一次性买断 · 无月费订阅 · 微信 / 支付宝购买自动发卡，1 秒离线激活": (
            "One-time purchase · No subscription · Instant offline Ed25519 license activation",
            "買い切りライセンス · サブスク不要 · オフラインで即時有効化"
        ),
        "取消本机激活": ("Deactivate This Mac", "この Mac の認証を解除"),
        "确定取消本机的 Pro 授权激活吗？": ("Deactivate Pro License on This Mac?", "この Mac の Pro ライセンスを解除しますか？"),
        "取消激活": ("Deactivate", "解除する"),
        "保留激活": ("Keep Active", "維持する"),
        "取消后本机将切回免费版（已有邮箱与本地邮件数据不会被删除），您随时可以重新输入原激活码恢复 Pro。": (
            "Your accounts and local mail will remain intact. You can re-enter your key anytime.",
            "アカウントやメールデータは削除されません。元のライセンスキーでいつでも再有効化できます。"
        ),
        "已通过本地 Ed25519 非对称加密离线验签，无需联网，永久有效": (
            "Verified offline via local Ed25519 signature — no internet required, valid forever",
            "ローカル Ed25519 オフライン署名検証済み・永久有効"
        ),
        "授权编号": ("License ID", "ライセンス ID"),
        "支持设备数": ("Devices", "対応台数"),
        "免费大版本更新": ("Updates", "アップデート"),
        "永久免费更新": ("Lifetime Free Updates", "永久無料アップデート"),
        "复制备份激活码": ("Copy License Key", "キーをコピー"),
        "已有激活码？立即离线激活": ("Already have a key? Activate offline", "ライセンスキーをお持ちですか？"),
        "支持 Ed25519 本地离线验签 · 无需翻墙": ("Offline Ed25519 verification", "Ed25519 オフライン検証対応"),
        "粘贴以 UNIMAIL-V1- 开头的激活码…": ("Paste key starting with UNIMAIL-V1-…", "UNIMAIL-V1- で始まるキーを貼り付け…"),
        "激活 Pro": ("Activate Pro", "Pro を有効化"),

        // Privacy Lock & App Update
        "生物识别": ("Biometrics", "生体認証"),
        "系统密码": ("System Password", "システムパスワード"),
        "解锁 UniMail 以查看您的邮件": ("Unlock UniMail to view your emails", "メールを表示するために UniMail のロックを解除"),
        "使用登录密码": ("Use Login Password", "ログインパスワードを使用"),
        "当前设备不支持系统解锁认证": ("System authentication is unavailable on this Mac", "この Mac ではシステム認証を利用できません"),
        "正在检查新版本…": ("Checking for updates…", "アップデートを確認中…"),
        "检查更新失败：服务器暂时不可用": ("Update check failed: server temporarily unavailable", "確認に失敗しました：サーバーに接続できません"),
        "已在浏览器中打开下载链接": ("Opened download link in browser", "ブラウザでダウンロードリンクを開きました"),
        "安装包 SHA-256 校验未通过，已取消安装": ("Installer SHA-256 verification failed — cancelled", "インストーラの SHA-256 検証に失敗したため中止しました"),
        "下载完成，正在打开安装包…": ("Download complete — opening installer…", "ダウンロード完了・インストーラを開いています…"),
        "自动下载失败，已转由浏览器下载": ("Automatic download failed — opened in browser", "自動ダウンロードに失敗したためブラウザで開きました"),

        // Date Groups
        "今天": ("Today", "今日"),
        "昨天": ("Yesterday", "昨日"),
        "本周": ("This Week", "今週"),
        "更早": ("Earlier", "それ以前"),

        // Misc Banner Messages
        "当前列表已全部是已读状态": ("All visible messages are already read", "表示中のメールはすべて既読です"),
        "已清除颜色标签": ("Color label cleared", "カラーラベルを解除しました"),
        "已清除待办提醒": ("Reminder cleared", "リマインダーを解除しました"),
        "已保存邮件私人备注": ("Private note saved", "プライベートメモを保存しました"),
        "已清除邮件备注": ("Private note cleared", "プライベートメモを削除しました"),
        "已清除选中邮件的颜色标签": ("Cleared labels for selected messages", "選択したメールのラベルを解除しました"),
        "已清空所有演示账号数据": ("Cleared all demo accounts and data", "デモアカウントとデータを削除しました"),
        "暂不支持跨不同邮箱账号拖拽移动文件夹": ("Moving messages across different accounts is not supported", "異なるアカウント間でのフォルダ移動には対応していません"),
        "已取消定时发送，内容已恢复至写信窗口": ("Scheduled send cancelled and reopened in Compose", "予約送信をキャンセルし作成ウィンドウで開きました"),
        "当前收件箱暂无匹配规则的邮件": ("No messages in Inbox matched active rules", "ルールに一致するメールはありませんでした"),
        "已加载 4 个演示邮箱（QQ、163、阿里企业邮、iCloud），可随时一键清除": (
            "Loaded 4 demo accounts — clear anytime from the sidebar footer",
            "4つのデモアカウントを読み込みました（左下からいつでも終了可能）"
        ),
        "已取消本机的 Pro 授权激活（本地邮件数据均已保留）": (
            "Deactivated Pro license on this Mac (local mail preserved)",
            "この Mac の Pro 認証を解除しました（ローカルデータは保持されます）"
        ),
        "没有可撤销的操作": ("Nothing to undo", "取り消せる操作がありません"),
        "已取消发送，邮件已重新打开编辑": ("Send cancelled — reopened in Compose", "送信を取り消し、作成ウィンドウで再度開きました"),
        "草稿已保存": ("Draft saved", "下書きを保存しました"),
        "已发送已读回执": ("Read receipt sent", "開封確認を送信しました"),
        "已忽略已读回执请求": ("Read receipt request ignored", "開封確認リクエストを無視しました"),
        "已保存至本地废纸篓": ("Moved to Trash", "ゴミ箱に移動しました"),
        "已归档邮件": ("Message archived", "アーカイブしました"),
        "暂无更多更早的历史邮件": ("No older messages on server", "これ以上古いメールはありません")
    ]
}

// MARK: - Concise Global Free Helpers

@MainActor
@inline(__always)
func L(_ zh: String) -> String {
    L10n.shared.t(zh)
}

@MainActor
@inline(__always)
func L(_ zh: String, en: String, ja: String) -> String {
    L10n.shared.tr(zh, en, ja)
}

// MARK: - Localized Extensions for UniMailCore & UniMailApp Enums

extension MailDateGroup {
    @MainActor
    var localizedTitle: String {
        switch self {
        case .today: return L("今天")
        case .yesterday: return L("昨天")
        case .thisWeek: return L("本周")
        case .earlier: return L("更早")
        }
    }
}

extension WorkspaceToolPage {
    @MainActor
    var localizedTitle: String {
        L(rawValue)
    }
}

extension MessageQuickFilter {
    @MainActor
    var localizedTitle: String {
        switch self {
        case .all: return L("全部")
        case .unread: return L("未读")
        case .starred: return L("星标")
        case .attachments: return L("含附件")
        }
    }
}

extension MessageSortOrder {
    @MainActor
    var localizedTitle: String {
        switch self {
        case .newest: return L("最新优先", en: "Newest First", ja: "新しい順")
        case .oldest: return L("最早优先", en: "Oldest First", ja: "古い順")
        case .unreadFirst: return L("未读优先", en: "Unread First", ja: "未読優先")
        case .senderAsc: return L("发件人 A–Z", en: "Sender A–Z", ja: "差出人 A–Z")
        case .largestFirst: return L("邮件大小", en: "Largest First", ja: "サイズが大きい順")
        }
    }
}

extension ListDensity {
    @MainActor
    var localizedTitle: String {
        switch self {
        case .comfortable: return L("舒适", en: "Comfortable", ja: "ゆったり")
        case .compact: return L("紧凑", en: "Compact", ja: "コンパクト")
        }
    }
}

extension AppAppearance {
    @MainActor
    var localizedTitle: String {
        switch self {
        case .system: return L("跟随系统")
        case .light: return L("浅色")
        case .dark: return L("深色")
        }
    }
}

extension VisualVibe {
    @MainActor
    var localizedTitle: String {
        switch self {
        case .swiss: return L("极简瑞士", en: "Swiss Minimal", ja: "スイス・ミニマル")
        case .aurora: return L("流光暗夜", en: "Aurora Night", ja: "オーロラナイト")
        case .warmPaper: return L("暖纸手账", en: "Warm Paper", ja: "ウォームペーパー")
        case .cyberMono: return L("终端极客", en: "Cyber Mono", ja: "サイバーモノ")
        case .inkBamboo: return L("松烟墨韵", en: "Ink Bamboo", ja: "松煙墨韻")
        case .sakuraCream: return L("樱花奶霜", en: "Sakura Cream", ja: "桜クリーム")
        case .amberSunset: return L("琥珀日落", en: "Amber Sunset", ja: "アンバーサンセット")
        case .oceanMidnight: return L("深海午夜", en: "Ocean Midnight", ja: "オーシャンミッドナイト")
        }
    }

    @MainActor
    var localizedSubtitle: String {
        switch self {
        case .swiss: return L("清爽克制 · 原生高效", en: "Crisp & Calm · Native Focus", ja: "洗練ミニマル・ネイティブ設計")
        case .aurora: return L("流动光晕 · 紫蓝星云", en: "Luminous Nebula · Violet Glow", ja: "揺らぐ光彩・星雲バイオレット")
        case .warmPaper: return L("温暖书纸 · 衬线阅读", en: "Editorial Paper · Serif Reading", ja: "温かな紙面・明朝体リーディング")
        case .cyberMono: return L("等宽锐利 · 霓虹青绿", en: "Sharp Monospace · Neon Cyan", ja: "等幅シャープ・ネオンシアン")
        case .inkBamboo: return L("东方竹青 · 宣纸护眼", en: "Bamboo Jade · Eye-Friendly", ja: "東洋の竹青・目に優しい和紙調")
        case .sakuraCream: return L("柔雾樱粉 · 轻盈奶霜", en: "Soft Sakura · Airy Cream", ja: "淡い桜色・軽やかクリーム")
        case .amberSunset: return L("暖杏金沙 · 落日琥珀", en: "Warm Apricot · Golden Amber", ja: "暖かな杏色・夕暮れアンバー")
        case .oceanMidnight: return L("冰川雾蓝 · 静谧专注", en: "Glacier Mist · Deep Focus", ja: "氷河ブルー・静謐な集中空間")
        }
    }
}

extension AutoSyncInterval {
    @MainActor
    var localizedDisplayName: String {
        switch self {
        case .manual: return L("仅手动收信", en: "Manual Only", ja: "手動のみ")
        case .oneMinute: return L("每 1 分钟", en: "Every 1 Minute", ja: "1分ごと")
        case .threeMinutes: return L("每 3 分钟（推荐）", en: "Every 3 Minutes (Recommended)", ja: "3分ごと（推奨）")
        case .fiveMinutes: return L("每 5 分钟", en: "Every 5 Minutes", ja: "5分ごと")
        case .fifteenMinutes: return L("每 15 分钟", en: "Every 15 Minutes", ja: "15分ごと")
        }
    }

    @MainActor
    var localizedShortLabel: String {
        switch self {
        case .manual: return L("手动收信", en: "Manual", ja: "手動")
        case .oneMinute: return L("每1分钟自动", en: "Every 1m", ja: "1分毎")
        case .threeMinutes: return L("每3分钟自动", en: "Every 3m", ja: "3分毎")
        case .fiveMinutes: return L("每5分钟自动", en: "Every 5m", ja: "5分毎")
        case .fifteenMinutes: return L("每15分钟自动", en: "Every 15m", ja: "15分毎")
        }
    }
}

extension UndoSendDelay {
    @MainActor
    var localizedDisplayName: String {
        switch self {
        case .off: return L("关闭（立即发送）", en: "Off (Send Immediately)", ja: "オフ（即時送信）")
        case .fiveSeconds: return L("5 秒内可撤销（推荐）", en: "5 Seconds (Recommended)", ja: "5秒間取り消し可（推奨）")
        case .tenSeconds: return L("10 秒内可撤销", en: "10 Seconds", ja: "10秒間取り消し可")
        }
    }

    @MainActor
    var localizedShortLabel: String {
        switch self {
        case .off: return L("关闭", en: "Off", ja: "オフ")
        case .fiveSeconds: return L("5 秒", en: "5s", ja: "5秒")
        case .tenSeconds: return L("10 秒", en: "10s", ja: "10秒")
        }
    }
}

extension AutoMarkReadDelay {
    @MainActor
    var localizedDisplayName: String {
        switch self {
        case .immediate: return L("选中立即标为已读", en: "Immediately on Select", ja: "選択時に即座に既読")
        case .twoSeconds: return L("停留 2 秒后标为已读", en: "After 2 Seconds", ja: "2秒表示後に既読")
        case .fiveSeconds: return L("停留 5 秒后标为已读", en: "After 5 Seconds", ja: "5秒表示後に既読")
        case .manual: return L("不自动标为已读（手动）", en: "Manual Only", ja: "自動で既読にしない")
        }
    }

    @MainActor
    var localizedShortLabel: String {
        switch self {
        case .immediate: return L("立即", en: "Instant", ja: "即時")
        case .twoSeconds: return L("2 秒", en: "2s", ja: "2秒")
        case .fiveSeconds: return L("5 秒", en: "5s", ja: "5秒")
        case .manual: return L("手动", en: "Manual", ja: "手動")
        }
    }
}

extension SnoozePreset {
    @MainActor
    var localizedTitle: String {
        switch self {
        case .oneHour: return L("1 小时后", en: "In 1 Hour", ja: "1時間後")
        case .tonight: return L("今晚 20:00", en: "Tonight 20:00", ja: "今夜 20:00")
        case .tomorrowMorning: return L("明早 09:00", en: "Tomorrow 09:00", ja: "明朝 09:00")
        case .nextWeek: return L("下周一 09:00", en: "Next Monday 09:00", ja: "来週月曜 09:00")
        }
    }
}

extension MailLabelColor {
    @MainActor
    var localizedName: String {
        switch self {
        case .red: return L("重要", en: "Important", ja: "重要")
        case .orange: return L("待办", en: "To Do", ja: "ToDo")
        case .green: return L("财务", en: "Finance", ja: "財務")
        case .blue: return L("工作", en: "Work", ja: "仕事")
        case .purple: return L("个人", en: "Personal", ja: "個人")
        }
    }
}

extension MailPriority {
    @MainActor
    var localizedName: String {
        switch self {
        case .normal: return L("普通", en: "Normal", ja: "標準")
        case .high: return L("重要（高优先级）", en: "High Priority", ja: "高優先度")
        case .low: return L("低优先级", en: "Low Priority", ja: "低優先度")
        }
    }
}

extension SecurityMode {
    @MainActor
    var localizedName: String {
        switch self {
        case .implicitTLS: return L("SSL / TLS（推荐）", en: "SSL / TLS (Recommended)", ja: "SSL / TLS（推奨）")
        case .startTLS: return "STARTTLS"
        case .none: return L("无加密（不推荐）", en: "None (Unencrypted)", ja: "暗号化なし（非推奨）")
        }
    }
}

extension AuthMethod {
    @MainActor
    var localizedName: String {
        switch self {
        case .password: return L("授权码 / 密码", en: "Password / App Code", ja: "パスワード / 認証コード")
        case .oauth2: return L("OAuth 2.0 浏览器授权", en: "OAuth 2.0 Browser Sign-In", ja: "OAuth 2.0 ブラウザ認証")
        }
    }
}

extension AccountColor {
    @MainActor
    var localizedName: String {
        switch self {
        case .blue: return L("海蓝", en: "Ocean Blue", ja: "ブルー")
        case .green: return L("翠绿", en: "Emerald Green", ja: "グリーン")
        case .orange: return L("暖橙", en: "Warm Orange", ja: "オレンジ")
        case .purple: return L("丁香紫", en: "Lilac Purple", ja: "パープル")
        case .red: return L("绯红", en: "Crimson Red", ja: "レッド")
        case .teal: return L("青碧", en: "Teal", ja: "ティール")
        case .pink: return L("樱粉", en: "Sakura Pink", ja: "ピンク")
        case .indigo: return L("靛蓝", en: "Indigo", ja: "インディゴ")
        }
    }
}

extension MailRuleField {
    @MainActor
    var localizedName: String {
        switch self {
        case .any: return L("发件人 / 主题 / 正文", en: "Sender / Subject / Body", ja: "差出人・件名・本文")
        case .from: return L("发件人包含", en: "Sender Contains", ja: "差出人に含む")
        case .subject: return L("主题包含", en: "Subject Contains", ja: "件名に含む")
        case .body: return L("正文 / 摘要包含", en: "Body / Snippet Contains", ja: "本文・抜粋に含む")
        }
    }
}

extension MailRuleAction {
    @MainActor
    var localizedName: String {
        switch self {
        case .markRead: return L("自动标为已读", en: "Mark as Read", ja: "自動で既読にする")
        case .star: return L("自动添加星标", en: "Add Star", ja: "自動でスターを付ける")
        case .archive: return L("自动归档", en: "Archive Automatically", ja: "自動でアーカイブ")
        case .moveToFolder: return L("移动到指定文件夹", en: "Move to Folder", ja: "指定フォルダへ移動")
        case .delete: return L("自动删除", en: "Delete Automatically", ja: "自動で削除")
        }
    }
}

extension AttachmentCategory {
    @MainActor
    var localizedName: String {
        switch self {
        case .all: return L("全部")
        case .images: return L("图片", en: "Images", ja: "画像")
        case .documents: return L("文档", en: "Documents", ja: "書類")
        case .archives: return L("压缩包", en: "Archives", ja: "アーカイブ")
        case .other: return L("其他", en: "Other", ja: "その他")
        }
    }
}
