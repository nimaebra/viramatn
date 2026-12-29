import Foundation

public struct PersianNormalizer: Sendable {
    public init() {}

    public func normalize(_ text: String, options: NormalizerOptions = .default) -> NormalizerResult {
        guard !text.isEmpty else {
            return NormalizerResult(originalText: text, normalizedText: text, stats: NormalizerStats())
        }

        let segments = Self.splitIntoSegments(text)
        let proseHasPersian = segments.contains { segment in
            if case .prose(let raw) = segment {
                return Self.containsPersian(raw)
            }
            return false
        }

        let hasReservedPUA = text.unicodeScalars.contains { scalar in
            (0xE000...0xE01F).contains(scalar.value)
        }

        if hasReservedPUA {
            return normalizeSegmentBySegment(
                originalText: text,
                segments: segments,
                proseHasPersian: proseHasPersian,
                options: options
            )
        }

        var protectedSpans: [String] = []
        var working = ""
        working.reserveCapacity(text.count)

        for segment in segments {
            switch segment {
            case .protected(let raw):
                let index = protectedSpans.count
                protectedSpans.append(raw)
                working.append(Self.encodePlaceholder(index: index))
            case .prose(let raw):
                working.append(raw)
            }
        }

        var stats = NormalizerStats()

        if options.normalizeCharacters {
            let (updated, count) = Self.normalizeCharacters(in: working, digitConversion: options.digitConversion)
            working = updated
            stats.charFixes += count
        }

        if options.fixHalfSpace {
            let (updated, count) = Self.normalizeHalfSpaces(in: working)
            working = updated
            stats.zwnjFixes += count
        }

        if options.fixPunctuation {
            let (updated, count) = Self.normalizePunctuation(
                in: working,
                allowPersianPunctuation: proseHasPersian,
                protectedSpans: protectedSpans
            )
            working = updated
            stats.punctuationFixes += count
        }

        if options.digitConversion != .none {
            let (updated, count) = Self.convertDigits(in: working, mode: options.digitConversion)
            working = updated
            stats.digitFixes += count
        }

        let output = Self.restorePlaceholders(in: working, protectedSpans: protectedSpans)

        return NormalizerResult(
            originalText: text,
            normalizedText: output,
            stats: stats
        )
    }

    private func normalizeSegmentBySegment(
        originalText: String,
        segments: [Segment],
        proseHasPersian: Bool,
        options: NormalizerOptions
    ) -> NormalizerResult {
        var output = ""
        output.reserveCapacity(originalText.count)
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
                        allowPersianPunctuation: proseHasPersian || Self.containsPersian(current),
                        protectedSpans: []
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
            originalText: originalText,
            normalizedText: output,
            stats: stats
        )
    }

    // MARK: - Protected Spans & PUA Placeholders

    private static let placeholderStart: UnicodeScalar = "\u{E000}"
    private static let placeholderEnd: UnicodeScalar = "\u{E001}"
    private static let placeholderNibbleBase: UInt32 = 0xE010

    private static func encodePlaceholder(index: Int) -> String {
        let hex = String(index, radix: 16)
        var scalars: [UnicodeScalar] = [placeholderStart]
        for ch in hex.unicodeScalars {
            let nibble: UInt32
            if ch.value >= 0x30 && ch.value <= 0x39 {
                nibble = ch.value - 0x30
            } else {
                nibble = 10 + (ch.value - 0x61)
            }
            if let encoded = UnicodeScalar(placeholderNibbleBase + nibble) {
                scalars.append(encoded)
            }
        }
        scalars.append(placeholderEnd)
        return String(String.UnicodeScalarView(scalars))
    }

    private static func decodePlaceholderIndex(from scalars: [UnicodeScalar], startAt: Int) -> (index: Int, endIndex: Int)? {
        guard startAt < scalars.count, scalars[startAt] == placeholderStart else { return nil }
        var value = 0
        var i = startAt + 1
        while i < scalars.count {
            let s = scalars[i]
            if s == placeholderEnd {
                return i > startAt + 1 ? (value, i) : nil
            }
            guard (0xE010...0xE01F).contains(s.value) else { return nil }
            value = (value << 4) | Int(s.value - placeholderNibbleBase)
            i += 1
        }
        return nil
    }

    private static func decodePlaceholderIndex(from scalars: [UnicodeScalar], endingAt: Int) -> Int? {
        guard endingAt >= 0, endingAt < scalars.count, scalars[endingAt] == placeholderEnd else { return nil }
        var i = endingAt - 1
        while i >= 0 {
            let s = scalars[i]
            if s == placeholderStart {
                return decodePlaceholderIndex(from: scalars, startAt: i)?.index
            }
            guard (0xE010...0xE01F).contains(s.value) else { return nil }
            i -= 1
        }
        return nil
    }

    private static func restorePlaceholders(in text: String, protectedSpans: [String]) -> String {
        guard !protectedSpans.isEmpty, text.unicodeScalars.contains(placeholderStart) else {
            return text
        }
        let scalars = Array(text.unicodeScalars)
        var out = ""
        out.reserveCapacity(text.count + protectedSpans.reduce(0) { $0 + $1.count })
        var i = 0
        while i < scalars.count {
            if scalars[i] == placeholderStart,
               let decoded = decodePlaceholderIndex(from: scalars, startAt: i),
               decoded.index < protectedSpans.count {
                out.append(protectedSpans[decoded.index])
                i = decoded.endIndex + 1
            } else {
                out.unicodeScalars.append(scalars[i])
                i += 1
            }
        }
        return out
    }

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
            // URLs (do not swallow trailing sentence punctuation)
            #"https?://[^\s\)\]\}<>"'«»؛،]*[^\s\)\]\}<>"'«»؛،.,:;!?]"#,
            #"www\.[^\s\)\]\}<>"'«»؛،]*[^\s\)\]\}<>"'«»؛،.,:;!?]"#,
            // Emails
            #"[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}"#,
            // Unix/macOS file paths with at least two path components or ~/ prefix (avoid trailing dot)
            #"(?<![A-Za-z0-9_])~(?:/[A-Za-z0-9._\-+~]+)+(?<![.])"#,
            #"(?<![A-Za-z0-9_:/])(?:/[A-Za-z0-9._\-+]+){2,}/?(?<![.])"#,
            // Host:port (localhost:3000, 127.0.0.1:11434, example.com:8080/path)
            #"(?<![\p{L}0-9._\-])(?:localhost|(?:[0-9]{1,3}\.){3}[0-9]{1,3}|[A-Za-z][A-Za-z0-9.\-]*\.[A-Za-z]{2,}):[0-9]{2,5}(?:/[^\s\)\]\}<>"'«»؛،]*[^\s\)\]\}<>"'«»؛،.,:;!?])?(?![\p{L}0-9])"#,
            // Model:tag tokens with ASCII digits (qwen2.5:7b, llama3.3:70b)
            #"(?<![\p{L}0-9._\-])[A-Za-z][A-Za-z0-9.\-_]*:[0-9]+[A-Za-z0-9.\-_]*(?![\p{L}0-9])"#,
            // Semantic / dotted version numbers like v2.4.1 or 14.0.1-beta (ASCII digits only)
            #"(?<![\p{L}0-9.])v?[0-9]+(?:\.[0-9]+){1,3}(?:-[A-Za-z0-9.\-]+)?(?![\p{L}0-9.])"#,
            // ISO dates YYYY-MM-DD (ASCII digits only)
            #"(?<![0-9])[0-9]{4}-[0-9]{2}-[0-9]{2}(?![0-9])"#,
            // Hex colors or literals like #1A2B3C or 0xFF00
            #"(?<![A-Za-z0-9_])0x[0-9A-Fa-f]+\b"#,
            #"(?<![A-Za-z0-9_])#[0-9A-Fa-f]{3,8}\b"#,
            // Alphanumeric technical tokens combining Latin letters and ASCII digits (GPT-4o, UTF-8, iOS18, 4K)
            #"(?<![\p{L}0-9])(?:[A-Za-z]+[-_.]?[0-9]+(?:[A-Za-z0-9.\-_]*[A-Za-z0-9])?|[0-9]+[A-Za-z]+(?:[A-Za-z0-9.\-_]*[A-Za-z0-9])?)(?![\p{L}0-9])"#
        ]
        let combined = patterns.joined(separator: "|")
        return try! NSRegularExpression(pattern: combined, options: [])
    }()

    // MARK: - Decimals and Version Numbers

    /// Words after which "3.14" is a label (version 3.14, section 3.14) and not a decimal number.
    private static let versionWords: Set<String> = [
        "نسخه", "نسخۀ", "نگارش", "ورژن", "بخش", "فصل", "شکل", "جدول", "بند", "ماده", "ساعت", "پیوست", "تمرین", "مثال", "درس", "شماره", "شمارۀ"
    ]

    private static let decimalNumberRegex = try! NSRegularExpression(pattern: #"^[0-9]{1,3}\.[0-9]{1,6}$"#)
    private static let wordBeforeNumberRegex = try! NSRegularExpression(
        pattern: #"([\p{L}\u0654]+)(?:[ \t\u200C]?ی)?[ \t(]*(?:[0-9۰-۹]{1,3},)*$"#
    )
    /// "version 3.14 and 3.15": the second number belongs to the same word.
    private static let numberListRegex = try! NSRegularExpression(
        pattern: #"[0-9۰-۹]+\.[0-9۰-۹]+[ \t]*(?:و|یا|تا|،|,|-)[ \t]*$"#
    )

    private static func isDecimalNumber(_ text: String) -> Bool {
        decimalNumberRegex.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length)) != nil
    }

    private static func isVersionContext(before location: Int, in text: NSString) -> Bool {
        let start = max(0, location - 80)
        var before = text.substring(with: NSRange(location: start, length: location - start)) as NSString
        while let list = numberListRegex.firstMatch(in: before as String, range: NSRange(location: 0, length: before.length)) {
            before = before.substring(to: list.range.location) as NSString
        }
        guard let match = wordBeforeNumberRegex.firstMatch(
            in: before as String,
            range: NSRange(location: 0, length: before.length)
        ) else {
            // A protected token such as GPT-4 directly before the number.
            return before.trimmingCharacters(in: .whitespaces).unicodeScalars.last == placeholderEnd
        }
        let word = before.substring(with: match.range(at: 1)).replacingOccurrences(of: "\u{0654}", with: "")
        return versionWords.contains(word) || word.unicodeScalars.contains(where: isLatinLetter)
    }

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
            if isDecimalNumber(nsText.substring(with: range)),
               !isVersionContext(before: range.location, in: nsText) {
                continue
            }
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

    private static func isUppercaseLatin(_ scalar: UnicodeScalar) -> Bool {
        (0x0041...0x005A).contains(scalar.value)
    }

    private static func isLowercaseLatin(_ scalar: UnicodeScalar) -> Bool {
        (0x0061...0x007A).contains(scalar.value)
    }

    private static func isAsciiDigit(_ scalar: UnicodeScalar) -> Bool {
        (0x0030...0x0039).contains(scalar.value)
    }

    private static func isAnyDigit(_ scalar: UnicodeScalar) -> Bool {
        let v = scalar.value
        return (0x0030...0x0039).contains(v)
            || (0x0660...0x0669).contains(v)
            || (0x06F0...0x06F9).contains(v)
    }

    private static func isExoticHorizontalSpace(_ value: UInt32) -> Bool {
        value == 0x00A0
            || (0x2000...0x200A).contains(value)
            || value == 0x202F
            || value == 0x205F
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
        "ساعة": "ساعت",
        "حقیقة": "حقیقت",
        "طبیعة": "طبیعت",
        "شرکة": "شرکت",
        "دولة": "دولت",
        "قیمة": "قیمت",
        "حکومة": "حکومت",
        "مملکة": "مملکت",
        "ریاسة": "ریاست",
        "وزارة": "وزارت",
        "ادارة": "اداره",
        "إدارة": "اداره",
        "عبارة": "عبارت",
        "اشارة": "اشاره",
        "إشارة": "اشاره"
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
        var index = 0
        while index < inputScalars.count {
            let scalar = inputScalars[index]
            let v = scalar.value

            if v == 0x0627 && index + 1 < inputScalars.count && inputScalars[index + 1].value == 0x0653 {
                scalars.append("\u{0622}") // Decomposed Alef + Maddah -> آ
                fixes += 1
                index += 2
                continue
            }

            if isExoticHorizontalSpace(v) {
                scalars.append("\u{0020}")
                fixes += 1
                index += 1
                continue
            }

            switch v {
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
                let offset = v - 0x0660
                if let persianDigit = UnicodeScalar(0x06F0 + offset) {
                    scalars.append(persianDigit)
                    fixes += 1
                } else {
                    scalars.append(scalar)
                }
            default:
                scalars.append(scalar)
            }
            index += 1
        }

        var result = String(String.UnicodeScalarView(scalars))

        // Strip Tatweel / Kashida (\u{0640})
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

    private static let persianLettersClass = #"\u0621-\u0628\u062A-\u063A\u0641-\u0642\u0644-\u0648\u064B-\u065F\u0670\u067E\u0686\u0698\u06A9\u06AF\u06CC"#
    private static let persianWordPattern = "[\(persianLettersClass)]{2,}(?:\u{200C}[\(persianLettersClass)]+)*"

    private static let zwnjDuplicateRegex = try! NSRegularExpression(pattern: "\\u200C{2,}", options: [])
    private static let zwnjBadBoundaryRegex = try! NSRegularExpression(
        pattern: "(?<![\(persianLettersClass)A-Za-z\\uE001])\\u200C|\\u200C(?![\(persianLettersClass)])",
        options: []
    )

    private static let miPrefixRegex = try! NSRegularExpression(
        pattern: "(?<![\(persianLettersClass)\\u200C])(ن?می)[ \\t]+([\(persianLettersClass)]{2,})",
        options: []
    )

    private static let miNextWordStoplist: Set<String> = [
        "و", "یا", "که", "را", "از", "به", "با", "در", "بر", "تا", "اگر", "اما", "ولی",
        "چون", "برای", "است", "هست", "نیست", "ناب", "کهن", "سرخ", "این", "آن", "هم", "نه",
        "من", "تو", "او", "ما", "شما", "ایشان", "همه", "هیچ", "خود", "چه", "کی", "کجا",
        "خوردن", "نوش", "فروش", "گسار", "گساری", "خانه", "کده", "خواره", "پرست",
        "میلادی", "فا", "بمل", "دیز", "ماژور", "مینور"
    ]

    private static let nemiNextWordStoplist: Set<String> = [
        "و", "یا", "که", "را", "از", "به", "با", "در", "بر", "تا", "اگر", "اما", "ولی",
        "چون", "برای", "است", "هست", "نیست", "این", "آن", "هم", "نه", "چه", "کی", "کجا"
    ]

    private static let miPrevWordStoplist: Set<String> = [
        "ماه", "اول", "دوم", "سوم", "پایان", "اواسط", "اواخر", "ابتدای",
        "نت", "گام", "کلید", "آکورد", "ر",
        "جام", "پیاله", "ساغر", "پیمانه", "باده", "شراب"
    ]

    private static let compoundReplacements: [(NSRegularExpression, String)] = {
        let beRoozDateLookahead = "(?![ \\t]+(?:شنبه|یکشنبه|یک‌شنبه|دوشنبه|سه‌شنبه|چهارشنبه|پنجشنبه|پنج‌شنبه|جمعه|اول|دوم|سوم|بعد|قبل|دیگر|آینده|گذشته|تولد|عید|پایانی|قیامت|جاری|موعد)(?![\(persianLettersClass)\\u200C]))"
        let pairs: [(String, String, String)] = [
            ("برنامه[ \\t]+نویسی", "", "برنامه‌نویسی"),
            ("برنامه[ \\t]+نویسان", "", "برنامه‌نویسان"),
            ("برنامه[ \\t]+نویس‌های", "", "برنامه‌نویس‌های"),
            ("برنامه[ \\t]+نویس‌ها", "", "برنامه‌نویس‌ها"),
            ("برنامه[ \\t]+نویس", "", "برنامه‌نویس"),
            ("برنامه[ \\t]+ریزی", "", "برنامه‌ریزی"),
            ("نیم[ \\t]+فاصله", "", "نیم‌فاصله"),
            ("نرم[ \\t]+افزارهای", "", "نرم‌افزارهای"),
            ("نرم[ \\t]+افزارها", "", "نرم‌افزارها"),
            ("نرم[ \\t]+افزار", "", "نرم‌افزار"),
            ("سخت[ \\t]+افزارهای", "", "سخت‌افزارهای"),
            ("سخت[ \\t]+افزارها", "", "سخت‌افزارها"),
            ("سخت[ \\t]+افزار", "", "سخت‌افزار"),
            ("وب[ \\t]+سایتهای", "", "وب‌سایتهای"),
            ("وب[ \\t]+سایتها", "", "وب‌سایتها"),
            ("وب[ \\t]+سایت", "", "وب‌سایت"),
            ("وب[ \\t]+لاگ", "", "وب‌لاگ"),
            ("هم[ \\t]+زمان", "", "هم‌زمان"),
            ("هم[ \\t]+چنین", "", "هم‌چنین"),
            ("هم[ \\t]+اکنون", "", "هم‌اکنون"),
            ("بین[ \\t]+المللی", "", "بین‌المللی"),
            ("بین[ \\t]+الملل", "", "بین‌الملل"),
            ("فوق[ \\t]+العاده", "", "فوق‌العاده"),
            ("توسعه[ \\t]+دهندگان", "", "توسعه‌دهندگان"),
            ("توسعه[ \\t]+دهنده‌های", "", "توسعه‌دهنده‌های"),
            ("توسعه[ \\t]+دهنده‌ها", "", "توسعه‌دهنده‌ها"),
            ("توسعه[ \\t]+دهنده", "", "توسعه‌دهنده"),
            ("پیام[ \\t]+رسانهای", "", "پیام‌رسانهای"),
            ("پیام[ \\t]+رسانها", "", "پیام‌رسانها"),
            ("پیام[ \\t]+رسان", "", "پیام‌رسان"),
            ("ویرایش[ \\t]+گر", "", "ویرایش‌گر"),
            ("جستجو[ \\t]+گر", "", "جستجو‌گر"),
            ("کتاب[ \\t]+خانه‌های", "", "کتاب‌خانه‌های"),
            ("کتاب[ \\t]+خانه‌ها", "", "کتاب‌خانه‌ها"),
            ("کتاب[ \\t]+خانه", "", "کتاب‌خانه"),
            ("پایان[ \\t]+نامه‌های", "", "پایان‌نامه‌های"),
            ("پایان[ \\t]+نامه‌ها", "", "پایان‌نامه‌ها"),
            ("پایان[ \\t]+نامه", "", "پایان‌نامه"),
            ("خوش[ \\t]+آمدید", "", "خوش‌آمدید"),
            ("به[ \\t]+روز[ \\t]+رسانی‌های", "", "به‌روزرسانی‌های"),
            ("به[ \\t]+روز[ \\t]+رسانی‌ها", "", "به‌روزرسانی‌ها"),
            ("به[ \\t]+روز[ \\t]+رسانی", "", "به‌روزرسانی"),
            ("به[ \\t]+روزرسانی‌های", "", "به‌روزرسانی‌های"),
            ("به[ \\t]+روزرسانی‌ها", "", "به‌روزرسانی‌ها"),
            ("به[ \\t]+روزرسانی", "", "به‌روزرسانی"),
            ("به[ \\t]+روز", beRoozDateLookahead, "به‌روز"),
            ("به[ \\t]+ویژه", "", "به‌ویژه"),
            ("به[ \\t]+طور", "", "به‌طور"),
            ("به[ \\t]+عنوان", "", "به‌عنوان"),
            ("به[ \\t]+زودی", "", "به‌زودی"),
            ("به[ \\t]+تازگی", "", "به‌تازگی"),
            ("به[ \\t]+خصوص", "", "به‌خصوص"),
            ("به[ \\t]+موقع", "", "به‌موقع"),
            ("به[ \\t]+جای", "", "به‌جای"),
            ("به[ \\t]+علاوه", "", "به‌علاوه"),
            ("به[ \\t]+درستی", "", "به‌درستی"),
            ("به[ \\t]+راحتی", "", "به‌راحتی"),
            ("به[ \\t]+سادگی", "", "به‌سادگی"),
            ("به[ \\t]+شدت", "", "به‌شدت"),
            ("به[ \\t]+سرعت", "", "به‌سرعت"),
            ("به[ \\t]+خوبی", "", "به‌خوبی"),
            ("هیچ[ \\t]+کس", "", "هیچ‌کس"),
            ("هیچ[ \\t]+یک", "", "هیچ‌یک"),
            ("هیچ[ \\t]+کدام", "", "هیچ‌کدام"),
            ("هیچ[ \\t]+وقت", "", "هیچ‌وقت"),
            ("همه[ \\t]+چیز", "", "همه‌چیز"),
            ("همه[ \\t]+جا", "", "همه‌جا"),
            ("بی[ \\t]+شک", "", "بی‌شک"),
            ("بی[ \\t]+نظیر", "", "بی‌نظیر"),
            ("بی[ \\t]+نهایت", "", "بی‌نهایت"),
            ("بی[ \\t]+تردید", "", "بی‌تردید"),
            ("بی[ \\t]+تفاوت", "", "بی‌تفاوت"),
            ("بی[ \\t]+دلیل", "", "بی‌دلیل"),
            ("بی[ \\t]+فایده", "", "بی‌فایده"),
            ("بی[ \\t]+وقفه", "", "بی‌وقفه"),
            ("بی[ \\t]+سابقه", "", "بی‌سابقه"),
            ("بی[ \\t]+نقص", "", "بی‌نقص"),
            ("بی[ \\t]+پاسخ", "", "بی‌پاسخ"),
            ("بی[ \\t]+نیاز", "", "بی‌نیاز"),
            ("هم[ \\t]+کلاسی", "", "هم‌کلاسی"),
            ("هم[ \\t]+اتاقی", "", "هم‌اتاقی"),
            ("هم[ \\t]+تیمی", "", "هم‌تیمی"),
            ("بی[ \\t]+ادب", "", "بی‌ادب"),
            ("بی[ \\t]+ادبی", "", "بی‌ادبی"),
            ("بی[ \\t]+احترامی", "", "بی‌احترامی"),
            ("بی[ \\t]+توجه", "", "بی‌توجه"),
            ("بی[ \\t]+توجهی", "", "بی‌توجهی"),
            ("بی[ \\t]+دقت", "", "بی‌دقت"),
            ("بی[ \\t]+دقتی", "", "بی‌دقتی"),
            ("بی[ \\t]+عدالتی", "", "بی‌عدالتی"),
            ("بی[ \\t]+مسئولیت", "", "بی‌مسئولیت"),
            ("بی[ \\t]+مسئولیتی", "", "بی‌مسئولیتی"),
            ("بی[ \\t]+ربط", "", "بی‌ربط"),
            ("بی[ \\t]+معنی", "", "بی‌معنی"),
            ("بی[ \\t]+معنا", "", "بی‌معنا"),
            ("بی[ \\t]+خبر", "", "بی‌خبر"),
            ("بی[ \\t]+خبری", "", "بی‌خبری"),
            ("بی[ \\t]+حوصله", "", "بی‌حوصله"),
            ("بی[ \\t]+حوصلگی", "", "بی‌حوصلگی"),
            ("بی[ \\t]+گناه", "", "بی‌گناه"),
            ("بی[ \\t]+گناهی", "", "بی‌گناهی"),
            ("بی[ \\t]+قرار", "", "بی‌قرار"),
            ("بی[ \\t]+قراری", "", "بی‌قراری"),
            ("بی[ \\t]+رحم", "", "بی‌رحم"),
            ("بی[ \\t]+رحمی", "", "بی‌رحمی"),
            ("بی[ \\t]+رحمانه", "", "بی‌رحمانه"),
            ("بی[ \\t]+انصاف", "", "بی‌انصاف"),
            ("بی[ \\t]+انصافی", "", "بی‌انصافی"),
            ("بی[ \\t]+اعتماد", "", "بی‌اعتماد"),
            ("بی[ \\t]+اعتمادی", "", "بی‌اعتمادی"),
            ("بی[ \\t]+اهمیت", "", "بی‌اهمیت"),
            ("بی[ \\t]+ارزش", "", "بی‌ارزش"),
            ("بی[ \\t]+صدا", "", "بی‌صدا"),
            ("بی[ \\t]+طرف", "", "بی‌طرف"),
            ("بی[ \\t]+طرفانه", "", "بی‌طرفانه"),
            ("بی[ \\t]+ثبات", "", "بی‌ثبات"),
            ("بی[ \\t]+ثباتی", "", "بی‌ثباتی"),
            ("بی[ \\t]+پایان", "", "بی‌پایان"),
            ("پیش[ \\t]+فرض", "", "پیش‌فرض"),
            ("پیش[ \\t]+نمایش", "", "پیش‌نمایش"),
            ("پیش[ \\t]+نیاز", "", "پیش‌نیاز"),
            ("پیش[ \\t]+نویس", "", "پیش‌نویس"),
            ("پیش[ \\t]+بینی", "", "پیش‌بینی"),
            ("پس[ \\t]+زمینه", "", "پس‌زمینه"),
            ("پس[ \\t]+انداز", "", "پس‌انداز"),
            ("ثبت[ \\t]+نام", "", "ثبت‌نام"),
            ("تصمیم[ \\t]+گیری", "", "تصمیم‌گیری"),
            ("نتیجه[ \\t]+گیری", "", "نتیجه‌گیری"),
            ("اندازه[ \\t]+گیری", "", "اندازه‌گیری"),
            ("پشتیبان[ \\t]+گیری", "", "پشتیبان‌گیری"),
            ("بهینه[ \\t]+سازی", "", "بهینه‌سازی"),
            ("شخصی[ \\t]+سازی", "", "شخصی‌سازی"),
            ("پیاده[ \\t]+سازی", "", "پیاده‌سازی"),
            ("بومی[ \\t]+سازی", "", "بومی‌سازی"),
            ("راه[ \\t]+اندازی", "", "راه‌اندازی"),
            ("پاسخ[ \\t]+گویی", "", "پاسخ‌گویی"),
            ("پاسخ[ \\t]+گو", "", "پاسخ‌گو"),
            ("جمع[ \\t]+بندی", "", "جمع‌بندی"),
            ("دسته[ \\t]+بندی", "", "دسته‌بندی"),
            ("زمان[ \\t]+بندی", "", "زمان‌بندی"),
            ("بسته[ \\t]+بندی", "", "بسته‌بندی"),
            ("رتبه[ \\t]+بندی", "", "رتبه‌بندی"),
            ("اولویت[ \\t]+بندی", "", "اولویت‌بندی"),
            ("صفحه[ \\t]+بندی", "", "صفحه‌بندی"),
            ("صفحه[ \\t]+کلید", "", "صفحه‌کلید"),
            ("سرمایه[ \\t]+گذاری", "", "سرمایه‌گذاری"),
            ("سرمایه[ \\t]+گذار", "", "سرمایه‌گذار"),
            ("بهره[ \\t]+برداری", "", "بهره‌برداری"),
            ("بهره[ \\t]+وری", "", "بهره‌وری"),
            ("دانش[ \\t]+آموزان", "", "دانش‌آموزان"),
            ("دانش[ \\t]+آموز", "", "دانش‌آموز"),
            ("این[ \\t]+گونه", "", "این‌گونه"),
            ("آن[ \\t]+گونه", "", "آن‌گونه"),
            ("این[ \\t]+طور", "", "این‌طور"),
            ("آن[ \\t]+طور", "", "آن‌طور")
        ]
        return pairs.map { pattern, lookahead, replacement in
            let regex = try! NSRegularExpression(
                pattern: "(?<![\(persianLettersClass)\\u200C])(\(pattern))(?![\(persianLettersClass)\\u200C])\(lookahead)",
                options: []
            )
            return (regex, replacement)
        }
    }()

    private static let generalSuffixes = [
        "هایمان", "هایتان", "هایشان", "هاییم", "هایید", "هایند",
        "هاشون", "هاتون", "هامو", "هاتو", "هاشو",
        "هایی", "هایم", "هایت", "هایش", "های", "هاست", "هام", "هاش", "ها",
        "ترین", "ترند", "تریم", "ترید", "تری", "ترش", "تر",
        "مان", "تان", "شان",
        "گر", "گان",
        "ایم", "اید", "اند", "ام", "اش"
    ]

    private static let haSuffixes: Set<String> = Set(generalSuffixes.filter { $0.hasPrefix("ها") })

    private static let generalSuffixRegex: NSRegularExpression = {
        let suffixGroup = generalSuffixes.joined(separator: "|")
        let pattern = "(?<![\(persianLettersClass)\\u200C])(\(persianWordPattern))[ \\t]+(\(suffixGroup))(?![\(persianLettersClass)\\u200C])"
        return try! NSRegularExpression(pattern: pattern, options: [])
    }()

    // "ای" suffix strictly after words ending in silent/final ه (e.g. "خانه ای" -> "خانه‌ای", "ده ای" -> "ده‌ای")
    // so vocative "ای دوست" or conjunctions like "اینکه ای" / "بلکه ای" are never corrupted.
    private static let hehEySuffixRegex: NSRegularExpression = {
        let hehWordPattern = "[\(persianLettersClass)]+(?:\u{200C}[\(persianLettersClass)]+)*ه"
        let pattern = "(?<![\(persianLettersClass)\\u200C])(\(hehWordPattern))[ \\t]+(ای)(?![\(persianLettersClass)\\u200C])"
        return try! NSRegularExpression(pattern: pattern, options: [])
    }()

    private static let hehEzafeRegex: NSRegularExpression = {
        let stem = "[\(persianLettersClass)]+(?:\u{200C}[\(persianLettersClass)]+)*ه"
        return try! NSRegularExpression(
            pattern: "(?<![\(persianLettersClass)\\u200C])(\(stem))[ \\t]+ی(?=[ \\t]+[\(persianLettersClass)A-Za-z0-9۰-۹\u{E000}«])"
        )
    }()

    /// The final "ه" is pronounced, so "ی" joins without a half-space.
    private static let pronouncedHehStems: Set<String> = ["گروه", "کوه", "انبوه", "شکوه", "اندوه", "ستوه"]

    private static let suffixLeftWordStoplist: Set<String> = [
        "و", "یا", "که", "را", "از", "به", "با", "در", "بر", "تا", "اگر", "اما", "ولی",
        "چون", "برای", "است", "هست", "نیست", "شد", "بود", "این", "آن", "نه", "چه", "کی",
        "هم", "بسیار", "حتی", "فقط", "تنها", "بلکه", "زیرا", "گرچه", "اگرچه", "چنانچه",
        "هرچند", "بنابراین", "پس", "سپس", "نیز", "هنوز", "دیگر", "شاید", "وقتی", "هنگامی",
        "اینکه", "آنکه", "می", "نمی", "هر", "هیچ", "کجا"
    ]

    private static let hehEyBlockedStems: Set<String> = suffixLeftWordStoplist.union(["همه", "آنچه", "هرچه", "سه"])

    private static let allowedGarStems: Set<String> = [
        "کار", "ویرایش", "جستجو", "تحلیل", "پژوهش", "طراحی", "گزارش", "مرور", "درمان", "روان",
        "آموزش", "نمایش", "آرایش", "تصویر", "تفسیر", "حساب", "صنعت", "آهن", "زر", "مس",
        "تولید", "تنظیم", "مدد", "امداد", "غارت", "توطئه", "فتنه", "جادو", "سحر", "کیمیا",
        "ریخته", "تراش", "شیشه", "کوزه", "رفو", "خنیا", "افسون", "داد", "ستم", "بیداد",
        "خیر", "شر", "حیله", "تقلب", "تخریب", "تصحیح", "تأثیر"
    ]

    private static let shanDignityBlockedStems: Set<String> = [
        "حفظ", "رعایت", "دارای", "عدم", "ارتقای", "ارتقاء", "باید", "نباید", "حرمت", "مقام"
    ]

    private static let arabicAlFollowingWords: Set<String> = [
        "القری", "البنین", "الفساد", "الکتاب", "المؤمنین"
    ]

    private static func isPersianClassUTF16(_ unit: unichar) -> Bool {
        (0x0621...0x0628).contains(unit)
            || (0x062A...0x063A).contains(unit)
            || (0x0641...0x0642).contains(unit)
            || (0x0644...0x0648).contains(unit)
            || (0x064B...0x065F).contains(unit)
            || unit == 0x0670
            || unit == 0x067E
            || unit == 0x0686
            || unit == 0x0698
            || unit == 0x06A9
            || unit == 0x06AF
            || unit == 0x06CC
    }

    private static func previousPersianWord(in nsString: NSString, before location: Int) -> String? {
        var idx = location - 1
        while idx >= 0 {
            let u = nsString.character(at: idx)
            if u == 0x0020 || u == 0x0009 {
                idx -= 1
            } else {
                break
            }
        }
        guard idx >= 0, isPersianClassUTF16(nsString.character(at: idx)) else { return nil }
        let end = idx + 1
        while idx >= 0 && isPersianClassUTF16(nsString.character(at: idx)) {
            idx -= 1
        }
        let start = idx + 1
        return nsString.substring(with: NSRange(location: start, length: end - start))
    }

    private static func nextPersianWord(in nsString: NSString, after location: Int) -> String? {
        let len = nsString.length
        var idx = location
        while idx < len {
            let u = nsString.character(at: idx)
            if u == 0x0020 || u == 0x0009 {
                idx += 1
            } else {
                break
            }
        }
        guard idx < len, isPersianClassUTF16(nsString.character(at: idx)) else { return nil }
        let start = idx
        while idx < len && isPersianClassUTF16(nsString.character(at: idx)) {
            idx += 1
        }
        return nsString.substring(with: NSRange(location: start, length: idx - start))
    }

    static func normalizeHalfSpaces(in text: String) -> (String, Int) {
        var result = text
        var fixes = 0

        // 1. Clean malformed ZWNJs first without gluing unrelated words separated by space+ZWNJ
        let cleanup1 = replaceWithCount(regex: zwnjDuplicateRegex, in: result, template: "\u{200C}")
        result = cleanup1.text
        fixes += cleanup1.count

        let cleanup2 = replaceWithCount(regex: zwnjBadBoundaryRegex, in: result, template: "")
        result = cleanup2.text
        fixes += cleanup2.count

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
            if prefix == "نمی" {
                if nemiNextWordStoplist.contains(stem) {
                    return nil
                }
            } else {
                if miNextWordStoplist.contains(stem) {
                    return nil
                }
                if let prevWord = previousPersianWord(in: nsString, before: match.range.location),
                   miPrevWordStoplist.contains(prevWord) {
                    return nil
                }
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
                if (stem == "این" || stem == "آن") && haSuffixes.contains(suffix) {
                    return "\(stem)\u{200C}\(suffix)"
                }
                if stem == "خیلی" && !haSuffixes.contains(suffix) {
                    return nil
                }
                if suffixLeftWordStoplist.contains(stem) {
                    return nil
                }
                if suffix == "گر" && !allowedGarStems.contains(stem) {
                    return nil
                }
                if suffix == "شان" && shanDignityBlockedStems.contains(stem) {
                    return nil
                }
                if suffix == "ام" {
                    let afterMatch = match.range.location + match.range.length
                    if let nextWord = nextPersianWord(in: nsString, after: afterMatch),
                       arabicAlFollowingWords.contains(nextWord) {
                        return nil
                    }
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
            if hehEyBlockedStems.contains(stem) {
                return nil
            }
            let suffix = nsString.substring(with: match.range(at: 2))
            return "\(stem)\u{200C}\(suffix)"
        }
        result = eyRes.text
        fixes += eyRes.count

        // 6. Ezafe "ی" after a silent "ه" ("خانه ی ما" -> "خانه‌ی ما")
        let ezafeRes = replaceMatches(regex: hehEzafeRegex, in: result) { nsString, match in
            let stem = nsString.substring(with: match.range(at: 1))
            if stem.hasSuffix("اه") || pronouncedHehStems.contains(stem) || suffixLeftWordStoplist.contains(stem) {
                return nil
            }
            return "\(stem)\u{200C}ی"
        }
        result = ezafeRes.text
        fixes += ezafeRes.count

        // 7. Final ZWNJ boundary cleanup
        let cleanupFinal = replaceWithCount(regex: zwnjBadBoundaryRegex, in: result, template: "")
        result = cleanupFinal.text
        fixes += cleanupFinal.count

        return (result, fixes)
    }

    // MARK: - Pass 3: Persian Punctuation

    private static let persianQuotedRegex = try! NSRegularExpression(pattern: #""([^"\n]+)""#, options: [])
    private static let persianCurlyQuotedRegex = try! NSRegularExpression(pattern: #"“([^”\n]+)”"#, options: [])
    private static let multiHorizontalSpaceRegex = try! NSRegularExpression(pattern: #"(?<=\S)[ \t]{2,}"#, options: [])
    private static let spaceBeforePunctuationRegex = try! NSRegularExpression(pattern: #"(?<=[^\[\s])[ \t]+([،؛؟.!:…»\)\]])"#, options: [])
    private static let spaceInsideGuillemetsOpenRegex = try! NSRegularExpression(pattern: #"«[ \t]+"#, options: [])
    private static let spaceInsideGuillemetsCloseRegex = try! NSRegularExpression(pattern: #"[ \t]+»"#, options: [])
    private static let spaceInsideParensOpenRegex = try! NSRegularExpression(pattern: #"\([ \t]+"#, options: [])
    private static let spaceInsideParensCloseRegex = try! NSRegularExpression(pattern: #"[ \t]+\)"#, options: [])
    private static let spaceInsideBracketsOpenRegex = try! NSRegularExpression(pattern: #"\[[ \t]+(?=[^\]\s])"#, options: [])
    private static let spaceInsideBracketsCloseRegex = try! NSRegularExpression(pattern: #"(?<=[^\[\s])[ \t]+\]"#, options: [])

    private static func protectedSpanEdgeScalar(_ span: String, fromEnd: Bool) -> UnicodeScalar? {
        if fromEnd {
            for scalar in span.unicodeScalars.reversed() where scalar != " " && scalar != "\t" {
                return scalar
            }
        } else {
            for scalar in span.unicodeScalars where scalar != " " && scalar != "\t" {
                return scalar
            }
        }
        return nil
    }

    private static func effectiveScalar(
        in chars: [Character],
        at index: Int,
        protectedSpans: [String],
        fromEnd: Bool
    ) -> (scalar: UnicodeScalar, fromProtected: Bool)? {
        guard index >= 0, index < chars.count, let scalar = chars[index].unicodeScalars.first else {
            return nil
        }
        if fromEnd && scalar == placeholderEnd {
            var start = index - 1
            var digits: [UInt32] = []
            while start >= 0 {
                guard let s = chars[start].unicodeScalars.first else { break }
                if s == placeholderStart {
                    var spanIndex = 0
                    for d in digits.reversed() {
                        spanIndex = (spanIndex << 4) | Int(d)
                    }
                    if !digits.isEmpty && spanIndex < protectedSpans.count,
                       let edge = protectedSpanEdgeScalar(protectedSpans[spanIndex], fromEnd: true) {
                        return (edge, true)
                    }
                    break
                }
                guard (0xE010...0xE01F).contains(s.value) else { break }
                digits.append(s.value - placeholderNibbleBase)
                start -= 1
            }
        } else if !fromEnd && scalar == placeholderStart {
            var end = index + 1
            var spanIndex = 0
            var hasDigits = false
            while end < chars.count {
                guard let s = chars[end].unicodeScalars.first else { break }
                if s == placeholderEnd {
                    if hasDigits && spanIndex < protectedSpans.count,
                       let edge = protectedSpanEdgeScalar(protectedSpans[spanIndex], fromEnd: false) {
                        return (edge, true)
                    }
                    break
                }
                guard (0xE010...0xE01F).contains(s.value) else { break }
                spanIndex = (spanIndex << 4) | Int(s.value - placeholderNibbleBase)
                hasDigits = true
                end += 1
            }
        }
        return (scalar, false)
    }

    private static func quotedNonPersianIndices(in chars: [Character]) -> Set<Int> {
        var protectedIndices = Set<Int>()
        var i = 0
        while i < chars.count {
            let ch = chars[i]
            if ch == "\"" || ch == "“" {
                let closing: Character = ch == "\"" ? "\"" : "”"
                var j = i + 1
                var foundClose: Int? = nil
                while j < chars.count {
                    if chars[j] == "\n" || chars[j] == "\r" {
                        break
                    }
                    if chars[j] == closing {
                        foundClose = j
                        break
                    }
                    j += 1
                }
                if let closeIdx = foundClose {
                    for k in i...closeIdx {
                        protectedIndices.insert(k)
                    }
                    i = closeIdx + 1
                    continue
                }
            }
            i += 1
        }
        return protectedIndices
    }

    static func normalizePunctuation(
        in text: String,
        allowPersianPunctuation: Bool,
        protectedSpans: [String] = []
    ) -> (String, Int) {
        var result = text
        var fixes = 0

        if allowPersianPunctuation {
            // Convert straight double quotes and curly double quotes containing Persian letters to guillemets «...»
            for quoteRegex in [persianQuotedRegex, persianCurlyQuotedRegex] {
                let quoteRes = replaceMatches(regex: quoteRegex, in: result) { nsString, match in
                    let inner = nsString.substring(with: match.range(at: 1))
                    guard containsPersian(inner) else { return nil }
                    return "«\(inner)»"
                }
                result = quoteRes.text
                fixes += quoteRes.count
            }

            // Context-aware replacement of ',', ';', '?'
            let chars = Array(result)
            let nonPersianQuoted = quotedNonPersianIndices(in: chars)
            var out = String()
            out.reserveCapacity(result.count)
            for i in chars.indices {
                let ch = chars[i]
                if nonPersianQuoted.contains(i) {
                    out.append(ch)
                    continue
                }

                let prevScalar = i > 0 ? chars[i - 1].unicodeScalars.first : nil
                let nextScalar = i + 1 < chars.count ? chars[i + 1].unicodeScalars.first : nil
                let prevNonSpace: (scalar: UnicodeScalar, fromProtected: Bool)? = {
                    var idx = i - 1
                    while idx >= 0 && (chars[idx] == " " || chars[idx] == "\t") { idx -= 1 }
                    return effectiveScalar(in: chars, at: idx, protectedSpans: protectedSpans, fromEnd: true)
                }()
                let nextNonSpace: (scalar: UnicodeScalar, fromProtected: Bool)? = {
                    var idx = i + 1
                    while idx < chars.count && (chars[idx] == " " || chars[idx] == "\t") { idx += 1 }
                    return effectiveScalar(in: chars, at: idx, protectedSpans: protectedSpans, fromEnd: false)
                }()

                let prevIsLatinish = prevNonSpace.map { isLatinLetter($0.scalar) || ($0.fromProtected && isAnyDigit($0.scalar)) } ?? false
                let nextIsLatinish = nextNonSpace.map { isLatinLetter($0.scalar) || ($0.fromProtected && isAnyDigit($0.scalar)) } ?? false
                let betweenLatin = prevIsLatinish && nextIsLatinish

                switch ch {
                case ",":
                    let betweenDigits = (prevScalar.map(isAnyDigit) ?? false) && (nextScalar.map(isAnyDigit) ?? false)
                    if !betweenDigits && !betweenLatin {
                        out.append("،")
                        fixes += 1
                    } else {
                        out.append(ch)
                    }
                case ";":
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

        // Remove spaces inside guillemets, parens & non-empty brackets
        for (regex, template) in [
            (spaceInsideGuillemetsOpenRegex, "«"),
            (spaceInsideGuillemetsCloseRegex, "»"),
            (spaceInsideParensOpenRegex, "("),
            (spaceInsideParensCloseRegex, ")"),
            (spaceInsideBracketsOpenRegex, "["),
            (spaceInsideBracketsCloseRegex, "]")
        ] {
            let res = replaceWithCount(regex: regex, in: result, template: template)
            result = res.text
            fixes += res.count
        }

        // Remove stray space before punctuation
        let beforePunctRes = replaceWithCount(regex: spaceBeforePunctuationRegex, in: result, template: "$1")
        result = beforePunctRes.text
        fixes += beforePunctRes.count

        if allowPersianPunctuation {
            let parenRes = spaceAroundParentheses(in: result)
            result = parenRes.text
            fixes += parenRes.count
        }

        // Ensure a single space around Persian/standard punctuation when appropriate
        let ensured = ensureSingleSpaceAfterPunctuation(in: result, protectedSpans: protectedSpans)
        result = ensured.text
        fixes += ensured.count

        return (result, fixes)
    }

    private static let parenthesesRegex = try! NSRegularExpression(pattern: #"\(([^()\n]+)\)"#)

    /// Optional endings written in parentheses, as in "کتاب(ها)".
    private static let optionalEndings: Set<String> = ["ها", "های", "هایی", "ان", "ات", "ین", "یان", "گان", "تر", "ترین", "ی", "ای"]

    /// "علی(دوست من)آمد" -> "علی (دوست من) آمد"
    private static func spaceAroundParentheses(in text: String) -> (text: String, count: Int) {
        let nsText = text as NSString
        var out = ""
        var cursor = 0
        var count = 0
        for match in parenthesesRegex.matches(in: text, range: NSRange(location: 0, length: nsText.length)) {
            let inner = nsText.substring(with: match.range(at: 1))
            let start = match.range.location
            let end = start + match.range.length
            guard inner.unicodeScalars.count > 1, !optionalEndings.contains(inner) else { continue }

            out += nsText.substring(with: NSRange(location: cursor, length: start - cursor))
            if start > 0, isPersianClassUTF16(nsText.character(at: start - 1)) {
                out += " "
                count += 1
            }
            out += nsText.substring(with: match.range)
            if end < nsText.length, isPersianClassUTF16(nsText.character(at: end)) {
                out += " "
                count += 1
            }
            cursor = end
        }
        return (out + nsText.substring(from: cursor), count)
    }

    private static func ensureSingleSpaceAfterPunctuation(
        in text: String,
        protectedSpans: [String] = []
    ) -> (text: String, count: Int) {
        let chars = Array(text)
        guard chars.count >= 2 else { return (text, 0) }

        var out = String()
        out.reserveCapacity(text.count + 8)
        var count = 0

        let punctSet: Set<Character> = ["،", "؛", "؟", ".", "!", ":", "…"]

        for i in chars.indices {
            let ch = chars[i]

            if ch == "«" && i > 0 {
                let prev = chars[i - 1]
                let prevScalar = prev.unicodeScalars.first
                let prevAllowsSpaceBeforeGuillemet = prev == "»" || prev == ")" || prev == "]" || prev == "}"
                    || prevScalar == placeholderEnd
                    || (prevScalar.map { isPersianLetter($0) || isLatinLetter($0) || isAnyDigit($0) } ?? false)
                if prevAllowsSpaceBeforeGuillemet && out.last != " " {
                    out.append(" ")
                    count += 1
                }
            }

            out.append(ch)

            if ch == "»" && i + 1 < chars.count {
                let next = chars[i + 1]
                let nextScalar = next.unicodeScalars.first
                let shouldSpaceAfterGuillemet = next == "«" || next == "(" || nextScalar == placeholderStart
                    || (nextScalar.map { isPersianLetter($0) || isLatinLetter($0) || isAnyDigit($0) } ?? false)
                if shouldSpaceAfterGuillemet {
                    out.append(" ")
                    count += 1
                }
                continue
            }

            guard punctSet.contains(ch), i + 1 < chars.count else { continue }
            let next = chars[i + 1]
            let prev: Character? = i > 0 ? chars[i - 1] : nil

            // Do not insert space if next is whitespace, closing quote/paren/bracket, or another punctuation (e.g. "...")
            if next.isWhitespace
                || next == "»" || next == ")" || next == "]" || next == "}"
                || next == "\"" || next == "”" || next == "'"
                || punctSet.contains(next) || next == "," || next == ";" || next == "?" {
                continue
            }

            let prevEff = effectiveScalar(in: chars, at: i - 1, protectedSpans: protectedSpans, fromEnd: true)
            let nextEff = effectiveScalar(in: chars, at: i + 1, protectedSpans: protectedSpans, fromEnd: false)

            // Preserve decimals / numbers / times (3.14, 14:30, 1,000)
            let prevIsDigit = prevEff.map { isAnyDigit($0.scalar) } ?? false
            let nextIsDigit = nextEff.map { isAnyDigit($0.scalar) } ?? false
            if (ch == "." || ch == ":" || ch == ",") && prevIsDigit && nextIsDigit {
                continue
            }

            // Preserve domains, filenames, and acronyms (Next.js, README.md, viramatn.ir, U.S.A)
            if ch == "." {
                let prevIsAsciiAlnum = prevEff.map { isLatinLetter($0.scalar) || isAsciiDigit($0.scalar) } ?? false
                let nextIsLowerLatin = nextEff.map { isLowercaseLatin($0.scalar) } ?? false
                let prevIsUpperLatin = prevEff.map { isUppercaseLatin($0.scalar) } ?? false
                let nextIsUpperLatin = nextEff.map { isUppercaseLatin($0.scalar) } ?? false
                if (prevIsAsciiAlnum && nextIsLowerLatin) || (prevIsUpperLatin && nextIsUpperLatin) {
                    continue
                }
            }

            // Preserve C++ scope operator and ASCII technical tokens (std::vector, localhost:3000, display:flex)
            if ch == ":" {
                let prevIsAsciiAlnumOrColon = (prev == ":") || (prevEff.map { isLatinLetter($0.scalar) || isAsciiDigit($0.scalar) } ?? false)
                let nextIsAsciiAlnum = nextEff.map { isLatinLetter($0.scalar) || isAsciiDigit($0.scalar) } ?? false
                if prevIsAsciiAlnumOrColon && nextIsAsciiAlnum {
                    continue
                }
            }

            // Only insert space when followed by a word character, opening guillemet, opening paren, or protected span
            let nextScalar = next.unicodeScalars.first
            let shouldSpace = next == "«" || next == "(" || nextScalar == placeholderStart
                || (nextScalar.map { isPersianLetter($0) || isLatinLetter($0) || isAnyDigit($0) } ?? false)
            if shouldSpace {
                out.append(" ")
                count += 1
            }
        }

        return (out, count)
    }

    // MARK: - Pass 4: Context-Aware Digit Conversion

    private static let numberRegex = try! NSRegularExpression(
        pattern: #"(?<![\p{L}\x{E001}0-9۰-۹٠-٩.,٬٫/:_])([0-9۰-۹٠-٩]{1,3}(?:,[0-9۰-۹٠-٩]{3})*)(?:\.([0-9۰-۹٠-٩]{1,6}))?(?![\p{L}\x{E000}0-9۰-۹٠-٩_]|[.,٬٫/:][0-9۰-۹٠-٩])"#
    )
    private static let persianSeparatorRegex = try! NSRegularExpression(
        pattern: #"(?<=[0-9۰-۹٠-٩])[٬٫](?=[0-9۰-۹٠-٩])"#
    )

    /// 1,250.75 <-> ۱٬۲۵۰٫۷۵ (the digits themselves change in `convertDigits`).
    private static func convertNumberSeparators(in text: String, mode: DigitConversionMode) -> (text: String, count: Int) {
        if mode == .toLatin {
            return replaceMatches(regex: persianSeparatorRegex, in: text) { nsString, match in
                nsString.substring(with: match.range) == "٬" ? "," : "."
            }
        }
        return replaceMatches(regex: numberRegex, in: text) { nsString, match in
            let number = nsString.substring(with: match.range)
            guard number.contains(",") || number.contains(".") else { return nil }
            let fraction = match.range(at: 2)
            if fraction.location != NSNotFound, isVersionContext(before: match.range.location, in: nsString) {
                return nil
            }
            return number.replacingOccurrences(of: ",", with: "٬").replacingOccurrences(of: ".", with: "٫")
        }
    }

    static func convertDigits(in text: String, mode: DigitConversionMode) -> (String, Int) {
        guard mode != .none else { return (text, 0) }

        let separated = convertNumberSeparators(in: text, mode: mode)
        let text = separated.text
        var fixes = separated.count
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
