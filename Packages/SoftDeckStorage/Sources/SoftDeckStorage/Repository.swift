import SoftDeckModels

public protocol Repository<Entity>: Sendable {
    associatedtype Entity: Identifiable & Sendable where Entity.ID: Sendable

    func entity(withID id: Entity.ID) async throws -> Entity?
    func save(_ entity: Entity) async throws
    func remove(id: Entity.ID) async throws
}

/// Compatibility contract for the Phase 01 device descriptor.
public protocol DeviceRepository: Repository where Entity == DeviceInfo {}

public enum RepositoryError: Error, Equatable, Sendable {
    case unavailable
    case invalidData
}
