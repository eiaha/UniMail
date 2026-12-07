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
    private(set) var lastUpdateError: String?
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
            lastUpdateError = nil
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
                lastUpdateError = nil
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

    /// Downloads the DMG in background, verifies SHA-256 & code signature, silently mounts & stages `UniMail.app` for instant restart swap.
    @discardableResult
    func downloadAndStageUpdate(release: AppcastRelease) async -> Bool {
        guard !isDownloading else { return false }
        guard let url = URL(string: release.downloadUrl),
              url.scheme?.lowercased() == "https" else {
            updateStage = ""
            downloadProgress = 0
            isReadyToRestart = false
            let msg = L("更新下载地址无效（仅允许 HTTPS），已中止更新", en: "Invalid update URL (HTTPS required) — update aborted", ja: "無効な更新 URL（HTTPS 必須）のため中止しました")
            lastUpdateError = msg
            statusMessage = msg
            return false
        }

        // Fail closed: SHA-256 checksum is mandatory — NEVER skip integrity verification!
        let expectedSHA256 = (release.sha256 ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !expectedSHA256.isEmpty else {
            updateStage = ""
            downloadProgress = 0
            isReadyToRestart = false
            let msg = L("更新源缺少 SHA-256 完整性校验值，已拒绝下载", en: "Update feed is missing SHA-256 checksum — update aborted", ja: "更新情報に SHA-256 チェックサムがないため中止しました")
            lastUpdateError = msg
            statusMessage = msg
            return false
        }

        let key = "\(release.version)-\(release.build ?? 0)"
        if stagedVersionKey == key,
           let staged = stagedAppURL,
           FileManager.default.fileExists(atPath: staged.path) {
            isReadyToRestart = true
            lastUpdateError = nil
            return true
        }

        isDownloading = true
        downloadProgress = 0
        downloadedBytes = 0
        totalBytes = 0
        updateStage = "downloading"
        lastUpdateError = nil
        defer { isDownloading = false }

        do {
            let (tmpURL, httpStatus) = try await Self.downloadWithProgress(from: url) { [weak self] written, expected in
                Task { @MainActor [weak self] in
                    guard let self, self.isDownloading, self.updateStage == "downloading" else { return }
                    self.downloadedBytes = written
                    self.totalBytes = expected
                    if expected > 0 {
                        // Scale download portion to 0..92% so verifying & extracting fill 92..100% smoothly
                        self.downloadProgress = min(0.92, (Double(written) / Double(expected)) * 0.92)
                    }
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
                downloadProgress = 0
                isReadyToRestart = false
                let msg = L("后台下载更新失败（HTTP \(httpStatus)），请稍后重试", en: "Update download failed (HTTP \(httpStatus)) — try again later", ja: "ダウンロードに失敗しました（HTTP \(httpStatus)）")
                lastUpdateError = msg
                statusMessage = msg
                return false
            }

            updateStage = "verifying"
            downloadProgress = 0.94
            statusMessage = L(
                "正在校验安装包完整性 (SHA-256)…",
                en: "Verifying package integrity (SHA-256)…",
                ja: "パッケージの整合性 (SHA-256) を検証中…"
            )

            let digest = try await Task.detached(priority: .utility) { () throws -> String in
                let data = try Data(contentsOf: tmpURL)
                return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            }.value
            if digest != expectedSHA256 {
                try? FileManager.default.removeItem(at: tmpURL)
                updateStage = ""
                downloadProgress = 0
                isReadyToRestart = false
                stagedAppURL = nil
                stagedDmgURL = nil
                stagedVersionKey = nil
                let msg = L("安装包 SHA-256 校验未通过，已取消更新", en: "SHA-256 verification failed — update aborted", ja: "SHA-256 検証に失敗したため中止しました")
                lastUpdateError = msg
                statusMessage = msg
                return false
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
                "正在验证并解压新版 UniMail…",
                en: "Verifying and extracting new UniMail bundle…",
                ja: "新しい UniMail を検証・展開中…"
            )

            // Mount DMG with full verification (no -noverify), extract UniMail.app via ditto, and verify codesign off the main thread
            enum StageResult: Sendable {
                case success
                case extractFailed
                case codeSignFailed
            }

            let stageResult = try await Task.detached(priority: .utility) { () throws -> StageResult in
                let mountPoint = FileManager.default.temporaryDirectory
                    .appendingPathComponent("unimail-mnt-\(UUID().uuidString)", isDirectory: true)
                try FileManager.default.createDirectory(at: mountPoint, withIntermediateDirectories: true)
                defer {
                    _ = Self.runSync("/usr/bin/hdiutil", ["detach", mountPoint.path, "-quiet", "-force"])
                    try? FileManager.default.removeItem(at: mountPoint)
                }

                let attachStatus = Self.runSync("/usr/bin/hdiutil", [
                    "attach", cachedDmg.path,
                    "-nobrowse", "-readonly",
                    "-mountpoint", mountPoint.path
                ])
                guard attachStatus == 0 else { return .extractFailed }

                let mountedApp = mountPoint.appendingPathComponent("UniMail.app", isDirectory: true)
                guard FileManager.default.fileExists(atPath: mountedApp.path) else { return .extractFailed }

                let copyStatus = Self.runSync("/usr/bin/ditto", [mountedApp.path, stagedApp.path])
                guard copyStatus == 0 && FileManager.default.fileExists(atPath: stagedApp.path) else {
                    return .extractFailed
                }

                // Verify bundle code signature integrity (compatible with ad-hoc signed releases while rejecting tampered bundles)
                let signStatus = Self.runSync("/usr/bin/codesign", ["--verify", "--deep", "--strict", stagedApp.path])
                guard signStatus == 0 else {
                    try? FileManager.default.removeItem(at: stagedApp)
                    return .codeSignFailed
                }

                return .success
            }.value

            switch stageResult {
            case .success:
                stagedDmgURL = cachedDmg
                stagedAppURL = stagedApp
                stagedVersionKey = key
                downloadProgress = 1.0
                updateStage = "ready"
                isReadyToRestart = true
                lastUpdateError = nil
                statusMessage = L(
                    "新版本 UniMail v\(release.version) 已就绪，重启即可生效",
                    en: "UniMail v\(release.version) is ready — restart to update",
                    ja: "UniMail v\(release.version) の準備完了（再起動で更新）"
                )
                return true

            case .codeSignFailed:
                try? FileManager.default.removeItem(at: stagedApp)
                try? FileManager.default.removeItem(at: cachedDmg)
                stagedAppURL = nil
                stagedDmgURL = nil
                stagedVersionKey = nil
                updateStage = ""
                downloadProgress = 0
                isReadyToRestart = false
                let msg = L("更新包代码签名校验失败，已中止安装", en: "Update code signature verification failed — update aborted", ja: "コード署名検証に失敗したため更新を中止しました")
                lastUpdateError = msg
                statusMessage = msg
                return false

            case .extractFailed:
                try? FileManager.default.removeItem(at: stagedApp)
                try? FileManager.default.removeItem(at: cachedDmg)
                stagedAppURL = nil
                stagedDmgURL = nil
                stagedVersionKey = nil
                updateStage = ""
                downloadProgress = 0
                isReadyToRestart = false
                let msg = L("更新包镜像校验或解压失败，请稍后重试", en: "Failed to verify or extract DMG update package", ja: "更新 DMG の検証または展開に失敗しました")
                lastUpdateError = msg
                statusMessage = msg
                return false
            }
        } catch {
            updateStage = ""
            downloadProgress = 0
            isReadyToRestart = false
            let msg = L(
                "后台下载更新失败：\(error.localizedDescription)",
                en: "Update download failed: \(error.localizedDescription)",
                ja: "ダウンロード失敗：\(error.localizedDescription)"
            )
            lastUpdateError = msg
            statusMessage = msg
            return false
        }
    }

    /// Primary button action: downloads/stages if needed, then atomically swaps UniMail.app & relaunches!
    func downloadAndInstallUpdate() async {
        guard let release = availableUpdate, !isApplyingUpdate else { return }

        let key = "\(release.version)-\(release.build ?? 0)"
        if stagedVersionKey != key
            || stagedAppURL == nil
            || !FileManager.default.fileExists(atPath: stagedAppURL?.path ?? "") {
            let ok = await downloadAndStageUpdate(release: release)
            guard ok else {
                // Fail closed: abort cleanly and display statusMessage error — NEVER open untrusted release.downloadUrl!
                return
            }
        }

        guard let stagedApp = stagedAppURL,
              FileManager.default.fileExists(atPath: stagedApp.path) else {
            let msg = L("更新包尚未就绪，请重新检查更新", en: "Verified update package is unavailable — please retry", ja: "検証済み更新パッケージが見つかりません")
            lastUpdateError = msg
            statusMessage = msg
            isReadyToRestart = false
            return
        }

        // Attempt silent in-place atomic swap + automatic restart when running from a writable .app bundle
        let currentAppURL = Bundle.main.bundleURL
        let parentDir = currentAppURL.deletingLastPathComponent()
        let canInPlaceReplace = currentAppURL.pathExtension == "app"
            && !currentAppURL.path.hasPrefix("/Volumes/")
            && FileManager.default.isWritableFile(atPath: parentDir.path)

        if canInPlaceReplace {
            isApplyingUpdate = true
            lastUpdateError = nil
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
            STAGE_LOCAL="${TARGET}.unimail-new"
            BACKUP="${TARGET}.unimail-backup"
            i=0
            while kill -0 "$PID" 2>/dev/null && [ $i -lt 75 ]; do
              sleep 0.2
              i=$((i + 1))
            done
            if kill -0 "$PID" 2>/dev/null; then
              rm -f "$0"
              exit 1
            fi
            rm -rf "$STAGE_LOCAL" "$BACKUP"
            if ! /usr/bin/ditto "$STAGED" "$STAGE_LOCAL"; then
              rm -rf "$STAGE_LOCAL"
              rm -f "$0"
              exit 1
            fi
            if mv "$TARGET" "$BACKUP"; then
              if mv "$STAGE_LOCAL" "$TARGET"; then
                rm -rf "$BACKUP" "$STAGED"
                if [ -n "$DMG" ]; then rm -f "$DMG"; fi
              else
                rm -rf "$TARGET"
                mv "$BACKUP" "$TARGET"
                rm -rf "$STAGE_LOCAL"
                rm -f "$0"
                exit 1
              fi
            else
              rm -rf "$STAGE_LOCAL"
              rm -f "$0"
              exit 1
            fi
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
                let msg = L("启动更新替换脚本失败：\(error.localizedDescription)", en: "Failed to launch update helper: \(error.localizedDescription)", ja: "更新スクリプトの起動に失敗：\(error.localizedDescription)")
                lastUpdateError = msg
                statusMessage = msg
                return
            }
        }

        // Graceful fallback ONLY when app bundle is in a read-only directory (e.g. mounted DMG or dev build)
        // and ONLY using the already SHA-256 + codesign verified local DMG!
        if let dmg = stagedDmgURL, FileManager.default.fileExists(atPath: dmg.path) {
            statusMessage = L("正在打开已校验安装包（当前目录受系统保护，请拖入「应用程序」）", en: "Opening verified DMG (app folder is read-only)", ja: "検証済み DMG を開いています")
            NSWorkspace.shared.open(dmg)
        } else {
            let msg = L("当前目录不可写，无法原地更新", en: "App folder is read-only and verified DMG is missing", ja: "アプリフォルダが読み取り専用のため更新できません")
            lastUpdateError = msg
            statusMessage = msg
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
