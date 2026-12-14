<div align="center">

<img src="windows/build/appicon.png" alt="UniMail Logo" width="88" height="88" />

# UniMail

**macOS・Windows・Android 対応の超軽量ネイティブメールクライアント · クラウド中継ゼロ · デスクトップ版は 14 個のローカル AI MCP ツールを標準内蔵**

[English](README.md) | [简体中文](README.zh-CN.md) | **日本語**

[![GitHub Stars](https://img.shields.io/github/stars/eiaha/UniMail?style=flat&logo=github&color=0071e3)](https://github.com/eiaha/UniMail/stargazers)
[![GitHub Release](https://img.shields.io/github/v/release/eiaha/UniMail?logo=github&color=10b981)](https://github.com/eiaha/UniMail/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/eiaha/UniMail/total?color=6366f1)](https://github.com/eiaha/UniMail/releases)
[![CI](https://github.com/eiaha/UniMail/actions/workflows/ci.yml/badge.svg)](https://github.com/eiaha/UniMail/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![macOS](https://img.shields.io/badge/macOS-14.0%2B%20SwiftUI-000000?logo=apple)](macos/)
[![Windows](https://img.shields.io/badge/Windows-10%2F11%20Go%20%2B%20Wails-0078D6?logo=windows)](windows/)
[![Android](https://img.shields.io/badge/Android-8.0%2B%20Kotlin%20Compose%20%2B%20Go-3DDC84?logo=android)](android/)
[![MCP](https://img.shields.io/badge/MCP-14%20Native%20Tools-7C3AED)](#ネイティブ-mcp--ai-エージェント連携)

[公式サイト](https://unimail.51clb.com/?lang=ja) · [GitHub Releases](https://github.com/eiaha/UniMail/releases) · [選ばれる理由](#なぜ-unimail-なのか) · [MCP 設定](#ネイティブ-mcp--ai-エージェント連携) · [ソースからビルド](#ソースからビルド)

</div>

---

<p align="center">
  <img src="docs/screenshots/inbox-light.webp" alt="UniMail ライトモード" width="49%" />
  <img src="docs/screenshots/inbox-dark.webp" alt="UniMail ダークモード" width="49%" />
</p>

## なぜ UniMail なのか？

- **数 MB の超軽量ネイティブ実装**：macOS 版は純 Swift 6.0 / SwiftUI（約 6.1 MB・外部 SwiftPM 依存ゼロ）、Windows 版は Go + フレームレス Win11 ネイティブ UI + Edge WebView2（インストーラー約 9.0 MB）。肥大化した 150 MB 級の Electron ランタイムとは無縁です。
- **100% ローカルファースト、クラウド中継ゼロ**：開発者側の中継サーバーもユーザー登録もテレメトリも一切なし。端末から公式 IMAP / SMTP / OAuth 2.0 サーバーへ直接接続し、認証情報はローカルで AES-256-GCM 暗号化。トラッキングピクセル遮断やプライバシーロックも標準搭載。
- **日本語・英語・中国語の 3 言語対応（OS 言語に自動追従）**：デフォルトでシステム言語を自動検出し、設定メニューからアプリ再起動なしで即時に言語切替が可能。
- **世界中の主要メールサービスに高互換**：Gmail（OAuth 2.0）、Outlook / Microsoft 365、iCloud、QQ、NetEase 163/126（RFC 2971 IMAP `ID` 自動ハンドシェイク）、Tencent Exmail、Alibaba Mail、Lark、Fastmail、Zoho およびカスタム IMAP/SMTP に対応。UTF-8 / GB18030 デコード、IMAP `IDLE` リアルタイムプッシュ、双方向フラグ・削除同期をネイティブ実装。
- **毎日のメール処理を高速化する細部の作り込み**：ワンクリック認証コード・追跡番号抽出、`Shift+クリック` / `⌘・Ctrl+クリック` / `Shift+↑↓` / `⌘・Ctrl+A` による複数選択＆ `Delete` 一括削除（5 秒取り消し対応）、リッチテキスト WYSIWYG 作成（自動下書き・送信取り消し・添付忘れ防止）、高度な検索演算子（`from:` / `subject:` / `is:unread` / `has:attachment`）、単キーショートカット、ダブルクリック独立ウィンドウ閲覧、HTML 完全保持返信・転送。
- **ログイン時自動起動・バックグラウンド常駐＆自動アップデート**：macOS メニューバー / Windows システムトレイへの静かなログイン時自動起動、多重起動防止、SHA-256 検証付き自動アップデート機能を標準搭載。
- **8 種類の厳選テーマ**：スイスミニマル、オーロラナイト、ウォームペーパー、ターミナルギーク、インクバンブー、サクラクリーム、アンバーサンセット、ディープミッドナイト（ライト / ダーク対応）。

<p align="center">
  <img src="docs/screenshots/theme-warmpaper.webp" alt="ウォームペーパーテーマ" width="49%" />
  <img src="docs/screenshots/theme-inkbamboo.webp" alt="インクバンブーテーマ" width="49%" />
</p>

---

## ネイティブ MCP · AI エージェント連携

<p align="center">
  <img src="docs/screenshots/mcp.webp" alt="UniMail ネイティブ MCP Server" width="88%" />
</p>

macOS・Windows 版ともに依存ゼロのローカル stdio MCP Server（`unimail-mcp` / `unimail-mcp.exe`）を標準同梱。Python や Node.js 環境を用意することなく、**Antigravity、Claude Desktop、Cursor、Codex CLI** など任意の MCP クライアントへ **14 個のメールツール** を安全に提供できます。

| カテゴリ | 内蔵 MCP ツール |
| :--- | :--- |
| **検索・閲覧** | `list_accounts`, `list_messages`, `search_messages`, `read_message`, `sync_accounts` |
| **整理・ToDo** | `mark_messages`, `set_email_label`, `set_email_snooze`, `set_email_note`, `list_todo_emails` |
| **送信・テンプレート** | `send_email`, `list_templates`, `save_template`, `delete_template` |

### MCP 設定例（`mcp_config.json`）

**macOS:**
```json
{
  "mcpServers": {
    "unimail": {
      "command": "/Applications/UniMail.app/Contents/MacOS/unimail-mcp"
    }
  }
}
```

**Windows:**
```json
{
  "mcpServers": {
    "unimail": {
      "command": "%LOCALAPPDATA%\\Programs\\UniMail\\unimail-mcp.exe"
    }
  }
}
```

---

## リポジトリ構成

```text
UniMail/
├── macos/                  # macOS ネイティブ版（Swift 6.0 / SwiftUI / 外部 SwiftPM 依存ゼロ）
│   ├── Package.swift
│   ├── Sources/
│   │   ├── UniMailCore/    # IMAP/SMTP/OAuth/MIME/GB18030/SQLite/AES-256-GCM/MCP コア
│   │   ├── UniMailApp/     # SwiftUI 画面、8 テーマ、日英中 i18n、メニューバー常駐・自動更新
│   │   └── UniMailMCP/     # 独立 stdio MCP サーバー実行ファイル
│   ├── Tests/              # 40 件のコア単体テスト
│   └── scripts/            # build-app.sh / release-dmg.sh
├── windows/                # Windows ネイティブ版（Go + Wails v2 + React/TS + Edge WebView2）
│   ├── cmd/unimail-mcp/    # 依存ゼロ Windows 版 unimail-mcp.exe
│   ├── internal/           # 純 Go プロトコル群、純 Go SQLite、AES 暗号庫、MCP 14 ツール・自動更新
│   ├── frontend/           # React 19 + TypeScript + Vite UI（日英中 i18n・8 テーマ完全一致）
│   ├── tray_windows.go     # 純 Go Win32 ネイティブシステムトレイ常駐
│   └── scripts/            # build-windows.sh（macOS からのクロスコンパイル・NSIS 生成対応）
├── android/                # Android ネイティブ版（Kotlin Jetpack Compose + gomobile Go MobileCore）
│   ├── mobilecore/         # 純 Go プロトコル・SQLite・暗号庫・ルール・添付エンジン（gomobile bind 対応）
│   ├── app/                # Material 3 Compose UI、8 テーマ、ToDo 完了管理・生体認証ロック
│   └── scripts/            # build-mobilecore.sh（arm64/arm AAR ビルドスクリプト）
├── docs/screenshots/       # 製品スクリーンショット（WebP）
└── .env.example            # 独自 OAuth 2.0 環境変数サンプル
```

---

## ソースからビルド

### macOS (macOS 14.0+, Xcode / Swift 6.0+)

```bash
cd macos

# 全 40 件の単体テストを実行
swift test

# Release アプリおよび DMG インストーラーをビルド
./scripts/release-dmg.sh
```

### Windows (Go 1.24+, Node 20+, pnpm, Wails v2)

```bash
cd windows

# Go コア単体テストを実行
go test -v ./internal/...

# フロントエンドをビルドし Windows バイナリを生成（Windows / macOS クロスビルド両対応）
cd frontend && pnpm install && pnpm run build && cd ..
./scripts/build-windows.sh
```

### Android (Android 8.0+, Go 1.24+, `gomobile`, JDK 21, Android SDK/NDK)

```bash
cd android

# 1. Go MobileCore テストを実行し unimailcore.aar を生成
./scripts/build-mobilecore.sh

# 2. Android 単体テストを実行し Release APK をビルド
./gradlew testDebugUnitTest assembleRelease
```

### 独自 Google / Microsoft OAuth 2.0 認証情報の設定（任意）

セキュリティ上、このオープンソースリポジトリには OAuth Client Secret を**含めていません**。以下のいずれかで利用できます：
1. アプリの「アカウント追加」画面で独自の Google / Microsoft OAuth Client ID を入力、または各サービスの IMAP アプリパスワードを使用；
2. [`.env.example`](.env.example) を参考に環境変数で指定：
   - `UNIMAIL_GOOGLE_CLIENT_ID`
   - `UNIMAIL_GOOGLE_CLIENT_SECRET`
   - `UNIMAIL_MICROSOFT_CLIENT_ID`

---

## セキュリティとプライバシー

詳細は [SECURITY.md](SECURITY.md) をご覧ください。脆弱性の報告は GitHub Security Advisories より非公開でご連絡ください。

## ライセンス

[MIT License](LICENSE) の下で公開されています。

---

## Star History

<a href="https://www.star-history.com/#eiaha/UniMail&Date">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/svg?repos=eiaha/unimail&type=Date&theme=dark" />
    <source media="(prefers-color-scheme: light)" srcset="https://api.star-history.com/svg?repos=eiaha/unimail&type=Date" />
    <img alt="Star History Chart" src="https://api.star-history.com/svg?repos=eiaha/unimail&type=Date" />
  </picture>
</a>
