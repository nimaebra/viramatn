import Foundation
import Observation

@Observable
@MainActor
public final class AppSettings {
    private enum Keys {
        static let appLanguage = "viramatn.appLanguage"
        static let hasCompletedOnboarding = "viramatn.hasCompletedOnboarding"
        static let hotkey = "viramatn.hotkey"
        static let normalizerOptions = "viramatn.normalizerOptions"
        static let defaultTone = "viramatn.defaultTone"
        static let defaultPronoun = "viramatn.defaultPronoun"
        static let defaultTaarof = "viramatn.defaultTaarof"
        static let selectedProvider = "viramatn.selectedProvider"
        static let modelOverrides = "viramatn.modelOverrides"
        static let customBaseURL = "viramatn.customBaseURL"
        static let ollamaBaseURL = "viramatn.ollamaBaseURL"
        static let showFloatingBadgeWhileTyping = "viramatn.showFloatingBadgeWhileTyping"
        static let showSelectionButton = "viramatn.showSelectionButton"
        static let autoOpenOnPersianSelection = "viramatn.autoOpenOnPersianSelection"
        static let showInDock = "viramatn.showInDock"
        static let fallbackModels = "viramatn.fallbackModels"
        static let firstTokenTimeoutSeconds = "viramatn.firstTokenTimeoutSeconds"
        static let manualAIOnly = "viramatn.manualAIOnly"
        static let dailyTokenBudget = "viramatn.dailyTokenBudget"
        static let maxInputCharacters = "viramatn.maxInputCharacters"
        static let maxRequestsPerMinute = "viramatn.maxRequestsPerMinute"
        static let maxOutputTokens = "viramatn.maxOutputTokens"
        static let normalizeOnlyMode = "viramatn.normalizeOnlyMode"
        static let automaticallyCheckForUpdates = "viramatn.automaticallyCheckForUpdates"
        static let lastUpdateCheckTimestamp = "viramatn.lastUpdateCheckTimestamp"
    }

    private let defaults: UserDefaults

    public var appLanguage: AppLanguage {
        didSet { saveString(appLanguage.rawValue, forKey: Keys.appLanguage) }
    }

    public var hasCompletedOnboarding: Bool {
        didSet { defaults.set(hasCompletedOnboarding, forKey: Keys.hasCompletedOnboarding) }
    }

    public var hotkey: HotkeyBinding {
        didSet { saveCodable(hotkey, forKey: Keys.hotkey) }
    }

    public var normalizerOptions: NormalizerOptions {
        didSet { saveCodable(normalizerOptions, forKey: Keys.normalizerOptions) }
    }

    public var defaultTone: ToneMode {
        didSet { saveString(defaultTone.rawValue, forKey: Keys.defaultTone) }
    }

    public var defaultPronoun: PronounLevel {
        didSet { saveString(defaultPronoun.rawValue, forKey: Keys.defaultPronoun) }
    }

    public var defaultTaarof: TaarofLevel {
        didSet { saveString(defaultTaarof.rawValue, forKey: Keys.defaultTaarof) }
    }

    public var selectedProvider: LLMProviderKind {
        didSet { saveString(selectedProvider.rawValue, forKey: Keys.selectedProvider) }
    }

    public var modelOverrides: [String: String] {
        didSet { saveCodable(modelOverrides, forKey: Keys.modelOverrides) }
    }

    public var customBaseURL: String {
        didSet { saveString(customBaseURL, forKey: Keys.customBaseURL) }
    }

    public var ollamaBaseURL: String {
        didSet { saveString(ollamaBaseURL, forKey: Keys.ollamaBaseURL) }
    }

    public var showFloatingBadgeWhileTyping: Bool {
        didSet { defaults.set(showFloatingBadgeWhileTyping, forKey: Keys.showFloatingBadgeWhileTyping) }
    }

    public var showSelectionButton: Bool {
        didSet { defaults.set(showSelectionButton, forKey: Keys.showSelectionButton) }
    }

    /// The two stored switches as the one choice shown in Settings.
    public var selectionBehavior: SelectionBehavior {
        get { autoOpenOnPersianSelection ? .openCard : (showSelectionButton ? .button : .nothing) }
        set {
            autoOpenOnPersianSelection = newValue == .openCard
            showSelectionButton = newValue == .button
        }
    }

    public var autoOpenOnPersianSelection: Bool {
        didSet { defaults.set(autoOpenOnPersianSelection, forKey: Keys.autoOpenOnPersianSelection) }
    }

    public var showInDock: Bool {
        didSet { defaults.set(showInDock, forKey: Keys.showInDock) }
    }

    public var fallbackModels: [FallbackModelEntry] {
        didSet { saveCodable(fallbackModels, forKey: Keys.fallbackModels) }
    }

    public var firstTokenTimeoutSeconds: TimeInterval {
        didSet { defaults.set(firstTokenTimeoutSeconds, forKey: Keys.firstTokenTimeoutSeconds) }
    }

    public var manualAIOnly: Bool {
        didSet { defaults.set(manualAIOnly, forKey: Keys.manualAIOnly) }
    }

    public var dailyTokenBudget: Int {
        didSet { defaults.set(dailyTokenBudget, forKey: Keys.dailyTokenBudget) }
    }

    public var maxInputCharacters: Int {
        didSet { defaults.set(maxInputCharacters, forKey: Keys.maxInputCharacters) }
    }

    public var maxRequestsPerMinute: Int {
        didSet { defaults.set(maxRequestsPerMinute, forKey: Keys.maxRequestsPerMinute) }
    }

    public var maxOutputTokens: Int {
        didSet { defaults.set(maxOutputTokens, forKey: Keys.maxOutputTokens) }
    }

    public var automaticallyCheckForUpdates: Bool {
        didSet { defaults.set(automaticallyCheckForUpdates, forKey: Keys.automaticallyCheckForUpdates) }
    }

    public var normalizeOnlyMode: Bool {
        didSet { defaults.set(normalizeOnlyMode, forKey: Keys.normalizeOnlyMode) }
    }

    public var lastUpdateCheckTimestamp: TimeInterval {
        didSet { defaults.set(lastUpdateCheckTimestamp, forKey: Keys.lastUpdateCheckTimestamp) }
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.appLanguage = defaults.string(forKey: Keys.appLanguage).flatMap(AppLanguage.init(rawValue:)) ?? .persian
        self.hasCompletedOnboarding = defaults.bool(forKey: Keys.hasCompletedOnboarding)
        self.hotkey = Self.loadCodable(HotkeyBinding.self, from: defaults, forKey: Keys.hotkey) ?? .default
        self.normalizerOptions = Self.loadCodable(NormalizerOptions.self, from: defaults, forKey: Keys.normalizerOptions) ?? .default
        self.defaultTone = defaults.string(forKey: Keys.defaultTone).flatMap(ToneMode.init(rawValue:)) ?? .formal
        self.defaultPronoun = defaults.string(forKey: Keys.defaultPronoun).flatMap(PronounLevel.init(rawValue:)) ?? .politeYou
        self.defaultTaarof = defaults.string(forKey: Keys.defaultTaarof).flatMap(TaarofLevel.init(rawValue:)) ?? .balanced
        self.selectedProvider = defaults.string(forKey: Keys.selectedProvider).flatMap(LLMProviderKind.init(rawValue:)) ?? .gemini
        self.modelOverrides = Self.loadCodable([String: String].self, from: defaults, forKey: Keys.modelOverrides) ?? [:]
        self.customBaseURL = defaults.string(forKey: Keys.customBaseURL) ?? LLMProviderKind.custom.defaultBaseURL
        self.ollamaBaseURL = defaults.string(forKey: Keys.ollamaBaseURL) ?? LLMProviderKind.ollama.defaultBaseURL
        self.showFloatingBadgeWhileTyping = defaults.object(forKey: Keys.showFloatingBadgeWhileTyping) == nil
            ? true
            : defaults.bool(forKey: Keys.showFloatingBadgeWhileTyping)
        self.showSelectionButton = defaults.object(forKey: Keys.showSelectionButton) as? Bool ?? true
        self.autoOpenOnPersianSelection = defaults.object(forKey: Keys.autoOpenOnPersianSelection) == nil
            ? false
            : defaults.bool(forKey: Keys.autoOpenOnPersianSelection)
        self.showInDock = defaults.object(forKey: Keys.showInDock) == nil
            ? true
            : defaults.bool(forKey: Keys.showInDock)
        self.fallbackModels = Self.loadCodable([FallbackModelEntry].self, from: defaults, forKey: Keys.fallbackModels) ?? []
        self.firstTokenTimeoutSeconds = defaults.object(forKey: Keys.firstTokenTimeoutSeconds) == nil
            ? 8.0
            : defaults.double(forKey: Keys.firstTokenTimeoutSeconds)
        self.manualAIOnly = defaults.bool(forKey: Keys.manualAIOnly)
        self.dailyTokenBudget = defaults.object(forKey: Keys.dailyTokenBudget) == nil
            ? 100_000
            : defaults.integer(forKey: Keys.dailyTokenBudget)
        self.maxInputCharacters = defaults.object(forKey: Keys.maxInputCharacters) == nil
            ? 4_000
            : defaults.integer(forKey: Keys.maxInputCharacters)
        self.maxRequestsPerMinute = defaults.object(forKey: Keys.maxRequestsPerMinute) == nil
            ? 12
            : defaults.integer(forKey: Keys.maxRequestsPerMinute)
        self.maxOutputTokens = defaults.object(forKey: Keys.maxOutputTokens) == nil
            ? 4_096
            : defaults.integer(forKey: Keys.maxOutputTokens)
        self.automaticallyCheckForUpdates = defaults.object(forKey: Keys.automaticallyCheckForUpdates) == nil
            ? true
            : defaults.bool(forKey: Keys.automaticallyCheckForUpdates)
        self.normalizeOnlyMode = defaults.object(forKey: Keys.normalizeOnlyMode) as? Bool ?? false
        self.lastUpdateCheckTimestamp = defaults.double(forKey: Keys.lastUpdateCheckTimestamp)
        replaceRetiredModels()
    }

    /// Moves saved choices off models their provider has shut down, so requests keep working.
    private func replaceRetiredModels() {
        let overrides = modelOverrides.reduce(into: modelOverrides) { result, entry in
            guard let provider = LLMProviderKind(rawValue: entry.key) else { return }
            result[entry.key] = provider.currentModel(for: entry.value, baseURL: baseURL(for: provider))
        }
        // Property observers do not run during init, so save explicitly.
        if overrides != modelOverrides {
            modelOverrides = overrides
            saveCodable(overrides, forKey: Keys.modelOverrides)
        }
        let fallbacks = fallbackModels.map { entry in
            var updated = entry
            updated.model = entry.provider.currentModel(for: entry.model, baseURL: baseURL(for: entry.provider))
            return updated
        }
        if fallbacks != fallbackModels {
            fallbackModels = fallbacks
            saveCodable(fallbacks, forKey: Keys.fallbackModels)
        }
    }

    public func model(for provider: LLMProviderKind) -> String {
        let override = modelOverrides[provider.rawValue]?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let override, !override.isEmpty {
            return override
        }
        return provider.defaultModel
    }

    public func setModel(_ model: String, for provider: LLMProviderKind) {
        var updated = modelOverrides
        updated[provider.rawValue] = model
        modelOverrides = updated
    }

    public func baseURL(for provider: LLMProviderKind) -> String {
        switch provider {
        case .ollama:
            let trimmed = ollamaBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? provider.defaultBaseURL : trimmed
        case .custom:
            let trimmed = customBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? provider.defaultBaseURL : trimmed
        default:
            return provider.defaultBaseURL
        }
    }

    public func configuration(
        for provider: LLMProviderKind,
        model overrideModel: String? = nil,
        maxOutputTokens: Int? = nil
    ) -> LLMConfiguration {
        let resolvedModel: String
        if let trimmed = overrideModel?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty {
            resolvedModel = trimmed
        } else {
            resolvedModel = model(for: provider)
        }
        return LLMConfiguration(
            provider: provider,
            baseURL: baseURL(for: provider),
            model: resolvedModel,
            timeoutSeconds: 45,
            firstTokenTimeoutSeconds: firstTokenTimeoutSeconds > 0 ? firstTokenTimeoutSeconds : nil,
            maxOutputTokens: maxOutputTokens ?? (self.maxOutputTokens > 0 ? self.maxOutputTokens : nil)
        )
    }

    public func currentLLMConfiguration(maxOutputTokens: Int? = nil) -> LLMConfiguration {
        configuration(for: selectedProvider, model: nil, maxOutputTokens: maxOutputTokens)
    }

    public func isProviderConfigured(_ provider: LLMProviderKind, keychain: APIKeyStoring = KeychainStore()) -> Bool {
        if !provider.requiresAPIKey {
            return true
        }
        return keychain.hasAPIKey(for: provider)
    }

    public func buildExecutionChain(
        keychain: APIKeyStoring = KeychainStore(),
        maxOutputTokens: Int? = nil,
        localOnly: Bool = false
    ) -> [LLMConfiguration] {
        var result: [LLMConfiguration] = []
        var seen: Set<String> = []

        func appendIfEligible(_ provider: LLMProviderKind, modelName: String?) {
            if localOnly && provider != .ollama {
                return
            }
            guard isProviderConfigured(provider, keychain: keychain) else {
                return
            }
            let cfg = configuration(for: provider, model: modelName, maxOutputTokens: maxOutputTokens)
            let dedupKey = "\(cfg.provider.rawValue)|\(cfg.baseURL)|\(cfg.model)"
            if seen.insert(dedupKey).inserted {
                result.append(cfg)
            }
        }

        appendIfEligible(selectedProvider, modelName: nil)

        for entry in fallbackModels where entry.isEnabled {
            appendIfEligible(entry.provider, modelName: entry.model)
        }

        return result
    }

    public func isProviderReady(keychain: APIKeyStoring = KeychainStore()) -> Bool {
        if isProviderConfigured(selectedProvider, keychain: keychain) {
            return true
        }
        return fallbackModels.contains { entry in
            entry.isEnabled && isProviderConfigured(entry.provider, keychain: keychain)
        }
    }

    private func saveString(_ value: String, forKey key: String) {
        defaults.set(value, forKey: key)
    }

    private func saveCodable<T: Encodable>(_ value: T, forKey key: String) {
        if let data = try? JSONEncoder().encode(value) {
            defaults.set(data, forKey: key)
        }
    }

    private static func loadCodable<T: Decodable>(_ type: T.Type, from defaults: UserDefaults, forKey key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
