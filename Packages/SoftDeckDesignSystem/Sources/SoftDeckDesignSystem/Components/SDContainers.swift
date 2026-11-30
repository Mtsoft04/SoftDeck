import SwiftUI

public enum SDSurface: Sendable {
    case standard, elevated, interactive

    var role: SDColorRole {
        switch self {
        case .standard: .surface
        case .elevated: .elevated
        case .interactive: .interactive
        }
    }
}

public struct SDCard<Content: View>: View {
    private let surface: SDSurface
    private let action: (() -> Void)?
    private let content: Content

    public init(
        surface: SDSurface = .standard, action: (() -> Void)? = nil, @ViewBuilder content: () -> Content
    ) {
        self.surface = surface
        self.action = action
        self.content = content()
    }

    public var body: some View {
        if let action {
            Button(action: action) { content }
                .buttonStyle(SDCardControlStyle(surface: surface))
        } else {
            content.modifier(SDCardSurface(surface: surface, focused: false, pressed: false))
        }
    }
}

private struct SDCardControlStyle: ButtonStyle {
    @Environment(\.isFocused) private var focused
    let surface: SDSurface

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.frame(minHeight: SDSize.touchTarget)
            .modifier(SDCardSurface(surface: surface, focused: focused, pressed: configuration.isPressed))
    }
}

private struct SDCardSurface: ViewModifier {
    @Environment(\.sdTheme) private var theme
    let surface: SDSurface
    let focused: Bool
    let pressed: Bool

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: SDRadius.large.rawValue)
        content.padding(SDSpacing.standard.rawValue)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(theme[.textPrimary])
            .background(theme[pressed ? .interactive : surface.role], in: shape)
            .overlay {
                let width = focused ? SDBorder.emphasis : SDBorder.regular
                shape.strokeBorder(theme[focused ? .focus : .border], lineWidth: width)
                    .allowsHitTesting(false)
            }
            .contentShape(shape)
    }
}

public struct SDSection<Content: View>: View {
    private let title: String
    private let content: Content

    public init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: SDSpacing.small.rawValue) {
            Text(title).sdTypography(.headline).accessibilityAddTraits(.isHeader)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

public struct SDPanel<Content: View>: View {
    @Environment(\.sdTheme) private var theme
    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        SDCard(surface: .elevated) { content }
            .shadow(color: theme[.background].opacity(SDOpacity.shadow), radius: SDShadow.radius, y: SDShadow.offset)
    }
}

public struct SDDivider: View {
    @Environment(\.sdTheme) private var theme

    public init() {}

    public var body: some View {
        Rectangle().fill(theme[.divider]).frame(height: SDBorder.regular)
            .accessibilityHidden(true)
    }
}
