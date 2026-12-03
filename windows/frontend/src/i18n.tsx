import React, { createContext, useCallback, useContext, useEffect, useMemo, useState } from 'react';

export type AppLanguagePref = 'system' | 'zh-Hans' | 'en' | 'ja';
export type ResolvedLang = 'zh-Hans' | 'en' | 'ja';

const STORAGE_KEY = 'unimail.language';

export function resolveSystemLang(): ResolvedLang {
  const candidates: string[] = [];
  if (typeof navigator !== 'undefined') {
    if (Array.isArray(navigator.languages)) {
      candidates.push(...navigator.languages);
    }
    if (navigator.language) {
      candidates.push(navigator.language);
    }
  }
  for (const raw of candidates) {
    const lc = raw.toLowerCase();
    if (lc.startsWith('zh')) return 'zh-Hans';
    if (lc.startsWith('ja')) return 'ja';
    if (lc.startsWith('en')) return 'en';
  }
  return 'en';
}

export function normalizeLangPref(val?: string | null): AppLanguagePref {
  if (val === 'zh-Hans' || val === 'en' || val === 'ja' || val === 'system') return val;
  return 'system';
}

export function resolveLanguage(pref: AppLanguagePref): ResolvedLang {
  return pref === 'system' ? resolveSystemLang() : pref;
}

export function localeForLang(lang: ResolvedLang): string {
  switch (lang) {
    case 'zh-Hans':
      return 'zh-CN';
    case 'ja':
      return 'ja-JP';
    default:
      return 'en-US';
  }
}

export function htmlLangForLang(lang: ResolvedLang): string {
  switch (lang) {
    case 'zh-Hans':
      return 'zh-CN';
    case 'ja':
      return 'ja';
    default:
      return 'en';
  }
}

export const LANGUAGE_LABELS: Record<ResolvedLang, string> = {
  'zh-Hans': '简体中文',
  en: 'English',
  ja: '日本語',
};

const DICT: Record<string, { en: string; ja: string }> = {
  // General & Common
  '取消': { en: 'Cancel', ja: 'キャンセル' },
  '保存': { en: 'Save', ja: '保存' },
  '完成': { en: 'Done', ja: '完了' },
  '关闭': { en: 'Close', ja: '閉じる' },
  '添加': { en: 'Add', ja: '追加' },
  '删除': { en: 'Delete', ja: '削除' },
  '撤销': { en: 'Undo', ja: '元に戻す' },
  '全部': { en: 'All', ja: 'すべて' },
  '搜索': { en: 'Search', ja: '検索' },
  '加载中…': { en: 'Loading…', ja: '読み込み中…' },
  '跟随系统': { en: 'Follow System', ja: 'システムに従う' },
  '浅色模式': { en: 'Light', ja: 'ライト' },
  '深色模式': { en: 'Dark', ja: 'ダーク' },
  '界面语言': { en: 'Language', ja: '表示言語' },
  '切换语言': { en: 'Switch Language', ja: '言語を切り替え' },

  // App Shell & Topbar
  '正在初始化 UniMail 工作台…': { en: 'Initializing UniMail workspace…', ja: 'UniMail ワークスペースを初期化中…' },
  'UniMail 隐私锁已启用': { en: 'UniMail Privacy Lock Enabled', ja: 'UniMail プライバシーロックが有効です' },
  '输入本地隐私 PIN 解锁': { en: 'Enter local privacy PIN', ja: 'プライバシー PIN を入力' },
  '解锁': { en: 'Unlock', ja: 'ロック解除' },
  'PIN 密码不正确，请重试': { en: 'Incorrect PIN. Please try again.', ja: 'PIN が正しくありません。もう一度お試しください。' },
  '展开侧边栏': { en: 'Show Sidebar', ja: 'サイドバーを表示' },
  '收起侧边栏': { en: 'Hide Sidebar', ja: 'サイドバーを隠す' },
  '立即同步全部邮箱 (Ctrl+R)': { en: 'Sync All Accounts (Ctrl+R)', ja: 'すべてのアカウントを同期 (Ctrl+R)' },
  '撰写新邮件 (Ctrl+N)': { en: 'Compose New Email (Ctrl+N / c)', ja: '新規メール作成 (Ctrl+N / c)' },
  '命令面板 (Ctrl+K)': { en: 'Command Palette (Ctrl+K)', ja: 'コマンドパレット (Ctrl+K)' },
  '添加邮箱账号': { en: 'Add Mail Account', ja: 'メールアカウントを追加' },
  '切换浅色模式': { en: 'Switch to Light Mode', ja: 'ライトモードに切り替え' },
  '切换深色模式': { en: 'Switch to Dark Mode', ja: 'ダークモードに切り替え' },
  '外观与系统偏好设置': { en: 'Themes & Preferences', ja: 'テーマと環境設定' },
  '立即锁定': { en: 'Lock Now', ja: '今すぐロック' },
  '键盘快捷键 (?)': { en: 'Keyboard Shortcuts (?)', ja: 'キーボードショートカット (?)' },
  '一键下载并安装': { en: 'Download & Install', ja: 'ダウンロードしてインストール' },
  '下载中…': { en: 'Downloading…', ja: 'ダウンロード中…' },
  '稍后提醒': { en: 'Remind Later', ja: '後で通知' },
  '正在后台下载更新包并校验 SHA-256…': {
    en: 'Downloading update & verifying SHA-256…',
    ja: 'アップデートをダウンロードして SHA-256 を検証中…',
  },
  '下载完成，正在启动安装向导…': {
    en: 'Download complete. Launching installer…',
    ja: 'ダウンロード完了。インストーラーを起動中…',
  },
  '全部邮箱已是最新状态': { en: 'All accounts are up to date', ja: 'すべてのメールは最新です' },
  '已永久删除邮件': { en: 'Email permanently deleted', ja: 'メールを完全に削除しました' },
  '已拖拽添加星标': { en: 'Starred via drag & drop', ja: 'ドラッグしてスターを付けました' },
  '已移动邮件到目标文件夹': { en: 'Moved email to target folder', ja: 'メールをフォルダに移動しました' },
  '已退出演示工作台': { en: 'Exited demo workspace', ja: 'デモワークスペースを終了しました' },
  '已加载 4 账号演示工作台': { en: 'Loaded 4-account demo workspace', ja: '4アカウントのデモを読み込みました' },
  '快捷回复已发送': { en: 'Quick reply sent', ja: 'クイック返信を送信しました' },
  '已更新邮件标签与备注': { en: 'Updated label & note', ja: 'ラベルとメモを更新しました' },
  '已保存账号设置': { en: 'Account settings saved', ja: 'アカウント設定を保存しました' },
  '已切换主题': { en: 'Theme switched', ja: 'テーマを切り替えました' },
  '账号显示名称': { en: 'Display Name', ja: '表示名' },
  '账号色标：': { en: 'Account Color:', ja: 'アカウント色：' },
  '发件默认签名': { en: 'Default Signature', ja: 'デフォルト署名' },
  '例如：Best regards, Alex': { en: 'e.g. Best regards, Alex', ja: '例：よろしくお願いいたします。田中' },
  '移除此账号': { en: 'Remove Account', ja: 'このアカウントを削除' },

  // Mailboxes & Sidebar
  '统一收件': { en: 'MAILBOXES', ja: 'メールボックス' },
  '统一收件箱': { en: 'Unified Inbox', ja: '統合受信トレイ' },
  '未读邮件': { en: 'Unread', ja: '未読メール' },
  '星标邮件': { en: 'Starred', ja: 'スター付き' },
  '待办提醒': { en: 'Todos & Reminders', ja: 'タスク・リマインダー' },
  '已发送': { en: 'Sent', ja: '送信済み' },
  '草稿箱': { en: 'Drafts', ja: '下書き' },
  '归档': { en: 'Archive', ja: 'アーカイブ' },
  '废纸篓': { en: 'Trash', ja: 'ゴミ箱' },
  '垃圾邮件': { en: 'Junk', ja: '迷惑メール' },
  '全部邮件': { en: 'All Mail', ja: 'すべてのメール' },
  '收件箱': { en: 'Inbox', ja: '受信トレイ' },
  '效率工具': { en: 'TOOLS', ja: 'ツール' },
  '附件中心': { en: 'Attachments', ja: '添付ファイル' },
  '自动规则': { en: 'Auto Rules', ja: '自動ルール' },
  '通讯录': { en: 'Contacts', ja: '連絡先' },
  '发送模板': { en: 'Templates', ja: 'テンプレート' },
  '主题外观': { en: 'Themes & Prefs', ja: 'テーマと設定' },
  '存储与备份': { en: 'Storage & Backup', ja: 'ストレージとバックアップ' },
  'MCP · AI Agent': { en: 'MCP · AI Agent', ja: 'MCP · AI Agent' },
  '帮助与快捷键': { en: 'Help & Shortcuts', ja: 'ヘルプとショートカット' },
  '演示': { en: 'Demo', ja: 'デモ' },
  '管理账号（签名/颜色/删除）': { en: 'Manage Account (Signature / Color / Remove)', ja: 'アカウント管理（署名・色・削除）' },
  '正在同步…': { en: 'Syncing…', ja: '同期中…' },
  '手动同步': { en: 'Manual Sync', ja: '手動同期' },
  '退出演示': { en: 'Exit Demo', ja: 'デモを終了' },
  '加载演示': { en: 'Load Demo', ja: 'デモを読み込む' },

  // MessageList
  '搜索邮件... (Ctrl+F)': { en: 'Search emails… (/ or Ctrl+F)', ja: 'メールを検索… (/ または Ctrl+F)' },
  '清除搜索': { en: 'Clear search', ja: '検索をクリア' },
  '清除筛选': { en: 'Clear filters', ja: 'フィルターをクリア' },
  '批量多选': { en: 'Multi-Select', ja: '複数選択' },
  '列表显示偏好': { en: 'List Display Options', ja: 'リスト表示設定' },
  '列表显示设置': { en: 'Display Settings', ja: 'リスト表示設定' },
  '行距密度': { en: 'Density', ja: '行密度' },
  '紧凑': { en: 'Compact', ja: 'コンパクト' },
  '舒适': { en: 'Cozy', ja: '標準' },
  '宽松': { en: 'Spacious', ja: 'ゆったり' },
  '摘要行数': { en: 'Preview Lines', ja: 'プレビュー行数' },
  '主标题优先': { en: 'Primary Line', ja: '先頭表示' },
  '发件人': { en: 'Sender', ja: '差出人' },
  '主题': { en: 'Subject', ja: '件名' },
  '自动标已读': { en: 'Auto Mark Read', ja: '自動既読' },
  '立即': { en: 'Instant', ja: '即時' },
  '延迟 2 秒': { en: 'After 2s', ja: '2秒後' },
  '延迟 5 秒': { en: 'After 5s', ja: '5秒後' },
  '仅手动': { en: 'Manual only', ja: '手動のみ' },
  '按日期分组': { en: 'Group by Date', ja: '日付でグループ化' },
  '按主题折叠会话': { en: 'Fold by Subject', ja: '件名でスレッド化' },
  '显示发件人头像': { en: 'Show Sender Avatars', ja: '送信者アバターを表示' },
  '列表行内显示胶囊': { en: 'Show Smart Pills in List', ja: 'リストにスマート抽出を表示' },
  '显示极简账号来源': { en: 'Show Account Tags', ja: 'アカウントタグを表示' },
  '未读': { en: 'Unread', ja: '未読' },
  '星标': { en: 'Starred', ja: 'スター' },
  '含附件': { en: 'Attachments', ja: '添付あり' },
  '当前按最早优先，点击切最新优先': { en: 'Oldest first — click for newest first', ja: '古い順 — クリックで新しい順へ' },
  '当前按最新优先，点击切最早优先': { en: 'Newest first — click for oldest first', ja: '新しい順 — クリックで古い順へ' },
  '批量已读': { en: 'Mark Read', ja: '一括既読' },
  '批量星标': { en: 'Star Selected', ja: '一括スター' },
  '批量归档': { en: 'Archive Selected', ja: '一括アーカイブ' },
  '批量删除': { en: 'Delete Selected', ja: '一括削除' },
  '当前视图暂无邮件': { en: 'No emails in this view', ja: 'このビューにメールはありません' },
  '未知发件人': { en: 'Unknown Sender', ja: '不明な差出人' },
  '标为未读': { en: 'Mark as Unread', ja: '未読にする' },
  '标为已读': { en: 'Mark as Read', ja: '既読にする' },
  '取消星标': { en: 'Unstar', ja: 'スターを外す' },
  '加星标': { en: 'Star', ja: 'スターを付ける' },
  '已复制': { en: 'Copied', ja: 'コピー済み' },
  '今天': { en: 'Today', ja: '今日' },
  '昨天': { en: 'Yesterday', ja: '昨日' },
  '近 7 天': { en: 'Last 7 Days', ja: '過去7日間' },
  '更早': { en: 'Earlier', ja: 'それ以前' },

  // MessageDetail
  '选择一封邮件开始阅读': { en: 'Select an email to read', ja: '読むメールを選択してください' },
  '双击邮件可在独立窗口对照阅读 · 按 Ctrl+K 呼出命令面板': {
    en: 'Double-click to pop out · Press Ctrl+K for Command Palette · ? for Shortcuts',
    ja: 'ダブルクリックで独立ウィンドウ表示 · Ctrl+K でコマンドパレット · ? でショートカット',
  },
  '回复': { en: 'Reply', ja: '返信' },
  '全部回复': { en: 'Reply All', ja: '全員に返信' },
  '转发': { en: 'Forward', ja: '転送' },
  '回复 (r / Ctrl+Shift+R)': { en: 'Reply (r / Ctrl+Shift+R)', ja: '返信 (r / Ctrl+Shift+R)' },
  '全部回复 (a)': { en: 'Reply All (a)', ja: '全員に返信 (a)' },
  '转发 (f / Ctrl+Shift+F)': { en: 'Forward (f / Ctrl+Shift+F)', ja: '転送 (f / Ctrl+Shift+F)' },
  '归档 (e / Ctrl+E)': { en: 'Archive (e / Ctrl+E)', ja: 'アーカイブ (e / Ctrl+E)' },
  '星标 (s)': { en: 'Toggle Star (s)', ja: 'スター切替 (s)' },
  '切换已读 / 未读 (u)': { en: 'Toggle Read / Unread (u)', ja: '既読/未読を切替 (u)' },
  '删除 (Del)': { en: 'Delete (Del)', ja: '削除 (Del)' },
  '标签 / 备注 / 提醒': { en: 'Label / Note / Reminder', ja: 'ラベル・メモ・リマインダー' },
  '正文查找 (Ctrl+Alt+F)': { en: 'Find in Email (Ctrl+Alt+F)', ja: '本文内を検索 (Ctrl+Alt+F)' },
  '在独立窗口打开 (Ctrl+Shift+O)': { en: 'Open in Standalone Window (Ctrl+Shift+O)', ja: '独立ウィンドウで開く (Ctrl+Shift+O)' },
  '专注阅读': { en: 'Focus Reader', ja: '集中リーダーモード' },
  '在当前邮件正文中高亮查找...': { en: 'Highlight text in this email…', ja: 'メール本文内をハイライト検索…' },
  '标签（如 今日必看）': { en: 'Label (e.g. Urgent)', ja: 'ラベル（例：要確認）' },
  '私人备注...': { en: 'Private note…', ja: 'プライベートメモ…' },
  '邮箱账号': { en: 'Mail Account', ja: 'メールアカウント' },
  '我': { en: 'Me', ja: '自分' },
  '邮件正文': { en: 'Email Body', ja: 'メール本文' },
  '暂无更多往来邮件': { en: 'No related correspondence yet', ja: '関連するやり取りはまだありません' },
  '展开到完整写信窗口': { en: 'Expand to full composer', ja: 'フル作成ウィンドウに展開' },
  '发送中': { en: 'Sending', ja: '送信中' },
  '发送': { en: 'Send', ja: '送信' },
  '默认账号': { en: 'Default Account', ja: 'デフォルトアカウント' },
  'Ctrl+Enter 发送 · e 归档 · 双击独立窗口': {
    en: 'Ctrl+Enter Send · e Archive · Double-click Pop Out',
    ja: 'Ctrl+Enter 送信 · e アーカイブ · ダブルクリックで別窓',
  },

  // ComposeModal
  '撰写新邮件': { en: 'New Message', ja: '新規メール' },
  '回复邮件': { en: 'Reply', ja: '返信' },
  '转发邮件': { en: 'Forward', ja: '転送' },
  '存草稿': { en: 'Save Draft', ja: '下書き保存' },
  '发送中…': { en: 'Sending…', ja: '送信中…' },
  '发送 (Ctrl+Enter)': { en: 'Send (Ctrl+Enter)', ja: '送信 (Ctrl+Enter)' },
  '收件人': { en: 'To', ja: '宛先' },
  '抄送': { en: 'Cc', ja: 'Cc' },
  '密送': { en: 'Bcc', ja: 'Bcc' },
  '抄送 / 密送': { en: 'Cc / Bcc', ja: 'Cc / Bcc' },
  '输入邮箱地址后按回车或逗号确认': { en: 'Enter email and press Enter or comma', ja: 'メールアドレスを入力し Enter またはカンマで確定' },
  '抄送邮箱...': { en: 'Cc addresses…', ja: 'Cc アドレス…' },
  '密送邮箱...': { en: 'Bcc addresses…', ja: 'Bcc アドレス…' },
  '输入邮件主题...': { en: 'Subject…', ja: '件名を入力…' },
  '加粗提示': { en: 'Bold snippet', ja: '太字スニペット' },
  '斜体提示': { en: 'Italic snippet', ja: '斜体スニペット' },
  '列表项': { en: 'Bullet item', ja: '箇条書き' },
  '添加附件': { en: 'Attach File', ja: 'ファイルを添付' },
  '套用模板': { en: 'Templates', ja: 'テンプレート' },
  '选择发信模板': { en: 'Choose a Template', ja: 'テンプレートを選択' },
  '在此输入正文内容...': { en: 'Write your message here…', ja: '本文を入力してください…' },
  '原始 HTML 引用实时预览（发送时将 100% 保留表格、样式与内嵌图片）': {
    en: 'Original HTML Quote Preview (tables, styling & inline images preserved 100%)',
    ja: '元の HTML 引用プレビュー（表・スタイル・埋め込み画像を100%保持）',
  },
  '引用预览': { en: 'Quote Preview', ja: '引用プレビュー' },
  '(无主题草稿)': { en: '(No Subject Draft)', ja: '（件名なし下書き）' },
  '(无主题)': { en: '(No Subject)', ja: '（件名なし）' },
  '已保存到草稿箱': { en: 'Saved to Drafts', ja: '下書きに保存しました' },
  '请至少填写一位有效收件人': { en: 'Please enter at least one valid recipient', ja: '有効な宛先を1件以上入力してください' },
  '收件人中包含格式不正确的邮箱地址': { en: 'One or more recipient addresses are invalid', ja: '形式が正しくないメールアドレスが含まれています' },
  '邮件已发送': { en: 'Email sent', ja: 'メールを送信しました' },

  // AddAccountModal
  '选择邮箱服务商（或直接输入邮箱自动识别）': {
    en: 'Choose provider (or enter your email to auto-detect)',
    ja: 'プロバイダーを選択（またはメールアドレス入力で自動判別）',
  },
  'OAuth 2.0 浏览器授权（推荐）': { en: 'Browser OAuth 2.0 (Recommended)', ja: 'ブラウザ OAuth 2.0 認証（推奨）' },
  '应用专用密码 / IMAP': { en: 'App Password / IMAP', ja: 'アプリパスワード / IMAP' },
  '邮箱地址': { en: 'Email Address', ja: 'メールアドレス' },
  '已完成 OAuth 2.0 安全授权': { en: 'OAuth 2.0 Authorized', ja: 'OAuth 2.0 認証が完了しました' },
  '采用 RFC 7636 PKCE 协议，令牌使用本机 AES-256-GCM 加密存储并自动刷新。': {
    en: 'Uses RFC 7636 PKCE. Tokens are encrypted locally with AES-256-GCM and auto-refreshed.',
    ja: 'RFC 7636 PKCE を採用。トークンはローカルで AES-256-GCM 暗号化保存され自動更新されます。',
  },
  '重新授权': { en: 'Re-authorize', ja: '再認証' },
  '打开浏览器授权': { en: 'Sign in with Browser', ja: 'ブラウザで認証' },
  '客户端授权码 / 应用专用密码': { en: 'App-Specific Password / Auth Code', ja: 'アプリ専用パスワード / 認証コード' },
  '邮箱密码': { en: 'Password', ja: 'パスワード' },
  '粘贴 16 位授权码或客户端专用密码': { en: 'Paste your 16-character app password or auth code', ja: 'アプリ専用パスワードまたは認証コードを貼り付け' },
  '收起服务器配置': { en: 'Hide IMAP / SMTP Settings', ja: 'IMAP / SMTP 設定を閉じる' },
  '展开 IMAP / SMTP 服务器配置': { en: 'Show IMAP / SMTP Settings', ja: 'IMAP / SMTP サーバー設定を表示' },
  'IMAP 服务器': { en: 'IMAP Server', ja: 'IMAP サーバー' },
  'SMTP 服务器': { en: 'SMTP Server', ja: 'SMTP サーバー' },
  '端口': { en: 'Port', ja: 'ポート' },
  '发送 RFC 2971 IMAP ID 客户端声明（网易 163/126 必备）': {
    en: 'Send RFC 2971 IMAP ID handshake (required for NetEase 163/126)',
    ja: 'RFC 2971 IMAP ID ハンドシェイクを送信（NetEase 163/126 で必須）',
  },
  '测试连接': { en: 'Test Connection', ja: '接続テスト' },
  '保存并开始同步': { en: 'Save & Start Sync', ja: '保存して同期を開始' },
  '正在打开浏览器进行 OAuth 2.0 安全授权…': { en: 'Opening browser for OAuth 2.0 sign-in…', ja: 'OAuth 2.0 認証のためブラウザを開いています…' },
  '正在测试 IMAP 加密连接…': { en: 'Testing encrypted IMAP connection…', ja: '暗号化 IMAP 接続をテスト中…' },
  '连接测试通过 ✓': { en: 'Connection verified ✓', ja: '接続テスト成功 ✓' },
  '请输入有效的邮箱地址': { en: 'Please enter a valid email address', ja: '有効なメールアドレスを入力してください' },
  '请输入客户端授权码或密码': { en: 'Please enter your app password or password', ja: 'パスワードまたは認証コードを入力してください' },
  '请先点击按钮完成浏览器 OAuth 2.0 授权': { en: 'Please complete browser OAuth 2.0 sign-in first', ja: '先にブラウザで OAuth 2.0 認証を完了してください' },

  // CommandPalette
  '输入命令、主题名、文件夹或搜索邮件… (Esc 关闭)': {
    en: 'Type a command, theme, language, or search emails… (Esc to close)',
    ja: 'コマンド・テーマ・言語・メールを検索… (Esc で閉じる)',
  },
  '快捷操作': { en: 'Actions', ja: 'アクション' },
  '视图跳转': { en: 'Navigation', ja: '移動' },
  '匹配邮件': { en: 'Emails', ja: 'メール' },
  '前往：统一收件箱': { en: 'Go to: Unified Inbox', ja: '移動：統合受信トレイ' },
  '前往：星标邮件': { en: 'Go to: Starred', ja: '移動：スター付き' },
  '打开：附件中心': { en: 'Open: Attachments', ja: '開く：添付ファイル' },
  '打开：MCP · AI Agent 配置': { en: 'Open: MCP · AI Agent Setup', ja: '開く：MCP · AI Agent 設定' },

  // StandaloneReaderModal
  '上一封 (Ctrl+↑)': { en: 'Previous (Ctrl+↑)', ja: '前のメール (Ctrl+↑)' },
  '下一封 (Ctrl+↓)': { en: 'Next (Ctrl+↓)', ja: '次のメール (Ctrl+↓)' },
  '独立阅读窗口': { en: 'Standalone Reader', ja: '独立リーダーウィンドウ' },
  '关闭 (Esc)': { en: 'Close (Esc)', ja: '閉じる (Esc)' },
  '正在加载邮件内容…': { en: 'Loading message…', ja: 'メールを読み込み中…' },
  '独立窗口正文': { en: 'Standalone Email Body', ja: '独立ウィンドウ本文' },

  // WorkspaceTools — Attachments
  '跨账号统一检索全部历史文档、图片与压缩包，一键保存到本机。': {
    en: 'Search documents, images & archives across all accounts and save locally in one click.',
    ja: '全アカウントの文書・画像・圧縮ファイルを横断検索し、ワンクリックで保存できます。',
  },
  '搜索文件名或发件人...': { en: 'Search filename or sender…', ja: 'ファイル名または差出人で検索…' },
  '文档': { en: 'Documents', ja: '文書' },
  '图片': { en: 'Images', ja: '画像' },
  '压缩包': { en: 'Archives', ja: '圧縮ファイル' },
  '其他': { en: 'Other', ja: 'その他' },
  '暂无匹配的邮件附件': { en: 'No matching attachments found', ja: '一致する添付ファイルがありません' },

  // WorkspaceTools — Rules
  '收信时自动匹配关键词（逗号分隔多个条件），执行标已读、加星标、归档或删除。': {
    en: 'Match comma-separated keywords automatically on sync to mark read, star, archive, or delete.',
    ja: '受信時にキーワード（カンマ区切り）を自動判定し、既読・スター・アーカイブ・削除を実行します。',
  },
  '立即执行全部规则': { en: 'Run All Rules Now', ja: 'すべてのルールを今すぐ実行' },
  '规则名称': { en: 'Rule Name', ja: 'ルール名' },
  '例如：发票自动标星': { en: 'e.g. Auto-star Invoices', ja: '例：請求書に自動スター' },
  '关键词（逗号分隔）': { en: 'Keywords (comma-separated)', ja: 'キーワード（カンマ区切り）' },
  '发票, 报销, invoice': { en: 'invoice, receipt, billing', ja: '請求書, 領収書, invoice' },
  '匹配范围': { en: 'Match Field', ja: '一致対象' },
  '任意字段': { en: 'Any Field', ja: 'すべての項目' },
  '正文/摘要': { en: 'Body / Snippet', ja: '本文 / 要約' },
  '执行动作': { en: 'Action', ja: 'アクション' },
  '添加星标': { en: 'Star', ja: 'スターを付ける' },
  '自动归档': { en: 'Archive', ja: 'アーカイブ' },
  '移入废纸篓': { en: 'Move to Trash', ja: 'ゴミ箱へ移動' },
  '已新增自动规则': { en: 'Auto rule added', ja: '自動ルールを追加しました' },

  // WorkspaceTools — Contacts
  '智能通讯录': { en: 'Smart Contacts', ja: 'スマート連絡先' },
  '自动汇总历史往来联系人，支持标记 VIP 与一键写信。': {
    en: 'Automatically aggregates correspondents with VIP pinning and one-click compose.',
    ja: 'やり取り履歴から連絡先を自動集計。VIP 設定やワンクリック作成に対応します。',
  },
  '搜索联系人姓名或邮箱...': { en: 'Search contact name or email…', ja: '名前またはメールアドレスを検索…' },
  '切换 VIP': { en: 'Toggle VIP', ja: 'VIP を切替' },
  '已标记为 VIP 联系人': { en: 'Marked as VIP contact', ja: 'VIP 連絡先に登録しました' },
  '已取消 VIP': { en: 'Removed from VIP', ja: 'VIP を解除しました' },
  '写信': { en: 'Compose', ja: '作成' },

  // WorkspaceTools — Templates
  '新建自定义模板': { en: 'Create Custom Template', ja: 'カスタムテンプレートを作成' },
  '模板名称（如 客户报价单）': { en: 'Template name (e.g. Client Quote)', ja: 'テンプレート名（例：お見積り送付）' },
  '主题模板（支持 {{日期}} / {{发件人}}）': { en: 'Subject (supports {{date}} / {{sender}})', ja: '件名（{{date}} / {{sender}} 対応）' },
  '正文模板内容...': { en: 'Template body…', ja: '本文テンプレート…' },
  '保存模板': { en: 'Save Template', ja: 'テンプレートを保存' },
  '使用此模板写信': { en: 'Use Template', ja: 'このテンプレートで作成' },
  '已保存新模板': { en: 'Template saved', ja: 'テンプレートを保存しました' },
  '自定义': { en: 'Custom', ja: 'カスタム' },

  // WorkspaceTools — Themes & Preferences
  '主题外观与隐私偏好': { en: 'Themes, Language & Privacy', ja: 'テーマ・言語・プライバシー設定' },
  '8 套全界面氛围主题 × 浅色 / 深色 / 跟随系统实时切换。': {
    en: '8 curated workspace vibes × Light / Dark / System appearance, applied instantaneously.',
    ja: '8種類の厳選テーマ × ライト / ダーク / システム連動をリアルタイムで切り替え。',
  },
  '语言与地区': { en: 'Language & Region', ja: '言語と地域' },
  '默认自动跟随系统语言，支持简体中文、English、日本語即时无缝切换（同步更新托盘菜单）。': {
    en: 'Follows your OS language by default. Switch instantly between 简体中文, English, and 日本語 (syncs with system tray).',
    ja: '既定でシステム言語に連動します。简体中文・English・日本語を即時切り替え可能（システムトレイ連動）。',
  },
  '后台运行、同步与隐私保护': { en: 'Background, Sync & Privacy', ja: 'バックグラウンド・同期・プライバシー' },
  '关闭窗口时最小化到 Windows 系统托盘继续后台收信（推荐开启）': {
    en: 'Minimize to Windows System Tray on close for background sync (Recommended)',
    ja: 'ウィンドウを閉じた時に Windows システムトレイへ最小化して受信を継続（推奨）',
  },
  '自动轮询收信间隔（除实时 IMAP IDLE 外）': {
    en: 'Periodic background sync interval (in addition to real-time IMAP IDLE)',
    ja: '定期バックグラウンド同期間隔（リアルタイム IMAP IDLE に加えて）',
  },
  '仅手动同步': { en: 'Manual only', ja: '手動のみ' },
  '每 1 分钟': { en: 'Every 1 min', ja: '1分ごと' },
  '每 3 分钟（推荐）': { en: 'Every 3 min (Recommended)', ja: '3分ごと（推奨）' },
  '每 5 分钟': { en: 'Every 5 min', ja: '5分ごと' },
  '每 15 分钟': { en: 'Every 15 min', ja: '15分ごと' },
  '拦截营销邮件隐藏追踪像素（推荐开启）': {
    en: 'Block hidden marketing tracker pixels (Recommended)',
    ja: 'マーケティングメールの追跡ピクセルをブロック（推奨）',
  },
  '默认屏蔽所有外部远程图片': {
    en: 'Block all remote images by default',
    ja: '外部リモート画像を既定でブロック',
  },
  '启动 UniMail 时需要输入隐私密码解锁（默认关闭）': {
    en: 'Require privacy PIN on launch (Off by default)',
    ja: '起動時にプライバシー PIN ロックを要求（既定はオフ）',
  },
  '设置或清除隐私解锁 PIN（留空清除）': {
    en: 'Set or clear privacy PIN (leave empty to clear)',
    ja: 'プライバシー PIN を設定または解除（空欄で解除）',
  },
  '更新 PIN': { en: 'Update PIN', ja: 'PIN を更新' },
  '已保存本地隐私密码': { en: 'Local privacy PIN saved', ja: 'ローカルプライバシー PIN を保存しました' },
  '已清除隐私密码': { en: 'Privacy PIN cleared', ja: 'プライバシー PIN を解除しました' },

  // WorkspaceTools — Storage & Backup
  '邮件存储路径与本地备份': { en: 'Storage Location & Local Backups', ja: 'ストレージとローカルバックアップ' },
  '自由指定邮件数据库与加密凭据存放路径（支持 D 盘、移动硬盘或 OneDrive），切换立即生效。': {
    en: 'Store your database and encrypted vault anywhere (D: drive, external disk, or OneDrive) with instant hot-swap.',
    ja: 'データベースと暗号化資格情報の保存先（Dドライブ、外付けドライブ、OneDrive等）を即時切り替えできます。',
  },
  '在资源管理器打开': { en: 'Open in Explorer', ja: 'エクスプローラーで開く' },
  '当前活跃存储目录': { en: 'Active Storage Directory', ja: '現在のストレージフォルダ' },
  '浏览选择新目录并迁移': { en: 'Choose Folder & Migrate', ja: 'フォルダを選択して移行' },
  '迁移至 OneDrive': { en: 'Migrate to OneDrive', ja: 'OneDrive へ移行' },
  '恢复默认目录': { en: 'Reset to Default', ja: 'デフォルトに戻す' },
  '也可以直接输入目标目录路径，例如 D:\\UniMailData': {
    en: 'Or enter a target path directly, e.g. D:\\UniMailData',
    ja: '移行先パスを直接入力することもできます（例：D:\\UniMailData）',
  },
  '指定路径迁移': { en: 'Migrate to Path', ja: '指定パスへ移行' },
  '立即创建备份快照': { en: 'Create Backup Snapshot', ja: 'バックアップを作成' },
  '暂未创建本地快照备份': { en: 'No local backup snapshots yet', ja: 'ローカルバックアップはまだありません' },
  '恢复此备份': { en: 'Restore Snapshot', ja: 'このバックアップを復元' },
  '已从备份快照恢复全部邮件与账号数据': {
    en: 'Restored all emails and accounts from backup snapshot',
    ja: 'バックアップからすべてのメールとアカウントを復元しました',
  },

  // WorkspaceTools — MCP
  '原生 MCP · AI Agent 接入': { en: 'Native MCP · AI Agent Integration', ja: 'ネイティブ MCP · AI Agent 連携' },
  '安装包原生内置零依赖 unimail-mcp.exe，在本地通过标准 stdio 协议向 AI 客户端安全开放 14 个邮件工具。': {
    en: 'Bundles zero-dependency unimail-mcp.exe to expose 14 local mail tools over standard stdio MCP.',
    ja: '依存関係ゼロの unimail-mcp.exe を同梱し、標準 stdio プロトコルで14個のメールツールを安全に公開します。',
  },
  '已复制 JSON': { en: 'JSON Copied', ja: 'JSON をコピーしました' },
  '一键复制配置': { en: 'Copy Config', ja: '設定をコピー' },
  '已复制 MCP JSON 配置': { en: 'Copied MCP JSON config', ja: 'MCP JSON 設定をコピーしました' },
  'Claude Desktop / Cursor / Antigravity / Codex 配置': {
    en: 'Claude Desktop / Cursor / Antigravity / Codex Config',
    ja: 'Claude Desktop / Cursor / Antigravity / Codex 設定',
  },

  // WorkspaceTools — Help & Shortcuts
  '帮助中心、快捷键与软件更新': { en: 'Help, Keyboard Shortcuts & Updates', ja: 'ヘルプ・ショートカット・アップデート' },
  '立即检查更新': { en: 'Check for Updates', ja: 'アップデートを確認' },
  '检查中…': { en: 'Checking…', ja: '確認中…' },
  '自动更新状态': { en: 'Auto-Update Status', ja: '自動アップデート状態' },
  '已启用自动检测更新（启动时及每 6 小时自动检查官网最新版本）': {
    en: 'Auto-update enabled (checks on startup and every 6 hours)',
    ja: '自動アップデート確認が有効です（起動時および6時間ごとに確認）',
  },
  '更新包下载并校验完成，正在启动安装向导…': {
    en: 'Update verified. Launching installer…',
    ja: 'アップデートを検証しました。インストーラーを起動中…',
  },
  '正在下载…': { en: 'Downloading…', ja: 'ダウンロード中…' },
  '全局快捷键': { en: 'Keyboard Shortcuts', ja: 'キーボードショートカット' },
  '隐私、后台与架构说明': { en: 'Privacy, Background & Architecture', ja: 'プライバシー・バックグラウンド・設計' },
  '关闭窗口默认最小化到 Windows 系统托盘，保持 IMAP IDLE 实时收信；右键托盘图标可彻底退出。': {
    en: 'Closing the window minimizes to the Windows System Tray for real-time IMAP IDLE push; right-click the tray icon to quit.',
    ja: 'ウィンドウを閉じると Windows システムトレイに常駐し IMAP IDLE 受信を維持します。トレイアイコン右クリックで完全終了できます。',
  },
  '零云端中转服务器：直连官方 IMAP / SMTP 与 OAuth 2.0，凭据本机 AES-256-GCM 加密。': {
    en: 'Zero cloud relay servers: direct IMAP / SMTP & OAuth 2.0 connections with local AES-256-GCM encrypted credentials.',
    ja: 'クラウド中継サーバー不使用：IMAP / SMTP および OAuth 2.0 へ直接接続し、資格情報はローカルで AES-256-GCM 暗号化します。',
  },
  '深度兼容网易 163/126 RFC 2971 IMAP ID 握手与中文 GB18030 / GBK 解码。': {
    en: 'Full RFC 2971 IMAP ID support for NetEase 163/126 and native GB18030 / GBK / Shift-JIS decoding.',
    ja: 'NetEase 163/126 向け RFC 2971 IMAP ID ハンドシェイクおよび多言語エンコーディングに対応。',
  },
  '键盘快捷键速查': { en: 'Keyboard Shortcuts', ja: 'キーボードショートカット一覧' },
  '单键高效操作': { en: 'Single-Key Triage', ja: 'シングルキー操作' },
  '组合快捷键': { en: 'Global Combos', ja: 'グローバルショートカット' },
  '下一封 / 上一封邮件': { en: 'Next / previous email', ja: '次 / 前のメール' },
  '撰写新邮件 (单键)': { en: 'Compose new email', ja: '新規メール作成' },
  '回复 / 全部回复 / 转发': { en: 'Reply / Reply all / Forward', ja: '返信 / 全員に返信 / 転送' },
  '归档当前邮件': { en: 'Archive selected email', ja: '選択中のメールをアーカイブ' },
  '切换星标': { en: 'Toggle star', ja: 'スターを切り替え' },
  '切换已读 / 未读': { en: 'Toggle read / unread', ja: '既読 / 未読を切り替え' },
  '聚焦搜索框': { en: 'Focus search box', ja: '検索ボックスにフォーカス' },
  '显示或关闭此快捷键指南': { en: 'Toggle this shortcut guide', ja: 'このショートカットガイドを表示/非表示' },
  '关闭弹窗或清除搜索': { en: 'Close modal or clear search', ja: 'モーダルを閉じる / 検索をクリア' },
  '呼出全局命令面板': { en: 'Open Command Palette', ja: 'コマンドパレットを開く' },
  '当前邮件正文内查找': { en: 'Find inside current email', ja: '現在のメール本文を検索' },
  '立即同步全部邮箱': { en: 'Sync all accounts now', ja: 'すべてのアカウントを同期' },
  '撤销删除 / 归档': { en: 'Undo delete / archive', ja: '削除 / アーカイブを元に戻す' },
  '回复当前邮件': { en: 'Reply to current email', ja: '現在のメールに返信' },
  '转发当前邮件': { en: 'Forward current email', ja: '現在のメールを転送' },
  '在独立窗口打开邮件': { en: 'Open email in standalone window', ja: '独立ウィンドウで開く' },
  '删除当前邮件': { en: 'Delete selected email', ja: '選択中のメールを削除' },
};

interface I18nContextValue {
  pref: AppLanguagePref;
  lang: ResolvedLang;
  locale: string;
  setPref: (next: AppLanguagePref) => void;
  t: (zhKey: string) => string;
  tr: (zh: string, en: string, ja: string) => string;
}

const I18nContext = createContext<I18nContextValue | null>(null);

export const I18nProvider: React.FC<{ children: React.ReactNode }> = ({ children }) => {
  const [pref, setPrefState] = useState<AppLanguagePref>(() => {
    try {
      return normalizeLangPref(localStorage.getItem(STORAGE_KEY));
    } catch {
      return 'system';
    }
  });
  const [sysLang, setSysLang] = useState<ResolvedLang>(() => resolveSystemLang());

  useEffect(() => {
    const onLangChange = () => setSysLang(resolveSystemLang());
    window.addEventListener('languagechange', onLangChange);
    return () => window.removeEventListener('languagechange', onLangChange);
  }, []);

  const lang: ResolvedLang = pref === 'system' ? sysLang : pref;
  const locale = localeForLang(lang);

  useEffect(() => {
    document.documentElement.lang = htmlLangForLang(lang);
    try {
      localStorage.setItem(STORAGE_KEY, pref);
    } catch {
      // ignore storage quota
    }
  }, [pref, lang]);

  const setPref = useCallback((next: AppLanguagePref) => {
    setPrefState(normalizeLangPref(next));
  }, []);

  const t = useCallback(
    (zhKey: string): string => {
      if (lang === 'zh-Hans') return zhKey;
      const entry = DICT[zhKey];
      if (!entry) return zhKey;
      return entry[lang] || zhKey;
    },
    [lang],
  );

  const tr = useCallback(
    (zh: string, en: string, ja: string): string => {
      if (lang === 'zh-Hans') return zh;
      if (lang === 'ja') return ja;
      return en;
    },
    [lang],
  );

  const value = useMemo<I18nContextValue>(
    () => ({ pref, lang, locale, setPref, t, tr }),
    [pref, lang, locale, setPref, t, tr],
  );

  return <I18nContext.Provider value={value}>{children}</I18nContext.Provider>;
};

export function useI18n(): I18nContextValue {
  const ctx = useContext(I18nContext);
  if (!ctx) {
    throw new Error('useI18n must be used within I18nProvider');
  }
  return ctx;
}
