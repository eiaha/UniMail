import Foundation
import AppKit
import ServiceManagement

/// Native macOS Launch-at-Login manager supporting both `SMAppService.mainApp`
/// and a reliable user `LaunchAgent` fallback (so ad-hoc signed / portable builds work seamlessly too).
@MainActor
@Observable
final class LaunchAtLoginService {
    static let shared = LaunchAtLoginService()

    private static let launchMinimizedKey = "unimail.launchAtLogin.minimized"
    private static let agentLabel = "com.unimail.macos.autostart"

    private(set) var isEnabled: Bool = false
    var launchMinimized: Bool {
        didSet {
            UserDefaults.standard.set(launchMinimized, forKey: Self.launchMinimizedKey)
            // Keep LaunchAgent plist arguments in sync if fallback agent is active
            if FileManager.default.fileExists(atPath: launchAgentURL.path) {
                try? writeLaunchAgentPlist(minimized: launchMinimized)
            }
        }
    }

    private var launchAgentURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents", isDirectory: true)
            .appendingPathComponent("\(Self.agentLabel).plist")
    }

    private init() {
        if UserDefaults.standard.object(forKey: Self.launchMinimizedKey) == nil {
            self.launchMinimized = true
        } else {
            self.launchMinimized = UserDefaults.standard.bool(forKey: Self.launchMinimizedKey)
        }
        refreshStatus()
    }

    func refreshStatus() {
        let smEnabled = SMAppService.mainApp.status == .enabled
        let plistExists = FileManager.default.fileExists(atPath: launchAgentURL.path)
        isEnabled = smEnabled || plistExists
    }

    @discardableResult
    func setEnabled(_ enabled: Bool) -> Result<Bool, Error> {
        if enabled {
            // Prefer native macOS SMAppService when running from a packaged .app bundle
            var registeredViaSM = false
            if Bundle.main.bundlePath.hasSuffix(".app") {
                do {
                    try SMAppService.mainApp.register()
                    if SMAppService.mainApp.status == .enabled {
                        registeredViaSM = true
                    }
                } catch {
                    registeredViaSM = false
                }
            }

            if registeredViaSM {
                // Avoid duplicate launch if a legacy LaunchAgent plist existed
                try? FileManager.default.removeItem(at: launchAgentURL)
                refreshStatus()
                return .success(true)
            }

            // Fallback to clean per-user LaunchAgent plist (works on every Mac without admin rights)
            do {
                try writeLaunchAgentPlist(minimized: launchMinimized)
                refreshStatus()
                return .success(true)
            } catch {
                refreshStatus()
                return .failure(error)
            }
        } else {
            var lastError: Error?
            if SMAppService.mainApp.status == .enabled || SMAppService.mainApp.status == .requiresApproval {
                do {
                    try SMAppService.mainApp.unregister()
                } catch {
                    lastError = error
                }
            }
            if FileManager.default.fileExists(atPath: launchAgentURL.path) {
                do {
                    try FileManager.default.removeItem(at: launchAgentURL)
                } catch {
                    lastError = error
                }
            }
            refreshStatus()
            if let lastError, isEnabled {
                return .failure(lastError)
            }
            return .success(false)
        }
    }

    private func writeLaunchAgentPlist(minimized: Bool) throws {
        let dir = launchAgentURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let bundlePath = Bundle.main.bundlePath
        let args: [String]
        if bundlePath.hasSuffix(".app") {
            if minimized {
                args = ["/usr/bin/open", "-g", "-a", bundlePath, "--args", "--minimized"]
            } else {
                args = ["/usr/bin/open", "-a", bundlePath]
            }
        } else if let execPath = Bundle.main.executablePath {
            args = minimized ? [execPath, "--minimized"] : [execPath]
        } else {
            throw NSError(domain: "UniMail.LaunchAtLogin", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "Unable to resolve application executable path."
            ])
        }

        let plist: [String: Any] = [
            "Label": Self.agentLabel,
            "ProgramArguments": args,
            "RunAtLoad": true,
            "ProcessType": "Interactive",
            "LimitLoadToSessionType": "Aqua"
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: launchAgentURL, options: .atomic)
    }

    /// Detects whether UniMail was launched silently at macOS login (either via `--minimized` arg
    /// or via macOS Login Items `keyAELaunchedAsLogInItem` when `launchMinimized` is enabled).
    static func shouldStartHiddenOnBoot() -> Bool {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("--minimized") || args.contains("--hidden") {
            return true
        }
        guard LaunchAtLoginService.shared.launchMinimized else { return false }
        if let event = NSAppleEventManager.shared().currentAppleEvent,
           event.eventID == kAEOpenApplication,
           let prop = event.paramDescriptor(forKeyword: keyAEPropData),
           prop.enumCodeValue == keyAELaunchedAsLogInItem {
            return true
        }
        return false
    }
}
