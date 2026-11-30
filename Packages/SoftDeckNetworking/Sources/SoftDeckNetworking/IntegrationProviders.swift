import Foundation
import SoftDeckModels

struct ProviderRequest {
    let endpoint: IntegrationEndpoint
    let body: Data
    let headers: [String: String]
    let credentialHeader: String
}

enum IntegrationProviders {
    static func request(for definition: IntegrationDefinition) throws -> ProviderRequest {
        let model = definition.providerModel
        let text = definition.body
        let system = definition.instruction.isEmpty ? nil : definition.instruction
        let tokens = definition.tokenLimit
        let json = JSONEncoder()
        if definition.kind != .gemini {
            json.keyEncodingStrategy = .convertToSnakeCase
        }
        switch definition.kind {
        case .openAI, .compatible:
            let root = definition.kind.officialEndpoint ?? definition.endpoint
            let endpoint = try IntegrationEndpoint(root)
            guard endpoint.url.path.isEmpty || endpoint.url.path == "/", endpoint.url.query == nil else {
                throw IntegrationFailure.invalidConfiguration
            }
            let payload = OpenAIInput(model: model, input: text, instructions: system, maxOutputTokens: tokens)
            return try ProviderRequest(endpoint: IntegrationEndpoint(endpoint.origin + "/v1/responses"),
                                       body: json.encode(payload), headers: [:], credentialHeader: "Authorization")
        case .gemini:
            let path = "/v1beta/models/\(model):streamGenerateContent?alt=sse"
            let payload = GeminiInput(contents: [.init(parts: [.init(text: text)])],
                                      systemInstruction: system.map { .init(parts: [.init(text: $0)]) },
                                      generationConfig: .init(maxOutputTokens: tokens))
            let endpoint = try IntegrationEndpoint("https://generativelanguage.googleapis.com" + path)
            return try ProviderRequest(endpoint: endpoint, body: json.encode(payload),
                                       headers: [:], credentialHeader: "x-goog-api-key")
        case .claude:
            let payload = ClaudeInput(model: model, maxTokens: tokens, system: system,
                                      messages: [.init(role: "user", content: text)])
            return try ProviderRequest(endpoint: IntegrationEndpoint("https://api.anthropic.com/v1/messages"),
                                       body: json.encode(payload),
                                       headers: ["anthropic-version": "2026-10-21"],
                                       credentialHeader: "Authorization")
        case .rest, .webhook:
            throw IntegrationFailure.invalidConfiguration
        }
    }
}

private struct OpenAIInput: Encodable {
    let model: String
    let input: String
    let instructions: String?
    let maxOutputTokens: Int
    let stream = true
    let store = false
}

private struct GeminiInput: Encodable {
    struct Content: Encodable { let parts: [Part] }
    struct Part: Encodable { let text: String }
    struct Generation: Encodable { let maxOutputTokens: Int }

    let contents: [Content]
    let systemInstruction: Content?
    let generationConfig: Generation
}

private struct ClaudeInput: Encodable {
    struct Message: Encodable { let role: String; let content: String }

    let model: String
    let maxTokens: Int
    let system: String?
    let messages: [Message]
    let stream = true
}

struct ProviderStream {
    private(set) var text = ""
    private(set) var inputTokens: Int?
    private(set) var outputTokens: Int?
    private(set) var complete = false
    private var geminiFinished = false

    mutating func receive(_ data: Data, for kind: IntegrationKind) throws -> String {
        guard !complete else { return "" }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let event = try decoder.decode(ProviderEvent.self, from: data)
        let fragment = switch kind {
        case .openAI, .compatible: try receiveOpenAI(event)
        case .gemini: try receiveGemini(event)
        case .claude: try receiveClaude(event)
        default: throw IntegrationFailure.invalidResponse
        }
        guard text.utf8.count + fragment.utf8.count <= 128 * 1024 else { throw IntegrationFailure.responseTooLarge }
        text += fragment
        return fragment
    }

    mutating func end(_ kind: IntegrationKind) throws {
        if kind == .gemini, geminiFinished {
            complete = true
        }
        guard complete, !text.isEmpty, Self.validUsage(inputTokens), Self.validUsage(outputTokens)
        else { throw IntegrationFailure.invalidResponse }
    }

    private static func validUsage(_ total: Int?) -> Bool {
        total.map { (0 ... 10_000_000).contains($0) } ?? true
    }

    private mutating func receiveOpenAI(_ event: ProviderEvent) throws -> String {
        switch event.type {
        case "response.output_text.delta":
            return event.delta?.plain ?? ""
        case "response.completed":
            complete = true
            inputTokens = event.response?.usage?.inputTokens
            outputTokens = event.response?.usage?.outputTokens
        case "error", "response.failed", "response.incomplete":
            throw IntegrationFailure.rejected
        default: break
        }
        return ""
    }

    private mutating func receiveClaude(_ event: ProviderEvent) throws -> String {
        switch event.type {
        case "content_block_delta":
            if event.delta?.fields?.type == "text_delta" {
                return event.delta?.fields?.text ?? ""
            }
        case "message_start":
            inputTokens = event.message?.usage?.inputTokens
        case "message_delta":
            inputTokens = event.usage?.inputTokens ?? inputTokens
            outputTokens = event.usage?.outputTokens
            if event.delta?.fields?.stopReason == "refusal" {
                throw IntegrationFailure.rejected
            }
        case "message_stop":
            complete = true
        case "error":
            throw IntegrationFailure.rejected
        default:
            break
        }
        return ""
    }

    private mutating func receiveGemini(_ event: ProviderEvent) throws -> String {
        if event.error != nil || event.promptFeedback?.blockReason != nil {
            throw IntegrationFailure.rejected
        }
        if let usage = event.usageMetadata {
            inputTokens = usage.promptTokenCount
            outputTokens = usage.candidatesTokenCount
        }
        guard let candidate = event.candidates?.first else { return "" }
        if let reason = candidate.finishReason {
            guard ["STOP", "MAX_TOKENS"].contains(reason) else { throw IntegrationFailure.rejected }
            geminiFinished = true
        }
        return candidate.content?.parts?.filter { $0.thought != true }.compactMap(\.text).joined() ?? ""
    }
}

private struct ProviderEvent: Decodable {
    struct Usage: Decodable {
        let inputTokens: Int?
        let outputTokens: Int?
        let promptTokenCount: Int?
        let candidatesTokenCount: Int?
    }

    struct Metadata: Decodable { let usage: Usage? }
    struct Candidate: Decodable {
        let content: Content?
        let finishReason: String?
    }

    struct Content: Decodable { let parts: [Part]? }
    struct Part: Decodable { let text: String?; let thought: Bool? }
    struct Feedback: Decodable { let blockReason: String? }
    struct ProviderError: Decodable { let message: String? }
    struct DeltaFields: Decodable {
        let type: String?
        let text: String?
        let stopReason: String?
    }

    struct Delta: Decodable {
        let plain: String?
        let fields: DeltaFields?

        init(from decoder: any Decoder) throws {
            let container = try decoder.singleValueContainer()
            plain = try? container.decode(String.self)
            fields = plain == nil ? try container.decode(DeltaFields.self) : nil
        }
    }

    let type: String?
    let delta: Delta?
    let response: Metadata?
    let message: Metadata?
    let usage: Usage?
    let error: ProviderError?
    let promptFeedback: Feedback?
    let usageMetadata: Usage?
    let candidates: [Candidate]?
}
