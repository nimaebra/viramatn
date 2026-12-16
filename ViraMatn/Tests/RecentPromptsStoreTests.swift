import Foundation
import Testing
@testable import ViraMatnCore

@Suite("RecentPromptsStore Tests")
struct RecentPromptsStoreTests {
    @MainActor
    @Test("Records, deduplicates case-insensitively, caps at 8, enforces length guard, persists, removes, and clears")
    func recordsDeduplicatesCapsAndPersists() {
        let suiteName = "viramatn.test.recentprompts.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = RecentPromptsStore(defaults: defaults)
        #expect(store.prompts.isEmpty)

        // Ignores empty / whitespace and overly long prompts
        store.record("   \n  ")
        store.record(String(repeating: "a", count: RecentPromptsStore.maxPromptLength + 1))
        #expect(store.prompts.isEmpty)

        for i in 1...10 {
            store.record("Prompt \(i)")
        }

        #expect(store.prompts.count == 8)
        #expect(store.prompts.first == "Prompt 10")
        #expect(store.prompts.last == "Prompt 3")

        // Case-insensitive duplicate moves to front without growing count
        store.record("  prompt 5 ")
        #expect(store.prompts.count == 8)
        #expect(store.prompts.first == "prompt 5")

        // Persistence reload
        let reloaded = RecentPromptsStore(defaults: defaults)
        #expect(reloaded.prompts == store.prompts)

        // Remove single item
        reloaded.remove("prompt 5")
        #expect(reloaded.prompts.count == 7)
        #expect(!reloaded.prompts.contains("prompt 5"))

        // Clear all
        reloaded.clear()
        #expect(reloaded.prompts.isEmpty)
        let afterClear = RecentPromptsStore(defaults: defaults)
        #expect(afterClear.prompts.isEmpty)
    }
}
