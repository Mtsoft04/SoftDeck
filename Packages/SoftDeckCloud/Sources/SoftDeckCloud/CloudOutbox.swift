import Foundation

public struct CloudDownload: Sendable {
    let workspace: UUID
    public let revision: Int64
    public let contents: Data
}

public actor CloudOutbox {
    private struct State: Codable, Equatable {
        var revision: Int64 = 0
        var pending: EncryptedWorkspace?
    }

    private static let diskLock = NSLock()
    private let file: URL
    private let workspace: UUID
    private let provider: any CloudProvider
    private var state: State
    private var busy = false

    public init(file: URL, workspace: UUID, provider: any CloudProvider) throws {
        self.file = file
        self.workspace = workspace
        self.provider = provider
        state = try Self.load(file: file, workspace: workspace)
    }

    private static func load(file: URL, workspace: UUID) throws -> State {
        if FileManager.default.fileExists(atPath: file.path) {
            let stream = try FileHandle(forReadingFrom: file)
            defer { try? stream.close() }
            let bytes = try stream.read(upToCount: EncryptedWorkspace.maximumFile + 1) ?? Data()
            guard bytes.count <= EncryptedWorkspace.maximumFile else { throw CloudFailure.tooLarge }
            let state = try JSONDecoder().decode(State.self, from: bytes)
            if let item = state.pending {
                try item.validate()
                guard item.workspace == workspace, item.purpose == .configuration,
                      item.revision > 0, item.revision - 1 == state.revision else { throw CloudFailure.malformed }
            }
            guard state.revision >= 0 else { throw CloudFailure.malformed }
            return state
        }
        return State()
    }

    public var committedRevision: Int64 {
        state.revision
    }

    public var hasPending: Bool {
        state.pending != nil
    }

    public func queue(_ contents: Data, key: CloudKey) throws {
        guard !busy else { throw CloudFailure.busy }
        guard state.pending == nil else { throw CloudFailure.pending }
        guard state.revision < 9_007_199_254_740_991 else { throw CloudFailure.malformed }
        let pending = try EncryptedWorkspace.seal(contents, key: key, workspace: workspace,
                                                  revision: state.revision + 1, purpose: .configuration)
        try persist(State(revision: state.revision, pending: pending))
    }

    @discardableResult
    public func flush(key: CloudKey) async throws -> Int64 {
        guard !busy else { throw CloudFailure.busy }
        guard let pending = state.pending else { return state.revision }
        busy = true
        defer { busy = false }
        _ = try pending.open(key: key, workspace: workspace, purpose: .configuration)
        let head = try await provider.fetch(workspace: workspace)
        if let current = head.envelope {
            _ = try current.open(key: key, workspace: workspace, purpose: .configuration)
        }
        guard head.revision >= state.revision else { throw CloudFailure.conflict }
        let committed = try await provider.commit(pending, base: state.revision)
        guard committed == pending.revision else { throw CloudFailure.malformed }
        try persist(State(revision: committed))
        return committed
    }

    public func preview(key: CloudKey) async throws -> CloudDownload? {
        guard !busy else { throw CloudFailure.busy }
        busy = true
        defer { busy = false }
        let head = try await provider.fetch(workspace: workspace)
        guard head.revision >= state.revision else { throw CloudFailure.conflict }
        guard let envelope = head.envelope else { return nil }
        let contents = try envelope.open(key: key, workspace: workspace, purpose: .configuration)
        return CloudDownload(workspace: workspace, revision: head.revision, contents: contents)
    }

    /// Explicitly drops a draft after the user has kept a local copy of their work.
    public func accept(_ download: CloudDownload, discardingPending: Bool) throws {
        guard !busy else { throw CloudFailure.busy }
        guard state.pending == nil || discardingPending else { throw CloudFailure.pending }
        guard download.workspace == workspace else { throw CloudFailure.wrongWorkspace }
        guard download.revision >= state.revision else { throw CloudFailure.conflict }
        try persist(State(revision: download.revision))
    }

    private func persist(_ next: State) throws {
        let encoded = try JSONEncoder().encode(next)
        try Self.diskLock.withLock {
            let stored = try Self.load(file: file, workspace: workspace)
            guard stored == state else {
                state = stored
                throw CloudFailure.conflict
            }
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try encoded.write(to: file, options: .atomic)
            state = next
        }
    }
}
