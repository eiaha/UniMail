<div align="center">

<img src="windows/build/appicon.png" alt="UniMail Logo" width="88" height="88" />

# UniMail

**A fast, lightweight, local-first native email client for macOS, Windows & Android — zero cloud relay, 8 curated themes, and 14 built-in local MCP tools for AI Agents on desktop.**

**English** | [简体中文](README.zh-CN.md) | [日本語](README.ja.md)

[![GitHub Stars](https://img.shields.io/github/stars/eiaha/UniMail?style=flat&logo=github&color=0071e3)](https://github.com/eiaha/UniMail/stargazers)
[![GitHub Release](https://img.shields.io/github/v/release/eiaha/UniMail?logo=github&color=10b981)](https://github.com/eiaha/UniMail/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/eiaha/UniMail/total?color=6366f1)](https://github.com/eiaha/UniMail/releases)
[![CI](https://github.com/eiaha/UniMail/actions/workflows/ci.yml/badge.svg)](https://github.com/eiaha/UniMail/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![macOS](https://img.shields.io/badge/macOS-14.0%2B%20SwiftUI-000000?logo=apple)](macos/)
[![Windows](https://img.shields.io/badge/Windows-10%2F11%20Go%20%2B%20Wails-0078D6?logo=windows)](windows/)
[![Android](https://img.shields.io/badge/Android-8.0%2B%20Kotlin%20Compose%20%2B%20Go-3DDC84?logo=android)](android/)
[![MCP](https://img.shields.io/badge/MCP-14%20Native%20Tools-7C3AED)](#native-mcp--ai-agent-integration)

[Official Website](https://unimail.51clb.com/?lang=en) · [GitHub Releases](https://github.com/eiaha/UniMail/releases) · [Why UniMail](#why-unimail) · [MCP Setup](#native-mcp--ai-agent-integration) · [Build from Source](#building-from-source)

</div>

---

<p align="center">
  <img src="docs/screenshots/inbox-light.webp" alt="UniMail Light Mode" width="49%" />
  <img src="docs/screenshots/inbox-dark.webp" alt="UniMail Dark Mode" width="49%" />
</p>

## Why UniMail?

- **Ultra-lightweight native binaries**: Built with pure Swift 6.0 / SwiftUI on macOS (~6.1 MB DMG, zero third-party SwiftPM dependencies) and Go + Wails v2 + Edge WebView2 on Windows (~9.0 MB frameless Win11 installer) — no bloated 150 MB Electron runtime.
- **100% local-first privacy, zero cloud relay**: No developer backend, no account registration, and no telemetry. Connects directly to official IMAP / SMTP / OAuth 2.0 servers, encrypts credentials locally with AES-256-GCM, blocks tracking pixels, and includes a built-in privacy app lock.
- **First-class global & Asian email compatibility**: One-click presets for Gmail (OAuth 2.0), Outlook / Microsoft 365, iCloud, QQ Mail, NetEase 163/126 (with automatic RFC 2971 IMAP `ID` handshake), Tencent Exmail, Alibaba Mail, Lark Mail, Fastmail, Zoho, and custom IMAP/SMTP — with native GB18030/GBK decoding, real-time IMAP `IDLE` push, and bidirectional remote flag/delete reconciliation.
- **Trilingual UI (English, Japanese, Simplified Chinese — follows OS language)**: Automatically matches your macOS/Windows system language out of the box, with instant zero-restart switching in the top bar or settings.
- **Built for daily email workflows**: Instant smart extraction pills for OTP codes, tracking numbers, and amounts; native `Shift+Click` / `⌘/Ctrl+Click` / `Shift+↑↓` / `⌘/Ctrl+A` multi-select with `Delete` batch removal & 5s undoable IMAP sync; rich-text WYSIWYG composer with auto-drafts, `Ctrl+V` screenshots, missing-attachment guard & Undo-Send; smart search operators (`from:`, `subject:`, `is:unread`, `has:attachment`); single-key `J`/`K`/`E`/`S`/`U`/`R`/`C` shortcuts, drag-resizable 3-pane layout, double-click standalone windows, unified attachment center, automation rules, and 100% faithful HTML quoting.
- **Launch at Login, background sync & built-in auto-updates**: Native Launch at Login (`SMAppService` + `LaunchAgent` on macOS, `HKCU\Run` `--minimized` on Windows) with silent Menu Bar / System Tray startup, single-instance lock, and SHA-256 verified auto-updates.
- **8 curated themes**: Swiss Minimal, Aurora Night, Warm Paper, Terminal Geek, Ink Bamboo, Sakura Cream, Amber Sunset, and Deep Midnight — with real-time Light & Dark variants.

<p align="center">
  <img src="docs/screenshots/theme-warmpaper.webp" alt="Warm Paper Theme" width="49%" />
  <img src="docs/screenshots/theme-inkbamboo.webp" alt="Ink Bamboo Theme" width="49%" />
</p>

---

## Native MCP · AI Agent Integration

<p align="center">
  <img src="docs/screenshots/mcp.webp" alt="UniMail Native MCP Server" width="88%" />
</p>

Both macOS and Windows packages ship with a zero-dependency local stdio MCP Server (`unimail-mcp` / `unimail-mcp.exe`). With no Python or Node.js runtime required, you can safely expose **14 local email tools** to **Antigravity, Claude Desktop, Cursor, Codex CLI**, or any standard MCP client:

| Category | Built-in MCP Tools |
| :--- | :--- |
| **Search & Read** | `list_accounts`, `list_messages`, `search_messages`, `read_message`, `sync_accounts` |
| **Organize & Triage** | `mark_messages`, `set_email_label`, `set_email_snooze`, `set_email_note`, `list_todo_emails` |
| **Compose & Templates** | `send_email`, `list_templates`, `save_template`, `delete_template` |

### MCP Configuration (`mcp_config.json`)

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

## Repository Structure

```text
UniMail/
├── macos/                  # Native macOS client (Swift 6.0 / SwiftUI / zero external SwiftPM deps)
│   ├── Package.swift
│   ├── Sources/
│   │   ├── UniMailCore/    # IMAP/SMTP/OAuth/MIME/GB18030/SQLite/AES-256-GCM/MCP core engine
│   │   ├── UniMailApp/     # SwiftUI UI, 8 themes, Menu Bar background mode & auto-updater
│   │   └── UniMailMCP/     # Standalone stdio MCP server executable
│   ├── Tests/              # 40 core unit tests
│   └── scripts/            # build-app.sh / release-dmg.sh
├── windows/                # Native Windows client (Go + Wails v2 + React/TS + Edge WebView2)
│   ├── cmd/unimail-mcp/    # Zero-dependency Windows unimail-mcp.exe executable
│   ├── internal/           # Pure-Go protocol stack, pure-Go SQLite, AES vault, 14 MCP tools & updater
│   ├── frontend/           # React 19 + TypeScript + Vite UI (1:1 parity with macOS 8 themes)
│   ├── tray_windows.go     # Pure-Go Win32 native System Tray background runner
│   └── scripts/            # build-windows.sh (supports cross-compiling .exe & NSIS Setup.exe on macOS)
├── android/                # Native Android client (Kotlin Jetpack Compose + gomobile Go MobileCore)
│   ├── mobilecore/         # Pure-Go protocol/SQLite/vault/rule/attachment/template engine bound via gomobile
│   ├── app/                # Material 3 Compose UI, 8 themes, To-Do triage, Tools Hub & Biometric Lock
│   └── scripts/            # build-mobilecore.sh (builds arm64/arm AAR via gomobile bind)
├── docs/screenshots/       # Product UI screenshots (WebP)
└── .env.example            # Optional OAuth 2.0 environment variable template
```

---

## Building from Source

### macOS (macOS 14.0+, Xcode / Swift 6.0+)

```bash
cd macos

# Run all 40 unit tests
swift test

# Build Release app bundle and DMG installer
./scripts/release-dmg.sh
```

### Windows (Go 1.24+, Node 20+, pnpm, Wails v2)

```bash
cd windows

# Run Go core unit tests
go test -v ./internal/...

# Build frontend & package Windows binaries (works natively on Windows or cross-compiled on macOS)
cd frontend && pnpm install && pnpm run build && cd ..
./scripts/build-windows.sh
```

### Android (Android 8.0+, Go 1.24+, `gomobile`, JDK 21, Android SDK/NDK)

```bash
cd android

# 1. Run Go MobileCore tests & bind unimailcore.aar
./scripts/build-mobilecore.sh

# 2. Run Android Kotlin unit tests & build APK
./gradlew testDebugUnitTest assembleRelease
```

### Self-Hosted Google / Microsoft OAuth 2.0 Credentials (Optional)

For security, this open-source repository contains **no** hardcoded OAuth Client Secrets. You can:
1. Paste your own Google / Microsoft OAuth Client ID directly in the app's **Add Account** dialog, or sign in with standard IMAP App Passwords / authorization codes;
2. Or provide environment variables using [`.env.example`](.env.example):
   - `UNIMAIL_GOOGLE_CLIENT_ID`
   - `UNIMAIL_GOOGLE_CLIENT_SECRET`
   - `UNIMAIL_MICROSOFT_CLIENT_ID`

---

## Security & Privacy

See [SECURITY.md](SECURITY.md) for our security architecture and vulnerability reporting policy. Please report security issues privately via GitHub Security Advisories.

## License

Released under the [MIT License](LICENSE).

---

## Star History

<a href="https://www.star-history.com/#eiaha/UniMail&Date">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/svg?repos=eiaha/unimail&type=Date&theme=dark" />
    <source media="(prefers-color-scheme: light)" srcset="https://api.star-history.com/svg?repos=eiaha/unimail&type=Date" />
    <img alt="Star History Chart" src="https://api.star-history.com/svg?repos=eiaha/unimail&type=Date" />
  </picture>
</a>
