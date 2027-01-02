import Foundation
import Observation

public enum EditorViewMode: String, Sendable, CaseIterable {
    case diff
    case clean
    case overview
}

@Observable
@MainActor
public final class SessionViewModel {
    public let settings: AppSettings
    public let keychain: APIKeyStoring
    public let normalizer: PersianNormalizer
    public let presetManager: PresetManager
    public let llmProvider: LLMProvider
    public let usageTracker: UsageTracker
    public let responseCache: ResponseCache
    public let circuitBreaker: CircuitBreaker
    public let requestGuard: RequestGuard
    public let resilientLLM: ResilientLLMService
    public let editHistory: EditHistoryStore
    public let recentPrompts: RecentPromptsStore
    public let updateChecker: UpdateChecker

    // MARK: - Session State
    public var originalText: String = ""
    public var localNormalizedText: String = ""
    public var normalizerStats: NormalizerStats = NormalizerStats()
    /// The committed result: offline-cleaned text or a finished AI answer. Replace and Copy use only this.
    public private(set) var refinedText: String = ""
    /// The AI answer so far. It is shown while streaming and is never applied.
    public private(set) var streamingPreview: String?
    public var diffSegments: [DiffSegment] = []

    public var viewMode: EditorViewMode = .diff
    public var isScratchpadMode: Bool = false

    /// False when the text did not come from another app, so there is nowhere to put it back.
    public var hasReplaceTarget: Bool = true
    /// The main action copies when it cannot replace.
    public var mainActionCopies: Bool { isScratchpadMode || !hasReplaceTarget }

    public var isNormalizeOnlyMode: Bool { settings.normalizeOnlyMode }

    public var selectedTone: ToneMode
    public var selectedPronoun: PronounLevel
    public var selectedTaarof: TaarofLevel
    public var activeModifiers: Set<QuickModifier> = []

    public private(set) var isStreaming: Bool = false
    public private(set) var usedAI: Bool = false
    public private(set) var errorMessage: String?
    /// True when Settings, not another try, is what fixes the current error.
    public private(set) var errorNeedsSettings: Bool = false
    /// A neutral message, such as "copied instead" when the original app could not be reached.
    public var notice: String?
    /// The app the card was asked for in, when macOS does not let ViraMatn read it.
    public var appWithoutAccess: String?
    public var isPromptBarOpen: Bool = false
    public var lastResultText: String?

    public var presetCatalog: PresetCatalog
    public var isUsingUserPresetOverride: Bool = false
    public var isUserPresetOverrideOutdated: Bool = false
    public var accessibilityGranted: Bool = false

    // UI Micro-Interaction State
    public var panelPresentationID: Int = 0
    public var recentlyCopied: Bool = false

    // Freeform Prompt Bar & Follow-Up State
    public var customPromptInput: String = ""
    public var activeCustomInstruction: String? = nil
    public var hasFollowUpChain: Bool = false
    public var isPromptFieldFocused: Bool = false
    public var promptFocusRequestID: Int = 0
    private var promptHistoryCursor: Int? = nil
    private var stashedPromptDraft: String = ""

    /// Numbers, links and names the AI left out. Not checked after a custom instruction.
    public private(set) var missingFacts: [String] = []

    // Guardrail, Fallback & Token Telemetry State
    public var activeModelLabel: String?
    public var activeProviderUsed: LLMProviderKind?
    public var usedFallbackModel: Bool = false
    public var fallbackNotice: String?
    public var servedFromCache: Bool = false
    public var lastRequestTokens: TokenUsage?
    public var isBudgetPausedBannerVisible: Bool = false
    public var budgetBannerCounts: (used: Int, budget: Int) = (0, 0)
    public var awaitingManualAI: Bool = false
    public var updateStatus: UpdateCheckStatus = .idle

    // Auxiliary window UI state (Observation-backed, zero SwiftUIMacros dependency)
    public let settingsUI = SettingsUIState()
    public let onboardingUI = OnboardingUIState()

    private var activeTask: Task<Void, Never>?
    /// Identifies the current request, so a cancelled one cannot change the state of a newer one.
    private var runID = 0
    /// The request whose last answer hit the output limit. Asking for it again gets a higher limit.
    private var cutOffRequest: RefinementRequest?
    /// Repeats the request that the daily budget stopped.
    private var continuePausedRequest: (@MainActor () -> Void)?
    /// The text the active custom instruction was applied to; empty for a new draft.
    private var instructionSource: String?
    private var debounceTask: Task<Void, Never>?
    private var copiedResetTask: Task<Void, Never>?

    // MARK: - App Shell Callbacks
    public var onReplaceInPlace: (@MainActor (String) async -> Void)?
    public var onCopyToClipboard: (@MainActor (String) -> Void)?
    public var onClosePanel: (@MainActor () -> Void)?
    public var onOpenSettings: (@MainActor () -> Void)?
    public var onOpenOnboarding: (@MainActor () -> Void)?
    public var onCheckAccessibility: (@MainActor () -> Bool)?
    public var onRequestAccessibility: (@MainActor () -> Void)?
    public var onOpenAccessibilitySettings: (@MainActor () -> Void)?
    public var onUpdateHotkey: (@MainActor (HotkeyBinding) -> Void)?
    public var onUpdateDockVisibility: (@MainActor (Bool) -> Void)?

    public init(
        settings: AppSettings = AppSettings(),
        keychain: APIKeyStoring = KeychainStore(),
        normalizer: PersianNormalizer = PersianNormalizer(),
        presetManager: PresetManager = PresetManager(),
        llmProvider: LLMProvider = OpenAICompatibleProvider(),
        usageTracker: UsageTracker? = nil,
        responseCache: ResponseCache? = nil,
        circuitBreaker: CircuitBreaker = CircuitBreaker(),
        requestGuard: RequestGuard? = nil,
        editHistory: EditHistoryStore? = nil,
        recentPrompts: RecentPromptsStore? = nil,
        updateChecker: UpdateChecker = UpdateChecker()
    ) {
        self.settings = settings
        self.keychain = keychain
        self.normalizer = normalizer
        self.presetManager = presetManager
        self.llmProvider = llmProvider
        self.usageTracker = usageTracker ?? UsageTracker()
        self.responseCache = responseCache ?? ResponseCache()
        self.circuitBreaker = circuitBreaker
        self.requestGuard = requestGuard ?? RequestGuard()
        self.resilientLLM = ResilientLLMService(provider: llmProvider, circuitBreaker: circuitBreaker)
        self.editHistory = editHistory ?? EditHistoryStore()
        self.recentPrompts = recentPrompts ?? RecentPromptsStore()
        self.updateChecker = updateChecker
        self.selectedTone = settings.defaultTone
        self.selectedPronoun = settings.defaultPronoun
        self.selectedTaarof = settings.defaultTaarof
        self.presetCatalog = presetManager.loadCatalog()
        self.isUsingUserPresetOverride = presetManager.isUsingUserOverride
        self.isUserPresetOverrideOutdated = presetManager.isUserOverrideOutdated
    }

    public var isProviderConfigured: Bool {
        settings.isProviderReady(keychain: keychain)
    }

    public var activeResultText: String {
        let trimmedRefined = refinedText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedRefined.isEmpty {
            return refinedText
        }
        if !localNormalizedText.isEmpty {
            return localNormalizedText
        }
        return originalText
    }

    /// What the card shows: the live preview while streaming, otherwise the committed result.
    public var displayText: String {
        if let streamingPreview, !streamingPreview.isEmpty { return streamingPreview }
        return activeResultText
    }

    /// Replace and Copy are allowed only when the text on screen is the finished result.
    public var canApplyResult: Bool {
        !isStreaming && !activeResultText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var hasChanges: Bool {
        activeResultText != originalText
    }

    /// How many separate places changed. A replaced word counts once.
    public var changeCount: Int {
        var count = 0
        var isInsideChange = false
        for segment in diffSegments {
            let isChange = segment.operation != .equal
            if isChange && !isInsideChange { count += 1 }
            isInsideChange = isChange
        }
        return count
    }

    public var diffSummary: (additions: Int, deletions: Int) {
        var additions = 0
        var deletions = 0
        for segment in diffSegments {
            let count = segment.text
                .components(separatedBy: .whitespacesAndNewlines)
                .filter { !$0.isEmpty }
                .count
            switch segment.operation {
            case .insert: additions += count
            case .delete: deletions += count
            case .equal: break
            }
        }
        return (additions, deletions)
    }

    public var wordCount: Int {
        activeResultText
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .count
    }

    public func reloadPresets() {
        presetCatalog = presetManager.loadCatalog()
        isUsingUserPresetOverride = presetManager.isUsingUserOverride
        isUserPresetOverrideOutdated = presetManager.isUserOverrideOutdated
    }

    public func saveBaseSystemPrompt(_ newPrompt: String) throws {
        let trimmed = newPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let updated = presetCatalog.updatingBaseSystemPrompt(trimmed)
        try presetManager.saveUserOverride(updated)
        reloadPresets()
        responseCache.clear()
    }

    public func resetBaseSystemPrompt() throws {
        let defaultPrompt = presetManager.defaultCatalog().baseSystemPrompt
        let updated = presetCatalog.updatingBaseSystemPrompt(defaultPrompt)
        try presetManager.saveUserOverride(updated)
        reloadPresets()
        responseCache.clear()
    }

    public func savePresetInstruction(_ newInstruction: String, section: PresetSection, entryID: String) throws {
        let trimmed = newInstruction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let updated = presetCatalog.updatingInstruction(trimmed, in: section, entryID: entryID)
        try presetManager.saveUserOverride(updated)
        reloadPresets()
        responseCache.clear()
    }

    public func resetPresetEntry(section: PresetSection, entryID: String) throws {
        guard let defaultInstruction = presetManager.defaultInstruction(section: section, entryID: entryID) else {
            return
        }
        let updated = presetCatalog.updatingInstruction(defaultInstruction, in: section, entryID: entryID)
        try presetManager.saveUserOverride(updated)
        reloadPresets()
        responseCache.clear()
    }

    public func refreshAccessibilityStatus() {
        accessibilityGranted = onCheckAccessibility?() ?? false
    }

    @discardableResult
    public func checkForUpdates(manual: Bool) async -> UpdateCheckStatus {
        let now = Date().timeIntervalSince1970
        if !manual {
            guard settings.automaticallyCheckForUpdates else { return updateStatus }
            let oneDay: TimeInterval = 24 * 60 * 60
            if settings.lastUpdateCheckTimestamp > 0, (now - settings.lastUpdateCheckTimestamp) < oneDay {
                return updateStatus
            }
        }

        updateStatus = .checking
        let result = await updateChecker.checkForUpdates()
        settings.lastUpdateCheckTimestamp = Date().timeIntervalSince1970
        if !manual {
            // Keep silent auto-checks non-intrusive unless an actual update exists
            switch result {
            case .updateAvailable:
                updateStatus = result
            default:
                updateStatus = .idle
            }
        } else {
            updateStatus = result
        }
        return result
    }

    private func clearError() {
        missingFacts = []
        errorMessage = nil
        errorNeedsSettings = false
    }

    private func show(_ error: LLMError) {
        errorMessage = error.localizedMessage(for: settings.appLanguage)
        errorNeedsSettings = switch error {
        case .missingAPIKey, .unauthorized, .modelNotFound, .invalidBaseURL, .insecureBaseURL, .inputTooLong: true
        default: false
        }
    }

    // MARK: - Session Lifecycle

    /// - Parameter allowAI: Pass false when the card opened on its own, so no tokens are spent
    ///   until the user asks. A cached answer is still shown.
    public func startSession(capturedText: String?, allowAI: Bool = true) {
        cancelStreaming()
        clearError()
        notice = nil
        appWithoutAccess = nil
        isPromptBarOpen = false
        isPromptFieldFocused = false
        promptFocusRequestID = 0
        usedAI = false
        activeModelLabel = nil
        activeProviderUsed = nil
        usedFallbackModel = false
        fallbackNotice = nil
        servedFromCache = false
        lastRequestTokens = nil
        isBudgetPausedBannerVisible = false
        awaitingManualAI = false
        customPromptInput = ""
        activeCustomInstruction = nil
        hasFollowUpChain = false
        promptHistoryCursor = nil
        stashedPromptDraft = ""

        selectedTone = settings.defaultTone
        selectedPronoun = settings.defaultPronoun
        selectedTaarof = settings.defaultTaarof
        activeModifiers = []

        let cleanedCapture = capturedText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if cleanedCapture.isEmpty {
            isScratchpadMode = true
            viewMode = .clean
            originalText = ""
            localNormalizedText = ""
            refinedText = ""
            normalizerStats = NormalizerStats()
            diffSegments = []
            return
        }

        isScratchpadMode = false
        viewMode = .diff
        originalText = capturedText ?? cleanedCapture

        let normResult = normalizer.normalize(originalText, options: settings.normalizerOptions)
        localNormalizedText = normResult.normalizedText
        normalizerStats = normResult.stats
        refinedText = normResult.normalizedText
        recomputeDiff()

        if settings.normalizeOnlyMode {
            lastResultText = normResult.normalizedText
            return
        }

        guard isProviderConfigured else { return }

        let request = makeRequest(text: normResult.normalizedText)
        let cacheKey = makeCacheKey(request: request)
        if let cached = responseCache.get(for: cacheKey) {
            applyCachedRefinement(cached, for: request)
            return
        }

        if settings.manualAIOnly || !allowAI {
            awaitingManualAI = true
            return
        }

        runAIRefinement()
    }

    public func updateScratchpadText(_ newValue: String) {
        guard !isStreaming else { return }
        refinedText = newValue
        if isScratchpadMode {
            originalText = newValue
        } else {
            if !missingFacts.isEmpty {
                missingFacts = FactGuard.missingFacts(original: localNormalizedText, revised: newValue)
            }
            recomputeDiff()
        }
    }

    public func toggleNormalizeOnlyMode() {
        if settings.normalizeOnlyMode {
            settings.normalizeOnlyMode = false
            awaitingManualAI = settings.manualAIOnly && isProviderConfigured
            if !settings.manualAIOnly {
                reRunAIIfPossible()
            }
        } else {
            settings.normalizeOnlyMode = true
            applyNormalizerOnly()
        }
    }

    public func applyNormalizerOnly() {
        cancelStreaming()
        clearError()
        usedAI = false
        activeModelLabel = nil
        activeProviderUsed = nil
        usedFallbackModel = false
        fallbackNotice = nil
        servedFromCache = false
        lastRequestTokens = nil
        isBudgetPausedBannerVisible = false
        awaitingManualAI = !settings.normalizeOnlyMode && settings.manualAIOnly && isProviderConfigured

        let source = isScratchpadMode ? refinedText : originalText
        guard !source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }

        if isScratchpadMode {
            originalText = source
        }

        let normResult = normalizer.normalize(source, options: settings.normalizerOptions)
        localNormalizedText = normResult.normalizedText
        normalizerStats = normResult.stats
        refinedText = normResult.normalizedText
        lastResultText = normResult.normalizedText
        recomputeDiff()

        if !isScratchpadMode && viewMode == .clean {
            viewMode = .diff
        }
    }

    public func selectTone(_ tone: ToneMode) {
        guard tone != selectedTone || activeModifiers.contains(.proofreadOnly)
            || activeCustomInstruction != nil || awaitingManualAI else { return }
        guard !settings.normalizeOnlyMode else { return }
        selectedTone = tone
        if activeModifiers.contains(.proofreadOnly) {
            activeModifiers.remove(.proofreadOnly)
        }
        activeCustomInstruction = nil
        hasFollowUpChain = false
        scheduleDebouncedAIRerun()
    }

    public func selectPronoun(_ pronoun: PronounLevel) {
        guard pronoun != selectedPronoun else { return }
        guard !settings.normalizeOnlyMode else { return }
        selectedPronoun = pronoun
        activeCustomInstruction = nil
        hasFollowUpChain = false
        scheduleDebouncedAIRerun()
    }

    public func selectTaarof(_ taarof: TaarofLevel) {
        guard taarof != selectedTaarof else { return }
        guard !settings.normalizeOnlyMode else { return }
        selectedTaarof = taarof
        activeCustomInstruction = nil
        hasFollowUpChain = false
        scheduleDebouncedAIRerun()
    }

    public func toggleModifier(_ modifier: QuickModifier) {
        guard !settings.normalizeOnlyMode else { return }
        if activeModifiers.contains(modifier) {
            activeModifiers.remove(modifier)
        } else {
            if modifier == .proofreadOnly {
                activeModifiers.remove(.shorter)
                activeModifiers.remove(.naturalFlow)
            } else {
                activeModifiers.remove(.proofreadOnly)
            }
            activeModifiers.insert(modifier)
        }
        activeCustomInstruction = nil
        hasFollowUpChain = false
        scheduleDebouncedAIRerun()
    }

    public func focusPromptBar() {
        guard !settings.normalizeOnlyMode else { return }
        isPromptBarOpen = true
        promptFocusRequestID += 1
    }

    public func recallPreviousPrompt() {
        let history = recentPrompts.prompts
        guard !history.isEmpty else { return }
        if let cursor = promptHistoryCursor {
            let next = min(cursor + 1, history.count - 1)
            promptHistoryCursor = next
            customPromptInput = history[next]
        } else {
            stashedPromptDraft = customPromptInput
            promptHistoryCursor = 0
            customPromptInput = history[0]
        }
    }

    public func recallNextPrompt() {
        let history = recentPrompts.prompts
        guard let cursor = promptHistoryCursor else { return }
        if cursor > 0 {
            let prev = cursor - 1
            promptHistoryCursor = prev
            customPromptInput = history[prev]
        } else {
            promptHistoryCursor = nil
            customPromptInput = stashedPromptDraft
        }
    }

    public func submitCustomInstruction(_ explicitPrompt: String? = nil) {
        let raw = explicitPrompt ?? customPromptInput
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        guard !settings.normalizeOnlyMode else { return }
        recentPrompts.record(trimmed)
        promptHistoryCursor = nil
        stashedPromptDraft = ""
        customPromptInput = ""
        activeCustomInstruction = trimmed
        isPromptBarOpen = false
        isPromptFieldFocused = false

        let isDraft = isScratchpadMode && refinedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if !isDraft {
            hasFollowUpChain = true
        }

        runAIRefinement(
            customInstruction: trimmed,
            isDraftFromPrompt: isDraft
        )
    }

    public func resetCustomInstructions() {
        cancelStreaming()
        activeCustomInstruction = nil
        hasFollowUpChain = false
        customPromptInput = ""
        promptHistoryCursor = nil
        stashedPromptDraft = ""
        clearError()
        fallbackNotice = nil

        if isScratchpadMode {
            refinedText = originalText
            if originalText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                usedAI = false
                lastResultText = nil
                lastRequestTokens = nil
                servedFromCache = false
            }
            return
        }

        refinedText = localNormalizedText.isEmpty ? originalText : localNormalizedText
        usedAI = false
        servedFromCache = false
        lastRequestTokens = nil
        recomputeDiff()

        if isProviderConfigured && !settings.manualAIOnly {
            runAIRefinement()
        }
    }

    /// Sends the request that the daily budget stopped. Only this skips the budget.
    public func continuePastBudget() {
        guard !isStreaming else { return }
        continuePausedRequest?()
    }

    /// Asks for a fresh answer to the last request, including a custom instruction.
    public func regenerate() {
        guard !isStreaming else { return }
        guard let instruction = activeCustomInstruction, let source = instructionSource else {
            runAIRefinement(bypassCache: true)
            return
        }
        runAIRefinement(
            bypassCache: true,
            customInstruction: instruction,
            isDraftFromPrompt: source.isEmpty,
            instructionText: source
        )
    }

    public func runAIRefinement(
        bypassCache: Bool = false,
        bypassBudget: Bool = false,
        customInstruction: String? = nil,
        isDraftFromPrompt: Bool = false,
        instructionText: String? = nil
    ) {
        cancelStreaming()
        guard !settings.normalizeOnlyMode else { return }
        clearError()
        fallbackNotice = nil
        servedFromCache = false
        isBudgetPausedBannerVisible = false
        awaitingManualAI = false

        let isDraftRetry = customInstruction == nil
            && isScratchpadMode
            && refinedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && activeCustomInstruction != nil
        let effectiveInstruction = customInstruction ?? (isDraftRetry ? activeCustomInstruction : nil)
        let effectiveIsDraft = isDraftFromPrompt || isDraftRetry

        let trimmedInstruction = effectiveInstruction?.trimmingCharacters(in: .whitespacesAndNewlines)
        let activeInstruction = (trimmedInstruction?.isEmpty == false) ? trimmedInstruction : nil

        let sourceText: String
        let guardInputText: String
        if effectiveIsDraft {
            guard let activeInstruction else { return }
            instructionSource = ""
            sourceText = ""
            guardInputText = activeInstruction
        } else if let activeInstruction {
            let current = instructionText ?? activeResultText
            instructionSource = current
            guard !current.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            if isScratchpadMode && originalText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                originalText = current
            }
            sourceText = current
            guardInputText = current + "\n" + activeInstruction
        } else if isScratchpadMode {
            let trimmed = refinedText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }
            if originalText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                originalText = refinedText
            }
            let normResult = normalizer.normalize(refinedText, options: settings.normalizerOptions)
            localNormalizedText = normResult.normalizedText
            normalizerStats = normResult.stats
            sourceText = normResult.normalizedText
            guardInputText = sourceText
        } else {
            guard !originalText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            sourceText = localNormalizedText.isEmpty ? originalText : localNormalizedText
            guardInputText = sourceText
        }

        let request = makeRequest(
            text: sourceText,
            customInstruction: activeInstruction,
            isDraftFromPrompt: effectiveIsDraft
        )
        let cacheKey = makeCacheKey(request: request)
        if !bypassCache, let cached = responseCache.get(for: cacheKey) {
            applyCachedRefinement(cached, for: request)
            return
        }

        let maxTokens = TokenEstimator.recommendedMaxOutputTokens(
            forInput: guardInputText,
            ceiling: TokenEstimator.outputCeiling(
                maxInputCharacters: settings.maxInputCharacters,
                base: settings.maxOutputTokens
            ),
            isOpenEnded: activeInstruction != nil,
            afterCutOff: cutOffRequest == request
        )
        let fullChain = settings.buildExecutionChain(keychain: keychain, maxOutputTokens: maxTokens, localOnly: false)

        if fullChain.isEmpty {
            show(.missingAPIKey(settings.selectedProvider))
            return
        }

        usageTracker.ensureCurrentDay()
        let localChain = settings.buildExecutionChain(keychain: keychain, maxOutputTokens: maxTokens, localOnly: true)

        let decision = requestGuard.evaluate(
            inputText: guardInputText,
            maxInputCharacters: settings.maxInputCharacters,
            maxRequestsPerMinute: settings.maxRequestsPerMinute,
            dailyCloudTokensUsed: usageTracker.snapshot.cloudTotalTokens,
            dailyTokenBudget: settings.dailyTokenBudget,
            bypassBudget: bypassBudget,
            hasLocalFallback: false
        )

        var chainToExecute = fullChain
        switch decision {
        case .allowed:
            break
        case .blockedInputTooLong(let actual, let limit):
            show(.inputTooLong(actual, limit))
            return
        case .blockedRateLimit(let wait):
            show(.rateLimitGuard(wait))
            return
        case .softBudgetReached(let used, let budget):
            if !localChain.isEmpty {
                chainToExecute = localChain
                fallbackNotice = settings.appLanguage == .persian
                    ? "سقف ابری پر شد — ادامه با Ollama محلی"
                    : "Cloud budget reached — using local Ollama"
            } else {
                continuePausedRequest = { [weak self] in
                    self?.runAIRefinement(
                        bypassCache: bypassCache,
                        bypassBudget: true,
                        customInstruction: activeInstruction,
                        isDraftFromPrompt: effectiveIsDraft,
                        instructionText: activeInstruction == nil ? nil : sourceText
                    )
                }
                budgetBannerCounts = (used, budget)
                isBudgetPausedBannerVisible = true
                return
            }
        }

        requestGuard.recordDispatched()

        let systemPrompt = presetManager.buildSystemPrompt(for: request, catalog: presetCatalog)

        isStreaming = true
        streamingPreview = ""
        lastRequestTokens = nil
        runID += 1
        let run = runID
        let promptTokens = TokenEstimator.estimateTokens(
            for: systemPrompt + PresetManager.buildUserPrompt(for: request)
        )

        activeTask = Task { [weak self] in
            guard let self else { return }
            var attempt = Attempt(config: chainToExecute[0])
            do {
                let events = resilientLLM.streamWithFallback(
                    request: request,
                    systemPrompt: systemPrompt,
                    chain: chainToExecute,
                    keychain: keychain,
                    firstTokenTimeoutSeconds: settings.firstTokenTimeoutSeconds > 0 ? settings.firstTokenTimeoutSeconds : nil
                )
                var lastPreview = ContinuousClock.now - Self.previewInterval

                for try await event in events {
                    guard runID == run else { throw CancellationError() }
                    switch event {
                    case .attemptStarted(let config, let index, _):
                        // The model that failed midway is billed too.
                        recordUnfinishedUsage(attempt, promptTokens: promptTokens)
                        attempt = Attempt(config: config, isFallback: index > 0)
                        streamingPreview = ""
                    case .failedOver(let from, let to, _):
                        fallbackNotice = settings.appLanguage == .persian
                            ? "تغییر خودکار از \(from.model) به \(to.model)"
                            : "Switched from \(from.model) to \(to.model)"
                    case .textDelta(let delta):
                        attempt.text += delta
                        let now = ContinuousClock.now
                        if now - lastPreview >= Self.previewInterval {
                            lastPreview = now
                            streamingPreview = LLMOutputCleaner.clean(attempt.text)
                        }
                    case .usage(let usage):
                        attempt.usageRecorded = true
                        lastRequestTokens = usage
                        usageTracker.recordUsage(
                            usage,
                            provider: attempt.config.provider,
                            usedFallback: attempt.isFallback
                        )
                    }
                }
                guard runID == run else { throw CancellationError() }
                finish(attempt, request: request, sourceText: sourceText, cacheKey: cacheKey)
            } catch {
                recordUnfinishedUsage(attempt, promptTokens: promptTokens)
                guard runID == run else { return }
                endStreaming()
                cutOffRequest = (error as? LLMError) == .incompleteResponse ? request : nil
                switch error {
                case is CancellationError, LLMError.cancelled: break
                case let error as LLMError: show(error)
                default: errorMessage = error.localizedDescription
                }
            }
        }
    }

    private static let previewInterval = Duration.milliseconds(100)

    /// One model's try at a request. A fallback starts a new one.
    private struct Attempt {
        var config: LLMConfiguration
        var isFallback = false
        var text = ""
        var usageRecorded = false
    }

    private func finish(
        _ attempt: Attempt,
        request: RefinementRequest,
        sourceText: String,
        cacheKey: RefinementCacheKey
    ) {
        endStreaming()
        cutOffRequest = nil
        let cleaned = LLMOutputCleaner.clean(attempt.text)
        let output = PersianNormalizer.containsPersian(cleaned)
            ? normalizer.normalize(cleaned, options: settings.normalizerOptions).normalizedText
            : cleaned
        guard !output.isEmpty else {
            show(.emptyResponse)
            return
        }

        if request.modifiers.contains(.proofreadOnly),
           request.customInstruction == nil,
           !request.isDraftFromPrompt,
           !RefinementGuard.isAcceptableProofread(original: sourceText, revised: output) {
            commit(sourceText)
            errorMessage = settings.appLanguage == .persian
                ? "مدل به‌جای اصلاح خطا، متن را بازنویسی کرد؛ برای حفظ متن شما فقط اصلاحات آفلاین اعمال شد."
                : "The model rewrote the text instead of only fixing errors, so only the offline fixes were applied."
            return
        }

        usedAI = true
        activeModelLabel = attempt.config.model
        activeProviderUsed = attempt.config.provider
        usedFallbackModel = attempt.isFallback
        checkFacts(of: request, in: output)
        commit(output)
        responseCache.set(
            CachedRefinement(
                text: output,
                modelUsed: attempt.config.model,
                providerUsed: attempt.config.provider,
                usedFallback: attempt.isFallback
            ),
            for: cacheKey
        )
    }

    private func checkFacts(of request: RefinementRequest, in output: String) {
        missingFacts = request.customInstruction == nil
            ? FactGuard.missingFacts(original: request.text, revised: output)
            : []
    }

    private func commit(_ text: String) {
        refinedText = text
        lastResultText = text
        recomputeDiff()
    }

    private func endStreaming() {
        activeTask = nil
        isStreaming = false
        streamingPreview = nil
    }

    /// Providers bill for stopped and failed answers too, so an estimate is counted when no
    /// exact number arrived. Nothing is counted when no text came back, such as a rejected key.
    private func recordUnfinishedUsage(_ attempt: Attempt, promptTokens: Int) {
        guard !attempt.usageRecorded, !attempt.text.isEmpty else { return }
        usageTracker.recordUsage(
            TokenUsage(
                promptTokens: promptTokens,
                completionTokens: TokenEstimator.estimateTokens(for: attempt.text),
                isEstimated: true
            ),
            provider: attempt.config.provider,
            usedFallback: attempt.isFallback
        )
    }

    /// Stops any request and returns to the last committed result.
    public func cancelStreaming() {
        debounceTask?.cancel()
        debounceTask = nil
        activeTask?.cancel()
        runID += 1
        endStreaming()
    }

    public func acceptAndReplace() {
        guard canApplyResult else { return }
        if !mainActionCopies && !hasChanges {
            onClosePanel?()
            return
        }
        let output = activeResultText
        lastResultText = output
        recordEditHistory(output: output)

        if mainActionCopies {
            onCopyToClipboard?(output)
            triggerCopiedFeedback()
            return
        }

        Task { [weak self] in
            guard let self else { return }
            await self.onReplaceInPlace?(output)
        }
    }

    public func copyActiveResult() {
        guard canApplyResult else { return }
        let output = activeResultText
        lastResultText = output
        recordEditHistory(output: output)
        onCopyToClipboard?(output)
        triggerCopiedFeedback()
    }

    public func openHistoryItem(_ item: EditHistoryItem) {
        cancelStreaming()
        clearError()
        notice = nil
        appWithoutAccess = nil
        isPromptBarOpen = false
        isPromptFieldFocused = false
        promptFocusRequestID = 0
        activeModelLabel = nil
        activeProviderUsed = nil
        usedFallbackModel = false
        fallbackNotice = nil
        servedFromCache = false
        lastRequestTokens = nil
        isBudgetPausedBannerVisible = false
        awaitingManualAI = false
        customPromptInput = ""
        activeCustomInstruction = nil
        hasFollowUpChain = false
        promptHistoryCursor = nil
        stashedPromptDraft = ""

        isScratchpadMode = false
        viewMode = .diff
        selectedTone = item.tone
        usedAI = item.usedAI

        let source = item.originalText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? item.revisedText
            : item.originalText
        originalText = source
        let normResult = normalizer.normalize(source, options: settings.normalizerOptions)
        localNormalizedText = normResult.normalizedText
        normalizerStats = normResult.stats
        refinedText = item.revisedText
        lastResultText = item.revisedText
        recomputeDiff()
    }

    private func recordEditHistory(output: String) {
        let baseOriginal = originalText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? output
            : originalText
        editHistory.record(
            originalText: baseOriginal,
            revisedText: output,
            tone: selectedTone,
            usedAI: usedAI,
            normalizerFixCount: normalizerStats.totalFixes
        )
    }

    public func loadSampleText() {
        let sample = "سلام ,من برنامه نویس هستم و برای توسعه وب سایت با SwiftUI از 3 ابزار مختلف استفاده می کنم . می خواستم بدونم ایا این نرم افزار به خوبی کار می کند ?"
        startSession(capturedText: sample)
        hasReplaceTarget = false
    }

    private func triggerCopiedFeedback() {
        copiedResetTask?.cancel()
        recentlyCopied = true
        copiedResetTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.4))
            guard !Task.isCancelled else { return }
            self?.recentlyCopied = false
        }
    }

    public func recomputeDiff() {
        let base = originalText
        let target = activeResultText
        diffSegments = TextDiff.diff(original: base, revised: target)
    }

    private func makeRequest(
        text: String,
        customInstruction: String? = nil,
        isDraftFromPrompt: Bool = false
    ) -> RefinementRequest {
        RefinementRequest(
            text: text,
            tone: selectedTone,
            pronoun: selectedPronoun,
            taarof: selectedTaarof,
            modifiers: activeModifiers,
            customInstruction: customInstruction,
            isDraftFromPrompt: isDraftFromPrompt
        )
    }

    private func makeCacheKey(request: RefinementRequest) -> RefinementCacheKey {
        RefinementCacheKey(
            request: request,
            primaryProvider: settings.selectedProvider,
            primaryModel: settings.model(for: settings.selectedProvider)
        )
    }

    private func applyCachedRefinement(_ cached: CachedRefinement, for request: RefinementRequest) {
        checkFacts(of: request, in: cached.text)
        usedAI = true
        servedFromCache = true
        activeModelLabel = cached.modelUsed
        activeProviderUsed = cached.providerUsed
        usedFallbackModel = cached.usedFallback
        refinedText = cached.text
        lastResultText = cached.text
        lastRequestTokens = TokenUsage(promptTokens: 0, completionTokens: 0, totalTokens: 0, isEstimated: false)
        awaitingManualAI = false
        recomputeDiff()
        usageTracker.recordCacheHit()
    }

    private func scheduleDebouncedAIRerun() {
        let source = (isScratchpadMode ? refinedText : (localNormalizedText.isEmpty ? originalText : localNormalizedText))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !source.isEmpty, isProviderConfigured else { return }

        let request = makeRequest(text: source)
        if let cached = responseCache.get(for: makeCacheKey(request: request)) {
            debounceTask?.cancel()
            debounceTask = nil
            applyCachedRefinement(cached, for: request)
            return
        }

        debounceTask?.cancel()
        debounceTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled, let self else { return }
            self.reRunAIIfPossible()
        }
    }

    private func reRunAIIfPossible() {
        let hasText = !(isScratchpadMode ? refinedText : originalText)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .isEmpty
        guard hasText, isProviderConfigured else { return }
        runAIRefinement()
    }
}
