import Foundation
import AppKit
import UserNotifications
import UniMailCore

/// Safe wrapper around macOS UserNotifications & Dock Tile badge.
/// Guards UNUserNotificationCenter so running as an unbundled CLI/test binary never crashes,
/// and supports clicking a macOS notification banner to jump straight to that exact email.
@MainActor
enum DesktopNotificationService {
    private static let delegateProxy = NotificationDelegateProxy()

    private static var isRunningAsAppBundle: Bool {
        Bundle.main.bundleURL.pathExtension.lowercased() == "app"
    }

    static func installClickHandler(_ onOpenMessage: @escaping @Sendable (String) -> Void) {
        guard isRunningAsAppBundle else { return }
        delegateProxy.onOpenMessage = onOpenMessage
        UNUserNotificationCenter.current().delegate = delegateProxy
    }

    static func requestAuthorizationIfNeeded() {
        guard isRunningAsAppBundle else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    static func updateDockBadge(unreadCount: Int, enabled: Bool) {
        guard enabled, unreadCount > 0 else {
            NSApplication.shared.dockTile.badgeLabel = nil
            return
        }
        NSApplication.shared.dockTile.badgeLabel = unreadCount > 999 ? "999+" : "\(unreadCount)"
    }

    static func notifyNewMail(messages: [MailMessage], accountName: String) {
        guard isRunningAsAppBundle, !messages.isEmpty else { return }

        let content = UNMutableNotificationContent()
        if messages.count == 1, let msg = messages.first {
            content.title = "\(msg.from.displayLabel) · \(accountName)"
            content.subtitle = msg.subject
            content.body = msg.snippet.isEmpty ? "收到一封新邮件" : msg.snippet
            content.userInfo = ["messageId": msg.id]
        } else {
            content.title = "UniMail · \(accountName)"
            content.subtitle = "收到 \(messages.count) 封新邮件"
            let subjects = messages.prefix(3).map(\.subject).joined(separator: " / ")
            content.body = subjects
            if let first = messages.first {
                content.userInfo = ["messageId": first.id]
            }
        }
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "unimail.newmail.\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }

    static func notifySnoozeReminder(message: MailMessage) {
        guard isRunningAsAppBundle else { return }
        let content = UNMutableNotificationContent()
        content.title = "UniMail · 待办提醒"
        content.subtitle = message.subject.isEmpty ? "（无主题）" : message.subject
        content.body = "来自 \(message.from.displayLabel)：\(message.snippet)"
        content.userInfo = ["messageId": message.id]
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "unimail.snooze.\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }
}

private final class NotificationDelegateProxy: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    var onOpenMessage: (@Sendable (String) -> Void)?

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        if let msgId = response.notification.request.content.userInfo["messageId"] as? String {
            onOpenMessage?(msgId)
        }
    }
}
