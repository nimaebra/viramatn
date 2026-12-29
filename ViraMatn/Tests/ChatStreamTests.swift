import Foundation
import Testing
@testable import ViraMatnCore

@Suite("AI requests and streams")
struct ChatStreamTests {
    private struct Fixture: Decodable {
        struct Case: Decodable {
            let name: String
            let lines: [String]
            let outcome: String
            let text: String
        }
        let cases: [Case]
    }

    @Test("Stream outcomes match the shared golden cases")
    func matchesGolden() throws {
        for item in try loadGolden(Fixture.self, "chat-stream.json").cases {
            var reader = ChatStreamReader()
            var outcome = "complete"
            do {
                for line in item.lines { _ = try reader.push(line) }
                try reader.checkComplete()
            } catch LLMError.incompleteResponse {
                outcome = "incomplete"
            } catch LLMError.emptyResponse {
                outcome = "empty"
            } catch {
                outcome = "error"
            }
            #expect(outcome == item.outcome, Comment(rawValue: item.name))
            if outcome == "complete" { #expect(reader.text == item.text, Comment(rawValue: item.name)) }
        }
    }

    private func body(
        _ provider: LLMProviderKind, _ model: String, _ adaptations: Set<RequestAdaptation> = []
    ) -> ChatCompletionRequest {
        ChatCompletionRequest(
            config: LLMConfiguration(provider: provider, baseURL: provider.defaultBaseURL, model: model),
            systemPrompt: "s", userPrompt: "u", temperature: 0.3, stream: true, maxTokens: 500,
            adaptations: adaptations
        )
    }

    @Test("Reasoning is kept short, with room for it in the token limit")
    func reasoningParameters() {
        let groq = body(.groq, "openai/gpt-oss-120b")
        #expect(groq.reasoning_effort == "low")
        #expect(groq.max_tokens == 1524)
        let deepSeek = body(.deepSeek, "deepseek-flash")
        #expect(deepSeek.thinking?.type == "disabled")
        #expect(deepSeek.max_tokens == 500)
        #expect(body(.custom, "my-model").reasoning_effort == nil)
    }

    @Test("A rejected optional parameter is changed; other errors are not retried")
    func adaptations() {
        let request = body(.groq, "openai/gpt-oss-120b")
        #expect(request.nextAdaptation(errorMessage: "Use max_completion_tokens, not max_tokens") == .completionTokensKey)
        #expect(request.nextAdaptation(errorMessage: "temperature is not supported") == .dropTemperature)
        #expect(request.nextAdaptation(errorMessage: "reasoning_effort: invalid value") == .dropReasoning)
        #expect(body(.custom, "my-model").nextAdaptation(errorMessage: "bad request") == nil)
        let adapted = body(.groq, "openai/gpt-oss-120b", [.completionTokensKey, .dropReasoning])
        #expect(adapted.max_tokens == nil && adapted.max_completion_tokens == 1524 && adapted.reasoning_effort == nil)
    }

    @Test("Card shortcuts use physical keys")
    func shortcuts() {
        #expect(CardShortcut(keyCode: 20) == .tone(.formal))
        #expect(CardShortcut(keyCode: 15) == .regenerate)
        #expect(CardShortcut(keyCode: 8) == .copy)
        #expect(CardShortcut(keyCode: 0) == nil)
    }
}
