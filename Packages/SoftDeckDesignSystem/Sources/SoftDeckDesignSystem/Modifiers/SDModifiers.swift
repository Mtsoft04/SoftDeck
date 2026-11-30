import SwiftUI

public extension View {
    func sdScreen() -> some View {
        modifier(SDScreenStyle())
    }

    func sdTypography(_ style: SDTypography) -> some View {
        font(style.font)
    }
}

private struct SDScreenStyle: ViewModifier {
    @Environment(\.sdTheme) private var theme

    func body(content: Content) -> some View {
        content.foregroundStyle(theme[.textPrimary])
            .scrollContentBackground(.hidden)
            .background { theme[.background].ignoresSafeArea() }
    }
}
