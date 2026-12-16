import Foundation
import Observation

@Observable
@MainActor
public final class RecentPromptsStore {
    public static let defaultMaxEntries = 8
    public static let maxPromptLength = 500

    private let defaults: UserDefaults
    private let storageKey = "viramatn.recentCustomPrompts"
    private let maxEntries: Int

    public private(set) var prompts: [String]

    public init(defaults: UserDefaults = .standard, maxEntries: Int = RecentPromptsStore.defaultMaxEntries) {
        self.defaults = defaults
        self.maxEntries = max(1, maxEntries)
        if let saved = defaults.stringArray(forKey: storageKey) {
            self.prompts = Array(saved.prefix(self.maxEntries))
        } else {
            self.prompts = []
        }
    }

    public func record(_ rawPrompt: String) {
        let trimmed = rawPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= Self.maxPromptLength else {
            return
        }

        prompts.removeAll {
            $0.compare(trimmed, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
        }
        prompts.insert(trimmed, at: 0)

        if prompts.count > maxEntries {
            prompts = Array(prompts.prefix(maxEntries))
        }
        persist()
    }

    public func remove(_ prompt: String) {
        prompts.removeAll { $0 == prompt }
        persist()
    }

    public func clear() {
        prompts.removeAll()
        defaults.removeObject(forKey: storageKey)
    }

    private func persist() {
        defaults.set(prompts, forKey: storageKey)
    }
}
