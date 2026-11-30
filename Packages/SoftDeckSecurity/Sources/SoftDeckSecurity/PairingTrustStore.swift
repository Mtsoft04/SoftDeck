import Foundation
import SoftDeckModels

public struct PairedDevice: Codable, Equatable, Sendable, Identifiable {
    public enum Status: String, Codable, Sendable { case trusted, revoked, forgotten }

    public let peer: PairingPeer
    public var id: DeviceID {
        peer.id
    }

    public fileprivate(set) var name: String
    public let pairedAt: Date
    public let certificatePin: Data?
    public fileprivate(set) var status: Status
    public fileprivate(set) var changedAt: Date
}

public actor PairingTrustStore {
    private struct Record: Codable {
        let version: Int
        var peers: [PairedDevice]
    }

    private let storage: any SecureStorage
    private let key: SecureStorageKey
    private static let maximumRecordBytes = 65536
    private var writing = false
    private var mutationVersion: UInt64 = 0

    public init(storage: any SecureStorage, namespace: String) {
        self.storage = storage
        key = SecureStorageKey(service: namespace, account: "pairing-trust-v1")
    }

    public func list() async throws -> [PairedDevice] {
        try await load().peers
    }

    public func trustedPeer(_ id: DeviceID) async throws -> PairedDevice? {
        guard !writing else { throw PairingError.trustPersistenceFailed }
        let version = mutationVersion
        let snapshot = try await load()
        try Task.checkCancellation()
        guard !writing, version == mutationVersion else { throw PairingError.trustPersistenceFailed }
        guard let value = snapshot.peers.first(where: { $0.id == id }) else { return nil }
        guard value.status == .trusted else { throw PairingError.revoked }
        try value.peer.validate()
        return value
    }

    public func verifyPeer(_ peer: PairingPeer, certificatePin: Data?) async throws {
        guard !writing else { throw PairingError.trustPersistenceFailed }
        let version = mutationVersion
        let records = try await load()
        try Task.checkCancellation()
        guard !writing, version == mutationVersion else { throw PairingError.trustPersistenceFailed }
        try verify(peer, certificatePin: certificatePin, in: records)
    }

    public func saveVerified(_ peer: PairingPeer, certificatePin: Data?, date: Date = Date()) async throws {
        try await mutate { record in
            try verify(peer, certificatePin: certificatePin, in: record)
            guard !record.peers.contains(where: { $0.id == peer.id }) else { return }
            guard record.peers.count < 64 else { throw PairingError.trustPersistenceFailed }
            record.peers.append(PairedDevice(peer: peer, name: peer.name, pairedAt: date,
                                             certificatePin: certificatePin, status: .trusted, changedAt: date))
        }
    }

    public func rename(_ id: DeviceID, to value: String) async throws {
        let name = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.utf8.count <= 120,
              !name.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) })
        else { throw PairingError.invalidMessage }
        try await mutate { record in
            guard let index = index(id, in: record) else { throw PairingError.trustPersistenceFailed }
            record.peers[index].name = name
        }
    }

    public func revoke(_ id: DeviceID) async throws {
        try await transition(id, to: .revoked)
    }

    public func forget(_ id: DeviceID) async throws {
        try await transition(id, to: .forgotten)
    }

    /// Removes a denial tombstone only as a separate explicit local operation.
    public func allowNewPairing(_ id: DeviceID) async throws {
        try await mutate { record in
            guard let index = index(id, in: record), record.peers[index].status != .trusted
            else { throw PairingError.identityConflict }
            record.peers.remove(at: index)
        }
    }

    private func transition(_ id: DeviceID, to status: PairedDevice.Status) async throws {
        try await mutate { record in
            guard let index = index(id, in: record) else { throw PairingError.trustPersistenceFailed }
            // Forgetting hides local metadata without lifting any prior revocation.
            if record.peers[index].status == .revoked, status == .forgotten {
                return
            }
            record.peers[index].status = status
            record.peers[index].changedAt = Date()
        }
    }

    private func verify(_ peer: PairingPeer, certificatePin: Data?, in record: Record) throws {
        try peer.validate()
        guard certificatePin == nil || certificatePin?.count == 32 else { throw PairingError.invalidMessage }
        if let existing = record.peers.first(where: { $0.id == peer.id || $0.peer.publicKey == peer.publicKey }) {
            guard existing.status == .trusted else { throw PairingError.revoked }
            guard existing.id == peer.id, existing.peer.publicKey == peer.publicKey,
                  existing.certificatePin == certificatePin else { throw PairingError.identityConflict }
        }
    }

    private func index(_ id: DeviceID, in record: Record) -> Int? {
        record.peers.firstIndex { $0.id == id }
    }

    private func load() async throws -> Record {
        do {
            guard let bytes = try await storage.read(key) else { return Record(version: 1, peers: []) }
            guard bytes.count <= Self.maximumRecordBytes else { throw PairingError.trustPersistenceFailed }
            let record = try JSONDecoder().decode(Record.self, from: bytes)
            guard record.version == 1, record.peers.count <= 64,
                  Set(record.peers.map(\.id)).count == record.peers.count,
                  Set(record.peers.map(\.peer.publicKey)).count == record.peers.count
            else { throw PairingError.trustPersistenceFailed }
            for entry in record.peers {
                guard entry.peer.publicKey.count == 65,
                      entry.certificatePin.map({ $0.count == 32 }) ?? true,
                      !entry.name.isEmpty, entry.name.utf8.count <= 120,
                      !entry.name.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
                else { throw PairingError.trustPersistenceFailed }
            }
            return record
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw PairingError.trustPersistenceFailed
        }
    }

    private func mutate(_ change: (inout Record) throws -> Void) async throws {
        guard !writing else { throw PairingError.trustPersistenceFailed }
        writing = true
        mutationVersion &+= 1
        defer { writing = false }
        var record = try await load()
        try change(&record)
        try Task.checkCancellation()
        do {
            let bytes = try JSONEncoder().encode(record)
            guard bytes.count <= Self.maximumRecordBytes else { throw PairingError.trustPersistenceFailed }
            try await storage.write(bytes, for: key)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw PairingError.trustPersistenceFailed
        }
    }
}
