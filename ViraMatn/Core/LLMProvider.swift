import Foundation

public enum LLMError: Error, LocalizedError, Sendable, Equatable {
    case missingAPIKey(LLMProviderKind)
    case invalidBaseURL
    case unauthorized
    case rateLimited
    case modelNotFound(String)
    case ollamaNotRunning
    case networkError(String)
    case serverError(Int, String)
    case emptyResponse
    case cancelled
    case firstTokenTimeout(Int)
    case budgetExceeded(Int, Int)
    case rateLimitGuard(Int)
    case inputTooLong(Int, Int)
    case circuitBreakerOpen(Int)
    case loopDetected
    case runawayStream

    public var errorDescription: String? {
        localizedMessage(for: .english)
    }

    public func localizedMessage(for language: AppLanguage) -> String {
        switch (self, language) {
        case (.missingAPIKey(let provider), .persian):
            "کلید API برای \(provider.localizedName(for: .persian)) تنظیم نشده است."
        case (.missingAPIKey(let provider), .english):
            "API key for \(provider.localizedName(for: .english)) is not configured."

        case (.invalidBaseURL, .persian):
            "نشانی پایه (Base URL) نامعتبر است."
        case (.invalidBaseURL, .english):
            "The configured Base URL is invalid."

        case (.unauthorized, .persian):
            "کلید API نامعتبر یا منقضی است (خطای ۴۰۱/۴۰۳)."
        case (.unauthorized, .english):
            "API key is invalid or unauthorized (401/403)."

        case (.rateLimited, .persian):
            "محدودیت تعداد درخواست (Rate Limit / 429). لطفاً چند لحظه صبر کنید."
        case (.rateLimited, .english):
            "Rate limit reached (HTTP 429). Please wait a moment and try again."

        case (.modelNotFound(let model), .persian):
            "مدل «\(model)» پیدا نشد یا در دسترس نیست."
        case (.modelNotFound(let model), .english):
            "Model '\(model)' was not found or is unavailable."

        case (.ollamaNotRunning, .persian):
            "سرویس محلی Ollama در حال اجرا نیست. مطمئن شوید برنامهٔ Ollama باز است."
        case (.ollamaNotRunning, .english):
            "Local Ollama is not running. Make sure Ollama is started on this Mac."

        case (.networkError(let detail), .persian):
            "خطای شبکه یا قطع ارتباط: \(detail)"
        case (.networkError(let detail), .english):
            "Network error: \(detail)"

        case (.serverError(let code, let detail), .persian):
            "خطای سرور (\(L10n.formatNumber(code, for: .persian))): \(detail)"
        case (.serverError(let code, let detail), .english):
            "Server error (\(code)): \(detail)"

        case (.emptyResponse, .persian):
            "پاسخی از مدل دریافت نشد."
        case (.emptyResponse, .english):
            "The model returned an empty response."

        case (.cancelled, .persian):
            "درخواست متوقف شد."
        case (.cancelled, .english):
            "Request cancelled."

        case (.firstTokenTimeout(let seconds), .persian):
            "مدل طی \(L10n.formatNumber(seconds, for: .persian)) ثانیه پاسخی ارسال نکرد."
        case (.firstTokenTimeout(let seconds), .english):
            "Model did not respond within \(seconds)s."

        case (.budgetExceeded(let used, let budget), .persian):
            "سقف مصرف روزانه (\(L10n.formatNumber(used, for: .persian)) از \(L10n.formatNumber(budget, for: .persian)) توکن) پر شده است."
        case (.budgetExceeded(let used, let budget), .english):
            "Daily token budget reached (\(used) / \(budget) tokens)."

        case (.rateLimitGuard(let wait), .persian):
            "محافظت درخواست: برای جلوگیری از مصرف اضافی، \(L10n.formatNumber(wait, for: .persian)) ثانیه صبر کنید."
        case (.rateLimitGuard(let wait), .english):
            "Request guard: please wait \(wait)s before sending another AI request."

        case (.inputTooLong(let actual, let limit), .persian):
            "متن بیش از حد مجاز است (\(L10n.formatNumber(actual, for: .persian)) کاراکتر؛ حداکثر \(L10n.formatNumber(limit, for: .persian))). نرمال‌ساز آفلاین انجام شد."
        case (.inputTooLong(let actual, let limit), .english):
            "Text exceeds guardrail limit (\(actual) chars; max \(limit)). Offline normalization applied."

        case (.circuitBreakerOpen(let seconds), .persian):
            "به‌دلیل خطاهای پیاپی، ارسال خودکار به مدت \(L10n.formatNumber(seconds, for: .persian)) ثانیه متوقف شد."
        case (.circuitBreakerOpen(let seconds), .english):
            "Auto-AI paused for \(seconds)s after repeated API failures."

        case (.loopDetected, .persian):
            "درخواست تکراری متوالی شناسایی و مسدود شد."
        case (.loopDetected, .english):
            "Repeated automatic trigger blocked to prevent an API loop."

        case (.runawayStream, .persian):
            "پاسخ مدل بیش از حد طولانی یا تکراری شد و به‌طور خودکار متوقف گردید."
        case (.runawayStream, .english):
            "Model output appeared stuck in a loop and was stopped safely."
        }
    }
}

public protocol LLMProvider: Sendable {
    func streamRefinement(
        request: RefinementRequest,
        systemPrompt: String,
        config: LLMConfiguration,
        apiKey: String?
    ) -> AsyncThrowingStream<String, Error>

    func streamRefinementEvents(
        request: RefinementRequest,
        systemPrompt: String,
        config: LLMConfiguration,
        apiKey: String?
    ) -> AsyncThrowingStream<LLMStreamEvent, Error>

    func testConnection(
        config: LLMConfiguration,
        apiKey: String?
    ) async throws -> String

    func fetchOllamaModels(baseURL: String) async throws -> [String]
}

public extension LLMProvider {
    func streamRefinementEvents(
        request: RefinementRequest,
        systemPrompt: String,
        config: LLMConfiguration,
        apiKey: String?
    ) -> AsyncThrowingStream<LLMStreamEvent, Error> {
        let stream = streamRefinement(
            request: request,
            systemPrompt: systemPrompt,
            config: config,
            apiKey: apiKey
        )
        return AsyncThrowingStream { continuation in
            let task = Task {
                var accumulated = ""
                do {
                    for try await delta in stream {
                        accumulated += delta
                        continuation.yield(.textDelta(delta))
                    }
                    let promptInput = [systemPrompt, request.customInstruction ?? "", request.text]
                        .filter { !$0.isEmpty }
                        .joined(separator: "\n")
                    let usage = TokenUsage(
                        promptTokens: TokenEstimator.estimateTokens(for: promptInput),
                        completionTokens: TokenEstimator.estimateTokens(for: accumulated),
                        isEstimated: true
                    )
                    continuation.yield(.usage(usage))
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }
}

public enum LLMOutputCleaner {
    /// Strips accidental surrounding markdown code fences, wrapper tags, preambles, or extra whitespace from LLM responses.
    public static func clean(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)

        // Strip triple-backtick code fences if the model wrapped the entire response
        if text.hasPrefix("```") {
            let lines = text.components(separatedBy: "\n")
            if lines.count >= 2 && lines.first?.hasPrefix("```") == true && lines.last?.trimmingCharacters(in: .whitespaces) == "```" {
                text = lines.dropFirst().dropLast().joined(separator: "\n")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }

        // Strip partial/full <text> or <instruction> wrapper tags while streaming
        if !text.isEmpty && ("<text>".hasPrefix(text) || "<instruction>".hasPrefix(text)) {
            return ""
        }

        if text.hasPrefix("<instruction>"), let closeRange = text.range(of: "</instruction>") {
            text = String(text[closeRange.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        } else if text.hasPrefix("<instruction>") {
            text = String(text.dropFirst(13)).trimmingCharacters(in: .whitespacesAndNewlines)
        }

        if text.hasPrefix("<text>") {
            text = String(text.dropFirst(6)).trimmingCharacters(in: .whitespacesAndNewlines)
        }

        if text.hasSuffix("</text>") {
            text = String(text.dropLast(7)).trimmingCharacters(in: .whitespacesAndNewlines)
        } else if text.hasSuffix("</instruction>") {
            text = String(text.dropLast(14)).trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            for k in stride(from: 6, through: 2, by: -1) {
                if text.hasSuffix(String("</text>".prefix(k))) {
                    text = String(text.dropLast(k)).trimmingCharacters(in: .whitespacesAndNewlines)
                    break
                }
            }
        }

        if let range = text.range(
            of: "^\\s*(?:متن\\s*(?:ویرایش|اصلاح|غلط\u{200C}گیری)[\u{200C}\\s]?شده|متن\\s*نهایی|نسخهٔ?\\s*(?:ویرایش|اصلاح)[\u{200C}\\s]?شده|(?:edited|corrected|revised|proofread)\\s+(?:text|version))\\s*[:：]\\s*\\n",
            options: [.regularExpression, .caseInsensitive]
        ) {
            text = String(text[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }

        // Strip outer quotes only if the entire text was wrapped in matching quotes accidentally
        if text.count >= 2 && text.hasPrefix("\"") && text.hasSuffix("\"") {
            let inner = String(text.dropFirst().dropLast())
            if !inner.contains("\"") {
                text = inner
            }
        }

        return text
    }
}

public struct OpenAICompatibleProvider: LLMProvider, Sendable {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func streamRefinement(
        request: RefinementRequest,
        systemPrompt: String,
        config: LLMConfiguration,
        apiKey: String?
    ) -> AsyncThrowingStream<String, Error> {
        let events = streamRefinementEvents(
            request: request,
            systemPrompt: systemPrompt,
            config: config,
            apiKey: apiKey
        )
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    for try await event in events {
                        if case .textDelta(let text) = event {
                            continuation.yield(text)
                        }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    public func streamRefinementEvents(
        request: RefinementRequest,
        systemPrompt: String,
        config: LLMConfiguration,
        apiKey: String?
    ) -> AsyncThrowingStream<LLMStreamEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let urlRequest = try buildChatRequest(
                        systemPrompt: systemPrompt,
                        userPrompt: PresetManager.buildUserPrompt(for: request),
                        config: config,
                        apiKey: apiKey,
                        stream: true,
                        maxTokens: config.maxOutputTokens,
                        temperature: request.recommendedTemperature
                    )

                    let (bytes, response) = try await session.bytes(for: urlRequest)
                    guard let httpResponse = response as? HTTPURLResponse else {
                        throw LLMError.networkError("Invalid HTTP response")
                    }

                    if !(200...299).contains(httpResponse.statusCode) {
                        var errorBody = ""
                        for try await line in bytes.lines {
                            errorBody += line
                            if errorBody.count > 1200 { break }
                        }
                        throw mapHTTPError(
                            statusCode: httpResponse.statusCode,
                            body: errorBody,
                            model: config.model
                        )
                    }

                    var emittedAny = false
                    var accumulated = ""
                    var reportedUsage: TokenUsage?
                    let runawayDetector = StreamRunawayDetector(inputCharCount: request.text.count)

                    for try await line in bytes.lines {
                        try Task.checkCancellation()
                        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { continue }
                        if trimmed == "data: [DONE]" { break }

                        let payloadString: String
                        if trimmed.hasPrefix("data:") {
                            payloadString = String(trimmed.dropFirst(5)).trimmingCharacters(in: .whitespaces)
                        } else {
                            payloadString = trimmed
                        }

                        if payloadString == "[DONE]" { break }
                        guard let data = payloadString.data(using: .utf8) else { continue }

                        if let chunk = try? JSONDecoder().decode(ChatCompletionChunk.self, from: data) {
                            if let usage = chunk.usage {
                                reportedUsage = TokenUsage(
                                    promptTokens: usage.prompt_tokens ?? 0,
                                    completionTokens: usage.completion_tokens ?? 0,
                                    totalTokens: usage.total_tokens,
                                    isEstimated: false
                                )
                            }
                            if let content = chunk.choices?.first?.delta?.content, !content.isEmpty {
                                emittedAny = true
                                accumulated += content
                                if runawayDetector.isRunaway(accumulatedText: accumulated) {
                                    throw LLMError.runawayStream
                                }
                                continuation.yield(.textDelta(content))
                            }
                        } else if let nonStream = try? JSONDecoder().decode(ChatCompletionResponse.self, from: data) {
                            if let usage = nonStream.usage {
                                reportedUsage = TokenUsage(
                                    promptTokens: usage.prompt_tokens ?? 0,
                                    completionTokens: usage.completion_tokens ?? 0,
                                    totalTokens: usage.total_tokens,
                                    isEstimated: false
                                )
                            }
                            if let content = nonStream.choices?.first?.message?.content, !content.isEmpty {
                                emittedAny = true
                                accumulated += content
                                if runawayDetector.isRunaway(accumulatedText: accumulated) {
                                    throw LLMError.runawayStream
                                }
                                continuation.yield(.textDelta(content))
                            }
                        }
                    }

                    if !emittedAny {
                        throw LLMError.emptyResponse
                    }

                    let promptInput = [systemPrompt, request.customInstruction ?? "", request.text]
                        .filter { !$0.isEmpty }
                        .joined(separator: "\n")
                    let finalUsage = reportedUsage ?? TokenUsage(
                        promptTokens: TokenEstimator.estimateTokens(for: promptInput),
                        completionTokens: TokenEstimator.estimateTokens(for: accumulated),
                        isEstimated: true
                    )
                    continuation.yield(.usage(finalUsage))
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish(throwing: LLMError.cancelled)
                } catch let error as LLMError {
                    continuation.finish(throwing: error)
                } catch let urlError as URLError {
                    continuation.finish(throwing: mapURLError(urlError, provider: config.provider))
                } catch {
                    continuation.finish(throwing: LLMError.networkError(error.localizedDescription))
                }
            }

            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    public func testConnection(config: LLMConfiguration, apiKey: String?) async throws -> String {
        if config.provider == .ollama {
            let models = try await fetchOllamaModels(baseURL: config.baseURL)
            if models.isEmpty {
                return "Ollama is running (no models installed yet)"
            }
            return "Ollama connected (\(models.count) models)"
        }

        let urlRequest = try buildChatRequest(
            systemPrompt: "Reply with OK.",
            userPrompt: "OK",
            config: config,
            apiKey: apiKey,
            stream: false,
            maxTokens: 16,
            temperature: 0
        )

        do {
            let (data, response) = try await session.data(for: urlRequest)
            guard let httpResponse = response as? HTTPURLResponse else {
                throw LLMError.networkError("Invalid HTTP response")
            }

            guard (200...299).contains(httpResponse.statusCode) else {
                let body = String(data: data, encoding: .utf8) ?? ""
                throw mapHTTPError(statusCode: httpResponse.statusCode, body: body, model: config.model)
            }

            let decoded = try? JSONDecoder().decode(ChatCompletionResponse.self, from: data)
            let reply = decoded?.choices?.first?.message?.content?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "OK"
            return reply.isEmpty ? "OK" : reply
        } catch let error as LLMError {
            throw error
        } catch let urlError as URLError {
            throw mapURLError(urlError, provider: config.provider)
        } catch {
            throw LLMError.networkError(error.localizedDescription)
        }
    }

    public func fetchOllamaModels(baseURL: String) async throws -> [String] {
        guard let tagsURL = ollamaTagsURL(from: baseURL) else {
            throw LLMError.invalidBaseURL
        }

        var request = URLRequest(url: tagsURL)
        request.httpMethod = "GET"
        request.timeoutInterval = 8

        do {
            let (data, response) = try await session.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                throw LLMError.ollamaNotRunning
            }
            guard (200...299).contains(httpResponse.statusCode) else {
                let body = String(data: data, encoding: .utf8) ?? ""
                throw mapHTTPError(statusCode: httpResponse.statusCode, body: body, model: "")
            }

            let decoded = try JSONDecoder().decode(OllamaTagsResponse.self, from: data)
            return decoded.models.map(\.name)
        } catch let error as LLMError {
            throw error
        } catch let urlError as URLError {
            throw mapURLError(urlError, provider: .ollama)
        } catch {
            throw LLMError.networkError(error.localizedDescription)
        }
    }

    // MARK: - Helpers

    private func buildChatRequest(
        systemPrompt: String,
        userPrompt: String,
        config: LLMConfiguration,
        apiKey: String?,
        stream: Bool,
        maxTokens: Int?,
        temperature: Double
    ) throws -> URLRequest {
        let trimmedKey = apiKey?.trimmingCharacters(in: .whitespacesAndNewlines)
        if config.provider.requiresAPIKey && (trimmedKey == nil || trimmedKey?.isEmpty == true) {
            throw LLMError.missingAPIKey(config.provider)
        }

        guard let endpointURL = chatCompletionsURL(from: config.baseURL) else {
            throw LLMError.invalidBaseURL
        }

        var request = URLRequest(url: endpointURL)
        request.httpMethod = "POST"
        request.timeoutInterval = config.timeoutSeconds
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if stream {
            request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        }

        if let trimmedKey, !trimmedKey.isEmpty {
            request.setValue("Bearer \(trimmedKey)", forHTTPHeaderField: "Authorization")
        }

        if config.provider == .openRouter {
            request.setValue("https://github.com/nimaebra/viramatn", forHTTPHeaderField: "HTTP-Referer")
            request.setValue("ViraMatn", forHTTPHeaderField: "X-Title")
        }

        let includeUsageStreamOptions = stream && (
            config.provider == .gemini
            || config.provider == .groq
            || config.provider == .openRouter
            || config.provider == .deepSeek
        )

        let payload = ChatCompletionRequest(
            model: config.model,
            messages: [
                .init(role: "system", content: systemPrompt),
                .init(role: "user", content: userPrompt)
            ],
            temperature: temperature,
            stream: stream,
            max_tokens: maxTokens,
            stream_options: includeUsageStreamOptions ? .init(include_usage: true) : nil
        )

        request.httpBody = try JSONEncoder().encode(payload)
        return request
    }

    private func chatCompletionsURL(from baseURLString: String) -> URL? {
        let trimmed = baseURLString.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !trimmed.isEmpty, var components = URLComponents(string: trimmed) else {
            return nil
        }
        guard let scheme = components.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            return nil
        }
        if !components.path.hasSuffix("/chat/completions") {
            components.path += "/chat/completions"
        }
        return components.url
    }

    private func ollamaTagsURL(from baseURLString: String) -> URL? {
        let trimmed = baseURLString.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let base = trimmed.isEmpty ? LLMProviderKind.ollama.defaultBaseURL : trimmed
        guard var components = URLComponents(string: base) else {
            return nil
        }
        if components.path.hasSuffix("/v1") {
            components.path = String(components.path.dropLast(3))
        }
        components.path += "/api/tags"
        return components.url
    }

    private func mapHTTPError(statusCode: Int, body: String, model: String) -> LLMError {
        let parsedMessage = extractAPIErrorMessage(from: body)
        switch statusCode {
        case 401, 403:
            return .unauthorized
        case 404:
            if parsedMessage.localizedCaseInsensitiveContains("model") || !model.isEmpty {
                return .modelNotFound(model)
            }
            return .serverError(statusCode, parsedMessage)
        case 429:
            return .rateLimited
        default:
            let detail = parsedMessage.isEmpty ? "HTTP \(statusCode)" : parsedMessage
            return .serverError(statusCode, detail)
        }
    }

    private func mapURLError(_ error: URLError, provider: LLMProviderKind) -> LLMError {
        if provider == .ollama && (error.code == .cannotConnectToHost || error.code == .cannotFindHost || error.code == .timedOut) {
            return .ollamaNotRunning
        }
        if error.code == .cancelled {
            return .cancelled
        }
        return .networkError(error.localizedDescription)
    }

    private func extractAPIErrorMessage(from body: String) -> String {
        guard let data = body.data(using: .utf8),
              let envelope = try? JSONDecoder().decode(APIErrorEnvelope.self, from: data),
              let message = envelope.error?.message else {
            return String(body.prefix(240)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return message
    }
}

// MARK: - Wire Models

private struct ChatCompletionRequest: Encodable {
    struct Message: Encodable {
        let role: String
        let content: String
    }

    struct StreamOptions: Encodable {
        let include_usage: Bool
    }

    let model: String
    let messages: [Message]
    let temperature: Double
    let stream: Bool
    let max_tokens: Int?
    let stream_options: StreamOptions?
}

private struct WireUsage: Decodable {
    let prompt_tokens: Int?
    let completion_tokens: Int?
    let total_tokens: Int?
}

private struct ChatCompletionChunk: Decodable {
    struct Choice: Decodable {
        struct Delta: Decodable {
            let content: String?
        }
        let delta: Delta?
    }
    let choices: [Choice]?
    let usage: WireUsage?
}

private struct ChatCompletionResponse: Decodable {
    struct Choice: Decodable {
        struct Message: Decodable {
            let content: String?
        }
        let message: Message?
    }
    let choices: [Choice]?
    let usage: WireUsage?
}

private struct APIErrorEnvelope: Decodable {
    struct Inner: Decodable {
        let message: String?
    }
    let error: Inner?
}

private struct OllamaTagsResponse: Decodable {
    struct Model: Decodable {
        let name: String
    }
    let models: [Model]
}
