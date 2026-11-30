import Foundation

public struct CloudIdentity: Sendable {
    public let account: UUID
    fileprivate let token: String
}

public struct WorkspaceHead: Decodable, Sendable {
    public let revision: Int64
    public let envelope: EncryptedWorkspace?

    public init(revision: Int64, envelope: EncryptedWorkspace?) {
        self.revision = revision
        self.envelope = envelope
    }
}

public protocol CloudProvider: Sendable {
    func fetch(workspace: UUID) async throws -> WorkspaceHead
    func commit(_ change: EncryptedWorkspace, base: Int64) async throws -> Int64
}

public struct SupabaseCloud: Sendable {
    private let origin: URL
    private let key: String
    private let identity: CloudIdentity?
    private let request: @Sendable (URLRequest) async throws -> (Data, Int)

    public init(origin: String, publishableKey: String) throws {
        try self.init(origin: origin, publishableKey: publishableKey, request: Self.send)
    }

    init(
        origin: String, publishableKey: String,
        request: @escaping @Sendable (URLRequest) async throws -> (Data, Int)
    ) throws {
        guard let url = URLComponents(string: origin), url.scheme == "https", url.port == nil,
              url.path.isEmpty || url.path == "/", url.user == nil, url.password == nil,
              url.query == nil, url.fragment == nil, let host = url.host, let address = url.url,
              Self.validHost(host), publishableKey.hasPrefix("sb_publishable_"),
              publishableKey.utf8.count <= 128,
              publishableKey.utf8.allSatisfy(Self.validKeyByte) else { throw CloudFailure.invalidConfiguration }
        self.init(origin: address, key: publishableKey, identity: nil, request: request)
    }

    private init(
        origin: URL, key: String, identity: CloudIdentity?,
        request: @escaping @Sendable (URLRequest) async throws -> (Data, Int)
    ) {
        self.origin = origin
        self.key = key
        self.identity = identity
        self.request = request
    }

    private static func validHost(_ value: String) -> Bool {
        let parts = value.split(separator: ".")
        return parts.count == 3 && value.hasSuffix(".supabase.co") && parts[0].utf8.count == 20
            && parts[0].utf8.allSatisfy { (97 ... 122).contains($0) || (48 ... 57).contains($0) }
    }

    private static func validKeyByte(_ byte: UInt8) -> Bool {
        (65 ... 90).contains(byte) || (97 ... 122).contains(byte)
            || (48 ... 57).contains(byte) || [45, 95].contains(byte)
    }

    public var host: String {
        origin.host ?? ""
    }

    public var account: UUID? {
        identity?.account
    }

    public func signIn(email: String, password: String) async throws -> Self {
        guard (1 ... 254).contains(email.utf8.count), (1 ... 1024).contains(password.utf8.count) else {
            throw CloudFailure.invalidConfiguration
        }
        let payload = try JSONEncoder().encode(Login(email: email, password: password))
        let grant = URLQueryItem(name: "grant_type", value: "password")
        let bytes = try await call("/auth/v1/token", method: "POST", query: [grant], body: payload, needsSession: false)
        let response = try JSONDecoder().decode(LoginReply.self, from: bytes)
        guard !response.accessToken.isEmpty, response.accessToken.utf8.count <= 16384 else {
            throw CloudFailure.malformed
        }
        let identity = CloudIdentity(account: response.user.id, token: response.accessToken)
        return Self(origin: origin, key: key, identity: identity, request: request)
    }

    public func enroll(_ workspace: UUID) async throws {
        let payload = try JSONEncoder().encode(NewWorkspace(id: workspace))
        _ = try await call("/rest/v1/softdeck_workspaces", method: "POST", body: payload)
    }

    private func call(
        _ path: String, method: String, query: [URLQueryItem] = [], body: Data? = nil, needsSession: Bool = true
    ) async throws -> Data {
        if needsSession, identity == nil {
            throw CloudFailure.unauthenticated
        }
        guard var components = URLComponents(url: origin, resolvingAgainstBaseURL: false) else {
            throw CloudFailure.invalidConfiguration
        }
        components.path = path
        components.queryItems = query.isEmpty ? nil : query
        guard let url = components.url else { throw CloudFailure.invalidConfiguration }
        var outgoing = URLRequest(url: url)
        outgoing.httpMethod = method
        outgoing.httpBody = body
        outgoing.setValue(key, forHTTPHeaderField: "apikey")
        if let identity {
            outgoing.setValue("Bearer " + identity.token, forHTTPHeaderField: "Authorization")
        }
        outgoing.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let (bytes, status) = try await request(outgoing)
        switch status {
        case 200 ..< 300: return bytes
        case 401: throw CloudFailure.unauthenticated
        case 403, 404: throw CloudFailure.denied
        case 409: throw CloudFailure.conflict
        default:
            let code = (try? JSONDecoder().decode(ServiceError.self, from: bytes))?.code
            if code == "40001" {
                throw CloudFailure.conflict
            }
            throw CloudFailure.unavailable
        }
    }

    private struct ServiceError: Decodable { let code: String }

    private static func send(_ request: URLRequest) async throws -> (Data, Int) {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.urlCache = nil
        config.urlCredentialStorage = nil
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 30
        let session = URLSession(configuration: config, delegate: CloudRedirectGuard(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse else { throw CloudFailure.malformed }
        var data = Data()
        for try await byte in bytes {
            guard data.count < EncryptedWorkspace.maximumFile else { throw CloudFailure.tooLarge }
            data.append(byte)
        }
        return (data, http.statusCode)
    }
}

extension SupabaseCloud: CloudProvider {
    public func fetch(workspace: UUID) async throws -> WorkspaceHead {
        let query = [
            URLQueryItem(name: "id", value: "eq." + workspace.uuidString),
            URLQueryItem(name: "select", value: "revision,envelope"),
        ]
        let bytes = try await call("/rest/v1/softdeck_workspaces", method: "GET", query: query)
        let rows = try JSONDecoder().decode([WorkspaceHead].self, from: bytes)
        guard rows.count == 1, let head = rows.first else { throw CloudFailure.denied }
        guard head.revision >= 0, (head.envelope?.revision ?? 0) == head.revision,
              (head.envelope?.workspace ?? workspace) == workspace else { throw CloudFailure.malformed }
        return head
    }

    public func commit(_ change: EncryptedWorkspace, base: Int64) async throws -> Int64 {
        try change.validate()
        let parameters = Commit(workspaceID: change.workspace, baseRevision: base,
                                transactionID: change.transaction, sealed: change)
        let data = try JSONEncoder().encode(parameters)
        let response = try await call("/rest/v1/rpc/softdeck_commit_workspace", method: "POST", body: data)
        return try JSONDecoder().decode(Int64.self, from: response)
    }
}

private final class CloudRedirectGuard: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _: URLSession, task _: URLSessionTask, willPerformHTTPRedirection _: HTTPURLResponse,
        newRequest _: URLRequest
    ) async -> URLRequest? {
        nil
    }
}

private struct Login: Encodable { let email: String; let password: String }
private struct NewWorkspace: Encodable { let id: UUID }
private struct LoginReply: Decodable {
    struct User: Decodable { let id: UUID }
    let accessToken: String
    let user: User

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case user
    }
}

private struct Commit: Encodable {
    let workspaceID: UUID
    let baseRevision: Int64
    let transactionID: UUID
    let sealed: EncryptedWorkspace

    enum CodingKeys: String, CodingKey {
        case workspaceID = "workspace_id"
        case baseRevision = "base_revision"
        case transactionID = "transaction_id"
        case sealed
    }
}
