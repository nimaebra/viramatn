// AUTO-GENERATED from shared/providers.json by scripts/sync-shared.mjs
// Do not edit manually; run `node scripts/sync-shared.mjs` after changing shared/providers.json.

enum GeneratedProviders {
    static let all: [String: ProviderMetadata] = [
        "gemini": ProviderMetadata(
            defaultBaseURL: "https://generativelanguage.googleapis.com/v1beta/openai",
            defaultModel: "gemini-3.5-flash-lite",
            recommendedModels: ["gemini-3.5-flash-lite", "gemini-3.8-flash", "gemini-2.5-flash-lite"],
            requiresAPIKey: true,
            supportsCustomBaseURL: false,
            apiKeyHelpURL: "https://aistudio.google.com/apikey",
            modelParameters: [
                "gemini-3.5-flash-lite": ModelParameters(reasoningEffort: "minimal", includeReasoning: nil, thinking: nil),
                "gemini-3.8-flash": ModelParameters(reasoningEffort: "low", includeReasoning: nil, thinking: nil),
                "gemini-2.5-flash-lite": ModelParameters(reasoningEffort: "none", includeReasoning: nil, thinking: nil)
            ],
            retiredModels: [
                "gemini-2.5-flash": "gemini-3.5-flash-lite",
                "gemini-2.5-pro": "gemini-3.8-flash",
                "gemini-2.0-flash": "gemini-3.5-flash-lite",
                "gemini-2.0-flash-lite": "gemini-3.5-flash-lite"
            ]
        ),
        "groq": ProviderMetadata(
            defaultBaseURL: "https://api.groq.com/openai/v1",
            defaultModel: "openai/gpt-oss-120b",
            recommendedModels: ["openai/gpt-oss-120b", "openai/gpt-oss-20b"],
            requiresAPIKey: true,
            supportsCustomBaseURL: false,
            apiKeyHelpURL: "https://console.groq.com/keys",
            modelParameters: [
                "openai/gpt-oss-120b": ModelParameters(reasoningEffort: "low", includeReasoning: false, thinking: nil),
                "openai/gpt-oss-20b": ModelParameters(reasoningEffort: "low", includeReasoning: false, thinking: nil)
            ],
            retiredModels: [
                "llama-3.3-70b-versatile": "openai/gpt-oss-120b",
                "llama-3.1-8b-instant": "openai/gpt-oss-20b",
                "meta-llama/llama-4-scout-17b-16e-instruct": "openai/gpt-oss-120b",
                "qwen/qwen3-32b": "openai/gpt-oss-120b"
            ]
        ),
        "openRouter": ProviderMetadata(
            defaultBaseURL: "https://openrouter.ai/api/v1",
            defaultModel: "google/gemma-4-31b-it:free",
            recommendedModels: ["google/gemma-4-31b-it:free", "z-ai/glm-5.3:free", "google/gemini-3.5-flash-lite", "google/gemini-3.8-flash", "anthropic/claude-haiku-5.5", "anthropic/claude-sonnet-5.6"],
            requiresAPIKey: true,
            supportsCustomBaseURL: false,
            apiKeyHelpURL: "https://openrouter.ai/keys",
            modelParameters: [
                "z-ai/glm-5.3:free": ModelParameters(reasoningEffort: "low", includeReasoning: nil, thinking: nil),
                "google/gemini-3.5-flash-lite": ModelParameters(reasoningEffort: "minimal", includeReasoning: nil, thinking: nil),
                "google/gemini-3.8-flash": ModelParameters(reasoningEffort: "low", includeReasoning: nil, thinking: nil),
                "anthropic/claude-haiku-5.5": ModelParameters(reasoningEffort: "none", includeReasoning: nil, thinking: nil),
                "anthropic/claude-sonnet-5.6": ModelParameters(reasoningEffort: "low", includeReasoning: nil, thinking: nil)
            ],
            retiredModels: [
                "meta-llama/llama-3.3-70b-instruct:free": "google/gemma-4-31b-it:free",
                "google/gemma-3-27b-it:free": "google/gemma-4-31b-it:free",
                "qwen/qwen3-32b:free": "google/gemma-4-31b-it:free",
                "google/gemini-2.5-flash": "google/gemini-3.5-flash-lite",
                "anthropic/claude-sonnet-4": "anthropic/claude-sonnet-5.6"
            ]
        ),
        "deepSeek": ProviderMetadata(
            defaultBaseURL: "https://api.deepseek.com",
            defaultModel: "deepseek-flash",
            recommendedModels: ["deepseek-flash", "deepseek-v4-pro"],
            requiresAPIKey: true,
            supportsCustomBaseURL: false,
            apiKeyHelpURL: "https://platform.deepseek.com/api_keys",
            modelParameters: [
                "deepseek-flash": ModelParameters(reasoningEffort: nil, includeReasoning: nil, thinking: "disabled"),
                "deepseek-v4-pro": ModelParameters(reasoningEffort: nil, includeReasoning: nil, thinking: "disabled")
            ],
            retiredModels: [
                "deepseek-chat": "deepseek-flash",
                "deepseek-reasoner": "deepseek-flash",
                "deepseek-v4-flash": "deepseek-flash"
            ]
        ),
        "ollama": ProviderMetadata(
            defaultBaseURL: "http://localhost:11434/v1",
            defaultModel: "qwen2.5:7b",
            recommendedModels: ["qwen2.5:7b", "gemma3:12b", "qwen3:8b", "aya-expanse:8b"],
            requiresAPIKey: false,
            supportsCustomBaseURL: true,
            apiKeyHelpURL: "https://ollama.com/download",
            modelParameters: [:],
            retiredModels: [:]
        ),
        "custom": ProviderMetadata(
            defaultBaseURL: "https://api.openai.com/v1",
            defaultModel: "gpt-6-luna",
            recommendedModels: ["gpt-6-luna"],
            requiresAPIKey: false,
            supportsCustomBaseURL: true,
            apiKeyHelpURL: nil,
            modelParameters: [:],
            retiredModels: [
                "gpt-4.1-mini": "gpt-6-luna",
                "gpt-4.1": "gpt-6-luna",
                "gpt-4o-mini": "gpt-6-luna"
            ]
        ),
    ]
}
