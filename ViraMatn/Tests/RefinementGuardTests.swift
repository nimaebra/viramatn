import Testing
@testable import ViraMatnCore

@Suite("RefinementGuard & OutputCleaner Tests")
struct RefinementGuardTests {
    @Test("Accepts genuine proofreading edits with punctuation, ZWNJ, and spelling fixes")
    func acceptsProofreadFixes() {
        #expect(RefinementGuard.isAcceptableProofread(original: "سلام خوبی", revised: "سلام، خوبی؟"))
        #expect(RefinementGuard.isAcceptableProofread(
            original: "دیروز رفتم مدرسه ولی کتاب هامو جا گذاشتم",
            revised: "دیروز رفتم مدرسه ولی کتاب‌هامو جا گذاشتم."
        ))
        #expect(RefinementGuard.isAcceptableProofread(
            original: "ايا اين مسعله حل شد",
            revised: "آیا این مسئله حل شد؟"
        ))
        #expect(RefinementGuard.isAcceptableProofread(original: "", revised: ""))
    }

    @Test("Rejects rewrites that alter sentence structure or add phrases in proofread mode")
    func rejectsRewrites() {
        #expect(!RefinementGuard.isAcceptableProofread(
            original: "سلام خوبی",
            revised: "سلام، حال شما چطور است؟"
        ))
        #expect(!RefinementGuard.isAcceptableProofread(
            original: "ممنون",
            revised: "از لطف و همراهی شما بسیار سپاسگزارم"
        ))
    }

    @Test("LLMOutputCleaner strips wrapper tags, partial streaming tags, and preambles")
    func outputCleanerStripsTagsAndPreambles() {
        #expect(LLMOutputCleaner.clean("<text>\nسلام، خوبی؟\n</text>") == "سلام، خوبی؟")
        #expect(LLMOutputCleaner.clean("<te") == "")
        #expect(LLMOutputCleaner.clean("سلام، خوبی؟\n</te") == "سلام، خوبی؟")
        #expect(LLMOutputCleaner.clean("متن ویرایش‌شده:\nسلام، خوبی؟") == "سلام، خوبی؟")
        #expect(LLMOutputCleaner.clean("سلام") == "سلام")
    }
}
