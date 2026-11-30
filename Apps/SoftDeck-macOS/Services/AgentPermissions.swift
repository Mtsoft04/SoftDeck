import ApplicationServices
import CoreGraphics
import ServiceManagement

enum AgentPermission: String, CaseIterable, Identifiable {
    case accessibility = "Accessibility"
    case screenRecording = "Screen Recording"
    case automation = "Automation"

    var id: Self {
        self
    }

    var explanation: String {
        switch self {
        case .accessibility: "Future keyboard and text input features may require Accessibility access."
        case .screenRecording: "Future screen capture may require Screen Recording access."
        case .automation: "Apple Events permission is specific to the target application. No targets are used yet."
        }
    }
}

enum AgentPermissionStatus: String {
    case unknown = "Unknown"
    case notDetermined = "Not determined"
    case granted = "Granted"
    case denied = "Denied"
    case restricted = "Restricted"
    case unavailable = "Unavailable"
}

struct AutomationTargetPermission {
    let bundleIdentifier: String
    let status: AgentPermissionStatus
}

protocol AutomationPermissionChecking {
    func check(targetBundleIdentifier: String) -> AutomationTargetPermission
}

struct UnavailableAutomationPermission: AutomationPermissionChecking {
    func check(targetBundleIdentifier: String) -> AutomationTargetPermission {
        AutomationTargetPermission(bundleIdentifier: targetBundleIdentifier, status: .unavailable)
    }
}

@MainActor
protocol AgentPermissionChecking {
    func check(_ permission: AgentPermission) -> AgentPermissionStatus
    func request(_ permission: AgentPermission)
}

struct MacPermissionService: AgentPermissionChecking {
    func check(_ permission: AgentPermission) -> AgentPermissionStatus {
        switch permission {
        case .accessibility: Self.status(AXIsProcessTrusted())
        case .screenRecording: Self.status(CGPreflightScreenCaptureAccess())
        case .automation: .unavailable
        }
    }

    func request(_ permission: AgentPermission) {
        switch permission {
        case .accessibility:
            let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(options)
        case .screenRecording:
            _ = CGRequestScreenCaptureAccess()
        case .automation: break
        }
    }

    nonisolated static func status(_ granted: Bool) -> AgentPermissionStatus {
        granted ? .granted : .unknown
    }
}

enum LoginRegistration: String {
    case disabled = "Disabled"
    case enabled = "Enabled"
    case approvalRequired = "Approval required"
    case unavailable = "Unavailable"

    init(_ status: SMAppService.Status) {
        switch status {
        case .notRegistered: self = .disabled
        case .enabled: self = .enabled
        case .requiresApproval: self = .approvalRequired
        case .notFound: self = .unavailable
        @unknown default: self = .unavailable
        }
    }
}

@MainActor
protocol LaunchAtLoginService {
    var status: LoginRegistration { get }
    func setEnabled(_ enabled: Bool) async throws
}

struct MacLaunchAtLoginService: LaunchAtLoginService {
    var status: LoginRegistration {
        LoginRegistration(SMAppService.mainApp.status)
    }

    func setEnabled(_ enabled: Bool) async throws {
        if enabled {
            guard status != .enabled, status != .approvalRequired else { return }
            try SMAppService.mainApp.register()
        } else {
            guard status == .enabled || status == .approvalRequired else { return }
            try await SMAppService.mainApp.unregister()
        }
    }
}
