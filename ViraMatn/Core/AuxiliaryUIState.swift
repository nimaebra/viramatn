import Foundation
import Observation

@Observable
@MainActor
public final class SettingsUIState {
    public enum SettingsTab: String, CaseIterable, Identifiable, Sendable {
        case essentials
        case general
        case normalizer
        case usage
        case presets

        public static let basic: [SettingsTab] = [.essentials, .general]
        public static let advanced: [SettingsTab] = [.normalizer, .usage, .presets]

        public var id: String { rawValue }
    }

    public var selectedTab: SettingsTab = .essentials
    public var launchAtLogin: Bool = false
    public var launchError: String?
    public var isRecordingHotkey: Bool = false
    public var keyMonitor: Any?

    public var apiKeyInput: String = ""
    public var hasSavedKey: Bool = false
    public var revealAPIKey: Bool = false
    public var customModelInput: String = ""
    public var isTypingModel: Bool = false
    public var ollamaModels: [String] = []
    public var isTesting: Bool = false
    public var testStatusMessage: String?
    public var testSucceeded: Bool?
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
    public var pollTask: Task<Void, Never>?

    public init() {}
}
