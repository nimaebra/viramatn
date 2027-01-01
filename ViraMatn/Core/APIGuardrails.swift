import Foundation
import Observation

// MARK: - Token Estimator

public enum TokenEstimator {
    /// Estimates token count with higher density for Persian/Arabic scripts (~1.8 chars/token)
    /// and standard density for ASCII/Latin text (~4.0 chars/token).
    public static func estimateTokens(for text: String) -> Int {
        guard !text.isEmpty else { return 0 }

        var nonASCIICount = 0
        var asciiCount = 0

        for scalar in text.unicodeScalars {
            if scalar.isASCII {
                asciiCount += 1
            } else {
                nonASCIICount += 1
            }
        }

        let estimated = (Double(nonASCIICount) / 1.8) + (Double(asciiCount) / 4.0)
        return max(1, Int(ceil(estimated)))
    }

    /// The highest output limit for the chosen input length, so a full-length answer always fits.
    public static func outputCeiling(maxInputCharacters: Int, base: Int = 4_096) -> Int {
        max(base, maxInputCharacters * 4_096 / 4_000)
    }

    /// An output limit in proportion to the input, so a short edit cannot turn into a long, costly answer.
    /// - Parameters:
    ///   - isOpenEnded: True for drafts and custom instructions, whose answer may be much longer than the input.
    ///   - afterCutOff: True when the last answer to this request hit the limit; asking again with the same
    ///     limit would only be billed and cut off again.
    public static func recommendedMaxOutputTokens(
        forInput input: String,
        ceiling: Int,
        isOpenEnded: Bool = false,
        afterCutOff: Bool = false
    ) -> Int {
        let safeCeiling = max(256, ceiling)
        let inputTokens = estimateTokens(for: input)
        let limit = min(
            safeCeiling,
            isOpenEnded ? max(1024, inputTokens * 6 + 512) : max(256, inputTokens * 3 + 128)
        )
        return afterCutOff ? max(2048, limit * 2) : limit
    }
}

// MARK: - Daily Usage Snapshot & Tracker

public struct DailyUsageSnapshot: Codable, Sendable, Equatable {
    public var dateKey: String
    public var cloudPromptTokens: Int
    public var cloudCompletionTokens: Int
    public var cloudRequestCount: Int
    public var localTokens: Int
    public var localRequestCount: Int
    public var cacheHits: Int
    public var fallbackCount: Int
    public var providerTokens: [String: Int]

    public init(
        dateKey: String,
        cloudPromptTokens: Int = 0,
        cloudCompletionTokens: Int = 0,
        cloudRequestCount: Int = 0,
        localTokens: Int = 0,
        localRequestCount: Int = 0,
        cacheHits: Int = 0,
        fallbackCount: Int = 0,
        providerTokens: [String: Int] = [:]
    ) {
        self.dateKey = dateKey
        self.cloudPromptTokens = cloudPromptTokens
        self.cloudCompletionTokens = cloudCompletionTokens
        self.cloudRequestCount = cloudRequestCount
        self.localTokens = localTokens
        self.localRequestCount = localRequestCount
        self.cacheHits = cacheHits
        self.fallbackCount = fallbackCount
        self.providerTokens = providerTokens
    }

    public var cloudTotalTokens: Int {
        cloudPromptTokens + cloudCompletionTokens
    }
}

@Observable
@MainActor
public final class UsageTracker {
    private let defaults: UserDefaults
    private let storageKey = "viramatn.dailyUsageSnapshot"

    public private(set) var snapshot: DailyUsageSnapshot

    public init(defaults: UserDefaults = .standard, now: Date = Date()) {
        self.defaults = defaults
        let todayKey = Self.dateKey(for: now)
        if let data = defaults.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode(DailyUsageSnapshot.self, from: data),
           decoded.dateKey == todayKey {
            self.snapshot = decoded
        } else {
            self.snapshot = DailyUsageSnapshot(dateKey: todayKey)
        }
    }

    public func ensureCurrentDay(now: Date = Date()) {
        let todayKey = Self.dateKey(for: now)
        if snapshot.dateKey != todayKey {
            snapshot = DailyUsageSnapshot(dateKey: todayKey)
            persist()
        }
    }

    public func recordUsage(
        _ usage: TokenUsage,
        provider: LLMProviderKind,
        usedFallback: Bool,
        now: Date = Date()
    ) {
        ensureCurrentDay(now: now)
        if provider == .ollama {
            snapshot.localTokens += usage.totalTokens
            snapshot.localRequestCount += 1
        } else {
            snapshot.cloudPromptTokens += usage.promptTokens
            snapshot.cloudCompletionTokens += usage.completionTokens
            snapshot.cloudRequestCount += 1
        }
        if usedFallback {
            snapshot.fallbackCount += 1
        }
        snapshot.providerTokens[provider.rawValue, default: 0] += usage.totalTokens
        persist()
    }

    public func recordCacheHit(now: Date = Date()) {
        ensureCurrentDay(now: now)
        snapshot.cacheHits += 1
        persist()
    }

    public func resetToday(now: Date = Date()) {
        snapshot = DailyUsageSnapshot(dateKey: Self.dateKey(for: now))
        persist()
    }

    public func isDailyBudgetExceeded(budget: Int, now: Date = Date()) -> Bool {
        ensureCurrentDay(now: now)
        guard budget > 0 else { return false }
        return snapshot.cloudTotalTokens >= budget
    }

    public func budgetUtilization(budget: Int, now: Date = Date()) -> Double {
        ensureCurrentDay(now: now)
        guard budget > 0 else { return 0 }
        return min(1.0, Double(snapshot.cloudTotalTokens) / Double(budget))
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(snapshot) {
            defaults.set(data, forKey: storageKey)
        }
    }

    public static func dateKey(for date: Date) -> String {
        let calendar = Calendar.current
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        let year = comps.year ?? 2026
        let month = comps.month ?? 1
        let day = comps.day ?? 1
        return String(format: "%04d-%02d-%02d", year, month, day)
    }
}

// MARK: - Response Cache (In-Memory LRU + TTL)

public struct RefinementCacheKey: Hashable, Sendable {
    public let normalizedText: String
    public let tone: ToneMode
    public let pronoun: PronounLevel
    public let taarof: TaarofLevel
    public let modifiers: [QuickModifier]
    public let customInstruction: String?
    public let isDraftFromPrompt: Bool
    public let primaryProvider: LLMProviderKind
    public let primaryModel: String

    public init(
        request: RefinementRequest,
        primaryProvider: LLMProviderKind,
        primaryModel: String
    ) {
        self.normalizedText = request.text
        self.tone = request.tone
        self.pronoun = request.pronoun
        self.taarof = request.taarof
        self.modifiers = request.modifiers.sorted { $0.rawValue < $1.rawValue }
        let trimmedCustom = request.customInstruction?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.customInstruction = (trimmedCustom?.isEmpty == false) ? trimmedCustom : nil
        self.isDraftFromPrompt = request.isDraftFromPrompt
        self.primaryProvider = primaryProvider
        self.primaryModel = primaryModel
    }
}

public struct CachedRefinement: Sendable, Equatable {
    public let text: String
    public let modelUsed: String
    public let providerUsed: LLMProviderKind
    public let usedFallback: Bool
    public let timestamp: Date

    public init(
        text: String,
        modelUsed: String,
        providerUsed: LLMProviderKind,
        usedFallback: Bool,
        timestamp: Date = Date()
    ) {
        self.text = text
        self.modelUsed = modelUsed
        self.providerUsed = providerUsed
        self.usedFallback = usedFallback
        self.timestamp = timestamp
    }
}

@MainActor
public final class ResponseCache {
    private let maxEntries: Int
    private let ttlSeconds: TimeInterval
    private var entries: [RefinementCacheKey: CachedRefinement] = [:]
    private var order: [RefinementCacheKey] = []

    public init(maxEntries: Int = 40, ttlSeconds: TimeInterval = 15 * 60) {
        self.maxEntries = max(1, maxEntries)
        self.ttlSeconds = max(1, ttlSeconds)
    }

    public func get(for key: RefinementCacheKey, now: Date = Date()) -> CachedRefinement? {
        guard let cached = entries[key] else {
            return nil
        }
        if now.timeIntervalSince(cached.timestamp) > ttlSeconds {
            entries.removeValue(forKey: key)
            order.removeAll { $0 == key }
            return nil
        }
        order.removeAll { $0 == key }
        order.append(key)
        return cached
    }

    public func set(_ value: CachedRefinement, for key: RefinementCacheKey) {
        entries[key] = value
        order.removeAll { $0 == key }
        order.append(key)

        while order.count > maxEntries {
            let oldest = order.removeFirst()
            entries.removeValue(forKey: oldest)
        }
    }

    public func clear() {
        entries.removeAll()
        order.removeAll()
    }
}

// MARK: - Circuit Breaker

public final class CircuitBreaker: @unchecked Sendable {
    private struct EndpointState {
        var consecutiveFailures: Int = 0
        var cooldownUntil: Date = .distantPast
    }

    private let lock = NSLock()
    private var states: [String: EndpointState] = [:]

    public init() {}

    public static func key(for config: LLMConfiguration) -> String {
        "\(config.provider.rawValue)::\(config.baseURL)::\(config.model)"
    }

    public func isOpen(for config: LLMConfiguration, now: Date = Date()) -> Bool {
        lock.withLock {
            guard let state = states[Self.key(for: config)] else { return false }
            return now < state.cooldownUntil
        }
    }

    public func remainingCooldownSeconds(for config: LLMConfiguration, now: Date = Date()) -> Int {
        lock.withLock {
            guard let state = states[Self.key(for: config)], now < state.cooldownUntil else {
                return 0
            }
            return max(1, Int(ceil(state.cooldownUntil.timeIntervalSince(now))))
        }
    }

    public func recordSuccess(for config: LLMConfiguration) {
        _ = lock.withLock {
            states.removeValue(forKey: Self.key(for: config))
        }
    }

    public func recordFailure(for config: LLMConfiguration, isRateLimited: Bool, now: Date = Date()) {
        lock.withLock {
            let k = Self.key(for: config)
            var state = states[k] ?? EndpointState()
            state.consecutiveFailures += 1
            if isRateLimited || state.consecutiveFailures >= 3 {
                state.cooldownUntil = now.addingTimeInterval(60)
            }
            states[k] = state
        }
    }
}

// MARK: - Request Guard

public enum GuardDecision: Sendable, Equatable {
    case allowed
    case blockedInputTooLong(actual: Int, limit: Int)
    case blockedRateLimit(retryAfterSeconds: Int)
    case softBudgetReached(used: Int, budget: Int)
}

@MainActor
public final class RequestGuard {
    private var requestTimestamps: [Date] = []

    public init() {}

    public func evaluate(
        inputText: String,
        maxInputCharacters: Int,
        maxRequestsPerMinute: Int,
        dailyCloudTokensUsed: Int,
        dailyTokenBudget: Int,
        bypassBudget: Bool,
        hasLocalFallback: Bool,
        now: Date = Date()
    ) -> GuardDecision {
        // 1. Input character cap
        if maxInputCharacters > 0 && inputText.count > maxInputCharacters {
            return .blockedInputTooLong(actual: inputText.count, limit: maxInputCharacters)
        }

        // 2. Sliding-window per-minute rate cap
        if maxRequestsPerMinute > 0 {
            let oneMinuteAgo = now.addingTimeInterval(-60)
            requestTimestamps.removeAll { $0 <= oneMinuteAgo }
            if requestTimestamps.count >= maxRequestsPerMinute, let oldest = requestTimestamps.first {
                let wait = max(1, Int(ceil(oldest.addingTimeInterval(60).timeIntervalSince(now))))
                return .blockedRateLimit(retryAfterSeconds: wait)
            }
        }

        // 3. Soft daily cloud token budget (unless bypassing or falling back locally)
        if !bypassBudget && !hasLocalFallback && dailyTokenBudget > 0 && dailyCloudTokensUsed >= dailyTokenBudget {
            return .softBudgetReached(used: dailyCloudTokensUsed, budget: dailyTokenBudget)
        }

        return .allowed
    }

    public func recordDispatched(now: Date = Date()) {
        requestTimestamps.append(now)
    }
}

// MARK: - Stream Runaway Detector

public struct StreamRunawayDetector: Sendable {
    public let maxCharacters: Int
    private let repeatWindowSize: Int
    private let repeatThreshold: Int

    public init(inputCharCount: Int, repeatWindowSize: Int = 24, repeatThreshold: Int = 6) {
        self.maxCharacters = max(inputCharCount * 5, 6_000)
        self.repeatWindowSize = max(8, repeatWindowSize)
        self.repeatThreshold = max(3, repeatThreshold)
    }

    public func isRunaway(accumulatedText: String) -> Bool {
        if accumulatedText.count > maxCharacters {
            return true
        }

        let neededLength = repeatWindowSize * repeatThreshold
        guard accumulatedText.count >= neededLength else {
            return false
        }

        let suffix = String(accumulatedText.suffix(neededLength))
        let unit = String(suffix.suffix(repeatWindowSize))
        guard !unit.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return false
        }

        return suffix == String(repeating: unit, count: repeatThreshold)
    }
}
