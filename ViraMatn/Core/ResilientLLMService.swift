import Foundation

public final class ResilientLLMService: @unchecked Sendable {
    private let provider: LLMProvider
    public let circuitBreaker: CircuitBreaker

    public init(provider: LLMProvider, circuitBreaker: CircuitBreaker = CircuitBreaker()) {
        self.provider = provider
        self.circuitBreaker = circuitBreaker
    }

    public func streamWithFallback(
        request: RefinementRequest,
        systemPrompt: String,
        chain: [LLMConfiguration],
        keychain: APIKeyStoring,
        firstTokenTimeoutSeconds: TimeInterval?
    ) -> AsyncThrowingStream<LLMStreamEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                guard !chain.isEmpty else {
                    continuation.finish(throwing: LLMError.missingAPIKey(.gemini))
                    return
                }

                let now = Date()
                let healthy = chain.filter { !circuitBreaker.isOpen(for: $0, now: now) }
                let cooling = chain.filter { circuitBreaker.isOpen(for: $0, now: now) }
                let orderedChain = healthy.isEmpty ? cooling : (healthy + cooling)

                var lastError: Error = LLMError.emptyResponse

                for index in orderedChain.indices {
                    if Task.isCancelled {
                        continuation.finish(throwing: LLMError.cancelled)
                        return
                    }

                    let config = orderedChain[index]
                    let hasNextCandidate = (index + 1) < orderedChain.count
                    continuation.yield(
                        .attemptStarted(
                            config: config,
                            attemptIndex: index,
                            totalAttempts: orderedChain.count
                        )
                    )

                    let apiKey = keychain.loadAPIKey(for: config.provider)
                    let effectiveTimeout: TimeInterval? = hasNextCandidate
                        ? (firstTokenTimeoutSeconds ?? config.firstTokenTimeoutSeconds)
                        : nil

                    do {
                        try await runSingleCandidate(
                            request: request,
                            systemPrompt: systemPrompt,
                            config: config,
                            apiKey: apiKey,
                            firstTokenTimeoutSeconds: effectiveTimeout,
                            continuation: continuation
                        )
                        circuitBreaker.recordSuccess(for: config)
                        continuation.finish()
                        return
                    } catch let error as LLMError {
                        if error == .cancelled && !Task.isCancelled {
                            // Inner cancellation not triggered by outer task means first-token timeout fired
                            lastError = error
                        } else if error == .cancelled || Task.isCancelled {
                            continuation.finish(throwing: LLMError.cancelled)
                            return
                        } else {
                            lastError = error
                        }

                        // A cut-off answer means the limit was too low, not that the model is unhealthy.
                        if error != .incompleteResponse {
                            circuitBreaker.recordFailure(
                                for: config,
                                isRateLimited: error == .rateLimited
                            )
                        }

                        if hasNextCandidate && shouldFailover(on: error) {
                            let nextConfig = orderedChain[index + 1]
                            continuation.yield(
                                .failedOver(
                                    from: config,
                                    to: nextConfig,
                                    reason: error.localizedMessage(for: .english)
                                )
                            )
                            continue
                        } else {
                            continuation.finish(throwing: error)
                            return
                        }
                    } catch is CancellationError {
                        continuation.finish(throwing: LLMError.cancelled)
                        return
                    } catch {
                        lastError = error
                        circuitBreaker.recordFailure(for: config, isRateLimited: false)
                        if hasNextCandidate {
                            let nextConfig = orderedChain[index + 1]
                            continuation.yield(
                                .failedOver(
                                    from: config,
                                    to: nextConfig,
                                    reason: error.localizedDescription
                                )
                            )
                            continue
                        } else {
                            continuation.finish(throwing: error)
                            return
                        }
                    }
                }

                continuation.finish(throwing: lastError)
            }

            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    private func runSingleCandidate(
        request: RefinementRequest,
        systemPrompt: String,
        config: LLMConfiguration,
        apiKey: String?,
        firstTokenTimeoutSeconds: TimeInterval?,
        continuation: AsyncThrowingStream<LLMStreamEvent, Error>.Continuation
    ) async throws {
        final class AttemptState: @unchecked Sendable {
            private let lock = NSLock()
            var receivedFirstDelta = false
            var timedOut = false

            func markFirstDelta() {
                lock.withLock { receivedFirstDelta = true }
            }

            func hasReceivedFirstDelta() -> Bool {
                lock.withLock { receivedFirstDelta }
            }

            func markTimedOut() {
                lock.withLock { timedOut = true }
            }

            func didTimeOut() -> Bool {
                lock.withLock { timedOut }
            }
        }

        let state = AttemptState()
        let eventStream = provider.streamRefinementEvents(
            request: request,
            systemPrompt: systemPrompt,
            config: config,
            apiKey: apiKey
        )

        let streamTask = Task<Void, Error> {
            for try await event in eventStream {
                try Task.checkCancellation()
                switch event {
                case .textDelta:
                    state.markFirstDelta()
                    continuation.yield(event)
                case .usage:
                    continuation.yield(event)
                case .attemptStarted, .failedOver:
                    break
                }
            }
            try Task.checkCancellation()
        }

        let watchdogTask: Task<Void, Never>? = if let timeout = firstTokenTimeoutSeconds, timeout > 0 {
            Task {
                let nanos = UInt64(max(0.05, timeout) * 1_000_000_000)
                try? await Task.sleep(nanoseconds: nanos)
                guard !Task.isCancelled else { return }
                if !state.hasReceivedFirstDelta() {
                    state.markTimedOut()
                    streamTask.cancel()
                }
            }
        } else {
            nil
        }

        do {
            try await withTaskCancellationHandler {
                try await streamTask.value
            } onCancel: {
                streamTask.cancel()
                watchdogTask?.cancel()
            }
            watchdogTask?.cancel()
            if state.didTimeOut() && !Task.isCancelled {
                let displaySeconds = max(1, Int(ceil(firstTokenTimeoutSeconds ?? 8)))
                throw LLMError.firstTokenTimeout(displaySeconds)
            }
        } catch {
            watchdogTask?.cancel()
            if state.didTimeOut() && !Task.isCancelled {
                let displaySeconds = max(1, Int(ceil(firstTokenTimeoutSeconds ?? 8)))
                throw LLMError.firstTokenTimeout(displaySeconds)
            }
            throw error
        }
    }

    private func shouldFailover(on error: LLMError) -> Bool {
        switch error {
        case .cancelled:
            return false
        case .incompleteResponse:
            // A backup model would get the same output limit and be billed for the same cut-off answer.
            return false
        case .rateLimited,
             .serverError,
             .networkError,
             .modelNotFound,
             .ollamaNotRunning,
             .emptyResponse,
             .firstTokenTimeout,
             .runawayStream,
             .unauthorized,
             .missingAPIKey,
             .insecureBaseURL,
             .invalidBaseURL:
            return true
        case .budgetExceeded,
             .rateLimitGuard,
             .inputTooLong:
            return false
        }
    }
}
