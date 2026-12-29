import Foundation
import SwiftUI

public enum AppLanguage: String, Codable, Sendable, CaseIterable, Identifiable {
    case persian = "fa"
    case english = "en"

    public var id: String { rawValue }

    public var layoutDirection: LayoutDirection {
        switch self {
        case .persian: .rightToLeft
        case .english: .leftToRight
        }
    }

    public var displayName: String {
        switch self {
        case .persian: "فارسی"
        case .english: "English"
        }
    }
}

public enum DigitConversionMode: String, Codable, Sendable, CaseIterable, Identifiable {
    case none
    case toPersian
    case toLatin

    public var id: String { rawValue }
}

public struct NormalizerOptions: Codable, Sendable, Equatable {
    public var normalizeCharacters: Bool
    public var fixHalfSpace: Bool
    public var fixPunctuation: Bool
    public var digitConversion: DigitConversionMode

    public init(
        normalizeCharacters: Bool = true,
        fixHalfSpace: Bool = true,
        fixPunctuation: Bool = true,
        digitConversion: DigitConversionMode = .toPersian
    ) {
        self.normalizeCharacters = normalizeCharacters
        self.fixHalfSpace = fixHalfSpace
        self.fixPunctuation = fixPunctuation
        self.digitConversion = digitConversion
    }

    public static let `default` = NormalizerOptions()
}

public struct NormalizerStats: Codable, Sendable, Equatable {
    public var zwnjFixes: Int
    public var charFixes: Int
    public var punctuationFixes: Int
    public var digitFixes: Int

    public init(
        zwnjFixes: Int = 0,
        charFixes: Int = 0,
        punctuationFixes: Int = 0,
        digitFixes: Int = 0
    ) {
        self.zwnjFixes = zwnjFixes
        self.charFixes = charFixes
        self.punctuationFixes = punctuationFixes
        self.digitFixes = digitFixes
    }

    public var totalFixes: Int {
        zwnjFixes + charFixes + punctuationFixes + digitFixes
    }
}

public struct NormalizerResult: Sendable, Equatable {
    public let originalText: String
    public let normalizedText: String
    public let stats: NormalizerStats

    public init(originalText: String, normalizedText: String, stats: NormalizerStats) {
        self.originalText = originalText
        self.normalizedText = normalizedText
        self.stats = stats
    }
}

public enum ToneMode: String, Codable, Sendable, CaseIterable, Identifiable {
    case colloquial
    case friendly
    case formal
    case administrative

    public var id: String { rawValue }

    public var shortcutIndex: Int {
        switch self {
        case .colloquial: 1
        case .friendly: 2
        case .formal: 3
        case .administrative: 4
        }
    }
}

public enum PronounLevel: String, Codable, Sendable, CaseIterable, Identifiable {
    case informalYou
    case politeYou
    case respectful

    public var id: String { rawValue }
}

public enum TaarofLevel: String, Codable, Sendable, CaseIterable, Identifiable {
    case minimal
    case balanced
    case polite

    public var id: String { rawValue }
}

public enum QuickModifier: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case proofreadOnly
    case shorter
    case naturalFlow

    public var id: String { rawValue }
}

public struct RefinementRequest: Sendable, Equatable {
    public let text: String
    public let tone: ToneMode
    public let pronoun: PronounLevel
    public let taarof: TaarofLevel
    public let modifiers: Set<QuickModifier>
    public let customInstruction: String?
    public let isDraftFromPrompt: Bool

    public var recommendedTemperature: Double {
        if isDraftFromPrompt {
            return 0.5
        }
        if customInstruction != nil {
            return 0.3
        }
        return modifiers.contains(.proofreadOnly) ? 0.1 : 0.3
    }

    public init(
        text: String,
        tone: ToneMode,
        pronoun: PronounLevel,
        taarof: TaarofLevel,
        modifiers: Set<QuickModifier> = [],
        customInstruction: String? = nil,
        isDraftFromPrompt: Bool = false
    ) {
        self.text = text
        self.tone = tone
        self.pronoun = pronoun
        self.taarof = taarof
        self.modifiers = modifiers
        self.customInstruction = customInstruction
        self.isDraftFromPrompt = isDraftFromPrompt
    }
}

public enum LLMProviderKind: String, Codable, Sendable, CaseIterable, Identifiable {
    case gemini
    case groq
    case openRouter
    case deepSeek
    case ollama
    case custom

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .gemini: "Google Gemini"
        case .groq: "Groq"
        case .openRouter: "OpenRouter"
        case .deepSeek: "DeepSeek"
        case .ollama: "\u{2066}Ollama\u{2069} (محلی / آفلاین)"
        case .custom: "Custom (OpenAI-Compatible)"
        }
    }

    public func localizedName(for language: AppLanguage) -> String {
        switch (self, language) {
        case (.ollama, .persian): "\u{2066}Ollama\u{2069} (محلی / آفلاین)"
        case (.ollama, .english): "Ollama (Local / Offline)"
        case (.custom, .persian): "سفارشی (سازگار با \u{2066}OpenAI\u{2069})"
        case (.custom, .english): "Custom (OpenAI-Compatible)"
        default: displayName
        }
    }

    /// Provider facts live in `shared/providers.json`; `GeneratedProviders` is generated from it.
    public var metadata: ProviderMetadata {
        guard let metadata = GeneratedProviders.all[rawValue] else {
            preconditionFailure("shared/providers.json has no entry for \(rawValue)")
        }
        return metadata
    }

    public var defaultBaseURL: String { metadata.defaultBaseURL }
    public var defaultModel: String { metadata.defaultModel }
    public var recommendedModels: [String] { metadata.recommendedModels }
    public var requiresAPIKey: Bool { metadata.requiresAPIKey }
    public var supportsCustomBaseURL: Bool { metadata.supportsCustomBaseURL }
    public var apiKeyHelpURL: URL? { metadata.apiKeyHelpURL.flatMap(URL.init(string:)) }

    /// Replaces a model its provider has shut down with that provider's successor.
    /// A custom endpoint may still serve the old name, so there it only applies to the default (OpenAI) URL.
    public func currentModel(for model: String, baseURL: String) -> String {
        if self == .custom && baseURL != defaultBaseURL { return model }
        return metadata.retiredModels[model] ?? model
    }
}

public struct ProviderMetadata: Sendable, Equatable {
    public let defaultBaseURL: String
    public let defaultModel: String
    public let recommendedModels: [String]
    public let requiresAPIKey: Bool
    public let supportsCustomBaseURL: Bool
    public let apiKeyHelpURL: String?
    public let modelParameters: [String: ModelParameters]
    public let retiredModels: [String: String]
}

/// Request parameters that keep a model's hidden reasoning as short as the provider allows.
public struct ModelParameters: Sendable, Equatable {
    public let reasoningEffort: String?
    public let includeReasoning: Bool?
    public let thinking: String?

    public init(reasoningEffort: String? = nil, includeReasoning: Bool? = nil, thinking: String? = nil) {
        self.reasoningEffort = reasoningEffort
        self.includeReasoning = includeReasoning
        self.thinking = thinking
    }

    /// Hidden reasoning counts against the provider's output limit, so leave room for it
    /// unless the model is known not to reason.
    public var reasoningHeadroomTokens: Int {
        reasoningEffort == "none" || thinking == "disabled" ? 0 : 1_024
    }
}

public struct FallbackModelEntry: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public var provider: LLMProviderKind
    public var model: String
    public var isEnabled: Bool

    public init(
        id: UUID = UUID(),
        provider: LLMProviderKind,
        model: String,
        isEnabled: Bool = true
    ) {
        self.id = id
        self.provider = provider
        self.model = model
        self.isEnabled = isEnabled
    }
}

public struct TokenUsage: Codable, Sendable, Equatable {
    public let promptTokens: Int
    public let completionTokens: Int
    public let totalTokens: Int
    public let isEstimated: Bool

    public init(
        promptTokens: Int,
        completionTokens: Int,
        totalTokens: Int? = nil,
        isEstimated: Bool = false
    ) {
        let prompt = max(0, promptTokens)
        let completion = max(0, completionTokens)
        self.promptTokens = prompt
        self.completionTokens = completion
        self.totalTokens = max(0, totalTokens ?? (prompt + completion))
        self.isEstimated = isEstimated
    }
}

public struct LLMConfiguration: Sendable, Equatable {
    public let provider: LLMProviderKind
    public let baseURL: String
    public let model: String
    public let timeoutSeconds: TimeInterval
    public let firstTokenTimeoutSeconds: TimeInterval?
    public let maxOutputTokens: Int?

    public init(
        provider: LLMProviderKind,
        baseURL: String,
        model: String,
        timeoutSeconds: TimeInterval = 45,
        firstTokenTimeoutSeconds: TimeInterval? = 8,
        maxOutputTokens: Int? = nil
    ) {
        self.provider = provider
        self.baseURL = baseURL
        self.model = model
        self.timeoutSeconds = timeoutSeconds
        self.firstTokenTimeoutSeconds = firstTokenTimeoutSeconds
        self.maxOutputTokens = maxOutputTokens
    }
}

public enum LLMStreamEvent: Sendable, Equatable {
    case attemptStarted(config: LLMConfiguration, attemptIndex: Int, totalAttempts: Int)
    case textDelta(String)
    case usage(TokenUsage)
    case failedOver(from: LLMConfiguration, to: LLMConfiguration, reason: String)
}

public struct HotkeyBinding: Codable, Sendable, Equatable {
    public var keyCode: UInt32
    /// Carbon modifier bitmask (`cmdKey = 256`, `shiftKey = 512`, `optionKey = 2048`, `controlKey = 4096`).
    public var modifiers: UInt32

    public init(keyCode: UInt32, modifiers: UInt32) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    // Carbon virtual key codes & modifier masks:
    // kVK_Space = 49, kVK_ANSI_E = 14
    // cmdKey = 1 << 8 (256), shiftKey = 1 << 9 (512), optionKey = 1 << 11 (2048), controlKey = 1 << 12 (4096)
    public static let optionShiftSpace = HotkeyBinding(keyCode: 49, modifiers: 2048 | 512)
    public static let commandShiftE = HotkeyBinding(keyCode: 14, modifiers: 256 | 512)

    public static let `default` = optionShiftSpace

    public var displayString: String {
        var parts = ""
        if (modifiers & 4096) != 0 { parts += "⌃" }
        if (modifiers & 2048) != 0 { parts += "⌥" }
        if (modifiers & 512) != 0 { parts += "⇧" }
        if (modifiers & 256) != 0 { parts += "⌘" }
        parts += Self.keyLabel(for: keyCode)
        return parts
    }

    public static func keyLabel(for keyCode: UInt32) -> String {
        switch keyCode {
        case 0: "A"
        case 1: "S"
        case 2: "D"
        case 3: "F"
        case 4: "H"
        case 5: "G"
        case 6: "Z"
        case 7: "X"
        case 8: "C"
        case 9: "V"
        case 11: "B"
        case 12: "Q"
        case 13: "W"
        case 14: "E"
        case 15: "R"
        case 16: "Y"
        case 17: "T"
        case 18: "1"
        case 19: "2"
        case 20: "3"
        case 21: "4"
        case 22: "6"
        case 23: "5"
        case 25: "9"
        case 26: "7"
        case 28: "8"
        case 29: "0"
        case 31: "O"
        case 32: "U"
        case 34: "I"
        case 35: "P"
        case 36: "↩"
        case 37: "L"
        case 38: "J"
        case 40: "K"
        case 45: "N"
        case 46: "M"
        case 48: "⇥"
        case 49: "Space"
        case 53: "⎋"
        default: "Key(\(keyCode))"
        }
    }
}

/// What happens when Persian text is selected in an editable field.
public enum SelectionBehavior: String, CaseIterable, Identifiable, Sendable {
    case button
    case openCard
    case nothing

    public var id: String { rawValue }
}
