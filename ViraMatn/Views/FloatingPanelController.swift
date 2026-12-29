import AppKit
import SwiftUI
import ViraMatnCore

public enum PanelPresentation: Sendable {
    case focused
    case passive
}

final class ViraMatnPanel: NSPanel {
    var onEscapePressed: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        onEscapePressed?()
    }
}

@MainActor
public final class FloatingPanelController {
    private var panel: ViraMatnPanel?
    private var localKeyMonitor: Any?
    private var globalClickMonitor: Any?
    private var globalKeyMonitor: Any?
    private var hideGeneration: Int = 0
    private var placement: CardPlacement?
    /// Used once the user drags the card, or when it opened without an anchor.
    private var fixedTopLeft: NSPoint?
    private var lastSetFrame: NSRect = .zero
    private var cardHeight: CGFloat = 200
    private let layout = CardLayoutState()
    private let viewModel: SessionViewModel

    public var onDidHide: (@MainActor () -> Void)?

    public init(viewModel: SessionViewModel) {
        self.viewModel = viewModel
    }

    public var isVisible: Bool {
        panel?.isVisible ?? false
    }

    public var isKeyWindow: Bool {
        panel?.isKeyWindow ?? false
    }

    public func focus() {
        guard let panel, panel.isVisible else { return }
        panel.makeKeyAndOrderFront(nil)
    }

    public func showCentered() {
        let visibleFrame = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame ?? Self.fallbackScreen
        prepare(maxHeight: min(EditorCardView.maxHeight, visibleFrame.height - CardPlacement.margin * 2))
        placement = nil
        fixedTopLeft = NSPoint(
            x: visibleFrame.midX - EditorCardView.width / 2,
            y: min(visibleFrame.maxY - CardPlacement.margin, visibleFrame.midY + layout.maxHeight / 2)
        )
        present(.focused)
    }

    public func show(near anchorRect: NSRect?, presentation: PanelPresentation = .focused) {
        let mouse = NSEvent.mouseLocation
        let anchor = anchorRect.flatMap { $0.isEmpty ? nil : $0 } ?? NSRect(x: mouse.x, y: mouse.y, width: 1, height: 1)
        let screen = NSScreen.screens.first { $0.frame.intersects(anchor) } ?? NSScreen.main ?? NSScreen.screens.first
        let isPersian = viewModel.originalText.isEmpty
            ? viewModel.settings.appLanguage == .persian
            : PersianNormalizer.containsPersian(viewModel.originalText)
        let chosen = CardPlacement.choose(
            anchor: anchor,
            visibleFrame: screen?.visibleFrame ?? Self.fallbackScreen,
            width: EditorCardView.width,
            maxHeight: EditorCardView.maxHeight,
            rightAligned: isPersian
        )
        prepare(maxHeight: chosen.maxHeight)
        placement = chosen
        fixedTopLeft = nil
        present(presentation)
    }

    /// Shows the card again where it last was, with the same content.
    public func reopen() {
        prepare(maxHeight: layout.maxHeight)
        present(.passive)
    }

    private static let fallbackScreen = NSRect(x: 0, y: 0, width: 1280, height: 800)

    private func prepare(maxHeight: CGFloat) {
        hideGeneration += 1
        ViraFontRegistry.registerBundledFontsIfNeeded()
        viewModel.panelPresentationID += 1
        layout.maxHeight = maxHeight
        let panel = ensurePanel()
        // Lays the card out now, so it opens at its real height instead of resizing on screen.
        panel.contentView?.layoutSubtreeIfNeeded()
    }

    private func targetFrame() -> NSRect {
        let height = min(cardHeight, layout.maxHeight)
        if let fixedTopLeft {
            return NSRect(x: fixedTopLeft.x, y: fixedTopLeft.y - height, width: EditorCardView.width, height: height)
        }
        return placement?.frame(height: height)
            ?? NSRect(x: 0, y: 0, width: EditorCardView.width, height: height)
    }

    private func setCardHeight(_ height: CGFloat) {
        guard abs(height - cardHeight) > 0.5 else { return }
        cardHeight = height
        guard let panel, panel.isVisible else { return }
        if panel.frame.origin != lastSetFrame.origin {
            // The user moved the card: keep it where they put it.
            fixedTopLeft = NSPoint(x: panel.frame.minX, y: panel.frame.maxY)
        }
        lastSetFrame = targetFrame()
        panel.setFrame(lastSetFrame, display: true)
        lastSetFrame = panel.frame
    }

    private func present(_ presentation: PanelPresentation) {
        let panel = ensurePanel()
        let finalFrame = targetFrame()
        lastSetFrame = finalFrame

        let presentPanel = {
            switch presentation {
            case .focused:
                panel.makeKeyAndOrderFront(nil)
            case .passive:
                panel.orderFrontRegardless()
            }
        }

        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            panel.setFrame(finalFrame, display: true)
            panel.alphaValue = 1
            presentPanel()
        } else {
            panel.setFrame(finalFrame, display: true)
            panel.alphaValue = 0
            presentPanel()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = Double(ViraDesignMotion.tactileMs) / 1000.0
                context.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                panel.animator().alphaValue = 1
            }
        }
        installMonitors()
    }

    public func hide(notifyObserver: Bool = true, animated: Bool = true) {
        removeMonitors()
        viewModel.cancelStreaming()
        if notifyObserver {
            onDidHide?()
        }
        hideGeneration += 1
        let expectedGen = hideGeneration
        guard let panel, panel.isVisible else { return }

        if !animated || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            panel.orderOut(nil)
            panel.alphaValue = 1
            return
        }

        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.14
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.hideGeneration == expectedGen else { return }
                self.panel?.orderOut(nil)
                self.panel?.alphaValue = 1
            }
        })
    }

    private func ensurePanel() -> ViraMatnPanel {
        if let existing = panel {
            return existing
        }

        let styleMask: NSWindow.StyleMask = [
            .nonactivatingPanel,
            .titled,
            .fullSizeContentView
        ]
        let created = ViraMatnPanel(
            contentRect: NSRect(x: 0, y: 0, width: EditorCardView.width, height: cardHeight),
            styleMask: styleMask,
            backing: .buffered,
            defer: false
        )
        created.isFloatingPanel = true
        created.level = .floating
        created.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        created.titleVisibility = .hidden
        created.titlebarAppearsTransparent = true
        created.standardWindowButton(.closeButton)?.isHidden = true
        created.standardWindowButton(.miniaturizeButton)?.isHidden = true
        created.standardWindowButton(.zoomButton)?.isHidden = true
        created.isMovableByWindowBackground = true
        created.backgroundColor = .clear
        created.isOpaque = false
        created.hasShadow = true
        created.hidesOnDeactivate = false
        created.animationBehavior = .none
        created.onEscapePressed = { [weak self] in
            self?.hide()
        }

        let rootView = EditorCardView(viewModel: viewModel, layout: layout) { [weak self] height in
            self?.setCardHeight(height)
        }
        let hostingView = NSHostingView(rootView: rootView)
        hostingView.sizingOptions = []
        created.contentView = hostingView

        self.panel = created
        return created
    }

    private func installMonitors() {
        removeMonitors()

        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, let panel = self.panel, panel.isVisible, panel.isKeyWindow else {
                return event
            }
            if self.handleLocalKeyEvent(event, in: panel) {
                return nil
            }
            return event
        }

        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, let panel = self.panel, panel.isVisible else { return }
                let clickPoint = NSEvent.mouseLocation
                let insideChild = (panel.childWindows ?? []).contains { $0.isVisible && $0.frame.contains(clickPoint) }
                if !panel.frame.contains(clickPoint) && !insideChild {
                    self.hide()
                }
            }
        }

        globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            let isChord = flags.contains(.command) || flags.contains(.control) || flags.contains(.option)
            Task { @MainActor [weak self] in
                guard let self, let panel = self.panel, panel.isVisible, !panel.isKeyWindow, !isChord else {
                    return
                }
                self.hide()
            }
        }
    }

    private func removeMonitors() {
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
        if let globalClickMonitor {
            NSEvent.removeMonitor(globalClickMonitor)
            self.globalClickMonitor = nil
        }
        if let globalKeyMonitor {
            NSEvent.removeMonitor(globalKeyMonitor)
            self.globalKeyMonitor = nil
        }
    }

    private func handleLocalKeyEvent(_ event: NSEvent, in panel: NSPanel) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)

        if event.keyCode == 53 {
            let hasVisibleChildPopover = (panel.childWindows ?? []).contains { $0.isVisible }
            if hasVisibleChildPopover {
                return false
            }
            if viewModel.isPromptBarOpen {
                viewModel.isPromptBarOpen = false
                return true
            }
            hide()
            return true
        }

        if flags == .command {
            if event.keyCode == 37 { // Physical L key (works on Persian & English layouts)
                viewModel.focusPromptBar()
                return true
            }
        }

        if flags.isEmpty && viewModel.isPromptFieldFocused {
            if event.keyCode == 126 { // Up arrow
                viewModel.recallPreviousPrompt()
                return true
            }
            if event.keyCode == 125 { // Down arrow
                viewModel.recallNextPrompt()
                return true
            }
        }

        if flags == .command, let action = CardShortcut(keyCode: event.keyCode) {
            switch action {
            case .tone(let tone):
                viewModel.selectTone(tone)
            case .regenerate:
                viewModel.regenerate()
            case .nextView:
                guard !viewModel.isScratchpadMode else { return true }
                viewModel.viewMode = switch viewModel.viewMode {
                case .diff: .clean
                case .clean: .overview
                case .overview: .diff
                }
            case .copy:
                if let textView = panel.firstResponder as? NSTextView, textView.selectedRange().length > 0 {
                    return false
                }
                viewModel.copyActiveResult()
            }
            return true
        }

        if event.keyCode == 36 || event.keyCode == 76 {
            if flags.contains(.command) {
                viewModel.acceptAndReplace()
                return true
            }
            let isEditingText = (panel.firstResponder as? NSTextView)?.isEditable == true
            if flags.isEmpty && !isEditingText && !viewModel.isScratchpadMode {
                viewModel.acceptAndReplace()
                return true
            }
        }

        return false
    }
}
