import AppKit
import ApplicationServices
import Foundation
import ViraMatnCore

public struct ActiveTextContext {
    public let text: String
    public let isSelection: Bool
    public let anchorRect: NSRect
    public let sourceApp: NSRunningApplication
    public let focusedElement: AXUIElement
}

@MainActor
public final class TextContextMonitor {
    private static let textInputRoles: Set<String> = [
        kAXTextFieldRole as String,
        kAXTextAreaRole as String,
        kAXComboBoxRole as String
    ]
    // Only trusted when the browser engine itself reports the element as an editable root via AXEditableAncestor
    private static let editableHostRoles: Set<String> = textInputRoles.union(["AXGroup", "AXWebArea"])
    private static let containerStopRoles: Set<String> = ["AXWebArea", "AXWindow", "AXApplication"]

    private let settings: AppSettings
    private let isPopoverOpen: () -> Bool

    private var pollingTask: Task<Void, Never>?
    private var mouseMonitor: Any?
    private var isMouseDragging: Bool = false
    private var suppressedSelectionSignature: String?
    private var suppressedUntilDate: Date = .distantPast
    private var lastObservedSelection: String = ""
    private var pendingSelection: (signature: String, firstSeen: Date)?
    private var lastEmittedFieldSignature: String?
    private var emittedSelectionSignature: String?

    public private(set) var latestTypingContext: ActiveTextContext?

    public private(set) var latestSelectionContext: ActiveTextContext?

    /// Called once when a Persian selection settles, and with nil when it goes away.
    public var onPersianSelectionChanged: ((ActiveTextContext?) -> Void)?
    public var onPersianTypingFieldUpdated: ((ActiveTextContext?) -> Void)?

    public init(settings: AppSettings, isPopoverOpen: @escaping () -> Bool) {
        self.settings = settings
        self.isPopoverOpen = isPopoverOpen
    }

    public func start() {
        guard pollingTask == nil else { return }

        // Applies to every call this process makes, so a hung app cannot freeze ours.
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.5)

        mouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp]) { [weak self] event in
            let eventType = event.type
            Task { @MainActor [weak self] in
                guard let self else { return }
                if eventType == .leftMouseDown {
                    self.isMouseDragging = true
                } else if eventType == .leftMouseUp {
                    self.isMouseDragging = false
                    // Run an immediate check shortly after mouse drag/click finishes
                    Task { @MainActor [weak self] in
                        try? await Task.sleep(for: .milliseconds(150))
                        self?.pollOnce()
                    }
                }
            }
        }

        pollingTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.pollInterval())
                guard !Task.isCancelled else { break }
                self?.pollOnce()
            }
        }
    }

    /// Nothing on screen changes without input, so polling slows down when the user is idle.
    private static func pollInterval() -> Duration {
        let anyInput = CGEventType(rawValue: ~0)!
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
        return idle > 4 ? .milliseconds(1500) : .milliseconds(300)
    }

    public func stop() {
        pollingTask?.cancel()
        pollingTask = nil
        if let mouseMonitor {
            NSEvent.removeMonitor(mouseMonitor)
            self.mouseMonitor = nil
        }
        clearTypingField()
    }

    public func suppressCurrentSelection() {
        if !lastObservedSelection.isEmpty {
            suppressedSelectionSignature = lastObservedSelection
        }
    }

    public func pauseBriefly(milliseconds: Int = 650) {
        suppressedUntilDate = Date().addingTimeInterval(Double(milliseconds) / 1000.0)
        suppressCurrentSelection()
        clearSelection()
        clearTypingField()
    }

    private func clearSelection() {
        pendingSelection = nil
        guard emittedSelectionSignature != nil else { return }
        emittedSelectionSignature = nil
        latestSelectionContext = nil
        onPersianSelectionChanged?(nil)
    }

    private func clearTypingField() {
        if latestTypingContext != nil || lastEmittedFieldSignature != nil {
            latestTypingContext = nil
            lastEmittedFieldSignature = nil
            onPersianTypingFieldUpdated?(nil)
        }
    }

    private func pollOnce() {
        guard AXIsProcessTrusted() else {
            clearSelection()
            clearTypingField()
            return
        }

        guard Date() >= suppressedUntilDate else {
            return
        }

        guard !isPopoverOpen() else {
            return
        }

        guard let frontApp = NSWorkspace.shared.frontmostApplication,
              frontApp.processIdentifier != ProcessInfo.processInfo.processIdentifier else {
            clearSelection()
            clearTypingField()
            return
        }

        // Skip if neither automatic feature is enabled
        guard settings.showFloatingBadgeWhileTyping || settings.selectionBehavior != .nothing else {
            clearSelection()
            clearTypingField()
            return
        }

        let pid = frontApp.processIdentifier
        let appElement = AXUIElementCreateApplication(pid)

        WebAccessibility.prepare(frontApp)

        let systemWide = AXUIElementCreateSystemWide()
        guard let focusedElement = appElement.element(kAXFocusedUIElementAttribute)
                ?? systemWide.element(kAXFocusedUIElementAttribute) else {
            clearSelection()
            clearTypingField()
            return
        }

        // Security: never read or surface password fields
        if focusedElement.isSecure {
            clearSelection()
            clearTypingField()
            return
        }

        let editableHost = resolveEditableTextElement(from: focusedElement)

        // 1. Check selected text (only inside editable hosts; hotkey still captures read-only selections)
        let rawSelected = AccessibilityText.selection(focusedElement, bundleIdentifier: frontApp.bundleIdentifier)
        let trimmedSelected = rawSelected?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let selectionSignature = "\(pid)::\(trimmedSelected)"

        if trimmedSelected.isEmpty {
            lastObservedSelection = ""
            suppressedSelectionSignature = nil
            clearSelection()
        } else {
            lastObservedSelection = selectionSignature
        }

        if settings.selectionBehavior != .nothing,
           !isMouseDragging,
           editableHost != nil,
           trimmedSelected.count >= 2,
           PersianNormalizer.containsPersian(trimmedSelected),
           suppressedSelectionSignature != selectionSignature {
            // The button belongs to this selection; it needs no further work until that changes.
            if emittedSelectionSignature == selectionSignature { return }
            if pendingSelection?.signature != selectionSignature {
                clearSelection()
                pendingSelection = (selectionSignature, Date())
                return
            }
            guard let pending = pendingSelection,
                  Date().timeIntervalSince(pending.firstSeen) >= 0.25 else {
                return
            }
            clearTypingField()
            pendingSelection = nil
            emittedSelectionSignature = selectionSignature
            let context = ActiveTextContext(
                text: rawSelected ?? trimmedSelected,
                isSelection: true,
                anchorRect: focusedElement.selectionBounds ?? focusedElement.frame ?? cursorFallbackRect(),
                sourceApp: frontApp,
                focusedElement: focusedElement
            )
            latestSelectionContext = context
            onPersianSelectionChanged?(context)
            return
        }
        clearSelection()

        // 2. Check active editable Persian typing box for Grammarly-style hover badge
        guard settings.showFloatingBadgeWhileTyping else {
            clearSelection()
            clearTypingField()
            return
        }

        guard let editableElement = editableHost,
              let fieldValue = AccessibilityText.field(editableElement, bundleIdentifier: frontApp.bundleIdentifier),
              !fieldValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              fieldValue.count <= 12_000,
              PersianNormalizer.containsPersian(fieldValue),
              let frame = editableElement.frame,
              frame.width >= 36,
              frame.height >= 16 else {
            clearSelection()
            clearTypingField()
            return
        }

        let fieldSignature = "\(pid)::\(Int(frame.origin.x)):\(Int(frame.origin.y)):\(fieldValue)"
        let context = ActiveTextContext(
            text: fieldValue,
            isSelection: false,
            anchorRect: frame,
            sourceApp: frontApp,
            focusedElement: editableElement
        )
        latestTypingContext = context
        if lastEmittedFieldSignature != fieldSignature {
            lastEmittedFieldSignature = fieldSignature
            onPersianTypingFieldUpdated?(context)
        }
    }

    // MARK: - AX Helpers

    private func resolveEditableTextElement(from element: AXUIElement) -> AXUIElement? {
        if element.isSecure {
            return nil
        }

        for attr in ["AXHighestEditableAncestor", "AXEditableAncestor"] {
            if let host = element.element(attr),
               !host.isSecure,
               host.isEnabled,
               let role = host.string(kAXRoleAttribute),
               Self.editableHostRoles.contains(role) {
                return host
            }
        }

        var current: AXUIElement? = element
        for _ in 0..<4 {
            guard let candidate = current else { break }
            if candidate.isSecure {
                return nil
            }
            if let role = candidate.string(kAXRoleAttribute),
               Self.containerStopRoles.contains(role) {
                break
            }
            if isEditableTextElement(candidate) {
                return candidate
            }
            current = candidate.element(kAXParentAttribute)
        }
        return nil
    }

    private func isEditableTextElement(_ element: AXUIElement) -> Bool {
        guard let role = element.string(kAXRoleAttribute),
              Self.textInputRoles.contains(role) else {
            return false
        }
        guard !element.isSecure, element.isEnabled else {
            return false
        }
        return element.isSettable(kAXValueAttribute)
    }

    private func cursorFallbackRect() -> NSRect {
        let mouse = NSEvent.mouseLocation
        return NSRect(x: mouse.x - 10, y: mouse.y - 10, width: 20, height: 20)
    }
}
