import Foundation
import AppKit
import CryptoKit
import UniMailCore

struct AppcastRelease: Decodable, Sendable, Equatable {
    let version: String
    let build: Int?
    let pubDate: String?
    let minOS: String?
    let downloadUrl: String
    let sha256: String?
    let notes: String?
}

private struct AppcastFeed: Decodable, Sendable {
    let version: String
    let build: Int?
    let pubDate: String?
    let minOS: String?
    let downloadUrl: String
    let sha256: String?
    let notes: String?
    let macos: AppcastRelease?
}

@MainActor
@Observable
final class AppUpdateService {
    static let shared = AppUpdateService()

    private let appcastURL = URL(string: "https://unimail.51clb.com/appcast.json")!
    private var periodicTask: Task<Void, Never>?

    private(set) var isChecking: Bool = false
    private(set) var isDownloading: Bool = false
    private(set) var isReadyToRestart: Bool = false
    private(set) var isApplyingUpdate: Bool = false
    private(set) var availableUpdate: AppcastRelease?
    private(set) var statusMessage: String?
    var dismissedBanner: Bool = false

    /// Hook provided by UniMailApp to gracefully force-quit without hiding to Menu Bar.
    var onRequestQuit: (() -> Void)?

    private var stagedAppURL: URL?
    private var stagedDmgURL: URL?
    private var stagedVersionKey: String?

    private init() {}

    func startAutomaticChecks() {
        guard periodicTask == nil else { return }
        periodicTask = Task { [weak self] in
            // Wait 5 seconds after startup so cold-boot UI stays instant
            try? await Task.sleep(for: .seconds(5))
            while !Task.isCancelled {
                await self?.checkForUpdates(manual: false)
                try? await Task.sleep(for: .seconds(6 * 3600))
            }
        }
    }

    func checkForUpdates(manual: Bool) async {
        guard !isChecking else { return }
        isChecking = true
        if manual {
            statusMessage = L("正在检查新版本…")
            dismissedBanner = false
        }
        defer { isChecking = false }

        do {
            var request = URLRequest(url: appcastURL)
            request.cachePolicy = .reloadIgnoringLocalCacheData
            request.timeoutInterval = 12
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                if manual {
                    let msg = L("检查更新失败：服务器暂时不可用", en: "Update check failed: server temporarily unavailable", ja: "アップデート確認失敗：サーバーに接続できません")
                    statusMessage = msg
                    presentManualAlert(
                        title: L("检查更新失败", en: "Update Check Failed", ja: "アップデート確認失敗"),
                        message: msg,
                        style: .warning
                    )
                }
                return
            }
            let feed = try JSONDecoder().decode(AppcastFeed.self, from: data)
            let release = feed.macos ?? AppcastRelease(
                version: feed.version,
                build: feed.build,
                pubDate: feed.pubDate,
                minOS: feed.minOS,
                downloadUrl: feed.downloadUrl,
                sha256: feed.sha256,
                notes: feed.notes
            )

            let currentBuild = Int(UniMailVersion.build) ?? 0
            if Self.isNewer(
                remoteVersion: release.version,
                remoteBuild: release.build ?? 0,
                currentVersion: UniMailVersion.current,
                currentBuild: currentBuild
            ) {
                availableUpdate = release
                dismissedBanner = false
                let key = "\(release.version)-\(release.build ?? 0)"
                if stagedVersionKey == key,
                   let staged = stagedAppURL,
                   FileManager.default.fileExists(atPath: staged.path) {
                    isReadyToRestart = true
                    statusMessage = L(
                        "新版本 UniMail v\(release.version) 已下载就绪，重启即可生效",
                        en: "UniMail v\(release.version) is ready — restart to update",
                        ja: "UniMail v\(release.version) の準備完了（再起動で更新）"
                    )
                } else {
                    isReadyToRestart = false
                    statusMessage = L(
                        "发现新版本 UniMail v\(release.version)，正在后台静默下载…",
                        en: "Downloading UniMail v\(release.version) in background…",
                        ja: "UniMail v\(release.version) をバックグラウンドでダウンロード中…"
                    )
                    // Automatically download & pre-stage in background (like VS Code / Telegram)
                    Task { [weak self] in
                        await self?.downloadAndStageUpdate(release: release)
                    }
                }
            } else {
                availableUpdate = nil
                isReadyToRestart = false
                if manual {
                    let msg = L(
                        "当前已是最新版本（v\(UniMailVersion.current) Build \(UniMailVersion.build)）",
                        en: "UniMail is up to date (v\(UniMailVersion.current) Build \(UniMailVersion.build))",
                        ja: "最新バージョンです（v\(UniMailVersion.current) Build \(UniMailVersion.build)）"
                    )
                    statusMessage = msg
                    presentManualAlert(
                        title: L("当前已是最新版本", en: "You're Up to Date", ja: "最新バージョンです"),
                        message: L(
                            "UniMail v\(UniMailVersion.current)（Build \(UniMailVersion.build)）已是最新版本，无需更新。",
                            en: "UniMail v\(UniMailVersion.current) (Build \(UniMailVersion.build)) is currently the newest version available.",
                            ja: "UniMail v\(UniMailVersion.current)（Build \(UniMailVersion.build)）は最新バージョンです。更新は不要です。"
                        ),
                        style: .informational
                    )
                }
            }
        } catch {
            if manual {
                let msg = L(
                    "检查更新失败：\(error.localizedDescription)",
                    en: "Update check failed: \(error.localizedDescription)",
                    ja: "アップデート確認失敗：\(error.localizedDescription)"
                )
                statusMessage = msg
                presentManualAlert(
                    title: L("检查更新失败", en: "Update Check Failed", ja: "アップデート確認失敗"),
                    message: msg,
                    style: .warning
                )
            }
        }
    }

    private func presentManualAlert(title: String, message: String, style: NSAlert.Style) {
        NSApplication.shared.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = style
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: L("好", en: "OK", ja: "OK"))
        alert.runModal()
    }

    /// Downloads the DMG in background, verifies SHA-256, silently mounts & stages `UniMail.app` for instant restart swap.
    func downloadAndStageUpdate(release: AppcastRelease) async {
        guard let url = URL(string: release.downloadUrl), !isDownloading else { return }
        let key = "\(release.version)-\(release.build ?? 0)"
        if stagedVersionKey == key,
           let staged = stagedAppURL,
           FileManager.default.fileExists(atPath: staged.path) {
            isReadyToRestart = true
            return
        }

        isDownloading = true
        defer { isDownloading = false }

        do {
            let (tmpURL, response) = try await URLSession.shared.download(from: url)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                statusMessage = L("后台下载更新失败，请稍后重试", en: "Background download failed — try again later", ja: "バックグラウンドダウンロードに失敗しました")
                return
            }

            if let expected = release.sha256?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
               !expected.isEmpty {
                let data = try Data(contentsOf: tmpURL)
                let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
                if digest != expected {
                    try? FileManager.default.removeItem(at: tmpURL)
                    statusMessage = L("安装包 SHA-256 校验未通过，已取消更新", en: "SHA-256 verification failed — update aborted", ja: "SHA-256 検証に失敗したため中止しました")
                    return
                }
            }

            let cacheBase = (FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory)
                .appendingPathComponent("UniMail/UpdateStaging", isDirectory: true)
            try FileManager.default.createDirectory(at: cacheBase, withIntermediateDirectories: true)

            let cachedDmg = cacheBase.appendingPathComponent("UniMail-\(release.version).dmg")
            try? FileManager.default.removeItem(at: cachedDmg)
            try FileManager.default.moveItem(at: tmpURL, to: cachedDmg)

            let stagedApp = cacheBase.appendingPathComponent("UniMail-\(release.version).app", isDirectory: true)
            try? FileManager.default.removeItem(at: stagedApp)

            // Mount DMG quietly, extract UniMail.app via ditto, and unmount off the main thread
            let extracted = try await Task.detached(priority: .utility) { () throws -> Bool in
                let mountPoint = FileManager.default.temporaryDirectory
                    .appendingPathComponent("unimail-mnt-\(UUID().uuidString)", isDirectory: true)
                try FileManager.default.createDirectory(at: mountPoint, withIntermediateDirectories: true)
                defer {
                    _ = Self.runSync("/usr/bin/hdiutil", ["detach", mountPoint.path, "-quiet", "-force"])
                    try? FileManager.default.removeItem(at: mountPoint)
                }

                let attachStatus = Self.runSync("/usr/bin/hdiutil", [
                    "attach", cachedDmg.path,
                    "-nobrowse", "-readonly", "-noverify",
                    "-mountpoint", mountPoint.path
                ])
                guard attachStatus == 0 else { return false }

                let mountedApp = mountPoint.appendingPathComponent("UniMail.app", isDirectory: true)
                guard FileManager.default.fileExists(atPath: mountedApp.path) else { return false }

                let copyStatus = Self.runSync("/usr/bin/ditto", [mountedApp.path, stagedApp.path])
                return copyStatus == 0 && FileManager.default.fileExists(atPath: stagedApp.path)
            }.value

            stagedDmgURL = cachedDmg
            if extracted {
                stagedAppURL = stagedApp
                stagedVersionKey = key
                isReadyToRestart = true
                statusMessage = L(
                    "新版本 UniMail v\(release.version) 已就绪，重启即可生效",
                    en: "UniMail v\(release.version) is ready — restart to update",
                    ja: "UniMail v\(release.version) の準備完了（再起動で更新）"
                )
            } else {
                stagedAppURL = nil
                isReadyToRestart = true
                statusMessage = L("更新包已下载，点击立即安装", en: "Update downloaded — click to install", ja: "ダウンロード完了（クリックしてインストール）")
            }
        } catch {
            statusMessage = L(
                "后台下载更新失败：\(error.localizedDescription)",
                en: "Update download failed: \(error.localizedDescription)",
                ja: "ダウンロード失敗：\(error.localizedDescription)"
            )
        }
    }

    /// Primary button action: downloads/stages if needed, then atomically swaps UniMail.app & relaunches!
    func downloadAndInstallUpdate() async {
        guard let release = availableUpdate, !isApplyingUpdate else { return }

        let key = "\(release.version)-\(release.build ?? 0)"
        if stagedVersionKey != key || stagedAppURL == nil {
            await downloadAndStageUpdate(release: release)
        }

        // Attempt silent in-place atomic swap + automatic restart when running from a writable .app bundle
        let currentAppURL = Bundle.main.bundleURL
        let parentDir = currentAppURL.deletingLastPathComponent()
        let canInPlaceReplace = currentAppURL.pathExtension == "app"
            && !currentAppURL.path.hasPrefix("/Volumes/")
            && FileManager.default.isWritableFile(atPath: parentDir.path)

        if canInPlaceReplace,
           let stagedApp = stagedAppURL,
           FileManager.default.fileExists(atPath: stagedApp.path) {
            isApplyingUpdate = true
            statusMessage = L("正在原地更新并重启 UniMail…", en: "Applying update & restarting UniMail…", ja: "アップデートを適用して再起動中…")

            let pid = ProcessInfo.processInfo.processIdentifier
            let scriptURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("unimail-apply-update-\(pid).sh")
            let script = """
            #!/bin/sh
            PID="$1"
            STAGED="$2"
            TARGET="$3"
            DMG="$4"
            BACKUP="${TARGET}.unimail-backup"
            i=0
            while kill -0 "$PID" 2>/dev/null && [ $i -lt 75 ]; do
              sleep 0.2
              i=$((i + 1))
            done
            rm -rf "$BACKUP"
            if mv "$TARGET" "$BACKUP"; then
              if mv "$STAGED" "$TARGET"; then
                rm -rf "$BACKUP"
                rm -f "$DMG"
              else
                mv "$BACKUP" "$TARGET"
              fi
            fi
            xattr -dr com.apple.quarantine "$TARGET" 2>/dev/null || true
            open -n "$TARGET"
            rm -f "$0"
            """
            do {
                try script.write(to: scriptURL, atomically: true, encoding: .utf8)
                try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)

                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/bin/sh")
                proc.arguments = [scriptURL.path, "\(pid)", stagedApp.path, currentAppURL.path, stagedDmgURL?.path ?? ""]
                proc.standardInput = FileHandle.nullDevice
                proc.standardOutput = FileHandle.nullDevice
                proc.standardError = FileHandle.nullDevice
                try proc.run()

                if let quit = onRequestQuit {
                    quit()
                } else {
                    NSApplication.shared.terminate(nil)
                }
                return
            } catch {
                isApplyingUpdate = false
            }
        }

        // Graceful fallback if app bundle is in a read-only directory (e.g. mounted DMG or dev build)
        if let dmg = stagedDmgURL, FileManager.default.fileExists(atPath: dmg.path) {
            statusMessage = L("正在打开安装包（当前目录受系统保护，请拖入「应用程序」）", en: "Opening DMG (app folder is read-only)", ja: "DMG を開いています")
            NSWorkspace.shared.open(dmg)
        } else if let url = URL(string: release.downloadUrl) {
            NSWorkspace.shared.open(url)
        }
    }

    nonisolated private static func runSync(_ path: String, _ args: [String]) -> Int32 {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: path)
        proc.arguments = args
        proc.standardInput = FileHandle.nullDevice
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
        do {
            try proc.run()
            proc.waitUntilExit()
            return proc.terminationStatus
        } catch {
            return -1
        }
    }

    nonisolated static func isNewer(
        remoteVersion: String,
        remoteBuild: Int,
        currentVersion: String,
        currentBuild: Int
    ) -> Bool {
        let rParts = remoteVersion.split(separator: ".").map { Int($0) ?? 0 }
        let cParts = currentVersion.split(separator: ".").map { Int($0) ?? 0 }
        let maxCount = max(rParts.count, cParts.count)
        for i in 0..<maxCount {
            let r = i < rParts.count ? rParts[i] : 0
            let c = i < cParts.count ? cParts[i] : 0
            if r != c { return r > c }
        }
        return remoteBuild > currentBuild
    }
}
