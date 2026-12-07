import SwiftUI
import AppKit
import UniMailCore

/// Manages independent, non-blocking macOS email reader windows (Foxmail-style double-click to open),
/// with full window sizing, independent thread/correspondence switching, and live flag sync.
@MainActor
final class MessageReaderWindowManager: NSObject, NSWindowDelegate {
    static let shared = MessageReaderWindowManager()

    private var windows: [UUID: NSWindow] = [:]
    private var displayedMessageIds: [UUID: String] = [:]
    private var navigateHandlers: [UUID: @MainActor (Int) -> Void] = [:]
    private var hiddenForLockWindowIds: Set<UUID> = []
    private var cascadeOffset: CGFloat = 0

    var hasOpenWindows: Bool { !windows.isEmpty }

    var isKeyWindowStandalone: Bool {
        guard let rawId = NSApp.keyWindow?.identifier?.rawValue,
              let uuid = UUID(uuidString: rawId) else {
            return false
        }
        return windows[uuid] != nil
    }

    @discardableResult
    func navigateKeyWindow(offset: Int) -> Bool {
        guard let rawId = NSApp.keyWindow?.identifier?.rawValue,
              let uuid = UUID(uuidString: rawId),
              let handler = navigateHandlers[uuid] else {
            return false
        }
        handler(offset)
        return true
    }

    func open(message: MailMessage, viewModel: MailViewModel) {
        guard !viewModel.isLocked else { return }

        // Look up any existing window currently displaying this message ID (even after Prev/Next navigation)
        if let existingId = displayedMessageIds.first(where: { $0.value == message.id })?.key,
           let existingWindow = windows[existingId] {
            existingWindow.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let windowId = UUID()
        let targetSize = NSSize(width: 1000, height: 780)

        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: targetSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )

        let contentView = StandaloneMessageWindowView(
            windowId: windowId,
            initialMessage: message,
            viewModel: viewModel,
            onUpdateTitle: { [weak window] newTitle in
                let trimmed = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                window?.title = trimmed.isEmpty ? L("（无主题）") : trimmed
            },
            onUpdateCurrentMessageId: { [weak self] newMessageId in
                self?.displayedMessageIds[windowId] = newMessageId
            },
            onRegisterNavigate: { [weak self] handler in
                self?.navigateHandlers[windowId] = handler
            },
            onCloseWindow: { [weak self] in
                self?.close(windowId: windowId)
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
        window.identifier = NSUserInterfaceItemIdentifier(windowId.uuidString)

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

        windows[windowId] = window
        displayedMessageIds[windowId] = message.id
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func close(windowId: UUID) {
        displayedMessageIds.removeValue(forKey: windowId)
        navigateHandlers.removeValue(forKey: windowId)
        hiddenForLockWindowIds.remove(windowId)
        if let window = windows.removeValue(forKey: windowId) {
            window.delegate = nil
            window.close()
        }
    }

    func setPrivacyLocked(_ locked: Bool) {
        if locked {
            for (id, window) in windows where window.isVisible {
                hiddenForLockWindowIds.insert(id)
                window.orderOut(nil)
            }
        } else {
            let toRestore = hiddenForLockWindowIds
            hiddenForLockWindowIds.removeAll()
            for id in toRestore {
                windows[id]?.orderFront(nil)
            }
        }
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow,
              let rawId = window.identifier?.rawValue,
              let uuid = UUID(uuidString: rawId) else {
            return
        }
        windows.removeValue(forKey: uuid)
        displayedMessageIds.removeValue(forKey: uuid)
        navigateHandlers.removeValue(forKey: uuid)
        hiddenForLockWindowIds.remove(uuid)
    }
}

private struct StandaloneMessageWindowView: View {
    let windowId: UUID
    @Bindable var viewModel: MailViewModel
    let onUpdateTitle: @MainActor (String) -> Void
    let onUpdateCurrentMessageId: @MainActor (String) -> Void
    let onRegisterNavigate: @MainActor (@escaping @MainActor (Int) -> Void) -> Void
    let onCloseWindow: @MainActor () -> Void

    @Environment(\.colorScheme) private var systemColorScheme
    @State private var currentMessage: MailMessage
    @State private var isLoadingBody: Bool = false
    @State private var threadMessages: [MailMessage] = []
    @State private var correspondenceMessages: [MailMessage] = []

    init(
        windowId: UUID,
        initialMessage: MailMessage,
        viewModel: MailViewModel,
        onUpdateTitle: @MainActor @escaping (String) -> Void,
        onUpdateCurrentMessageId: @MainActor @escaping (String) -> Void,
        onRegisterNavigate: @MainActor @escaping (@escaping @MainActor (Int) -> Void) -> Void,
        onCloseWindow: @MainActor @escaping () -> Void
    ) {
        self.windowId = windowId
        self.viewModel = viewModel
        self.onUpdateTitle = onUpdateTitle
        self.onUpdateCurrentMessageId = onUpdateCurrentMessageId
        self.onRegisterNavigate = onRegisterNavigate
        self.onCloseWindow = onCloseWindow
        self._currentMessage = State(initialValue: initialMessage)
    }

    private var effectiveColorScheme: ColorScheme {
        viewModel.appearance.colorScheme ?? systemColorScheme
    }

    /// Keeps flags (read, star, label, snooze, note, readReceiptSent) live-synced with viewModel edits,
    /// even after the main window switches to a different folder.
    private var liveSyncedMessage: MailMessage {
        var msg = currentMessage
        if let detail = viewModel.selectedMessageDetail, detail.id == msg.id {
            msg.isRead = detail.isRead
            msg.isStarred = detail.isStarred
            msg.colorLabel = detail.colorLabel
            msg.snoozeUntil = detail.snoozeUntil
            msg.privateNote = detail.privateNote
            msg.readReceiptSent = detail.readReceiptSent
            if !msg.isBodyLoaded && detail.isBodyLoaded {
                msg = detail
            }
        } else if let listRow = viewModel.messages.first(where: { $0.id == msg.id }) {
            msg.isRead = listRow.isRead
            msg.isStarred = listRow.isStarred
            msg.colorLabel = listRow.colorLabel
            msg.snoozeUntil = listRow.snoozeUntil
            msg.privateNote = listRow.privateNote
            msg.readReceiptSent = listRow.readReceiptSent
        } else if let patch = viewModel.messageMutationPatches[msg.id] {
            if let isRead = patch.isRead { msg.isRead = isRead }
            if let isStarred = patch.isStarred { msg.isStarred = isStarred }
            if let colorLabel = patch.colorLabel { msg.colorLabel = colorLabel }
            if let snoozeUntil = patch.snoozeUntil { msg.snoozeUntil = snoozeUntil }
            if let privateNote = patch.privateNote { msg.privateNote = privateNote }
            if let readReceiptSent = patch.readReceiptSent { msg.readReceiptSent = readReceiptSent }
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
        onUpdateCurrentMessageId(nextMsg.id)
        onUpdateTitle(nextMsg.subject)
    }

    var body: some View {
        MessageDetailView(
            viewModel: viewModel,
            standaloneWindowId: windowId,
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
                onUpdateCurrentMessageId(nextMsg.id)
                onUpdateTitle(nextMsg.subject)
            },
            onCloseStandaloneWindow: onCloseWindow
        )
        .overlay {
            if viewModel.isLocked {
                Rectangle().fill(.ultraThinMaterial)
            }
        }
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
        .onAppear {
            onUpdateCurrentMessageId(currentMessage.id)
            onRegisterNavigate { offset in
                navigateAdjacent(offset: offset)
            }
        }
        .task(id: currentMessage.id) {
            let target = currentMessage
            onUpdateCurrentMessageId(target.id)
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
