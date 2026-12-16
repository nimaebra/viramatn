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
    private let viewModel: SessionViewModel

    public var onDidHide: (@MainActor () -> Void)?

    private let panelSize = NSSize(width: 660, height: 585)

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

    public func showNearCursor() {
        show(near: nil, presentation: .focused)
    }

    public func showCentered(presentation: PanelPresentation = .focused) {
        let screen = NSScreen.main ?? NSScreen.screens.first
        let visibleFrame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        let centerRect = NSRect(
            x: visibleFrame.midX - panelSize.width / 2,
            y: visibleFrame.midY - panelSize.height / 2,
            width: panelSize.width,
            height: panelSize.height
        )
        show(near: nil, overrideFrame: centerRect, presentation: presentation)
    }

    public func show(
        near anchorRect: NSRect? = nil,
        overrideFrame: NSRect? = nil,
        presentation: PanelPresentation = .focused
    ) {
        hideGeneration += 1
        ViraFontRegistry.registerBundledFontsIfNeeded()
        viewModel.panelPresentationID += 1
        let panel = ensurePanel()
        let finalFrame = overrideFrame ?? computedFrame(near: anchorRect)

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
            let startFrame = NSRect(
                x: finalFrame.origin.x,
                y: finalFrame.origin.y - 10,
                width: finalFrame.width,
                height: finalFrame.height
            )
            panel.setFrame(startFrame, display: true)
            panel.alphaValue = 0
            presentPanel()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.20
                context.timingFunction = CAMediaTimingFunction(controlPoints: 0.16, 1.0, 0.3, 1.0)
                panel.animator().alphaValue = 1
                panel.animator().setFrame(finalFrame, display: true)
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
            context.duration = 0.11
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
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
            contentRect: NSRect(origin: .zero, size: panelSize),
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

        let rootView = EditorPopoverView(viewModel: viewModel)
        let hostingView = NSHostingView(rootView: rootView)
        hostingView.translatesAutoresizingMaskIntoConstraints = false
        created.contentView = hostingView

        self.panel = created
        return created
    }

    private func computedFrame(near anchorRect: NSRect?) -> NSRect {
        let width = panelSize.width
        let height = panelSize.height
        let margin: CGFloat = 16

        if let anchorRect, !anchorRect.isEmpty {
            let targetScreen = NSScreen.screens.first(where: { $0.frame.intersects(anchorRect) })
                ?? NSScreen.main
                ?? NSScreen.screens.first
            let visibleFrame = targetScreen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)

            let originX = anchorRect.midX - width / 2
            let originY: CGFloat
            if anchorRect.minY - height - 12 >= visibleFrame.minY + margin {
                originY = anchorRect.minY - height - 12
            } else if anchorRect.maxY + 12 + height <= visibleFrame.maxY - margin {
                originY = anchorRect.maxY + 12
            } else {
                originY = visibleFrame.midY - height / 2
            }

            let clampedX = min(max(originX, visibleFrame.minX + margin), visibleFrame.maxX - width - margin)
            let clampedY = min(max(originY, visibleFrame.minY + margin), visibleFrame.maxY - height - margin)
            return NSRect(x: clampedX, y: clampedY, width: width, height: height)
        }

        let mouse = NSEvent.mouseLocation
        let targetScreen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main ?? NSScreen.screens.first
        let visibleFrame = targetScreen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)

        var originX: CGFloat
        var originY: CGFloat

        if mouse == .zero {
            originX = visibleFrame.midX - width / 2
            originY = visibleFrame.midY - height / 2
        } else {
            originX = mouse.x - width / 2
            if mouse.y - height - 22 >= visibleFrame.minY + margin {
                originY = mouse.y - height - 22
            } else {
                originY = mouse.y + 22
            }
        }

        let clampedX = min(max(originX, visibleFrame.minX + margin), visibleFrame.maxX - width - margin)
        let clampedY = min(max(originY, visibleFrame.minY + margin), visibleFrame.maxY - height - margin)

        return NSRect(x: clampedX, y: clampedY, width: width, height: height)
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

        if flags == .command, let chars = event.charactersIgnoringModifiers {
            switch chars {
            case "1":
                withAnimation(ViraMotion.snappySpring) {
                    viewModel.selectTone(.colloquial)
                }
                return true
            case "2":
                withAnimation(ViraMotion.snappySpring) {
                    viewModel.selectTone(.friendly)
                }
                return true
            case "3":
                withAnimation(ViraMotion.snappySpring) {
                    viewModel.selectTone(.formal)
                }
                return true
            case "4":
                withAnimation(ViraMotion.snappySpring) {
                    viewModel.selectTone(.administrative)
                }
                return true
            case "r", "R":
                viewModel.runAIRefinement()
                return true
            case "d", "D":
                if !viewModel.isScratchpadMode {
                    withAnimation(ViraMotion.snappySpring) {
                        switch viewModel.viewMode {
                        case .overview: viewModel.viewMode = .diff
                        case .diff: viewModel.viewMode = .clean
                        case .clean: viewModel.viewMode = .overview
                        }
                    }
                }
                return true
            case "c", "C":
                if let textView = panel.firstResponder as? NSTextView, textView.selectedRange().length > 0 {
                    return false
                }
                viewModel.copyActiveResult()
                return true
            default:
                break
            }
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
