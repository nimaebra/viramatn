import Foundation

/// Finds facts that a rewrite lost: numbers, links, email addresses and names in Latin script.
/// It runs on the device and uses no tokens. Keep it in step with `packages/core/src/facts.ts`.
public enum FactGuard {
    /// Words that may stand in for a number, such as «سه» or «سوم» for 3.
    private static let numberWords: [Int: [String]] = [
        0: ["صفر", "zero"], 1: ["یک", "یه", "یکی", "اول", "یکم", "one", "first"],
        2: ["دو", "دوم", "two", "second"], 3: ["سه", "سوم", "three", "third"],
        4: ["چهار", "چهارم", "four"], 5: ["پنج", "پنجم", "five"], 6: ["شش", "ششم", "شیش", "six"],
        7: ["هفت", "هفتم", "seven"], 8: ["هشت", "هشتم", "eight"], 9: ["نه", "نهم", "nine"],
        10: ["ده", "دهم", "ten"], 11: ["یازده", "یازدهم", "eleven"], 12: ["دوازده", "دوازدهم", "twelve"],
        13: ["سیزده", "سیزدهم"], 14: ["چهارده", "چهاردهم"], 15: ["پانزده", "پانزدهم", "پونزده"],
        16: ["شانزده", "شانزدهم", "شونزده"], 17: ["هفده", "هفدهم"], 18: ["هجده", "هجدهم"],
        19: ["نوزده", "نوزدهم"], 20: ["بیست", "بیستم", "twenty"], 30: ["سی", "thirty"],
        40: ["چهل", "forty"], 50: ["پنجاه", "fifty"], 60: ["شصت", "sixty"], 70: ["هفتاد", "seventy"],
        80: ["هشتاد", "eighty"], 90: ["نود", "ninety"], 100: ["صد", "hundred"], 1000: ["هزار", "thousand"]
    ]
    private static let units: [(value: Int, word: String)] = [
        (1_000, "هزار"), (1_000_000, "میلیون"), (1_000_000_000, "میلیارد")
    ]

    private static let link = #"(?:https?://|www\.)[^\s<>"«»،؛؟]+"#
    private static let email = #"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"#
    private static let latinWord = #"[A-Za-z][A-Za-z0-9]*(?:[-._][A-Za-z0-9]+)*[+#]*"#
    private static let number = #"[0-9]{1,3}(?:[,٬][0-9]{3})+(?![0-9])|[0-9]+"#

    /// The facts of `original` that `revised` no longer has, written as they were in `original`.
    public static func missingFacts(original: String, revised: String) -> [String] {
        let source = original as NSString
        var rest = foldDigits(original)
        let target = foldDigits(revised)
        let targetLower = target.lowercased()
        var missing: [String] = []
        func report(_ range: NSRange) {
            let fact = source.substring(with: range)
            if !missing.contains(fact) { missing.append(fact) }
        }
        /// Each kind is removed once checked, so a digit inside a link is not checked again.
        func take(_ pattern: String, _ isKept: (String, NSRange) -> Bool) {
            for var range in matches(pattern, in: rest) {
                let text = (rest as NSString).substring(with: range)
                let trimmed = pattern == link ? trimEnd(text) : text
                range.length = (trimmed as NSString).length
                if !isKept(trimmed, range) { report(range) }
                rest = (rest as NSString).replacingCharacters(in: range, with: String(repeating: " ", count: range.length))
            }
        }

        take(link) { text, _ in targetLower.contains(bareLink(text)) }
        take(email) { text, _ in targetLower.contains(text.lowercased()) }

        // In a text that is not Persian, ordinary Latin words are expected to change.
        let checksNames = isMostlyPersian(original)
        let targetNames = Set(matches(latinWord, in: target).map { compact((target as NSString).substring(with: $0)) })
        let targetCompact = compact(target)
        take(latinWord) { text, _ in
            guard checksNames, isName(text) else { return true }
            let name = compact(text)
            return targetNames.contains(name) || (name.count >= 4 && targetCompact.contains(name))
        }

        let numbers = Set(matches(number, in: target).map { canonical((target as NSString).substring(with: $0)) })
        let words = Set(targetLower.components(separatedBy: CharacterSet.letters.inverted))
        func appears(_ value: String) -> Bool {
            if numbers.contains(value) { return true }
            let names = Int(value).flatMap { numberWords[$0] } ?? []
            return names.contains(where: words.contains)
        }
        take(number) { text, range in
            let value = canonical(text)
            if appears(value) { return true }
            guard let amount = Int(value) else { return false }
            let following = (rest as NSString).substring(from: range.location + range.length)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return units.contains { unit in
                let (product, overflows) = amount.multipliedReportingOverflow(by: unit.value)
                if !overflows, following.hasPrefix(unit.word), numbers.contains(String(product)) { return true }
                return amount > 0 && amount % unit.value == 0 && words.contains(unit.word)
                    && appears(String(amount / unit.value))
            }
        }
        return missing
    }

    private static func matches(_ pattern: String, in text: String) -> [NSRange] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        return regex.matches(in: text, range: NSRange(location: 0, length: (text as NSString).length)).map(\.range)
    }

    /// Writes Persian and Arabic digits as ASCII. The length stays the same.
    private static func foldDigits(_ text: String) -> String {
        var result = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0x06F0...0x06F9: result.append(UnicodeScalar(scalar.value - 0x06F0 + 48)!)
            case 0x0660...0x0669: result.append(UnicodeScalar(scalar.value - 0x0660 + 48)!)
            default: result.append(scalar)
            }
        }
        return String(result)
    }

    private static func canonical(_ number: String) -> String {
        let digits = number.filter { $0 != "," && $0 != "٬" }.drop { $0 == "0" }
        return digits.isEmpty ? "0" : String(digits)
    }

    private static func trimEnd(_ link: String) -> String {
        var link = link
        while let last = link.last, ".,;:!?)]}'".contains(last) { link.removeLast() }
        return link
    }

    private static func bareLink(_ link: String) -> String {
        var bare = link.lowercased()
        for prefix in ["https://", "http://", "www."] where bare.hasPrefix(prefix) {
            bare.removeFirst(prefix.count)
        }
        while bare.hasSuffix("/") { bare.removeLast() }
        return bare
    }

    private static func compact(_ text: String) -> String {
        text.lowercased().filter { ($0.isASCII && ($0.isLetter || $0.isNumber)) || $0 == "+" || $0 == "#" }
    }

    /// A capital letter, digit or symbol sets a name such as SwiftUI or C# apart from an ordinary word.
    private static func isName(_ word: String) -> Bool {
        word.count >= 2 && word.lowercased() != "ok"
            && word.contains { $0.isUppercase || $0.isNumber || $0 == "+" || $0 == "#" }
    }

    private static func isMostlyPersian(_ text: String) -> Bool {
        var persian = 0
        var latin = 0
        for scalar in text.unicodeScalars where scalar.properties.isAlphabetic {
            if scalar.isASCII { latin += 1 } else if (0x0600...0x06FF).contains(scalar.value) { persian += 1 }
        }
        return persian > 0 && persian * 2 >= latin
    }
}
