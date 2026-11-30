import SoftDeckDesignSystem
import SoftDeckModels
import SoftDeckStorage
import SwiftUI

struct DeckEditorCanvas: View {
    @Environment(\.sdTheme) private var theme
    @ScaledMetric(relativeTo: .body) private var tileSize = 76.0
    @State private var thumbnails: [String: UIImage] = [:]
    @State private var dropPosition: GridPosition?
    let editor: DeckEditorModel
    let openTile: (GridPosition, DeckButton?) -> Void

    var body: some View {
        let layout = editor.document.deck.layout
        let positions = (try? SDDeckSlot.slots(in: layout, occupied: [])) ?? []
        let buttons = Dictionary(uniqueKeysWithValues: editor.document.buttons.map { ($0.position, $0) })
        let gap = SDSpacing.tight.rawValue
        GeometryReader { proxy in
            let width = max(tileSize, (proxy.size.width - CGFloat(layout.columns - 1) * gap) / CGFloat(layout.columns))
            ScrollView([.horizontal, .vertical]) {
                let columns = Array(repeating: GridItem(.fixed(width), spacing: gap), count: layout.columns)
                LazyVGrid(columns: columns, spacing: gap) {
                    ForEach(positions) { slot in
                        cell(slot.position, button: buttons[slot.position])
                            .frame(minHeight: tileSize)
                    }
                }
                .padding(2)
            }
        }
        .environment(\.sdImages, SDImageProvider { reference in thumbnails[reference].map(Image.init(uiImage:)) })
        .onChange(of: editor.document.images, initial: true) { _, images in
            thumbnails = images.compactMapValues { UIImage(data: $0) }
        }
        .onChange(of: editor.sessionID) { _, _ in dropPosition = nil }
        .accessibilityIdentifier("editor-canvas")
    }

    @ViewBuilder private func cell(_ position: GridPosition, button: DeckButton?) -> some View {
        if editor.preview {
            tile(position, button: button).allowsHitTesting(false)
        } else if let button {
            dropTarget(position, content: tile(position, button: button).draggable(dragKey(button.id)))
                .contextMenu { options(button) }
                .accessibilityAction(named: Text(localized("Move Left"))) { editor.nudge(button, row: 0, column: -1) }
                .accessibilityAction(named: Text(localized("Move Right"))) { editor.nudge(button, row: 0, column: 1) }
                .accessibilityAction(named: Text(localized("Move Up"))) { editor.nudge(button, row: -1, column: 0) }
                .accessibilityAction(named: Text(localized("Move Down"))) { editor.nudge(button, row: 1, column: 0) }
        } else {
            dropTarget(position, content: tile(position, button: nil))
                .contextMenu {
                    if editor.copied != nil {
                        Button(localized("Paste Button")) { editor.paste(at: position) }
                    }
                }
        }
    }

    private func dropTarget(_ position: GridPosition, content: some View) -> some View {
        content
            .overlay {
                if dropPosition == position {
                    RoundedRectangle(cornerRadius: 12).strokeBorder(theme[.textPrimary], lineWidth: 2)
                        .allowsHitTesting(false)
                }
            }
            .dropDestination(for: String.self) { items, _ in
                guard !editor.preview, !editor.multiple, items.count == 1, let key = items.first,
                      let button = editor.document.buttons.first(where: { dragKey($0.id) == key })
                else { return false }
                return editor.move(button.id, to: position)
            } isTargeted: { targeted in
                if targeted {
                    dropPosition = position
                } else if dropPosition == position {
                    dropPosition = nil
                }
            }
    }

    private func tile(_ position: GridPosition, button: DeckButton?) -> some View {
        let selected = button.map { editor.selected.contains($0.id) } ?? false
        let state: SDDeckState = if selected {
            .selected
        } else if button == nil {
            .emptySlot
        } else {
            .normal
        }
        let id = button.map { SDDeckSlotID.occupied($0.id) } ?? .empty(position)
        let title = button?.title ?? localized("Add tile")
        let appearance = button?.appearance.tint.map { SDDeckAppearance.colored(SDRGB($0)) } ?? .minimal
        var tile = SDDeckPresentation(id: id, title: title, state: state, appearance: appearance)
        let icon = button?.appearance.icon?.rawValue ?? (button == nil ? "plus" : "bolt")
        tile.icon = editorIcon(icon)
        tile.badge = selected ? "✓" : nil
        tile.stateText = selected ? localized("Selected") : button?.isEnabled == false ? localized("Disabled") : nil
        tile.accessibility = SDAccessibility(label: title, identifier: "editor-tile-\(position.row)-\(position.column)")
        return SDDeckButton(tile, editing: !editor.preview, interactions: SDDeckInteractions { _ in
            if !editor.preview {
                openTile(position, button)
            }
        })
    }

    @ViewBuilder private func options(_ button: DeckButton) -> some View {
        Button(localized("Edit Tile")) { openTile(button.position, button) }
        Button(localized("Duplicate Button")) { editor.duplicate(button) }
        Button(localized("Copy Button")) { editor.copy(button) }
        Menu(localized("Move Button")) {
            Button(localized("Move Left")) { editor.nudge(button, row: 0, column: -1) }
            Button(localized("Move Right")) { editor.nudge(button, row: 0, column: 1) }
            Button(localized("Move Up")) { editor.nudge(button, row: -1, column: 0) }
            Button(localized("Move Down")) { editor.nudge(button, row: 1, column: 0) }
        }
        Button(localized("Delete Button"), role: .destructive) { editor.delete([button.id]) }
    }

    private func dragKey(_ id: ButtonID) -> String {
        "\(editor.sessionID.uuidString):\(id.rawValue.uuidString)"
    }
}

func editorIcon(_ name: String) -> SDIconSource {
    name.hasPrefix("asset.") ? .userImage(name) : .symbol(name)
}

struct DeckGridSettings: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var rows: Int
    @State private var columns: Int
    let editor: DeckEditorModel

    init(editor: DeckEditorModel) {
        self.editor = editor
        let deck = editor.document.deck
        _name = State(initialValue: deck.name)
        _rows = State(initialValue: deck.layout.rows)
        _columns = State(initialValue: deck.layout.columns)
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField(localized("Deck Name"), text: $name)
                Stepper(localized("Rows: %lld", rows), value: $rows, in: 1 ... 32)
                Stepper(localized("Columns: %lld", columns), value: $columns, in: 1 ... 32)
                Menu(localized("Grid Preset")) {
                    ForEach(DeckGridPreset.allCases) { preset in
                        Button(preset.title) {
                            rows = preset.rows
                            columns = preset.columns
                        }
                    }
                }
                if let problem = editor.problem {
                    Text(problem).foregroundStyle(.red)
                }
            }
            .navigationTitle(localized("Grid Settings"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(localized("Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(localized("Apply")) {
                        if editor.updateGrid(name: name, rows: rows, columns: columns) {
                            dismiss()
                        }
                    }
                    .accessibilityIdentifier("editor-apply-grid")
                }
            }
        }
    }
}

enum DeckGridPreset: Int, CaseIterable, Identifiable {
    case compact = 3
    case standard = 4
    case expanded = 8

    var id: Self {
        self
    }

    var rows: Int {
        rawValue
    }

    var columns: Int {
        self == .compact ? 5 : 8
    }

    var title: String {
        "\(rows) × \(columns)"
    }
}
