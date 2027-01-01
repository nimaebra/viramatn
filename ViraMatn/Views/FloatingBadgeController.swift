import AppKit
import Observation
import SwiftUI
import ViraMatnCore

@Observable
@MainActor
public final class FloatingBadgeState {
    public var fixCount: Int = 0
    public var isHovered: Bool = false
    /// Drives the pop in and out; the window itself never resizes for it.
    public var isShown: Bool = false
    /// Shows a tick instead of the mark, right after a replacement.
    public var isDone: Bool = false
    public var language: AppLanguage = .persian

    public init() {}
}

final class FloatingBadgePanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private struct FloatingBadgeView: View {
    @Bindable var state: FloatingBadgeState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let onActivate: () -> Void

    var body: some View {
        Button {
            onActivate()
        } label: {
            HStack(spacing: 6) {
                if state.isDone {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, ViraColors.brandSolid)
                        .frame(width: 20, height: 20)
                } else {
                    ViraMark(size: 20)
                }

                if !state.isDone, state.fixCount > 0 {
                    Text(L10n.formatNumber(state.fixCount, for: state.language))
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5.5)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(ViraColors.brandPrimary))
                        .contentTransition(.numericText())
                }

            }
            .padding(.horizontal, 7)
            .padding(.vertical, 5)
            .background(
                ZStack {
                    VisualEffectBackground(material: .hudWindow, blendingMode: .behindWindow)
                    Capsule().fill(ViraColors.brandPrimary.opacity(state.isHovered ? 0.14 : 0.04))
                }
                .clipShape(Capsule())
            )
            .overlay(
                Capsule()
                    .strokeBorder(
                        state.isHovered ? ViraColors.brandPrimary.opacity(0.65) : ViraColors.hairlineBorder,
                        lineWidth: state.isHovered ? 1.2 : 0.9
                    )
            )
            .shadow(color: Color.black.opacity(state.isHovered ? 0.24 : 0.15), radius: state.isHovered ? 8 : 5, x: 0, y: 2)
            .scaleEffect(state.isShown || reduceMotion ? (state.isHovered ? 1.07 : 1.0) : 0.6)
            .opacity(state.isShown ? 1 : 0)
            .animation(state.isShown ? ViraMotion.snappySpring : ViraMotion.exitSpring, value: state.isShown)
            .animation(reduceMotion ? nil : ViraMotion.tactilePress, value: state.isHovered)
        }
        .buttonStyle(ViraPressStyle())
        .accessibilityLabel(L10n.openCardAction(state.language))
        .help(L10n.openCardAction(state.language))
        .padding(4)
        .onHover { inside in
            state.isHovered = inside
        }
    }
}

@MainActor
public final class FloatingBadgeController {
    private var panel: FloatingBadgePanel?
    private let state = FloatingBadgeState()
    private var hideGeneration: Int = 0
    /// False as soon as hiding starts, while the button is still fading.
    private var wantsVisible = false
    private var lastAnchorRect: NSRect = .zero

    public enum Placement: Sendable {
        /// Outside the bottom-left corner of a text field.
        case field
        /// Just under the end of a selection.
        case selection
    }

    public var onActivate: (@MainActor (NSRect) -> Void)?

    public init() {}

    public var isVisible: Bool {
        wantsVisible && (panel?.isVisible ?? false)
    }

    public var currentFrame: NSRect? {
        guard let panel, isVisible else { return nil }
        return panel.frame
    }

    public func show(
        anchoredTo targetRect: NSRect,
        placement: Placement,
        fixCount: Int,
        language: AppLanguage,
        isDone: Bool = false
    ) {
        hideGeneration += 1
        ViraFontRegistry.registerBundledFontsIfNeeded()

        wantsVisible = true
        state.isDone = isDone
        state.fixCount = fixCount
        state.language = language
        lastAnchorRect = targetRect

        let badgePanel = ensurePanel()
        badgePanel.ignoresMouseEvents = isDone
        let desiredSize = badgePanel.contentView?.fittingSize ?? NSSize(width: 78, height: 40)
        let targetOrigin = computedOrigin(for: targetRect, placement: placement, badgeSize: desiredSize)
        let finalFrame = NSRect(origin: targetOrigin, size: desiredSize)

        if !badgePanel.isVisible {
            badgePanel.setFrame(finalFrame, display: true)
            badgePanel.orderFrontRegardless()
        } else if badgePanel.frame != finalFrame {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = state.isShown && !reduceMotion ? 0.22 : 0
                context.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                badgePanel.animator().setFrame(finalFrame, display: true)
            }
        }
        // The window has to be on screen first, or there is nothing to animate from.
        DispatchQueue.main.async { [state, hideGeneration] in
            if hideGeneration == self.hideGeneration { state.isShown = true }
        }
    }

    /// Confirms a replacement where the text is, without holding anything up.
    public func showDone(near anchor: NSRect, language: AppLanguage) {
        show(anchoredTo: anchor, placement: .selection, fixCount: 0, language: language, isDone: true)
        let shown = hideGeneration
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(750))
            guard let self, self.hideGeneration == shown else { return }
            self.hide()
        }
    }

    private var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    public func hide() {
        state.isHovered = false
        guard let badgePanel = panel, badgePanel.isVisible, wantsVisible else { return }
        wantsVisible = false
        hideGeneration += 1
        let expected = hideGeneration
        state.isShown = false
        badgePanel.ignoresMouseEvents = true
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(Int(ViraDesignMotion.exitResponse * 1000)))
            guard let self, self.hideGeneration == expected else { return }
            self.panel?.orderOut(nil)
        }
    }

    private func ensurePanel() -> FloatingBadgePanel {
        if let existing = panel {
            return existing
        }

        let created = FloatingBadgePanel(
            contentRect: NSRect(x: 0, y: 0, width: 84, height: 40),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        created.isFloatingPanel = true
        created.level = .floating
        created.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        created.backgroundColor = .clear
        created.isOpaque = false
        created.hasShadow = false
        created.hidesOnDeactivate = false
        created.ignoresMouseEvents = false

        let badgeView = FloatingBadgeView(
            state: state,
            onActivate: { [weak self] in
                guard let self else { return }
                self.onActivate?(self.panel?.frame ?? self.lastAnchorRect)
            }
        )

        let hosting = NSHostingView(rootView: badgeView)
        hosting.translatesAutoresizingMaskIntoConstraints = false
        created.contentView = hosting
        created.setContentSize(hosting.fittingSize)

        self.panel = created
        return created
    }

    private func computedOrigin(for targetRect: NSRect, placement: Placement, badgeSize: NSSize) -> NSPoint {
        let screen = NSScreen.screens.first(where: { $0.frame.intersects(targetRect) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
        let visibleFrame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        let margin: CGFloat = 10

        let intersected = targetRect.intersection(visibleFrame)
        let box = intersected.isNull || intersected.isEmpty ? targetRect : intersected

        if placement == .selection {
            let below = box.minY - badgeSize.height - 2
            let point = NSPoint(
                x: box.minX - 4,
                y: below >= visibleFrame.minY + margin ? below : box.maxY + 2
            )
            return NSPoint(
                x: min(max(point.x, visibleFrame.minX + margin), visibleFrame.maxX - badgeSize.width - margin),
                y: min(point.y, visibleFrame.maxY - badgeSize.height - margin)
            )
        }

        // Prefer tucking neatly outside the bottom-left edge of the visible text box; fall back to inside bottom-left
        var x = box.minX - badgeSize.width - 4
        if x < visibleFrame.minX + margin {
            x = box.minX + 6
        }
        var y = box.minY + 4

        x = min(max(x, visibleFrame.minX + margin), visibleFrame.maxX - badgeSize.width - margin)
        y = min(max(y, visibleFrame.minY + margin), visibleFrame.maxY - badgeSize.height - margin)
        return NSPoint(x: x, y: y)
    }
}
