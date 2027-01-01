import Foundation
import Testing
@testable import ViraMatnCore

@Suite("Editing session")
@MainActor
struct SessionTests {
    private let provider = ManualLLMProvider()
    private let defaults = freshDefaults()
    private let source = "من می روم به خانه ."
    private let cleaned = "من می‌روم به خانه."

    private func makeSession(key: String? = "test-key") -> SessionViewModel {
        SessionViewModel(
            settings: AppSettings(defaults: defaults),
            keychain: StubKeychain(key: key),
            llmProvider: provider,
            usageTracker: UsageTracker(defaults: defaults),
            editHistory: EditHistoryStore(),
            recentPrompts: RecentPromptsStore(defaults: defaults)
        )
    }

    /// Lets background tasks run until the condition holds, for at most two seconds.
    private func wait(_ condition: () -> Bool) async {
        for _ in 0..<400 where !condition() { try? await Task.sleep(for: .milliseconds(5)) }
        #expect(condition())
    }

    @Test("Partial text is shown but can never be applied")
    func previewIsNotApplied() async {
        let session = makeSession()
        var applied: [String] = []
        session.onReplaceInPlace = { applied.append($0) }
        session.onCopyToClipboard = { applied.append($0) }
        session.startSession(capturedText: source)
        await wait { provider.requests.count == 1 }
        provider.stream(0).yield(.textDelta("به خانه"))
        await wait { session.displayText == "به خانه" }

        session.acceptAndReplace()
        session.copyActiveResult()
        #expect(applied.isEmpty)
        #expect(session.refinedText == cleaned)
    }

    @Test("Stop returns to the offline text and counts the tokens spent")
    func stopReverts() async {
        let session = makeSession()
        session.startSession(capturedText: source)
        await wait { provider.requests.count == 1 }
        provider.stream(0).yield(.textDelta("به خانه"))
        await wait { session.displayText == "به خانه" }
        session.cancelStreaming()
        #expect(session.displayText == cleaned)
        #expect(session.canApplyResult && !session.usedAI)
        await wait { session.usageTracker.snapshot.cloudTotalTokens > 0 }
    }

    @Test("A cut-off answer is dropped, not cached, and Retry asks again")
    func cutOffAnswer() async {
        let session = makeSession()
        session.startSession(capturedText: source)
        await wait { provider.requests.count == 1 }
        provider.stream(0).yield(.textDelta("به"))
        provider.stream(0).finish(throwing: LLMError.incompleteResponse)
        await wait { session.errorMessage != nil }
        #expect(session.displayText == cleaned)
        #expect(!session.errorNeedsSettings)
        session.regenerate()
        await wait { provider.requests.count == 2 }
        let limits = provider.configs.compactMap(\.maxOutputTokens)
        #expect(limits == [256, 2048])
    }

    @Test("New answer and Retry stop at the daily budget; only Continue anyway passes it")
    func budgetIsRespected() async {
        let session = makeSession()
        session.startSession(capturedText: source, allowAI: false)
        session.submitCustomInstruction("نامهٔ کامل بنویس")
        await wait { provider.requests.count == 1 }
        #expect(provider.configs[0].maxOutputTokens == 1024)
        provider.stream(0).yield(.textDelta("نامه"))
        provider.stream(0).yield(.usage(TokenUsage(promptTokens: 60_000, completionTokens: 40_000)))
        provider.stream(0).finish()
        await wait { session.usedAI }

        session.regenerate()
        #expect(session.isBudgetPausedBannerVisible && !session.isStreaming)
        #expect(provider.requests.count == 1)

        session.continuePastBudget()
        await wait { provider.requests.count == 2 }
        #expect(provider.requests[1] == provider.requests[0])
        #expect(!session.isBudgetPausedBannerVisible)
    }

    @Test("Switching to a backup model mid-answer counts both models")
    func failoverCountsBothModels() async {
        let session = makeSession()
        session.settings.fallbackModels = [FallbackModelEntry(provider: .groq, model: "backup", isEnabled: true)]
        session.startSession(capturedText: source)
        await wait { provider.requests.count == 1 }
        provider.stream(0).yield(.textDelta("به خانه"))
        provider.stream(0).finish(throwing: LLMError.networkError("lost"))
        await wait { provider.requests.count == 2 }
        provider.stream(1).yield(.textDelta("به خانه می‌روم."))
        provider.stream(1).yield(.usage(TokenUsage(promptTokens: 10, completionTokens: 5)))
        provider.stream(1).finish()
        await wait { session.usedAI }
        #expect(session.usageTracker.snapshot.cloudRequestCount == 2)
        #expect(session.usageTracker.snapshot.cloudTotalTokens > 15)
    }

    @Test("A lost number is named, and editing it back clears the message")
    func lostFactIsReported() async {
        let session = makeSession()
        session.startSession(capturedText: "جلسه ساعت 10 است")
        await wait { provider.requests.count == 1 }
        provider.stream(0).yield(.textDelta("جلسه صبح است."))
        provider.stream(0).finish()
        await wait { session.usedAI }
        #expect(session.missingFacts == ["۱۰"])
        session.updateScratchpadText("جلسه ساعت ۱۰ صبح است.")
        #expect(session.missingFacts.isEmpty)
        session.submitCustomInstruction("بدون ساعت بنویس")
        await wait { provider.requests.count == 2 }
        provider.stream(1).yield(.textDelta("جلسه صبح است."))
        provider.stream(1).finish()
        await wait { !session.isStreaming }
        #expect(session.missingFacts.isEmpty)
    }

    @Test("A cut-off answer is not sent to a backup model with the same limit")
    func cutOffDoesNotFailOver() async {
        let session = makeSession()
        session.settings.fallbackModels = [FallbackModelEntry(provider: .groq, model: "backup", isEnabled: true)]
        session.startSession(capturedText: source)
        await wait { provider.requests.count == 1 }
        provider.stream(0).yield(.textDelta("به"))
        provider.stream(0).finish(throwing: LLMError.incompleteResponse)
        await wait { session.errorMessage != nil }
        #expect(provider.requests.count == 1)
    }

    @Test("A finished answer is applied and the same text is free the next time")
    func finishedAnswerIsCached() async {
        let session = makeSession()
        session.startSession(capturedText: source)
        await wait { provider.requests.count == 1 }
        provider.stream(0).yield(.textDelta("به خانه می‌روم."))
        provider.stream(0).finish()
        await wait { session.usedAI }
        #expect(session.activeResultText == "به خانه می‌روم.")

        session.startSession(capturedText: source, allowAI: false)
        #expect(session.servedFromCache && session.activeResultText == "به خانه می‌روم.")
        #expect(provider.requests.count == 1)
    }

    @Test("An old request cannot change a newer session")
    func staleRequest() async {
        let session = makeSession()
        session.startSession(capturedText: source)
        await wait { provider.requests.count == 1 }
        session.startSession(capturedText: "سلام دنیا")
        await wait { provider.requests.count == 2 }
        provider.stream(0).yield(.textDelta("پاسخ قدیمی"))
        provider.stream(0).finish()
        provider.stream(1).yield(.textDelta("سلام، دنیا"))
        await wait { session.displayText == "سلام، دنیا" }
        #expect(session.isStreaming)
        provider.stream(1).finish()
        await wait { session.usedAI }
        #expect(session.activeResultText == "سلام، دنیا")
    }

    @Test("A card that opened by itself spends nothing until asked")
    func noUnrequestedAI() async {
        let session = makeSession()
        session.startSession(capturedText: source, allowAI: false)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(provider.requests.isEmpty && session.awaitingManualAI)
        #expect(session.activeResultText == cleaned)
    }

    @Test("Quick tone changes send one request")
    func toneChangesAreDebounced() async {
        let session = makeSession()
        session.startSession(capturedText: source, allowAI: false)
        session.selectTone(.friendly)
        session.selectTone(.administrative)
        session.selectTone(.colloquial)
        await wait { !provider.requests.isEmpty }
        try? await Task.sleep(for: .milliseconds(400))
        #expect(provider.requests.map(\.tone) == [.colloquial])
    }

    @Test("Offline only stays on when a style is chosen")
    func offlineOnlyIsKept() async {
        let session = makeSession()
        session.settings.normalizeOnlyMode = true
        session.startSession(capturedText: source)
        session.selectTone(.friendly)
        session.toggleModifier(.shorter)
        session.submitCustomInstruction("خلاصه کن")
        session.regenerate()
        try? await Task.sleep(for: .milliseconds(400))
        #expect(provider.requests.isEmpty && session.settings.normalizeOnlyMode)
    }

    @Test("A fresh answer repeats the custom instruction on the text it was given")
    func regenerateKeepsInstruction() async {
        let session = makeSession()
        session.startSession(capturedText: source, allowAI: false)
        session.submitCustomInstruction("خلاصه کن")
        await wait { provider.requests.count == 1 }
        provider.stream(0).yield(.textDelta("رفتم"))
        provider.stream(0).finish()
        await wait { session.usedAI }
        session.regenerate()
        await wait { provider.requests.count == 2 }
        #expect(provider.requests[1].customInstruction == "خلاصه کن")
        #expect(provider.requests[1].text == cleaned)
    }

    @Test("Missing key points to Settings and keeps the offline result")
    func missingKey() {
        let session = makeSession(key: nil)
        session.startSession(capturedText: source)
        session.runAIRefinement()
        #expect(session.errorNeedsSettings && session.activeResultText == cleaned)
    }
}

@Suite("Saved settings")
@MainActor
struct SettingsMigrationTests {
    @Test("Retired models move on; custom names and servers are untouched")
    func retiredModels() {
        let defaults = freshDefaults()
        let first = AppSettings(defaults: defaults)
        first.setModel("llama-3.3-70b-versatile", for: .groq)
        first.setModel("my-own-model", for: .openRouter)
        first.customBaseURL = "https://ai.example.com/v1"
        first.setModel("gpt-4.1-mini", for: .custom)

        let reloaded = AppSettings(defaults: defaults)
        #expect(reloaded.model(for: .groq) == "openai/gpt-oss-120b")
        #expect(reloaded.model(for: .openRouter) == "my-own-model")
        #expect(reloaded.model(for: .custom) == "gpt-4.1-mini")
        #expect(AppSettings(defaults: defaults).model(for: .groq) == "openai/gpt-oss-120b")
    }

    @Test("Every listed model is current")
    func listedModelsAreCurrent() {
        for provider in LLMProviderKind.allCases {
            let retired = Set(provider.metadata.retiredModels.keys)
            #expect(retired.isDisjoint(with: provider.metadata.recommendedModels))
            #expect(retired.isDisjoint(with: provider.metadata.retiredModels.values))
        }
    }

    @Test("Selection shows a button unless the user chose otherwise")
    func selectionBehavior() {
        let defaults = freshDefaults()
        #expect(AppSettings(defaults: defaults).selectionBehavior == .button)
        defaults.set(true, forKey: "viramatn.autoOpenOnPersianSelection")
        #expect(AppSettings(defaults: defaults).selectionBehavior == .openCard)
        AppSettings(defaults: defaults).selectionBehavior = .nothing
        #expect(AppSettings(defaults: defaults).selectionBehavior == .nothing)
    }
}
