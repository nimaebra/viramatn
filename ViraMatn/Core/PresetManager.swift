import Foundation

public enum PresetSection: String, CaseIterable, Identifiable, Sendable {
    case tones
    case pronouns
    case taarof
    case modifiers

    public var id: String { rawValue }
}

public struct PresetEntry: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let titleFa: String
    public let titleEn: String
    public let descriptionFa: String
    public let descriptionEn: String
    public let instruction: String

    public init(
        id: String,
        titleFa: String,
        titleEn: String,
        descriptionFa: String,
        descriptionEn: String,
        instruction: String
    ) {
        self.id = id
        self.titleFa = titleFa
        self.titleEn = titleEn
        self.descriptionFa = descriptionFa
        self.descriptionEn = descriptionEn
        self.instruction = instruction
    }

    public func title(for language: AppLanguage) -> String {
        language == .persian ? titleFa : titleEn
    }

    public func description(for language: AppLanguage) -> String {
        language == .persian ? descriptionFa : descriptionEn
    }

    public func updatingInstruction(_ newInstruction: String) -> PresetEntry {
        PresetEntry(
            id: id,
            titleFa: titleFa,
            titleEn: titleEn,
            descriptionFa: descriptionFa,
            descriptionEn: descriptionEn,
            instruction: newInstruction
        )
    }
}

public struct PresetCatalog: Codable, Sendable, Equatable {
    public let version: Int
    public let baseSystemPrompt: String
    public let tones: [PresetEntry]
    public let pronouns: [PresetEntry]
    public let taarof: [PresetEntry]
    public let modifiers: [PresetEntry]

    public init(
        version: Int,
        baseSystemPrompt: String,
        tones: [PresetEntry],
        pronouns: [PresetEntry],
        taarof: [PresetEntry],
        modifiers: [PresetEntry]
    ) {
        self.version = version
        self.baseSystemPrompt = baseSystemPrompt
        self.tones = tones
        self.pronouns = pronouns
        self.taarof = taarof
        self.modifiers = modifiers
    }

    public func toneEntry(_ tone: ToneMode) -> PresetEntry? {
        tones.first { $0.id == tone.rawValue }
    }

    public func pronounEntry(_ pronoun: PronounLevel) -> PresetEntry? {
        pronouns.first { $0.id == pronoun.rawValue }
    }

    public func taarofEntry(_ level: TaarofLevel) -> PresetEntry? {
        taarof.first { $0.id == level.rawValue }
    }

    public func modifierEntry(_ modifier: QuickModifier) -> PresetEntry? {
        modifiers.first { $0.id == modifier.rawValue }
    }

    public func entries(for section: PresetSection) -> [PresetEntry] {
        switch section {
        case .tones: tones
        case .pronouns: pronouns
        case .taarof: taarof
        case .modifiers: modifiers
        }
    }

    public func entry(in section: PresetSection, id: String) -> PresetEntry? {
        entries(for: section).first { $0.id == id }
    }

    public func updatingBaseSystemPrompt(_ newPrompt: String) -> PresetCatalog {
        PresetCatalog(
            version: version,
            baseSystemPrompt: newPrompt,
            tones: tones,
            pronouns: pronouns,
            taarof: taarof,
            modifiers: modifiers
        )
    }

    public func updatingInstruction(_ newInstruction: String, in section: PresetSection, entryID: String) -> PresetCatalog {
        func update(_ list: [PresetEntry]) -> [PresetEntry] {
            list.map { $0.id == entryID ? $0.updatingInstruction(newInstruction) : $0 }
        }
        return PresetCatalog(
            version: version,
            baseSystemPrompt: baseSystemPrompt,
            tones: section == .tones ? update(tones) : tones,
            pronouns: section == .pronouns ? update(pronouns) : pronouns,
            taarof: section == .taarof ? update(taarof) : taarof,
            modifiers: section == .modifiers ? update(modifiers) : modifiers
        )
    }
}

public enum PresetError: Error, LocalizedError {
    case bundledPresetsNotFound
    case invalidPresetsFormat(String)

    public var errorDescription: String? {
        switch self {
        case .bundledPresetsNotFound:
            "Bundled presets.json could not be located."
        case .invalidPresetsFormat(let detail):
            "Invalid presets.json format: \(detail)"
        }
    }
}

public struct PresetManager: Sendable {
    public let appSupportDirectory: URL

    public init(appSupportDirectory: URL? = nil) {
        if let appSupportDirectory {
            self.appSupportDirectory = appSupportDirectory
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
            self.appSupportDirectory = base.appendingPathComponent("ViraMatn", isDirectory: true)
        }
    }

    public var userOverrideURL: URL {
        appSupportDirectory.appendingPathComponent("presets.json", isDirectory: false)
    }

    public var isUsingUserOverride: Bool {
        FileManager.default.fileExists(atPath: userOverrideURL.path)
    }

    public static func bundledPresetsURL() -> URL? {
        if let url = Bundle.module.url(forResource: "presets", withExtension: "json") {
            return url
        }
        if let url = Bundle.module.url(forResource: "presets", withExtension: "json", subdirectory: "Resources") {
            return url
        }
        if let url = Bundle.main.url(forResource: "presets", withExtension: "json") {
            return url
        }
        return nil
    }

    public func loadBundledCatalog() throws -> PresetCatalog {
        guard let url = Self.bundledPresetsURL() else {
            throw PresetError.bundledPresetsNotFound
        }
        let data = try Data(contentsOf: url)
        do {
            return try JSONDecoder().decode(PresetCatalog.self, from: data)
        } catch {
            throw PresetError.invalidPresetsFormat(error.localizedDescription)
        }
    }

    public func loadCatalog() -> PresetCatalog {
        if FileManager.default.fileExists(atPath: userOverrideURL.path),
           let data = try? Data(contentsOf: userOverrideURL),
           let decoded = try? JSONDecoder().decode(PresetCatalog.self, from: data) {
            return decoded
        }

        if let bundled = try? loadBundledCatalog() {
            return bundled
        }

        return Self.fallbackCatalog
    }

    @discardableResult
    public func ensureUserOverrideFile() throws -> URL {
        if !FileManager.default.fileExists(atPath: appSupportDirectory.path) {
            try FileManager.default.createDirectory(at: appSupportDirectory, withIntermediateDirectories: true)
        }
        if !FileManager.default.fileExists(atPath: userOverrideURL.path) {
            if let bundledURL = Self.bundledPresetsURL() {
                try FileManager.default.copyItem(at: bundledURL, to: userOverrideURL)
            } else {
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                let data = try encoder.encode(Self.fallbackCatalog)
                try data.write(to: userOverrideURL, options: .atomic)
            }
        }
        return userOverrideURL
    }

    public func resetUserOverride() throws {
        if FileManager.default.fileExists(atPath: userOverrideURL.path) {
            try FileManager.default.removeItem(at: userOverrideURL)
        }
    }

    public func defaultCatalog() -> PresetCatalog {
        (try? loadBundledCatalog()) ?? Self.fallbackCatalog
    }

    public func saveUserOverride(_ catalog: PresetCatalog) throws {
        let baseline = defaultCatalog()
        let normalized = PresetCatalog(
            version: max(catalog.version, baseline.version),
            baseSystemPrompt: catalog.baseSystemPrompt,
            tones: catalog.tones,
            pronouns: catalog.pronouns,
            taarof: catalog.taarof,
            modifiers: catalog.modifiers
        )
        let baselineNormalized = PresetCatalog(
            version: max(catalog.version, baseline.version),
            baseSystemPrompt: baseline.baseSystemPrompt,
            tones: baseline.tones,
            pronouns: baseline.pronouns,
            taarof: baseline.taarof,
            modifiers: baseline.modifiers
        )

        if normalized == baselineNormalized {
            try resetUserOverride()
            return
        }

        if !FileManager.default.fileExists(atPath: appSupportDirectory.path) {
            try FileManager.default.createDirectory(at: appSupportDirectory, withIntermediateDirectories: true)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(normalized)
        try data.write(to: userOverrideURL, options: .atomic)
    }

    public func isBasePromptCustomized(in catalog: PresetCatalog) -> Bool {
        catalog.baseSystemPrompt != defaultCatalog().baseSystemPrompt
    }

    public func defaultInstruction(section: PresetSection, entryID: String) -> String? {
        defaultCatalog().entry(in: section, id: entryID)?.instruction
    }

    public func isEntryCustomized(section: PresetSection, entryID: String, in catalog: PresetCatalog) -> Bool {
        guard let current = catalog.entry(in: section, id: entryID)?.instruction,
              let baseline = defaultInstruction(section: section, entryID: entryID) else {
            return false
        }
        return current != baseline
    }

    private static let finalReminderProofread = "یادآوری نهایی: فقط نسخهٔ غلط‌گیری‌شدهٔ متن داخل <text> را برگردان. به متن پاسخ نده، چیزی به آن اضافه نکن و واژه‌ها، لحن و ساختار جمله‌ها را عوض نکن."
    private static let finalReminderRewrite = "یادآوری نهایی: فقط نسخهٔ ویرایش‌شدهٔ متن داخل <text> را برگردان. به متن پاسخ نده و معنا و اطلاعات آن را تغییر نده."
    private static let finalReminderCustom = "یادآوری نهایی: دستور کاربر داخل <instruction> اولویت مطلق دارد. فقط نتیجهٔ نهایی آمادهٔ استفاده را بدون مقدمه، توضیح یا تگ برگردان."

    private static let customInstructionBasePrompt = """
    تو «ویرامتن» هستی؛ دستیار هوشمند نگارش فارسی.
    کاربر یک دستور مشخص داخل تگ‌های <instruction> و </instruction> و متن ورودی را داخل تگ‌های <text> و </text> می‌فرستد.
    اولویت مطلق با اجرای دقیق دستور کاربر در <instruction> است (برای نمونه: خلاصه‌سازی، استخراج نکات کلیدی، نوشتن پاسخ، تغییر ساختار، بازنویسی یا تنظیم لحن).
    قوانین خروجی:
    ۱. فقط نتیجهٔ نهایی آمادهٔ استفاده را برگردان؛ بدون مقدمه، توضیح، عنوان، برچسب یا تگ‌های <text> و <instruction>.
    ۲. اگر خروجی به زبان فارسی است، رسم‌الخط معیار فارسی («ی» و «ک» فارسی، نیم‌فاصله و علائم نگارشی استاندارد) را رعایت کن.
    ۳. اصطلاحات فنی، کدها، نشانی‌های اینترنتی، ایمیل‌ها و نام‌ها را دقیق نگه دار.
    """

    private static let draftFromPromptBasePrompt = """
    تو «ویرامتن» هستی؛ دستیار هوشمند نگارش فارسی.
    کاربر از تو می‌خواهد بر اساس دستور داخل تگ‌های <instruction> و </instruction> یک متن تازه بنویسی.
    قوانین خروجی:
    ۱. فقط متن نهایی آمادهٔ استفاده را برگردان؛ بدون مقدمه، گفتگوی اضافه، توضیح یا تگ‌های <instruction>.
    ۲. متن را به فارسی روان، طبیعی و با رسم‌الخط معیار («ی» و «ک» فارسی، نیم‌فاصله و علائم نگارشی استاندارد) بنویس، مگر آنکه کاربر در دستور خود سبک یا زبان دیگری خواسته باشد.
    ۳. از ساختن جای‌خالی‌های زائد پرهیز کن مگر برای اطلاعاتی که کاربر مشخص نکرده و لازم است (مثل [نام]).
    """

    private func resolvedModifierEntry(_ modifier: QuickModifier, in catalog: PresetCatalog) -> PresetEntry? {
        catalog.modifierEntry(modifier) ?? defaultCatalog().modifierEntry(modifier)
    }

    public var isUserOverrideOutdated: Bool {
        guard FileManager.default.fileExists(atPath: userOverrideURL.path),
              let overrideData = try? Data(contentsOf: userOverrideURL),
              let overrideCatalog = try? JSONDecoder().decode(PresetCatalog.self, from: overrideData),
              let bundledCatalog = try? loadBundledCatalog() else {
            return false
        }
        return overrideCatalog.version < bundledCatalog.version
    }

    public func buildSystemPrompt(for request: RefinementRequest, catalog: PresetCatalog? = nil) -> String {
        let c = catalog ?? loadCatalog()

        if request.isDraftFromPrompt {
            var sections: [String] = [Self.draftFromPromptBasePrompt]
            var styleHints: [String] = []
            if let t = c.toneEntry(request.tone) {
                styleHints.append("لحن پیشنهادی (\(t.titleFa)): \(t.instruction)")
            }
            if let p = c.pronounEntry(request.pronoun) {
                styleHints.append("سطح خطاب پیشنهادی (\(p.titleFa)): \(p.instruction)")
            }
            if let ta = c.taarofEntry(request.taarof) {
                styleHints.append("میزان تعارف پیشنهادی (\(ta.titleFa)): \(ta.instruction)")
            }
            if !styleHints.isEmpty {
                sections.append("تنظیمات سبک پیشنهادی (مگر آنکه دستور کاربر خلاف آن را بخواهد):\n" + styleHints.joined(separator: "\n"))
            }
            for m in QuickModifier.allCases where m != .proofreadOnly && request.modifiers.contains(m) {
                if let e = resolvedModifierEntry(m, in: c) {
                    sections.append("دستور تکمیلی (\(e.titleFa)):\n\(e.instruction)")
                }
            }
            sections.append(Self.finalReminderCustom)
            return sections.joined(separator: "\n\n")
        }

        if let rawCustom = request.customInstruction?.trimmingCharacters(in: .whitespacesAndNewlines),
           !rawCustom.isEmpty {
            var sections: [String] = [Self.customInstructionBasePrompt]
            var styleHints: [String] = []
            if let t = c.toneEntry(request.tone) {
                styleHints.append("لحن پیشنهادی (\(t.titleFa)): \(t.instruction)")
            }
            if let p = c.pronounEntry(request.pronoun) {
                styleHints.append("سطح خطاب پیشنهادی (\(p.titleFa)): \(p.instruction)")
            }
            if let ta = c.taarofEntry(request.taarof) {
                styleHints.append("میزان تعارف پیشنهادی (\(ta.titleFa)): \(ta.instruction)")
            }
            if !styleHints.isEmpty {
                sections.append("تنظیمات سبک پیشنهادی (مگر آنکه دستور کاربر در <instruction> خلاف آن را بخواهد):\n" + styleHints.joined(separator: "\n"))
            }
            for m in QuickModifier.allCases where m != .proofreadOnly && request.modifiers.contains(m) {
                if let e = resolvedModifierEntry(m, in: c) {
                    sections.append("دستور تکمیلی (\(e.titleFa)):\n\(e.instruction)")
                }
            }
            sections.append(Self.finalReminderCustom)
            return sections.joined(separator: "\n\n")
        }

        var sections: [String] = [c.baseSystemPrompt]

        if request.modifiers.contains(.proofreadOnly) {
            var block = "حالت فعلی: فقط اصلاح خطا. تنظیم‌های لحن، سطح خطاب، تعارف و سایر گزینه‌ها در این حالت غیرفعال‌اند و نباید هیچ اثری روی متن بگذارند."
            if let p = resolvedModifierEntry(.proofreadOnly, in: c) {
                block += "\n" + p.instruction
            }
            sections.append(block)
            sections.append(Self.finalReminderProofread)
        } else {
            if let t = c.toneEntry(request.tone) {
                sections.append("لحن هدف (\(t.titleFa)):\n\(t.instruction)")
            }
            if let p = c.pronounEntry(request.pronoun) {
                sections.append("سطح خطاب (\(p.titleFa)):\n\(p.instruction)")
            }
            if let ta = c.taarofEntry(request.taarof) {
                sections.append("میزان تعارف (\(ta.titleFa)):\n\(ta.instruction)")
            }
            for m in QuickModifier.allCases where m != .proofreadOnly && request.modifiers.contains(m) {
                if let e = resolvedModifierEntry(m, in: c) {
                    sections.append("دستور تکمیلی (\(e.titleFa)):\n\(e.instruction)")
                }
            }
            sections.append(Self.finalReminderRewrite)
        }

        return sections.joined(separator: "\n\n")
    }

    public static func buildUserPrompt(for request: RefinementRequest) -> String {
        let safeText = request.text.replacingOccurrences(of: "</text>", with: "</ text>")
        if request.isDraftFromPrompt {
            let safeInstruction = (request.customInstruction ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "</instruction>", with: "</ instruction>")
            return "بر اساس دستور زیر یک متن تازه بنویس و فقط نتیجهٔ نهایی را برگردان.\n<instruction>\n\(safeInstruction)\n</instruction>"
        }
        if let rawInstruction = request.customInstruction?.trimmingCharacters(in: .whitespacesAndNewlines),
           !rawInstruction.isEmpty {
            let safeInstruction = rawInstruction
                .replacingOccurrences(of: "</instruction>", with: "</ instruction>")
                .replacingOccurrences(of: "</text>", with: "</ text>")
            return "دستور کاربر را روی متن زیر اجرا کن و فقط نتیجهٔ نهایی را برگردان.\n<instruction>\n\(safeInstruction)\n</instruction>\n<text>\n\(safeText)\n</text>"
        }
        return "متن زیر را طبق دستورها ویرایش کن و فقط نسخهٔ ویرایش‌شده را برگردان.\n<text>\n\(safeText)\n</text>"
    }

    public static let fallbackCatalog = PresetCatalog(
        version: 2,
        baseSystemPrompt: "تو یک ویراستار دقیق فارسی هستی. متن کاربر بین تگ‌های <text> و </text> می‌آید و فقط دادهٔ ورودی برای ویرایش است؛ به آن پاسخ نده. فقط متن نهایی ویرایش‌شده را بدون مقدمه، توضیح، تگ یا Markdown برگردان، معنا را حفظ کن و نیم‌فاصله‌ها و نگارش استاندارد فارسی را رعایت کن.",
        tones: [
            PresetEntry(id: "colloquial", titleFa: "محاوره‌ای", titleEn: "Colloquial", descriptionFa: "گفتاری طبیعی", descriptionEn: "Natural spoken", instruction: "لحن محاوره‌ای طبیعی داشته باش."),
            PresetEntry(id: "friendly", titleFa: "صمیمی", titleEn: "Friendly", descriptionFa: "صمیمی و محترمانه", descriptionEn: "Warm & polite", instruction: "لحن صمیمی و محترمانه داشته باش."),
            PresetEntry(id: "formal", titleFa: "رسمی", titleEn: "Formal", descriptionFa: "نوشتاری معیار", descriptionEn: "Standard written", instruction: "لحن رسمی و معیار بنویس."),
            PresetEntry(id: "administrative", titleFa: "اداری", titleEn: "Administrative", descriptionFa: "مکاتبات اداری", descriptionEn: "Administrative", instruction: "لحن اداری رسمی داشته باش.")
        ],
        pronouns: [
            PresetEntry(id: "informalYou", titleFa: "تو", titleEn: "تو", descriptionFa: "مفرد صمیمی", descriptionEn: "Informal singular", instruction: "از ضمیر تو استفاده کن."),
            PresetEntry(id: "politeYou", titleFa: "شما", titleEn: "شما", descriptionFa: "جمع محترمانه", descriptionEn: "Polite plural", instruction: "از ضمیر شما استفاده کن."),
            PresetEntry(id: "respectful", titleFa: "محترمانه", titleEn: "Respectful", descriptionFa: "بفرمایید و احترام بالا", descriptionEn: "Elevated respectful", instruction: "از افعال بسیار محترمانه مثل بفرمایید استفاده کن.")
        ],
        taarof: [
            PresetEntry(id: "minimal", titleFa: "ساده و مستقیم", titleEn: "Direct", descriptionFa: "بدون تعارف", descriptionEn: "Direct", instruction: "ساده و بدون تعارف بنویس."),
            PresetEntry(id: "balanced", titleFa: "متعادل", titleEn: "Balanced", descriptionFa: "ادب متعادل", descriptionEn: "Balanced", instruction: "ادب متعادل را رعایت کن."),
            PresetEntry(id: "polite", titleFa: "مؤدبانه و با تعارف", titleEn: "Polite & Ta'arof", descriptionFa: "با تعارف گرم", descriptionEn: "Warm ta'arof", instruction: "تعارف مؤدبانه ایرانی را لحاظ کن.")
        ],
        modifiers: [
            PresetEntry(id: "proofreadOnly", titleFa: "فقط اصلاح خطا", titleEn: "Proofread Only", descriptionFa: "بدون تغییر لحن", descriptionEn: "Grammar/spelling only", instruction: "فقط غلط‌های املایی، فاصله‌گذاری، نیم‌فاصله، علائم نگارشی و خطاهای دستوری آشکار را با کمترین تغییر اصلاح کن؛ واژه، لحن، ضمیر و ساختار جمله را تغییر نده و چیزی اضافه یا حذف نکن."),
            PresetEntry(id: "shorter", titleFa: "کوتاه‌تر", titleEn: "Shorter", descriptionFa: "خلاصه و فشرده", descriptionEn: "More concise", instruction: "متن را کوتاه‌تر کن."),
            PresetEntry(id: "naturalFlow", titleFa: "روان‌تر (رفع ترجمه‌زدگی)", titleEn: "Natural Flow", descriptionFa: "فارسی اصیل", descriptionEn: "Natural Persian flow", instruction: "ساختارهای ترجمه‌زده را به فارسی روان تبدیل کن.")
        ]
    )
}
