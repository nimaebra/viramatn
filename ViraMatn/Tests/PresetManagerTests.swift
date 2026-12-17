import Foundation
import Testing
@testable import ViraMatnCore

@Suite("PresetManager Tests")
struct PresetManagerTests {
    @Test("Loads bundled presets.json with all expected tones, pronouns, taarof, and modifiers")
    func loadsBundledPresets() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ViraMatnTest-\(UUID().uuidString)", isDirectory: true)
        let manager = PresetManager(appSupportDirectory: tempDir)

        let catalog = try manager.loadBundledCatalog()
        #expect(catalog.version == 3)
        #expect(catalog.tones.count == ToneMode.allCases.count)
        #expect(catalog.pronouns.count == PronounLevel.allCases.count)
        #expect(catalog.taarof.count == TaarofLevel.allCases.count)
        #expect(catalog.modifiers.count == QuickModifier.allCases.count)
    }

    @Test("Builds system prompt reflecting tone, pronoun, taarof, and active modifiers")
    func buildsSystemPrompt() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ViraMatnTest-\(UUID().uuidString)", isDirectory: true)
        let manager = PresetManager(appSupportDirectory: tempDir)
        let catalog = try manager.loadBundledCatalog()

        let request = RefinementRequest(
            text: "سلام وقت بخیر",
            tone: .administrative,
            pronoun: .respectful,
            taarof: .polite,
            modifiers: [.shorter, .naturalFlow]
        )

        let prompt = manager.buildSystemPrompt(for: request, catalog: catalog)
        #expect(prompt.contains("Tone (Administrative)"))
        #expect(prompt.contains("Pronoun (Respectful"))
        #expect(prompt.contains("Ta'arof (Polite"))
        #expect(prompt.contains("Modifier (Shorter)"))
        #expect(prompt.contains("Modifier (Natural Flow)"))
    }

    @Test("Hybrid system prompts stay compact under token efficiency budget")
    func systemPromptTokenBudget() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ViraMatnTest-\(UUID().uuidString)", isDirectory: true)
        let manager = PresetManager(appSupportDirectory: tempDir)
        let catalog = try manager.loadBundledCatalog()

        let request = RefinementRequest(
            text: "سلام وقت بخیر",
            tone: .formal,
            pronoun: .politeYou,
            taarof: .balanced
        )
        let prompt = manager.buildSystemPrompt(for: request, catalog: catalog)
        let tokens = TokenEstimator.estimateTokens(for: prompt)
        #expect(tokens < 550, "Expected compact prompt under 550 tokens, got \(tokens)")
    }

    @Test("Proofread-only mode omits tone, pronoun, taarof, and rewrite modifiers")
    func proofreadPromptOmitsRewriteInstructions() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ViraMatnTest-\(UUID().uuidString)", isDirectory: true)
        let manager = PresetManager(appSupportDirectory: tempDir)
        let catalog = try manager.loadBundledCatalog()

        let request = RefinementRequest(
            text: "سلام خوبی",
            tone: .administrative,
            pronoun: .politeYou,
            taarof: .polite,
            modifiers: [.proofreadOnly, .shorter]
        )

        let prompt = manager.buildSystemPrompt(for: request, catalog: catalog)
        #expect(prompt.contains(catalog.modifierEntry(.proofreadOnly)!.instruction))
        #expect(!prompt.contains(catalog.pronounEntry(.politeYou)!.instruction))
        #expect(!prompt.contains(catalog.taarofEntry(.polite)!.instruction))
        #expect(!prompt.contains(catalog.toneEntry(.administrative)!.instruction))
        #expect(!prompt.contains(catalog.modifierEntry(.shorter)!.instruction))
    }

    @Test("User prompt wraps text in <text> tags")
    func userPromptWrapsText() {
        let request = RefinementRequest(
            text: "سلام خوبی",
            tone: .formal,
            pronoun: .politeYou,
            taarof: .balanced
        )
        let userPrompt = PresetManager.buildUserPrompt(for: request)
        #expect(userPrompt.contains("<text>\nسلام خوبی\n</text>"))
    }

    @Test("Recommended temperature is lower in proofread-only mode")
    func recommendedTemperatureByMode() {
        let proofread = RefinementRequest(
            text: "سلام خوبی",
            tone: .formal,
            pronoun: .politeYou,
            taarof: .balanced,
            modifiers: [.proofreadOnly]
        )
        let rewrite = RefinementRequest(
            text: "سلام خوبی",
            tone: .formal,
            pronoun: .politeYou,
            taarof: .balanced
        )
        #expect(proofread.recommendedTemperature == 0.1)
        #expect(rewrite.recommendedTemperature == 0.3)
    }

    @Test("Saves inline prompt edits and removes override when restored to defaults")
    func savesAndResetsInlinePromptEdits() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ViraMatnTest-\(UUID().uuidString)", isDirectory: true)
        let manager = PresetManager(appSupportDirectory: tempDir)
        let baseline = manager.defaultCatalog()

        #expect(!manager.isUsingUserOverride)
        #expect(!manager.isBasePromptCustomized(in: baseline))

        let editedBase = baseline.updatingBaseSystemPrompt("دستور پایه جدید")
        try manager.saveUserOverride(editedBase)
        #expect(manager.isUsingUserOverride)
        #expect(manager.isBasePromptCustomized(in: manager.loadCatalog()))

        let editedEntry = manager.loadCatalog().updatingInstruction(
            "دستور سفارشی اداری",
            in: .tones,
            entryID: ToneMode.administrative.rawValue
        )
        try manager.saveUserOverride(editedEntry)
        #expect(manager.isEntryCustomized(
            section: .tones,
            entryID: ToneMode.administrative.rawValue,
            in: manager.loadCatalog()
        ))

        // Restoring both back to baseline should remove the override file automatically
        var restored = manager.loadCatalog().updatingBaseSystemPrompt(baseline.baseSystemPrompt)
        if let defaultAdmin = manager.defaultInstruction(section: .tones, entryID: ToneMode.administrative.rawValue) {
            restored = restored.updatingInstruction(
                defaultAdmin,
                in: .tones,
                entryID: ToneMode.administrative.rawValue
            )
        }
        try manager.saveUserOverride(restored)
        #expect(!manager.isUsingUserOverride)
    }

    @Test("Custom instruction prompt prioritizes user instruction and passes style as soft hints")
    func customInstructionPromptPrioritizesUserIntent() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ViraMatnTest-\(UUID().uuidString)", isDirectory: true)
        let manager = PresetManager(appSupportDirectory: tempDir)
        let catalog = try manager.loadBundledCatalog()

        let request = RefinementRequest(
            text: "سلام خوبی؟",
            tone: .formal,
            pronoun: .politeYou,
            taarof: .balanced,
            customInstruction: "در ۲ خط خلاصه کن"
        )

        let systemPrompt = manager.buildSystemPrompt(for: request, catalog: catalog)
        #expect(systemPrompt.contains("<instruction>"))
        #expect(systemPrompt.contains("Style hints (follow unless <instruction> overrides):"))
        #expect(!systemPrompt.contains("never answer greetings"))

        let userPrompt = PresetManager.buildUserPrompt(for: request)
        #expect(userPrompt.contains("<instruction>\nدر ۲ خط خلاصه کن\n</instruction>"))
        #expect(userPrompt.contains("<text>\nسلام خوبی؟\n</text>"))
    }

    @Test("Draft-from-prompt mode builds drafting prompt and uses temperature 0.5")
    func draftFromPromptMode() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ViraMatnTest-\(UUID().uuidString)", isDirectory: true)
        let manager = PresetManager(appSupportDirectory: tempDir)
        let catalog = try manager.loadBundledCatalog()

        let request = RefinementRequest(
            text: "",
            tone: .formal,
            pronoun: .politeYou,
            taarof: .balanced,
            customInstruction: "یک ایمیل مرخصی بنویس",
            isDraftFromPrompt: true
        )

        #expect(request.recommendedTemperature == 0.5)
        let systemPrompt = manager.buildSystemPrompt(for: request, catalog: catalog)
        #expect(systemPrompt.contains("Write new text from scratch following <instruction>"))
        let userPrompt = PresetManager.buildUserPrompt(for: request)
        #expect(userPrompt.contains("<instruction>\nیک ایمیل مرخصی بنویس\n</instruction>"))
        #expect(!userPrompt.contains("<text>"))
    }
}
