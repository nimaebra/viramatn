import SwiftUI
import ViraMatnCore

struct UsageSettingsTab: View {
    @Bindable var viewModel: SessionViewModel
    @Bindable var uiState: SettingsUIState

    private var lang: AppLanguage { viewModel.settings.appLanguage }
    private var provider: LLMProviderKind { viewModel.settings.selectedProvider }

    var body: some View {
        VStack(spacing: 14) {
            guardrailsAndUsageCard
            fallbackModelsCard
        }
    }

    private var fallbackModelsCard: some View {
        let timeoutOptions: [Double] = [5, 8, 12, 20, 0]
        return SettingsCard {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Label(L10n.fallbackSectionTitle(lang), systemImage: "arrow.triangle.branch")
                        .font(ViraFont.ui(size: 13.5, weight: .semibold))
                        .foregroundStyle(.primary)
                    Text(L10n.fallbackSectionSubtitle(lang))
                        .font(ViraFont.ui(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                VStack(alignment: .trailing, spacing: 4) {
                    Text(L10n.firstTokenTimeoutTitle(lang))
                        .font(ViraFont.ui(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    ViraDropdownSelect(
                        options: timeoutOptions,
                        selection: Binding(
                            get: {
                                timeoutOptions.contains(viewModel.settings.firstTokenTimeoutSeconds)
                                    ? viewModel.settings.firstTokenTimeoutSeconds
                                    : 8.0
                            },
                            set: { viewModel.settings.firstTokenTimeoutSeconds = $0 }
                        ),
                        leadingIcon: "timer",
                        style: .capsuleCompact
                    ) { sec in
                        if sec <= 0 {
                            return lang == .persian ? "خاموش" : "Off"
                        }
                        return lang == .persian
                            ? "\(L10n.formatNumber(Int(sec), for: lang)) ثانیه"
                            : "\(Int(sec))s"
                    }
                    .frame(minWidth: 94)
                }
            }

            if viewModel.settings.fallbackModels.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "info.circle")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    Text(
                        lang == .persian
                            ? "هنوز مدل پشتیبانی اضافه نشده است. می‌توانید مدل‌های رایگان دیگری (مثلاً Groq، OpenRouter یا Ollama محلی) اضافه کنید."
                            : "No fallback models added yet. Add backup free-tier providers (e.g., Groq, OpenRouter, or local Ollama)."
                    )
                    .font(ViraFont.ui(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: ViraDesignRadii.button, style: .continuous).fill(ViraColors.controlTrack))
            } else {
                VStack(spacing: 8) {
                    ForEach(Array(viewModel.settings.fallbackModels.enumerated()), id: \.element.id) { index, entry in
                        fallbackRow(entry: entry, index: index)
                    }
                }
            }

            HStack {
                Button {
                    addFallbackModel()
                } label: {
                    Label(L10n.addFallbackAction(lang), systemImage: "plus.circle.fill")
                        .font(ViraFont.ui(size: 12, weight: .semibold))
                }
                .buttonStyle(ViraSecondaryButtonStyle())

                Spacer()

                if let msg = uiState.fallbackTestMessage {
                    Text(msg)
                        .font(ViraFont.ui(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
    }

    private func fallbackRow(entry: FallbackModelEntry, index: Int) -> some View {
        let isReady = viewModel.settings.isProviderConfigured(entry.provider, keychain: viewModel.keychain)
        let presets = fallbackModelChoices(for: entry.provider)

        return VStack(spacing: 7) {
            HStack(spacing: 8) {
                Text("#\(L10n.formatNumber(index + 1, for: lang))")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(ViraColors.brandPrimary)
                    .frame(width: 24)

                ViraDropdownSelect(
                    options: LLMProviderKind.allCases,
                    selection: Binding(
                        get: { entry.provider },
                        set: { newProvider in
                            updateFallback(id: entry.id) { item in
                                item.provider = newProvider
                                item.model = newProvider.defaultModel
                            }
                        }
                    ),
                    badgeDotColor: { kind in
                        if kind == .ollama { return ViraColors.brandPrimary }
                        return viewModel.settings.isProviderConfigured(kind, keychain: viewModel.keychain)
                            ? ViraColors.successEmerald
                            : ViraColors.warningAmber
                    }
                ) { kind in
                    kind.localizedName(for: lang)
                }
                .frame(width: 175)

                ViraTextField(
                    lang == .persian ? "شناسهٔ مدل" : "Model ID",
                    text: Binding(
                        get: { entry.model },
                        set: { newModel in
                            updateFallback(id: entry.id) { $0.model = newModel }
                        }
                    ),
                    isMonospace: true,
                    showsClearButton: false
                )

                FallbackModelPresetsButton(
                    presets: presets,
                    lang: lang
                ) { modelName in
                    updateFallback(id: entry.id) { $0.model = modelName }
                }

                Toggle("", isOn: Binding(
                    get: { entry.isEnabled },
                    set: { enabled in
                        updateFallback(id: entry.id) { $0.isEnabled = enabled }
                    }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(ViraColors.brandPrimary)

                HStack(spacing: 3) {
                    Button {
                        moveFallback(at: index, direction: -1)
                    } label: {
                        Image(systemName: "chevron.up")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .buttonStyle(ViraIconButtonStyle(size: 22))
                    .disabled(index == 0)

                    Button {
                        moveFallback(at: index, direction: 1)
                    } label: {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .buttonStyle(ViraIconButtonStyle(size: 22))
                    .disabled(index >= viewModel.settings.fallbackModels.count - 1)

                    Button {
                        removeFallback(id: entry.id)
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.red.opacity(0.85))
                    }
                    .buttonStyle(ViraIconButtonStyle(size: 22))
                }
            }

            if !isReady {
                HStack(spacing: 5) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(ViraColors.warningAmber)
                    Text(
                        lang == .persian
                            ? "برای \(entry.provider.localizedName(for: lang)) کلید API ذخیره نشده؛ این ردیف هنگام اجرا رد می‌شود."
                            : "No API key saved for \(entry.provider.localizedName(for: lang)); skipped until configured."
                    )
                    .font(ViraFont.ui(size: 10.5))
                    .foregroundStyle(ViraColors.warningAmber)
                    Spacer()
                }
                .padding(.leading, 32)
            }
        }
        .padding(9)
        .background(RoundedRectangle(cornerRadius: ViraDesignRadii.input, style: .continuous).fill(ViraColors.controlTrack))
        .overlay(RoundedRectangle(cornerRadius: ViraDesignRadii.input, style: .continuous).strokeBorder(ViraColors.hairlineBorder, lineWidth: 0.75))
    }

    private var guardrailsAndUsageCard: some View {
        let snapshot = viewModel.usageTracker.snapshot
        let budget = viewModel.settings.dailyTokenBudget
        let utilization = viewModel.usageTracker.budgetUtilization(budget: budget)
        let budgetOptions: [Int] = [0, 25_000, 50_000, 100_000, 250_000, 500_000]
        let maxCharsOptions: [Int] = [2_000, 4_000, 8_000, 12_000]
        let rpmOptions: [Int] = [6, 12, 20, 30]

        return SettingsCard {
            HStack {
                Label(L10n.guardrailsSectionTitle(lang), systemImage: "shield.lefthalf.filled")
                    .font(ViraFont.ui(size: 13.5, weight: .semibold))
                Spacer()
                Button(lang == .persian ? "صفر کردن آمار امروز" : "Reset Today") {
                    viewModel.usageTracker.resetToday()
                }
                .buttonStyle(ViraSecondaryButtonStyle(quiet: true))
                .controlSize(.small)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(
                        lang == .persian
                            ? "مصرف ابری امروز: \(L10n.formatNumber(snapshot.cloudTotalTokens, for: lang)) توکن"
                            : "Today's Cloud Usage: \(snapshot.cloudTotalTokens) tokens"
                    )
                    .font(ViraFont.ui(size: 12, weight: .semibold))
                    Spacer()
                    if budget > 0 {
                        Text(
                            lang == .persian
                                ? "سقف: \(L10n.formatNumber(budget, for: lang))"
                                : "Cap: \(budget)"
                        )
                        .font(ViraFont.ui(size: 11))
                        .foregroundStyle(.secondary)
                    } else {
                        Text(lang == .persian ? "نامحدود" : "Unlimited")
                            .font(ViraFont.ui(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }

                if budget > 0 {
                    ViraUsageBar(progress: utilization)
                }

                HStack(spacing: 12) {
                    Text(
                        lang == .persian
                            ? "درخواست ابری: \(L10n.formatNumber(snapshot.cloudRequestCount, for: lang))"
                            : "Cloud reqs: \(snapshot.cloudRequestCount)"
                    )
                    Text(
                        lang == .persian
                            ? "ذخیرهٔ کش: \(L10n.formatNumber(snapshot.cacheHits, for: lang))"
                            : "Cache hits: \(snapshot.cacheHits)"
                    )
                    Text(
                        lang == .persian
                            ? "محلی (Ollama): \(L10n.formatNumber(snapshot.localRequestCount, for: lang))"
                            : "Local: \(snapshot.localRequestCount)"
                    )
                    if snapshot.fallbackCount > 0 {
                        Text(
                            lang == .persian
                                ? "پشتیبان: \(L10n.formatNumber(snapshot.fallbackCount, for: lang))"
                                : "Fallbacks: \(snapshot.fallbackCount)"
                        )
                    }
                }
                .font(ViraFont.ui(size: 10.5))
                .foregroundStyle(.secondary)
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: ViraDesignRadii.button, style: .continuous).fill(ViraColors.controlTrack))

            HStack {
                Text(lang == .persian ? "سقف توکن روزانه (هشدار نرم)" : "Daily Cloud Token Budget")
                    .font(ViraFont.ui(size: 12.5, weight: .medium))
                Spacer()
                ViraDropdownSelect(
                    options: budgetOptions,
                    selection: Binding(
                        get: { budgetOptions.contains(viewModel.settings.dailyTokenBudget) ? viewModel.settings.dailyTokenBudget : 100_000 },
                        set: { viewModel.settings.dailyTokenBudget = $0 }
                    )
                ) { cap in
                    if cap <= 0 {
                        return lang == .persian ? "بدون محدودیت" : "Unlimited"
                    }
                    let k = cap / 1000
                    return lang == .persian ? "\(L10n.formatNumber(k, for: lang)) هزار توکن" : "\(k)K tokens"
                }
                .frame(width: 165)
            }

            HStack {
                Text(lang == .persian ? "حداکثر طول متن ورودی" : "Max Input Length")
                    .font(ViraFont.ui(size: 12.5, weight: .medium))
                Spacer()
                ViraDropdownSelect(
                    options: maxCharsOptions,
                    selection: Binding(
                        get: { maxCharsOptions.contains(viewModel.settings.maxInputCharacters) ? viewModel.settings.maxInputCharacters : 4_000 },
                        set: { viewModel.settings.maxInputCharacters = $0 }
                    )
                ) { chars in
                    lang == .persian
                        ? "\(L10n.formatNumber(chars, for: lang)) کاراکتر"
                        : "\(chars) chars"
                }
                .frame(width: 165)
            }

            HStack {
                Text(lang == .persian ? "حداکثر درخواست در دقیقه" : "Max Requests / Minute")
                    .font(ViraFont.ui(size: 12.5, weight: .medium))
                Spacer()
                ViraDropdownSelect(
                    options: rpmOptions,
                    selection: Binding(
                        get: { rpmOptions.contains(viewModel.settings.maxRequestsPerMinute) ? viewModel.settings.maxRequestsPerMinute : 12 },
                        set: { viewModel.settings.maxRequestsPerMinute = $0 }
                    )
                ) { rpm in
                    lang == .persian
                        ? "\(L10n.formatNumber(rpm, for: lang)) درخواست/دقیقه"
                        : "\(rpm) req/min"
                }
                .frame(width: 165)
            }
        }
    }

    private func fallbackModelChoices(for kind: LLMProviderKind) -> [String] {
        if kind == .ollama && !uiState.ollamaModels.isEmpty {
            return uiState.ollamaModels
        }
        return kind.recommendedModels
    }

    private func addFallbackModel() {
        let existingProviders = Set([provider] + viewModel.settings.fallbackModels.map(\.provider))
        let nextProvider = LLMProviderKind.allCases.first {
            !existingProviders.contains($0) && viewModel.settings.isProviderConfigured($0, keychain: viewModel.keychain)
        } ?? LLMProviderKind.allCases.first { !existingProviders.contains($0) } ?? .openRouter

        var list = viewModel.settings.fallbackModels
        list.append(FallbackModelEntry(provider: nextProvider, model: nextProvider.defaultModel, isEnabled: true))
        viewModel.settings.fallbackModels = list
    }

    private func updateFallback(id: UUID, mutate: (inout FallbackModelEntry) -> Void) {
        var list = viewModel.settings.fallbackModels
        guard let idx = list.firstIndex(where: { $0.id == id }) else { return }
        mutate(&list[idx])
        viewModel.settings.fallbackModels = list
    }

    private func moveFallback(at index: Int, direction: Int) {
        let target = index + direction
        var list = viewModel.settings.fallbackModels
        guard list.indices.contains(index), list.indices.contains(target) else { return }
        list.swapAt(index, target)
        viewModel.settings.fallbackModels = list
    }

    private func removeFallback(id: UUID) {
        var list = viewModel.settings.fallbackModels
        list.removeAll { $0.id == id }
        viewModel.settings.fallbackModels = list
    }
}

private struct FallbackModelPresetsButton: View {
    let presets: [String]
    let lang: AppLanguage
    let onSelect: (String) -> Void

    @StateObject private var openState = ViraBoolState()

    var body: some View {
        let isOpen = openState.value
        return Button {
            openState.value.toggle()
        } label: {
            Image(systemName: "list.bullet")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(isOpen ? ViraColors.brandPrimary : .secondary)
                .frame(width: 26, height: 26)
                .background(
                    RoundedRectangle(cornerRadius: ViraDesignRadii.row, style: .continuous)
                        .fill(isOpen ? ViraColors.activeThumb : ViraColors.controlTrack)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: ViraDesignRadii.row, style: .continuous)
                        .strokeBorder(
                            isOpen ? ViraColors.brandPrimary.opacity(0.7) : ViraColors.hairlineBorder,
                            lineWidth: 0.75
                        )
                )
        }
        .buttonStyle(.plain)
        .help(lang == .persian ? "انتخاب مدل پیشنهادی" : "Pick recommended model")
        .popover(isPresented: $openState.value, arrowEdge: .bottom) {
            VStack(spacing: 3) {
                ForEach(presets, id: \.self) { modelName in
                    ViraActionPopoverRow(
                        title: modelName,
                        systemImage: "cpu",
                        isMonospace: true
                    ) {
                        openState.value = false
                        onSelect(modelName)
                    }
                }
            }
            .padding(6)
            .frame(minWidth: 210)
            .environment(\.layoutDirection, lang.layoutDirection)
        }
    }
}
