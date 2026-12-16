import Foundation
import Testing
@testable import ViraMatnCore

private struct InMemoryKeychain: APIKeyStoring, @unchecked Sendable {
    var keys: [LLMProviderKind: String]

    func saveAPIKey(_ key: String, for provider: LLMProviderKind) throws {}
    func loadAPIKey(for provider: LLMProviderKind) -> String? { keys[provider] }
    func deleteAPIKey(for provider: LLMProviderKind) throws {}
    func hasAPIKey(for provider: LLMProviderKind) -> Bool {
        guard let v = keys[provider] else { return false }
        return !v.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

private final class MockLLMProvider: LLMProvider, @unchecked Sendable {
    enum Behavior {
        case succeed(chunks: [String], usage: TokenUsage? = nil)
        case fail(LLMError)
        case stallThenSucceed(delaySeconds: TimeInterval, chunks: [String])
    }

    private let lock = NSLock()
    private let behaviorsByModel: [String: Behavior]
    private(set) var calledModels: [String] = []

    init(behaviorsByModel: [String: Behavior]) {
        self.behaviorsByModel = behaviorsByModel
    }

    func streamRefinement(
        request: RefinementRequest,
        systemPrompt: String,
        config: LLMConfiguration,
        apiKey: String?
    ) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            continuation.finish()
        }
    }

    func streamRefinementEvents(
        request: RefinementRequest,
        systemPrompt: String,
        config: LLMConfiguration,
        apiKey: String?
    ) -> AsyncThrowingStream<LLMStreamEvent, Error> {
        lock.withLock {
            calledModels.append(config.model)
        }
        let behavior = behaviorsByModel[config.model] ?? .fail(.modelNotFound(config.model))

        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    switch behavior {
                    case .succeed(let chunks, let usage):
                        for chunk in chunks {
                            try Task.checkCancellation()
                            continuation.yield(.textDelta(chunk))
                        }
                        if let usage {
                            continuation.yield(.usage(usage))
                        }
                        continuation.finish()
                    case .fail(let error):
                        throw error
                    case .stallThenSucceed(let delaySeconds, let chunks):
                        try await Task.sleep(nanoseconds: UInt64(delaySeconds * 1_000_000_000))
                        for chunk in chunks {
                            try Task.checkCancellation()
                            continuation.yield(.textDelta(chunk))
                        }
                        continuation.finish()
                    }
                } catch is CancellationError {
                    continuation.finish(throwing: LLMError.cancelled)
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    func testConnection(config: LLMConfiguration, apiKey: String?) async throws -> String { "OK" }
    func fetchOllamaModels(baseURL: String) async throws -> [String] { [] }
}

@Suite("API Guardrails & Fallback Tests")
struct APIGuardrailsTests {

    @Test("TokenEstimator differentiates Persian and Latin density and clamps max output tokens")
    func tokenEstimatorAccuracyAndClamping() {
        let persian = "سلام، من در حال نوشتن یک متن فارسی هستم."
        let latin = "Hello world this is a short English sentence."
        let empty = ""

        #expect(TokenEstimator.estimateTokens(for: empty) == 0)
        #expect(TokenEstimator.estimateTokens(for: persian) > TokenEstimator.estimateTokens(for: latin))

        let shortMax = TokenEstimator.recommendedMaxOutputTokens(forInput: "سلام", ceiling: 2048)
        #expect(shortMax == 256)

        let longInput = String(repeating: "سلام دوست عزیز ", count: 200)
        let clampedMax = TokenEstimator.recommendedMaxOutputTokens(forInput: longInput, ceiling: 1024)
        #expect(clampedMax == 1024)
    }

    @Test("ResponseCache supports hit, style differentiation, TTL expiration, and LRU eviction")
    @MainActor
    func responseCacheBehavior() {
        let cache = ResponseCache(maxEntries: 2, ttlSeconds: 60)
        let req1 = RefinementRequest(text: "متن اول", tone: .formal, pronoun: .politeYou, taarof: .balanced)
        let req2 = RefinementRequest(text: "متن اول", tone: .colloquial, pronoun: .politeYou, taarof: .balanced)
        let req3 = RefinementRequest(text: "متن سوم", tone: .formal, pronoun: .politeYou, taarof: .balanced)

        let k1 = RefinementCacheKey(request: req1, primaryProvider: .gemini, primaryModel: "m1")
        let k2 = RefinementCacheKey(request: req2, primaryProvider: .gemini, primaryModel: "m1")
        let k3 = RefinementCacheKey(request: req3, primaryProvider: .gemini, primaryModel: "m1")

        let t0 = Date(timeIntervalSince1970: 1000)
        cache.set(CachedRefinement(text: "خروجی ۱", modelUsed: "m1", providerUsed: .gemini, usedFallback: false, timestamp: t0), for: k1)
        cache.set(CachedRefinement(text: "خروجی ۲", modelUsed: "m1", providerUsed: .gemini, usedFallback: false, timestamp: t0), for: k2)

        // Access k1 so k2 becomes least recently used
        #expect(cache.get(for: k1, now: t0.addingTimeInterval(10))?.text == "خروجی ۱")

        // Insert k3 -> evicts k2
        cache.set(CachedRefinement(text: "خروجی ۳", modelUsed: "m1", providerUsed: .gemini, usedFallback: false, timestamp: t0), for: k3)
        #expect(cache.get(for: k2, now: t0.addingTimeInterval(10)) == nil)
        #expect(cache.get(for: k1, now: t0.addingTimeInterval(10))?.text == "خروجی ۱")

        // Expired after TTL
        #expect(cache.get(for: k1, now: t0.addingTimeInterval(120)) == nil)
    }

    @Test("RequestGuard enforces input cap, loop detection, rate limit, and soft budget")
    @MainActor
    func requestGuardRules() {
        let guardObj = RequestGuard()
        let t0 = Date(timeIntervalSince1970: 10_000)

        let tooLong = guardObj.evaluate(
            inputText: String(repeating: "ا", count: 500),
            signature: "s1",
            isAutomatic: true,
            maxInputCharacters: 100,
            maxRequestsPerMinute: 10,
            dailyCloudTokensUsed: 0,
            dailyTokenBudget: 1000,
            bypassBudget: false,
            hasLocalFallback: false,
            now: t0
        )
        #expect(tooLong == .blockedInputTooLong(actual: 500, limit: 100))

        // Record two automatic requests with same signature -> 3rd within 15s blocked as loop
        guardObj.recordDispatched(signature: "same", isAutomatic: true, now: t0)
        guardObj.recordDispatched(signature: "same", isAutomatic: true, now: t0.addingTimeInterval(2))
        let loopBlocked = guardObj.evaluate(
            inputText: "سلام",
            signature: "same",
            isAutomatic: true,
            maxInputCharacters: 4000,
            maxRequestsPerMinute: 12,
            dailyCloudTokensUsed: 0,
            dailyTokenBudget: 1000,
            bypassBudget: false,
            hasLocalFallback: false,
            now: t0.addingTimeInterval(4)
        )
        #expect(loopBlocked == .blockedLoopDetected)

        // Manual regenerate with same signature is allowed
        let manualAllowed = guardObj.evaluate(
            inputText: "سلام",
            signature: "same",
            isAutomatic: false,
            maxInputCharacters: 4000,
            maxRequestsPerMinute: 12,
            dailyCloudTokensUsed: 0,
            dailyTokenBudget: 1000,
            bypassBudget: false,
            hasLocalFallback: false,
            now: t0.addingTimeInterval(4)
        )
        #expect(manualAllowed == .allowed)

        // Soft budget reached
        let budgetHit = guardObj.evaluate(
            inputText: "سلام",
            signature: "other",
            isAutomatic: false,
            maxInputCharacters: 4000,
            maxRequestsPerMinute: 12,
            dailyCloudTokensUsed: 1500,
            dailyTokenBudget: 1000,
            bypassBudget: false,
            hasLocalFallback: false,
            now: t0.addingTimeInterval(5)
        )
        #expect(budgetHit == .softBudgetReached(used: 1500, budget: 1000))

        // Rate limit window
        let rlGuard = RequestGuard()
        rlGuard.recordDispatched(signature: "a", isAutomatic: false, now: t0)
        rlGuard.recordDispatched(signature: "b", isAutomatic: false, now: t0.addingTimeInterval(1))
        let rateBlocked = rlGuard.evaluate(
            inputText: "سلام",
            signature: "c",
            isAutomatic: false,
            maxInputCharacters: 4000,
            maxRequestsPerMinute: 2,
            dailyCloudTokensUsed: 0,
            dailyTokenBudget: 1000,
            bypassBudget: false,
            hasLocalFallback: false,
            now: t0.addingTimeInterval(2)
        )
        if case .blockedRateLimit(let retryAfter) = rateBlocked {
            #expect(retryAfter >= 55)
        } else {
            Issue.record("Expected blockedRateLimit")
        }
    }

    @Test("CircuitBreaker opens immediately on 429, after 3 transient failures, and resets on success")
    func circuitBreakerLifecycle() {
        let cb = CircuitBreaker()
        let cfg = LLMConfiguration(provider: .groq, baseURL: LLMProviderKind.groq.defaultBaseURL, model: "llama")
        let t0 = Date(timeIntervalSince1970: 5000)

        #expect(!cb.isOpen(for: cfg, now: t0))
        cb.recordFailure(for: cfg, isRateLimited: false, now: t0)
        cb.recordFailure(for: cfg, isRateLimited: false, now: t0.addingTimeInterval(1))
        #expect(!cb.isOpen(for: cfg, now: t0.addingTimeInterval(2)))
        cb.recordFailure(for: cfg, isRateLimited: false, now: t0.addingTimeInterval(3))
        #expect(cb.isOpen(for: cfg, now: t0.addingTimeInterval(10)))
        #expect(!cb.isOpen(for: cfg, now: t0.addingTimeInterval(65)))

        cb.recordFailure(for: cfg, isRateLimited: true, now: t0.addingTimeInterval(70))
        #expect(cb.isOpen(for: cfg, now: t0.addingTimeInterval(75)))
        cb.recordSuccess(for: cfg)
        #expect(!cb.isOpen(for: cfg, now: t0.addingTimeInterval(75)))
    }

    @Test("StreamRunawayDetector detects both length cap and repeated-tail loops")
    func runawayDetectorChecks() {
        let detector = StreamRunawayDetector(inputCharCount: 20, repeatWindowSize: 12, repeatThreshold: 4)
        #expect(!detector.isRunaway(accumulatedText: "متن عادی و کوتاه"))

        let repeated = String(repeating: "سلام دوستان ", count: 5)
        #expect(detector.isRunaway(accumulatedText: repeated))

        let huge = String(repeating: "الف ", count: 2000)
        #expect(detector.isRunaway(accumulatedText: huge))
    }

    @Test("ResilientLLMService succeeds on primary without calling fallback, and fails over on 429 or first-token stall")
    func resilientFailoverScenarios() async throws {
        let keychain = InMemoryKeychain(keys: [.gemini: "g-key", .groq: "q-key"])
        let req = RefinementRequest(text: "سلام", tone: .formal, pronoun: .politeYou, taarof: .balanced)

        let primary = LLMConfiguration(provider: .gemini, baseURL: LLMProviderKind.gemini.defaultBaseURL, model: "primary-model")
        let backup = LLMConfiguration(provider: .groq, baseURL: LLMProviderKind.groq.defaultBaseURL, model: "backup-model")

        // 1. Primary succeeds -> backup not called
        let mockSuccess = MockLLMProvider(behaviorsByModel: [
            "primary-model": .succeed(chunks: ["سلام ", "عزیز"], usage: TokenUsage(promptTokens: 10, completionTokens: 5)),
            "backup-model": .succeed(chunks: ["fallback"])
        ])
        let service1 = ResilientLLMService(provider: mockSuccess)
        var text1 = ""
        for try await event in service1.streamWithFallback(request: req, systemPrompt: "sys", chain: [primary, backup], keychain: keychain, firstTokenTimeoutSeconds: 2.0) {
            if case .textDelta(let delta) = event { text1 += delta }
        }
        #expect(text1 == "سلام عزیز")
        #expect(mockSuccess.calledModels == ["primary-model"])

        // 2. Primary returns 429 -> fails over to backup
        let mock429 = MockLLMProvider(behaviorsByModel: [
            "primary-model": .fail(.rateLimited),
            "backup-model": .succeed(chunks: ["پاسخ پشتیبان"])
        ])
        let service2 = ResilientLLMService(provider: mock429)
        var text2 = ""
        var sawFailover = false
        for try await event in service2.streamWithFallback(request: req, systemPrompt: "sys", chain: [primary, backup], keychain: keychain, firstTokenTimeoutSeconds: 2.0) {
            switch event {
            case .textDelta(let delta): text2 += delta
            case .failedOver: sawFailover = true
            default: break
            }
        }
        #expect(sawFailover)
        #expect(text2 == "پاسخ پشتیبان")
        #expect(mock429.calledModels == ["primary-model", "backup-model"])

        // 3. Primary stalls past first-token timeout -> fails over to fast backup
        let mockStall = MockLLMProvider(behaviorsByModel: [
            "primary-model": .stallThenSucceed(delaySeconds: 1.5, chunks: ["late"]),
            "backup-model": .succeed(chunks: ["سریع"])
        ])
        let service3 = ResilientLLMService(provider: mockStall)
        var text3 = ""
        var sawTimeoutFailover = false
        for try await event in service3.streamWithFallback(request: req, systemPrompt: "sys", chain: [primary, backup], keychain: keychain, firstTokenTimeoutSeconds: 0.12) {
            switch event {
            case .textDelta(let delta): text3 += delta
            case .failedOver: sawTimeoutFailover = true
            default: break
            }
        }
        #expect(sawTimeoutFailover)
        #expect(text3 == "سریع")
    }

    @Test("AppSettings.buildExecutionChain deduplicates, skips unconfigured providers, and filters localOnly")
    @MainActor
    func executionChainBuilding() {
        let suiteName = "viramatn.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let settings = AppSettings(defaults: defaults)
        settings.selectedProvider = .gemini
        settings.fallbackModels = [
            FallbackModelEntry(provider: .gemini, model: settings.model(for: .gemini), isEnabled: true), // duplicate of primary
            FallbackModelEntry(provider: .deepSeek, model: "deepseek-chat", isEnabled: true), // missing key
            FallbackModelEntry(provider: .groq, model: "llama-3.3-70b-versatile", isEnabled: true), // configured
            FallbackModelEntry(provider: .ollama, model: "qwen2.5:7b", isEnabled: true) // local
        ]

        let keychain = InMemoryKeychain(keys: [.gemini: "g", .groq: "q"])
        let full = settings.buildExecutionChain(keychain: keychain)
        #expect(full.map(\.provider) == [.gemini, .groq, .ollama])

        let localOnly = settings.buildExecutionChain(keychain: keychain, localOnly: true)
        #expect(localOnly.map(\.provider) == [.ollama])
    }

    @Test("RefinementCacheKey differentiates custom instructions and draft mode, and draft mode expands token budget")
    func cacheKeyAndDraftTokenBudget() {
        let base = RefinementRequest(
            text: "سلام",
            tone: .formal,
            pronoun: .politeYou,
            taarof: .balanced
        )
        let custom1 = RefinementRequest(
            text: "سلام",
            tone: .formal,
            pronoun: .politeYou,
            taarof: .balanced,
            customInstruction: "خلاصه کن"
        )
        let custom2 = RefinementRequest(
            text: "سلام",
            tone: .formal,
            pronoun: .politeYou,
            taarof: .balanced,
            customInstruction: "ترجمه کن"
        )
        let draft = RefinementRequest(
            text: "",
            tone: .formal,
            pronoun: .politeYou,
            taarof: .balanced,
            customInstruction: "ایمیل رسمی مرخصی",
            isDraftFromPrompt: true
        )

        let kBase = RefinementCacheKey(request: base, primaryProvider: .gemini, primaryModel: "gemini-2.5-flash")
        let kCustom1 = RefinementCacheKey(request: custom1, primaryProvider: .gemini, primaryModel: "gemini-2.5-flash")
        let kCustom2 = RefinementCacheKey(request: custom2, primaryProvider: .gemini, primaryModel: "gemini-2.5-flash")
        let kDraft = RefinementCacheKey(request: draft, primaryProvider: .gemini, primaryModel: "gemini-2.5-flash")

        #expect(kBase != kCustom1)
        #expect(kCustom1 != kCustom2)
        #expect(kCustom1 != kDraft)

        let draftMax = TokenEstimator.recommendedMaxOutputTokens(
            forInput: "ایمیل مرخصی",
            ceiling: 2048,
            isDraftFromPrompt: true
        )
        #expect(draftMax >= 1024)
    }
}
