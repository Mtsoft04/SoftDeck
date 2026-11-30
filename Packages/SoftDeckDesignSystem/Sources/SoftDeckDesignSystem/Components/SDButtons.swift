import SwiftUI

public enum SDButtonVariant: String, CaseIterable, Sendable {
    case primary, secondary, tertiary, outline, ghost, destructive
}

public enum SDControlSize: String, CaseIterable, Sendable {
    case small, medium, large

    public var minimumHeight: CGFloat {
        switch self {
        case .small: SDSize.touchTarget
        case .medium: SDSize.touchTarget + SDSpacing.tight.rawValue
        case .large: SDSize.touchTarget + SDSpacing.small.rawValue
        }
    }

    var horizontalPadding: CGFloat {
        switch self {
        case .small: SDSpacing.small.rawValue
        case .medium: SDSpacing.standard.rawValue
        case .large: SDSpacing.spacious.rawValue
        }
    }
}

public struct SDButton: View {
    private let title: String
    private let variant: SDButtonVariant
    private let size: SDControlSize
    private let leading: SDIconSource?
    private let trailing: SDIconSource?
    private let loading: Bool
    private let metadata: SDAccessibility?
    private let action: () -> Void

    public init(
        _ title: String, variant: SDButtonVariant = .primary, size: SDControlSize = .medium,
        leading: SDIconSource? = nil, trailing: SDIconSource? = nil, loading: Bool = false,
        accessibility: SDAccessibility? = nil, action: @escaping () -> Void
    ) {
        self.title = title
        self.variant = variant
        self.size = size
        self.leading = leading
        self.trailing = trailing
        self.loading = loading
        metadata = accessibility
        self.action = action
    }

    public var body: some View {
        Button(role: variant == .destructive ? .destructive : nil, action: action) {
            HStack(spacing: SDSpacing.compact.rawValue) {
                if loading {
                    ProgressView().controlSize(.small).accessibilityHidden(true)
                } else if let leading {
                    SDIcon(leading, size: .small)
                }
                Text(title).fixedSize(horizontal: false, vertical: true)
                if let trailing {
                    SDIcon(trailing, size: .small)
                }
            }
            .padding(.horizontal, size.horizontalPadding)
        }
        .buttonStyle(SDControlStyle(variant: variant, size: size))
        .disabled(loading)
        .sdAccessibility(resolvedAccessibility)
    }

    private var resolvedAccessibility: SDAccessibility {
        let base = metadata ?? SDAccessibility(label: title)
        guard loading else { return base }
        return SDAccessibility(label: base.label, hint: base.hint, value: "Loading", identifier: base.identifier)
    }
}

public struct SDIconButton: View {
    private let icon: SDIconSource
    private let metadata: SDAccessibility
    private let variant: SDButtonVariant
    private let size: SDControlSize
    private let loading: Bool
    private let action: () -> Void

    public init(
        _ icon: SDIconSource, accessibility: SDAccessibility, variant: SDButtonVariant = .ghost,
        size: SDControlSize = .small, loading: Bool = false, action: @escaping () -> Void
    ) {
        self.icon = icon
        metadata = accessibility
        self.variant = variant
        self.size = size
        self.loading = loading
        self.action = action
    }

    public var body: some View {
        Button(role: variant == .destructive ? .destructive : nil, action: action) {
            if loading {
                ProgressView().controlSize(.small).accessibilityHidden(true)
            } else {
                SDIcon(icon)
            }
        }
        .buttonStyle(SDControlStyle(variant: variant, size: size))
        .disabled(loading)
        .sdAccessibility(loading ? SDAccessibility(label: metadata.label, hint: metadata.hint, value: "Loading",
                                                   identifier: metadata.identifier) : metadata)
    }
}

private struct SDControlStyle: ButtonStyle {
    @Environment(\.sdTheme) private var theme
    @Environment(\.isEnabled) private var enabled
    @Environment(\.isFocused) private var focused
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let variant: SDButtonVariant
    let size: SDControlSize

    func makeBody(configuration: Configuration) -> some View {
        let fill = fillColor(pressed: configuration.isPressed)
        let shape = RoundedRectangle(cornerRadius: SDRadius.medium.rawValue)
        configuration.label
            .sdTypography(.buttonLabel)
            .padding(.vertical, SDSpacing.tight.rawValue)
            .frame(minWidth: SDSize.touchTarget, minHeight: size.minimumHeight)
            .foregroundStyle(foreground(fill: fill))
            .background(fill?.color ?? .clear, in: shape)
            .overlay {
                shape.strokeBorder(border, lineWidth: focused ? SDBorder.emphasis : SDBorder.regular)
                    .allowsHitTesting(false)
            }
            .contentShape(shape)
            .animation(SDMotion.instant.animation(reduceMotion: reduceMotion), value: configuration.isPressed)
    }

    private func fillColor(pressed: Bool) -> SDRGB? {
        if !enabled {
            return theme.palette[.elevated]
        }
        if pressed {
            return theme.palette[.interactive]
        }
        return switch variant {
        case .primary: theme.palette[.selection]
        case .secondary: theme.palette[.elevated]
        case .tertiary: theme.palette[.surface]
        case .destructive: theme.palette[.error]
        case .ghost, .outline: nil
        }
    }

    private func foreground(fill: SDRGB?) -> Color {
        if !enabled {
            return theme[.textDisabled]
        }
        if variant == .primary || variant == .destructive, let fill {
            return fill.readableForeground.color
        }
        return theme[.textPrimary]
    }

    private var border: Color {
        if focused {
            return theme[.focus]
        }
        return variant == .outline ? theme[.textSecondary] : .clear
    }
}
