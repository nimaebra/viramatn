import AppKit
import CoreText
import SwiftUI
import ViraMatnCore

// MARK: - Font Registry

public enum ViraFontRegistry {
    @MainActor
    private static var didRegisterFonts = false

    @MainActor
    public static func registerBundledFontsIfNeeded() {
        guard !didRegisterFonts else { return }
        didRegisterFonts = true

        let candidateDirs: [URL?] = [
            Bundle.main.resourceURL?.appendingPathComponent("Fonts", isDirectory: true),
            Bundle.main.resourceURL
        ]

        let fm = FileManager.default
        for case let dir? in candidateDirs {
            guard let items = try? fm.contentsOfDirectory(
                at: dir,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            ) else { continue }

            for fileURL in items where ["ttf", "otf"].contains(fileURL.pathExtension.lowercased()) {
                CTFontManagerRegisterFontsForURL(fileURL as CFURL, .process, nil)
            }
        }
    }

    public static func resolvedPersianFontFamily() -> String? {
        let preferredFamilies = ["Vazirmatn", "Vazir", "Geeza Pro"]
        let available = Set(NSFontManager.shared.availableFontFamilies)
        for family in preferredFamilies where available.contains(family) {
            return family
        }
        return nil
    }
}

public enum ViraFont {
    public static func nsFont(size: CGFloat, weight: NSFont.Weight = .regular) -> NSFont {
        if let family = ViraFontRegistry.resolvedPersianFontFamily() {
            let descriptor = NSFontDescriptor(fontAttributes: [
                .family: family,
                .traits: [NSFontDescriptor.TraitKey.weight: weight]
            ])
            if let font = NSFont(descriptor: descriptor, size: size) {
                return font
            }
        }
        return NSFont.systemFont(ofSize: size, weight: weight)
    }

    public static func ui(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        if let family = ViraFontRegistry.resolvedPersianFontFamily() {
            return .custom(family, size: size).weight(weight)
        }
        return .system(size: size, weight: weight)
    }

    public static func mono(size: CGFloat) -> Font {
        .system(size: size, weight: .medium, design: .monospaced)
    }
}

// MARK: - Palette & Tokens ("Persian Editorial Glass")
// Canonical RGBA definitions live in shared/design-tokens.json and are synced into ViraDesignTokens.

public enum ViraColors {
    // Signature Persian Turquoise / Lapis Teal
    public static let brandPrimary: Color = ViraDesignTokens.brandPrimary
    public static let brandDeep: Color = ViraDesignTokens.brandDeep
    public static let brandIndigo: Color = ViraDesignTokens.brandIndigo
    public static let brandTint: Color = ViraDesignTokens.brandTint
    public static let brandBorder: Color = ViraDesignTokens.brandBorder

    public static let canvasSurface: Color = ViraDesignTokens.canvasSurface
    public static let controlTrack: Color = ViraDesignTokens.controlTrack
    public static let cardSurface: Color = ViraDesignTokens.cardSurface
    public static let activeThumb: Color = ViraDesignTokens.activeThumb
    public static let surfaceHover: Color = ViraDesignTokens.surfaceHover
    public static let hairlineBorder: Color = ViraDesignTokens.hairlineBorder
    public static let inputBackground: Color = ViraDesignTokens.inputBackground
    public static let inputHoverBorder: Color = ViraDesignTokens.inputHoverBorder
    public static let inputFocusRing: Color = ViraDesignTokens.inputFocusRing
    public static let topHighlight: Color = ViraDesignTokens.topHighlight

    // High-contrast Diff Colors
    public static let diffDeleteBackground: NSColor = ViraDesignTokens.diffDeleteBackgroundNS
    public static let diffDeleteForeground: NSColor = ViraDesignTokens.diffDeleteForegroundNS
    public static let diffInsertBackground: NSColor = ViraDesignTokens.diffInsertBackgroundNS
    public static let diffInsertForeground: NSColor = ViraDesignTokens.diffInsertForegroundNS

    public static let successEmerald: Color = ViraDesignTokens.successEmerald
    public static let successBackground: Color = ViraDesignTokens.successBackground
    public static let warningAmber: Color = ViraDesignTokens.warningAmber
    public static let warningBackground: Color = ViraDesignTokens.warningBackground
    public static let errorForeground: Color = ViraDesignTokens.errorForeground
    public static let errorBackground: Color = ViraDesignTokens.errorBackground
}

// MARK: - Motion Tokens

public enum ViraMotion {
    public static let snappySpring = Animation.spring(
        response: ViraDesignMotion.snappyResponse,
        dampingFraction: ViraDesignMotion.snappyDamping
    )
    public static let smoothSpring = Animation.spring(
        response: ViraDesignMotion.smoothResponse,
        dampingFraction: ViraDesignMotion.smoothDamping
    )
    public static let tactilePress = Animation.spring(
        response: ViraDesignMotion.tactileResponse,
        dampingFraction: ViraDesignMotion.tactileDamping
    )
}

// MARK: - Visual Effects & Glass Window Backdrop

public struct VisualEffectBackground: NSViewRepresentable {
    public let material: NSVisualEffectView.Material
    public let blendingMode: NSVisualEffectView.BlendingMode

    public init(
        material: NSVisualEffectView.Material = .hudWindow,
        blendingMode: NSVisualEffectView.BlendingMode = .behindWindow
    ) {
        self.material = material
        self.blendingMode = blendingMode
    }

    public func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        return view
    }

    public func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }
}

public struct GlassWindowBackground: View {
    public let material: NSVisualEffectView.Material
    public let cornerRadius: CGFloat

    public init(material: NSVisualEffectView.Material = .hudWindow, cornerRadius: CGFloat = 0) {
        self.material = material
        self.cornerRadius = cornerRadius
    }

    public var body: some View {
        ZStack {
            VisualEffectBackground(material: material, blendingMode: .behindWindow)

            RadialGradient(
                colors: [
                    ViraColors.brandPrimary.opacity(0.08),
                    ViraColors.brandIndigo.opacity(0.03),
                    Color.clear
                ],
                center: .topTrailing,
                startRadius: 10,
                endRadius: 340
            )
            .allowsHitTesting(false)

            if cornerRadius > 0 {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [ViraColors.topHighlight, ViraColors.hairlineBorder],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1
                    )
                    .allowsHitTesting(false)
            }
        }
    }
}

// MARK: - Brand Mark Emblem

public struct ViraMark: View {
    public let size: CGFloat

    public init(size: CGFloat = 24) {
        self.size = size
    }

    public var body: some View {
        let radius = size * 0.28
        ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [ViraColors.brandPrimary, ViraColors.brandDeep],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .shadow(color: ViraColors.brandPrimary.opacity(0.28), radius: size * 0.22, x: 0, y: size * 0.08)

            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(Color.white.opacity(0.28), lineWidth: max(0.75, size * 0.03))

            Image(systemName: "text.badge.checkmark")
                .font(.system(size: size * 0.50, weight: .semibold))
                .foregroundStyle(.white)
                .symbolRenderingMode(.hierarchical)
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Keycap Badge

public struct ViraKeycap: View {
    public let text: String
    public let prominent: Bool

    public init(_ text: String, prominent: Bool = false) {
        self.text = text
        self.prominent = prominent
    }

    public var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold, design: .rounded))
            .foregroundStyle(prominent ? Color.white.opacity(0.92) : Color.secondary)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(
                RoundedRectangle(cornerRadius: ViraDesignRadii.keycap, style: .continuous)
                    .fill(prominent ? Color.white.opacity(0.22) : ViraColors.controlTrack)
            )
            .overlay(
                RoundedRectangle(cornerRadius: ViraDesignRadii.keycap, style: .continuous)
                    .strokeBorder(prominent ? Color.white.opacity(0.18) : ViraColors.hairlineBorder, lineWidth: 0.5)
            )
    }
}

// MARK: - Hover Helper (No @State Macro)

@MainActor
public final class HoverState: ObservableObject {
    @Published public var isHovered: Bool = false
    public init() {}
}

@MainActor
public final class ViraBoolState: ObservableObject {
    @Published public var value: Bool = false
    public init(_ initial: Bool = false) {
        self.value = initial
    }
}

public struct ViraHoverSurfaceModifier: ViewModifier {
    @StateObject private var hover = HoverState()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    public let cornerRadius: CGFloat
    public let hoverFill: Color

    public init(cornerRadius: CGFloat = ViraDesignRadii.button, hoverFill: Color = ViraColors.surfaceHover) {
        self.cornerRadius = cornerRadius
        self.hoverFill = hoverFill
    }

    public func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(hover.isHovered ? hoverFill : Color.clear)
            )
            .onHover { inside in
                if reduceMotion {
                    hover.isHovered = inside
                } else {
                    withAnimation(ViraMotion.tactilePress) {
                        hover.isHovered = inside
                    }
                }
            }
    }
}

extension View {
    public func viraHoverSurface(cornerRadius: CGFloat = ViraDesignRadii.button, hoverFill: Color = ViraColors.surfaceHover) -> some View {
        modifier(ViraHoverSurfaceModifier(cornerRadius: cornerRadius, hoverFill: hoverFill))
    }
}

// MARK: - Tactile Button Styles

public struct ViraPrimaryButtonStyle: ButtonStyle {
    @StateObject private var hover = HoverState()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: ViraDesignRadii.button, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                ViraColors.brandPrimary.opacity(hover.isHovered ? 0.94 : 1.0),
                                ViraColors.brandDeep
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .shadow(
                        color: ViraColors.brandDeep.opacity(isEnabled ? (hover.isHovered ? 0.34 : 0.22) : 0),
                        radius: hover.isHovered ? 8 : 5,
                        x: 0,
                        y: 2
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: ViraDesignRadii.button, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.24), lineWidth: 0.8)
            )
            .opacity(isEnabled ? 1.0 : 0.45)
            .scaleEffect(configuration.isPressed ? 0.965 : 1.0)
            .animation(reduceMotion ? nil : ViraMotion.tactilePress, value: configuration.isPressed)
            .onHover { inside in
                if reduceMotion {
                    hover.isHovered = inside
                } else {
                    withAnimation(ViraMotion.tactilePress) {
                        hover.isHovered = inside
                    }
                }
            }
    }
}

public struct ViraSecondaryButtonStyle: ButtonStyle {
    @StateObject private var hover = HoverState()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled
    public let quiet: Bool

    public init(quiet: Bool = false) {
        self.quiet = quiet
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(quiet ? Color.secondary : Color.primary)
            .padding(.horizontal, quiet ? 10 : 11)
            .padding(.vertical, 6.5)
            .background(
                RoundedRectangle(cornerRadius: ViraDesignRadii.button, style: .continuous)
                    .fill(
                        quiet
                            ? (hover.isHovered ? ViraColors.surfaceHover : Color.clear)
                            : (hover.isHovered ? ViraColors.activeThumb : ViraColors.controlTrack)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: ViraDesignRadii.button, style: .continuous)
                    .strokeBorder(
                        quiet
                            ? Color.clear
                            : (hover.isHovered ? ViraColors.inputHoverBorder : ViraColors.hairlineBorder),
                        lineWidth: 0.85
                    )
            )
            .opacity(isEnabled ? 1.0 : 0.45)
            .scaleEffect(configuration.isPressed ? 0.965 : 1.0)
            .animation(reduceMotion ? nil : ViraMotion.tactilePress, value: configuration.isPressed)
            .onHover { inside in
                if reduceMotion {
                    hover.isHovered = inside
                } else {
                    withAnimation(ViraMotion.tactilePress) {
                        hover.isHovered = inside
                    }
                }
            }
    }
}

public struct ViraIconButtonStyle: ButtonStyle {
    @StateObject private var hover = HoverState()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    public let size: CGFloat

    public init(size: CGFloat = 28) {
        self.size = size
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(width: size, height: size)
            .background(
                Circle()
                    .fill(hover.isHovered ? Color.primary.opacity(0.09) : Color.primary.opacity(0.03))
            )
            .overlay(
                Circle()
                    .strokeBorder(hover.isHovered ? ViraColors.hairlineBorder : Color.clear, lineWidth: 0.75)
            )
            .scaleEffect(configuration.isPressed ? 0.92 : 1.0)
            .animation(reduceMotion ? nil : ViraMotion.tactilePress, value: configuration.isPressed)
            .onHover { inside in
                if reduceMotion {
                    hover.isHovered = inside
                } else {
                    withAnimation(ViraMotion.tactilePress) {
                        hover.isHovered = inside
                    }
                }
            }
    }
}

// MARK: - Streaming Aura Border

public struct StreamingAuraBorder: View {
    public let isActive: Bool
    public let cornerRadius: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(isActive: Bool, cornerRadius: CGFloat = ViraDesignRadii.panel) {
        self.isActive = isActive
        self.cornerRadius = cornerRadius
    }

    public var body: some View {
        if isActive {
            if reduceMotion {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(ViraColors.brandPrimary.opacity(0.65), lineWidth: 1.6)
                    .allowsHitTesting(false)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { context in
                    let angle = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3.0) / 3.0 * 360.0
                    ZStack {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(
                                AngularGradient(
                                    gradient: Gradient(colors: [
                                        ViraColors.brandPrimary,
                                        ViraColors.brandIndigo,
                                        ViraColors.brandDeep.opacity(0.35),
                                        ViraColors.brandPrimary
                                    ]),
                                    center: .center,
                                    angle: .degrees(angle)
                                ),
                                lineWidth: 1.8
                            )

                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(ViraColors.brandPrimary.opacity(0.22), lineWidth: 4)
                            .blur(radius: 4)
                    }
                    .allowsHitTesting(false)
                }
                .transition(.opacity)
            }
        } else {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(ViraColors.hairlineBorder, lineWidth: 1)
                .allowsHitTesting(false)
        }
    }
}

// MARK: - Clean Card Container

public struct SettingsCard<Content: View>: View {
    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: ViraDesignSpacing.md) {
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: ViraDesignRadii.card, style: .continuous)
                .fill(ViraColors.cardSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: ViraDesignRadii.card, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [ViraColors.topHighlight.opacity(0.65), ViraColors.hairlineBorder],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.9
                )
        )
    }
}

// MARK: - Modern Inputs & Dropdown Controls

private final class ViraSingleLineNSTextField: NSTextField {
    override var intrinsicContentSize: NSSize {
        var size = super.intrinsicContentSize
        size.width = NSView.noIntrinsicMetric
        return size
    }
}

private final class ViraSingleLineNSSecureTextField: NSSecureTextField {
    override var intrinsicContentSize: NSSize {
        var size = super.intrinsicContentSize
        size.width = NSView.noIntrinsicMetric
        return size
    }
}

public struct ViraAppKitTextField: NSViewRepresentable {
    @Binding public var text: String
    public let placeholder: String
    public let isSecure: Bool
    public let isMonospace: Bool
    public let forceLTRWhenNonEmpty: Bool
    public let fontSize: CGFloat
    public let isRTL: Bool
    public let focusRequestID: Int
    public let onFocusChange: ((Bool) -> Void)?
    public let onCommit: (() -> Void)?
    public let onMoveUp: (() -> Void)?
    public let onMoveDown: (() -> Void)?

    public init(
        text: Binding<String>,
        placeholder: String,
        isSecure: Bool = false,
        isMonospace: Bool = false,
        forceLTRWhenNonEmpty: Bool = false,
        fontSize: CGFloat = 12.5,
        isRTL: Bool = true,
        focusRequestID: Int = 0,
        onFocusChange: ((Bool) -> Void)? = nil,
        onCommit: (() -> Void)? = nil,
        onMoveUp: (() -> Void)? = nil,
        onMoveDown: (() -> Void)? = nil
    ) {
        self._text = text
        self.placeholder = placeholder
        self.isSecure = isSecure
        self.isMonospace = isMonospace
        self.forceLTRWhenNonEmpty = forceLTRWhenNonEmpty
        self.fontSize = fontSize
        self.isRTL = isRTL
        self.focusRequestID = focusRequestID
        self.onFocusChange = onFocusChange
        self.onCommit = onCommit
        self.onMoveUp = onMoveUp
        self.onMoveDown = onMoveDown
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    public func makeNSView(context: Context) -> NSTextField {
        let field: NSTextField = isSecure ? ViraSingleLineNSSecureTextField() : ViraSingleLineNSTextField()
        field.delegate = context.coordinator
        field.isBordered = false
        field.isBezeled = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.usesSingleLineMode = true
        field.maximumNumberOfLines = 1
        field.lineBreakMode = .byTruncatingHead
        if let cell = field.cell as? NSTextFieldCell {
            cell.isScrollable = true
            cell.wraps = false
        }
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        applyConfiguration(to: field)
        field.stringValue = text
        context.coordinator.lastFocusRequestID = focusRequestID
        return field
    }

    public func updateNSView(_ nsView: NSTextField, context: Context) {
        context.coordinator.parent = self
        if !context.coordinator.isUpdatingFromAppKit && nsView.stringValue != text {
            nsView.stringValue = text
        }
        applyConfiguration(to: nsView)

        if context.coordinator.lastFocusRequestID != focusRequestID {
            context.coordinator.lastFocusRequestID = focusRequestID
            DispatchQueue.main.async { [weak nsView] in
                guard let nsView, let window = nsView.window else { return }
                window.makeFirstResponder(nsView)
                if let editor = nsView.currentEditor() as? NSTextView {
                    Self.applyFieldEditorStyle(editor, text: nsView.stringValue, parent: self)
                }
            }
        }
    }

    private func resolvedFont(for currentText: String) -> NSFont {
        if currentText.isEmpty {
            return ViraFont.nsFont(size: fontSize, weight: .regular)
        }
        if isMonospace {
            return NSFont.monospacedSystemFont(ofSize: fontSize, weight: .medium)
        }
        return ViraFont.nsFont(size: fontSize, weight: .regular)
    }

    private static func effectiveIsRTL(for currentText: String, parent: ViraAppKitTextField) -> Bool {
        let trimmed = currentText.trimmingCharacters(in: .whitespacesAndNewlines)
        if parent.forceLTRWhenNonEmpty && !trimmed.isEmpty {
            return false
        }
        if parent.isMonospace && !trimmed.isEmpty && !PersianNormalizer.containsPersian(trimmed) {
            return false
        }
        if trimmed.isEmpty {
            return parent.isRTL
        }
        if PersianNormalizer.containsPersian(trimmed) {
            return true
        }
        return false
    }

    private func applyConfiguration(to field: NSTextField) {
        let current = field.stringValue
        let effectiveRTL = Self.effectiveIsRTL(for: current, parent: self)
        let font = resolvedFont(for: current)

        field.font = font
        field.textColor = NSColor.labelColor
        field.alignment = effectiveRTL ? .right : .left
        field.baseWritingDirection = effectiveRTL ? .rightToLeft : .leftToRight
        field.userInterfaceLayoutDirection = effectiveRTL ? .rightToLeft : .leftToRight

        let placeholderStyle = NSMutableParagraphStyle()
        placeholderStyle.baseWritingDirection = isRTL ? .rightToLeft : .leftToRight
        placeholderStyle.alignment = isRTL ? .right : .left
        placeholderStyle.lineBreakMode = .byTruncatingTail

        field.placeholderAttributedString = NSAttributedString(
            string: placeholder,
            attributes: [
                .font: ViraFont.nsFont(size: fontSize, weight: .regular),
                .foregroundColor: NSColor.placeholderTextColor,
                .paragraphStyle: placeholderStyle
            ]
        )

        if let editor = field.currentEditor() as? NSTextView {
            Self.applyFieldEditorStyle(editor, text: current, parent: self)
        }
    }

    fileprivate static func applyFieldEditorStyle(
        _ editor: NSTextView,
        text: String,
        parent: ViraAppKitTextField
    ) {
        let effectiveRTL = effectiveIsRTL(for: text, parent: parent)
        let font = parent.resolvedFont(for: text)
        let style = NSMutableParagraphStyle()
        style.baseWritingDirection = effectiveRTL ? .rightToLeft : .leftToRight
        style.alignment = effectiveRTL ? .right : .left

        editor.baseWritingDirection = effectiveRTL ? .rightToLeft : .leftToRight
        editor.alignment = effectiveRTL ? .right : .left
        editor.defaultParagraphStyle = style
        editor.typingAttributes = [
            .font: font,
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: style
        ]
    }

    @MainActor
    public final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: ViraAppKitTextField
        var isUpdatingFromAppKit = false
        var lastFocusRequestID: Int = 0

        init(parent: ViraAppKitTextField) {
            self.parent = parent
        }

        public func controlTextDidBeginEditing(_ notification: Notification) {
            parent.onFocusChange?(true)
            if let editor = notification.userInfo?["NSFieldEditor"] as? NSTextView,
               let field = notification.object as? NSTextField {
                ViraAppKitTextField.applyFieldEditorStyle(editor, text: field.stringValue, parent: parent)
            }
        }

        public func controlTextDidEndEditing(_ notification: Notification) {
            parent.onFocusChange?(false)
        }

        public func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            let current = field.stringValue
            isUpdatingFromAppKit = true
            parent.text = current
            isUpdatingFromAppKit = false

            parent.applyConfiguration(to: field)
            if let editor = notification.userInfo?["NSFieldEditor"] as? NSTextView {
                ViraAppKitTextField.applyFieldEditorStyle(editor, text: current, parent: parent)
            }
        }

        public func control(
            _ control: NSControl,
            textView: NSTextView,
            doCommandBy commandSelector: Selector
        ) -> Bool {
            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                parent.onCommit?()
                return true
            }
            if commandSelector == #selector(NSResponder.moveUp(_:)), let onMoveUp = parent.onMoveUp {
                onMoveUp()
                return true
            }
            if commandSelector == #selector(NSResponder.moveDown(_:)), let onMoveDown = parent.onMoveDown {
                onMoveDown()
                return true
            }
            return false
        }
    }
}

public struct ViraTextField: View {
    public let placeholder: String
    @Binding public var text: String
    public let leadingIcon: String?
    public let isMonospace: Bool
    public let showsPasteButton: Bool
    public let showsClearButton: Bool
    public let onCommit: (() -> Void)?

    @StateObject private var hover = HoverState()
    @StateObject private var focusState = ViraBoolState()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection

    public init(
        _ placeholder: String,
        text: Binding<String>,
        leadingIcon: String? = nil,
        isMonospace: Bool = false,
        showsPasteButton: Bool = false,
        showsClearButton: Bool = true,
        onCommit: (() -> Void)? = nil
    ) {
        self.placeholder = placeholder
        self._text = text
        self.leadingIcon = leadingIcon
        self.isMonospace = isMonospace
        self.showsPasteButton = showsPasteButton
        self.showsClearButton = showsClearButton
        self.onCommit = onCommit
    }

    public var body: some View {
        let isFocused = focusState.value
        return HStack(spacing: 8) {
            if let leadingIcon {
                Image(systemName: leadingIcon)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(isFocused ? ViraColors.brandPrimary : Color.secondary)
                    .frame(width: 15)
            }

            ViraAppKitTextField(
                text: $text,
                placeholder: placeholder,
                isSecure: false,
                isMonospace: isMonospace,
                forceLTRWhenNonEmpty: isMonospace,
                fontSize: 12.5,
                isRTL: layoutDirection == .rightToLeft,
                onFocusChange: { focusState.value = $0 },
                onCommit: onCommit
            )
            .frame(maxWidth: .infinity, minHeight: 19, maxHeight: 20)

            if showsClearButton && !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .help(layoutDirection == .rightToLeft ? "پاک کردن" : "Clear")
            }

            if showsPasteButton {
                Button {
                    if let clip = NSPasteboard.general.string(forType: .string)?
                        .trimmingCharacters(in: .whitespacesAndNewlines),
                       !clip.isEmpty {
                        text = clip
                    }
                } label: {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(Color.secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 3)
                        .background(
                            RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                                .fill(Color.primary.opacity(0.06))
                        )
                }
                .buttonStyle(.plain)
                .help(layoutDirection == .rightToLeft ? "چسباندن از کلیپ‌بورد (⌘V / ⌃V)" : "Paste from clipboard (⌘V / ⌃V)")
            }
        }
        .padding(.horizontal, 10.5)
        .padding(.vertical, 7.5)
        .background(
            RoundedRectangle(cornerRadius: ViraDesignRadii.input, style: .continuous)
                .fill(ViraColors.inputBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: ViraDesignRadii.input, style: .continuous)
                .strokeBorder(
                    isFocused
                        ? ViraColors.brandPrimary.opacity(0.85)
                        : (hover.isHovered ? ViraColors.inputHoverBorder : ViraColors.hairlineBorder),
                    lineWidth: isFocused ? 1.4 : 0.9
                )
        )
        .shadow(color: isFocused ? ViraColors.inputFocusRing : Color.clear, radius: 4, x: 0, y: 0)
        .animation(reduceMotion ? nil : ViraMotion.tactilePress, value: isFocused)
        .onHover { inside in
            hover.isHovered = inside
        }
    }
}

public struct ViraSecureField: View {
    public let placeholder: String
    @Binding public var text: String
    public let leadingIcon: String?
    @Binding public var isRevealed: Bool
    public let showsPasteButton: Bool
    public let onCommit: (() -> Void)?

    @StateObject private var hover = HoverState()
    @StateObject private var focusState = ViraBoolState()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection

    public init(
        _ placeholder: String,
        text: Binding<String>,
        isRevealed: Binding<Bool>,
        leadingIcon: String? = "key.fill",
        showsPasteButton: Bool = false,
        onCommit: (() -> Void)? = nil
    ) {
        self.placeholder = placeholder
        self._text = text
        self._isRevealed = isRevealed
        self.leadingIcon = leadingIcon
        self.showsPasteButton = showsPasteButton
        self.onCommit = onCommit
    }

    public var body: some View {
        let isFocused = focusState.value
        return HStack(spacing: 8) {
            if let leadingIcon {
                Image(systemName: leadingIcon)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(isFocused ? ViraColors.brandPrimary : Color.secondary)
                    .frame(width: 15)
            }

            ViraAppKitTextField(
                text: $text,
                placeholder: placeholder,
                isSecure: !isRevealed,
                isMonospace: true,
                forceLTRWhenNonEmpty: true,
                fontSize: 12.5,
                isRTL: layoutDirection == .rightToLeft,
                onFocusChange: { focusState.value = $0 },
                onCommit: onCommit
            )
            .id(isRevealed)
            .frame(maxWidth: .infinity, minHeight: 19, maxHeight: 20)

            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .help(layoutDirection == .rightToLeft ? "پاک کردن" : "Clear")
            }

            Button {
                isRevealed.toggle()
            } label: {
                Image(systemName: isRevealed ? "eye.slash" : "eye")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 20, height: 20)
            }
            .buttonStyle(.plain)
            .help(isRevealed ? (layoutDirection == .rightToLeft ? "مخفی کردن" : "Hide") : (layoutDirection == .rightToLeft ? "نمایش" : "Reveal"))

            if showsPasteButton {
                Button {
                    if let clip = NSPasteboard.general.string(forType: .string)?
                        .trimmingCharacters(in: .whitespacesAndNewlines),
                       !clip.isEmpty {
                        text = clip
                    }
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "doc.on.clipboard")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(layoutDirection == .rightToLeft ? "چسباندن" : "Paste")
                            .font(ViraFont.ui(size: 10.5, weight: .semibold))
                    }
                    .foregroundStyle(ViraColors.brandPrimary)
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 3.5)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(ViraColors.brandPrimary.opacity(0.12))
                    )
                }
                .buttonStyle(.plain)
                .help(layoutDirection == .rightToLeft ? "چسباندن از کلیپ‌بورد (⌘V / ⌃V)" : "Paste from clipboard (⌘V / ⌃V)")
            }
        }
        .padding(.horizontal, 10.5)
        .padding(.vertical, 7.5)
        .background(
            RoundedRectangle(cornerRadius: ViraDesignRadii.input, style: .continuous)
                .fill(ViraColors.inputBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: ViraDesignRadii.input, style: .continuous)
                .strokeBorder(
                    isFocused
                        ? ViraColors.brandPrimary.opacity(0.85)
                        : (hover.isHovered ? ViraColors.inputHoverBorder : ViraColors.hairlineBorder),
                    lineWidth: isFocused ? 1.4 : 0.9
                )
        )
        .shadow(color: isFocused ? ViraColors.inputFocusRing : Color.clear, radius: 4, x: 0, y: 0)
        .animation(reduceMotion ? nil : ViraMotion.tactilePress, value: isFocused)
        .onHover { inside in
            hover.isHovered = inside
        }
    }
}

private struct ViraSelectOptionRow: View {
    let title: String
    let isSelected: Bool
    let isMonospace: Bool
    let dotColor: Color?
    let action: () -> Void

    @StateObject private var hover = HoverState()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let dotColor {
                    Circle()
                        .fill(dotColor)
                        .frame(width: 6.5, height: 6.5)
                }

                Text(title)
                    .font(
                        isMonospace
                            ? ViraFont.mono(size: 12)
                            : ViraFont.ui(size: 12.5, weight: isSelected ? .semibold : .medium)
                    )
                    .foregroundStyle(isSelected ? ViraColors.brandPrimary : Color.primary)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(ViraColors.brandPrimary)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6.5)
            .background(
                RoundedRectangle(cornerRadius: ViraDesignRadii.row, style: .continuous)
                    .fill(
                        isSelected
                            ? ViraColors.brandTint
                            : (hover.isHovered ? ViraColors.surfaceHover : Color.clear)
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in
            if reduceMotion {
                hover.isHovered = inside
            } else {
                withAnimation(ViraMotion.tactilePress) {
                    hover.isHovered = inside
                }
            }
        }
    }
}

public struct ViraDropdownSelect<Option: Hashable>: View {
    public enum Style {
        case standard
        case capsuleCompact
    }

    public let options: [Option]
    @Binding public var selection: Option
    public let title: (Option) -> String
    public let triggerTitle: ((Option) -> String)?
    public let leadingIcon: String?
    public let style: Style
    public let isMonospace: Bool
    public let badgeDotColor: ((Option) -> Color?)?

    @StateObject private var openState = ViraBoolState()
    @StateObject private var hover = HoverState()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection

    public init(
        options: [Option],
        selection: Binding<Option>,
        leadingIcon: String? = nil,
        style: Style = .standard,
        isMonospace: Bool = false,
        badgeDotColor: ((Option) -> Color?)? = nil,
        triggerTitle: ((Option) -> String)? = nil,
        title: @escaping (Option) -> String
    ) {
        self.options = options
        self._selection = selection
        self.leadingIcon = leadingIcon
        self.style = style
        self.isMonospace = isMonospace
        self.badgeDotColor = badgeDotColor
        self.triggerTitle = triggerTitle
        self.title = title
    }

    private var cornerRadius: CGFloat {
        ViraDesignRadii.button
    }

    public var body: some View {
        let isOpen = openState.value
        return Button {
            openState.value.toggle()
        } label: {
            HStack(spacing: 6) {
                if let leadingIcon {
                    Image(systemName: leadingIcon)
                        .font(.system(size: style == .capsuleCompact ? 10.5 : 11.5, weight: .semibold))
                        .foregroundStyle(ViraColors.brandPrimary)
                }

                if let dot = badgeDotColor?(selection) {
                    Circle()
                        .fill(dot)
                        .frame(width: 6.5, height: 6.5)
                }

                Text((triggerTitle ?? title)(selection))
                    .font(
                        isMonospace
                            ? ViraFont.mono(size: style == .capsuleCompact ? 11 : 11.5)
                            : ViraFont.ui(size: style == .capsuleCompact ? 11.5 : 12.5, weight: .medium)
                    )
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                if style == .standard {
                    Spacer(minLength: 4)
                }

                Image(systemName: "chevron.down")
                    .font(.system(size: style == .capsuleCompact ? 8.5 : 9.5, weight: .semibold))
                    .foregroundStyle(isOpen ? ViraColors.brandPrimary : .secondary)
                    .rotationEffect(.degrees(isOpen ? 180 : 0))
            }
            .padding(.horizontal, style == .capsuleCompact ? 9.5 : 10.5)
            .padding(.vertical, style == .capsuleCompact ? 5 : 6.5)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        isOpen || hover.isHovered
                            ? ViraColors.activeThumb
                            : (style == .capsuleCompact ? ViraColors.controlTrack : ViraColors.inputBackground)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        isOpen
                            ? ViraColors.brandPrimary.opacity(0.8)
                            : (hover.isHovered ? ViraColors.inputHoverBorder : ViraColors.hairlineBorder),
                        lineWidth: isOpen ? 1.2 : 0.9
                    )
            )
            .shadow(color: isOpen ? ViraColors.inputFocusRing : Color.clear, radius: 3.5, x: 0, y: 0)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in
            if reduceMotion {
                hover.isHovered = inside
            } else {
                withAnimation(ViraMotion.tactilePress) {
                    hover.isHovered = inside
                }
            }
        }
        .popover(isPresented: $openState.value, arrowEdge: .bottom) {
            popoverOptionsList
                .environment(\.layoutDirection, layoutDirection)
        }
    }

    @ViewBuilder
    private var popoverOptionsList: some View {
        let list = VStack(spacing: 3) {
            ForEach(options, id: \.self) { option in
                let isSelected = selection == option
                ViraSelectOptionRow(
                    title: title(option),
                    isSelected: isSelected,
                    isMonospace: isMonospace,
                    dotColor: badgeDotColor?(option)
                ) {
                    if reduceMotion {
                        selection = option
                    } else {
                        withAnimation(ViraMotion.snappySpring) {
                            selection = option
                        }
                    }
                    openState.value = false
                }
            }
        }
        .padding(6)

        if options.count > 8 {
            ScrollView {
                list
            }
            .frame(minWidth: style == .capsuleCompact ? 165 : 200, maxHeight: 260)
        } else {
            list
                .frame(minWidth: style == .capsuleCompact ? 165 : 200)
        }
    }
}

public struct ViraActionPopoverRow: View {
    public let title: String
    public let systemImage: String?
    public let isDestructive: Bool
    public let isMonospace: Bool
    public let action: () -> Void

    @StateObject private var hover = HoverState()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        title: String,
        systemImage: String? = nil,
        isDestructive: Bool = false,
        isMonospace: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.isDestructive = isDestructive
        self.isMonospace = isMonospace
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(isDestructive ? Color.red : ViraColors.brandPrimary)
                        .frame(width: 15)
                }

                Text(title)
                    .font(isMonospace ? ViraFont.mono(size: 11.5) : ViraFont.ui(size: 12, weight: .medium))
                    .foregroundStyle(isDestructive ? Color.red : Color.primary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: ViraDesignRadii.row, style: .continuous)
                    .fill(
                        hover.isHovered
                            ? (isDestructive ? ViraColors.errorBackground : ViraColors.surfaceHover)
                            : Color.clear
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in
            if reduceMotion {
                hover.isHovered = inside
            } else {
                withAnimation(ViraMotion.tactilePress) {
                    hover.isHovered = inside
                }
            }
        }
    }
}

public struct ViraUsageBar: View {
    public let progress: Double

    public init(progress: Double) {
        self.progress = min(max(progress, 0), 1)
    }

    private var fillColor: Color {
        if progress >= 0.95 {
            return .red
        } else if progress >= 0.75 {
            return ViraColors.warningAmber
        }
        return ViraColors.brandPrimary
    }

    public var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(ViraColors.controlTrack)
                Capsule()
                    .fill(fillColor)
                    .frame(width: max(progress > 0 ? 6 : 0, geo.size.width * progress))
            }
        }
        .frame(height: 7)
    }
}

// MARK: - Unified Status Pill & Banner

public struct ViraStatusPill: View {
    public enum Tone {
        case neutral
        case brand
        case success
        case warning
        case diffInsert
        case diffDelete
    }

    public let text: String
    public let tone: Tone
    public let prominent: Bool

    public init(_ text: String, tone: Tone = .neutral, prominent: Bool = false) {
        self.text = text
        self.tone = tone
        self.prominent = prominent
    }

    private var foreground: Color {
        switch tone {
        case .neutral: Color.secondary
        case .brand: ViraColors.brandPrimary
        case .success: ViraColors.successEmerald
        case .warning: ViraColors.warningAmber
        case .diffInsert: Color(nsColor: ViraColors.diffInsertForeground)
        case .diffDelete: Color(nsColor: ViraColors.diffDeleteForeground)
        }
    }

    private var background: Color {
        switch tone {
        case .neutral: ViraColors.controlTrack
        case .brand: ViraColors.brandTint
        case .success: ViraColors.successBackground
        case .warning: ViraColors.warningBackground
        case .diffInsert: Color(nsColor: ViraColors.diffInsertBackground)
        case .diffDelete: Color(nsColor: ViraColors.diffDeleteBackground)
        }
    }

    public var body: some View {
        Text(text)
            .font(ViraFont.ui(size: prominent ? 10.5 : 9.5, weight: tone == .neutral ? .medium : .semibold))
            .foregroundStyle(foreground)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2)
            .background(Capsule().fill(background))
            .contentTransition(.numericText())
    }
}

public struct ViraBanner<Trailing: View>: View {
    public enum Tone {
        case info
        case warning
        case error
    }

    public let tone: Tone
    public let icon: String
    public let message: String
    private let trailing: Trailing

    public init(
        tone: Tone = .info,
        icon: String,
        message: String,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.tone = tone
        self.icon = icon
        self.message = message
        self.trailing = trailing()
    }

    private var iconColor: Color {
        switch tone {
        case .info: ViraColors.brandPrimary
        case .warning: ViraColors.warningAmber
        case .error: ViraColors.errorForeground
        }
    }

    private var textColor: Color {
        switch tone {
        case .info: Color.secondary
        case .warning, .error: Color.primary
        }
    }

    private var fillColor: Color {
        switch tone {
        case .info: ViraColors.controlTrack
        case .warning: ViraColors.warningBackground
        case .error: ViraColors.errorBackground
        }
    }

    private var borderColor: Color {
        switch tone {
        case .info: ViraColors.hairlineBorder
        case .warning: ViraColors.warningAmber.opacity(0.32)
        case .error: ViraColors.errorForeground.opacity(0.32)
        }
    }

    public var body: some View {
        HStack(spacing: ViraDesignSpacing.sm) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(iconColor)

            Text(message)
                .font(ViraFont.ui(size: 11.5))
                .foregroundStyle(textColor)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: ViraDesignSpacing.xs)

            trailing
        }
        .padding(.horizontal, ViraDesignSpacing.md)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: ViraDesignRadii.input, style: .continuous)
                .fill(fillColor)
        )
        .overlay(
            RoundedRectangle(cornerRadius: ViraDesignRadii.input, style: .continuous)
                .strokeBorder(borderColor, lineWidth: 0.85)
        )
    }
}
