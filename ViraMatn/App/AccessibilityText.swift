import ApplicationServices
import Foundation
import ViraMatnCore

enum AccessibilityText {
    static func field(_ element: AXUIElement, bundleIdentifier: String?) -> String? {
        guard let value = attribute(element, kAXValueAttribute) as? String else { return nil }
        guard TextCapturePolicy.prefersEditorOrder(bundleIdentifier: bundleIdentifier),
              value.count <= 12_000, PersianNormalizer.containsPersian(value) else { return value }

        // AX ranges use UTF-16 offsets, including both halves of an emoji.
        var range = CFRange(location: 0, length: value.utf16.count)
        guard let ref = AXValueCreate(.cfRange, &range) else { return value }
        return TextCapturePolicy.reconcile(direct: value, editor: string(element, range: ref))
    }

    // Read text leaves in tree order once when opening the panel. Slack's
    // flattened AXValue and AXStringForRange can both expose visual runs.
    static func editorText(for context: ActiveTextContext) -> String {
        guard TextCapturePolicy.prefersEditorOrder(bundleIdentifier: context.sourceApp.bundleIdentifier)
        else { return context.text }
        let element = context.focusedElement
        // Text markers describe a DOM range, including partial selections.
        let markers = context.isSelection
            ? attribute(element, "AXSelectedTextMarkerRange")
            : parameterized(element, "AXTextMarkerRangeForUIElement", element)
        if let markers,
           let text = parameterized(element, "AXStringForTextMarkerRange", markers) as? String {
            let resolved = TextCapturePolicy.reconcile(direct: context.text, editor: text)
            if resolved != context.text { return resolved }
        }

        // Concatenating static leaves cannot faithfully preserve paragraph breaks.
        guard !context.text.contains(where: \.isNewline) else { return context.text }
        var remaining = 128
        func read(_ node: AXUIElement, depth: Int) -> String? {
            guard remaining > 0, depth < 12 else { return nil }
            remaining -= 1
            let role = attribute(node, kAXRoleAttribute) as? String
            if role == kAXStaticTextRole as String {
                return attribute(node, kAXValueAttribute) as? String
            }
            guard role != "AXWebArea",
                  let children = attribute(node, kAXChildrenAttribute) as? [AXUIElement],
                  !children.isEmpty, children.count <= remaining else { return nil }
            var parts: [String] = []
            for child in children {
                guard let part = read(child, depth: depth + 1) else { return nil }
                parts.append(part)
            }
            return parts.joined()
        }
        guard let draft = read(element, depth: 0) else { return context.text }
        return TextCapturePolicy.reconcile(direct: context.text, editor: draft)
    }

    static func selection(_ element: AXUIElement, bundleIdentifier: String? = nil) -> String? {
        let direct = attribute(element, kAXSelectedTextAttribute) as? String
        let selected = direct.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
        if let selected, !TextCapturePolicy.prefersEditorOrder(bundleIdentifier: bundleIdentifier) {
            return selected
        }

        var range = CFRange()
        guard let ref = attribute(element, kAXSelectedTextRangeAttribute),
              CFGetTypeID(ref) == AXValueGetTypeID(),
              AXValueGetValue(ref as! AXValue, .cfRange, &range),
              range.location >= 0, range.length > 0 else { return selected }

        let ranged = string(element, range: ref)
        if let selected {
            return TextCapturePolicy.reconcile(direct: selected, editor: ranged)
        }
        if let ranged, !ranged.isEmpty { return ranged }
        guard let full = field(element, bundleIdentifier: bundleIdentifier) as NSString?,
              range.length <= full.length - range.location else { return nil }
        return full.substring(with: NSRange(location: range.location, length: range.length))
    }

    private static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }

    private static func string(_ element: AXUIElement, range: CFTypeRef) -> String? {
        parameterized(element, kAXStringForRangeParameterizedAttribute, range) as? String
    }

    private static func parameterized(_ element: AXUIElement, _ name: String, _ argument: CFTypeRef) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(
            element, name as CFString, argument, &value
        ) == .success else { return nil }
        return value
    }
}
