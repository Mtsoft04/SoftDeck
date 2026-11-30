import SwiftUI

public struct SDRGB: Hashable, Sendable {
    public let hex: UInt32

    public init(_ hex: UInt32) {
        self.hex = hex & 0xFFFFFF
    }

    private var red: Double {
        Double(hex >> 16) / 255
    }

    private var green: Double {
        Double((hex >> 8) & 255) / 255
    }

    private var blue: Double {
        Double(hex & 255) / 255
    }

    public var color: Color {
        Color(.sRGB, red: red, green: green, blue: blue)
    }

    public var luminance: Double {
        0.2126 * Self.linear(red) + 0.7152 * Self.linear(green) + 0.0722 * Self.linear(blue)
    }

    public func contrast(with other: SDRGB) -> Double {
        let lhs = luminance
        let rhs = other.luminance
        return (max(lhs, rhs) + 0.05) / (min(lhs, rhs) + 0.05)
    }

    public var readableForeground: SDRGB {
        let black = SDRGB(0x000000)
        let white = SDRGB(0xFFFFFF)
        return contrast(with: black) >= contrast(with: white) ? black : white
    }

    private static func linear(_ value: Double) -> Double {
        value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }
}

public enum SDBrandColor: UInt32, CaseIterable, Sendable {
    case primary = 0x6366F1
    case secondary = 0x8B5CF6
    case accent = 0x06B6D4
    case success = 0x22C55E
    case warning = 0xF59E0B
    case danger = 0xEF4444

    public var rgb: SDRGB {
        SDRGB(rawValue)
    }
}

public enum SDColorRole: String, CaseIterable, Sendable {
    case background, surface, elevated, interactive, border, divider
    case textPrimary, textSecondary, textMuted, textDisabled
    case focus, selection, success, warning, error, information
}

public struct SDPalette: Sendable {
    let appearance: SDAppearance
    let increasedContrast: Bool

    public subscript(_ role: SDColorRole) -> SDRGB {
        SDRGB(appearance == .light ? light(role) : dark(role))
    }

    private func light(_ role: SDColorRole) -> UInt32 {
        switch role {
        case .background: 0xF8FAFC
        case .surface: 0xFFFFFF
        case .elevated: 0xF1F5F9
        case .interactive: 0xE2E8F0
        case .border, .divider: increasedContrast ? 0x475569 : 0xCBD5E1
        case .textPrimary: 0x0F172A
        case .textSecondary: increasedContrast ? 0x273448 : 0x475569
        case .textMuted: increasedContrast ? 0x334155 : 0x475569
        case .textDisabled: 0x64748B
        default: lightAccent(role)
        }
    }

    private func lightAccent(_ role: SDColorRole) -> UInt32 {
        switch role {
        case .focus: 0x3730A3
        case .selection: 0x4338CA
        case .success: 0x166534
        case .warning: 0x78350F
        case .error: 0x991B1B
        case .information: 0x155E75
        default: 0x0F172A
        }
    }

    private func dark(_ role: SDColorRole) -> UInt32 {
        switch role {
        case .background: appearance == .oled ? 0x000000 : 0x0D1017
        case .surface: appearance == .oled ? 0x0A0A0A : 0x161B25
        case .elevated: appearance == .oled ? 0x141414 : 0x202633
        case .interactive: appearance == .oled ? 0x242424 : 0x2A3242
        case .border, .divider: increasedContrast ? 0xB0BED1 : 0x343D4D
        case .textPrimary: 0xF8FAFC
        case .textSecondary: increasedContrast ? 0xEDF2F9 : 0xB0BED1
        case .textMuted: increasedContrast ? 0xDBE5F2 : 0xA5B4CB
        case .textDisabled: 0x8491A5
        default: darkAccent(role)
        }
    }

    private func darkAccent(_ role: SDColorRole) -> UInt32 {
        switch role {
        case .focus: 0xC7D2FE
        case .selection: 0xB5BBFF
        case .success: 0x86EFAC
        case .warning: 0xFCD34D
        case .error: 0xFCA5A5
        case .information: 0x67E8F9
        default: 0xF8FAFC
        }
    }
}
