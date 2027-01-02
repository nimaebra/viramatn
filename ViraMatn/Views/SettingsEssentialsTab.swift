import SwiftUI
import ViraMatnCore

/// What most people need, on one page. Everything else is under Advanced.
struct EssentialsSettingsTab: View {
    @Bindable var viewModel: SessionViewModel
    @Bindable var uiState: SettingsUIState

    private var lang: AppLanguage { viewModel.settings.appLanguage }

    var body: some View {
        VStack(spacing: 14) {
            if !viewModel.accessibilityGranted {
                ViraBanner(
                    tone: .warning,
                    icon: "hand.raised.fill",
                    message: lang == .persian
                        ? "ویرامتن برای خواندن و جایگزینی متن به مجوز مک نیاز دارد. \(MacPermission.steps(lang))"
                        : "ViraMatn needs permission from macOS to read and replace text. \(MacPermission.steps(lang))",
                    lineLimit: nil
                ) {
                    Button(lang == .persian ? "دادن مجوز" : "Allow") {
                        viewModel.onRequestAccessibility?()
                        viewModel.onOpenAccessibilitySettings?()
                    }
                    .buttonStyle(ViraSecondaryButtonStyle())
                    .fixedSize()
                }
            }

            SettingsCard {
                ProviderSetupForm(viewModel: viewModel, uiState: uiState, providers: LLMProviderKind.allCases)
            }

            SettingsCard {
                SettingsRow(title: lang == .persian ? "لحن پیش‌فرض" : "Default tone") {
                    ViraDropdownSelect(
                        options: ToneMode.allCases,
                        selection: Binding(
                            get: { viewModel.settings.defaultTone },
                            set: { viewModel.settings.defaultTone = $0 }
                        )
                    ) { L10n.toneTitle($0, lang: lang) }
                }

                SettingsRow(title: lang == .persian ? "با انتخاب متن" : "When text is selected") {
                    ViraDropdownSelect(
                        options: SelectionBehavior.allCases,
                        selection: Binding(
                            get: { viewModel.settings.selectionBehavior },
                            set: { viewModel.settings.selectionBehavior = $0 }
                        )
                    ) { behaviorTitle($0) }
                }

                Divider().opacity(0.35)

                SettingsToggle(
                    title: lang == .persian
                        ? "با باز شدن کارت، هوش مصنوعی خودکار اجرا شود"
                        : "Run AI when the card opens",
                    subtitle: lang == .persian
                        ? "اگر خاموش باشد، کارت فقط اصلاحات آفلاین را نشان می‌دهد و توکنی مصرف نمی‌شود."
                        : "When off, the card shows offline fixes only and uses no tokens.",
                    isOn: Binding(
                        get: { !viewModel.settings.manualAIOnly },
                        set: { viewModel.settings.manualAIOnly = !$0 }
                    )
                )
            }
        }
        .onAppear { viewModel.refreshAccessibilityStatus() }
    }

    private func behaviorTitle(_ behavior: SelectionBehavior) -> String {
        switch (behavior, lang) {
        case (.button, .persian): "دکمهٔ کوچک دیده شود"
        case (.openCard, .persian): "کارت باز شود (بدون مصرف توکن)"
        case (.nothing, .persian): "هیچ (فقط با میان‌بر)"
        case (.button, .english): "Show a small button"
        case (.openCard, .english): "Open the card (uses no tokens)"
        case (.nothing, .english): "Nothing (shortcut only)"
        }
    }
}

/// Provider, key, model and a connection test. Shared by Settings and the welcome window.
struct ProviderSetupForm: View {
    @Bindable var viewModel: SessionViewModel
    @Bindable var uiState: SettingsUIState
    let providers: [LLMProviderKind]

    private var lang: AppLanguage { viewModel.settings.appLanguage }
    private var provider: LLMProviderKind { viewModel.settings.selectedProvider }

    private var newKey: String {
        uiState.apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canTest: Bool {
        !uiState.isTesting && (!provider.requiresAPIKey || uiState.hasSavedKey || !newKey.isEmpty)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SettingsRow(title: lang == .persian ? "ارائه‌دهنده" : "Provider") {
                ViraDropdownSelect(
                    options: providers,
                    selection: Binding(
                        get: { provider },
                        set: {
                            viewModel.settings.selectedProvider = $0
                            loadFields()
                        }
                    )
                ) { $0.localizedName(for: lang) }
            }

            if provider != .ollama {
                SettingsRow(title: lang == .persian ? "کلید API" : "API key") {
                    ViraSecureField(
                        uiState.hasSavedKey
                            ? (lang == .persian ? "کلید ذخیره شده است" : "Key saved")
                            : (lang == .persian ? "کلید را اینجا بچسبانید" : "Paste your key here"),
                        text: $uiState.apiKeyInput,
                        isRevealed: $uiState.revealAPIKey,
                        showsPasteButton: true,
                        onCommit: { if canTest { saveAndTest() } }
                    )
                }
            }

            if provider.supportsCustomBaseURL {
                SettingsRow(title: lang == .persian ? "نشانی سرور" : "Server address") {
                    ViraTextField(
                        "https://…",
                        text: Binding(
                            get: { viewModel.settings.baseURL(for: provider) },
                            set: {
                                if provider == .ollama {
                                    viewModel.settings.ollamaBaseURL = $0
                                } else {
                                    viewModel.settings.customBaseURL = $0
                                }
                            }
                        ),
                        isMonospace: true
                    )
                }
                if provider != .ollama, KeySafety.exposesKey(baseURL: viewModel.settings.baseURL(for: provider)) {
                    ViraBanner(
                        tone: .warning,
                        icon: "lock.open.fill",
                        message: lang == .persian
                            ? "این نشانی رمزنگاری ندارد. برای حفاظت از کلید، فقط با https فرستاده می‌شود."
                            : "This address is not encrypted. To protect your key, it is only sent over https."
                    ) { EmptyView() }
                }
            }

            modelRows

            HStack(spacing: 8) {
                Button {
                    saveAndTest()
                } label: {
                    HStack(spacing: 6) {
                        if uiState.isTesting { ProgressView().controlSize(.small) }
                        Text(testTitle)
                            .font(ViraFont.ui(size: 12.5, weight: .semibold))
                    }
                }
                .buttonStyle(ViraPrimaryButtonStyle())
                .disabled(!canTest)
                .fixedSize()

                if provider == .ollama {
                    Button(lang == .persian ? "یافتن مدل‌ها" : "Find models") { findOllamaModels() }
                        .buttonStyle(ViraSecondaryButtonStyle())
                        .fixedSize()
                } else if uiState.hasSavedKey {
                    Button(lang == .persian ? "حذف کلید" : "Remove key") { removeKey() }
                        .buttonStyle(ViraSecondaryButtonStyle(quiet: true))
                        .fixedSize()
                } else if let url = provider.apiKeyHelpURL {
                    Link(lang == .persian ? "دریافت کلید" : "Get a key", destination: url)
                        .font(ViraFont.ui(size: 12.5, weight: .medium))
                }

                if let status = uiState.testStatusMessage {
                    Text(status)
                        .font(ViraFont.ui(size: 12, weight: .medium))
                        .foregroundStyle(uiState.testSucceeded == false ? Color.red : ViraColors.successEmerald)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }

            Text(
                provider == .ollama
                    ? (lang == .persian
                        ? "مدل روی همین مک اجرا می‌شود و متن شما از آن بیرون نمی‌رود."
                        : "The model runs on this Mac and your text never leaves it.")
                    : (lang == .persian
                        ? "کلید در Keychain مک می‌ماند و متن مستقیم به ارائه‌دهنده فرستاده می‌شود."
                        : "Your key stays in the macOS Keychain, and text goes straight to the provider.")
            )
            .font(ViraFont.ui(size: 11.5))
            .foregroundStyle(.secondary)
        }
        .onAppear { loadFields() }
    }

    private var testTitle: String {
        if newKey.isEmpty { return lang == .persian ? "آزمایش اتصال" : "Test connection" }
        return lang == .persian ? "ذخیره و آزمایش" : "Save and test"
    }

    // MARK: Model

    private var modelChoices: [String] {
        provider == .ollama && !uiState.ollamaModels.isEmpty ? uiState.ollamaModels : provider.recommendedModels
    }

    /// An empty choice stands for "Other model…".
    @ViewBuilder
    private var modelRows: some View {
        let model = viewModel.settings.model(for: provider)
        let isOther = uiState.isTypingModel || !modelChoices.contains(model)

        SettingsRow(title: lang == .persian ? "مدل" : "Model") {
            ViraDropdownSelect(
                options: modelChoices + [""],
                selection: Binding(
                    get: { isOther ? "" : model },
                    set: {
                        uiState.isTypingModel = $0.isEmpty
                        guard !$0.isEmpty else { return }
                        viewModel.settings.setModel($0, for: provider)
                        uiState.customModelInput = $0
                    }
                )
            ) { $0.isEmpty ? (lang == .persian ? "مدل دیگر…" : "Other model…") : $0 }
        }

        if isOther {
            SettingsRow(title: lang == .persian ? "نام مدل" : "Model name") {
                ViraTextField("", text: $uiState.customModelInput, isMonospace: true)
                    .onChange(of: uiState.customModelInput) { _, name in
                        viewModel.settings.setModel(name, for: provider)
                    }
            }
        }
    }

    // MARK: Actions

    private func loadFields() {
        uiState.apiKeyInput = ""
        uiState.revealAPIKey = false
        uiState.isTypingModel = false
        uiState.hasSavedKey = viewModel.keychain.hasAPIKey(for: provider)
        uiState.customModelInput = viewModel.settings.model(for: provider)
        report(nil, succeeded: nil)
        if provider == .ollama { findOllamaModels(reportsResult: false) }
    }

    private func report(_ message: String?, succeeded: Bool?) {
        uiState.testStatusMessage = message
        uiState.testSucceeded = succeeded
    }

    private func saveAndTest() {
        let tested = provider
        if !newKey.isEmpty {
            do {
                try viewModel.keychain.saveAPIKey(newKey, for: tested)
                uiState.apiKeyInput = ""
                uiState.hasSavedKey = true
            } catch {
                report(error.localizedDescription, succeeded: false)
                return
            }
        }
        report(nil, succeeded: nil)
        uiState.isTesting = true
        let config = viewModel.settings.currentLLMConfiguration()
        let key = viewModel.keychain.loadAPIKey(for: tested)

        Task {
            defer { uiState.isTesting = false }
            do {
                _ = try await viewModel.llmProvider.testConnection(config: config, apiKey: key)
                guard provider == tested else { return }
                report(lang == .persian ? "اتصال برقرار است." : "Connected.", succeeded: true)
            } catch {
                guard provider == tested else { return }
                let message = (error as? LLMError)?.localizedMessage(for: lang) ?? error.localizedDescription
                report(message, succeeded: false)
            }
        }
    }

    private func removeKey() {
        do {
            try viewModel.keychain.deleteAPIKey(for: provider)
            uiState.hasSavedKey = false
            report(lang == .persian ? "کلید حذف شد." : "Key removed.", succeeded: true)
        } catch {
            report(error.localizedDescription, succeeded: false)
        }
    }

    private func findOllamaModels(reportsResult: Bool = true) {
        let base = viewModel.settings.baseURL(for: .ollama)
        Task {
            do {
                let models = try await viewModel.llmProvider.fetchOllamaModels(baseURL: base)
                uiState.ollamaModels = models
                if let first = models.first, !models.contains(viewModel.settings.model(for: .ollama)) {
                    viewModel.settings.setModel(first, for: .ollama)
                }
                guard reportsResult, provider == .ollama else { return }
                if models.isEmpty {
                    report(lang == .persian ? "هنوز مدلی روی Ollama نصب نشده است." : "No models are installed in Ollama yet.", succeeded: false)
                } else {
                    report(
                        lang == .persian
                            ? "\(L10n.formatNumber(models.count, for: lang)) مدل پیدا شد."
                            : "Found \(models.count) models.",
                        succeeded: true
                    )
                }
            } catch {
                uiState.ollamaModels = []
                guard reportsResult, provider == .ollama else { return }
                report(LLMError.ollamaNotRunning.localizedMessage(for: lang), succeeded: false)
            }
        }
    }
}
