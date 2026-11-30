import SwiftUI

public struct SDNavigationBar: ViewModifier {
    @Environment(\.sdTheme) private var theme
    private let title: String

    public init(_ title: String) {
        self.title = title
    }

    public func body(content: Content) -> some View {
        #if os(iOS)
            content.navigationTitle(title).toolbarBackground(theme[.surface], for: .navigationBar)
        #else
            content.navigationTitle(title)
        #endif
    }
}

public struct SDTabBar<Selection: Hashable, Content: View>: View {
    @Environment(\.sdTheme) private var theme
    @Binding private var selection: Selection
    private let content: Content

    public init(selection: Binding<Selection>, @ViewBuilder content: () -> Content) {
        _selection = selection
        self.content = content()
    }

    public var body: some View {
        TabView(selection: $selection) { content }.tint(theme[.selection])
    }
}

public struct SDToolbar<Content: View>: ToolbarContent {
    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) { content }
    }
}
