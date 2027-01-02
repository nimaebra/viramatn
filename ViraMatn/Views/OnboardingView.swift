import SwiftUI
import ViraMatnCore

/// Two short steps: the permission the app needs, then an optional AI provider.
public struct OnboardingView: View {
    @Bindable var viewModel: SessionViewModel
    @Bindable var uiState: OnboardingUIState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    public var onFinish: () -> Void

    public init(viewModel: SessionViewModel, onFinish: @escaping () -> Void) {
        self.viewModel = viewModel
        self.uiState = viewModel.onboardingUI
        self.onFinish = onFinish
    }

    private var lang: AppLanguage { viewModel.settings.appLanguage }
    private var isFirstStep: Bool { uiState.currentStep == 0 }

    public var body: some View {
        ZStack {
            GlassWindowBackground(material: .windowBackground)
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 20) {
                header
                if isFirstStep {
                    permissionStep.transition(slide(from: .leading))
                } else {
                    providerStep.transition(slide(from: .trailing))
                }
                Spacer(minLength: 0)
                footer
            }
            .padding(.horizontal, 30)
            .padding(.top, 34)
            .padding(.bottom, 24)
        }
        .frame(width: 560, height: 470)
        .environment(\.layoutDirection, lang.layoutDirection)
        .animation(reduceMotion ? nil : ViraMotion.snappySpring, value: uiState.currentStep)
        .animation(reduceMotion ? nil : ViraMotion.snappySpring, value: viewModel.accessibilityGranted)
        .onAppear {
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

    private func slide(from edge: HorizontalEdge) -> AnyTransition {
        guard !reduceMotion else { return .opacity }
        let isLeft = (edge == .leading) == (lang.layoutDirection == .leftToRight)
        return .opacity.combined(with: .offset(x: isLeft ? -36 : 36))
    }

    private var header: some View {
        HStack(spacing: 12) {
            ViraMark(size: 38)
                .accessibilityHidden(true)
            Text(title)
                .font(ViraFont.ui(size: 19, weight: .bold))
                .accessibilityAddTraits(.isHeader)
            Spacer()
            ViraDropdownSelect(
                options: AppLanguage.allCases,
                selection: Binding(
                    get: { viewModel.settings.appLanguage },
                    set: { viewModel.settings.appLanguage = $0 }
                ),
                style: .capsuleCompact
            ) { $0.displayName }
                .fixedSize()
        }
    }

    private var title: String {
        if isFirstStep { return lang == .persian ? "به ویرامتن خوش آمدید" : "Welcome to ViraMatn" }
        return lang == .persian ? "هوش مصنوعی (اختیاری)" : "AI (optional)"
    }

    // MARK: Steps

    private var permissionStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 11) {
                step(1, lang == .persian ? "متن فارسی را در هر برنامه‌ای انتخاب کنید." : "Select Persian text in any app.")
                step(2, lang == .persian
                    ? "روی دکمهٔ کوچک کنار آن کلیک کنید یا \u{2066}\(viewModel.settings.hotkey.displayString)\u{2069} را بزنید."
                    : "Click the small button beside it, or press \(viewModel.settings.hotkey.displayString).")
                step(3, lang == .persian ? "اصلاحات را ببینید و با Enter جایگزین کنید." : "Look at the changes and press Enter to replace.")
            }

            SettingsCard {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(MacPermission.title(lang))
                            .font(ViraFont.ui(size: 13.5, weight: .semibold))
                        Text(lang == .persian
                            ? "برای دیدن متن انتخاب‌شده و جایگزینی آن لازم است. تا کارت را باز نکنید، متنی از مک شما بیرون نمی‌رود."
                            : "Needed to see the selected text and replace it. No text leaves your Mac until you open the card.")
                            .font(ViraFont.ui(size: 12))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if !viewModel.accessibilityGranted {
                            Text(MacPermission.steps(lang))
                                .font(ViraFont.ui(size: 12, weight: .medium))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer(minLength: 8)
                    if viewModel.accessibilityGranted {
                        Label(lang == .persian ? "فعال است" : "Allowed", systemImage: "checkmark.circle.fill")
                            .font(ViraFont.ui(size: 12.5, weight: .semibold))
                            .foregroundStyle(ViraColors.successEmerald)
                            .fixedSize()
                    } else {
                        Button(lang == .persian ? "دادن مجوز" : "Allow") {
                            viewModel.onRequestAccessibility?()
                            viewModel.onOpenAccessibilitySettings?()
                        }
                        .buttonStyle(ViraPrimaryButtonStyle())
                        .fixedSize()
                    }
                }
            }
        }
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(L10n.formatNumber(number, for: lang))
                .font(ViraFont.ui(size: 13.5, weight: .bold))
                .foregroundStyle(ViraColors.brandPrimary)
                .frame(width: 14)
            Text(text)
                .font(ViraFont.ui(size: 13.5))
        }
        .accessibilityElement(children: .combine)
    }

    private var providerStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(lang == .persian
                ? "اصلاح نیم‌فاصله و نشانه‌ها همین حالا بدون اینترنت کار می‌کند. برای بازنویسی و تغییر لحن، یک ارائه‌دهنده انتخاب کنید."
                : "Spacing and punctuation fixes already work offline. To rephrase or change tone, choose a provider.")
                .font(ViraFont.ui(size: 13))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            SettingsCard {
                ProviderSetupForm(
                    viewModel: viewModel,
                    uiState: viewModel.settingsUI,
                    providers: [.gemini, .groq, .openRouter, .ollama]
                )
            }
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack {
            if !isFirstStep {
                Button(lang == .persian ? "قبلی" : "Back") { uiState.currentStep = 0 }
                    .buttonStyle(ViraSecondaryButtonStyle(quiet: true))
            }
            Spacer()
            Button {
                if isFirstStep {
                    uiState.currentStep = 1
                } else {
                    finish()
                }
            } label: {
                Text(isFirstStep
                    ? (lang == .persian ? "بعدی" : "Next")
                    : (lang == .persian ? "شروع" : "Start"))
                    .font(ViraFont.ui(size: 13, weight: .semibold))
                    .frame(minWidth: 70)
            }
            .buttonStyle(ViraPrimaryButtonStyle())
            .keyboardShortcut(.defaultAction)
        }
    }

    private func finish() {
        // A key that was typed but not tested still counts.
        let key = viewModel.settingsUI.apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if !key.isEmpty {
            try? viewModel.keychain.saveAPIKey(key, for: viewModel.settings.selectedProvider)
            viewModel.settingsUI.apiKeyInput = ""
        }
        viewModel.settings.hasCompletedOnboarding = true
        onFinish()
    }
}
