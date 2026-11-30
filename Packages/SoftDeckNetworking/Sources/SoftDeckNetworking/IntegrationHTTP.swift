import Foundation
import SoftDeckModels
import SoftDeckSecurity

public struct IntegrationHTTP: Sendable {
    public struct Transport: Sendable {
        let send: @Sendable (URLRequest, @Sendable (Data) async throws -> Void) async throws -> Int

        public init(send: @escaping @Sendable (URLRequest, @Sendable (Data) async throws -> Void) async throws -> Int) {
            self.send = send
        }

        public static let urlSession = Self { request, consume in
            let settings = URLSessionConfiguration.ephemeral
            settings.httpCookieStorage = nil
            settings.httpShouldSetCookies = false
            settings.urlCredentialStorage = nil
            settings.urlCache = nil
            settings.requestCachePolicy = .reloadIgnoringLocalCacheData
            settings.timeoutIntervalForRequest = request.timeoutInterval
            settings.timeoutIntervalForResource = request.timeoutInterval
            let session = URLSession(configuration: settings, delegate: BlockRedirects(), delegateQueue: nil)
            defer { session.invalidateAndCancel() }
            let (bytes, response) = try await session.bytes(for: request)
            guard let http = response as? HTTPURLResponse else { throw IntegrationFailure.invalidResponse }
            guard (200 ..< 300).contains(http.statusCode) else { return http.statusCode }
            guard http.expectedContentLength <= 524_288 else { throw IntegrationFailure.responseTooLarge }
            let streaming = http.mimeType == "text/event-stream"
            var chunk = Data()
            for try await byte in bytes {
                chunk.append(byte)
                if chunk.count == 4096 || (streaming && byte == 10) {
                    try await consume(chunk)
                    chunk.removeAll(keepingCapacity: true)
                }
            }
            if !chunk.isEmpty {
                try await consume(chunk)
            }
            return http.statusCode
        }
    }

    private let vault: IntegrationVault
    private let transport: Transport
    private let checkDNS: @Sendable (IntegrationEndpoint) async throws -> Void

    public init(
        vault: IntegrationVault, transport: Transport = .urlSession,
        checkDNS: @escaping @Sendable (IntegrationEndpoint) async throws -> Void = IntegrationEndpoint.checkDNS
    ) {
        self.vault = vault
        self.transport = transport
        self.checkDNS = checkDNS
    }

    public func endpoint(for definition: IntegrationDefinition) throws -> IntegrationEndpoint {
        try definition.validate()
        return try definition.kind.isAI
            ? IntegrationProviders.request(for: definition).endpoint
            : IntegrationEndpoint(definition.endpoint)
    }

    public func execute(
        _ definition: IntegrationDefinition, progress: @escaping @Sendable (String) async -> Void = { _ in }
    ) async throws -> IntegrationOutcome {
        guard definition.enabled else { throw IntegrationFailure.disabled }
        let target = try endpoint(for: definition)
        try await checkDNS(target)
        let request = try await makeRequest(definition, target: target)
        try Task.checkCancellation()
        let reader = IntegrationBody(kind: definition.kind, progress: progress)
        let status: Int
        do {
            status = try await transport.send(request) { try await reader.consume($0) }
        } catch let failure as IntegrationFailure {
            throw failure
        } catch {
            if Task.isCancelled || (error as? URLError)?.code == .cancelled {
                throw CancellationError()
            }
            let code = (error as? URLError)?.code
            if code == .timedOut {
                throw IntegrationFailure.unknownOutcome
            }
            if code == .notConnectedToInternet || code == .cannotFindHost {
                throw IntegrationFailure.unavailable
            }
            throw IntegrationFailure.unknownOutcome
        }
        try Self.checkStatus(status)
        return try await reader.outcome(status: status, path: definition.responsePath)
    }

    private func makeRequest(
        _ definition: IntegrationDefinition, target: IntegrationEndpoint
    ) async throws -> URLRequest {
        var request = URLRequest(url: target.url, timeoutInterval: TimeInterval(definition.timeoutSeconds))
        if definition.kind.isAI {
            let provider = try IntegrationProviders.request(for: definition)
            request.httpMethod = "POST"
            request.httpBody = provider.body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
            for (name, value) in provider.headers {
                request.setValue(value, forHTTPHeaderField: name)
            }
            if let id = definition.credential {
                let secret = try await vault.resolve(id, origin: target.origin)
                request.setValue(provider.credentialHeader == "Authorization" ? "Bearer " + secret : secret,
                                 forHTTPHeaderField: provider.credentialHeader)
            } else if definition.kind != .compatible {
                throw IntegrationFailure.invalidCredential
            }
        } else {
            request.httpMethod = definition.method.rawValue
            if !definition.body.isEmpty {
                let data = Data(definition.body.utf8)
                let isJSON = definition.contentType == .json
                if isJSON, (try? JSONDecoder().decode(IntegrationJSON.self, from: data)) == nil {
                    throw IntegrationFailure.invalidConfiguration
                }
                request.httpBody = data
                request.setValue(definition.contentType.rawValue, forHTTPHeaderField: "Content-Type")
            }
            try await authorize(&request, definition: definition, origin: target.origin)
        }
        return request
    }

    private func authorize(
        _ request: inout URLRequest, definition: IntegrationDefinition, origin: String
    ) async throws {
        guard definition.authentication != .none else { return }
        guard let id = definition.credential else { throw IntegrationFailure.invalidCredential }
        let secret = try await vault.resolve(id, origin: origin)
        switch definition.authentication {
        case .none: break
        case .bearer: request.setValue("Bearer " + secret, forHTTPHeaderField: "Authorization")
        case .apiKey: request.setValue(secret, forHTTPHeaderField: "X-API-Key")
        case .basic:
            guard let colon = secret.firstIndex(of: ":"), colon != secret.startIndex else {
                throw IntegrationFailure.invalidCredential
            }
            request.setValue("Basic " + Data(secret.utf8).base64EncodedString(), forHTTPHeaderField: "Authorization")
        }
    }

    private static func checkStatus(_ status: Int) throws {
        switch status {
        case 200 ..< 300: return
        case 300 ..< 400: throw IntegrationFailure.blockedRedirect
        case 401, 403: throw IntegrationFailure.invalidCredential
        case 429: throw IntegrationFailure.throttled
        case 500 ..< 600: throw IntegrationFailure.unknownOutcome
        default: throw IntegrationFailure.rejected
        }
    }
}

private final class BlockRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _: URLSession, task _: URLSessionTask, willPerformHTTPRedirection _: HTTPURLResponse,
        newRequest _: URLRequest
    ) async -> URLRequest? {
        nil
    }
}
