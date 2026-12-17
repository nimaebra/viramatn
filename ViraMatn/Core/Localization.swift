import Foundation

public enum L10n {
    public static func appName(_ lang: AppLanguage) -> String {
        lang == .persian ? "ویرامتن" : "ViraMatn"
    }

    public static func subtitle(_ lang: AppLanguage) -> String {
        lang == .persian ? "دستیار هوشمند نگارش فارسی" : "Persian-First AI Writing Assistant"
    }

    // MARK: - Digits helper
    public static func formatNumber(_ value: Int, for lang: AppLanguage) -> String {
        let raw = String(value)
        guard lang == .persian else { return raw }
        let persianDigits: [Character: Character] = [
            "0": "۰", "1": "۱", "2": "۲", "3": "۳", "4": "۴",
            "5": "۵", "6": "۶", "7": "۷", "8": "۸", "9": "۹"
        ]
        return String(raw.map { persianDigits[$0] ?? $0 })
    }

    // MARK: - Normalizer Badge
    public static func normalizerBadge(stats: NormalizerStats, lang: AppLanguage) -> String {
        guard stats.totalFixes > 0 else {
            return lang == .persian ? "نگارش سالم است" : "No local fixes needed"
        }
        var parts: [String] = []
        if stats.zwnjFixes > 0 {
            let n = formatNumber(stats.zwnjFixes, for: lang)
            parts.append(lang == .persian ? "\(n) نیم‌فاصله" : "\(n) ZWNJ")
        }
        if stats.charFixes > 0 {
            let n = formatNumber(stats.charFixes, for: lang)
            parts.append(lang == .persian ? "\(n) حرف عربی" : "\(n) Arabic chars")
        }
        if stats.punctuationFixes > 0 {
            let n = formatNumber(stats.punctuationFixes, for: lang)
            parts.append(lang == .persian ? "\(n) علامت نگارشی" : "\(n) punctuation")
        }
        if stats.digitFixes > 0 {
            let n = formatNumber(stats.digitFixes, for: lang)
            parts.append(lang == .persian ? "\(n) عدد" : "\(n) digits")
        }
        return parts.joined(separator: lang == .persian ? "، " : " · ")
    }

    public static func normalizerTooltip(stats: NormalizerStats, lang: AppLanguage) -> String {
        guard stats.totalFixes > 0 else {
            return lang == .persian
                ? "متن از نظر نیم‌فاصله، حروف فارسی، علائم نگارشی و ارقام سالم است.\nبرای مشاهدهٔ جزئیات کلیک کنید."
                : "No ZWNJ, Arabic-character, punctuation, or digit fixes needed.\nClick to inspect breakdown."
        }
        let zwnj = formatNumber(stats.zwnjFixes, for: lang)
        let chars = formatNumber(stats.charFixes, for: lang)
        let punct = formatNumber(stats.punctuationFixes, for: lang)
        let digits = formatNumber(stats.digitFixes, for: lang)
        if lang == .persian {
            return [
                "اصلاحات آفلاین (۰ توکن):",
                "• نیم‌فاصله (ZWNJ): \(zwnj)",
                "• حروف عربی به فارسی (ي/ك ← ی/ک): \(chars)",
                "• علائم نگارشی و فاصله‌گذاری: \(punct)",
                "• ارقام هوشمند: \(digits)",
                "برای جزئیات بیشتر کلیک کنید"
            ].joined(separator: "\n")
        }
        return [
            "Offline normalizer fixes (0 tokens):",
            "• Half-space (ZWNJ): \(zwnj)",
            "• Arabic → Persian chars (ي/ك): \(chars)",
            "• Punctuation & spacing: \(punct)",
            "• Smart digits: \(digits)",
            "Click for full breakdown"
        ].joined(separator: "\n")
    }

    // MARK: - Popover & Actions
    public static func overviewTab(_ lang: AppLanguage) -> String {
        lang == .persian ? "کامل" : "All"
    }

    public static func diffTab(_ lang: AppLanguage) -> String {
        lang == .persian ? "تغییرات" : "Diff"
    }

    public static func cleanTab(_ lang: AppLanguage) -> String {
        lang == .persian ? "نهایی" : "Clean"
    }

    public static func originalSectionTitle(_ lang: AppLanguage) -> String {
        lang == .persian ? "متن نوشته‌شده" : "Original"
    }

    public static func fixedSectionTitle(_ lang: AppLanguage) -> String {
        lang == .persian ? "نسخهٔ اصلاح‌شده" : "Fixed"
    }

    public static func wordDiffSectionTitle(_ lang: AppLanguage) -> String {
        lang == .persian ? "تفاوت کلمه‌به‌کلمه" : "Word Diff"
    }

    public static func replaceAction(_ lang: AppLanguage) -> String {
        lang == .persian ? "جایگزینی" : "Replace"
    }

    public static func copyAction(_ lang: AppLanguage) -> String {
        lang == .persian ? "کپی" : "Copy"
    }

    public static func regenerateAction(_ lang: AppLanguage) -> String {
        lang == .persian ? "تنظیم دوباره" : "Regenerate"
    }

    public static func normalizerOnlyAction(_ lang: AppLanguage) -> String {
        lang == .persian ? "فقط نرمال‌سازی" : "Normalize Only"
    }

    public static func noAIBadge(_ lang: AppLanguage) -> String {
        lang == .persian ? "بدون AI" : "No AI"
    }

    public static func localNormalizerOnlyBanner(_ lang: AppLanguage) -> String {
        lang == .persian ? "نرمال‌ساز محلی • بدون هوش مصنوعی (۰ توکن)" : "Local Normalizer · No AI (0 tokens)"
    }

    public static func scratchpadHint(_ lang: AppLanguage) -> String {
        lang == .persian
            ? "متن خود را اینجا بنویسید یا بچسبانید، سپس نرمال‌سازی یا ویرایش با هوش مصنوعی را بزنید..."
            : "Type or paste Persian text here, then normalize or refine with AI..."
    }

    public static func streamingLabel(_ lang: AppLanguage) -> String {
        lang == .persian ? "در حال ویرایش هوشمند..." : "Refining..."
    }

    public static func stopStreaming(_ lang: AppLanguage) -> String {
        lang == .persian ? "توقف" : "Stop"
    }

    public static func missingKeyBanner(_ lang: AppLanguage, provider: LLMProviderKind) -> String {
        lang == .persian
            ? "نرمال‌ساز آفلاین انجام شد. برای بازنویسی لحن، کلید \(provider.localizedName(for: lang)) را در تنظیمات وارد کنید."
            : "Offline normalization applied. Add a \(provider.localizedName(for: lang)) key in Settings for AI tone refinement."
    }

    public static func openSettings(_ lang: AppLanguage) -> String {
        lang == .persian ? "تنظیمات" : "Settings"
    }

    public static func retry(_ lang: AppLanguage) -> String {
        lang == .persian ? "تلاش مجدد" : "Retry"
    }

    public static func copiedToast(_ lang: AppLanguage) -> String {
        lang == .persian ? "در کلیپ‌بورد کپی شد" : "Copied to clipboard"
    }

    // MARK: - Tone / Pronoun / Taarof / Modifiers
    public static func toneTitle(_ tone: ToneMode, lang: AppLanguage) -> String {
        switch (tone, lang) {
        case (.colloquial, .persian): "محاوره‌ای"
        case (.colloquial, .english): "Colloquial"
        case (.friendly, .persian): "صمیمی"
        case (.friendly, .english): "Friendly"
        case (.formal, .persian): "رسمی"
        case (.formal, .english): "Formal"
        case (.administrative, .persian): "اداری"
        case (.administrative, .english): "Administrative"
        }
    }

    public static func pronounTitle(_ level: PronounLevel, lang: AppLanguage) -> String {
        switch (level, lang) {
        case (.informalYou, .persian): "تو"
        case (.informalYou, .english): "تو (Informal)"
        case (.politeYou, .persian): "شما"
        case (.politeYou, .english): "شما (Polite)"
        case (.respectful, .persian): "محترمانه (بفرمایید)"
        case (.respectful, .english): "Respectful"
        }
    }

    public static func pronounCompactTitle(_ level: PronounLevel, lang: AppLanguage) -> String {
        switch (level, lang) {
        case (.informalYou, .persian): "تو"
        case (.informalYou, .english): "تو"
        case (.politeYou, .persian): "شما"
        case (.politeYou, .english): "شما"
        case (.respectful, .persian): "محترمانه"
        case (.respectful, .english): "Respectful"
        }
    }

    public static func taarofTitle(_ level: TaarofLevel, lang: AppLanguage) -> String {
        switch (level, lang) {
        case (.minimal, .persian): "ساده و مستقیم"
        case (.minimal, .english): "Direct"
        case (.balanced, .persian): "متعادل"
        case (.balanced, .english): "Balanced"
        case (.polite, .persian): "مؤدبانه و با تعارف"
        case (.polite, .english): "Polite & Ta'arof"
        }
    }

    public static func taarofCompactTitle(_ level: TaarofLevel, lang: AppLanguage) -> String {
        switch (level, lang) {
        case (.minimal, .persian): "ساده"
        case (.minimal, .english): "Direct"
        case (.balanced, .persian): "متعادل"
        case (.balanced, .english): "Balanced"
        case (.polite, .persian): "با تعارف"
        case (.polite, .english): "Polite"
        }
    }

    public static func modifierTitle(_ mod: QuickModifier, lang: AppLanguage) -> String {
        switch (mod, lang) {
        case (.proofreadOnly, .persian): "فقط اصلاح خطا"
        case (.proofreadOnly, .english): "Proofread Only"
        case (.shorter, .persian): "کوتاه‌تر"
        case (.shorter, .english): "Shorter"
        case (.naturalFlow, .persian): "روان‌تر (رفع ترجمه‌زدگی)"
        case (.naturalFlow, .english): "Natural Flow"
        }
    }

    public static func digitModeTitle(_ mode: DigitConversionMode, lang: AppLanguage) -> String {
        switch (mode, lang) {
        case (.none, .persian): "بدون تغییر"
        case (.none, .english): "Keep As-Is"
        case (.toPersian, .persian): "تبدیل به ارقام فارسی (۰-۹)"
        case (.toPersian, .english): "Convert to Persian (۰-۹)"
        case (.toLatin, .persian): "تبدیل به ارقام انگلیسی (0-9)"
        case (.toLatin, .english): "Convert to Latin (0-9)"
        }
    }

    // MARK: - Menu Bar
    public static func menuOpenPopover(_ lang: AppLanguage) -> String {
        lang == .persian ? "باز کردن ویرامتن" : "Open ViraMatn"
    }

    public static func menuNormalizeClipboard(_ lang: AppLanguage) -> String {
        lang == .persian ? "نرمال‌سازی سریع کلیپ‌بورد" : "Quick Normalize Clipboard"
    }

    public static func menuCopyLastResult(_ lang: AppLanguage) -> String {
        lang == .persian ? "کپی آخرین نتیجه" : "Copy Last Result"
    }

    public static func menuRecentEdits(_ lang: AppLanguage) -> String {
        lang == .persian ? "ویرایش‌های اخیر" : "Recent Edits"
    }

    public static func menuNoRecentEdits(_ lang: AppLanguage) -> String {
        lang == .persian ? "هنوز ویرایشی ثبت نشده است" : "No recent edits yet"
    }

    public static func menuClearHistory(_ lang: AppLanguage) -> String {
        lang == .persian ? "پاک کردن تاریخچه" : "Clear History"
    }

    public static func menuHistoryHint(_ lang: AppLanguage) -> String {
        lang == .persian ? "کلیک: کپی • ⌥+کلیک: باز کردن در ویرامتن" : "Click: Copy • ⌥+Click: Open in ViraMatn"
    }

    public static func menuOpenInViraMatnPrefix(_ lang: AppLanguage) -> String {
        lang == .persian ? "باز کردن: " : "Open: "
    }

    public static func menuOnboarding(_ lang: AppLanguage) -> String {
        lang == .persian ? "راهنمای راه‌اندازی و دسترسی" : "Setup & Permissions"
    }

    public static func menuSettings(_ lang: AppLanguage) -> String {
        lang == .persian ? "تنظیمات..." : "Settings..."
    }

    public static func menuQuit(_ lang: AppLanguage) -> String {
        lang == .persian ? "خروج از ویرامتن" : "Quit ViraMatn"
    }

    // MARK: - Dock, Paste & Inputs
    public static func showInDockTitle(_ lang: AppLanguage) -> String {
        lang == .persian ? "نمایش آیکون در Dock" : "Show Icon in Dock"
    }

    public static func showInDockSubtitle(_ lang: AppLanguage) -> String {
        lang == .persian
            ? "مانند Grammarly، آیکون ویرامتن در Dock و نوار منو نمایش داده می‌شود"
            : "Show ViraMatn in both the Dock (like Grammarly) and menu bar"
    }

    public static func pasteAction(_ lang: AppLanguage) -> String {
        lang == .persian ? "چسباندن" : "Paste"
    }

    public static func clearAction(_ lang: AppLanguage) -> String {
        lang == .persian ? "پاک کردن" : "Clear"
    }

    // MARK: - Fallback Models & Guardrails
    public static func fallbackSectionTitle(_ lang: AppLanguage) -> String {
        lang == .persian ? "مدل‌های پشتیبان (Fallback)" : "Fallback Models"
    }

    public static func fallbackSectionSubtitle(_ lang: AppLanguage) -> String {
        lang == .persian
            ? "در صورت خطا، محدودیت یا کندی مدل اصلی، به‌ترتیب از این مدل‌ها استفاده می‌شود"
            : "Automatically fails over in order on errors, rate limits, or slow first token"
    }

    public static func firstTokenTimeoutTitle(_ lang: AppLanguage) -> String {
        lang == .persian ? "زمان انتظار نخستین پاسخ" : "First-Token Timeout"
    }

    public static func addFallbackAction(_ lang: AppLanguage) -> String {
        lang == .persian ? "افزودن مدل پشتیبان" : "Add Fallback Model"
    }

    public static func guardrailsSectionTitle(_ lang: AppLanguage) -> String {
        lang == .persian ? "مصرف توکن و محافظت API" : "Token Usage & API Guardrails"
    }

    public static func manualAIOnlyTitle(_ lang: AppLanguage) -> String {
        lang == .persian ? "فقط با کلیک دستی (صرفه‌جویی در API پولی)" : "Manual AI Only (Save Paid API Tokens)"
    }

    public static func manualAIOnlySubtitle(_ lang: AppLanguage) -> String {
        lang == .persian
            ? "با باز شدن پنجره فقط نرمال‌ساز آفلاین اجرا می‌شود؛ برای بازنویسی دکمهٔ هوش مصنوعی را بزنید"
            : "Run offline normalizer on open; only call AI when you click Refine or choose a tone"
    }

    public static func refineWithAIAction(_ lang: AppLanguage) -> String {
        lang == .persian ? "ویرایش با هوش مصنوعی" : "Refine with AI"
    }

    public static func continueAnywayAction(_ lang: AppLanguage) -> String {
        lang == .persian ? "ادامه در هر حال" : "Continue Anyway"
    }

    public static func dailyBudgetReachedBanner(_ lang: AppLanguage, used: Int, budget: Int) -> String {
        lang == .persian
            ? "سقف مصرف روزانهٔ ابری (\(formatNumber(used, for: lang)) از \(formatNumber(budget, for: lang)) توکن) پر شد. ویرایش خودکار متوقف است."
            : "Daily cloud token budget reached (\(used) / \(budget) tokens). Auto-AI is paused."
    }

    public static func cachedBadge(_ lang: AppLanguage) -> String {
        lang == .persian ? "از حافظه (۰ توکن)" : "Cached (0 tok)"
    }

    public static func fallbackBadge(_ lang: AppLanguage) -> String {
        lang == .persian ? "پشتیبان" : "Fallback"
    }

    public static func tokenPill(_ tokens: Int, isEstimated: Bool, lang: AppLanguage) -> String {
        let formatted = formatNumber(tokens, for: lang)
        let prefix = isEstimated ? "~" : ""
        return lang == .persian ? "\(prefix)\(formatted) توکن" : "\(prefix)\(formatted) tok"
    }

    // MARK: - Updates
    public static func menuCheckForUpdates(_ lang: AppLanguage) -> String {
        lang == .persian ? "بررسی به‌روزرسانی..." : "Check for Updates..."
    }

    public static func updateAvailableTitle(_ lang: AppLanguage) -> String {
        lang == .persian ? "نسخهٔ جدید ویرامتن منتشر شد" : "Update Available"
    }

    public static func upToDateTitle(_ lang: AppLanguage) -> String {
        lang == .persian ? "ویرامتن به‌روز است" : "You're Up to Date"
    }

    public static func noReleasesPublishedTitle(_ lang: AppLanguage) -> String {
        lang == .persian ? "هنوز نسخه‌ای منتشر نشده است" : "No Releases Published Yet"
    }

    public static func downloadUpdateAction(_ lang: AppLanguage) -> String {
        lang == .persian ? "دانلود نسخهٔ جدید" : "Download Update"
    }

    public static func autoCheckUpdatesTitle(_ lang: AppLanguage) -> String {
        lang == .persian ? "بررسی خودکار به‌روزرسانی‌ها" : "Automatically check for updates"
    }

    // MARK: - Custom Prompt Bar & Scratchpad Drafting
    public static func promptBarPlaceholder(isDraftMode: Bool, lang: AppLanguage) -> String {
        if isDraftMode {
            return lang == .persian
                ? "چه متنی بنویسم؟ (مثلاً: ایمیل رسمی مرخصی)"
                : "Ask ViraMatn to draft... (e.g., formal leave email)"
        }
        return lang == .persian
            ? "تغییر دلخواه بنویسید... (خلاصه، رسمی‌تر، نکات کلیدی...)"
            : "Describe your change... (summarize, polish, bullet points...)"
    }

    public static func promptBarSendTooltip(_ lang: AppLanguage) -> String {
        lang == .persian ? "اجرای دستور (Return)" : "Run instruction (Return)"
    }

    public static func recentPromptsTooltip(_ lang: AppLanguage) -> String {
        lang == .persian ? "دستورهای اخیر (↑ / ↓)" : "Recent prompts (↑ / ↓)"
    }

    public static func clearRecentPrompts(_ lang: AppLanguage) -> String {
        lang == .persian ? "پاک کردن دستورهای اخیر" : "Clear Recent Prompts"
    }

    public static func resetToOriginalAction(_ lang: AppLanguage) -> String {
        lang == .persian ? "بازگشت به اصل" : "Reset"
    }

    public static func activeCustomInstructionPrefix(_ lang: AppLanguage) -> String {
        lang == .persian ? "دستور فعال:" : "Applied:"
    }

    public static func scratchpadStarterPrompts(_ lang: AppLanguage) -> [(title: String, prompt: String)] {
        if lang == .persian {
            return [
                ("ایمیل رسمی مرخصی", "یک ایمیل رسمی و محترمانه برای درخواست دو روز مرخصی بنویس"),
                ("پاسخ محترمانه", "یک پاسخ کوتاه، صمیمی و محترمانه برای تشکر و پیگیری بنویس"),
                ("پست کوتاه لینکدین", "یک پست کوتاه، حرفه‌ای و روان برای معرفی یک دستاورد کاری به فارسی بنویس")
            ]
        }
        return [
            ("Formal leave email", "یک ایمیل رسمی و محترمانه برای درخواست دو روز مرخصی بنویس"),
            ("Polite reply", "یک پاسخ کوتاه، صمیمی و محترمانه برای تشکر و پیگیری بنویس"),
            ("Persian LinkedIn post", "یک پست کوتاه، حرفه‌ای و روان برای معرفی یک دستاورد کاری به فارسی بنویس")
        ]
    }
}
