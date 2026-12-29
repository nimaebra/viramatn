import SwiftUI
import ViraMatnCore

struct NormalizerSettingsTab: View {
    @Bindable var viewModel: SessionViewModel
    @Bindable var uiState: SettingsUIState

    private var lang: AppLanguage { viewModel.settings.appLanguage }

    var body: some View {
        let livePreview = viewModel.normalizer.normalize(
            uiState.samplePreviewInput,
            options: viewModel.settings.normalizerOptions
        )

        VStack(spacing: 14) {
            SettingsCard {
                SettingsToggle(
                    title: lang == .persian ? "اصلاح نیم‌فاصله (ZWNJ)" : "Fix Half-Space (ZWNJ)",
                    subtitle: lang == .persian ? "می‌روم، کتاب‌ها، برنامه‌نویس، ساده‌ترین" : "Prefixes, suffixes, and Persian compounds",
                    isOn: Binding(
                        get: { viewModel.settings.normalizerOptions.fixHalfSpace },
                        set: { viewModel.settings.normalizerOptions.fixHalfSpace = $0 }
                    )
                )

                Divider().opacity(0.3)

                SettingsToggle(
                    title: lang == .persian ? "تبدیل حروف عربی به فارسی" : "Normalize Arabic Characters",
                    subtitle: lang == .persian ? "تبدیل ي/ى به ی، ك به ک و حذف کاراکترهای مزاحم" : "Converts ي/ى → ی, ك → ک, strips stray characters",
                    isOn: Binding(
                        get: { viewModel.settings.normalizerOptions.normalizeCharacters },
                        set: { viewModel.settings.normalizerOptions.normalizeCharacters = $0 }
                    )
                )

                Divider().opacity(0.3)

                SettingsToggle(
                    title: lang == .persian ? "اصلاح علائم نگارشی فارسی" : "Fix Persian Punctuation",
                    subtitle: lang == .persian ? "تبدیل «،»، «؛»، «؟»، ««» و تنظیم فاصله‌ها" : "Converts commas, semicolons, question marks & spacing",
                    isOn: Binding(
                        get: { viewModel.settings.normalizerOptions.fixPunctuation },
                        set: { viewModel.settings.normalizerOptions.fixPunctuation = $0 }
                    )
                )

                Divider().opacity(0.3)

                HStack {
                    Text(lang == .persian ? "تبدیل هوشمند ارقام (با حفظ URL و کد)" : "Smart Digit Conversion")
                        .font(ViraFont.ui(size: 13, weight: .semibold))
                    Spacer()
                    ViraDropdownSelect(
                        options: DigitConversionMode.allCases,
                        selection: Binding(
                            get: { viewModel.settings.normalizerOptions.digitConversion },
                            set: { viewModel.settings.normalizerOptions.digitConversion = $0 }
                        )
                    ) { mode in
                        L10n.digitModeTitle(mode, lang: lang)
                    }
                    .frame(width: 225)
                }
            }

            // Live Interactive Preview
            SettingsCard {
                HStack {
                    Label(
                        lang == .persian ? "پیش‌نمایش زندهٔ نرمال‌ساز" : "Live Normalizer Preview",
                        systemImage: "eye"
                    )
                    .font(ViraFont.ui(size: 12.5, weight: .semibold))
                    .foregroundStyle(ViraColors.brandPrimary)

                    Spacer()

                    Text(L10n.normalizerBadge(stats: livePreview.stats, lang: lang))
                        .font(ViraFont.ui(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                        .contentTransition(.numericText())
                }

                ViraTextField(
                    lang == .persian ? "متن آزمایشی را بنویسید یا بچسبانید..." : "Type or paste sample text...",
                    text: $uiState.samplePreviewInput,
                    leadingIcon: "text.cursor",
                    showsPasteButton: true
                )

                Text(livePreview.normalizedText)
                    .font(ViraFont.ui(size: 13, weight: .medium))
                    .foregroundStyle(.primary)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: ViraDesignRadii.button, style: .continuous)
                            .fill(ViraColors.canvasSurface)
                    )
                    .textSelection(.enabled)
            }

            SettingsCard {
                Text(lang == .persian ? "پیش‌فرض‌های ویرایش هوشمند" : "Default AI Style")
                    .font(ViraFont.ui(size: 13, weight: .semibold))

                HStack {
                    Text(lang == .persian ? "ضمیر و سطح خطاب" : "Default Pronoun")
                        .font(ViraFont.ui(size: 12.5, weight: .medium))
                    Spacer()
                    ViraDropdownSelect(
                        options: PronounLevel.allCases,
                        selection: Binding(
                            get: { viewModel.settings.defaultPronoun },
                            set: { viewModel.settings.defaultPronoun = $0 }
                        )
                    ) { pronoun in
                        L10n.pronounTitle(pronoun, lang: lang)
                    }
                    .frame(width: 205)
                }

                HStack {
                    Text(lang == .persian ? "میزان تعارف" : "Default Ta'arof")
                        .font(ViraFont.ui(size: 12.5, weight: .medium))
                    Spacer()
                    ViraDropdownSelect(
                        options: TaarofLevel.allCases,
                        selection: Binding(
                            get: { viewModel.settings.defaultTaarof },
                            set: { viewModel.settings.defaultTaarof = $0 }
                        )
                    ) { taarof in
                        L10n.taarofTitle(taarof, lang: lang)
                    }
                    .frame(width: 205)
                }
            }
        }
    }
}
