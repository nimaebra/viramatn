import Foundation
import Observation

public struct EditHistoryItem: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let originalText: String
    public let revisedText: String
    public let tone: ToneMode
    public let usedAI: Bool
    public let normalizerFixCount: Int
    public let timestamp: Date

    public init(
        id: UUID = UUID(),
        originalText: String,
        revisedText: String,
        tone: ToneMode,
        usedAI: Bool,
        normalizerFixCount: Int,
        timestamp: Date = Date()
    ) {
        self.id = id
        self.originalText = originalText
        self.revisedText = revisedText
        self.tone = tone
        self.usedAI = usedAI
        self.normalizerFixCount = normalizerFixCount
        self.timestamp = timestamp
    }

    public func previewTitle(maxLength: Int = 46) -> String {
        let singleLine = revisedText
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard singleLine.count > maxLength else {
            return singleLine
        }
        let endIdx = singleLine.index(singleLine.startIndex, offsetBy: max(1, maxLength - 1))
        return String(singleLine[..<endIdx]) + "…"
    }
}

@Observable
@MainActor
public final class EditHistoryStore {
    public static let defaultMaxEntries = 10
    public static let maxStoredTextCharacters = 12_000

    private let defaults: UserDefaults
    private let storageKey = "viramatn.editHistory"
    private let maxEntries: Int

    public private(set) var items: [EditHistoryItem]

    public init(defaults: UserDefaults = .standard, maxEntries: Int = EditHistoryStore.defaultMaxEntries) {
        self.defaults = defaults
        self.maxEntries = max(1, maxEntries)
        if let data = defaults.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode([EditHistoryItem].self, from: data) {
            self.items = Array(decoded.prefix(self.maxEntries))
        } else {
            self.items = []
        }
    }

    public func record(
        originalText: String,
        revisedText: String,
        tone: ToneMode,
        usedAI: Bool,
        normalizerFixCount: Int,
        now: Date = Date()
    ) {
        let trimmedRevised = revisedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedRevised.isEmpty,
              revisedText.count <= Self.maxStoredTextCharacters,
              originalText.count <= Self.maxStoredTextCharacters else {
            return
        }

        items.removeAll {
            $0.revisedText.trimmingCharacters(in: .whitespacesAndNewlines) == trimmedRevised
        }

        let entry = EditHistoryItem(
            originalText: originalText,
            revisedText: revisedText,
            tone: tone,
            usedAI: usedAI,
            normalizerFixCount: normalizerFixCount,
            timestamp: now
        )
        items.insert(entry, at: 0)

        if items.count > maxEntries {
            items = Array(items.prefix(maxEntries))
        }
        persist()
    }

    public func item(withID id: UUID) -> EditHistoryItem? {
        items.first { $0.id == id }
    }

    public func clear() {
        items.removeAll()
        defaults.removeObject(forKey: storageKey)
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(items) {
            defaults.set(data, forKey: storageKey)
        }
    }
}
