import SwiftUI
import AppKit
import UniMailCore

/// Manages independent, non-blocking macOS email reader windows (Foxmail-style double-click to open),
/// with full window sizing, independent thread/correspondence switching, and live flag sync.
@MainActor
final class MessageReaderWindowManager: NSObject, NSWindowDelegate {
    static let shared = MessageReaderWindowManager()

    private var windows: [String: NSWindow] = [:]
    private var cascadeOffset: CGFloat = 0

    func open(message: MailMessage, viewModel: MailViewModel) {
        let initialKey = message.id
        if let existing = windows[initialKey] {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let windowKey = initialKey
        let targetSize = NSSize(width: 1000, height: 780)

        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: targetSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )

        let contentView = StandaloneMessageWindowView(
            initialMessage: message,
            viewModel: viewModel,
            onUpdateTitle: { [weak window] newTitle in
                let trimmed = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                window?.title = trimmed.isEmpty ? L("（无主题）") : trimmed
            },
            onCloseWindow: { [weak self] in
                self?.close(windowKey: windowKey)
            }
        )

        let hostingController = NSHostingController(rootView: contentView)
        // Prevent NSHostingController from shrinking the NSWindow down to a tiny fittingSize!
        hostingController.sizingOptions = []

        let trimmedSubject = message.subject.trimmingCharacters(in: .whitespacesAndNewlines)
        window.title = trimmedSubject.isEmpty ? L("（无主题）") : trimmedSubject
        window.minSize = NSSize(width: 740, height: 560)
        window.contentViewController = hostingController
        window.setContentSize(targetSize)
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.identifier = NSUserInterfaceItemIdentifier(windowKey)

        // Position centered over the main window (or screen) with neat cascade offset
        let screenVisible = (NSApp.mainWindow?.screen ?? NSScreen.main)?.visibleFrame
            ?? NSRect(x: 80, y: 80, width: 1280, height: 820)
        let clampedWidth = min(targetSize.width, screenVisible.width - 60)
        let clampedHeight = min(targetSize.height, screenVisible.height - 60)
        if clampedWidth != targetSize.width || clampedHeight != targetSize.height {
            window.setContentSize(NSSize(width: clampedWidth, height: clampedHeight))
        }

        let frameSize = window.frame.size
        if let keyFrame = NSApp.mainWindow?.frame {
            var x = keyFrame.midX - frameSize.width / 2 + cascadeOffset
            var y = keyFrame.midY - frameSize.height / 2 - cascadeOffset
            x = max(screenVisible.minX + 16, min(x, screenVisible.maxX - frameSize.width - 16))
            y = max(screenVisible.minY + 16, min(y, screenVisible.maxY - frameSize.height - 16))
            window.setFrameOrigin(NSPoint(x: x, y: y))
            cascadeOffset = (cascadeOffset + 28).truncatingRemainder(dividingBy: 140)
        } else {
            window.center()
        }

        windows[windowKey] = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func close(windowKey: String) {
        if let window = windows.removeValue(forKey: windowKey) {
            window.delegate = nil
            window.close()
        }
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow,
              let key = window.identifier?.rawValue else {
            return
        }
        windows.removeValue(forKey: key)
    }
}

private struct StandaloneMessageWindowView: View {
    @Bindable var viewModel: MailViewModel
    let onUpdateTitle: (String) -> Void
    let onCloseWindow: () -> Void

    @Environment(\.colorScheme) private var systemColorScheme
    @State private var currentMessage: MailMessage
    @State private var isLoadingBody: Bool = false
    @State private var threadMessages: [MailMessage] = []
    @State private var correspondenceMessages: [MailMessage] = []

    init(
        initialMessage: MailMessage,
        viewModel: MailViewModel,
        onUpdateTitle: @escaping (String) -> Void,
        onCloseWindow: @escaping () -> Void
    ) {
        self.viewModel = viewModel
        self.onUpdateTitle = onUpdateTitle
        self.onCloseWindow = onCloseWindow
        self._currentMessage = State(initialValue: initialMessage)
    }

    private var effectiveColorScheme: ColorScheme {
        viewModel.appearance.colorScheme ?? systemColorScheme
    }

    /// Keeps flags (read, star, label, snooze, note) live-synced with main viewModel edits.
    private var liveSyncedMessage: MailMessage {
        var msg = currentMessage
        if let detail = viewModel.selectedMessageDetail, detail.id == msg.id {
            msg.isRead = detail.isRead
            msg.isStarred = detail.isStarred
            msg.colorLabel = detail.colorLabel
            msg.snoozeUntil = detail.snoozeUntil
            msg.privateNote = detail.privateNote
            if !msg.isBodyLoaded && detail.isBodyLoaded {
                msg = detail
            }
        } else if let listRow = viewModel.messages.first(where: { $0.id == msg.id }) {
            msg.isRead = listRow.isRead
            msg.isStarred = listRow.isStarred
            msg.colorLabel = listRow.colorLabel
            msg.snoozeUntil = listRow.snoozeUntil
            msg.privateNote = listRow.privateNote
        }
        return msg
    }

    private var currentVisibleIndex: Int? {
        viewModel.visibleMessages.firstIndex(where: { $0.id == currentMessage.id })
    }

    private var canSelectPrevious: Bool {
        guard let idx = currentVisibleIndex else { return false }
        return idx > 0
    }

    private var canSelectNext: Bool {
        guard let idx = currentVisibleIndex else { return false }
        return idx + 1 < viewModel.visibleMessages.count
    }

    private func navigateAdjacent(offset: Int) {
        guard let idx = currentVisibleIndex else { return }
        let target = idx + offset
        guard target >= 0 && target < viewModel.visibleMessages.count else { return }
        let nextMsg = viewModel.visibleMessages[target]
        currentMessage = nextMsg
        onUpdateTitle(nextMsg.subject)
    }

    var body: some View {
        MessageDetailView(
            viewModel: viewModel,
            standaloneMessage: liveSyncedMessage,
            isStandaloneLoading: isLoadingBody,
            standaloneThreadMessages: threadMessages,
            standaloneCorrespondenceMessages: correspondenceMessages,
            standaloneCanGoPrev: canSelectPrevious,
            standaloneCanGoNext: canSelectNext,
            onStandalonePrev: { navigateAdjacent(offset: -1) },
            onStandaloneNext: { navigateAdjacent(offset: 1) },
            onSelectStandaloneMessage: { nextMsg in
                currentMessage = nextMsg
                onUpdateTitle(nextMsg.subject)
            },
            onCloseStandaloneWindow: onCloseWindow
        )
        .frame(
            minWidth: 740,
            idealWidth: 1000,
            maxWidth: .infinity,
            minHeight: 560,
            idealHeight: 780,
            maxHeight: .infinity
        )
        .preferredColorScheme(viewModel.appearance.colorScheme)
        .tint(viewModel.visualVibe.accentTint(for: effectiveColorScheme))
        .task(id: currentMessage.id) {
            let target = currentMessage
            if !target.isBodyLoaded {
                isLoadingBody = true
            }
            async let fullTask = viewModel.loadFullMessageForStandaloneWindow(target)
            async let historyTask = viewModel.fetchThreadAndCorrespondence(for: target)
            let (full, history) = await (fullTask, historyTask)
            if currentMessage.id == target.id {
                if let full {
                    currentMessage = full
                    onUpdateTitle(full.subject)
                }
                threadMessages = history.thread
                correspondenceMessages = history.correspondence
                isLoadingBody = false
            }
        }
    }
}
