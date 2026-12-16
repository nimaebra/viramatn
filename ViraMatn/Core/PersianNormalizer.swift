import Foundation

public struct PersianNormalizer: Sendable {
    public init() {}

    public func normalize(_ text: String, options: NormalizerOptions = .default) -> NormalizerResult {
        guard !text.isEmpty else {
            return NormalizerResult(originalText: text, normalizedText: text, stats: NormalizerStats())
        }

        let segments = Self.splitIntoSegments(text)
        let wholeTextHasPersian = Self.containsPersian(text)

        var output = ""
        output.reserveCapacity(text.count)
        var stats = NormalizerStats()

        for segment in segments {
            switch segment {
            case .protected(let raw):
                output.append(raw)
            case .prose(let raw):
                var current = raw

                if options.normalizeCharacters {
                    let (updated, count) = Self.normalizeCharacters(in: current, digitConversion: options.digitConversion)
                    current = updated
                    stats.charFixes += count
                }

                if options.fixHalfSpace {
                    let (updated, count) = Self.normalizeHalfSpaces(in: current)
                    current = updated
                    stats.zwnjFixes += count
                }

                if options.fixPunctuation {
                    let (updated, count) = Self.normalizePunctuation(
                        in: current,
                        allowPersianPunctuation: wholeTextHasPersian || Self.containsPersian(current)
                    )
                    current = updated
                    stats.punctuationFixes += count
                }

                if options.digitConversion != .none {
                    let (updated, count) = Self.convertDigits(in: current, mode: options.digitConversion)
                    current = updated
                    stats.digitFixes += count
                }

                output.append(current)
            }
        }

        return NormalizerResult(
            originalText: text,
            normalizedText: output,
            stats: stats
        )
    }

    // MARK: - Protected Spans

    enum Segment: Equatable {
        case protected(String)
        case prose(String)
    }

    private static let protectedRegex: NSRegularExpression = {
        let patterns = [
            // Fenced code blocks
            #"```[\s\S]*?```"#,
            // Inline code
            #"`[^`\n]+`"#,
            // URLs
            #"https?://[^\s\)\]\}<>"'«»؛،]+"#,
            #"www\.[^\s\)\]\}<>"'«»؛،]+"#,
            // Emails
            #"[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}"#,
            // Unix/macOS file paths with at least two path components or ~/ prefix
            #"(?<![A-Za-z0-9_])~(?:/[A-Za-z0-9._\-+~]+)+"#,
            #"(?<![A-Za-z0-9_:/])(?:/[A-Za-z0-9._\-+]+){2,}/?"#,
            // Semantic / dotted version numbers like v2.4.1 or 14.0.1-beta
            #"(?<![\p{L}\d.])v?\d+(?:\.\d+){1,3}(?:-[A-Za-z0-9.\-]+)?(?![\p{L}\d.])"#,
            // ISO dates YYYY-MM-DD
            #"(?<!\d)\d{4}-\d{2}-\d{2}(?!\d)"#,
            // Hex colors or literals like #1A2B3C or 0xFF00
            #"(?<![A-Za-z0-9_])0x[0-9A-Fa-f]+\b"#,
            #"(?<![A-Za-z0-9_])#[0-9A-Fa-f]{3,8}\b"#,
            // Alphanumeric technical tokens combining Latin letters and ASCII digits (GPT-4o, UTF-8, iOS18, 4K)
            #"(?<![\p{L}\d])(?:[A-Za-z]+[-_.]?\d+[A-Za-z0-9.\-_]*|\d+[A-Za-z]+[A-Za-z0-9.\-_]*)(?![\p{L}\d])"#
        ]
        let combined = patterns.joined(separator: "|")
        return try! NSRegularExpression(pattern: combined, options: [])
    }()

    static func splitIntoSegments(_ text: String) -> [Segment] {
        let nsText = text as NSString
        let fullRange = NSRange(location: 0, length: nsText.length)
        let matches = protectedRegex.matches(in: text, options: [], range: fullRange)

        guard !matches.isEmpty else {
            return [.prose(text)]
        }

        var segments: [Segment] = []
        var cursor = 0

        for match in matches {
            let range = match.range
            if range.location > cursor {
                let proseRange = NSRange(location: cursor, length: range.location - cursor)
                segments.append(.prose(nsText.substring(with: proseRange)))
            }
            if range.location >= cursor {
                segments.append(.protected(nsText.substring(with: range)))
                cursor = range.location + range.length
            }
        }

        if cursor < nsText.length {
            let tailRange = NSRange(location: cursor, length: nsText.length - cursor)
            segments.append(.prose(nsText.substring(with: tailRange)))
        }

        return segments
    }

    // MARK: - Character Helpers

    private static func isPersianLetter(_ scalar: UnicodeScalar) -> Bool {
        let v = scalar.value
        return (0x0621...0x065F).contains(v)
            || (0x0671...0x06D3).contains(v)
            || v == 0x06D5
    }

    private static func isLatinLetter(_ scalar: UnicodeScalar) -> Bool {
        let v = scalar.value
        return (0x0041...0x005A).contains(v) || (0x0061...0x007A).contains(v)
    }

    private static func isAnyDigit(_ scalar: UnicodeScalar) -> Bool {
        let v = scalar.value
        return (0x0030...0x0039).contains(v)
            || (0x0660...0x0669).contains(v)
            || (0x06F0...0x06F9).contains(v)
    }

    public static func containsPersian(_ text: String) -> Bool {
        text.unicodeScalars.contains(where: isPersianLetter)
    }

    // MARK: - Pass 1: Character Normalization

    private static let safeTehMarbutaMap: [String: String] = [
        "مدرسة": "مدرسه",
        "جامعة": "جامعه",
        "مقالة": "مقاله",
        "رسالة": "رساله",
        "مؤسسة": "مؤسسه",
        "صفحة": "صفحه",
        "نسخة": "نسخه",
        "شبكة": "شبکه",
        "نتیجة": "نتیجه",
        "وظیفة": "وظیفه",
        "تجربة": "تجربه",
        "فلسفة": "فلسفه",
        "منطقة": "منطقه",
        "قائمة": "قائمه",
        "دائرة": "دائره",
        "ساعة": "ساعت"
    ]

    private static let tehMarbutaRegex: NSRegularExpression = {
        let escaped = safeTehMarbutaMap.keys.map { NSRegularExpression.escapedPattern(for: $0) }.joined(separator: "|")
        return try! NSRegularExpression(pattern: "(?<![\\p{L}])(\(escaped))(?![\\p{L}])", options: [])
    }()

    private static let tatweelRegex = try! NSRegularExpression(pattern: "\u{0640}+", options: [])

    static func normalizeCharacters(in text: String, digitConversion: DigitConversionMode) -> (String, Int) {
        var fixes = 0
        var scalars: [UnicodeScalar] = []
        scalars.reserveCapacity(text.unicodeScalars.count)

        let inputScalars = Array(text.unicodeScalars)
        for (index, scalar) in inputScalars.enumerated() {
            switch scalar.value {
            case 0x0643, 0x06AA, 0x06AB: // Arabic Kaf, Swash Kaf, Kaf with ring -> Persian ک
                scalars.append("\u{06A9}")
                fixes += 1
            case 0x064A, 0x0649, 0x06D2: // Arabic Yeh, Alef Maksura, Yeh Barree -> Persian ی (preserve ئ 0x0626)
                scalars.append("\u{06CC}")
                fixes += 1
            case 0x06C1: // Heh goal -> ه
                scalars.append("\u{0647}")
                fixes += 1
            case 0x06C0: // Heh with Yeh above (ۀ) -> ه + ZWNJ + ی
                scalars.append("\u{0647}")
                scalars.append("\u{200C}")
                scalars.append("\u{06CC}")
                fixes += 1
            case 0x0629 where index == inputScalars.count - 1: // word-final check handled below; keep here for allowlist pass
                scalars.append(scalar)
            case 0x200B, 0xFEFF, 0x00AD: // ZWSP, BOM, Soft Hyphen
                fixes += 1
            case 0x200D: // ZWJ next to Persian letters (not emoji sequences)
                let prevIsPersian = index > 0 && isPersianLetter(inputScalars[index - 1])
                let nextIsPersian = index + 1 < inputScalars.count && isPersianLetter(inputScalars[index + 1])
                if prevIsPersian || nextIsPersian {
                    fixes += 1
                } else {
                    scalars.append(scalar)
                }
            case 0x0660...0x0669 where digitConversion != .toLatin:
                // Arabic-Indic digits -> Persian digits
                let offset = scalar.value - 0x0660
                if let persianDigit = UnicodeScalar(0x06F0 + offset) {
                    scalars.append(persianDigit)
                    fixes += 1
                } else {
                    scalars.append(scalar)
                }
            default:
                scalars.append(scalar)
            }
        }

        var result = String(String.UnicodeScalarView(scalars))

        // Strip Tatweel / Kashida (\u{0640}) when Persian text is present or between Arabic/Persian letters
        if result.contains("\u{0640}") {
            let range = NSRange(location: 0, length: (result as NSString).length)
            let matchCount = tatweelRegex.numberOfMatches(in: result, options: [], range: range)
            if matchCount > 0 {
                result = tatweelRegex.stringByReplacingMatches(in: result, options: [], range: range, withTemplate: "")
                fixes += matchCount
            }
        }

        // Safe allowlist for Arabic Teh Marbuta (ة)
        if result.contains("\u{0629}") {
            let nsResult = result as NSString
            let range = NSRange(location: 0, length: nsResult.length)
            let matches = tehMarbutaRegex.matches(in: result, options: [], range: range)
            if !matches.isEmpty {
                let mutable = NSMutableString(string: result)
                for match in matches.reversed() {
                    let word = nsResult.substring(with: match.range)
                    if let replacement = safeTehMarbutaMap[word] {
                        mutable.replaceCharacters(in: match.range, with: replacement)
                        fixes += 1
                    }
                }
                result = mutable as String
            }
        }

        return (result, fixes)
    }

    // MARK: - Pass 2: Half-Space / ZWNJ Engine

    private static let persianLettersClass = #"\u0621-\u0628\u062A-\u063A\u0641-\u0642\u0644-\u0648\u064E-\u065F\u067E\u0686\u0698\u06A9\u06AF\u06CC\u0647"#
    private static let persianWordPattern = "[\(persianLettersClass)]{2,}(?:\u{200C}[\(persianLettersClass)]+)*"

    private static let zwnjDuplicateRegex = try! NSRegularExpression(pattern: "\\u200C{2,}", options: [])
    private static let zwnjSpaceAroundRegex = try! NSRegularExpression(
        pattern: "(?<=[\(persianLettersClass)])[ \\t]*\\u200C[ \\t]*(?=[\(persianLettersClass)])",
        options: []
    )
    private static let zwnjBadBoundaryRegex = try! NSRegularExpression(
        pattern: #"(?:^|(?<=[\s\n.,،؛؟!«»()\[\]{}:;"'A-Za-z0-9]))\u200C|\u200C(?:$|(?=[\s\n.,،؛؟!«»()\[\]{}:;"'A-Za-z0-9]))"#,
        options: [.anchorsMatchLines]
    )

    private static let miPrefixRegex = try! NSRegularExpression(
        pattern: "(?<![\(persianLettersClass)\\u200C])(ن?می)[ \\t]+([\(persianLettersClass)]{2,})",
        options: []
    )

    private static let miNextWordStoplist: Set<String> = [
        "و", "یا", "که", "را", "از", "به", "با", "در", "بر", "تا", "اگر", "اما", "ولی",
        "چون", "برای", "است", "هست", "نیست", "بود", "شد", "ناب", "این", "آن", "هم", "نه",
        "من", "تو", "او", "ما", "شما", "ایشان", "همه", "هیچ", "خود", "چه", "کی", "کجا",
        "خوردن", "نوش", "فروش", "گسار", "خانه", "کده"
    ]

    private static let compoundReplacements: [(NSRegularExpression, String)] = {
        let pairs: [(String, String)] = [
            ("برنامه[ \\t]+نویسی", "برنامه‌نویسی"),
            ("برنامه[ \\t]+نویسان", "برنامه‌نویسان"),
            ("برنامه[ \\t]+نویس", "برنامه‌نویس"),
            ("برنامه[ \\t]+ریزی", "برنامه‌ریزی"),
            ("نیم[ \\t]+فاصله", "نیم‌فاصله"),
            ("نرم[ \\t]+افزارهای", "نرم‌افزارهای"),
            ("نرم[ \\t]+افزارها", "نرم‌افزارها"),
            ("نرم[ \\t]+افزار", "نرم‌افزار"),
            ("سخت[ \\t]+افزار", "سخت‌افزار"),
            ("وب[ \\t]+سایت", "وب‌سایت"),
            ("وب[ \\t]+لاگ", "وب‌لاگ"),
            ("هم[ \\t]+زمان", "هم‌زمان"),
            ("هم[ \\t]+چنین", "هم‌چنین"),
            ("هم[ \\t]+اکنون", "هم‌اکنون"),
            ("بین[ \\t]+المللی", "بین‌المللی"),
            ("فوق[ \\t]+العاده", "فوق‌العاده"),
            ("توسعه[ \\t]+دهندگان", "توسعه‌دهندگان"),
            ("توسعه[ \\t]+دهنده", "توسعه‌دهنده"),
            ("پیام[ \\t]+رسان", "پیام‌رسان"),
            ("ویرایش[ \\t]+گر", "ویرایش‌گر"),
            ("جستجو[ \\t]+گر", "جستجو‌گر"),
            ("کتاب[ \\t]+خانه", "کتاب‌خانه"),
            ("پایان[ \\t]+نامه", "پایان‌نامه"),
            ("خوش[ \\t]+آمدید", "خوش‌آمدید"),
            ("به[ \\t]+روزرسانی", "به‌روزرسانی"),
            ("به[ \\t]+روز", "به‌روز"),
            ("به[ \\t]+ویژه", "به‌ویژه"),
            ("به[ \\t]+طور", "به‌طور"),
            ("به[ \\t]+عنوان", "به‌عنوان"),
            ("هیچ[ \\t]+کس", "هیچ‌کس"),
            ("هیچ[ \\t]+یک", "هیچ‌یک"),
            ("هیچ[ \\t]+کدام", "هیچ‌کدام"),
            ("هیچ[ \\t]+وقت", "هیچ‌وقت"),
            ("همه[ \\t]+چیز", "همه‌چیز"),
            ("همه[ \\t]+جا", "همه‌جا")
        ]
        return pairs.map { pattern, replacement in
            let regex = try! NSRegularExpression(
                pattern: "(?<![\(persianLettersClass)\\u200C])(\(pattern))(?![\(persianLettersClass)\\u200C])",
                options: []
            )
            return (regex, replacement)
        }
    }()

    private static let generalSuffixes = [
        "هایمان", "هایتان", "هایشان", "هایی", "هایم", "هایت", "هایش", "های", "هاست", "ها",
        "ترین", "ترند", "تریم", "ترید", "تری", "ترش", "تر",
        "مان", "تان", "شان",
        "گر", "گان",
        "ایم", "اید", "اند", "ام", "اش"
    ]

    private static let generalSuffixRegex: NSRegularExpression = {
        let suffixGroup = generalSuffixes.joined(separator: "|")
        let pattern = "(?<![\(persianLettersClass)\\u200C}])(\(persianWordPattern))[ \\t]+(\(suffixGroup))(?![\(persianLettersClass)\\u200C])"
        return try! NSRegularExpression(pattern: pattern, options: [])
    }()

    // "ای" suffix strictly after words ending in silent/final ه (e.g. "خانه ای" -> "خانه‌ای")
    // so vocative "ای دوست" or "مردم ای" is never corrupted.
    private static let hehEySuffixRegex: NSRegularExpression = {
        let pattern = "(?<![\(persianLettersClass)\\u200C}])(\(persianWordPattern)ه)[ \\t]+(ای)(?![\(persianLettersClass)\\u200C])"
        return try! NSRegularExpression(pattern: pattern, options: [])
    }()

    private static let suffixLeftWordStoplist: Set<String> = [
        "و", "یا", "که", "را", "از", "به", "با", "در", "بر", "تا", "اگر", "اما", "ولی",
        "چون", "برای", "است", "هست", "نیست", "شد", "بود", "این", "آن", "نه", "چه", "کی"
    ]

    static func normalizeHalfSpaces(in text: String) -> (String, Int) {
        var result = text
        var fixes = 0

        // 1. Clean malformed ZWNJs first
        let cleanup1 = replaceWithCount(regex: zwnjDuplicateRegex, in: result, template: "\u{200C}")
        result = cleanup1.text
        fixes += cleanup1.count

        let cleanup2 = replaceWithCount(regex: zwnjSpaceAroundRegex, in: result) { match in
            match == "\u{200C}" ? nil : "\u{200C}"
        }
        result = cleanup2.text
        fixes += cleanup2.count

        let cleanup3 = replaceWithCount(regex: zwnjBadBoundaryRegex, in: result, template: "")
        result = cleanup3.text
        fixes += cleanup3.count

        // 2. Curated compound words
        for (regex, replacement) in compoundReplacements {
            let res = replaceWithCount(regex: regex, in: result, template: replacement)
            result = res.text
            fixes += res.count
        }

        // 3. Prefixes: می / نمی
        let miRes = replaceMatches(regex: miPrefixRegex, in: result) { nsString, match in
            let prefix = nsString.substring(with: match.range(at: 1))
            let stem = nsString.substring(with: match.range(at: 2))
            if miNextWordStoplist.contains(stem) {
                return nil
            }
            return "\(prefix)\u{200C}\(stem)"
        }
        result = miRes.text
        fixes += miRes.count

        // 4. General suffixes (ها، تر، ترین، مان، تان، شان، گر، گان، ام، اش، ایم، اید، اند...)
        // Run in a short bounded loop (max 2 passes) in case chained suffixes appear, e.g. "کتاب های تان" -> "کتاب‌های تان" -> "کتاب‌های‌تان"
        for _ in 0..<2 {
            let suffixRes = replaceMatches(regex: generalSuffixRegex, in: result) { nsString, match in
                let stem = nsString.substring(with: match.range(at: 1))
                let suffix = nsString.substring(with: match.range(at: 2))
                if suffixLeftWordStoplist.contains(stem) {
                    return nil
                }
                // For ام/اش/ایم/اید/اند, avoid attaching to standalone prepositions or pronouns where it may be separate
                if ["ام", "اش", "ایم", "اید", "اند"].contains(suffix) {
                    let allowedNonHehStems: Set<String> = ["گفت", "رفت", "آمد", "دید", "خواند", "نوشت", "کرد", "شد", "بود", "است", "کتاب", "کار", "دست", "دل", "سر", "چشم"]
                    if !stem.hasSuffix("ه") && !allowedNonHehStems.contains(stem) {
                        // Only attach if stem is at least 3 chars and not a common pronoun/particle
                        if stem.count < 3 || ["من", "تو", "او", "ما", "شما", "همه", "هیچ", "خود"].contains(stem) {
                            return nil
                        }
                    }
                }
                return "\(stem)\u{200C}\(suffix)"
            }
            result = suffixRes.text
            fixes += suffixRes.count
            if suffixRes.count == 0 { break }
        }

        // 5. "ای" suffix after words ending in "ه" (e.g., "خانه ای" -> "خانه‌ای")
        let eyRes = replaceMatches(regex: hehEySuffixRegex, in: result) { nsString, match in
            let stem = nsString.substring(with: match.range(at: 1))
            let suffix = nsString.substring(with: match.range(at: 2))
            return "\(stem)\u{200C}\(suffix)"
        }
        result = eyRes.text
        fixes += eyRes.count

        // 6. Final ZWNJ boundary cleanup
        let cleanupFinal = replaceWithCount(regex: zwnjBadBoundaryRegex, in: result, template: "")
        result = cleanupFinal.text
        fixes += cleanupFinal.count

        return (result, fixes)
    }

    // MARK: - Pass 3: Persian Punctuation

    private static let persianQuotedRegex = try! NSRegularExpression(pattern: #""([^"\n]+)""#, options: [])
    private static let multiHorizontalSpaceRegex = try! NSRegularExpression(pattern: #"(?<=\S)[ \t]{2,}"#, options: [])
    private static let spaceBeforePunctuationRegex = try! NSRegularExpression(pattern: #"[ \t]+([،؛؟.!:»\)\]])"#, options: [])
    private static let spaceInsideGuillemetsOpenRegex = try! NSRegularExpression(pattern: #"«[ \t]+"#, options: [])
    private static let spaceInsideGuillemetsCloseRegex = try! NSRegularExpression(pattern: #"[ \t]+»"#, options: [])
    private static let spaceInsideParensOpenRegex = try! NSRegularExpression(pattern: #"\([ \t]+"#, options: [])
    private static let spaceInsideParensCloseRegex = try! NSRegularExpression(pattern: #"[ \t]+\)"#, options: [])

    static func normalizePunctuation(in text: String, allowPersianPunctuation: Bool) -> (String, Int) {
        var result = text
        var fixes = 0

        if allowPersianPunctuation {
            // Convert straight double quotes containing Persian letters to guillemets «...»
            let quoteRes = replaceMatches(regex: persianQuotedRegex, in: result) { nsString, match in
                let inner = nsString.substring(with: match.range(at: 1))
                guard containsPersian(inner) else { return nil }
                return "«\(inner)»"
            }
            result = quoteRes.text
            fixes += quoteRes.count

            // Context-aware replacement of ',', ';', '?'
            let chars = Array(result)
            var out = String()
            out.reserveCapacity(result.count)
            for i in chars.indices {
                let ch = chars[i]
                let prevScalar = i > 0 ? chars[i - 1].unicodeScalars.first : nil
                let nextScalar = i + 1 < chars.count ? chars[i + 1].unicodeScalars.first : nil
                let prevNonSpaceScalar: UnicodeScalar? = {
                    var idx = i - 1
                    while idx >= 0 && (chars[idx] == " " || chars[idx] == "\t") { idx -= 1 }
                    return idx >= 0 ? chars[idx].unicodeScalars.first : nil
                }()
                let nextNonSpaceScalar: UnicodeScalar? = {
                    var idx = i + 1
                    while idx < chars.count && (chars[idx] == " " || chars[idx] == "\t") { idx += 1 }
                    return idx < chars.count ? chars[idx].unicodeScalars.first : nil
                }()

                switch ch {
                case ",":
                    let betweenDigits = (prevScalar.map(isAnyDigit) ?? false) && (nextScalar.map(isAnyDigit) ?? false)
                    let betweenLatin = (prevNonSpaceScalar.map(isLatinLetter) ?? false) && (nextNonSpaceScalar.map(isLatinLetter) ?? false)
                    if !betweenDigits && !betweenLatin {
                        out.append("،")
                        fixes += 1
                    } else {
                        out.append(ch)
                    }
                case ";":
                    let betweenLatin = (prevNonSpaceScalar.map(isLatinLetter) ?? false) && (nextNonSpaceScalar.map(isLatinLetter) ?? false)
                    if !betweenLatin {
                        out.append("؛")
                        fixes += 1
                    } else {
                        out.append(ch)
                    }
                case "?":
                    out.append("؟")
                    fixes += 1
                default:
                    out.append(ch)
                }
            }
            result = out
        }

        // Collapse multiple horizontal spaces after non-whitespace (preserves indentation)
        let spaceRes = replaceWithCount(regex: multiHorizontalSpaceRegex, in: result, template: " ")
        result = spaceRes.text
        fixes += spaceRes.count

        // Remove spaces inside guillemets & parens
        for (regex, template) in [
            (spaceInsideGuillemetsOpenRegex, "«"),
            (spaceInsideGuillemetsCloseRegex, "»"),
            (spaceInsideParensOpenRegex, "("),
            (spaceInsideParensCloseRegex, ")")
        ] {
            let res = replaceWithCount(regex: regex, in: result, template: template)
            result = res.text
            fixes += res.count
        }

        // Remove stray space before punctuation
        let beforePunctRes = replaceWithCount(regex: spaceBeforePunctuationRegex, in: result, template: "$1")
        result = beforePunctRes.text
        fixes += beforePunctRes.count

        // Ensure a single space after Persian/standard punctuation when immediately followed by a letter, digit, «, or (
        let ensured = ensureSingleSpaceAfterPunctuation(in: result)
        result = ensured.text
        fixes += ensured.count

        return (result, fixes)
    }

    private static func ensureSingleSpaceAfterPunctuation(in text: String) -> (text: String, count: Int) {
        let chars = Array(text)
        guard chars.count >= 2 else { return (text, 0) }

        var out = String()
        out.reserveCapacity(text.count + 8)
        var count = 0

        let punctSet: Set<Character> = ["،", "؛", "؟", ".", "!", ":"]

        for i in chars.indices {
            let ch = chars[i]
            out.append(ch)

            guard punctSet.contains(ch), i + 1 < chars.count else { continue }
            let next = chars[i + 1]
            let prev: Character? = i > 0 ? chars[i - 1] : nil

            // Do not insert space if next is whitespace, closing quote/paren/bracket, or another punctuation (e.g. "...")
            if next.isWhitespace || next == "»" || next == ")" || next == "]" || next == "}" || punctSet.contains(next) || next == "," || next == ";" || next == "?" {
                continue
            }

            // Preserve decimals / numbers / times (3.14, 14:30, 1,000)
            let prevIsDigit = prev?.unicodeScalars.first.map(isAnyDigit) ?? false
            let nextIsDigit = next.unicodeScalars.first.map(isAnyDigit) ?? false
            if (ch == "." || ch == ":" || ch == ",") && prevIsDigit && nextIsDigit {
                continue
            }

            // Only insert space when followed by a word character, opening guillemet, or opening paren
            let nextScalar = next.unicodeScalars.first
            let shouldSpace = next == "«" || next == "(" || (nextScalar.map { isPersianLetter($0) || isLatinLetter($0) || isAnyDigit($0) } ?? false)
            if shouldSpace {
                out.append(" ")
                count += 1
            }
        }

        return (out, count)
    }

    // MARK: - Pass 4: Context-Aware Digit Conversion

    static func convertDigits(in text: String, mode: DigitConversionMode) -> (String, Int) {
        guard mode != .none else { return (text, 0) }

        var fixes = 0
        var scalars: [UnicodeScalar] = []
        scalars.reserveCapacity(text.unicodeScalars.count)

        for scalar in text.unicodeScalars {
            let v = scalar.value
            switch mode {
            case .toPersian:
                if (0x0030...0x0039).contains(v), let target = UnicodeScalar(0x06F0 + (v - 0x0030)) {
                    scalars.append(target)
                    fixes += 1
                } else if (0x0660...0x0669).contains(v), let target = UnicodeScalar(0x06F0 + (v - 0x0660)) {
                    scalars.append(target)
                    fixes += 1
                } else {
                    scalars.append(scalar)
                }
            case .toLatin:
                if (0x06F0...0x06F9).contains(v), let target = UnicodeScalar(0x0030 + (v - 0x06F0)) {
                    scalars.append(target)
                    fixes += 1
                } else if (0x0660...0x0669).contains(v), let target = UnicodeScalar(0x0030 + (v - 0x0660)) {
                    scalars.append(target)
                    fixes += 1
                } else {
                    scalars.append(scalar)
                }
            case .none:
                scalars.append(scalar)
            }
        }

        return (String(String.UnicodeScalarView(scalars)), fixes)
    }

    // MARK: - Regex Utilities

    private static func replaceWithCount(
        regex: NSRegularExpression,
        in text: String,
        template: String
    ) -> (text: String, count: Int) {
        let range = NSRange(location: 0, length: (text as NSString).length)
        let count = regex.numberOfMatches(in: text, options: [], range: range)
        guard count > 0 else { return (text, 0) }
        let updated = regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: template)
        return (updated, count)
    }

    private static func replaceWithCount(
        regex: NSRegularExpression,
        in text: String,
        transform: (String) -> String?
    ) -> (text: String, count: Int) {
        replaceMatches(regex: regex, in: text) { nsString, match in
            transform(nsString.substring(with: match.range))
        }
    }

    private static func replaceMatches(
        regex: NSRegularExpression,
        in text: String,
        transform: (NSString, NSTextCheckingResult) -> String?
    ) -> (text: String, count: Int) {
        let nsText = text as NSString
        let fullRange = NSRange(location: 0, length: nsText.length)
        let matches = regex.matches(in: text, options: [], range: fullRange)
        guard !matches.isEmpty else { return (text, 0) }

        let mutable = NSMutableString(string: text)
        var count = 0
        for match in matches.reversed() {
            if let replacement = transform(nsText, match) {
                let original = nsText.substring(with: match.range)
                if replacement != original {
                    mutable.replaceCharacters(in: match.range, with: replacement)
                    count += 1
                }
            }
        }
        return (mutable as String, count)
    }
}
