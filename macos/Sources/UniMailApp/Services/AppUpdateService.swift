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
    private(set) var availableUpdate: AppcastRelease?
    private(set) var statusMessage: String?
    var dismissedBanner: Bool = false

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
                if manual { statusMessage = L("检查更新失败：服务器暂时不可用") }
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
                statusMessage = L(
                    "发现新版本 UniMail v\(release.version)",
                    en: "New version available: UniMail v\(release.version)",
                    ja: "新しいバージョン UniMail v\(release.version) が利用可能"
                )
            } else {
                availableUpdate = nil
                if manual {
                    statusMessage = L(
                        "当前已是最新版本（v\(UniMailVersion.current) Build \(UniMailVersion.build)）",
                        en: "UniMail is up to date (v\(UniMailVersion.current) Build \(UniMailVersion.build))",
                        ja: "最新バージョンです（v\(UniMailVersion.current) Build \(UniMailVersion.build)）"
                    )
                }
            }
        } catch {
            if manual {
                statusMessage = L(
                    "检查更新失败：\(error.localizedDescription)",
                    en: "Update check failed: \(error.localizedDescription)",
                    ja: "アップデート確認失敗：\(error.localizedDescription)"
                )
            }
        }
    }

    func downloadAndInstallUpdate() async {
        guard let release = availableUpdate,
              let url = URL(string: release.downloadUrl),
              !isDownloading else { return }

        isDownloading = true
        statusMessage = L(
            "正在下载 UniMail v\(release.version)…",
            en: "Downloading UniMail v\(release.version)…",
            ja: "UniMail v\(release.version) をダウンロード中…"
        )
        defer { isDownloading = false }

        do {
            let (tmpURL, response) = try await URLSession.shared.download(from: url)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                NSWorkspace.shared.open(url)
                statusMessage = L("已在浏览器中打开下载链接")
                return
            }

            if let expected = release.sha256?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
               !expected.isEmpty {
                let data = try Data(contentsOf: tmpURL)
                let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
                if digest != expected {
                    try? FileManager.default.removeItem(at: tmpURL)
                    statusMessage = L("安装包 SHA-256 校验未通过，已取消安装")
                    return
                }
            }

            let downloadsDir = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            let destURL = downloadsDir.appendingPathComponent("UniMail-\(release.version).dmg")
            try? FileManager.default.removeItem(at: destURL)
            try FileManager.default.moveItem(at: tmpURL, to: destURL)

            statusMessage = L("下载完成，正在打开安装包…")
            NSWorkspace.shared.open(destURL)
        } catch {
            statusMessage = L("自动下载失败，已转由浏览器下载")
            NSWorkspace.shared.open(url)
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
