import Testing
@testable import ViraMatnCore

@Suite("Persian text capture")
struct TextCapturePolicyTests {
    @Test("Only Slack opts into a second reading")
    func appScope() {
        #expect(TextCapturePolicy.prefersEditorOrder(bundleIdentifier: "com.tinyspeck.SlackMacGap"))
        for id in ["ru.keepcoder.Telegram", "org.telegram.desktop", "com.google.antigravity",
                   "com.google.antigravity-ide", "com.apple.TextEdit", nil] {
            #expect(!TextCapturePolicy.prefersEditorOrder(bundleIdentifier: id))
        }
    }

    @Test("Slack range order survives local normalization and diff reconstruction")
    func preservesEditorOrder() {
        let direct = "فردا من امروز به خانه مي روم.\n🙂 من به Slack سر می‌زنم."
        let editor = "من امروز به خانه مي روم.\n🙂 من فردا به Slack سر می‌زنم."
        let captured = TextCapturePolicy.reconcile(direct: direct, editor: editor)
        #expect(captured == editor)
        let normalized = PersianNormalizer().normalize(captured).normalizedText
        #expect(normalized == "من امروز به خانه می‌روم.\n🙂 من فردا به Slack سر می‌زنم.")
        let diff = TextDiff.diff(original: captured, revised: normalized)
        #expect(diff.filter { $0.operation != .delete }.map(\.text).joined() == normalized)
        #expect(diff.filter { $0.operation != .insert }.map(\.text).joined() == editor)
    }

    @Test("Slack can rotate a sentence at the half-space inside بررسی‌های")
    func slackMonthlyReport() {
        let start = "لطفا فایل گزارش ماهانه را تا پایان وقت اداری امروز برای بنده ارسال نمایید تا بررسی"
        let end = "های لازم انجام شود."
        let editor = start + "‌" + end
        for direct in [end + start, end + start + "‌", "‌" + end + start, end + " " + start] {
            let captured = TextCapturePolicy.reconcile(direct: direct, editor: editor)
            #expect(captured == editor)
            let normalized = PersianNormalizer().normalize(captured).normalizedText
            #expect(normalized.hasPrefix("لطفا فایل گزارش ماهانه"))
            #expect(normalized.hasSuffix("بررسی‌های لازم انجام شود."))
        }
        #expect(TextCapturePolicy.reconcile(direct: end + start, editor: start) == end + start)
    }

    @Test("A word displaced across punctuation can return to the end of its sentence")
    func punctuation() {
        let editor = "سلام. من اینجا هستم."
        #expect(TextCapturePolicy.reconcile(direct: "هستم سلام. من اینجا.", editor: editor) == editor)
    }

    @Test("Missing, stale, partial or whitespace-only differences preserve the original")
    func fallback() {
        let direct = "من من\nفردا"
        for other in [nil, "", "من فردا", "فردا فردا من", "من امروز من", "من من فردا", direct] {
            #expect(TextCapturePolicy.reconcile(direct: direct, editor: other) == direct)
        }
    }
}
