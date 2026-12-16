import Testing
@testable import ViraMatnCore

@Suite("TextDiff & BiDi Tests")
struct TextDiffTests {
    @Test("Identical text produces a single equal segment")
    func identicalText() {
        let text = "سلام دنیا، برنامه‌نویسی با SwiftUI"
        let segments = TextDiff.diff(original: text, revised: text)
        #expect(segments.count == 1)
        #expect(segments.first?.operation == .equal)
        #expect(segments.first?.text == text)
    }

    @Test("Handles empty original and empty revised strings")
    func emptyInputs() {
        #expect(TextDiff.diff(original: "", revised: "").isEmpty)

        let inserted = TextDiff.diff(original: "", revised: "متن جدید")
        #expect(inserted.count == 1)
        #expect(inserted.first?.operation == .insert)
        #expect(inserted.first?.text == "متن جدید")

        let deleted = TextDiff.diff(original: "متن قدیمی", revised: "")
        #expect(deleted.count == 1)
        #expect(deleted.first?.operation == .delete)
        #expect(deleted.first?.text == "متن قدیمی")
    }

    @Test("Losslessly reconstructs original and revised mixed Persian + English + ZWNJ text")
    func losslessRoundTripMixedBiDi() {
        let original = "من از React برای برنامه نویسی وب سایت استفاده می کنم و باگ ها را در https://example.com/v1 ثبت می کنم."
        let revised = "من از SwiftUI برای برنامه‌نویسی وب‌سایت استفاده می‌کنم و خطاها را در https://example.com/v2 ثبت می‌کنم."

        let segments = TextDiff.diff(original: original, revised: revised)

        let reconstructedOriginal = segments
            .filter { $0.operation != .insert }
            .map(\.text)
            .joined()
        let reconstructedRevised = segments
            .filter { $0.operation != .delete }
            .map(\.text)
            .joined()

        #expect(reconstructedOriginal == original)
        #expect(reconstructedRevised == revised)

        #expect(segments.contains { $0.operation == .delete && $0.text.contains("React") })
        #expect(segments.contains { $0.operation == .insert && $0.text.contains("SwiftUI") })
        #expect(segments.contains { $0.operation == .equal && $0.text.contains("من از ") })
    }

    @Test("Tokenizes Persian words with ZWNJ as a single word token")
    func keepsZWNJInsideWordToken() {
        let tokens = TextDiff.tokenize("برنامه‌نویسی مدرن")
        #expect(tokens == ["برنامه\u{200C}نویسی", " ", "مدرن"])
    }

    @Test("BiDiFormatter wraps embedded English phrases, URLs, and emails in LRI/PDI isolates")
    func bidiIsolation() {
        let input = "لطفاً با SwiftUI + AppKit یا از طریق https://viramatn.ir و mail@viramatn.ir بررسی کنید."
        let formatted = BiDiFormatter.isolateEmbeddedLTR(input)

        #expect(formatted.contains("\u{2066}SwiftUI\u{2069}") || formatted.contains("\u{2066}SwiftUI + AppKit\u{2069}"))
        #expect(formatted.contains("\u{2066}https://viramatn.ir\u{2069}"))
        #expect(formatted.contains("\u{2066}mail@viramatn.ir\u{2069}"))
        #expect(formatted.contains("لطفاً"))
        #expect(formatted.contains("بررسی کنید."))
    }
}
