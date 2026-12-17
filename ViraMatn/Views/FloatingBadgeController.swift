import AppKit
import Observation
import SwiftUI
import ViraMatnCore

@Observable
@MainActor
public final class FloatingBadgeState {
    public var fixCount: Int = 0
    public var isHovered: Bool = false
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
    let onHoverChanged: (Bool) -> Void
    let onActivate: () -> Void

    var body: some View {
        Button {
            onActivate()
        } label: {
            HStack(spacing: 6) {
                ViraMark(size: 20)

                if state.fixCount > 0 {
                    Text(L10n.formatNumber(state.fixCount, for: state.language))
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5.5)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(ViraColors.brandPrimary))
                        .contentTransition(.numericText())
                }

                Image(systemName: "chevron.up")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(state.isHovered ? ViraColors.brandPrimary : Color.secondary)
                    .offset(y: state.isHovered ? -1.5 : 0)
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
            .scaleEffect(state.isHovered ? 1.07 : 1.0)
            .animation(reduceMotion ? nil : ViraMotion.tactilePress, value: state.isHovered)
        }
        .buttonStyle(.plain)
        .padding(4)
        .onHover { inside in
            state.isHovered = inside
            onHoverChanged(inside)
        }
    }
}

@MainActor
public final class FloatingBadgeController {
    private var panel: FloatingBadgePanel?
    private let state = FloatingBadgeState()
    private var hoverDwellTask: Task<Void, Never>?
    private var hideGeneration: Int = 0
    private var lastAnchorRect: NSRect = .zero

    public var onActivate: (@MainActor (NSRect, PanelPresentation) -> Void)?

    public init() {}

    public var isVisible: Bool {
        panel?.isVisible ?? false
    }

    public var currentFrame: NSRect? {
        guard let panel, panel.isVisible else { return nil }
        return panel.frame
    }

    public func show(anchoredTo targetRect: NSRect, fixCount: Int, language: AppLanguage) {
        hideGeneration += 1
        ViraFontRegistry.registerBundledFontsIfNeeded()

        state.fixCount = fixCount
        state.language = language
        lastAnchorRect = targetRect

        let badgePanel = ensurePanel()
        let desiredSize = badgePanel.contentView?.fittingSize ?? NSSize(width: 78, height: 40)
        let targetOrigin = computedOrigin(for: targetRect, badgeSize: desiredSize)
        let finalFrame = NSRect(origin: targetOrigin, size: desiredSize)

        if !badgePanel.isVisible {
            badgePanel.setFrame(finalFrame, display: true)
            badgePanel.alphaValue = 0
            badgePanel.orderFrontRegardless()
            if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                badgePanel.alphaValue = 1
            } else {
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = Double(ViraDesignMotion.tactileMs) / 1000.0
                    context.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                    badgePanel.animator().alphaValue = 1
                }
            }
        } else if badgePanel.frame != finalFrame {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = Double(ViraDesignMotion.tactileMs) / 1000.0
                context.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                badgePanel.animator().setFrame(finalFrame, display: true)
            }
        }
    }

    public func hide() {
        hoverDwellTask?.cancel()
        hoverDwellTask = nil
        state.isHovered = false

        guard let badgePanel = panel, badgePanel.isVisible else { return }

        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            badgePanel.orderOut(nil)
            return
        }

        hideGeneration += 1
        let expected = hideGeneration
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.12
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
            badgePanel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.hideGeneration == expected else { return }
                self.panel?.orderOut(nil)
                self.panel?.alphaValue = 1
            }
        })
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
            onHoverChanged: { [weak self] hovered in
                self?.handleHoverChange(hovered)
            },
            onActivate: { [weak self] in
                self?.triggerActivation(.focused)
            }
        )

        let hosting = NSHostingView(rootView: badgeView)
        hosting.translatesAutoresizingMaskIntoConstraints = false
        created.contentView = hosting
        created.setContentSize(hosting.fittingSize)

        self.panel = created
        return created
    }

    private func handleHoverChange(_ hovered: Bool) {
        hoverDwellTask?.cancel()
        hoverDwellTask = nil

        guard hovered else { return }
        hoverDwellTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled, let self, self.state.isHovered else { return }
            self.triggerActivation(.passive)
        }
    }

    private func triggerActivation(_ presentation: PanelPresentation) {
        hoverDwellTask?.cancel()
        hoverDwellTask = nil
        let anchor = panel?.frame ?? lastAnchorRect
        onActivate?(anchor, presentation)
    }

    private func computedOrigin(for targetRect: NSRect, badgeSize: NSSize) -> NSPoint {
        let screen = NSScreen.screens.first(where: { $0.frame.intersects(targetRect) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
        let visibleFrame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        let margin: CGFloat = 10

        let intersected = targetRect.intersection(visibleFrame)
        let box = intersected.isNull || intersected.isEmpty ? targetRect : intersected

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
