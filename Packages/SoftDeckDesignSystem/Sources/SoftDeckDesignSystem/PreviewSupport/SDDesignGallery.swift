#if DEBUG
    import SwiftUI

    public struct SDDesignGallery: View {
        @State private var theme = SDThemeManager()

        private let onDismiss: (() -> Void)?

        public init(onDismiss: (() -> Void)? = nil) {
            self.onDismiss = onDismiss
        }

        public var body: some View {
            SDThemeEnvironment(manager: theme) {
                NavigationStack {
                    SDGalleryContent(theme: theme)
                        .modifier(SDNavigationBar("Design System"))
                        .toolbar {
                            if let onDismiss {
                                ToolbarItem(placement: .cancellationAction) { Button("Done", action: onDismiss) }
                            }
                        }
                        .navigationDestination(for: SDGalleryRoute.self) { _ in
                            SDDeckPlayground(theme: theme)
                        }
                }
                .environment(\.sdImages, SDGalleryFixtures.images)
            }
        }
    }

    private enum SDGalleryRoute: Hashable { case playground }

    private struct SDGalleryContent: View {
        @Environment(\.sdTheme) private var resolvedTheme
        let theme: SDThemeManager

        var body: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: SDSpacing.large.rawValue) {
                    introduction
                    SDGalleryTokens()
                    SDGalleryComponents()
                }
                .padding(SDSpacing.standard.rawValue)
                .frame(maxWidth: SDSize.galleryWidth)
                .frame(maxWidth: .infinity)
            }
            .sdScreen()
        }

        private var introduction: some View {
            VStack(alignment: .leading, spacing: SDSpacing.standard.rawValue) {
                HStack {
                    SDBadge("Sample data")
                    Spacer()
                    let appearance = resolvedTheme.appearance
                    Text(appearance == .oled ? "OLED Black" : appearance.rawValue.capitalized)
                        .sdTypography(.technical)
                        .foregroundStyle(resolvedTheme[.textSecondary])
                        .accessibilityIdentifier("sd-resolved-theme")
                }
                SDThemePicker(manager: theme)
                NavigationLink(value: SDGalleryRoute.playground) {
                    SDCard(surface: .elevated) {
                        HStack(alignment: .top, spacing: SDSpacing.small.rawValue) {
                            SDIcon(.asset("SampleDeckMark"), size: .large)
                            VStack(alignment: .leading, spacing: SDSpacing.tight.rawValue) {
                                Text("Deck Playground").sdTypography(.titleThree)
                                Text("Resize the grid and try tile states.").sdTypography(.subheadline)
                                    .foregroundStyle(resolvedTheme[.textSecondary])
                            }
                            Spacer(minLength: SDSpacing.tight.rawValue)
                            SDIcon(.symbol("arrow.right"), size: .small)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("sd-playground-link")
            }
        }
    }

    private struct SDGalleryTokens: View {
        @Environment(\.sdTheme) private var theme
        private let columns = [GridItem(.adaptive(minimum: SDSpacing.extraLarge.rawValue * 2))]

        var body: some View {
            SDSection("Color") {
                LazyVGrid(columns: columns) {
                    ForEach(SDBrandColor.allCases, id: \.self) { color in
                        swatch(String(describing: color).capitalized, value: color.rgb)
                    }
                }
                DisclosureGroup("Semantic colors") {
                    LazyVGrid(columns: columns) {
                        ForEach(SDColorRole.allCases, id: \.self) { role in
                            swatch(role.rawValue, value: theme.palette[role])
                        }
                    }
                }
            }
            SDSection("Typography and scale") {
                DisclosureGroup("Typography") {
                    ForEach(SDTypography.allCases, id: \.self) { style in
                        Text(style.rawValue).sdTypography(style)
                    }
                }
                DisclosureGroup("Spacing and radius") {
                    ForEach(SDSpacing.allCases, id: \.self) { spacing in
                        HStack {
                            Text(spacing.rawValue.formatted()).sdTypography(.technical)
                            Capsule().fill(theme[.selection])
                                .frame(width: spacing.rawValue, height: SDSpacing.tight.rawValue)
                        }
                    }
                    ForEach(SDRadius.allCases, id: \.self) { radius in
                        RoundedRectangle(cornerRadius: radius.rawValue)
                            .strokeBorder(theme[.textSecondary])
                            .frame(width: SDSpacing.extraLarge.rawValue, height: SDSize.touchTarget)
                            .overlay { Text(radius.rawValue.formatted()).sdTypography(.technical) }
                    }
                }
            }
        }

        private func swatch(_ name: String, value: SDRGB) -> some View {
            VStack(alignment: .leading, spacing: SDSpacing.tight.rawValue) {
                Text(name).sdTypography(.caption)
                Text(String(format: "#%06X", value.hex)).sdTypography(.technical)
            }
            .padding(SDSpacing.compact.rawValue)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(value.readableForeground.color)
            .background(value.color, in: RoundedRectangle(cornerRadius: SDRadius.medium.rawValue))
        }
    }

    #Preview("iPhone portrait · Dark") {
        SDDesignGallery().frame(width: 390, height: 844)
    }

    #Preview("iPhone landscape · Light") {
        SDThemeEnvironment(manager: SDThemeManager(mode: .light)) {
            SDGalleryPreviewTile(state: .loading).frame(width: 640, height: 320)
        }
    }

    #Preview("iPad · OLED") {
        SDThemeEnvironment(manager: SDThemeManager(mode: .oled)) {
            SDDeckPlayground(theme: SDThemeManager(mode: .oled)).frame(width: 768, height: 820)
        }
    }

    #Preview("Desktop · Accessible text") {
        SDThemeEnvironment(manager: SDThemeManager(mode: .light)) {
            VStack {
                SDGalleryPreviewTile(state: .disabled)
                SDGalleryPreviewTile(state: .error)
            }
            .environment(\.dynamicTypeSize, .accessibility3)
            .frame(width: 520, height: 540)
        }
    }

    private struct SDGalleryPreviewTile: View {
        let state: SDDeckState

        var body: some View {
            let tile = SDDeckPresentation(id: .occupied(.init(SDGalleryFixtures.uuid(1))),
                                          title: "Sample playback", state: state)
            SDDeckButton(tile, interactions: SDDeckInteractions { _ in })
        }
    }
#endif
