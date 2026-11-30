import Foundation
import SoftDeckCore
import SoftDeckModels

struct AgentIdentity: Codable, Equatable {
    let id: DeviceID
    let createdAt: Date
}

struct AgentIdentityMetadata {
    let device: DeviceInfo
    let appVersion: AppVersion
    let protocolVersion: ProtocolVersion
    let createdAt: Date
}

struct AgentPreferences: Codable, Equatable {
    var displayName: String
    var appearance: ApplicationAppearance
    var showsDockIcon = false
    var logLevel: String
    var recordsDiagnostics = true

    func validated() throws -> Self {
        var result = self
        result.displayName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !result.displayName.isEmpty, result.displayName.utf8.count <= 120,
              !result.displayName.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains),
              LogLevel(rawValue: logLevel) != nil
        else { throw AgentPreferenceError.invalid }
        return result
    }
}

enum AgentPreferenceError: Error {
    case invalid, unreadable, unsupportedVersion
}

struct AgentLocalState: Codable, Equatable {
    let version: Int
    let identity: AgentIdentity
    var preferences: AgentPreferences
}

@MainActor
struct AgentPreferenceStore {
    private static let key = "softdeck.agent.local-state"
    let defaults: UserDefaults

    func load() throws -> AgentLocalState? {
        guard let value = defaults.object(forKey: Self.key) else { return nil }
        guard let data = value as? Data else { throw AgentPreferenceError.unreadable }
        let decoder = JSONDecoder()
        let header = try decoder.decode(VersionHeader.self, from: data)
        guard header.version == 1 else { throw AgentPreferenceError.unsupportedVersion }
        var state = try decoder.decode(AgentLocalState.self, from: data)
        state.preferences = try state.preferences.validated()
        return state
    }

    func save(_ state: AgentLocalState) throws {
        var validated = state
        validated.preferences = try state.preferences.validated()
        let data = try JSONEncoder().encode(validated)
        defaults.set(data, forKey: Self.key)
    }

    private struct VersionHeader: Decodable {
        let version: Int
    }
}
