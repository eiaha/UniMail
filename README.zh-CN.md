<div align="center">

<img src="windows/build/appicon.png" alt="UniMail Logo" width="88" height="88" />

# UniMail

**极速轻量的原生跨端邮箱（macOS / Windows / Android）· 零云端中转 · 桌面端原生内置 14 个 AI MCP 工具**

[English](README.md) | **简体中文** | [日本語](README.ja.md)

[![GitHub Stars](https://img.shields.io/github/stars/eiaha/UniMail?style=flat&logo=github&color=0071e3)](https://github.com/eiaha/UniMail/stargazers)
[![GitHub Release](https://img.shields.io/github/v/release/eiaha/UniMail?logo=github&color=10b981)](https://github.com/eiaha/UniMail/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/eiaha/UniMail/total?color=6366f1)](https://github.com/eiaha/UniMail/releases)
[![CI](https://github.com/eiaha/UniMail/actions/workflows/ci.yml/badge.svg)](https://github.com/eiaha/UniMail/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![macOS](https://img.shields.io/badge/macOS-14.0%2B%20SwiftUI-000000?logo=apple)](macos/)
[![Windows](https://img.shields.io/badge/Windows-10%2F11%20Go%20%2B%20Wails-0078D6?logo=windows)](windows/)
[![Android](https://img.shields.io/badge/Android-8.0%2B%20Kotlin%20Compose%20%2B%20Go-3DDC84?logo=android)](android/)
[![MCP](https://img.shields.io/badge/MCP-14%20Native%20Tools-7C3AED)](#原生-mcp--ai-agent-集成)

[官网下载](https://unimail.51clb.com/?lang=zh) · [GitHub Releases](https://github.com/eiaha/UniMail/releases) · [核心优势](#为什么选择-unimail) · [MCP 配置](#原生-mcp--ai-agent-集成) · [本地构建](#从源码构建)

</div>

---

<p align="center">
  <img src="docs/screenshots/inbox-light.webp" alt="UniMail 浅色模式" width="49%" />
  <img src="docs/screenshots/inbox-dark.webp" alt="UniMail 深色模式" width="49%" />
</p>

## 为什么选择 UniMail？

- **极速轻量，拒绝百兆套壳臃肿**：macOS 版纯 Swift 6.0 / SwiftUI 零第三方依赖（约 6.1 MB）；Windows 版基于纯 Go + 无边框 Win11 原生界面 + Edge WebView2（安装包约 9.0 MB）。
- **100% 本地隐私，零云端中转**：不设任何云端邮件中转服务器，无需注册账号；设备直连官方 IMAP / SMTP / OAuth 2.0，凭据本机 AES-256-GCM 加密，内置追踪像素拦截与隐私应用锁。
- **深度兼容国内外主流邮箱**：内置 Gmail、Outlook / Microsoft 365、iCloud、QQ、网易 163/126（自动完成 RFC 2971 IMAP ID 握手）、腾讯企业邮、阿里企业邮、飞书邮箱、Fastmail、Zoho 与自定义 IMAP/SMTP，原生支持中文 GB18030 / GBK 解码、IMAP IDLE 实时推送与远端已读/星标/删除双向同步。
- **中 / 英 / 日三语原生支持（默认跟随系统语言）**：首次启动自动适配 macOS / Windows 系统语言，支持在顶部偏好菜单随时免重启实时切换。
- **高频办公细节与极速交互**：验证码 / 快递单号 / 发票金额一键提取胶囊、原生 `Shift+单击` / `⌘/Ctrl+单击` / `Shift+↑↓` / `⌘/Ctrl+A` 区间多选与 `Delete` 批量删除（5 秒可撤销远端同步）、所见即所得富文本写信（自动草稿、撤销发送、附件防漏、`Ctrl+V` 贴图）、高级搜索语法（`from:`、`subject:`、`is:unread`、`has:attachment`）、单键 `J`/`K`/`E`/`S`/`U`/`R`/`C` 键盘流、双击独立多窗阅读、跨账号附件中心、自动规则与 100% 保留 HTML 排版引用。
- **双端开机静默自启、后台常驻与自动更新**：双端均支持一键开启开机自动启动并静默驻留 macOS 菜单栏 / Windows 系统托盘，支持单实例防多开、定时检测更新与 SHA-256 完整性校验。
- **8 套全界面氛围主题**：极简瑞士、流光暗夜、暖纸手账、终端极客、松烟墨韵、樱花奶霜、琥珀日落、深海午夜，浅深双色实时切换。

<p align="center">
  <img src="docs/screenshots/theme-warmpaper.webp" alt="暖纸手账主题" width="49%" />
  <img src="docs/screenshots/theme-inkbamboo.webp" alt="松烟墨韵主题" width="49%" />
</p>

---

## 原生 MCP · AI Agent 集成

<p align="center">
  <img src="docs/screenshots/mcp.webp" alt="UniMail 原生 MCP Server" width="88%" />
</p>

UniMail 双端均原生附带零依赖 stdio MCP Server（`unimail-mcp` / `unimail-mcp.exe`），无需 Python 或 Node.js 运行环境，即可在本地安全向 **Antigravity、Claude Desktop、Cursor、Codex CLI** 等 AI 客户端开放 **14 个专业邮件工具**：

| 分类 | 内置 MCP 工具 |
| :--- | :--- |
| **检索与阅读** | `list_accounts`, `list_messages`, `search_messages`, `read_message`, `sync_accounts` |
| **整理与待办** | `mark_messages`, `set_email_label`, `set_email_snooze`, `set_email_note`, `list_todo_emails` |
| **发信与模板** | `send_email`, `list_templates`, `save_template`, `delete_template` |

### MCP 配置示例（`mcp_config.json`）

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

## 仓库结构

```text
UniMail/
├── macos/                  # macOS 原生客户端（Swift 6.0 / SwiftUI / 零第三方 SwiftPM 依赖）
│   ├── Package.swift
│   ├── Sources/
│   │   ├── UniMailCore/    # IMAP/SMTP/OAuth/MIME/GB18030/SQLite/AES-256-GCM/MCP 核心库
│   │   ├── UniMailApp/     # SwiftUI 界面、8 套主题、菜单栏后台常驻与自动更新
│   │   └── UniMailMCP/     # 独立 stdio MCP 可执行入口
│   ├── Tests/              # 40 项核心单元测试
│   └── scripts/            # build-app.sh / release-dmg.sh
├── windows/                # Windows 原生客户端（Go + Wails v2 + React/TS + Edge WebView2）
│   ├── cmd/unimail-mcp/    # 零依赖 Windows unimail-mcp.exe 入口
│   ├── internal/           # 纯 Go 协议栈、纯 Go SQLite、AES 凭据库、MCP 14 工具与自动更新
│   ├── frontend/           # React 19 + TypeScript + Vite 界面（1:1 复刻 macOS 8 套主题）
│   ├── tray_windows.go     # 纯 Go Win32 原生系统托盘后台运行
│   └── scripts/            # build-windows.sh（支持 macOS 一键交叉编译 .exe & NSIS Setup.exe）
├── android/                # Android 原生客户端（Kotlin Jetpack Compose + gomobile Go MobileCore）
│   ├── mobilecore/         # 纯 Go 协议/SQLite/凭据库/规则/附件/模板引擎（gomobile bind 绑定）
│   ├── app/                # Material 3 Compose 界面、8 套主题、待办完成、工具中心与生物识别锁
│   └── scripts/            # build-mobilecore.sh（一键生成 arm64/arm unimailcore.aar）
├── docs/screenshots/       # 产品界面预览图
└── .env.example            # 自建 OAuth 2.0 环境变量示例
```

---

## 从源码构建

### macOS (macOS 14.0+, Xcode / Swift 6.0+)

```bash
cd macos

# 运行全部 40 项单元测试
swift test

# 编译 Release 应用与 DMG 安装包
./scripts/release-dmg.sh
```

### Windows (Go 1.24+, Node 20+, pnpm, Wails v2)

```bash
cd windows

# 运行 Go 核心单元测试
go test -v ./internal/...

# 安装前端依赖并打包（支持在 Windows 本地或 macOS 上交叉编译）
cd frontend && pnpm install && pnpm run build && cd ..
./scripts/build-windows.sh
```

### Android (Android 8.0+, Go 1.24+, `gomobile`, JDK 21, Android SDK/NDK)

```bash
cd android

# 1. 运行 Go MobileCore 单元测试并生成 unimailcore.aar
./scripts/build-mobilecore.sh

# 2. 运行 Kotlin 单元测试并构建 Release APK
./gradlew testDebugUnitTest assembleRelease
```

### 自建 Google / Microsoft OAuth 2.0 配置（可选）

出于安全规范，本开源仓库**不包含**任何 OAuth Client Secret。你可以：
1. 直接在客户端「添加账号」界面粘贴自己申请的 Google / Microsoft OAuth Client ID，或使用各邮箱的 IMAP 授权码 / 应用专用密码；
2. 或参考 [`.env.example`](.env.example) 通过环境变量注入：
   - `UNIMAIL_GOOGLE_CLIENT_ID`
   - `UNIMAIL_GOOGLE_CLIENT_SECRET`
   - `UNIMAIL_MICROSOFT_CLIENT_ID`

---

## 安全与隐私

详情请参阅 [SECURITY.md](SECURITY.md)。如发现安全问题，欢迎通过 GitHub Security Advisories 私密反馈。

## 开源协议

本项目基于 [MIT License](LICENSE) 开源。

---

## Star History

<a href="https://www.star-history.com/#eiaha/UniMail&Date">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/svg?repos=eiaha/unimail&type=Date&theme=dark" />
    <source media="(prefers-color-scheme: light)" srcset="https://api.star-history.com/svg?repos=eiaha/unimail&type=Date" />
    <img alt="Star History Chart" src="https://api.star-history.com/svg?repos=eiaha/unimail&type=Date" />
  </picture>
</a>
