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
    private(set) var downloadProgress: Double = 0
    private(set) var downloadedBytes: Int64 = 0
    private(set) var totalBytes: Int64 = 0
    private(set) var updateStage: String = "" // "", "downloading", "verifying", "extracting", "ready"
    private(set) var availableUpdate: AppcastRelease?
    private(set) var statusMessage: String?
    var dismissedBanner: Bool = false

    var progressPercent: Int {
        min(100, max(0, Int((downloadProgress * 100).rounded())))
    }

    var formattedProgressDetail: String {
        switch updateStage {
        case "verifying":
            return L("正在校验 SHA-256… \(progressPercent)%", en: "Verifying SHA-256… \(progressPercent)%", ja: "SHA-256 検証中… \(progressPercent)%")
        case "extracting":
            return L("正在解压准备更新包… \(progressPercent)%", en: "Preparing update package… \(progressPercent)%", ja: "更新パッケージを展開中… \(progressPercent)%")
        case "downloading":
            if totalBytes > 0 {
                let dlMB = Double(downloadedBytes) / (1024.0 * 1024.0)
                let totMB = Double(totalBytes) / (1024.0 * 1024.0)
                return String(format: "%d%% (%.1f / %.1f MB)", progressPercent, dlMB, totMB)
            }
            return "\(progressPercent)%"
        default:
            return ""
        }
    }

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
        downloadProgress = 0
        downloadedBytes = 0
        totalBytes = 0
        updateStage = "downloading"
        defer { isDownloading = false }

        do {
            let (tmpURL, httpStatus) = try await Self.downloadWithProgress(from: url) { [weak self] written, expected in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.downloadedBytes = written
                    self.totalBytes = expected
                    if expected > 0 {
                        // Scale download portion to 0..92% so verifying & extracting fill 92..100% smoothly
                        self.downloadProgress = min(0.92, (Double(written) / Double(expected)) * 0.92)
                    }
                    self.updateStage = "downloading"
                    self.statusMessage = L(
                        "正在下载 UniMail v\(release.version) · \(self.formattedProgressDetail)",
                        en: "Downloading UniMail v\(release.version) · \(self.formattedProgressDetail)",
                        ja: "UniMail v\(release.version) をダウンロード中 · \(self.formattedProgressDetail)"
                    )
                }
            }
            guard (200...299).contains(httpStatus) else {
                try? FileManager.default.removeItem(at: tmpURL)
                updateStage = ""
                statusMessage = L("后台下载更新失败，请稍后重试", en: "Background download failed — try again later", ja: "バックグラウンドダウンロードに失敗しました")
                return
            }

            updateStage = "verifying"
            downloadProgress = 0.94
            statusMessage = L(
                "正在校验安装包完整性 (SHA-256)…",
                en: "Verifying package integrity (SHA-256)…",
                ja: "パッケージの整合性 (SHA-256) を検証中…"
            )

            if let expected = release.sha256?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
               !expected.isEmpty {
                let digest = try await Task.detached(priority: .utility) { () throws -> String in
                    let data = try Data(contentsOf: tmpURL)
                    return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
                }.value
                if digest != expected {
                    try? FileManager.default.removeItem(at: tmpURL)
                    updateStage = ""
                    downloadProgress = 0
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

            updateStage = "extracting"
            downloadProgress = 0.97
            statusMessage = L(
                "正在解压准备新版 UniMail…",
                en: "Preparing new UniMail bundle…",
                ja: "新しい UniMail を準備中…"
            )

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
            downloadProgress = 1.0
            updateStage = "ready"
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
            updateStage = ""
            downloadProgress = 0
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

    nonisolated private static func downloadWithProgress(
        from url: URL,
        onProgress: @escaping @Sendable (Int64, Int64) -> Void
    ) async throws -> (URL, Int) {
        try await withCheckedThrowingContinuation { continuation in
            let delegate = DownloadProgressDelegate(onProgress: onProgress, continuation: continuation)
            let session = URLSession(configuration: .ephemeral, delegate: delegate, delegateQueue: nil)
            delegate.attach(session: session)
            let task = session.downloadTask(with: url)
            task.resume()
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

private final class DownloadProgressDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private let onProgress: @Sendable (Int64, Int64) -> Void
    private var continuation: CheckedContinuation<(URL, Int), Error>?
    private var session: URLSession?
    private var lastEmitTime: CFAbsoluteTime = 0
    private var finishedFileURL: URL?

    init(
        onProgress: @escaping @Sendable (Int64, Int64) -> Void,
        continuation: CheckedContinuation<(URL, Int), Error>
    ) {
        self.onProgress = onProgress
        self.continuation = continuation
    }

    func attach(session: URLSession) {
        lock.lock()
        self.session = session
        lock.unlock()
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        let now = CFAbsoluteTimeGetCurrent()
        lock.lock()
        let shouldEmit = (now - lastEmitTime) >= 0.08 || (totalBytesExpectedToWrite > 0 && totalBytesWritten >= totalBytesExpectedToWrite)
        if shouldEmit {
            lastEmitTime = now
        }
        lock.unlock()
        if shouldEmit {
            onProgress(totalBytesWritten, totalBytesExpectedToWrite)
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        // Must copy/move out of URLSession's ephemeral location before returning from delegate callback!
        let preserved = FileManager.default.temporaryDirectory.appendingPathComponent("unimail-dl-\(UUID().uuidString).dmg")
        do {
            try? FileManager.default.removeItem(at: preserved)
            try FileManager.default.moveItem(at: location, to: preserved)
            lock.lock()
            finishedFileURL = preserved
            lock.unlock()
        } catch {
            finish(with: .failure(error))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error {
            finish(with: .failure(error))
            return
        }
        let status = (task.response as? HTTPURLResponse)?.statusCode ?? 0
        lock.lock()
        let file = finishedFileURL
        lock.unlock()
        if let file {
            finish(with: .success((file, status)))
        } else {
            finish(with: .failure(URLError(.cannotCreateFile)))
        }
    }

    private func finish(with result: Result<(URL, Int), Error>) {
        lock.lock()
        let cont = continuation
        continuation = nil
        let sess = session
        session = nil
        lock.unlock()
        sess?.finishTasksAndInvalidate()
        if let cont {
            cont.resume(with: result)
        }
    }
}
