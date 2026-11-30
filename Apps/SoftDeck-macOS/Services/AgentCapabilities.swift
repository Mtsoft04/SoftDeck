import Foundation
import SoftDeckActions
import SoftDeckModels
import SoftDeckNetworking

enum CapabilityAvailability: String, CaseIterable, Identifiable {
    case available = "Available"
    case unavailable = "Unavailable"
    case permissionRequired = "Permission required"
    case planned = "Planned"

    var id: Self {
        self
    }
}

enum AgentCapability: String, CaseIterable, Identifiable {
    case discovery = "Application discovery"
    case launch = "Application launch"
    case activation = "Application activation"
    case termination = "Application termination"
    case keyboard = "Keyboard shortcuts"
    case text = "Text input"
    case volume = "Audio volume"
    case mute = "Audio mute"
    case media = "Media playback"
    case screen = "Screen capture"
    case lock = "System lock"
    case navigation = "Navigation"
    case macro = "Macro execution"
    case http = "HTTP requests"
    case intelligence = "AI actions"
    case plugins = "Plugins"

    var id: String {
        String(describing: self)
    }

    var implementation: String {
        switch self {
        case .discovery, .launch, .activation, .termination, .volume, .mute: "Implemented locally"
        default: "Planned"
        }
    }

    var platform: DevicePlatform {
        .macOS
    }

    var schemaVersion: Int {
        1
    }

    var category: ActionCategory {
        switch self {
        case .discovery, .launch, .activation, .termination: .application
        case .keyboard, .text: .keyboard
        case .volume, .mute, .media: .media
        case .screen, .lock: .system
        case .navigation: .navigation
        case .macro: .macro
        case .http: .http
        case .intelligence: .artificialIntelligence
        case .plugins: .plugin
        }
    }

    var permission: AgentPermission? {
        switch self {
        case .keyboard, .text: .accessibility
        case .screen: .screenRecording
        default: nil
        }
    }

    func availability(
        applicationHealth: AgentServiceHealth, permissions: [AgentPermission: AgentPermissionStatus]
    ) -> CapabilityAvailability {
        if self == .discovery {
            return applicationHealth == .healthy || applicationHealth == .warning ? .available : .unavailable
        }
        if let permission, permissions[permission] != .granted {
            return .permissionRequired
        }
        return .planned
    }
}

protocol AgentActionExecutionService: Sendable {
    func execute(
        _ request: ActionExecutionRequest, context: ActionExecutionContext
    ) async throws -> ActionExecutionResult
}

struct UnavailableAgentActions: AgentActionExecutionService {
    let registry: ActionRegistry

    func execute(
        _ request: ActionExecutionRequest, context: ActionExecutionContext
    ) async throws -> ActionExecutionResult {
        // This registry is composed with explicit default-deny authorization and no production handlers.
        try await registry.execute(request, context: context)
    }
}

protocol AgentConnectionService: Sendable {
    var state: SessionState { get }
    func startListening() async throws
    func stopListening() async
    func receive() async throws -> Data
    func send(_ message: Data) async throws
    func observe() -> AsyncStream<SessionState>
}

struct UnavailableAgentConnection: AgentConnectionService {
    let state: SessionState = .disconnected

    func startListening() async throws {
        throw ConnectionFailure.unavailable
    }

    func stopListening() async {}
    func receive() async throws -> Data {
        throw TransportError.disconnected
    }

    func send(_: Data) async throws {
        throw TransportError.disconnected
    }

    func observe() -> AsyncStream<SessionState> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) {
            $0.yield(state)
            $0.finish()
        }
    }
}
