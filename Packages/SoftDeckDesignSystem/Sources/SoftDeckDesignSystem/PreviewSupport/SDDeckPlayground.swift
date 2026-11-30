#if DEBUG
    import SoftDeckModels
    import SwiftUI

    struct SDDeckPlayground: View {
        @Environment(\.sdTheme) private var palette
        @State private var board = try? Self.sampleBoard(rows: 3, columns: 5)
        @State private var shape = SDGridTileShape.square
        @State private var radius = SDRadius.large
        @State private var appearance = SDTileVariant.colored
        @State private var state = SDDeckState.normal
        @State private var editing = false
        @State private var fixedColumns = false
        @State private var largeText = false
        @State private var spacing = SDSize.gridSpacing
        @State private var options = false
        @State private var interaction: String?
        @Environment(\.dynamicTypeSize) private var dynamicType
        let theme: SDThemeManager

        var body: some View {
            VStack(alignment: .leading, spacing: SDSpacing.standard.rawValue) {
                controls
                if let board {
                    resolvedGrid(board)
                }
            }
            .padding(SDSpacing.standard.rawValue)
            .sdScreen()
            .modifier(SDNavigationBar("Deck Playground"))
            .sheet(isPresented: $options) { optionsSheet }
        }

        private var controls: some View {
            VStack(alignment: .leading, spacing: SDSpacing.compact.rawValue) {
                HStack {
                    SDBadge("Sample data")
                    Spacer()
                    let metadata = SDAccessibility(label: "Options", identifier: "sd-playground-options")
                    SDButton("Options", variant: .outline, size: .small, accessibility: metadata) {
                        options = true
                    }
                }
                SDToggle("Edit tiles", isOn: $editing)
                    .accessibilityIdentifier("sd-playground-edit")
                Text(interaction ?? "Tap a tile to test its interaction.")
                    .sdTypography(.footnote).foregroundStyle(palette[.textSecondary])
                    .accessibilityIdentifier("sd-playground-result")
            }
        }

        private func resolvedGrid(_ board: SDDeckBoard) -> some View {
            let columns: SDGridColumns = fixedColumns ? .fixed : .adaptive
            let configuration = try? SDGridLayout(
                layout: board.layout, columns: columns, spacing: spacing, radius: radius, shape: shape,
                minimum: SDSize.deckComfortable
            )
            let grid = configuration.flatMap { configuration in
                try? SDDeckGrid(configuration: configuration, board: board, editing: editing) { slot, radius, editing in
                    tile(slot, radius: radius, editing: editing)
                }
            }
            return grid
                .environment(\.dynamicTypeSize, largeText ? max(dynamicType, .accessibility3) : dynamicType)
                .accessibilityIdentifier("sd-playground-grid")
        }

        private static func sampleBoard(rows: Int, columns: Int) throws -> SDDeckBoard {
            let layout = try SoftDeckModels.GridLayout(rows: rows, columns: columns)
            let occupied = (0 ..< rows * columns).compactMap { number -> SDDeckSlot? in
                guard number % 7 != 6,
                      let position = try? GridPosition(row: number / columns, column: number % columns)
                else { return nil }
                return SDDeckSlot(position: position, buttonID: ButtonID(SDGalleryFixtures.uuid(tileNumber(position))))
            }
            return try SDDeckBoard(layout: layout, occupied: occupied)
        }

        private static func tileNumber(_ position: GridPosition) -> Int {
            position.row * 32 + position.column + 1
        }

        private func tile(_ slot: SDDeckSlot, radius: SDRadius, editing: Bool) -> some View {
            let number = Self.tileNumber(slot.position)
            let category = SDGalleryFixtures.actionCategories[(number - 1) % SDGalleryFixtures.actionCategories.count]
            let categoryAppearance = SDActionAppearance.resolve(category: category)
            let title = slot.buttonID == nil ? "Add tile" : SDGalleryFixtures.categoryLabel(category)
            let tileState = slot.buttonID == nil ? .emptySlot : number == 1 ? state : .normal
            var tile = SDDeckPresentation(id: slot.id, title: title, state: tileState,
                                          appearance: tileAppearance(for: slot, color: categoryAppearance.color),
                                          radius: radius)
            tile.icon = slot.buttonID == nil ? .symbol("plus") : categoryAppearance.icon
            tile.accessibility = SDAccessibility(
                label: title, hint: editing ? "Opens sample editing" : "Tests the sample tile",
                identifier: "sd-tile-\(number)"
            )
            return SDDeckButton(tile, editing: editing, interactions: interactions(number: number))
        }

        private func tileAppearance(for slot: SDDeckSlot, color: SDRGB) -> SDDeckAppearance {
            guard slot.buttonID != nil else { return .outline }
            return appearance.appearance(primary: color, secondary: SDBrandColor.secondary.rgb,
                                         imageReference: SDGalleryFixtures.sampleImage)
        }

        private func interactions(number: Int) -> SDDeckInteractions {
            SDDeckInteractions(tap: { intent in
                interaction = intent == .edit ? "Edit tile \(number)" : "Sample tap on tile \(number)"
            }, longPress: { intent in
                interaction = intent == .edit ? "Edit options for tile \(number)" : "Sample hold on tile \(number)"
            }, menu: [
                SDDeckMenuAction(id: "inspect", title: "Inspect sample tile") {
                    interaction = "Inspect tile \(number)"
                },
            ], drag: {
                NSItemProvider(object: "Sample tile \(number)" as NSString)
            })
        }

        private var optionsSheet: some View {
            NavigationStack {
                Form {
                    SDThemePicker(manager: theme)
                    if let board {
                        SDGridSelector(layout: board.layout, limit: 8) {
                            if let replacement = try? Self.sampleBoard(rows: $0.rows, columns: $0.columns) {
                                self.board = replacement
                            }
                        }
                    }
                    presetButtons
                    SDToggle("Fixed columns", isOn: $fixedColumns)
                    SDToggle("Large text preview", isOn: $largeText)
                    Slider(value: $spacing, in: 0 ... SDSpacing.spacious.rawValue, step: SDSpacing.hairline.rawValue) {
                        Text("Tile spacing")
                    }
                    SDPicker("Corner radius", selection: $radius) {
                        ForEach(SDRadius.allCases, id: \.self) { value in Text(value.rawValue.formatted()).tag(value) }
                    }
                    SDPicker("Tile shape", selection: $shape) {
                        ForEach(SDGridTileShape.allCases, id: \.self) { value in
                            Text(value.rawValue.capitalized).tag(value)
                        }
                    }
                    SDAppearanceSelector(selection: $appearance)
                    SDPicker("First tile state", selection: $state) {
                        ForEach(SDDeckState.allCases.filter { $0 != .emptySlot }, id: \.self) { value in
                            Text(value == .normal ? "Normal" : value.label).tag(value)
                        }
                    }
                }
                .modifier(SDNavigationBar("Playground Options"))
                .toolbar { SDToolbar { Button("Done") { options = false } } }
            }
            .frame(minWidth: SDSize.settingsMinimumWidth)
        }

        private var presetButtons: some View {
            HStack {
                Text("Sample size")
                Spacer()
                Button("15") { board = try? Self.sampleBoard(rows: 3, columns: 5) }
                Button("32") { board = try? Self.sampleBoard(rows: 4, columns: 8) }
                Button("64") { board = try? Self.sampleBoard(rows: 8, columns: 8) }
            }
            .buttonStyle(.borderless)
        }
    }
#endif
