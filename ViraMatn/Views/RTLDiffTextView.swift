import AppKit
import SwiftUI
import ViraMatnCore

public enum EditorDisplayContent {
    case diff([DiffSegment])
    case readOnly(String)
    case editable(Binding<String>, placeholder: String)
}

public struct RTLDiffTextView: NSViewRepresentable {
    public let content: EditorDisplayContent
    public let fontSize: CGFloat
    public let minHeight: CGFloat
    public let onCommit: (() -> Void)?

    public init(
        content: EditorDisplayContent,
        fontSize: CGFloat = 15.0,
        minHeight: CGFloat = 56,
        onCommit: (() -> Void)? = nil
    ) {
        self.content = content
        self.fontSize = fontSize
        self.minHeight = minHeight
        self.onCommit = onCommit
    }

    /// As tall as the text, and scrollable when there is less room than that.
    public func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSScrollView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 60,
              let textView = nsView.documentView as? ViraNSTextView else { return nil }
        let content = max(minHeight, textView.contentHeight(forWidth: width))
        return CGSize(width: width, height: min(content, max(minHeight, proposal.height ?? content)))
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    public func makeNSView(context: Context) -> NSScrollView {
        let scrollView = ViraScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder

        let textStorage = NSTextStorage()
        let layoutManager = ViraDiffLayoutManager()
        textStorage.addLayoutManager(layoutManager)

        let initialWidth = max(scrollView.contentSize.width, 100)
        let initialHeight = max(scrollView.contentSize.height, 40)
        let textContainer = NSTextContainer(
            containerSize: NSSize(width: initialWidth, height: .greatestFiniteMagnitude)
        )
        textContainer.widthTracksTextView = true
        textContainer.heightTracksTextView = false
        layoutManager.addTextContainer(textContainer)

        let textView = ViraNSTextView(
            frame: NSRect(origin: .zero, size: NSSize(width: initialWidth, height: initialHeight)),
            textContainer: textContainer
        )
        textView.delegate = context.coordinator
        textView.drawsBackground = false
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.textContainerInset = NSSize(width: 12, height: 8)
        textView.baseWritingDirection = .rightToLeft
        textView.defaultParagraphStyle = Self.rtlParagraphStyle()
        textView.typingAttributes = Self.baseAttributes(fontSize: fontSize)
        textView.autoresizingMask = [.width]
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.onCommitShortcut = { [weak coordinator = context.coordinator] in
            coordinator?.parent.onCommit?()
        }

        scrollView.documentView = textView
        applyContent(to: textView, in: scrollView, coordinator: context.coordinator)
        return scrollView
    }

    public func updateNSView(_ nsView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = nsView.documentView as? ViraNSTextView else { return }
        textView.onCommitShortcut = { [weak coordinator = context.coordinator] in
            coordinator?.parent.onCommit?()
        }
        applyContent(to: textView, in: nsView, coordinator: context.coordinator)
    }

    private func applyContent(
        to textView: ViraNSTextView,
        in scrollView: NSScrollView,
        coordinator: Coordinator
    ) {
        switch content {
        case .diff(let segments):
            textView.isEditable = false
            textView.isSelectable = true
            textView.placeholderString = ""
            let combined = segments.map(\.text).joined()
            textView.baseWritingDirection = Self.writingDirection(for: combined)
            let attributed = Self.buildAttributedDiff(segments: segments, fontSize: fontSize)
            if textView.attributedString() != attributed {
                textView.textStorage?.setAttributedString(attributed)
                textView.scroll(.zero)
                textView.syncDocumentSize(in: scrollView, flashIfOverflowing: true)
            } else {
                textView.syncDocumentSize(in: scrollView, flashIfOverflowing: false)
            }
        case .readOnly(let text):
            textView.isEditable = false
            textView.isSelectable = true
            textView.placeholderString = ""
            textView.baseWritingDirection = Self.writingDirection(for: text)
            let display = BiDiFormatter.isolateEmbeddedLTR(text)
            let attributed = NSAttributedString(
                string: display,
                attributes: [
                    .font: ViraFont.nsFont(size: fontSize, weight: .regular),
                    .foregroundColor: NSColor.labelColor,
                    .paragraphStyle: Self.paragraphStyle(for: text)
                ]
            )
            if textView.attributedString() != attributed {
                textView.textStorage?.setAttributedString(attributed)
                textView.scroll(.zero)
                textView.syncDocumentSize(in: scrollView, flashIfOverflowing: true)
            } else {
                textView.syncDocumentSize(in: scrollView, flashIfOverflowing: false)
            }
        case .editable(let binding, let placeholder):
            textView.isEditable = true
            textView.isSelectable = true
            textView.placeholderString = placeholder
            let currentText = binding.wrappedValue
            textView.baseWritingDirection = Self.writingDirection(for: currentText)
            textView.defaultParagraphStyle = Self.paragraphStyle(for: currentText)
            textView.typingAttributes = Self.baseAttributes(fontSize: fontSize, for: currentText)
            if !coordinator.isApplyingEditFromTextView && textView.string != currentText {
                let selectedRanges = textView.selectedRanges
                let attributed = Self.buildPlainAttributed(text: currentText, fontSize: fontSize)
                textView.textStorage?.setAttributedString(attributed)
                let length = (currentText as NSString).length
                if let first = selectedRanges.first?.rangeValue,
                   first.location + first.length <= length {
                    textView.selectedRanges = selectedRanges
                }
            }
            textView.syncDocumentSize(in: scrollView, flashIfOverflowing: false)
        }
        textView.needsDisplay = true
    }

    static func writingDirection(for text: String) -> NSWritingDirection {
        // Mostly English text with a few Persian words (such as a system prompt) still reads left to right.
        var latin = 0
        var persian = 0
        for scalar in text.unicodeScalars where scalar.properties.isAlphabetic {
            if scalar.isASCII { latin += 1 } else { persian += 1 }
        }
        return latin > persian * 3 ? .leftToRight : .rightToLeft
    }

    static func paragraphStyle(for text: String) -> NSParagraphStyle {
        let direction = writingDirection(for: text)
        let style = NSMutableParagraphStyle()
        style.baseWritingDirection = direction
        style.alignment = direction == .rightToLeft ? .right : .left
        style.lineHeightMultiple = 1.35
        style.paragraphSpacing = 6
        return style
    }

    static func rtlParagraphStyle() -> NSParagraphStyle {
        paragraphStyle(for: "")
    }

    static func baseAttributes(fontSize: CGFloat, for text: String = "") -> [NSAttributedString.Key: Any] {
        [
            .font: ViraFont.nsFont(size: fontSize, weight: .regular),
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: paragraphStyle(for: text)
        ]
    }

    static func buildPlainAttributed(text: String, fontSize: CGFloat) -> NSAttributedString {
        NSAttributedString(string: text, attributes: baseAttributes(fontSize: fontSize, for: text))
    }

    static func buildAttributedDiff(segments: [DiffSegment], fontSize: CGFloat) -> NSAttributedString {
        let result = NSMutableAttributedString()
        let baseFont = ViraFont.nsFont(size: fontSize, weight: .regular)
        let combined = segments.map(\.text).joined()
        let paragraph = paragraphStyle(for: combined)

        for (index, segment) in segments.enumerated() {
            if index > 0 {
                let prevOp = segments[index - 1].operation
                let currOp = segment.operation
                let isAdjacentEdit = (prevOp == .delete && currOp == .insert)
                    || (prevOp == .insert && currOp == .delete)
                if isAdjacentEdit {
                    let spacer = NSTextAttachment()
                    spacer.bounds = NSRect(x: 0, y: 0, width: 4.5, height: 1)
                    spacer.image = NSImage(size: NSSize(width: 4.5, height: 1))
                    let spacerAttr = NSMutableAttributedString(attachment: spacer)
                    spacerAttr.addAttribute(.paragraphStyle, value: paragraph, range: NSRange(location: 0, length: spacerAttr.length))
                    result.append(spacerAttr)
                }
            }

            let displayText = BiDiFormatter.isolateEmbeddedLTR(segment.text)
            var attrs: [NSAttributedString.Key: Any] = [
                .font: baseFont,
                .paragraphStyle: paragraph
            ]

            switch segment.operation {
            case .equal:
                attrs[.foregroundColor] = NSColor.labelColor
            case .delete:
                attrs[.foregroundColor] = ViraColors.diffDeleteForeground
                attrs[.backgroundColor] = ViraColors.diffDeleteBackground
                attrs[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
                attrs[.strikethroughColor] = ViraColors.diffDeleteForeground
            case .insert:
                attrs[.foregroundColor] = ViraColors.diffInsertForeground
                attrs[.backgroundColor] = ViraColors.diffInsertBackground
            }

            result.append(NSAttributedString(string: displayText, attributes: attrs))
        }

        return result
    }

    @MainActor
    public final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: RTLDiffTextView
        var isApplyingEditFromTextView = false

        init(parent: RTLDiffTextView) {
            self.parent = parent
        }

        public func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? ViraNSTextView else { return }
            let current = textView.string
            let direction = RTLDiffTextView.writingDirection(for: current)
            if textView.baseWritingDirection != direction {
                textView.baseWritingDirection = direction
            }
            textView.defaultParagraphStyle = RTLDiffTextView.paragraphStyle(for: current)
            textView.typingAttributes = RTLDiffTextView.baseAttributes(fontSize: parent.fontSize, for: current)

            if case .editable(let binding, _) = parent.content {
                isApplyingEditFromTextView = true
                binding.wrappedValue = current
                isApplyingEditFromTextView = false
            }

            if let scrollView = textView.enclosingScrollView {
                textView.syncDocumentSize(in: scrollView, flashIfOverflowing: false)
            }
        }
    }
}

final class ViraScrollView: NSScrollView {
    private var lastSyncedContentSize: NSSize = .zero

    override func layout() {
        super.layout()
        let currentSize = contentSize
        guard currentSize.width > 10, currentSize.height > 10 else { return }
        if abs(currentSize.width - lastSyncedContentSize.width) > 0.5
            || abs(currentSize.height - lastSyncedContentSize.height) > 0.5 {
            lastSyncedContentSize = currentSize
            if let textView = documentView as? ViraNSTextView {
                textView.syncDocumentSize(in: self, flashIfOverflowing: false)
            }
        }
    }
}

final class ViraDiffLayoutManager: NSLayoutManager {
    override func fillBackgroundRectArray(
        _ rectArray: UnsafePointer<NSRect>,
        count rectCount: Int,
        forCharacterRange charRange: NSRange,
        color: NSColor
    ) {
        guard rectCount > 0, color.alphaComponent > 0 else { return }
        color.setFill()
        // Extra line height sits above the glyphs, so keep only the part the text occupies.
        let font = textStorage?.attribute(.font, at: charRange.location, effectiveRange: nil) as? NSFont
        let textHeight = font.map { ceil($0.ascender - $0.descender) } ?? .greatestFiniteMagnitude
        for index in 0..<rectCount {
            var pillRect = rectArray[index].insetBy(dx: -1, dy: 0)
            let height = min(pillRect.height, textHeight)
            pillRect.origin.y = pillRect.maxY - height
            pillRect.size.height = height
            let path = NSBezierPath(roundedRect: pillRect, xRadius: 4.0, yRadius: 4.0)
            path.fill()
        }
    }
}

final class ViraNSTextView: NSTextView {
    var placeholderString: String = "" {
        didSet {
            if oldValue != placeholderString {
                needsDisplay = true
            }
        }
    }
    var onCommitShortcut: (() -> Void)?
    private var isSyncingDocumentSize = false

    func contentHeight(forWidth width: CGFloat) -> CGFloat {
        guard let layoutManager, let textContainer else { return 0 }
        let containerWidth = max(width - textContainerInset.width * 2, 40)
        if abs(textContainer.containerSize.width - containerWidth) > 0.5 {
            textContainer.containerSize = NSSize(width: containerWidth, height: .greatestFiniteMagnitude)
        }
        layoutManager.ensureLayout(for: textContainer)
        return ceil(layoutManager.usedRect(for: textContainer).height + textContainerInset.height * 2)
    }

    func syncDocumentSize(in scrollView: NSScrollView, flashIfOverflowing: Bool) {
        guard !isSyncingDocumentSize else { return }
        guard let layoutManager, let textContainer else { return }

        let contentSize = scrollView.contentSize
        let contentWidth = max(contentSize.width, 100)
        let minHeight = max(contentSize.height, 1)

        isSyncingDocumentSize = true
        defer { isSyncingDocumentSize = false }

        if abs(frame.size.width - contentWidth) > 0.5 {
            setFrameSize(NSSize(width: contentWidth, height: max(frame.size.height, minHeight)))
        }

        let containerWidth = max(contentWidth - (textContainerInset.width * 2), 40)
        if abs(textContainer.containerSize.width - containerWidth) > 0.5 {
            textContainer.containerSize = NSSize(width: containerWidth, height: .greatestFiniteMagnitude)
        }

        layoutManager.ensureLayout(for: textContainer)
        let usedHeight = layoutManager.usedRect(for: textContainer).height
        let targetHeight = max(minHeight, ceil(usedHeight + (textContainerInset.height * 2)))

        if abs(frame.size.width - contentWidth) > 0.5 || abs(frame.size.height - targetHeight) > 0.5 {
            setFrameSize(NSSize(width: contentWidth, height: targetHeight))
        }

        if flashIfOverflowing && targetHeight > minHeight + 4 {
            scrollView.flashScrollers()
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        if string.isEmpty && !placeholderString.isEmpty {
            let attrs: [NSAttributedString.Key: Any] = [
                .font: ViraFont.nsFont(size: 13.5, weight: .regular),
                .foregroundColor: NSColor.placeholderTextColor,
                .paragraphStyle: RTLDiffTextView.paragraphStyle(for: placeholderString)
            ]
            let inset = textContainerInset
            let rect = NSRect(
                x: inset.width + 5,
                y: inset.height,
                width: max(bounds.width - (inset.width * 2) - 10, 40),
                height: max(bounds.height - (inset.height * 2), 24)
            )
            NSAttributedString(string: placeholderString, attributes: attrs).draw(in: rect)
        }
    }

    override func copy(_ sender: Any?) {
        let selected = selectedRange()
        guard selected.length > 0 else {
            super.copy(sender)
            return
        }
        let raw = (string as NSString).substring(with: selected)
        if raw.contains("\u{FFFC}") {
            let cleaned = raw.replacingOccurrences(of: "\u{FFFC}", with: "")
            let pb = NSPasteboard.general
            pb.clearContents()
            pb.setString(cleaned, forType: .string)
            return
        }
        super.copy(sender)
    }

    override func keyDown(with event: NSEvent) {
        // Cmd+Return commits/replaces immediately even while editing
        if (event.keyCode == 36 || event.keyCode == 76) && event.modifierFlags.contains(.command) {
            onCommitShortcut?()
            return
        }
        super.keyDown(with: event)
    }
}
