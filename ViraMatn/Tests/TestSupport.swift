import Foundation
@testable import ViraMatnCore

func loadGolden<T: Decodable>(_ type: T.Type, _ filename: String) throws -> T {
    let url = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("shared/golden-tests/\(filename)")
    return try JSONDecoder().decode(T.self, from: Data(contentsOf: url))
}

struct StubKeychain: APIKeyStoring {
    var key: String? = "test-key"
    func saveAPIKey(_ key: String, for provider: LLMProviderKind) throws {}
    func loadAPIKey(for provider: LLMProviderKind) -> String? { key }
    func deleteAPIKey(for provider: LLMProviderKind) throws {}
    func hasAPIKey(for provider: LLMProviderKind) -> Bool { key != nil }
}

/// An AI provider the test drives by hand, one event at a time.
final class ManualLLMProvider: LLMProvider, @unchecked Sendable {
    typealias Continuation = AsyncThrowingStream<LLMStreamEvent, Error>.Continuation
    private let lock = NSLock()
    private var storage: [(request: RefinementRequest, config: LLMConfiguration, continuation: Continuation)] = []

    var requests: [RefinementRequest] { lock.withLock { storage.map(\.request) } }
    var configs: [LLMConfiguration] { lock.withLock { storage.map(\.config) } }
    func stream(_ index: Int) -> Continuation { lock.withLock { storage[index].continuation } }

    func streamRefinementEvents(
        request: RefinementRequest, systemPrompt: String, config: LLMConfiguration, apiKey: String?
    ) -> AsyncThrowingStream<LLMStreamEvent, Error> {
        AsyncThrowingStream { continuation in lock.withLock { storage.append((request, config, continuation)) } }
    }

    func streamRefinement(
        request: RefinementRequest, systemPrompt: String, config: LLMConfiguration, apiKey: String?
    ) -> AsyncThrowingStream<String, Error> { AsyncThrowingStream { $0.finish() } }

    func testConnection(config: LLMConfiguration, apiKey: String?) async throws -> String { "OK" }
    func fetchOllamaModels(baseURL: String) async throws -> [String] { [] }
}

func freshDefaults() -> UserDefaults {
    let name = "viramatn.tests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    return defaults
}
