import Foundation
import Testing
@testable import ViraMatnCore

@Suite("EditHistory Tests")
struct EditHistoryTests {
    @MainActor
    @Test("Records, deduplicates, caps at 10, persists, and clears history")
    func recordsDeduplicatesCapsAndPersists() {
        let suiteName = "viramatn.test.history.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = EditHistoryStore(defaults: defaults, maxEntries: 10)
        #expect(store.items.isEmpty)

        for i in 1...12 {
            store.record(
                originalText: "متن اصلی \(i)",
                revisedText: "متن اصلاح‌شده \(i)",
                tone: .formal,
                usedAI: true,
                normalizerFixCount: i
            )
        }

        #expect(store.items.count == 10)
        #expect(store.items.first?.revisedText == "متن اصلاح‌شده 12")
        #expect(store.items.last?.revisedText == "متن اصلاح‌شده 3")

        // Recording a duplicate moves it to the top without increasing count
        store.record(
            originalText: "متن اصلی ۵",
            revisedText: "متن اصلاح‌شده 5",
            tone: .friendly,
            usedAI: false,
            normalizerFixCount: 1
        )
        #expect(store.items.count == 10)
        #expect(store.items.first?.revisedText == "متن اصلاح‌شده 5")

        // Reloading from UserDefaults preserves order and entries
        let reloaded = EditHistoryStore(defaults: defaults, maxEntries: 10)
        #expect(reloaded.items.count == 10)
        #expect(reloaded.items.first?.revisedText == "متن اصلاح‌شده 5")

        reloaded.clear()
        #expect(reloaded.items.isEmpty)
        let afterClear = EditHistoryStore(defaults: defaults, maxEntries: 10)
        #expect(afterClear.items.isEmpty)
    }

    @Test("Formats single-line truncated preview titles")
    func formatsPreviewTitles() {
        let item = EditHistoryItem(
            originalText: "سلام",
            revisedText: "سلام\nاین   یک متن خیلی طولانی است که باید برای نمایش در منو کوتاه شود.",
            tone: .formal,
            usedAI: true,
            normalizerFixCount: 2
        )
        let preview = item.previewTitle(maxLength: 24)
        #expect(!preview.contains("\n"))
        #expect(preview.hasSuffix("…"))
        #expect(preview.count == 24)
    }
}
