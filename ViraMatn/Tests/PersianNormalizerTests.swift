import Foundation
import Testing
@testable import ViraMatnCore

@Suite("PersianNormalizer Tests")
struct PersianNormalizerTests {
    let normalizer = PersianNormalizer()

    @Test("Normalizes Arabic Kaf, Yeh, Heh, Teh Marbuta, and strips Tatweel/zero-width junk")
    func arabicCharactersAndJunk() {
        let input = "سلام بر دوستان عزيز و گرامي، كتاب\u{200B}های جامعة و مدرسة كوچك من؛ مـن هم هستم و ۀ"
        let result = normalizer.normalize(input, options: NormalizerOptions(
            normalizeCharacters: true,
            fixHalfSpace: false,
            fixPunctuation: false,
            digitConversion: .none
        ))

        #expect(result.normalizedText.contains("عزیز"))
        #expect(result.normalizedText.contains("گرامی"))
        #expect(result.normalizedText.contains("کتاب\u{200B}".dropLast() + "های"))
        #expect(result.normalizedText.contains("جامعه"))
        #expect(result.normalizedText.contains("مدرسه"))
        #expect(result.normalizedText.contains("کوچک"))
        #expect(result.normalizedText.contains("من"))
        #expect(result.normalizedText.contains("ه\u{200C}ی"))
        #expect(!result.normalizedText.contains("\u{200B}"))
        #expect(!result.normalizedText.contains("\u{0640}"))
        #expect(result.stats.charFixes > 0)
    }

    @Test("Preserves Hamza-on-Yeh (ئ) untouched")
    func preservesHamzaOnYeh() {
        let input = "سؤال، رئیس، مسأله، جزئیات و شئون"
        let result = normalizer.normalize(input)
        #expect(result.normalizedText.contains("رئیس"))
        #expect(result.normalizedText.contains("جزئیات"))
        #expect(result.normalizedText.contains("شئون"))
    }

    @Test("Applies ZWNJ to می and نمی prefixes while avoiding false positives")
    func halfSpacePrefixes() {
        let input = "من به خانه می روم و نمی دانم چرا می ناب و می و معشوق و می است خراب می شود."
        let result = normalizer.normalize(input, options: NormalizerOptions(
            normalizeCharacters: false,
            fixHalfSpace: true,
            fixPunctuation: false,
            digitConversion: .none
        ))

        #expect(result.normalizedText.contains("می\u{200C}روم"))
        #expect(result.normalizedText.contains("نمی\u{200C}دانم"))
        #expect(result.normalizedText.contains("می\u{200C}شود"))
        #expect(result.normalizedText.contains("می ناب"))
        #expect(result.normalizedText.contains("می و معشوق"))
        #expect(result.normalizedText.contains("می است"))
        #expect(result.stats.zwnjFixes == 3)
    }

    @Test("Applies ZWNJ to Persian suffixes and compounds while preserving vocative ای")
    func halfSpaceSuffixesAndCompounds() {
        let input = "برنامه نویس کتاب ها و گل های بزرگ تر و ساده ترین نرم افزار را در وب سایت دید، رفته ام، خانه ای، نامه اش، کتاب مان، کار گر، ستاره گان. ای دوست!"
        let result = normalizer.normalize(input, options: NormalizerOptions(
            normalizeCharacters: false,
            fixHalfSpace: true,
            fixPunctuation: false,
            digitConversion: .none
        ))

        #expect(result.normalizedText.contains("برنامه\u{200C}نویس"))
        #expect(result.normalizedText.contains("کتاب\u{200C}ها"))
        #expect(result.normalizedText.contains("گل\u{200C}های"))
        #expect(result.normalizedText.contains("بزرگ\u{200C}تر"))
        #expect(result.normalizedText.contains("ساده\u{200C}ترین"))
        #expect(result.normalizedText.contains("نرم\u{200C}افزار"))
        #expect(result.normalizedText.contains("وب\u{200C}سایت"))
        #expect(result.normalizedText.contains("رفته\u{200C}ام"))
        #expect(result.normalizedText.contains("خانه\u{200C}ای"))
        #expect(result.normalizedText.contains("نامه\u{200C}اش"))
        #expect(result.normalizedText.contains("کتاب\u{200C}مان"))
        #expect(result.normalizedText.contains("کار\u{200C}گر"))
        #expect(result.normalizedText.contains("ستاره\u{200C}گان"))
        #expect(result.normalizedText.contains("ای دوست!"))
    }

    @Test("Cleans duplicate ZWNJs and ZWNJs adjacent to spaces or punctuation")
    func zwnjCleanup() {
        let input = "\u{200C}می\u{200C}\u{200C}روم\u{200C} ، کتاب\u{200C} های\u{200C}."
        let result = normalizer.normalize(input, options: NormalizerOptions(
            normalizeCharacters: false,
            fixHalfSpace: true,
            fixPunctuation: false,
            digitConversion: .none
        ))

        #expect(result.normalizedText == "می\u{200C}روم ، کتاب\u{200C}های.")
    }

    @Test("Normalizes Persian punctuation, guillemets, and spacing without breaking English commas or decimals")
    func punctuationNormalization() {
        let input = "سلام ,دوست من ;چطوری ?\"خوبم\"!قیمت 3.14 است و React, Vue عالی است."
        let result = normalizer.normalize(input, options: NormalizerOptions(
            normalizeCharacters: false,
            fixHalfSpace: false,
            fixPunctuation: true,
            digitConversion: .none
        ))

        #expect(result.normalizedText == "سلام، دوست من؛ چطوری؟ «خوبم»! قیمت 3.14 است و React, Vue عالی است.")
        #expect(result.stats.punctuationFixes > 0)
    }

    @Test("Converts digits contextually while preserving URLs, emails, paths, code, versions, dates, and tech tokens")
    func contextAwareDigitConversion() {
        let input = "نسخه v2.4.1 در تاریخ 2026-12-15 برای 3 کاربر با مدل GPT-4o و `let x = 42` و https://example.com/v1/page?id=99 و ایمیل user99@domain.com و مسیر ~/Documents/file2.txt منتشر شد."
        let result = normalizer.normalize(input, options: NormalizerOptions(
            normalizeCharacters: true,
            fixHalfSpace: true,
            fixPunctuation: true,
            digitConversion: .toPersian
        ))

        #expect(result.normalizedText.contains("v2.4.1"))
        #expect(result.normalizedText.contains("2026-12-15"))
        #expect(result.normalizedText.contains("۳ کاربر"))
        #expect(result.normalizedText.contains("GPT-4o"))
        #expect(result.normalizedText.contains("`let x = 42`"))
        #expect(result.normalizedText.contains("https://example.com/v1/page?id=99"))
        #expect(result.normalizedText.contains("user99@domain.com"))
        #expect(result.normalizedText.contains("~/Documents/file2.txt"))
        #expect(result.stats.digitFixes == 1)
    }

    @Test("Supports converting Persian digits back to Latin digits in prose while keeping protected spans")
    func persianToLatinDigitConversion() {
        let input = "امروز ۲۵ نفر در ساعت ۱۴:۳۰ با نسخه v1.2 و `const n = 5` آمدند."
        let result = normalizer.normalize(input, options: NormalizerOptions(
            normalizeCharacters: false,
            fixHalfSpace: false,
            fixPunctuation: false,
            digitConversion: .toLatin
        ))

        #expect(result.normalizedText == "امروز 25 نفر در ساعت 14:30 با نسخه v1.2 و `const n = 5` آمدند.")
        #expect(result.stats.digitFixes == 6)
    }

    @Test("Respects individual rule toggles")
    func ruleTogglesWorkIndependently() {
        let input = "كتاب ها را مي خرم , 123"
        let disabledAll = normalizer.normalize(input, options: NormalizerOptions(
            normalizeCharacters: false,
            fixHalfSpace: false,
            fixPunctuation: false,
            digitConversion: .none
        ))
        #expect(disabledAll.normalizedText == input)
        #expect(disabledAll.stats.totalFixes == 0)

        let onlyChars = normalizer.normalize(input, options: NormalizerOptions(
            normalizeCharacters: true,
            fixHalfSpace: false,
            fixPunctuation: false,
            digitConversion: .none
        ))
        #expect(onlyChars.normalizedText == "کتاب ها را می خرم , 123")
        #expect(onlyChars.stats.charFixes == 2)
        #expect(onlyChars.stats.zwnjFixes == 0)
        #expect(onlyChars.stats.punctuationFixes == 0)
        #expect(onlyChars.stats.digitFixes == 0)
    }

    @Test("Is strictly idempotent across mixed Persian, English, URL, and code samples")
    func idempotencyAcrossSamples() {
        let samples = [
            "سلام ،من برنامه نویس هستم و كتاب هاي زيادي مي خوانم !",
            "آیا از SwiftUI و AppKit استفاده مي كنيد ? لطفاً به https://viramatn.ir/docs?v=1 سر بزنيد.",
            "در سال 1405 تعداد 2500 نسخه v2.0.1 از `ViraMatn` منتشر شد؛ قيمت 1,000 تومان است.",
            "\"اين يك متن آزمايشي است\" ؛ آيا درست كار مي كند ؟",
            "فایل در ~/Desktop/project/v2/test.swift قرار دارد و ایمیل dev123@example.org است.",
            "```swift\nlet a = 10\n// مي روم\n```\nاین کد به خوبی کار می کند.",
            "هم زمان در وب سایت رسمی، توسعه دهندگان نرم افزار به روزرسانی ها را بررسی می کنند."
        ]

        for sample in samples {
            let first = normalizer.normalize(sample)
            let second = normalizer.normalize(first.normalizedText)
            #expect(second.normalizedText == first.normalizedText)
            #expect(second.stats.totalFixes == 0)
        }
    }

    @Test("Normalizes large Persian text well under 50 ms")
    func performanceSanity() {
        let paragraph = "برنامه نویسان نرم افزار هم زمان در وب سایت کتاب های زیادی را می خوانند و نکات جدید را یاد می گیرند.\n"
        let largeInput = String(repeating: paragraph, count: 50) // ~5,200 chars

        let clock = ContinuousClock()
        var result: NormalizerResult?
        let elapsed = clock.measure {
            result = normalizer.normalize(largeInput)
        }

        #expect(result != nil)
        #expect(elapsed < .milliseconds(50))
    }

    @Test("Accurately detects Persian text for automatic badge and selection triggers")
    func detectsPersianScriptAccurately() {
        #expect(PersianNormalizer.containsPersian("سلام دنیا"))
        #expect(PersianNormalizer.containsPersian("استفاده از SwiftUI در مک"))
        #expect(!PersianNormalizer.containsPersian("Hello World 12345!"))
        #expect(!PersianNormalizer.containsPersian("https://github.com/viramatn/viramatn"))
    }

    @Test("Never glues unrelated words separated by space and stray ZWNJ (screenshot regression)")
    func screenshotStrayZwnjRegression() {
        let alreadyNormalized = "این محصول به دلیل کیفیت بسیار بالا و همچنین قیمت مناسب نسبت به سایر محصولات مشابه، توسط بسیاری از مشتریان انتخاب می‌شود."
        let cleanResult = normalizer.normalize(alreadyNormalized)
        #expect(cleanResult.normalizedText == alreadyNormalized)
        #expect(cleanResult.stats.totalFixes == 0)

        let brokenInput = "این محصول به دلیل کیفیت بسیار بالا و همچنین قیمت مناسب نسبت به سایر محصولات مشابه، توسط بسیاری از مشتریان انتخاب \u{200C}شود.می"
        let fixed = normalizer.normalize(brokenInput)
        #expect(fixed.normalizedText == "این محصول به دلیل کیفیت بسیار بالا و همچنین قیمت مناسب نسبت به سایر محصولات مشابه، توسط بسیاری از مشتریان انتخاب شود. می")
        #expect(!fixed.normalizedText.contains("انتخاب\u{200C}شود"))

        let variants = normalizer.normalize("انتخاب \u{200C}می‌شود. انتخاب\u{200C} می‌شود. سلام\u{200C} دنیا. من\u{200C} به\u{200C} خانه رفتم. می\u{200C} شود و می \u{200C}شود.")
        #expect(variants.normalizedText == "انتخاب می‌شود. انتخاب می‌شود. سلام دنیا. من به خانه رفتم. می‌شود و می‌شود.")
    }

    @Test("Normalizes می شد and می بود while avoiding false positives for May, music, and wine")
    func miShodAndFalsePositives() {
        let verbs = normalizer.normalize("انتخاب می شد و بهتر می بود و پیدا نمی شد و ممکن نمی بود.")
        #expect(verbs.normalizedText == "انتخاب می‌شد و بهتر می‌بود و پیدا نمی‌شد و ممکن نمی‌بود.")
        #expect(verbs.stats.zwnjFixes == 4)

        let falsePositives = normalizer.normalize("در ماه می میلادی هوا گرم می شود. روز جهانی کارگر در اول می برگزار می شود. دو ر می فا سل لا سی، نت می بمل و جام می نوشید.")
        #expect(falsePositives.normalizedText == "در ماه می میلادی هوا گرم می‌شود. روز جهانی کارگر در اول می برگزار می‌شود. دو ر می فا سل لا سی، نت می بمل و جام می نوشید.")
        #expect(falsePositives.stats.zwnjFixes == 2)
    }

    @Test("Handles این‌ها/آن‌ها, colloquial plurals, and guards against suffix and compound false positives")
    func suffixesCompoundsAndFalsePositives() {
        let plurals = normalizer.normalize("آن ها و این ها و آن های و این هاست و آن هاست و کتاب هامو و کار هاشو و دوست هاشون")
        #expect(plurals.normalizedText == "آن‌ها و این‌ها و آن‌های و این‌هاست و آن‌هاست و کتاب‌هامو و کار‌هاشو و دوست‌هاشون")

        let guarded = normalizer.normalize("سخن گر به جا باشد، دل گر تنگ شود، حفظ شان و منزلت، شهر ام القری، اینکه ای دوست، بلکه ای عزیز، ده ای کوچک و مه ای غلیظ، کار گر و تحلیل گر")
        #expect(guarded.normalizedText == "سخن گر به جا باشد، دل گر تنگ شود، حفظ شان و منزلت، شهر ام القری، اینکه ای دوست، بلکه ای عزیز، ده‌ای کوچک و مه‌ای غلیظ، کار‌گر و تحلیل‌گر")

        let compounds = normalizer.normalize("جلسه به روز دوشنبه موکول شد و به روز اول برگشتیم، اما سیستم به روز است و به روز رسانی انجام شد. سخت افزارها، وب سایتها، پیش فرض، ثبت نام، تصمیم گیری و بهینه سازی.")
        #expect(compounds.normalizedText == "جلسه به روز دوشنبه موکول شد و به روز اول برگشتیم، اما سیستم به‌روز است و به‌روزرسانی انجام شد. سخت‌افزارها، وب‌سایتها، پیش‌فرض، ثبت‌نام، تصمیم‌گیری و بهینه‌سازی.")
    }

    @Test("Preserves filenames, domains, ports, model tags, C++ operators, checkboxes, and English quotes")
    func technicalTextAndMarkdownPreservation() {
        let tech = normalizer.normalize("من از Next.js و Vue.js استفاده می کنم، فایل README.md و PersianNormalizer.swift در دامنه viramatn.ir روی localhost:3000 و 127.0.0.1:11434 با مدل qwen2.5:7b و std::vector و GPT-4o.استفاده شد.")
        #expect(tech.normalizedText == "من از Next.js و Vue.js استفاده می‌کنم، فایل README.md و PersianNormalizer.swift در دامنه viramatn.ir روی localhost:3000 و 127.0.0.1:11434 با مدل qwen2.5:7b و std::vector و GPT-4o. استفاده شد.")

        let quotesAndBoxes = normalizer.normalize("جمله \"How are you?\" یعنی حالت چطور است? او گفت “نسخه v2.4.1 آماده است” و گفت«سلام»و رفت. سلام…خوبی؟ کتاب [ متن ] و - [ ] کار اول")
        #expect(quotesAndBoxes.normalizedText == "جمله \"How are you?\" یعنی حالت چطور است؟ او گفت «نسخه v2.4.1 آماده است» و گفت «سلام» و رفت. سلام… خوبی؟ کتاب [متن] و - [ ] کار اول")

        let englishWithPersianCodeComment = normalizer.normalize("Hello, world? How are you?\n```swift\n// سلام\n```")
        #expect(englishWithPersianCodeComment.normalizedText == "Hello, world? How are you?\n```swift\n// سلام\n```")
        #expect(englishWithPersianCodeComment.stats.totalFixes == 0)
    }

    @Test("Normalizes NBSP, decomposed Alef+Maddah, Latin-ZWNJ hybrids, and protected-span boundaries")
    func nbspDecomposedAlefAndProtectedBoundaries() {
        let input = "می\u{00A0}شود و کتاب\u{00A0}ها و سلام\u{00A0}، دنیا؛ ا\u{0653}مدم، React\u{200C}ها و API\u{200C}های جدید، hello\u{200C}world، لینک:https://viramatn.ir  است و ( https://viramatn.ir )."
        let first = normalizer.normalize(input)
        #expect(first.normalizedText == "می‌شود و کتاب‌ها و سلام، دنیا؛ آمدم، React\u{200C}ها و API\u{200C}های جدید، helloworld، لینک: https://viramatn.ir است و (https://viramatn.ir).")

        let second = normalizer.normalize(first.normalizedText)
        #expect(second.normalizedText == first.normalizedText)
        #expect(second.stats.totalFixes == 0)
    }
}
