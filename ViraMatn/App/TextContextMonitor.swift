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
    private var manualAXAttemptedPIDs: Set<pid_t> = []
    private var lastObservedSelection: String = ""
    private var pendingSelection: (signature: String, firstSeen: Date)?
    private var lastEmittedFieldSignature: String?
    private var recentSelectionTriggers: [String: Date] = [:]

    public private(set) var latestTypingContext: ActiveTextContext?

    public var onPersianSelectionDetected: ((ActiveTextContext) -> Void)?
    public var onPersianTypingFieldUpdated: ((ActiveTextContext?) -> Void)?

    public init(settings: AppSettings, isPopoverOpen: @escaping () -> Bool) {
        self.settings = settings
        self.isPopoverOpen = isPopoverOpen
    }

    public func start() {
        guard pollingTask == nil else { return }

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
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { break }
                self?.pollOnce()
            }
        }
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
        clearTypingField()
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
            clearTypingField()
            return
        }

        // Skip if neither automatic feature is enabled
        guard settings.showFloatingBadgeWhileTyping || settings.autoOpenOnPersianSelection else {
            clearTypingField()
            return
        }

        let pid = frontApp.processIdentifier
        let appElement = AXUIElementCreateApplication(pid)

        // Enable Accessibility tree exposure in Chromium (Chrome/Arc/Brave) & Electron (Slack/VS Code) apps once per PID
        if !manualAXAttemptedPIDs.contains(pid) {
            manualAXAttemptedPIDs.insert(pid)
            AXUIElementSetAttributeValue(appElement, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
            AXUIElementSetAttributeValue(appElement, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        }

        let systemWide = AXUIElementCreateSystemWide()
        guard let focusedElement = copyElementAttribute(appElement, attribute: kAXFocusedUIElementAttribute)
                ?? copyElementAttribute(systemWide, attribute: kAXFocusedUIElementAttribute) else {
            clearTypingField()
            return
        }

        // Security: never read or surface password fields
        if isSecure(focusedElement) {
            clearTypingField()
            return
        }

        let editableHost = resolveEditableTextElement(from: focusedElement)

        // 1. Check selected text (only inside editable hosts; hotkey still captures read-only selections)
        let rawSelected = extractSelectedText(from: focusedElement)
        let trimmedSelected = rawSelected?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let selectionSignature = "\(pid)::\(trimmedSelected)"

        if trimmedSelected.isEmpty {
            lastObservedSelection = ""
            suppressedSelectionSignature = nil
            pendingSelection = nil
        } else {
            lastObservedSelection = selectionSignature
        }

        if settings.autoOpenOnPersianSelection,
           !isMouseDragging,
           editableHost != nil,
           trimmedSelected.count >= 2,
           PersianNormalizer.containsPersian(trimmedSelected),
           suppressedSelectionSignature != selectionSignature {
            let now = Date()
            if pendingSelection?.signature != selectionSignature {
                pendingSelection = (selectionSignature, now)
                return
            }
            guard let pending = pendingSelection,
                  now.timeIntervalSince(pending.firstSeen) >= 0.25 else {
                return
            }
            pendingSelection = nil

            recentSelectionTriggers = recentSelectionTriggers.filter { now.timeIntervalSince($0.value) < 5.0 }
            if let lastTriggered = recentSelectionTriggers[selectionSignature],
               now.timeIntervalSince(lastTriggered) < 5.0 {
                return
            }
            recentSelectionTriggers[selectionSignature] = now

            let anchor = selectionBounds(for: focusedElement)
                ?? elementFrame(for: focusedElement)
                ?? cursorFallbackRect()
            suppressedSelectionSignature = selectionSignature
            clearTypingField()
            let context = ActiveTextContext(
                text: rawSelected ?? trimmedSelected,
                isSelection: true,
                anchorRect: anchor,
                sourceApp: frontApp,
                focusedElement: focusedElement
            )
            onPersianSelectionDetected?(context)
            return
        }

        // 2. Check active editable Persian typing box for Grammarly-style hover badge
        guard settings.showFloatingBadgeWhileTyping else {
            clearTypingField()
            return
        }

        guard let editableElement = editableHost,
              let fieldValue = copyStringAttribute(editableElement, attribute: kAXValueAttribute),
              !fieldValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              fieldValue.count <= 12_000,
              PersianNormalizer.containsPersian(fieldValue),
              let frame = elementFrame(for: editableElement),
              frame.width >= 36,
              frame.height >= 16 else {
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

    private func extractSelectedText(from element: AXUIElement) -> String? {
        if let direct = copyStringAttribute(element, attribute: kAXSelectedTextAttribute),
           !direct.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return direct
        }

        var rangeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &rangeRef) == .success,
              let rangeRef,
              CFGetTypeID(rangeRef) == AXValueGetTypeID() else {
            return nil
        }

        var range = CFRange(location: 0, length: 0)
        guard AXValueGetValue(rangeRef as! AXValue, .cfRange, &range), range.length > 0 else {
            return nil
        }

        var stringRef: CFTypeRef?
        if AXUIElementCopyParameterizedAttributeValue(
            element,
            kAXStringForRangeParameterizedAttribute as CFString,
            rangeRef,
            &stringRef
        ) == .success, let extracted = stringRef as? String, !extracted.isEmpty {
            return extracted
        }

        if let full = copyStringAttribute(element, attribute: kAXValueAttribute) as NSString?,
           range.location >= 0,
           range.location + range.length <= full.length {
            return full.substring(with: NSRange(location: range.location, length: range.length))
        }

        return nil
    }

    private func resolveEditableTextElement(from element: AXUIElement) -> AXUIElement? {
        if isSecure(element) {
            return nil
        }

        for attr in ["AXHighestEditableAncestor", "AXEditableAncestor"] {
            if let host = copyElementAttribute(element, attribute: attr),
               !isSecure(host),
               isEnabled(host),
               let role = copyStringAttribute(host, attribute: kAXRoleAttribute),
               Self.editableHostRoles.contains(role) {
                return host
            }
        }

        var current: AXUIElement? = element
        for _ in 0..<4 {
            guard let candidate = current else { break }
            if isSecure(candidate) {
                return nil
            }
            if let role = copyStringAttribute(candidate, attribute: kAXRoleAttribute),
               Self.containerStopRoles.contains(role) {
                break
            }
            if isEditableTextElement(candidate) {
                return candidate
            }
            current = copyElementAttribute(candidate, attribute: kAXParentAttribute)
        }
        return nil
    }

    private func isEditableTextElement(_ element: AXUIElement) -> Bool {
        guard let role = copyStringAttribute(element, attribute: kAXRoleAttribute),
              Self.textInputRoles.contains(role) else {
            return false
        }
        guard !isSecure(element), isEnabled(element) else {
            return false
        }
        return isValueSettable(element)
    }

    private func isSecure(_ element: AXUIElement) -> Bool {
        copyStringAttribute(element, attribute: kAXSubroleAttribute) == kAXSecureTextFieldSubrole as String
    }

    private func isEnabled(_ element: AXUIElement) -> Bool {
        copyBoolAttribute(element, attribute: kAXEnabledAttribute as String) ?? true
    }

    private func isValueSettable(_ element: AXUIElement) -> Bool {
        var isSettable = DarwinBoolean(false)
        return AXUIElementIsAttributeSettable(element, kAXValueAttribute as CFString, &isSettable) == .success
            && isSettable.boolValue
    }

    private func copyBoolAttribute(_ element: AXUIElement, attribute: String) -> Bool? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
              let value else {
            return nil
        }
        if let boolVal = value as? Bool {
            return boolVal
        }
        if let numberVal = value as? NSNumber {
            return numberVal.boolValue
        }
        return nil
    }

    private func copyElementAttribute(_ element: AXUIElement, attribute: String) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
              let value,
              CFGetTypeID(value) == AXUIElementGetTypeID() else {
            return nil
        }
        return (value as! AXUIElement)
    }

    private func copyStringAttribute(_ element: AXUIElement, attribute: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else {
            return nil
        }
        return value as? String
    }

    private func elementFrame(for element: AXUIElement) -> NSRect? {
        var posRef: CFTypeRef?
        var sizeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &posRef) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeRef) == .success,
              let posRef, let sizeRef,
              CFGetTypeID(posRef) == AXValueGetTypeID(),
              CFGetTypeID(sizeRef) == AXValueGetTypeID() else {
            return nil
        }

        var origin = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(posRef as! AXValue, .cgPoint, &origin),
              AXValueGetValue(sizeRef as! AXValue, .cgSize, &size) else {
            return nil
        }

        return quartzRectToAppKit(CGRect(origin: origin, size: size))
    }

    private func selectionBounds(for element: AXUIElement) -> NSRect? {
        var rangeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &rangeRef) == .success,
              let rangeRef else {
            return nil
        }

        var boundsRef: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(
            element,
            kAXBoundsForRangeParameterizedAttribute as CFString,
            rangeRef,
            &boundsRef
        ) == .success,
              let boundsRef,
              CFGetTypeID(boundsRef) == AXValueGetTypeID() else {
            return nil
        }

        var rect = CGRect.zero
        guard AXValueGetValue(boundsRef as! AXValue, .cgRect, &rect), !rect.isEmpty else {
            return nil
        }

        return quartzRectToAppKit(rect)
    }

    private func quartzRectToAppKit(_ rect: CGRect) -> NSRect {
        let primaryScreenHeight = NSScreen.screens.first(where: { $0.frame.origin == .zero })?.frame.height
            ?? NSScreen.screens.first?.frame.height
            ?? 900
        let appKitY = primaryScreenHeight - rect.origin.y - rect.size.height
        return NSRect(x: rect.origin.x, y: appKitY, width: rect.size.width, height: rect.size.height)
    }

    private func cursorFallbackRect() -> NSRect {
        let mouse = NSEvent.mouseLocation
        return NSRect(x: mouse.x - 10, y: mouse.y - 10, width: 20, height: 20)
    }
}
