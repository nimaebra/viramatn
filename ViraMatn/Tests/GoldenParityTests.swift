import Foundation
import Testing
@testable import ViraMatnCore

@Suite("Shared Golden Parity Tests")
struct GoldenParityTests {
    private static func sharedDir() -> URL {
        // ViraMatn/Tests/GoldenParityTests.swift -> repo root -> shared
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("shared", isDirectory: true)
    }

    private static func goldenDir() -> URL {
        sharedDir().appendingPathComponent("golden-tests", isDirectory: true)
    }

    private static func loadJSON<T: Decodable>(_ filename: String, as type: T.Type) throws -> T {
        let url = goldenDir().appendingPathComponent(filename)
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(T.self, from: data)
    }

    // MARK: - Normalizer Fixture

    struct NormalizerFixture: Decodable {
        struct OptionsDTO: Decodable {
            let normalizeCharacters: Bool
            let fixHalfSpace: Bool
            let fixPunctuation: Bool
            let digitConversion: String
        }
        struct StatsDTO: Decodable {
            let zwnjFixes: Int
            let charFixes: Int
            let punctuationFixes: Int
            let digitFixes: Int
        }
        struct CaseDTO: Decodable {
            let name: String
            let input: String
            let options: OptionsDTO
            let expectedText: String
            let expectedStats: StatsDTO?
        }
        struct ContainsDTO: Decodable {
            let input: String
            let expected: Bool
        }
        let cases: [CaseDTO]
        let idempotencySamples: [String]
        let containsPersianCases: [ContainsDTO]
    }

    @Test("Normalizer matches shared golden test vectors")
    func normalizerGoldenParity() throws {
        let fixture = try Self.loadJSON("normalizer.json", as: NormalizerFixture.self)
        let normalizer = PersianNormalizer()

        for c in fixture.cases {
            let digitMode = DigitConversionMode(rawValue: c.options.digitConversion) ?? .toPersian
            let opts = NormalizerOptions(
                normalizeCharacters: c.options.normalizeCharacters,
                fixHalfSpace: c.options.fixHalfSpace,
                fixPunctuation: c.options.fixPunctuation,
                digitConversion: digitMode
            )
            let result = normalizer.normalize(c.input, options: opts)
            #expect(result.normalizedText == c.expectedText, "Golden normalizer failed: \(c.name)")
            if let expectedStats = c.expectedStats {
                #expect(result.stats.zwnjFixes == expectedStats.zwnjFixes, "zwnjFixes mismatch: \(c.name)")
                #expect(result.stats.charFixes == expectedStats.charFixes, "charFixes mismatch: \(c.name)")
                #expect(result.stats.punctuationFixes == expectedStats.punctuationFixes, "punctuationFixes mismatch: \(c.name)")
                #expect(result.stats.digitFixes == expectedStats.digitFixes, "digitFixes mismatch: \(c.name)")
            }
        }

        for sample in fixture.idempotencySamples {
            let first = normalizer.normalize(sample)
            let second = normalizer.normalize(first.normalizedText)
            #expect(second.normalizedText == first.normalizedText)
            #expect(second.stats.totalFixes == 0)
        }

        for c in fixture.containsPersianCases {
            #expect(PersianNormalizer.containsPersian(c.input) == c.expected)
        }
    }

    // MARK: - Diff & BiDi Fixture

    struct DiffBiDiFixture: Decodable {
        struct TokenizeDTO: Decodable {
            let input: String
            let expectedTokens: [String]
        }
        struct SegmentDTO: Decodable {
            let operation: String
            let text: String
        }
        struct DiffCaseDTO: Decodable {
            let name: String
            let original: String
            let revised: String
            let expectedSegments: [SegmentDTO]
        }
        struct BiDiDTO: Decodable {
            let input: String
            let expectedOutput: String
        }
        let tokenizeCases: [TokenizeDTO]
        let diffCases: [DiffCaseDTO]
        let bidiCases: [BiDiDTO]
    }

    @Test("TextDiff and BiDiFormatter match shared golden test vectors")
    func diffAndBiDiGoldenParity() throws {
        let fixture = try Self.loadJSON("diff-bidi.json", as: DiffBiDiFixture.self)

        for c in fixture.tokenizeCases {
            #expect(TextDiff.tokenize(c.input) == c.expectedTokens)
        }

        for c in fixture.diffCases {
            let segments = TextDiff.diff(original: c.original, revised: c.revised)
            #expect(segments.count == c.expectedSegments.count, "Segment count mismatch: \(c.name)")
            for (actual, expected) in zip(segments, c.expectedSegments) {
                let opStr: String
                switch actual.operation {
                case .equal: opStr = "equal"
                case .delete: opStr = "delete"
                case .insert: opStr = "insert"
                }
                #expect(opStr == expected.operation, "Operation mismatch in \(c.name)")
                #expect(actual.text == expected.text, "Text mismatch in \(c.name)")
            }
        }

        for c in fixture.bidiCases {
            #expect(BiDiFormatter.isolateEmbeddedLTR(c.input) == c.expectedOutput)
        }
    }

    // MARK: - Prompts & Guard Fixture

    struct PromptsGuardFixture: Decodable {
        struct CleanerDTO: Decodable {
            let input: String
            let expected: String
        }
        struct GuardDTO: Decodable {
            let original: String
            let revised: String
            let expectedAcceptable: Bool
        }
        struct RequestDTO: Decodable {
            let text: String
            let tone: String
            let pronoun: String
            let taarof: String
            let modifiers: [String]
            let customInstruction: String?
            let isDraftFromPrompt: Bool
        }
        struct PromptCaseDTO: Decodable {
            let name: String
            let request: RequestDTO
            let expectedTemperature: Double
            let mustContainSystem: [String]
            let mustNotContainSystem: [String]
            let mustContainUser: [String]
            let mustNotContainUser: [String]
        }
        let outputCleanerCases: [CleanerDTO]
        let proofreadGuardCases: [GuardDTO]
        let promptCases: [PromptCaseDTO]
    }

    @Test("Prompts, OutputCleaner, and ProofreadGuard match shared golden test vectors")
    func promptsAndGuardGoldenParity() throws {
        let fixture = try Self.loadJSON("prompts-guard.json", as: PromptsGuardFixture.self)

        for c in fixture.outputCleanerCases {
            #expect(LLMOutputCleaner.clean(c.input) == c.expected)
        }

        for c in fixture.proofreadGuardCases {
            #expect(RefinementGuard.isAcceptableProofread(original: c.original, revised: c.revised) == c.expectedAcceptable)
        }

        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ViraMatnGolden-\(UUID().uuidString)", isDirectory: true)
        let manager = PresetManager(appSupportDirectory: tempDir)
        let catalog = try manager.loadBundledCatalog()

        for c in fixture.promptCases {
            let request = RefinementRequest(
                text: c.request.text,
                tone: ToneMode(rawValue: c.request.tone)!,
                pronoun: PronounLevel(rawValue: c.request.pronoun)!,
                taarof: TaarofLevel(rawValue: c.request.taarof)!,
                modifiers: Set(c.request.modifiers.compactMap { QuickModifier(rawValue: $0) }),
                customInstruction: c.request.customInstruction,
                isDraftFromPrompt: c.request.isDraftFromPrompt
            )
            #expect(request.recommendedTemperature == c.expectedTemperature)
            let sys = manager.buildSystemPrompt(for: request, catalog: catalog)
            let usr = PresetManager.buildUserPrompt(for: request)
            for needle in c.mustContainSystem {
                #expect(sys.contains(needle), "\(c.name): system missing \(needle)")
            }
            for needle in c.mustNotContainSystem {
                #expect(!sys.contains(needle), "\(c.name): system unexpectedly contained \(needle)")
            }
            for needle in c.mustContainUser {
                #expect(usr.contains(needle), "\(c.name): user missing \(needle)")
            }
            for needle in c.mustNotContainUser {
                #expect(!usr.contains(needle), "\(c.name): user unexpectedly contained \(needle)")
            }
        }
    }

    // MARK: - Key safety

    struct KeySafetyFixture: Decodable {
        struct CaseDTO: Decodable {
            let url: String
            let exposesKey: Bool
        }
        let cases: [CaseDTO]
    }

    @Test("Addresses that would expose a key match shared golden test vectors")
    func keySafetyParity() async throws {
        for c in try Self.loadJSON("key-safety.json", as: KeySafetyFixture.self).cases {
            #expect(KeySafety.exposesKey(baseURL: c.url) == c.exposesKey, "\(c.url)")
        }
        let config = LLMConfiguration(provider: .custom, baseURL: "http://ai.example.invalid/v1", model: "m")
        await #expect(throws: LLMError.insecureBaseURL) {
            _ = try await OpenAICompatibleProvider().testConnection(config: config, apiKey: "k")
        }
    }

    // MARK: - Facts

    struct FactFixture: Decodable {
        struct CaseDTO: Decodable {
            let name: String
            let original: String
            let revised: String
            let missing: [String]
        }
        let cases: [CaseDTO]
    }

    @Test("Lost facts match shared golden test vectors")
    func factParity() throws {
        for c in try Self.loadJSON("fact-guard.json", as: FactFixture.self).cases {
            #expect(FactGuard.missingFacts(original: c.original, revised: c.revised) == c.missing, "\(c.name)")
        }
    }

    // MARK: - Output limits

    struct OutputLimitFixture: Decodable {
        struct CaseDTO: Decodable {
            let name: String
            let text: String
            let `repeat`: Int
            let maxInputCharacters: Int
            let isOpenEnded: Bool
            let afterCutOff: Bool
            let expected: Int
        }
        let cases: [CaseDTO]
    }

    @Test("Output limits match shared golden test vectors")
    func outputLimitParity() throws {
        for c in try Self.loadJSON("output-limits.json", as: OutputLimitFixture.self).cases {
            let limit = TokenEstimator.recommendedMaxOutputTokens(
                forInput: String(repeating: c.text, count: c.repeat),
                ceiling: TokenEstimator.outputCeiling(maxInputCharacters: c.maxInputCharacters),
                isOpenEnded: c.isOpenEnded,
                afterCutOff: c.afterCutOff
            )
            #expect(limit == c.expected, "\(c.name)")
        }
    }

    // MARK: - Provider & Badge Parity

    struct ProvidersFixture: Decodable {
        struct ProviderDTO: Decodable {
            let id: String
            let displayNameEn: String
            let displayNameFa: String
            let defaultBaseURL: String
            let defaultModel: String
            let recommendedModels: [String]
            let requiresAPIKey: Bool
            let supportsCustomBaseURL: Bool
        }
        let providers: [ProviderDTO]
    }

    @Test("Provider defaults and BiDi labels match shared providers.json")
    func providerParity() throws {
        let url = Self.sharedDir().appendingPathComponent("providers.json")
        let data = try Data(contentsOf: url)
        let fixture = try JSONDecoder().decode(ProvidersFixture.self, from: data)

        #expect(fixture.providers.count == LLMProviderKind.allCases.count)
        for dto in fixture.providers {
            let kind = try #require(LLMProviderKind(rawValue: dto.id))
            #expect(kind.defaultBaseURL == dto.defaultBaseURL)
            #expect(kind.defaultModel == dto.defaultModel)
            #expect(kind.recommendedModels == dto.recommendedModels)
            #expect(kind.requiresAPIKey == dto.requiresAPIKey)
            #expect(kind.supportsCustomBaseURL == dto.supportsCustomBaseURL)
            #expect(kind.localizedName(for: .persian) == dto.displayNameFa)
            #expect(kind.localizedName(for: .english) == dto.displayNameEn)
        }
    }

    @Test("Normalizer badge avoids bullet glyph near Persian digits")
    func normalizerBadgeSeparators() {
        let stats = NormalizerStats(zwnjFixes: 1, charFixes: 2, punctuationFixes: 4, digitFixes: 0)
        let faBadge = L10n.normalizerBadge(stats: stats, lang: .persian)
        #expect(faBadge.contains("، "))
        #expect(!faBadge.contains("•"))

        let enBadge = L10n.normalizerBadge(stats: stats, lang: .english)
        #expect(enBadge.contains(" · "))
        #expect(!enBadge.contains("•"))
    }
}
