import SwiftUI
import ViraMatnCore

@MainActor
final class CardLayoutState: ObservableObject {
    @Published var maxHeight: CGFloat = EditorCardView.maxHeight
    /// The latest natural height, readable right after a layout pass.
    var measuredHeight: CGFloat?
}

/// Reports the card's natural height, up to a limit, and lays the card out in the height the
/// window has right now. While the window springs to a new height, the buttons travel with its
/// edge and only the text area stretches.
private struct CardFitLayout: Layout {
    let width: CGFloat
    let maxHeight: CGFloat
    let state: CardLayoutState
    let onHeight: @MainActor @Sendable (CGFloat) -> Void

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: width, height: proposal.height ?? naturalHeight(of: subviews))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let height = naturalHeight(of: subviews)
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: width, height: bounds.height))
        MainActor.assumeIsolated { state.measuredHeight = height }
        // Resizing the window during its own layout pass is not allowed, so report afterwards.
        DispatchQueue.main.async { onHeight(height) }
    }

    private func naturalHeight(of subviews: Subviews) -> CGFloat {
        let fitting = subviews.first?.sizeThatFits(ProposedViewSize(width: width, height: nil)).height ?? 0
        return min(ceil(fitting), maxHeight)
    }
}

/// The compact card: result first, one main action, everything else behind ⋯.
struct EditorCardView: View {
    static let width: CGFloat = 440
    static let maxHeight: CGFloat = 460

    @Bindable var viewModel: SessionViewModel
    @ObservedObject var layout: CardLayoutState
    let onHeight: @MainActor @Sendable (CGFloat) -> Void

    private var lang: AppLanguage { viewModel.settings.appLanguage }

    var body: some View {
        CardFitLayout(width: Self.width, maxHeight: layout.maxHeight, state: layout, onHeight: onHeight) {
            VStack(spacing: 0) {
                CardHeader(viewModel: viewModel)
                CardText(viewModel: viewModel)
                    .frame(maxHeight: .infinity, alignment: .top)
                CardStatusRow(viewModel: viewModel)
                CardChips(viewModel: viewModel)
                CardFooter(viewModel: viewModel)
            }
            .background(GlassWindowBackground(material: .hudWindow, cornerRadius: ViraDesignRadii.window))
            .clipShape(RoundedRectangle(cornerRadius: ViraDesignRadii.window, style: .continuous))
        }
        .ignoresSafeArea()
        .environment(\.layoutDirection, lang.layoutDirection)
        .onChange(of: viewModel.isStreaming) { _, isStreaming in
            guard !isStreaming, viewModel.errorMessage == nil else { return }
            AccessibilityNotification.Announcement(CardHeader.title(for: viewModel)).post()
        }
    }
}

// MARK: - Header

private struct CardHeader: View {
    @Bindable var viewModel: SessionViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var lang: AppLanguage { viewModel.settings.appLanguage }

    @MainActor
    static func title(for viewModel: SessionViewModel) -> String {
        let lang = viewModel.settings.appLanguage
        if viewModel.isStreaming { return L10n.workingTitle(lang) }
        if viewModel.isScratchpadMode { return L10n.newTextTitle(lang) }
        if !viewModel.hasChanges { return L10n.noChangesTitle(lang) }
        return L10n.changesTitle(viewModel.changeCount, lang)
    }

    /// Model details stay out of the card but remain one hover away.
    private var details: String {
        let source = viewModel.usedAI ? (viewModel.activeModelLabel ?? "AI") : L10n.offlineTitle(lang)
        return [source, viewModel.servedFromCache ? L10n.cachedBadge(lang) : nil, viewModel.fallbackNotice]
            .compactMap(\.self)
            .joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: 8) {
            ViraMark(size: 20)
                .accessibilityHidden(true)

            Text(Self.title(for: viewModel))
                .font(ViraFont.ui(size: 12.5, weight: .semibold))
                .lineLimit(1)
                .contentTransition(.opacity)
                .help(details)

            if viewModel.isStreaming {
                ProgressView()
                    .controlSize(.mini)
                    .accessibilityHidden(true)
                    .transition(.opacity)
            }

            Spacer(minLength: 8)

            ViraDropdownSelect(
                options: ToneMode.allCases,
                selection: Binding(
                    get: { viewModel.selectedTone },
                    set: { viewModel.selectTone($0) }
                ),
                style: .capsuleCompact
            ) { L10n.toneTitle($0, lang: lang) }
                .fixedSize()
                .disabled(viewModel.isNormalizeOnlyMode)
                .opacity(viewModel.isNormalizeOnlyMode ? 0.45 : 1)
                .accessibilityLabel("\(L10n.toneMenuTitle(lang)): \(L10n.toneTitle(viewModel.selectedTone, lang: lang))")

            moreMenu

            Button {
                viewModel.onClosePanel?()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(ViraIconButtonStyle(size: 24))
            .accessibilityLabel(L10n.closeAction(lang))
            .help(L10n.closeAction(lang))
        }
        .padding(.horizontal, 12)
        .padding(.top, 10)
        .padding(.bottom, 4)
        .animation(reduceMotion ? nil : ViraMotion.snappySpring, value: Self.title(for: viewModel))
    }

    private var moreMenu: some View {
        Menu {
            if !viewModel.isScratchpadMode {
                Picker(L10n.viewMenuTitle(lang), selection: $viewModel.viewMode) {
                    Text(L10n.changesView(lang)).tag(EditorViewMode.diff)
                    Text(L10n.finalView(lang)).tag(EditorViewMode.clean)
                    Text(L10n.compareView(lang)).tag(EditorViewMode.overview)
                }
                .pickerStyle(.menu)
            }

            Picker(L10n.pronounMenuTitle(lang), selection: Binding(
                get: { viewModel.selectedPronoun },
                set: { viewModel.selectPronoun($0) }
            )) {
                ForEach(PronounLevel.allCases) { Text(L10n.pronounTitle($0, lang: lang)).tag($0) }
            }
            .pickerStyle(.menu)
            .disabled(viewModel.isNormalizeOnlyMode)

            Picker(L10n.taarofMenuTitle(lang), selection: Binding(
                get: { viewModel.selectedTaarof },
                set: { viewModel.selectTaarof($0) }
            )) {
                ForEach(TaarofLevel.allCases) { Text(L10n.taarofTitle($0, lang: lang)).tag($0) }
            }
            .pickerStyle(.menu)
            .disabled(viewModel.isNormalizeOnlyMode)

            Divider()

            Toggle(L10n.offlineOnlyToggle(lang), isOn: Binding(
                get: { viewModel.isNormalizeOnlyMode },
                set: { _ in viewModel.toggleNormalizeOnlyMode() }
            ))

            Button(L10n.openSettings(lang)) { viewModel.onOpenSettings?() }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 12.5, weight: .semibold))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .frame(width: 24, height: 24)
        .accessibilityLabel(L10n.moreOptions(lang))
        .help(L10n.moreOptions(lang))
    }
}

// MARK: - Text

private struct CardText: View {
    @Bindable var viewModel: SessionViewModel

    private var lang: AppLanguage { viewModel.settings.appLanguage }

    private var editable: EditorDisplayContent {
        .editable(
            Binding(get: { viewModel.refinedText }, set: { viewModel.updateScratchpadText($0) }),
            placeholder: L10n.scratchpadHint(lang)
        )
    }

    var body: some View {
        Group {
            if viewModel.isStreaming {
                text(.readOnly(viewModel.displayText), isWaiting: viewModel.streamingPreview?.isEmpty != false)
            } else if viewModel.isScratchpadMode {
                text(editable, minHeight: 120)
            } else {
                switch viewModel.viewMode {
                case .diff:
                    text(.diff(viewModel.diffSegments))
                case .clean:
                    text(editable)
                case .overview:
                    VStack(alignment: .leading, spacing: 2) {
                        caption(L10n.originalSectionTitle(lang))
                        text(.readOnly(viewModel.originalText))
                        Divider().opacity(0.4).padding(.horizontal, 12)
                        caption(L10n.fixedSectionTitle(lang))
                        text(editable)
                    }
                }
            }
        }
    }

    private func text(
        _ content: EditorDisplayContent,
        minHeight: CGFloat = 48,
        isWaiting: Bool = false
    ) -> some View {
        RTLDiffTextView(content: content, fontSize: 14.5, minHeight: minHeight, isWaiting: isWaiting) {
            viewModel.acceptAndReplace()
        }
        .padding(.horizontal, 4)
    }

    private func caption(_ title: String) -> some View {
        Text(title)
            .font(ViraFont.ui(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 16)
            .padding(.top, 4)
    }
}

// MARK: - Status

/// At most one message at a time, the most urgent first.
private struct CardStatusRow: View {
    @Bindable var viewModel: SessionViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var lang: AppLanguage { viewModel.settings.appLanguage }

    var body: some View {
        content
            .transition(.opacity.combined(with: .offset(y: reduceMotion ? 0 : 6)))
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
            .animation(reduceMotion ? nil : ViraMotion.snappySpring, value: messageKey)
    }

    /// Changes whenever another message takes the row.
    private var messageKey: String {
        [
            viewModel.errorMessage,
            viewModel.appWithoutAccess,
            viewModel.notice,
            viewModel.isBudgetPausedBannerVisible ? "budget" : nil,
            viewModel.isStreaming ? nil : viewModel.missingFacts.joined(),
            viewModel.isNormalizeOnlyMode ? "offline" : nil,
            viewModel.isStreaming ? nil : viewModel.activeCustomInstruction
        ].map { $0 ?? "-" }.joined(separator: "|")
    }

    @ViewBuilder
    private var content: some View {
        if let error = viewModel.errorMessage {
            ViraBanner(tone: .warning, icon: "exclamationmark.triangle.fill", message: error) {
                if viewModel.errorNeedsSettings {
                    action(L10n.openSettings(lang)) { openProviderSettings() }
                } else {
                    action(L10n.retry(lang)) { viewModel.regenerate() }
                }
            }
        } else if let app = viewModel.appWithoutAccess {
            ViraBanner(tone: .warning, icon: "hand.raised.fill", message: L10n.noAccessNotice(lang, app: app) + " " + MacPermission.steps(lang), lineLimit: nil) {
                action(L10n.openSettings(lang)) { viewModel.onOpenAccessibilitySettings?() }
            }
        } else if let notice = viewModel.notice {
            ViraBanner(tone: .info, icon: "doc.on.clipboard", message: notice) { EmptyView() }
        } else if viewModel.isBudgetPausedBannerVisible {
            ViraBanner(
                tone: .warning,
                icon: "gauge.with.dots.needle.67percent",
                message: L10n.dailyBudgetReachedBanner(
                    lang,
                    used: viewModel.budgetBannerCounts.used,
                    budget: viewModel.budgetBannerCounts.budget
                )
            ) {
                action(L10n.continueAnywayAction(lang)) { viewModel.continuePastBudget() }
            }
        } else if !viewModel.missingFacts.isEmpty, !viewModel.isStreaming {
            ViraBanner(
                tone: .warning,
                icon: "exclamationmark.magnifyingglass",
                message: L10n.missingFactsBanner(viewModel.missingFacts, lang)
            ) {
                action(L10n.runAgainAction(lang)) { viewModel.regenerate() }
            }
        } else if viewModel.isNormalizeOnlyMode {
            ViraBanner(tone: .info, icon: "bolt.shield", message: L10n.offlineOnlyNotice(lang)) {
                action(L10n.turnOnAIAction(lang)) { viewModel.toggleNormalizeOnlyMode() }
            }
        } else if !viewModel.isProviderConfigured {
            ViraBanner(
                tone: .info,
                icon: "key.fill",
                message: L10n.missingKeyBanner(lang, provider: viewModel.settings.selectedProvider)
            ) {
                action(L10n.openSettings(lang)) { openProviderSettings() }
            }
        } else if let instruction = viewModel.activeCustomInstruction, !viewModel.isStreaming {
            ViraBanner(tone: .info, icon: "sparkles", message: instruction) {
                action(L10n.resetToOriginalAction(lang)) { viewModel.resetCustomInstructions() }
            }
        }
    }

    private func openProviderSettings() {
        viewModel.settingsUI.selectedTab = .essentials
        viewModel.onOpenSettings?()
    }

    private func action(_ title: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Text(title).font(ViraFont.ui(size: 11.5, weight: .semibold))
        }
        .buttonStyle(ViraSecondaryButtonStyle())
        .fixedSize()
    }
}

// MARK: - Chips and prompt field

private struct CardChips: View {
    @Bindable var viewModel: SessionViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var lang: AppLanguage { viewModel.settings.appLanguage }

    private var isEmptyDraft: Bool {
        viewModel.isScratchpadMode && viewModel.activeResultText.isEmpty
    }

    var body: some View {
        if !viewModel.isNormalizeOnlyMode, viewModel.isProviderConfigured {
            Group {
                if viewModel.isPromptBarOpen || (isEmptyDraft && !viewModel.isStreaming) {
                    promptField.transition(.opacity)
                } else {
                    chips.transition(.opacity)
                }
            }
            .animation(reduceMotion ? nil : ViraMotion.snappySpring, value: viewModel.isPromptBarOpen)
            .padding(.horizontal, 12)
            .padding(.bottom, 10)
        } else if isEmptyDraft {
            HStack {
                chip(L10n.sampleTextAction(lang)) { viewModel.loadSampleText() }
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 10)
        }
    }

    private var chips: some View {
        HStack(spacing: 6) {
            ForEach([QuickModifier.proofreadOnly, .naturalFlow, .shorter]) { modifier in
                chip(
                    L10n.modifierChip(modifier, lang),
                    isOn: viewModel.activeModifiers.contains(modifier)
                ) { viewModel.toggleModifier(modifier) }
                    .help(L10n.modifierTitle(modifier, lang: lang))
            }
            chip(L10n.customInstructionAction(lang), icon: "pencil") { viewModel.focusPromptBar() }
                .help("\(L10n.customInstructionAction(lang)) (⌘L)")
            Spacer(minLength: 0)
        }
    }

    private func chip(
        _ title: String,
        icon: String? = nil,
        isOn: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let icon {
                    Image(systemName: icon).font(.system(size: 10, weight: .semibold))
                }
                Text(title)
                    .font(ViraFont.ui(size: 11.5, weight: isOn ? .semibold : .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(isOn ? ViraColors.brandPrimary : Color.secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(isOn ? ViraColors.brandTint : ViraColors.controlTrack))
            .overlay(Capsule().strokeBorder(isOn ? ViraColors.brandBorder : ViraColors.hairlineBorder, lineWidth: 0.8))
            .contentShape(Capsule())
            .animation(reduceMotion ? nil : ViraMotion.snappySpring, value: isOn)
        }
        .buttonStyle(ViraPressStyle())
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private var promptField: some View {
        let canSend = !viewModel.customPromptInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !viewModel.isStreaming
        return HStack(spacing: 8) {
            ViraAppKitTextField(
                text: $viewModel.customPromptInput,
                placeholder: L10n.promptBarPlaceholder(isDraftMode: isEmptyDraft, lang: lang),
                isSecure: false,
                isMonospace: false,
                forceLTRWhenNonEmpty: false,
                fontSize: 12.5,
                isRTL: lang.layoutDirection == .rightToLeft,
                focusRequestID: viewModel.promptFocusRequestID,
                onFocusChange: { viewModel.isPromptFieldFocused = $0 },
                onCommit: { if canSend { viewModel.submitCustomInstruction() } },
                onMoveUp: { viewModel.recallPreviousPrompt() },
                onMoveDown: { viewModel.recallNextPrompt() }
            )
            .frame(maxWidth: .infinity, minHeight: 20, maxHeight: 20)

            Button {
                viewModel.submitCustomInstruction()
            } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(canSend ? ViraColors.brandPrimary : Color.secondary.opacity(0.45))
            }
            .buttonStyle(.plain)
            .disabled(!canSend)
            .accessibilityLabel(L10n.promptBarSendTooltip(lang))
            .help(L10n.promptBarSendTooltip(lang))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: ViraDesignRadii.input, style: .continuous)
                .fill(ViraColors.inputBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: ViraDesignRadii.input, style: .continuous)
                .strokeBorder(
                    viewModel.isPromptFieldFocused ? ViraColors.brandPrimary.opacity(0.75) : ViraColors.hairlineBorder,
                    lineWidth: 1
                )
        )
    }
}

// MARK: - Footer

private struct CardFooter: View {
    @Bindable var viewModel: SessionViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var lang: AppLanguage { viewModel.settings.appLanguage }

    private var primaryTitle: String {
        if viewModel.mainActionCopies {
            return viewModel.recentlyCopied ? L10n.copiedAction(lang) : L10n.copyAction(lang)
        }
        return viewModel.hasChanges || viewModel.isStreaming ? L10n.replaceAction(lang) : L10n.closeAction(lang)
    }

    private var primaryKey: String {
        // Plain Return types a new line while the text is editable.
        viewModel.isScratchpadMode || viewModel.viewMode != .diff ? "⌘⏎" : "⏎"
    }

    var body: some View {
        HStack(spacing: 6) {
            Button {
                viewModel.acceptAndReplace()
            } label: {
                HStack(spacing: 6) {
                    if viewModel.mainActionCopies, viewModel.recentlyCopied { checkmark }
                    Text(primaryTitle).font(ViraFont.ui(size: 12.5, weight: .semibold))
                    ViraKeycap(primaryKey, prominent: true).accessibilityHidden(true)
                }
            }
            .buttonStyle(ViraPrimaryButtonStyle())
            .disabled(!viewModel.canApplyResult)
            .fixedSize()

            if !viewModel.mainActionCopies {
                Button {
                    viewModel.copyActiveResult()
                } label: {
                    HStack(spacing: 5) {
                        if viewModel.recentlyCopied { checkmark.foregroundStyle(ViraColors.successEmerald) }
                        Text(L10n.copyAction(lang)).font(ViraFont.ui(size: 12, weight: .medium))
                    }
                }
                .buttonStyle(ViraSecondaryButtonStyle(quiet: true))
                .disabled(!viewModel.canApplyResult)
                .fixedSize()
                .help("⌘C")
            }

            if viewModel.usedAI && !viewModel.isStreaming && !viewModel.isNormalizeOnlyMode {
                Button {
                    viewModel.regenerate()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(ViraIconButtonStyle(size: 28))
                .accessibilityLabel(L10n.runAgainAction(lang))
                .help("\(L10n.runAgainAction(lang)) (⌘R)")
            }

            Spacer(minLength: 6)

            if viewModel.isStreaming {
                secondary(L10n.stopStreaming(lang)) { viewModel.cancelStreaming() }
            } else if offersAI {
                secondary(L10n.refineWithAIAction(lang)) { viewModel.runAIRefinement() }
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
        .animation(reduceMotion ? nil : ViraMotion.snappySpring, value: viewModel.recentlyCopied)
        .animation(reduceMotion ? nil : ViraMotion.snappySpring, value: viewModel.isStreaming)
    }

    private var checkmark: some View {
        Image(systemName: "checkmark")
            .font(.system(size: 10.5, weight: .bold))
            .transition(reduceMotion ? .opacity : .scale(scale: 0.3).combined(with: .opacity))
    }

    /// Shown whenever the text on screen has not been through the AI yet.
    private var offersAI: Bool {
        !viewModel.usedAI
            && !viewModel.isNormalizeOnlyMode
            && viewModel.isProviderConfigured
            && viewModel.errorMessage == nil
            && !viewModel.activeResultText.isEmpty
    }

    private func secondary(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(ViraFont.ui(size: 12, weight: .semibold))
        }
        .buttonStyle(ViraSecondaryButtonStyle())
        .fixedSize()
    }
}
