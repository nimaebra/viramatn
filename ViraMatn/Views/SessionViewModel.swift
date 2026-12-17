import AppKit
import Foundation
import Observation
import ViraMatnCore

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
    public var refinedText: String = ""
    public var diffSegments: [DiffSegment] = []

    public var viewMode: EditorViewMode = .diff {
        didSet {
            if viewMode != oldValue {
                onViewModeChanged?()
            }
        }
    }
    public var isScratchpadMode: Bool = false

    public var isNormalizeOnlyMode: Bool { settings.normalizeOnlyMode }

    public var selectedTone: ToneMode
    public var selectedPronoun: PronounLevel
    public var selectedTaarof: TaarofLevel
    public var activeModifiers: Set<QuickModifier> = []

    public var isStreaming: Bool = false
    public var usedAI: Bool = false
    public var errorMessage: String?
    public var toastMessage: String?
    public var lastResultText: String?

    public var presetCatalog: PresetCatalog
    public var isUsingUserPresetOverride: Bool = false
    public var isUserPresetOverrideOutdated: Bool = false
    public var accessibilityGranted: Bool = false

    // UI Micro-Interaction State
    public var panelPresentationID: Int = 0
    public var recentlyCopied: Bool = false
    public var showNormalizerBreakdown: Bool = false

    // Freeform Prompt Bar & Follow-Up State
    public var customPromptInput: String = ""
    public var activeCustomInstruction: String? = nil
    public var hasFollowUpChain: Bool = false
    public var isPromptFieldFocused: Bool = false
    public var promptFocusRequestID: Int = 0
    private var promptHistoryCursor: Int? = nil
    private var stashedPromptDraft: String = ""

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
    private var debounceTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?
    private var copiedResetTask: Task<Void, Never>?
    private var lastAutoSessionSignature: (signature: String, date: Date)?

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
    public var onViewModeChanged: (@MainActor () -> Void)?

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

    // MARK: - Session Lifecycle

    public func startSession(capturedText: String?) {
        debounceTask?.cancel()
        debounceTask = nil
        cancelStreaming()
        errorMessage = nil
        toastMessage = nil
        usedAI = false
        activeModelLabel = nil
        activeProviderUsed = nil
        usedFallbackModel = false
        fallbackNotice = nil
        servedFromCache = false
        lastRequestTokens = nil
        isBudgetPausedBannerVisible = false
        awaitingManualAI = false
        showNormalizerBreakdown = false
        customPromptInput = ""
        activeCustomInstruction = nil
        hasFollowUpChain = false
        promptHistoryCursor = nil
        stashedPromptDraft = ""

        selectedTone = settings.defaultTone
        selectedPronoun = settings.defaultPronoun
        selectedTaarof = settings.defaultTaarof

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

        // Instant deterministic offline normalization (< 5 ms)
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
            applyCachedRefinement(cached)
            return
        }

        if settings.manualAIOnly {
            awaitingManualAI = true
            return
        }

        let now = Date()
        let signature = "\(normResult.normalizedText)|\(selectedTone.rawValue)|\(selectedPronoun.rawValue)|\(selectedTaarof.rawValue)"
        if let last = lastAutoSessionSignature,
           last.signature == signature,
           now.timeIntervalSince(last.date) < 3.0 {
            return
        }
        lastAutoSessionSignature = (signature, now)

        runAIRefinement(isAutomatic: true, bypassCache: false, bypassBudget: false)
    }

    public func updateScratchpadText(_ newValue: String) {
        refinedText = newValue
        if isScratchpadMode {
            originalText = newValue
        } else {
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
        debounceTask?.cancel()
        debounceTask = nil
        cancelStreaming()
        errorMessage = nil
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
        if settings.normalizeOnlyMode { settings.normalizeOnlyMode = false }
        selectedTone = tone
        if activeModifiers.contains(.proofreadOnly) {
            activeModifiers.remove(.proofreadOnly)
        }
        activeCustomInstruction = nil
        hasFollowUpChain = false
        scheduleDebouncedAIRerun()
    }

    public func selectPronoun(_ pronoun: PronounLevel) {
        if settings.normalizeOnlyMode { settings.normalizeOnlyMode = false }
        selectedPronoun = pronoun
        activeCustomInstruction = nil
        hasFollowUpChain = false
        scheduleDebouncedAIRerun()
    }

    public func selectTaarof(_ taarof: TaarofLevel) {
        if settings.normalizeOnlyMode { settings.normalizeOnlyMode = false }
        selectedTaarof = taarof
        activeCustomInstruction = nil
        hasFollowUpChain = false
        scheduleDebouncedAIRerun()
    }

    public func toggleModifier(_ modifier: QuickModifier) {
        if settings.normalizeOnlyMode { settings.normalizeOnlyMode = false }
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

        if settings.normalizeOnlyMode { settings.normalizeOnlyMode = false }
        recentPrompts.record(trimmed)
        promptHistoryCursor = nil
        stashedPromptDraft = ""
        customPromptInput = ""
        activeCustomInstruction = trimmed

        let isDraft = isScratchpadMode && refinedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if !isDraft {
            hasFollowUpChain = true
        }

        runAIRefinement(
            isAutomatic: false,
            bypassCache: false,
            bypassBudget: false,
            customInstruction: trimmed,
            isDraftFromPrompt: isDraft
        )
    }

    public func resetCustomInstructions() {
        debounceTask?.cancel()
        debounceTask = nil
        cancelStreaming()
        activeCustomInstruction = nil
        hasFollowUpChain = false
        customPromptInput = ""
        promptHistoryCursor = nil
        stashedPromptDraft = ""
        errorMessage = nil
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
            runAIRefinement(isAutomatic: false, bypassCache: false, bypassBudget: false)
        }
    }

    public func runAIRefinement(
        isAutomatic: Bool = false,
        bypassCache: Bool = false,
        bypassBudget: Bool = false,
        customInstruction: String? = nil,
        isDraftFromPrompt: Bool = false
    ) {
        debounceTask?.cancel()
        debounceTask = nil
        cancelStreaming()
        if settings.normalizeOnlyMode { settings.normalizeOnlyMode = false }
        errorMessage = nil
        fallbackNotice = nil
        servedFromCache = false
        isBudgetPausedBannerVisible = false
        awaitingManualAI = false
        showNormalizerBreakdown = false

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
            sourceText = ""
            guardInputText = activeInstruction
        } else if let activeInstruction {
            let current = activeResultText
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
            applyCachedRefinement(cached)
            return
        }

        let maxTokens = TokenEstimator.recommendedMaxOutputTokens(
            forInput: guardInputText,
            ceiling: settings.maxOutputTokens,
            isDraftFromPrompt: effectiveIsDraft
        )
        let fullChain = settings.buildExecutionChain(keychain: keychain, maxOutputTokens: maxTokens, localOnly: false)

        if fullChain.isEmpty {
            errorMessage = LLMError.missingAPIKey(settings.selectedProvider).localizedMessage(for: settings.appLanguage)
            return
        }

        if isAutomatic && circuitBreaker.isGlobalAutoPaused() {
            let remaining = circuitBreaker.globalPauseRemainingSeconds()
            errorMessage = LLMError.circuitBreakerOpen(remaining).localizedMessage(for: settings.appLanguage)
            return
        }

        if !isAutomatic {
            circuitBreaker.resetGlobalAutoPause()
        }

        usageTracker.ensureCurrentDay()
        let localChain = settings.buildExecutionChain(keychain: keychain, maxOutputTokens: maxTokens, localOnly: true)
        let signature = "\(sourceText)|\(selectedTone.rawValue)|\(selectedPronoun.rawValue)|\(selectedTaarof.rawValue)|\(activeModifiers.map(\.rawValue).sorted().joined(separator: ","))|\(activeInstruction ?? "")|\(effectiveIsDraft)"

        let decision = requestGuard.evaluate(
            inputText: guardInputText,
            signature: signature,
            isAutomatic: isAutomatic,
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
            errorMessage = LLMError.inputTooLong(actual, limit).localizedMessage(for: settings.appLanguage)
            return
        case .blockedRateLimit(let wait):
            errorMessage = LLMError.rateLimitGuard(wait).localizedMessage(for: settings.appLanguage)
            return
        case .blockedLoopDetected:
            errorMessage = LLMError.loopDetected.localizedMessage(for: settings.appLanguage)
            return
        case .softBudgetReached(let used, let budget):
            if !localChain.isEmpty {
                chainToExecute = localChain
                fallbackNotice = settings.appLanguage == .persian
                    ? "سقف ابری پر شد — ادامه با Ollama محلی"
                    : "Cloud budget reached — using local Ollama"
            } else {
                budgetBannerCounts = (used, budget)
                isBudgetPausedBannerVisible = true
                return
            }
        }

        requestGuard.recordDispatched(signature: signature, isAutomatic: isAutomatic)

        let systemPrompt = presetManager.buildSystemPrompt(for: request, catalog: presetCatalog)

        isStreaming = true
        usedAI = true
        lastRequestTokens = nil
        var accumulated = ""
        var currentConfig = chainToExecute[0]
        var currentIsFallback = false

        activeTask = Task { [weak self] in
            guard let self else { return }
            do {
                let eventStream = resilientLLM.streamWithFallback(
                    request: request,
                    systemPrompt: systemPrompt,
                    chain: chainToExecute,
                    keychain: keychain,
                    firstTokenTimeoutSeconds: settings.firstTokenTimeoutSeconds > 0 ? settings.firstTokenTimeoutSeconds : nil
                )

                for try await event in eventStream {
                    try Task.checkCancellation()
                    switch event {
                    case .attemptStarted(let config, let attemptIndex, _):
                        accumulated = ""
                        currentConfig = config
                        currentIsFallback = attemptIndex > 0
                        self.activeModelLabel = config.model
                        self.activeProviderUsed = config.provider
                        self.usedFallbackModel = currentIsFallback
                    case .failedOver(let from, let to, _):
                        accumulated = ""
                        self.fallbackNotice = self.settings.appLanguage == .persian
                            ? "تغییر خودکار از \(from.model) به \(to.model)"
                            : "Switched from \(from.model) to \(to.model)"
                    case .textDelta(let chunk):
                        accumulated += chunk
                        let cleanedPreview = LLMOutputCleaner.clean(accumulated)
                        self.refinedText = cleanedPreview
                        self.recomputeDiff()
                    case .usage(let usage):
                        self.lastRequestTokens = usage
                        self.usageTracker.recordUsage(
                            usage,
                            provider: currentConfig.provider,
                            usedFallback: currentIsFallback
                        )
                    }
                }

                let cleanedFinal = LLMOutputCleaner.clean(accumulated)
                let finalOutput: String
                if PersianNormalizer.containsPersian(cleanedFinal) {
                    let postPass = normalizer.normalize(cleanedFinal, options: settings.normalizerOptions)
                    finalOutput = postPass.normalizedText
                } else {
                    finalOutput = cleanedFinal
                }

                if request.modifiers.contains(.proofreadOnly),
                   request.customInstruction == nil,
                   !request.isDraftFromPrompt,
                   !RefinementGuard.isAcceptableProofread(original: sourceText, revised: finalOutput) {
                    self.refinedText = sourceText
                    self.lastResultText = sourceText
                    self.isStreaming = false
                    self.recomputeDiff()
                    self.errorMessage = self.settings.appLanguage == .persian
                        ? "مدل به‌جای اصلاح خطا، متن را بازنویسی کرد؛ برای حفظ متن شما فقط اصلاحات آفلاین اعمال شد. (⌘R برای تلاش دوباره)"
                        : "The model rewrote the text instead of only fixing errors, so only the offline fixes were applied. Press ⌘R to retry."
                    return
                }
                self.refinedText = finalOutput
                self.lastResultText = finalOutput
                self.isStreaming = false
                self.recomputeDiff()

                self.responseCache.set(
                    CachedRefinement(
                        text: finalOutput,
                        modelUsed: currentConfig.model,
                        providerUsed: currentConfig.provider,
                        usedFallback: currentIsFallback
                    ),
                    for: cacheKey
                )
            } catch is CancellationError {
                self.isStreaming = false
            } catch let error as LLMError {
                self.isStreaming = false
                if error != .cancelled {
                    self.errorMessage = error.localizedMessage(for: self.settings.appLanguage)
                }
            } catch {
                self.isStreaming = false
                self.errorMessage = error.localizedDescription
            }
        }
    }

    public func cancelStreaming() {
        debounceTask?.cancel()
        debounceTask = nil
        activeTask?.cancel()
        activeTask = nil
        isStreaming = false
    }

    public func acceptAndReplace() {
        let output = activeResultText
        guard !output.isEmpty else {
            onClosePanel?()
            return
        }
        cancelStreaming()
        lastResultText = output
        recordEditHistory(output: output)

        if isScratchpadMode {
            onCopyToClipboard?(output)
            showToast(L10n.copiedToast(settings.appLanguage))
            triggerCopiedFeedback()
            return
        }

        Task { [weak self] in
            guard let self else { return }
            await self.onReplaceInPlace?(output)
        }
    }

    public func copyActiveResult() {
        let output = activeResultText
        guard !output.isEmpty else { return }
        lastResultText = output
        recordEditHistory(output: output)
        onCopyToClipboard?(output)
        showToast(L10n.copiedToast(settings.appLanguage))
        triggerCopiedFeedback()
    }

    public func openHistoryItem(_ item: EditHistoryItem) {
        debounceTask?.cancel()
        debounceTask = nil
        cancelStreaming()
        errorMessage = nil
        toastMessage = nil
        activeModelLabel = nil
        activeProviderUsed = nil
        usedFallbackModel = false
        fallbackNotice = nil
        servedFromCache = false
        lastRequestTokens = nil
        isBudgetPausedBannerVisible = false
        awaitingManualAI = false
        showNormalizerBreakdown = false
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

    private func applyCachedRefinement(_ cached: CachedRefinement) {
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
            applyCachedRefinement(cached)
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
        runAIRefinement(isAutomatic: false, bypassCache: false, bypassBudget: false)
    }

    private func showToast(_ message: String) {
        toastTask?.cancel()
        toastMessage = message
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled else { return }
            self?.toastMessage = nil
        }
    }
}

@Observable
@MainActor
public final class SettingsUIState {
    public enum SettingsTab: String, CaseIterable, Identifiable {
        case general
        case aiProvider
        case normalizer
        case presets

        public var id: String { rawValue }
    }

    public var selectedTab: SettingsTab = .general
    public var launchAtLogin: Bool = false
    public var launchError: String?
    public var isRecordingHotkey: Bool = false
    public var keyMonitor: Any?

    public var apiKeyInput: String = ""
    public var hasSavedKey: Bool = false
    public var revealAPIKey: Bool = false
    public var customModelInput: String = ""
    public var ollamaModels: [String] = []
    public var isTesting: Bool = false
    public var testStatusMessage: String?
    public var testSucceeded: Bool?
    public var isTestingFallbackID: UUID?
    public var fallbackTestMessage: String?

    public var samplePreviewInput: String = "سلام ,من برنامه نویس هستم و 3 كتاب در https://viramatn.ir مي خوانم ?"
    public var presetsStatusNote: String?
    public var selectedPresetSection: PresetSection = .tones
    public var basePromptDraft: String = ""
    public var selectedPresetEntryID: String?
    public var entryInstructionDraft: String = ""
    public var accessibilityPollTask: Task<Void, Never>?

    public init() {}
}

@Observable
@MainActor
public final class OnboardingUIState {
    public var currentStep: Int = 0
    public var selectedProvider: LLMProviderKind = .gemini
    public var apiKeyInput: String = ""
    public var revealAPIKey: Bool = false
    public var testResult: String?
    public var isTesting: Bool = false
    public var pollTask: Task<Void, Never>?

    public init() {}
}
