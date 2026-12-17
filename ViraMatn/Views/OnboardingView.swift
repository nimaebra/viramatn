import SwiftUI
import ViraMatnCore

public struct OnboardingView: View {
    @Bindable var viewModel: SessionViewModel
    @Bindable var uiState: OnboardingUIState
    @Namespace private var onboardNS
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    public var onFinish: () -> Void

    public init(viewModel: SessionViewModel, onFinish: @escaping () -> Void) {
        self.viewModel = viewModel
        self.uiState = viewModel.onboardingUI
        self.onFinish = onFinish
    }

    private var lang: AppLanguage { viewModel.settings.appLanguage }

    public var body: some View {
        ZStack {
            GlassWindowBackground(material: .hudWindow)

            VStack(spacing: 18) {
                headerSection
                stepIndicator
                stepContent
                Spacer(minLength: 0)
                footerNavigation
            }
            .padding(.horizontal, 26)
            .padding(.top, 28)
            .padding(.bottom, 22)
        }
        .frame(width: 580, height: 490)
        .environment(\.layoutDirection, lang.layoutDirection)
        .animation(reduceMotion ? nil : ViraMotion.smoothSpring, value: uiState.currentStep)
        .animation(reduceMotion ? nil : ViraMotion.smoothSpring, value: viewModel.accessibilityGranted)
        .onAppear {
            uiState.selectedProvider = viewModel.settings.selectedProvider
            viewModel.refreshAccessibilityStatus()
            uiState.pollTask?.cancel()
            uiState.pollTask = Task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(1))
                    viewModel.refreshAccessibilityStatus()
                }
            }
        }
        .onDisappear {
            uiState.pollTask?.cancel()
            uiState.pollTask = nil
        }
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(alignment: .center, spacing: 14) {
            ViraMark(size: 46)

            VStack(alignment: .leading, spacing: 3) {
                Text(lang == .persian ? "به ویرامتن خوش آمدید" : "Welcome to ViraMatn")
                    .font(ViraFont.ui(size: 20, weight: .bold))
                Text(lang == .persian
                     ? "دستیار سبک، متن‌باز و محرمانهٔ نگارش فارسی در مک"
                     : "Lightweight, open-source, privacy-first Persian writing assistant")
                .font(ViraFont.ui(size: 12.5))
                .foregroundStyle(.secondary)
            }

            Spacer()

            HStack(spacing: 2) {
                ForEach(AppLanguage.allCases) { language in
                    let selected = viewModel.settings.appLanguage == language
                    Button {
                        withAnimation(reduceMotion ? nil : ViraMotion.snappySpring) {
                            viewModel.settings.appLanguage = language
                        }
                    } label: {
                        Text(language.displayName)
                            .font(ViraFont.ui(size: 11.5, weight: selected ? .semibold : .medium))
                            .foregroundStyle(selected ? Color.primary : Color.secondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4.5)
                            .background {
                                if selected {
                                    Capsule()
                                        .fill(ViraColors.activeThumb)
                                        .shadow(color: Color.black.opacity(0.08), radius: 2, x: 0, y: 1)
                                        .matchedGeometryEffect(id: "onboardLangThumb", in: onboardNS)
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
    }

    // MARK: - Step Indicator

    private var stepIndicator: some View {
        HStack(spacing: 8) {
            stepTabButton(
                step: 0,
                title: lang == .persian ? "۱. مجوز دسترسی و روش کار" : "1. Permissions & Flow",
                icon: "hand.raised"
            )
            stepTabButton(
                step: 1,
                title: lang == .persian ? "۲. اتصال هوش مصنوعی (اختیاری)" : "2. AI Setup (Optional)",
                icon: "sparkles"
            )
        }
        .padding(3.5)
        .background(RoundedRectangle(cornerRadius: ViraDesignRadii.dock, style: .continuous).fill(ViraColors.controlTrack))
        .overlay(RoundedRectangle(cornerRadius: ViraDesignRadii.dock, style: .continuous).strokeBorder(ViraColors.hairlineBorder, lineWidth: 0.75))
    }

    private func stepTabButton(step: Int, title: String, icon: String) -> some View {
        let active = uiState.currentStep == step
        return Button {
            withAnimation(reduceMotion ? nil : ViraMotion.snappySpring) {
                uiState.currentStep = step
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 11.5, weight: active ? .semibold : .regular))
                    .foregroundStyle(active ? ViraColors.brandPrimary : Color.secondary)
                Text(title)
                    .font(ViraFont.ui(size: 12, weight: active ? .semibold : .medium))
                    .foregroundStyle(active ? Color.primary : Color.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6.5)
            .background {
                if active {
                    RoundedRectangle(cornerRadius: ViraDesignRadii.button, style: .continuous)
                        .fill(ViraColors.activeThumb)
                        .shadow(color: Color.black.opacity(0.08), radius: 3, x: 0, y: 1)
                        .matchedGeometryEffect(id: "onboardStepThumb", in: onboardNS)
                }
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Step Body

    @ViewBuilder
    private var stepContent: some View {
        if uiState.currentStep == 0 {
            VStack(spacing: 14) {
                SettingsCard {
                    HStack(alignment: .center, spacing: 14) {
                        ZStack {
                            Circle()
                                .fill((viewModel.accessibilityGranted ? ViraColors.successEmerald : ViraColors.warningAmber).opacity(0.14))
                                .frame(width: 44, height: 44)
                            Image(systemName: viewModel.accessibilityGranted ? "checkmark.shield.fill" : "hand.raised.fill")
                                .font(.system(size: 20))
                                .foregroundStyle(viewModel.accessibilityGranted ? ViraColors.successEmerald : ViraColors.warningAmber)
                                .contentTransition(.symbolEffect(.replace))
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text(lang == .persian ? "دسترسی Accessibility مک" : "macOS Accessibility Permission")
                                .font(ViraFont.ui(size: 14, weight: .bold))
                            Text(lang == .persian
                                 ? "ویرامتن فقط هنگام زدن میان‌بر (\(viewModel.settings.hotkey.displayString)) متن انتخاب‌شده را می‌خواند و بعد از تأیید شما در همان جا جایگزین می‌کند."
                                 : "Used only when you press \(viewModel.settings.hotkey.displayString) to capture selected text and replace your approved revision.")
                            .font(ViraFont.ui(size: 12))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        }

                        Spacer()

                        if viewModel.accessibilityGranted {
                            Label(lang == .persian ? "فعال است" : "Granted", systemImage: "checkmark.circle.fill")
                                .font(ViraFont.ui(size: 12, weight: .semibold))
                                .foregroundStyle(ViraColors.successEmerald)
                        } else {
                            Button(lang == .persian ? "اعطای مجوز" : "Grant Access") {
                                viewModel.onRequestAccessibility?()
                                viewModel.onOpenAccessibilitySettings?()
                            }
                            .buttonStyle(ViraPrimaryButtonStyle())
                        }
                    }
                }

                SettingsCard {
                    Text(lang == .persian ? "تجربهٔ سریع ویرامتن در ۳ گام" : "How ViraMatn Works")
                        .font(ViraFont.ui(size: 13, weight: .semibold))

                    HStack(spacing: 10) {
                        flowStepPill(
                            icon: "cursorarrow.click.2",
                            title: lang == .persian ? "انتخاب متن" : "Select Text",
                            detail: lang == .persian ? "در هر برنامهٔ مک" : "In any Mac app"
                        )
                        Image(systemName: lang == .persian ? "chevron.left" : "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.tertiary)
                        flowStepPill(
                            icon: "command",
                            title: viewModel.settings.hotkey.displayString,
                            detail: lang == .persian ? "اصلاح آنی آفلاین" : "Instant normalizer"
                        )
                        Image(systemName: lang == .persian ? "chevron.left" : "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.tertiary)
                        flowStepPill(
                            icon: "return",
                            title: lang == .persian ? "جایگزینی" : "Replace",
                            detail: lang == .persian ? "با یک کلید Enter" : "With one Enter"
                        )
                    }
                }
            }
            .transition(.opacity.combined(with: .offset(x: lang == .persian ? 10 : -10)))
        } else {
            SettingsCard {
                Text(lang == .persian ? "اتصال به هوش مصنوعی رایگان یا محلی (BYOK)" : "Connect Free-Tier or Local AI (BYOK)")
                    .font(ViraFont.ui(size: 14, weight: .bold))
                Text(lang == .persian
                     ? "کلید API مستقیماً در Keychain مک ذخیره می‌شود و هیچ سرور واسطی وجود ندارد."
                     : "API keys are stored exclusively in macOS Keychain with direct requests.")
                .font(ViraFont.ui(size: 11.5))
                .foregroundStyle(.secondary)

                HStack(spacing: 6) {
                    ForEach([LLMProviderKind.gemini, .groq, .openRouter, .ollama]) { kind in
                        let selected = uiState.selectedProvider == kind
                        Button {
                            withAnimation(reduceMotion ? nil : ViraMotion.snappySpring) {
                                uiState.selectedProvider = kind
                                viewModel.settings.selectedProvider = kind
                                uiState.testResult = nil
                            }
                        } label: {
                            Text(kind == .ollama ? "Ollama" : kind.displayName.replacingOccurrences(of: "Google ", with: ""))
                                .font(ViraFont.ui(size: 12, weight: selected ? .semibold : .medium))
                                .foregroundStyle(selected ? ViraColors.brandPrimary : Color.secondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 7)
                                .background(
                                    RoundedRectangle(cornerRadius: ViraDesignRadii.button, style: .continuous)
                                        .fill(selected ? ViraColors.brandTint : ViraColors.controlTrack)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: ViraDesignRadii.button, style: .continuous)
                                        .strokeBorder(selected ? ViraColors.brandBorder : ViraColors.hairlineBorder, lineWidth: 0.85)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }

                if uiState.selectedProvider == .ollama {
                    HStack(spacing: 8) {
                        Image(systemName: "desktopcomputer")
                            .foregroundStyle(ViraColors.brandPrimary)
                        Text(lang == .persian
                             ? "مدل‌ها به‌صورت کاملاً آفلاین روی مک شما اجرا می‌شوند (http://localhost:11434)."
                             : "Runs 100% locally on your Mac via Ollama (http://localhost:11434).")
                        .font(ViraFont.ui(size: 12))
                        .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                } else {
                    ViraSecureField(
                        lang == .persian ? "کلید API را وارد کنید یا بچسبانید (⌘V / ⌃V)..." : "Paste API key (⌘V / ⌃V)...",
                        text: $uiState.apiKeyInput,
                        isRevealed: $uiState.revealAPIKey,
                        showsPasteButton: false,
                        onCommit: {
                            if !uiState.apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                saveAndTest()
                            }
                        }
                    )
                }

                HStack(spacing: 8) {
                    Button {
                        saveAndTest()
                    } label: {
                        HStack(spacing: 6) {
                            if uiState.isTesting {
                                ProgressView().controlSize(.small)
                            }
                            Text(lang == .persian ? "ذخیره و تست اتصال" : "Save & Test")
                                .font(ViraFont.ui(size: 12, weight: .semibold))
                        }
                    }
                    .buttonStyle(ViraSecondaryButtonStyle())
                    .disabled(uiState.isTesting || (uiState.selectedProvider.requiresAPIKey && uiState.apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))

                    if uiState.selectedProvider != .ollama {
                        Button {
                            if let clip = NSPasteboard.general.string(forType: .string)?
                                .trimmingCharacters(in: .whitespacesAndNewlines),
                               !clip.isEmpty {
                                uiState.apiKeyInput = clip
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "doc.on.clipboard")
                                    .font(.system(size: 11, weight: .semibold))
                                Text(L10n.pasteAction(lang))
                                    .font(ViraFont.ui(size: 12, weight: .medium))
                            }
                        }
                        .buttonStyle(ViraSecondaryButtonStyle())

                        if let helpURL = uiState.selectedProvider.apiKeyHelpURL {
                            Link(lang == .persian ? "کلید رایگان ↗" : "Free key ↗", destination: helpURL)
                                .font(ViraFont.ui(size: 11.5, weight: .medium))
                        }
                    }

                    Spacer()

                    if let testResult = uiState.testResult {
                        Text(testResult)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
            }
            .transition(.opacity.combined(with: .offset(x: lang == .persian ? -10 : 10)))
        }
    }

    private func flowStepPill(icon: String, title: String, detail: String) -> some View {
        VStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(ViraColors.brandPrimary)
            Text(title)
                .font(ViraFont.ui(size: 12, weight: .bold))
            Text(detail)
                .font(ViraFont.ui(size: 10.5))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: ViraDesignRadii.input, style: .continuous).fill(ViraColors.controlTrack))
    }

    // MARK: - Footer

    private var footerNavigation: some View {
        HStack {
            if uiState.currentStep == 1 {
                Button(lang == .persian ? "مرحلهٔ قبل" : "Back") {
                    withAnimation(reduceMotion ? nil : ViraMotion.snappySpring) {
                        uiState.currentStep = 0
                    }
                }
                .buttonStyle(ViraSecondaryButtonStyle(quiet: true))
            } else {
                Button(lang == .persian ? "شروع بدون هوش مصنوعی (فقط آفلاین)" : "Start Offline Only") {
                    finishOnboarding()
                }
                .buttonStyle(ViraSecondaryButtonStyle(quiet: true))
            }

            Spacer()

            if uiState.currentStep == 0 {
                Button {
                    withAnimation(reduceMotion ? nil : ViraMotion.snappySpring) {
                        uiState.currentStep = 1
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(lang == .persian ? "ادامه: تنظیم هوش مصنوعی" : "Next: AI Setup")
                            .font(ViraFont.ui(size: 12.5, weight: .semibold))
                        Image(systemName: lang == .persian ? "arrow.left" : "arrow.right")
                            .font(.system(size: 11, weight: .bold))
                    }
                }
                .buttonStyle(ViraPrimaryButtonStyle())
            } else {
                Button {
                    if !uiState.apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        try? viewModel.keychain.saveAPIKey(uiState.apiKeyInput, for: uiState.selectedProvider)
                    }
                    finishOnboarding()
                } label: {
                    Text(lang == .persian ? "شروع استفاده از ویرامتن" : "Get Started")
                        .font(ViraFont.ui(size: 12.5, weight: .semibold))
                }
                .buttonStyle(ViraPrimaryButtonStyle())
            }
        }
    }

    private func saveAndTest() {
        uiState.isTesting = true
        uiState.testResult = nil
        let selected = uiState.selectedProvider
        if selected.requiresAPIKey {
            try? viewModel.keychain.saveAPIKey(uiState.apiKeyInput, for: selected)
        }
        let config = viewModel.settings.currentLLMConfiguration()
        let key = viewModel.keychain.loadAPIKey(for: selected)

        Task {
            do {
                let reply = try await viewModel.llmProvider.testConnection(config: config, apiKey: key)
                uiState.isTesting = false
                uiState.testResult = lang == .persian ? "اتصال موفق: \(reply)" : "Connected: \(reply)"
            } catch let error as LLMError {
                uiState.isTesting = false
                uiState.testResult = error.localizedMessage(for: lang)
            } catch {
                uiState.isTesting = false
                uiState.testResult = error.localizedDescription
            }
        }
    }

    private func finishOnboarding() {
        viewModel.settings.hasCompletedOnboarding = true
        onFinish()
    }
}
