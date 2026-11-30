import SoftDeckModels

public struct ActionDefinition: Identifiable, Codable, Equatable, Sendable {
    public let id: ActionID
    public let type: ActionType
    public let name: String

    public init(id: ActionID, type: ActionType, name: String) {
        self.id = id
        self.type = type
        self.name = name
    }
}

public protocol ActionExecutor: Sendable {
    func execute(_ action: ActionDefinition) async throws
}
