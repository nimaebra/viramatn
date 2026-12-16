import SwiftUI
import ViraMatnCore

public struct EditorPopoverView: View {
    @Bindable var viewModel: SessionViewModel
    @Namespace private var popoverNS
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var recentPromptsPopover = ViraBoolState()

    public init(viewModel: SessionViewModel) {
        self.viewModel = viewModel
    }

    private var lang: AppLanguage {
        viewModel.settings.appLanguage
    }

    public var body: some View {
        ZStack {
            GlassWindowBackground(material: .hudWindow, cornerRadius: 16)

            VStack(spacing: 10) {
                headerBar
                controlsDock
                editorCanvas
                if let error = viewModel.errorMessage {
                    errorBanner(error)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                } else if viewModel.isBudgetPausedBannerVisible {
                    budgetPausedBanner
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                } else if !viewModel.isProviderConfigured && !viewModel.isScratchpadMode {
                    missingProviderBanner
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                footerBar
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 12)
        }
        .frame(width: 660, height: 585)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .environment(\.layoutDirection, lang.layoutDirection)
        .animation(reduceMotion ? nil : ViraMotion.smoothSpring, value: viewModel.errorMessage)
        .animation(reduceMotion ? nil : ViraMotion.smoothSpring, value: viewModel.isBudgetPausedBannerVisible)
        .animation(reduceMotion ? nil : ViraMotion.smoothSpring, value: viewModel.isStreaming)
        .animation(reduceMotion ? nil : ViraMotion.smoothSpring, value: viewModel.toastMessage)
        .animation(reduceMotion ? nil : ViraMotion.snappySpring, value: viewModel.activeCustomInstruction)
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                ViraMark(size: 23)
                Text(L10n.appName(lang))
                    .font(ViraFont.ui(size: 14, weight: .bold))
            }

            if !viewModel.originalText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || viewModel.normalizerStats.totalFixes > 0 {
                normalizerBadgePill
            }

            Spacer(minLength: 6)

            if !viewModel.isScratchpadMode {
                viewModeSegmentedPill
            }

            Button {
                viewModel.onOpenSettings?()
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(ViraIconButtonStyle(size: 28))
            .help(L10n.openSettings(lang))
        }
    }

    private var normalizerBadgePill: some View {
        let stats = viewModel.normalizerStats
        let hasFixes = stats.totalFixes > 0
        return Button {
            viewModel.showNormalizerBreakdown.toggle()
        } label: {
            HStack(spacing: 5) {
                Circle()
                    .fill(hasFixes ? ViraColors.brandPrimary : ViraColors.successEmerald)
                    .frame(width: 6, height: 6)
                Text(L10n.normalizerBadge(stats: stats, lang: lang))
                    .font(ViraFont.ui(size: 11, weight: .medium))
                    .contentTransition(.numericText())
            }
            .foregroundStyle(hasFixes ? ViraColors.brandPrimary : Color.secondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(
                Capsule()
                    .fill(hasFixes ? ViraColors.brandPrimary.opacity(0.12) : ViraColors.controlTrack)
            )
            .overlay(
                Capsule()
                    .strokeBorder(hasFixes ? ViraColors.brandPrimary.opacity(0.25) : ViraColors.hairlineBorder, lineWidth: 0.75)
            )
            .viraHoverSurface(cornerRadius: 12)
        }
        .buttonStyle(.plain)
        .lineLimit(1)
        .help(L10n.normalizerTooltip(stats: stats, lang: lang))
        .popover(isPresented: $viewModel.showNormalizerBreakdown, arrowEdge: .bottom) {
            normalizerBreakdownPopover(stats: stats)
        }
    }

    private func normalizerBreakdownPopover(stats: NormalizerStats) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "bolt.shield.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(ViraColors.brandPrimary)
                Text(lang == .persian ? "جزئیات نرمال‌ساز آفلاین" : "Offline Normalizer Breakdown")
                    .font(ViraFont.ui(size: 12.5, weight: .bold))
                Spacer()
                Text(lang == .persian ? "۰ توکن" : "0 tokens")
                    .font(ViraFont.ui(size: 10, weight: .semibold))
                    .foregroundStyle(ViraColors.successEmerald)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(ViraColors.successEmerald.opacity(0.14)))
            }

            Divider().opacity(0.3)

            normalizerBreakdownRow(
                icon: "arrow.left.and.right.text.vertical",
                title: lang == .persian ? "نیم‌فاصله (ZWNJ)" : "Half-Space (ZWNJ)",
                example: "می‌روم، کتاب‌ها",
                count: stats.zwnjFixes
            )
            normalizerBreakdownRow(
                icon: "character.textbox",
                title: lang == .persian ? "تبدیل حروف عربی" : "Arabic → Persian Chars",
                example: "ي/ك ← ی/ک",
                count: stats.charFixes
            )
            normalizerBreakdownRow(
                icon: "textformat.abc.dottedunderline",
                title: lang == .persian ? "علائم نگارشی و فاصله" : "Punctuation & Spacing",
                example: "، ؛ ؟ «»",
                count: stats.punctuationFixes
            )
            normalizerBreakdownRow(
                icon: "textformat.123",
                title: lang == .persian ? "تبدیل هوشمند ارقام" : "Smart Digits",
                example: "123 → ۱۲۳",
                count: stats.digitFixes
            )
        }
        .padding(12)
        .frame(width: 270)
        .environment(\.layoutDirection, lang.layoutDirection)
    }

    private func normalizerBreakdownRow(icon: String, title: String, example: String, count: Int) -> some View {
        let active = count > 0
        return HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(active ? ViraColors.brandPrimary : Color.secondary)
                .frame(width: 18)

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(ViraFont.ui(size: 11.5, weight: .semibold))
                    .foregroundStyle(.primary)
                Text(example)
                    .font(ViraFont.ui(size: 10))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Text(L10n.formatNumber(count, for: lang))
                .font(ViraFont.ui(size: 11, weight: .bold))
                .foregroundStyle(active ? ViraColors.brandPrimary : Color.secondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(
                    Capsule()
                        .fill(active ? ViraColors.brandPrimary.opacity(0.14) : ViraColors.controlTrack)
                )
        }
    }

    private var viewModeSegmentedPill: some View {
        HStack(spacing: 2) {
            ForEach(EditorViewMode.allCases, id: \.self) { mode in
                let isSelected = viewModel.viewMode == mode
                Button {
                    withAnimation(reduceMotion ? nil : ViraMotion.snappySpring) {
                        viewModel.viewMode = mode
                    }
                } label: {
                    Text(viewModeTitle(mode))
                        .font(ViraFont.ui(size: 11.5, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4.5)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(ViraColors.activeThumb)
                                    .shadow(color: Color.black.opacity(0.10), radius: 3, x: 0, y: 1)
                                    .matchedGeometryEffect(id: "viewModeThumb", in: popoverNS)
                            }
                        }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Capsule().fill(ViraColors.controlTrack))
        .overlay(Capsule().strokeBorder(ViraColors.hairlineBorder, lineWidth: 0.75))
    }

    private func viewModeTitle(_ mode: EditorViewMode) -> String {
        switch mode {
        case .overview: L10n.overviewTab(lang)
        case .diff: L10n.diffTab(lang)
        case .clean: L10n.cleanTab(lang)
        }
    }

    // MARK: - Style Controls Dock

    private var controlsDock: some View {
        let proofreadOnly = viewModel.activeModifiers.contains(.proofreadOnly)
        return VStack(spacing: 8) {
            HStack(spacing: 4) {
                ForEach(ToneMode.allCases) { tone in
                    let isSelected = viewModel.selectedTone == tone && !proofreadOnly
                    Button {
                        withAnimation(reduceMotion ? nil : ViraMotion.snappySpring) {
                            viewModel.selectTone(tone)
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: toneIcon(tone))
                                .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                                .foregroundStyle(isSelected ? ViraColors.brandPrimary : Color.secondary)
                            Text(L10n.toneTitle(tone, lang: lang))
                                .font(ViraFont.ui(size: 12, weight: isSelected ? .semibold : .medium))
                                .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                            ViraKeycap("⌘\(L10n.formatNumber(tone.shortcutIndex, for: lang))")
                                .opacity(isSelected ? 0.95 : 0.65)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(ViraColors.activeThumb)
                                    .shadow(color: Color.black.opacity(0.09), radius: 3, x: 0, y: 1)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .strokeBorder(ViraColors.brandPrimary.opacity(0.32), lineWidth: 0.8)
                                    )
                                    .matchedGeometryEffect(id: "toneThumb", in: popoverNS)
                            }
                        }
                        .viraHoverSurface(cornerRadius: 8, hoverFill: isSelected ? Color.clear : Color.primary.opacity(0.04))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3.5)
            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(ViraColors.controlTrack))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(ViraColors.hairlineBorder, lineWidth: 0.8))
            .opacity(proofreadOnly ? 0.55 : 1.0)

            HStack(spacing: 6) {
                ViraDropdownSelect(
                    options: PronounLevel.allCases,
                    selection: Binding(
                        get: { viewModel.selectedPronoun },
                        set: { viewModel.selectPronoun($0) }
                    ),
                    leadingIcon: "person.2",
                    style: .capsuleCompact
                ) { level in
                    L10n.pronounTitle(level, lang: lang)
                }

                ViraDropdownSelect(
                    options: TaarofLevel.allCases,
                    selection: Binding(
                        get: { viewModel.selectedTaarof },
                        set: { viewModel.selectTaarof($0) }
                    ),
                    leadingIcon: "sparkles",
                    style: .capsuleCompact
                ) { level in
                    L10n.taarofTitle(level, lang: lang)
                }

                Spacer(minLength: 4)

                ForEach(QuickModifier.allCases) { modifier in
                    let active = viewModel.activeModifiers.contains(modifier)
                    Button {
                        withAnimation(reduceMotion ? nil : ViraMotion.snappySpring) {
                            viewModel.toggleModifier(modifier)
                        }
                    } label: {
                        HStack(spacing: 4) {
                            if active {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 9.5, weight: .bold))
                                    .transition(.scale.combined(with: .opacity))
                            }
                            Text(chipTitle(modifier))
                                .font(ViraFont.ui(size: 11, weight: active ? .semibold : .medium))
                                .lineLimit(1)
                        }
                        .foregroundStyle(active ? ViraColors.brandPrimary : Color.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4.5)
                        .background(
                            Capsule()
                                .fill(active ? ViraColors.brandPrimary.opacity(0.14) : ViraColors.controlTrack)
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(active ? ViraColors.brandPrimary.opacity(0.45) : ViraColors.hairlineBorder, lineWidth: 0.8)
                        )
                    }
                    .buttonStyle(.plain)
                    .help(L10n.modifierTitle(modifier, lang: lang))
                }
            }

            customPromptBar

            if let activePrompt = viewModel.activeCustomInstruction {
                activeCustomInstructionBanner(activePrompt)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    private var customPromptBar: some View {
        let isDraftMode = viewModel.isScratchpadMode
            && viewModel.refinedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let trimmedInput = viewModel.customPromptInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let canSend = !trimmedInput.isEmpty && !viewModel.isStreaming
        let isFocused = viewModel.isPromptFieldFocused

        return HStack(spacing: 8) {
            Image(systemName: "wand.and.stars")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(
                    (isFocused || viewModel.activeCustomInstruction != nil)
                        ? ViraColors.brandPrimary
                        : Color.secondary
                )

            ViraAppKitTextField(
                text: $viewModel.customPromptInput,
                placeholder: L10n.promptBarPlaceholder(isDraftMode: isDraftMode, lang: lang),
                isSecure: false,
                isMonospace: false,
                forceLTRWhenNonEmpty: false,
                fontSize: 12,
                isRTL: lang.layoutDirection == .rightToLeft,
                focusRequestID: viewModel.promptFocusRequestID,
                onFocusChange: { focused in
                    viewModel.isPromptFieldFocused = focused
                },
                onCommit: {
                    if canSend {
                        viewModel.submitCustomInstruction()
                    }
                },
                onMoveUp: {
                    viewModel.recallPreviousPrompt()
                },
                onMoveDown: {
                    viewModel.recallNextPrompt()
                }
            )
            .frame(maxWidth: .infinity, minHeight: 19, maxHeight: 20)

            if viewModel.customPromptInput.isEmpty && !isFocused {
                ViraKeycap("⌘L")
                    .opacity(0.7)
            }

            if !viewModel.recentPrompts.prompts.isEmpty {
                Button {
                    recentPromptsPopover.value.toggle()
                } label: {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(recentPromptsPopover.value ? ViraColors.brandPrimary : .secondary)
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(ViraColors.controlTrack))
                }
                .buttonStyle(.plain)
                .help(L10n.recentPromptsTooltip(lang))
                .popover(isPresented: $recentPromptsPopover.value, arrowEdge: .bottom) {
                    VStack(spacing: 3) {
                        ForEach(viewModel.recentPrompts.prompts, id: \.self) { recent in
                            ViraActionPopoverRow(title: recent, systemImage: "sparkles") {
                                recentPromptsPopover.value = false
                                viewModel.submitCustomInstruction(recent)
                            }
                        }
                        Divider().opacity(0.3).padding(.vertical, 2)
                        ViraActionPopoverRow(
                            title: L10n.clearRecentPrompts(lang),
                            systemImage: "trash",
                            isDestructive: true
                        ) {
                            recentPromptsPopover.value = false
                            viewModel.recentPrompts.clear()
                        }
                    }
                    .padding(6)
                    .frame(minWidth: 230, maxWidth: 320)
                    .environment(\.layoutDirection, lang.layoutDirection)
                }
            }

            Button {
                viewModel.submitCustomInstruction()
            } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(canSend ? ViraColors.brandPrimary : Color.secondary.opacity(0.45))
            }
            .buttonStyle(.plain)
            .disabled(!canSend)
            .help(L10n.promptBarSendTooltip(lang))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5.5)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(ViraColors.inputBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(
                    isFocused ? ViraColors.brandPrimary.opacity(0.75) : ViraColors.hairlineBorder,
                    lineWidth: isFocused ? 1.2 : 0.8
                )
        )
        .shadow(color: isFocused ? ViraColors.inputFocusRing : Color.clear, radius: 3.5, x: 0, y: 0)
    }

    private func activeCustomInstructionBanner(_ instruction: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkles")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(ViraColors.brandPrimary)
            Text("\(L10n.activeCustomInstructionPrefix(lang)) \(instruction)")
                .font(ViraFont.ui(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 4)
            Button {
                withAnimation(reduceMotion ? nil : ViraMotion.snappySpring) {
                    viewModel.resetCustomInstructions()
                }
            } label: {
                HStack(spacing: 3.5) {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(L10n.resetToOriginalAction(lang))
                        .font(ViraFont.ui(size: 10.5, weight: .semibold))
                }
                .foregroundStyle(ViraColors.brandPrimary)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(ViraColors.brandPrimary.opacity(0.12)))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 6)
    }

    private func toneIcon(_ tone: ToneMode) -> String {
        switch tone {
        case .colloquial: "bubble.left"
        case .friendly: "hand.wave"
        case .formal: "doc.text"
        case .administrative: "building.columns"
        }
    }

    private func chipTitle(_ modifier: QuickModifier) -> String {
        switch (modifier, lang) {
        case (.proofreadOnly, .persian): "فقط اصلاح خطا"
        case (.shorter, .persian): "کوتاه‌تر"
        case (.naturalFlow, .persian): "روان‌تر"
        case (.proofreadOnly, .english): "Proofread"
        case (.shorter, .english): "Shorter"
        case (.naturalFlow, .english): "Natural"
        }
    }

    // MARK: - Editorial Text Canvas

    private var editorCanvas: some View {
        ZStack(alignment: .bottomLeading) {
            if viewModel.viewMode == .overview && !viewModel.isScratchpadMode {
                overviewTriPanel
            } else {
                singlePanelCanvas
            }

            if viewModel.isStreaming {
                let streamingModel = viewModel.activeModelLabel ?? viewModel.settings.model(for: viewModel.settings.selectedProvider)
                HStack(spacing: 8) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(ViraColors.brandPrimary)
                        .symbolEffect(.pulse, isActive: !reduceMotion)
                    Text(
                        lang == .persian
                            ? "در حال بازنویسی با \(streamingModel)..."
                            : "Refining with \(streamingModel)..."
                    )
                    .font(ViraFont.ui(size: 11.5, weight: .medium))
                    .lineLimit(1)
                    if viewModel.usedFallbackModel {
                        Text(L10n.fallbackBadge(lang))
                            .font(ViraFont.ui(size: 9.5, weight: .semibold))
                            .foregroundStyle(ViraColors.warningAmber)
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(ViraColors.warningAmber.opacity(0.14)))
                    }
                    Button(L10n.stopStreaming(lang)) {
                        viewModel.cancelStreaming()
                    }
                    .buttonStyle(ViraSecondaryButtonStyle(quiet: false))
                    .controlSize(.mini)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(.ultraThickMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(ViraColors.brandPrimary.opacity(0.32), lineWidth: 0.8))
                .shadow(color: Color.black.opacity(0.14), radius: 8, x: 0, y: 3)
                .padding(12)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if viewModel.awaitingManualAI && !viewModel.isScratchpadMode {
                Button {
                    viewModel.runAIRefinement(isAutomatic: false, bypassCache: false, bypassBudget: false)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text(L10n.refineWithAIAction(lang))
                            .font(ViraFont.ui(size: 11.5, weight: .semibold))
                        ViraKeycap("⌘R", prominent: true)
                    }
                }
                .buttonStyle(ViraPrimaryButtonStyle())
                .padding(12)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if let toast = viewModel.toastMessage {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 12))
                    Text(toast)
                        .font(ViraFont.ui(size: 11.5, weight: .semibold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Capsule().fill(ViraColors.successEmerald))
                .shadow(color: ViraColors.successEmerald.opacity(0.35), radius: 8, x: 0, y: 3)
                .padding(12)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Combined 3-panel layout: Original + Fixed side-by-side on top, Word Diff underneath
    private var overviewTriPanel: some View {
        let summary = viewModel.diffSummary
        let words = viewModel.wordCount
        let fixedBinding = Binding<String>(
            get: { viewModel.refinedText },
            set: { viewModel.updateScratchpadText($0) }
        )

        return VStack(spacing: 8) {
            HStack(spacing: 8) {
                // Written / Original Text Card
                VStack(spacing: 0) {
                    HStack(spacing: 6) {
                        Image(systemName: "doc.plaintext")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                        Text(L10n.originalSectionTitle(lang))
                            .font(ViraFont.ui(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)

                    Divider().opacity(0.25)

                    RTLDiffTextView(
                        content: .readOnly(viewModel.originalText),
                        fontSize: 14.0,
                        onCommit: { viewModel.acceptAndReplace() }
                    )
                }
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(ViraColors.cardSurface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(ViraColors.hairlineBorder, lineWidth: 0.9)
                )

                // Fixed / Editable Output Card
                VStack(spacing: 0) {
                    HStack(spacing: 6) {
                        Image(systemName: viewModel.usedAI ? "sparkles" : "checkmark.circle.fill")
                            .font(.system(size: 10.5))
                            .foregroundStyle(ViraColors.brandPrimary)
                        Text(L10n.fixedSectionTitle(lang))
                            .font(ViraFont.ui(size: 11, weight: .semibold))
                            .foregroundStyle(ViraColors.brandPrimary)
                        Spacer()
                        if viewModel.servedFromCache {
                            Text(L10n.cachedBadge(lang))
                                .font(ViraFont.ui(size: 9.5, weight: .semibold))
                                .foregroundStyle(ViraColors.successEmerald)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(ViraColors.successEmerald.opacity(0.14)))
                        } else if let tokens = viewModel.lastRequestTokens, tokens.totalTokens > 0 {
                            Text(L10n.tokenPill(tokens.totalTokens, isEstimated: tokens.isEstimated, lang: lang))
                                .font(ViraFont.ui(size: 9.5, weight: .medium))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(ViraColors.controlTrack))
                        }
                        if viewModel.usedFallbackModel {
                            Text(L10n.fallbackBadge(lang))
                                .font(ViraFont.ui(size: 9.5, weight: .semibold))
                                .foregroundStyle(ViraColors.warningAmber)
                                .padding(.horizontal, 5.5)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(ViraColors.warningAmber.opacity(0.14)))
                        }
                        if words > 0 {
                            Text(
                                lang == .persian
                                    ? "\(L10n.formatNumber(words, for: lang)) واژه"
                                    : "\(words) words"
                            )
                            .font(ViraFont.ui(size: 10))
                            .foregroundStyle(.secondary)
                            .contentTransition(.numericText())
                        }
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)

                    Divider().opacity(0.25)

                    RTLDiffTextView(
                        content: .editable(fixedBinding, placeholder: ""),
                        fontSize: 14.0,
                        onCommit: { viewModel.acceptAndReplace() }
                    )
                }
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(ViraColors.canvasSurface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(ViraColors.brandPrimary.opacity(0.25), lineWidth: 0.9)
                )
            }
            .frame(maxHeight: .infinity)

            // Word-level RTL Diff Card
            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.system(size: 10))
                        .foregroundStyle(ViraColors.brandPrimary)
                    Text(L10n.wordDiffSectionTitle(lang))
                        .font(ViraFont.ui(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)

                    Spacer()

                    if summary.additions > 0 {
                        Text("+\(L10n.formatNumber(summary.additions, for: lang))")
                            .font(ViraFont.ui(size: 10.5, weight: .semibold))
                            .foregroundStyle(Color(nsColor: ViraColors.diffInsertForeground))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(Color(nsColor: ViraColors.diffInsertBackground)))
                    }
                    if summary.deletions > 0 {
                        Text("−\(L10n.formatNumber(summary.deletions, for: lang))")
                            .font(ViraFont.ui(size: 10.5, weight: .semibold))
                            .foregroundStyle(Color(nsColor: ViraColors.diffDeleteForeground))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(Color(nsColor: ViraColors.diffDeleteBackground)))
                    }
                    if summary.additions == 0 && summary.deletions == 0 {
                        Text(lang == .persian ? "بدون تغییر واژگانی" : "No changes")
                            .font(ViraFont.ui(size: 10.5))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 6)

                Divider().opacity(0.25)

                RTLDiffTextView(
                    content: .diff(viewModel.diffSegments),
                    fontSize: 14.0,
                    onCommit: { viewModel.acceptAndReplace() }
                )
            }
            .frame(height: 138)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(ViraColors.canvasSurface)
            )
            .overlay(
                StreamingAuraBorder(isActive: viewModel.isStreaming, cornerRadius: 12)
            )
        }
    }

    private var singlePanelCanvas: some View {
        VStack(spacing: 0) {
            canvasStatusBar
            Divider().opacity(0.28)
            ZStack {
                if viewModel.viewMode == .diff && !viewModel.isScratchpadMode {
                    RTLDiffTextView(
                        content: .diff(viewModel.diffSegments),
                        fontSize: 15.0,
                        onCommit: { viewModel.acceptAndReplace() }
                    )
                } else {
                    let binding = Binding<String>(
                        get: { viewModel.refinedText },
                        set: { viewModel.updateScratchpadText($0) }
                    )
                    RTLDiffTextView(
                        content: .editable(binding, placeholder: L10n.scratchpadHint(lang)),
                        fontSize: 15.0,
                        onCommit: { viewModel.acceptAndReplace() }
                    )
                }

                if viewModel.isScratchpadMode && viewModel.refinedText.isEmpty && !viewModel.isStreaming {
                    VStack(alignment: .leading, spacing: 8) {
                        Spacer()
                        HStack(spacing: 6) {
                            ForEach(L10n.scratchpadStarterPrompts(lang), id: \.title) { starter in
                                Button {
                                    viewModel.submitCustomInstruction(starter.prompt)
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: "sparkles")
                                            .font(.system(size: 9.5, weight: .semibold))
                                        Text(starter.title)
                                            .font(ViraFont.ui(size: 11, weight: .medium))
                                            .lineLimit(1)
                                    }
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 5)
                                    .background(Capsule().fill(ViraColors.controlTrack))
                                    .overlay(Capsule().strokeBorder(ViraColors.hairlineBorder, lineWidth: 0.8))
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        HStack {
                            Button {
                                withAnimation(reduceMotion ? nil : ViraMotion.smoothSpring) {
                                    viewModel.loadSampleText()
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "wand.and.stars")
                                        .font(.system(size: 11.5, weight: .semibold))
                                    Text(lang == .persian ? "امتحان با متن نمونه" : "Try sample text")
                                        .font(ViraFont.ui(size: 12, weight: .medium))
                                }
                                .foregroundStyle(ViraColors.brandPrimary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(ViraColors.brandPrimary.opacity(0.12)))
                                .overlay(Capsule().strokeBorder(ViraColors.brandPrimary.opacity(0.30), lineWidth: 0.8))
                            }
                            .buttonStyle(.plain)
                            Spacer()
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.bottom, 12)
                    .transition(.opacity)
                }
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(ViraColors.canvasSurface)
        )
        .overlay(
            StreamingAuraBorder(isActive: viewModel.isStreaming, cornerRadius: 14)
        )
    }

    private var canvasStatusBar: some View {
        let summary = viewModel.diffSummary
        let words = viewModel.wordCount
        return HStack(spacing: 8) {
            if viewModel.isScratchpadMode {
                HStack(spacing: 5) {
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 10.5))
                        .foregroundStyle(ViraColors.brandPrimary)
                    Text(lang == .persian ? "حالت یادداشت سریع (چسباندن یا نوشتن)" : "Scratchpad Mode")
                        .font(ViraFont.ui(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            } else if viewModel.viewMode == .diff {
                HStack(spacing: 6) {
                    if summary.additions > 0 {
                        Text("+\(L10n.formatNumber(summary.additions, for: lang))")
                            .font(ViraFont.ui(size: 10.5, weight: .semibold))
                            .foregroundStyle(Color(nsColor: ViraColors.diffInsertForeground))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(Color(nsColor: ViraColors.diffInsertBackground)))
                    }
                    if summary.deletions > 0 {
                        Text("−\(L10n.formatNumber(summary.deletions, for: lang))")
                            .font(ViraFont.ui(size: 10.5, weight: .semibold))
                            .foregroundStyle(Color(nsColor: ViraColors.diffDeleteForeground))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(Color(nsColor: ViraColors.diffDeleteBackground)))
                    }
                    if summary.additions == 0 && summary.deletions == 0 {
                        Text(lang == .persian ? "بدون تغییر واژگانی" : "No changes")
                            .font(ViraFont.ui(size: 10.5))
                            .foregroundStyle(.secondary)
                    }
                }
            } else {
                HStack(spacing: 5) {
                    Image(systemName: viewModel.usedAI ? "sparkles" : "checkmark.circle")
                        .font(.system(size: 10.5))
                        .foregroundStyle(ViraColors.brandPrimary)
                    Text(
                        viewModel.usedAI
                            ? (viewModel.activeModelLabel ?? viewModel.settings.model(for: viewModel.settings.selectedProvider))
                            : (lang == .persian ? "نرمال‌ساز آفلاین" : "Offline Normalizer")
                    )
                    .font(ViraFont.ui(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)

                    if viewModel.usedFallbackModel {
                        Text(L10n.fallbackBadge(lang))
                            .font(ViraFont.ui(size: 9.5, weight: .semibold))
                            .foregroundStyle(ViraColors.warningAmber)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(ViraColors.warningAmber.opacity(0.14)))
                    }
                }
            }

            Spacer()

            if viewModel.servedFromCache {
                Text(L10n.cachedBadge(lang))
                    .font(ViraFont.ui(size: 9.5, weight: .semibold))
                    .foregroundStyle(ViraColors.successEmerald)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(ViraColors.successEmerald.opacity(0.14)))
            } else if let tokens = viewModel.lastRequestTokens, tokens.totalTokens > 0 {
                Text(L10n.tokenPill(tokens.totalTokens, isEstimated: tokens.isEstimated, lang: lang))
                    .font(ViraFont.ui(size: 9.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(ViraColors.controlTrack))
            }

            if words > 0 {
                Text(
                    lang == .persian
                        ? "\(L10n.formatNumber(words, for: lang)) واژه"
                        : "\(words) words"
                )
                .font(ViraFont.ui(size: 10.5))
                .foregroundStyle(.secondary)
                .contentTransition(.numericText())
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6.5)
    }

    // MARK: - Banners

    private var missingProviderBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "key.fill")
                .font(.system(size: 11.5))
                .foregroundStyle(ViraColors.brandPrimary)
            Text(L10n.missingKeyBanner(lang, provider: viewModel.settings.selectedProvider))
                .font(ViraFont.ui(size: 11.5))
                .foregroundStyle(.secondary)
                .lineLimit(2)
            Spacer()
            Button(L10n.openSettings(lang)) {
                viewModel.onOpenSettings?()
            }
            .buttonStyle(ViraSecondaryButtonStyle(quiet: false))
            .controlSize(.small)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(ViraColors.controlTrack)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(ViraColors.hairlineBorder, lineWidth: 0.75)
        )
    }

    private var budgetPausedBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "gauge.with.dots.needle.67percent")
                .font(.system(size: 12))
                .foregroundStyle(ViraColors.warningAmber)
            Text(
                L10n.dailyBudgetReachedBanner(
                    lang,
                    used: viewModel.budgetBannerCounts.used,
                    budget: viewModel.budgetBannerCounts.budget
                )
            )
            .font(ViraFont.ui(size: 11.5))
            .foregroundStyle(.primary)
            .lineLimit(2)
            Spacer()
            Button(L10n.continueAnywayAction(lang)) {
                viewModel.runAIRefinement(isAutomatic: false, bypassCache: false, bypassBudget: true)
            }
            .buttonStyle(ViraSecondaryButtonStyle(quiet: false))
            .controlSize(.small)

            Button(L10n.openSettings(lang)) {
                viewModel.onOpenSettings?()
            }
            .buttonStyle(ViraSecondaryButtonStyle(quiet: true))
            .controlSize(.small)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(ViraColors.warningAmber.opacity(0.11))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(ViraColors.warningAmber.opacity(0.32), lineWidth: 0.8)
        )
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12))
                .foregroundStyle(ViraColors.warningAmber)
            Text(message)
                .font(ViraFont.ui(size: 11.5))
                .foregroundStyle(.primary)
                .lineLimit(2)
            Spacer()
            Button(L10n.retry(lang)) {
                viewModel.runAIRefinement()
            }
            .buttonStyle(ViraSecondaryButtonStyle(quiet: false))
            .controlSize(.small)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(ViraColors.warningAmber.opacity(0.11))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(ViraColors.warningAmber.opacity(0.32), lineWidth: 0.8)
        )
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: 8) {
            Button {
                viewModel.acceptAndReplace()
            } label: {
                HStack(spacing: 6) {
                    Text(viewModel.isScratchpadMode ? L10n.copyAction(lang) : L10n.replaceAction(lang))
                        .font(ViraFont.ui(size: 12.5, weight: .semibold))
                    ViraKeycap(viewModel.viewMode == .diff && !viewModel.isScratchpadMode ? "⏎" : "⌘⏎", prominent: true)
                }
            }
            .buttonStyle(ViraPrimaryButtonStyle())

            Button {
                viewModel.copyActiveResult()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: viewModel.recentlyCopied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(viewModel.recentlyCopied ? ViraColors.successEmerald : Color.primary)
                        .contentTransition(.symbolEffect(.replace))
                    Text(L10n.copyAction(lang))
                        .font(ViraFont.ui(size: 12, weight: .medium))
                    ViraKeycap("⌘C")
                }
            }
            .buttonStyle(ViraSecondaryButtonStyle())

            Button {
                viewModel.runAIRefinement(isAutomatic: false, bypassCache: true, bypassBudget: true)
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .medium))
                    Text(L10n.regenerateAction(lang))
                        .font(ViraFont.ui(size: 12, weight: .medium))
                    ViraKeycap("⌘R")
                }
            }
            .buttonStyle(ViraSecondaryButtonStyle())
            .disabled(viewModel.isStreaming)

            Spacer()

            Button {
                withAnimation(reduceMotion ? nil : ViraMotion.snappySpring) {
                    viewModel.applyNormalizerOnly()
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "bolt.shield")
                        .font(.system(size: 11))
                    Text(L10n.normalizerOnlyAction(lang))
                        .font(ViraFont.ui(size: 11.5, weight: .medium))
                }
            }
            .buttonStyle(ViraSecondaryButtonStyle(quiet: true))
        }
    }
}
