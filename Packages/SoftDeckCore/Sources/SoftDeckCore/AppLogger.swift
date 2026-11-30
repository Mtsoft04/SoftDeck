import OSLog

public enum LogLevel: String, Sendable {
    case debug
    case info
    case error

    public func allows(_ level: LogLevel) -> Bool {
        switch (self, level) {
        case (.error, .debug), (.error, .info), (.info, .debug): false
        default: true
        }
    }
}

public enum LogCategory: String, CaseIterable, Sendable {
    case application
    case lifecycle
    case networking
    case security
    case storage
    case actions
    case device
    case performance
}

public enum LogEvent: Sendable {
    case applicationStarted
    case agentStarted
    case agentStopped
    case settingsLoadFailed
    case localOperationFailed

    var level: LogLevel {
        self == .settingsLoadFailed || self == .localOperationFailed ? .error : .info
    }

    var category: LogCategory {
        switch self {
        case .applicationStarted: .application
        case .agentStarted, .agentStopped: .lifecycle
        case .settingsLoadFailed, .localOperationFailed: .storage
        }
    }
}

public struct AppLogger: Sendable {
    private let subsystem: String
    private let minimumLevel: LogLevel

    public init(subsystem: String, minimumLevel: LogLevel) {
        self.subsystem = subsystem
        self.minimumLevel = minimumLevel
    }

    public func record(_ event: LogEvent) {
        guard minimumLevel.allows(event.level) else { return }
        let logger = Logger(subsystem: subsystem, category: event.category.rawValue)
        switch event {
        case .applicationStarted: logger.info("Application started")
        case .agentStarted: logger.info("Agent started")
        case .agentStopped: logger.info("Agent stopped")
        case .settingsLoadFailed: logger.error("Settings could not be loaded")
        case .localOperationFailed: logger.error("A local library operation failed")
        }
    }
}
