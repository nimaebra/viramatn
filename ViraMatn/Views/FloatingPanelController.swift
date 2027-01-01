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
    private var isClosing = false
    private var placement: CardPlacement?
    /// Used once the user drags the card, or when it opened without an anchor.
    private var fixedTopLeft: NSPoint?
    private var lastOrigin: NSPoint?
    /// 0 is closed, 1 is fully open.
    private var presence = SpringTrack(0, spring: ViraMotion.openPanel)
    private var height = SpringTrack(200, spring: ViraMotion.resizePanel)
    private lazy var ticker = FrameTicker { [weak self] in self?.advance($0) }
    private let layout = CardLayoutState()
    private let viewModel: SessionViewModel

    /// Where the text of the open card is, when it is known.
    public private(set) var lastAnchor: NSRect?

    public var onDidHide: (@MainActor () -> Void)?

    public init(viewModel: SessionViewModel) {
        self.viewModel = viewModel
    }

    public var isVisible: Bool {
        !isClosing && (panel?.isVisible ?? false)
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
        lastAnchor = nil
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
        lastAnchor = anchorRect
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
        ViraFontRegistry.registerBundledFontsIfNeeded()
        viewModel.panelPresentationID += 1
        layout.maxHeight = maxHeight
        let panel = ensurePanel()
        // Measure the new content now, so the card opens at its real height.
        panel.contentView?.layoutSubtreeIfNeeded()
        if let measured = layout.measuredHeight { height.snap(to: measured) }
    }

    /// How far the card starts from its final place, on the side of its text.
    private static let lift: CGFloat = 8
    /// How much of its height the card starts with. It unfolds from the edge next to the text.
    private static let foldedShare: CGFloat = 0.84

    private func currentFrame() -> NSRect {
        let reveal = reduceMotion ? 1 : presence.value
        let full = min(height.value, layout.maxHeight)
        let shown = full * (Self.foldedShare + (1 - Self.foldedShare) * reveal)
        let width = EditorCardView.width
        if let fixedTopLeft {
            return NSRect(x: fixedTopLeft.x, y: fixedTopLeft.y - shown, width: width, height: shown)
        }
        guard let placement else { return NSRect(x: 0, y: 0, width: width, height: shown) }
        let offset = Self.lift * (1 - reveal) * (placement.side == .above ? -1 : 1)
        return placement.frame(height: shown).offsetBy(dx: 0, dy: offset)
    }

    private var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    private func setCardHeight(_ newHeight: CGFloat) {
        // While an answer streams in, the card only grows: it starts shorter than the text it replaces.
        let wanted = viewModel.isStreaming ? max(newHeight, height.target) : newHeight
        guard abs(wanted - height.target) > 0.5 else { return }
        height.target = wanted
        guard let panel, panel.isVisible, !reduceMotion, presence.value > 0.05 else {
            height.snap(to: wanted)
            if let panel, panel.isVisible { applyFrame(to: panel) }
            return
        }
        ticker.start(on: panel.screen)
    }

    private func applyFrame(to panel: NSPanel) {
        if let lastOrigin, panel.frame.origin != lastOrigin {
            // The user moved the card: keep it where they put it.
            placement = nil
            fixedTopLeft = NSPoint(x: panel.frame.minX, y: panel.frame.maxY)
        }
        panel.setFrame(currentFrame(), display: true)
        lastOrigin = panel.frame.origin
    }

    private func advance(_ seconds: Double) {
        guard let panel else { return ticker.stop() }
        height.step(seconds)
        presence.step(seconds)
        panel.alphaValue = min(1, max(0, presence.value * 1.25))
        if isClosing, presence.value < 0.03 {
            finishClosing()
            return
        }
        applyFrame(to: panel)
        if height.isSettled, presence.isSettled { ticker.stop() }
    }

    private func finishClosing() {
        ticker.stop()
        isClosing = false
        presence.snap(to: 0)
        height.snap(to: height.target)
        lastOrigin = nil
        panel?.orderOut(nil)
    }

    private func present(_ presentation: PanelPresentation) {
        let panel = ensurePanel()
        // Reopening while the card is closing carries on from what is on screen.
        if !isClosing { presence.snap(to: 0) }
        isClosing = false
        panel.ignoresMouseEvents = false
        presence.target = 1
        presence.spring = reduceMotion ? ViraMotion.closePanel : ViraMotion.openPanel
        lastOrigin = nil
        panel.alphaValue = min(1, presence.value)
        applyFrame(to: panel)

        switch presentation {
        case .focused:
            panel.makeKeyAndOrderFront(nil)
        case .passive:
            panel.orderFrontRegardless()
        }
        ticker.start(on: panel.screen)
        installMonitors()
    }

    public func hide(notifyObserver: Bool = true, animated: Bool = true) {
        removeMonitors()
        viewModel.cancelStreaming()
        if notifyObserver {
            onDidHide?()
        }
        guard let panel, panel.isVisible else { return }
        guard animated else { return finishClosing() }
        isClosing = true
        presence.spring = ViraMotion.closePanel
        presence.target = 0
        panel.ignoresMouseEvents = true
        ticker.start(on: panel.screen)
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
            contentRect: NSRect(x: 0, y: 0, width: EditorCardView.width, height: height.value),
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
