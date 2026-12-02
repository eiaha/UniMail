import SwiftUI
import AppKit
import UniMailCore

/// Manages independent, non-blocking macOS compose windows so users can write/reply
/// side-by-side while freely browsing other emails in the main UniMail window.
@MainActor
final class ComposeWindowManager: NSObject, NSWindowDelegate {
    static let shared = ComposeWindowManager()

    private var windows: [UUID: NSWindow] = [:]
    private var cascadeOffset: CGFloat = 0

    func open(context: ComposeContext, viewModel: MailViewModel) {
        let id = context.id
        if let existing = windows[id] {
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let contentView = ComposeSheet(
            viewModel: viewModel,
            context: context,
            onCloseWindow: { [weak self] in
                self?.close(id: id)
            }
        )
        .preferredColorScheme(viewModel.appearance.colorScheme)

        let targetSize = NSSize(
            width: context.quotedBlockHTML != nil ? 880 : 800,
            height: context.quotedBlockHTML != nil ? 720 : 640
        )
        let hostingController = NSHostingController(rootView: contentView)
        hostingController.sizingOptions = []
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: targetSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = context.title
        window.minSize = NSSize(width: 660, height: 520)
        window.contentViewController = hostingController
        window.setContentSize(targetSize)
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.identifier = NSUserInterfaceItemIdentifier(id.uuidString)

        if let keyFrame = NSApp.mainWindow?.frame {
            let x = keyFrame.midX - targetSize.width / 2 + cascadeOffset
            let y = keyFrame.midY - targetSize.height / 2 - cascadeOffset
            window.setFrameOrigin(NSPoint(x: x, y: y))
            cascadeOffset = (cascadeOffset + 28).truncatingRemainder(dividingBy: 140)
        } else {
            window.center()
        }

        windows[id] = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func close(id: UUID) {
        if let window = windows.removeValue(forKey: id) {
            window.delegate = nil
            window.close()
        }
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow,
              let rawId = window.identifier?.rawValue,
              let uuid = UUID(uuidString: rawId) else {
            return
        }
        windows.removeValue(forKey: uuid)
    }
}
