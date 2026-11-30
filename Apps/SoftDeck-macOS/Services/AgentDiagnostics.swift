import Foundation
import Observation
import OSLog
import SoftDeckCore

enum AgentLogCategory: String, CaseIterable, Identifiable {
    case agent, lifecycle, bootstrap, permissions, applications, capabilities, devices, connections
    case actions, settings, diagnostics, security

    var id: Self {
        self
    }
}

enum AgentLogEvent {
    case started, agentStarted, agentStopped, bootstrapFailed, permissionsRefreshed, applicationsRefreshed
    case applicationsFailed, settingsSaved, settingsFailed, loginFailed, registryUnavailable
    case emergencyStop

    struct Details {
        let category: AgentLogCategory
        let severity: LogLevel
        let summary: String

        init(_ category: AgentLogCategory, _ severity: LogLevel, _ summary: String) {
            self.category = category
            self.severity = severity
            self.summary = summary
        }
    }

    var details: Details {
        switch self {
        case .started: Details(.agent, .info, "Agent application started")
        case .agentStarted: Details(.lifecycle, .info, "Local services started")
        case .agentStopped: Details(.lifecycle, .info, "Local services stopped")
        case .bootstrapFailed: Details(.bootstrap, .error, "Local settings could not be opened")
        case .permissionsRefreshed: Details(.permissions, .debug, "Permission status refreshed")
        case .applicationsRefreshed: Details(.applications, .info, "Application registry refreshed")
        case .applicationsFailed: Details(.applications, .error, "Application registry refresh failed")
        case .settingsSaved: Details(.settings, .info, "Agent preferences saved")
        case .settingsFailed: Details(.settings, .error, "Agent preferences could not be saved")
        case .loginFailed: Details(.settings, .error, "Login item registration could not be changed")
        case .registryUnavailable: Details(.lifecycle, .error, "One or more local services need attention")
        case .emergencyStop: Details(.security, .info, "Emergency stop")
        }
    }
}

struct AgentLogEntry: Identifiable {
    let id: UUID
    let date: Date
    let category: AgentLogCategory
    let level: LogLevel
    let message: String
}

@MainActor
@Observable
final class AgentLog {
    private let subsystem: String
    private let capacity: Int
    private let clock: ApplicationClock
    private(set) var entries: [AgentLogEntry] = []
    var level: LogLevel
    var retainsEntries: Bool

    init(subsystem: String, level: LogLevel, retainsEntries: Bool, capacity: Int = 200, clock: ApplicationClock) {
        self.subsystem = subsystem
        self.level = level
        self.retainsEntries = retainsEntries
        self.capacity = min(max(capacity, 1), 500)
        self.clock = clock
    }

    func record(_ event: AgentLogEvent) {
        let details = event.details
        guard level.allows(details.severity) else { return }
        let logger = Logger(subsystem: subsystem, category: details.category.rawValue)
        switch details.severity {
        case .debug: logger.debug("\(details.summary, privacy: .public)")
        case .info: logger.info("\(details.summary, privacy: .public)")
        case .error: logger.error("\(details.summary, privacy: .public)")
        }
        if retainsEntries {
            if entries.count == capacity {
                entries.removeFirst()
            }
            entries.append(AgentLogEntry(id: UUID(), date: clock.now(), category: details.category,
                                         level: details.severity, message: details.summary))
        }
    }

    func clear() {
        entries.removeAll()
    }
}

struct AgentDiagnosticCheck: Identifiable {
    enum Kind: String {
        case lifecycle = "Agent lifecycle"
        case bootstrap = "Bootstrap"
        case storage = "Local storage"
        case permissions = "Permission checks"
        case applications = "Applications"
        case capabilities = "Capabilities"
        case launchAtLogin = "Launch at login"
        case connection = "Connection service"
        case pairing = "Pairing listener"
        case appVersion = "Application version"
        case system = "Operating system"
    }

    let id: Kind
    let health: AgentServiceHealth
}

enum AgentDiagnosticsService {
    static func report(
        _ checks: [AgentDiagnosticCheck], version: String, systemVersion: String,
        build: String = "", architecture: String = "", activeSessions: Int = 0, securityEvents: Int = 0
    ) -> String {
        let architectures = ["arm64", "x86_64"]
        let lines = [
            "SoftDeck Agent", "Version: \(sanitizedVersion(version))", "Build: \(sanitizedVersion(build))",
            "macOS: \(sanitizedVersion(systemVersion))",
            "Architecture: \(architectures.contains(architecture) ? architecture : "Unavailable")",
            "Active sessions: \(max(0, activeSessions))",
            "Retained security events: \(max(0, securityEvents))",
        ]
        return (lines + checks.map { "\($0.id.rawValue): \($0.health.rawValue)" }).joined(separator: "\n")
    }

    private static func sanitizedVersion(_ value: String) -> String {
        let allowed = Set("0123456789. ()")
        guard (1 ... 64).contains(value.utf8.count), value.allSatisfy(allowed.contains) else { return "Unavailable" }
        return value
    }
}

struct SystemInformation {
    let operatingSystem = "macOS"
    let version: String
    let architecture: String
    let memory: UInt64
    let processors: Int

    init(process: ProcessInfo = .processInfo) {
        let systemVersion = process.operatingSystemVersion
        version = "\(systemVersion.majorVersion).\(systemVersion.minorVersion).\(systemVersion.patchVersion)"
        #if arch(arm64)
            architecture = "arm64"
        #else
            architecture = "x86_64"
        #endif
        memory = process.physicalMemory
        processors = process.processorCount
    }
}
