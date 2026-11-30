import Foundation
import SoftDeckModels
@testable import SoftDeckNetworking
import SoftDeckSecurity
import Testing

private actor TestVault: SecureStorage {
    private var values: [SecureStorageKey: Data] = [:]

    func read(_ key: SecureStorageKey) -> Data? {
        values[key]
    }

    func write(_ data: Data, for key: SecureStorageKey) {
        values[key] = data
    }

    func remove(_ key: SecureStorageKey) {
        values[key] = nil
    }
}

private func sample(_ kind: IntegrationKind = .rest) -> IntegrationDefinition {
    var definition = IntegrationDefinition()
    definition.name = "Sample"
    definition.kind = kind
    definition.endpoint = "https://service.example.com/api"
    definition.providerModel = "fixture-model"
    if kind.isAI {
        definition.body = "Hello"
        definition.credential = CredentialID()
    }
    return definition
}

@Test func integrationEndpointRequiresAValidPublicHTTPSOrigin() throws {
    let good = try IntegrationEndpoint("https://example.com:443/a?limit=3")
    #expect(good.origin == "https://example.com")
    for endpoint in [
        "http://example.com", "https://127.0.0.1", "https://[::1]", "https://example.com:444",
        "https://admin@example.com", "https://workspace.local", "https://example.com/#frag",
        "https://example.com./",
    ] {
        #expect(throws: IntegrationFailure.blockedEndpoint) { try IntegrationEndpoint(endpoint) }
    }
    #expect(throws: IntegrationFailure.invalidConfiguration) {
        try IntegrationEndpoint("https://example.com/?access%5ftoken=placeholder")
    }
    for address in [
        "0.0.0.0", "10.10.1.2", "127.1.2.3", "169.254.169.254", "192.168.1.2", "224.1.1.1",
        "100.64.3.1", "172.16.0.4", "::ffff:127.0.0.1", "fc00::1", "fe80::1", "2001:db8::1",
    ] {
        #expect(!IntegrationEndpoint.publicAddress(address))
    }
    #expect(IntegrationEndpoint.publicAddress("1.1.1.1"))
    #expect(IntegrationEndpoint.publicAddress("2606:4700:4700::1111"))
}

@Test func integrationVaultScopesRotatesAndRemovesCredentials() async throws {
    let vault = IntegrationVault(storage: TestVault())
    let key = CredentialID()
    try await vault.replace("fixture-placeholder", id: key, origin: "https://example.com")
    await #expect(throws: IntegrationFailure.invalidCredential) {
        try await vault.resolve(key, origin: "https://other.example.com")
    }
    try await vault.replace("fixture-replacement", id: key, origin: "https://example.com")
    #expect(try await vault.resolve(key, origin: "https://example.com") == "fixture-replacement")
    try await vault.remove(key)
    await #expect(throws: IntegrationFailure.invalidCredential) {
        try await vault.resolve(key, origin: "https://example.com")
    }
}

@Test func integrationMapsResponseAndInjectsBoundBearer() async throws {
    let vault = IntegrationVault(storage: TestVault())
    var definition = sample()
    let key = CredentialID()
    try await vault.replace("fixture-placeholder", id: key, origin: "https://service.example.com")
    definition.credential = key
    definition.authentication = .bearer
    definition.responsePath = "data.1.name"
    let transport = IntegrationHTTP.Transport { request, consume in
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer fixture-placeholder")
        #expect(request.httpMethod == "GET")
        try await consume(Data(#"{"data":[0,{"name":"softdeck"}]}"#.utf8))
        return 200
    }
    let service = IntegrationHTTP(vault: vault, transport: transport, checkDNS: { _ in })
    let result = try await service.execute(definition)
    #expect(result.text == "softdeck")
    #expect(result.value == .string("softdeck"))
    definition.endpoint = "https://other.example.com/api"
    let wrongOrigin = definition
    await #expect(throws: IntegrationFailure.invalidCredential) { try await service.execute(wrongOrigin) }
}

@Test func integrationDNSPreflightAndRedirectsFailClosed() async throws {
    let definition = sample()
    let vault = IntegrationVault(storage: TestVault())
    let blocked = IntegrationHTTP(vault: vault, transport: .init { _, _ in
        Issue.record("Network was reached despite a rejected DNS preflight")
        return 200
    }, checkDNS: { _ in throw IntegrationFailure.blockedEndpoint })
    await #expect(throws: IntegrationFailure.blockedEndpoint) { try await blocked.execute(definition) }

    let redirect = IntegrationHTTP(vault: vault, transport: .init { _, _ in 307 }, checkDNS: { _ in })
    await #expect(throws: IntegrationFailure.blockedRedirect) { try await redirect.execute(definition) }
}

@Test func integrationRejectsOversizeAndClassifiesAmbiguousTimeout() async throws {
    let definition = sample()
    let vault = IntegrationVault(storage: TestVault())
    let oversize = IntegrationHTTP(vault: vault, transport: .init { _, consume in
        try await consume(Data(repeating: 32, count: 524_289))
        return 200
    }, checkDNS: { _ in })
    await #expect(throws: IntegrationFailure.responseTooLarge) { try await oversize.execute(definition) }
    let timedOut = IntegrationHTTP(vault: vault, transport: .init { _, _ in throw URLError(.timedOut) },
                                   checkDNS: { _ in })
    await #expect(throws: IntegrationFailure.unknownOutcome) { try await timedOut.execute(definition) }
}

@Test(arguments: [IntegrationKind.openAI, .gemini, .claude])
func providerContractsGenerateBoundRequestsAndParseStreamingPayload(_ kind: IntegrationKind) async throws {
    let definition = sample(kind)
    let key = try #require(definition.credential)
    let origin = try #require(kind.officialEndpoint)
    let vault = IntegrationVault(storage: TestVault())
    try await vault.replace("fixture-placeholder", id: key, origin: origin)
    let transport = IntegrationHTTP.Transport { request, consume in
        let body = try #require(request.httpBody)
        let url = try #require(request.url)
        let sent = try #require(String(bytes: body, encoding: .utf8))
        #expect(sent.contains("fixture-model") || url.path.contains("fixture-model"))
        #expect(request.httpMethod == "POST")
        let wire: [String]
        switch kind {
        case .openAI:
            #expect(url.path == "/v1/responses")
            #expect(sent.contains(#""store":false"#))
            wire = [
                #"{"type":"response.output_text.delta","delta":"Hi"}"#,
                #"{"type":"response.completed","response":{"usage":{"input_tokens":2,"output_tokens":1}}}"#,
            ]
        case .gemini:
            #expect(url.path.hasSuffix(":streamGenerateContent"))
            #expect(request.value(forHTTPHeaderField: "x-goog-api-key") == "fixture-placeholder")
            wire = [
                #"{"candidates":[{"content":{"parts":[{"text":"Hi"}]},"finishReason":"STOP"}]}"#,
                #"{"usageMetadata":{"promptTokenCount":2,"candidatesTokenCount":1}}"#,
            ]
        case .claude:
            #expect(url.path == "/v1/messages")
            #expect(request.value(forHTTPHeaderField: "anthropic-version") == "2026-10-21")
            wire = [
                #"{"type":"message_start","message":{"usage":{"input_tokens":2}}}"#,
                #"{"type":"content_block_delta","delta":{"type":"text_delta","text":"Hi"}}"#,
                #"{"type":"message_delta","usage":{"output_tokens":1}}"#,
                #"{"type":"message_stop"}"#,
            ]
        default:
            throw IntegrationFailure.invalidConfiguration
        }
        for event in wire {
            try await consume(Data("da".utf8))
            try await consume(Data("ta: \(event)\r\n\r\n".utf8))
        }
        return 200
    }
    let client = IntegrationHTTP(vault: vault, transport: transport, checkDNS: { _ in })
    let result = try await client.execute(definition)
    #expect(result.text == "Hi")
    #expect(result.inputTokens == 2)
    #expect(result.outputTokens == 1)
}

@Test func incompleteProviderStreamIsNotASuccess() async throws {
    let definition = sample(.openAI)
    let key = try #require(definition.credential)
    let vault = IntegrationVault(storage: TestVault())
    try await vault.replace("fixture-placeholder", id: key, origin: "https://api.openai.com")
    let service = IntegrationHTTP(vault: vault, transport: .init { _, consume in
        let event = #"{"type":"response.output_text.delta","delta":"Partial"}"#
        try await consume(Data("data: \(event)\n\n".utf8))
        return 200
    }, checkDNS: { _ in })
    await #expect(throws: IntegrationFailure.invalidResponse) { try await service.execute(definition) }
}

@Test func integrationCancelsPendingTransportWithoutAutomaticReplay() async throws {
    let started = AsyncStream<Bool>.makeStream(bufferingPolicy: .bufferingNewest(1))
    let transport = IntegrationHTTP.Transport { _, _ in
        started.continuation.yield(true)
        try await Task.sleep(for: .seconds(600))
        return 200
    }
    let vault = IntegrationVault(storage: TestVault())
    let service = IntegrationHTTP(vault: vault, transport: transport, checkDNS: { _ in })
    let execution = Task { try await service.execute(sample()) }
    var signal = started.stream.makeAsyncIterator()
    _ = await signal.next()
    execution.cancel()
    await #expect(throws: CancellationError.self) { try await execution.value }
}

@Test func measuresIntegrationDecodingUsingFixtureTransport() async throws {
    let vault = IntegrationVault(storage: TestVault())
    let transport = IntegrationHTTP.Transport { _, consume in
        try await consume(Data(#"{"ready":true}"#.utf8))
        return 200
    }
    let service = IntegrationHTTP(vault: vault, transport: transport, checkDNS: { _ in })
    var definition = sample()
    definition.responsePath = "ready"
    let clock = ContinuousClock()
    let start = clock.now
    for _ in 0 ..< 100 {
        let result = try await service.execute(definition)
        #expect(result.value == .boolean(true))
    }
    print("Integration benchmark: 100 fixture round trips, \(start.duration(to: clock.now))")
}
