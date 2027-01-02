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
        let separator = lang == .persian ? "٬" : ","
        var raw = String(value)
        if value >= 10_000 {
            for offset in stride(from: raw.count - 3, to: 0, by: -3) {
                raw.insert(contentsOf: separator, at: raw.index(raw.startIndex, offsetBy: offset))
            }
        }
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

    // MARK: - Popover & Actions
    public static func originalSectionTitle(_ lang: AppLanguage) -> String {
        lang == .persian ? "متن نوشته‌شده" : "Original"
    }

    public static func fixedSectionTitle(_ lang: AppLanguage) -> String {
        lang == .persian ? "نسخهٔ اصلاح‌شده" : "Fixed"
    }

    public static func replaceAction(_ lang: AppLanguage) -> String {
        lang == .persian ? "جایگزینی" : "Replace"
    }

    public static func copyAction(_ lang: AppLanguage) -> String {
        lang == .persian ? "کپی" : "Copy"
    }

    public static func scratchpadHint(_ lang: AppLanguage) -> String {
        lang == .persian
            ? "متن خود را اینجا بنویسید یا بچسبانید"
            : "Type or paste Persian text here"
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

    public static func refineWithAIAction(_ lang: AppLanguage) -> String {
        lang == .persian ? "ویرایش با هوش مصنوعی" : "Refine with AI"
    }

    /// Names up to three lost facts. Each is isolated, so Latin text does not reorder a Persian sentence.
    public static func missingFactsBanner(_ facts: [String], _ lang: AppLanguage) -> String {
        var shown = facts.prefix(3).map { "\u{2068}\($0)\u{2069}" }
        if facts.count > shown.count { shown.append("…") }
        return lang == .persian
            ? "در متن تازه نیست: \(shown.joined(separator: "، "))"
            : "Missing from the new text: \(shown.joined(separator: ", "))"
    }

    public static func continueAnywayAction(_ lang: AppLanguage) -> String {
        lang == .persian ? "ادامه در هر حال" : "Continue anyway"
    }

    public static func dailyBudgetReachedBanner(_ lang: AppLanguage, used: Int, budget: Int) -> String {
        lang == .persian
            ? "سقف مصرف روزانهٔ ابری (\(formatNumber(used, for: lang)) از \(formatNumber(budget, for: lang)) توکن) پر شد. ویرایش خودکار متوقف است."
            : "Daily cloud token budget reached (\(used) / \(budget) tokens). Auto-AI is paused."
    }

    public static func cachedBadge(_ lang: AppLanguage) -> String {
        lang == .persian ? "از حافظه (۰ توکن)" : "Cached (0 tok)"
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

    public static func resetToOriginalAction(_ lang: AppLanguage) -> String {
        lang == .persian ? "بازگشت به اصل" : "Reset"
    }

    // MARK: - Card
    public static func copiedAction(_ lang: AppLanguage) -> String {
        lang == .persian ? "کپی شد" : "Copied"
    }

    public static func workingTitle(_ lang: AppLanguage) -> String {
        lang == .persian ? "در حال ویرایش…" : "Working…"
    }

    public static func noChangesTitle(_ lang: AppLanguage) -> String {
        lang == .persian ? "نیازی به اصلاح نبود" : "No changes needed"
    }

    public static func newTextTitle(_ lang: AppLanguage) -> String {
        lang == .persian ? "متن تازه" : "New text"
    }

    public static func offlineTitle(_ lang: AppLanguage) -> String {
        lang == .persian ? "فقط آفلاین" : "Offline only"
    }

    public static func closeAction(_ lang: AppLanguage) -> String {
        lang == .persian ? "بستن" : "Close"
    }

    public static func moreOptions(_ lang: AppLanguage) -> String {
        lang == .persian ? "گزینه‌های بیشتر" : "More options"
    }

    public static func viewMenuTitle(_ lang: AppLanguage) -> String {
        lang == .persian ? "نمایش" : "View"
    }

    public static func compareView(_ lang: AppLanguage) -> String {
        lang == .persian ? "مقایسه با متن اصلی" : "Compare with original"
    }

    public static func changesView(_ lang: AppLanguage) -> String {
        lang == .persian ? "متن با تغییرات" : "Marked changes"
    }

    public static func finalView(_ lang: AppLanguage) -> String {
        lang == .persian ? "متن نهایی (قابل ویرایش)" : "Final text (editable)"
    }

    public static func pronounMenuTitle(_ lang: AppLanguage) -> String {
        lang == .persian ? "ضمیر" : "Pronoun"
    }

    public static func taarofMenuTitle(_ lang: AppLanguage) -> String {
        lang == .persian ? "تعارف" : "Ta'arof"
    }

    public static func offlineOnlyToggle(_ lang: AppLanguage) -> String {
        lang == .persian ? "فقط آفلاین (بدون هوش مصنوعی)" : "Offline only (no AI)"
    }

    public static func offlineOnlyNotice(_ lang: AppLanguage) -> String {
        lang == .persian ? "هوش مصنوعی خاموش است." : "AI is turned off."
    }

    public static func turnOnAIAction(_ lang: AppLanguage) -> String {
        lang == .persian ? "روشن کردن" : "Turn on"
    }

    public static func customInstructionAction(_ lang: AppLanguage) -> String {
        lang == .persian ? "دستور دلخواه" : "Custom instruction"
    }

    public static func runAgainAction(_ lang: AppLanguage) -> String {
        lang == .persian ? "پاسخ تازه" : "New answer"
    }

    public static func noAccessNotice(_ lang: AppLanguage, app: String) -> String {
        lang == .persian
            ? "ویرامتن اجازهٔ خواندن متن در \u{2068}\(app)\u{2069} را ندارد."
            : "ViraMatn is not allowed to read text in \(app)."
    }

    public static func copiedInsteadNotice(_ lang: AppLanguage) -> String {
        lang == .persian ? "برنامهٔ مقصد در دسترس نبود. متن کپی شد؛ با ⌘V بچسبانید." : "The original app was not available. The text was copied; paste it with ⌘V."
    }

    public static func sampleTextAction(_ lang: AppLanguage) -> String {
        lang == .persian ? "متن نمونه" : "Sample text"
    }

    public static func toneMenuTitle(_ lang: AppLanguage) -> String {
        lang == .persian ? "لحن" : "Tone"
    }

    public static func openCardAction(_ lang: AppLanguage) -> String {
        lang == .persian ? "بررسی متن با ویرامتن" : "Check text with ViraMatn"
    }

    public static func changesTitle(_ count: Int, _ lang: AppLanguage) -> String {
        lang == .persian ? "\(formatNumber(count, for: lang)) اصلاح" : (count == 1 ? "1 change" : "\(count) changes")
    }

    public static func modifierChip(_ modifier: QuickModifier, _ lang: AppLanguage) -> String {
        switch (modifier, lang) {
        case (.proofreadOnly, .persian): "غلط‌گیری"
        case (.naturalFlow, .persian): "روان‌تر"
        case (.shorter, .persian): "کوتاه‌تر"
        case (.proofreadOnly, .english): "Fix errors"
        case (.naturalFlow, .english): "Smoother"
        case (.shorter, .english): "Shorter"
        }
    }
}
