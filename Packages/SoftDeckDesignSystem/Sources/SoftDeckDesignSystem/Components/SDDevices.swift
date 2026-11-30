import SoftDeckModels
import SwiftUI

public struct SDConnectionPresentation: Equatable, Sendable {
    public let label: String
    public let tone: SDTone

    public init(state: SessionState) {
        (label, tone) = switch state {
        case .disconnected: ("Disconnected", .information)
        case .discovering: ("Discovering", .information)
        case .connecting: ("Connecting", .information)
        case .authenticating: ("Authenticating", .information)
        case .connected: ("Connected", .success)
        case .reconnecting: ("Reconnecting", .warning)
        case .disconnecting: ("Disconnecting", .information)
        case .failed: ("Connection failed", .error)
        }
    }
}

public struct SDDeviceStatusBadge: View {
    private let status: SDConnectionPresentation
    private let label: String?

    public init(state: SessionState, label: String? = nil) {
        status = SDConnectionPresentation(state: state)
        self.label = label
    }

    public var body: some View {
        SDBadge(label ?? status.label, tone: status.tone)
    }
}

public struct SDConnectionIndicator: View {
    private let status: SDConnectionPresentation
    private let announces: Bool
    private let label: String?

    public init(state: SessionState, announces: Bool = false, label: String? = nil) {
        status = SDConnectionPresentation(state: state)
        self.announces = announces
        self.label = label
    }

    public var body: some View {
        SDStatusIndicator(label ?? status.label, tone: status.tone, announces: announces)
    }
}

public struct SDDevicePresentation: Identifiable, Sendable {
    public let id: DeviceID
    public let name: String
    public let platform: DevicePlatform
    public let state: SessionState

    public init(id: DeviceID, name: String, platform: DevicePlatform, state: SessionState) {
        self.id = id
        self.name = name
        self.platform = platform
        self.state = state
    }

    public init(device: Device, state: SessionState) {
        self.init(id: device.id, name: device.displayName, platform: device.platform, state: state)
    }

    var symbol: String {
        switch platform {
        case .iOS: "iphone"
        case .android: "smartphone"
        case .macOS: "desktopcomputer"
        case .windows: "pc"
        }
    }

    var platformLabel: String {
        switch platform {
        case .iOS: "iOS"
        case .android: "Android"
        case .macOS: "macOS"
        case .windows: "Windows"
        }
    }
}

public struct SDDeviceCard: View {
    @Environment(\.sdTheme) private var theme
    private let device: SDDevicePresentation
    private let action: (() -> Void)?

    private let statusLabel: String?

    public init(_ device: SDDevicePresentation, statusLabel: String? = nil, action: (() -> Void)? = nil) {
        self.statusLabel = statusLabel
        self.device = device
        self.action = action
    }

    public var body: some View {
        SDCard(action: action) {
            VStack(alignment: .leading, spacing: SDSpacing.small.rawValue) {
                HStack(alignment: .top) {
                    SDIcon(.symbol(device.symbol))
                    VStack(alignment: .leading) {
                        Text(device.name).sdTypography(.headline)
                        Text(device.platformLabel).sdTypography(.subheadline).foregroundStyle(theme[.textSecondary])
                    }
                }
                SDDeviceStatusBadge(state: device.state, label: statusLabel)
            }
            .accessibilityElement(children: .combine)
        }
    }
}
