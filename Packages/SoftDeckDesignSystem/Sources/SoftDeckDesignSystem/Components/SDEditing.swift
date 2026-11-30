import SoftDeckModels
import SwiftUI

public struct SDColorPicker: View {
    @Binding private var color: Color
    private let title: String

    public init(_ title: String, color: Binding<Color>) {
        self.title = title
        _color = color
    }

    public var body: some View {
        ColorPicker(title, selection: $color, supportsOpacity: false).frame(minHeight: SDSize.touchTarget)
    }
}

public struct SDIconChoice: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let icon: SDIconSource

    public init(id: String, title: String, icon: SDIconSource) {
        self.id = id
        self.title = title
        self.icon = icon
    }
}

public struct SDIconPicker: View {
    @Binding private var selection: SDIconSource
    private let choices: [SDIconChoice]

    public init(choices: [SDIconChoice], selection: Binding<SDIconSource>) {
        self.choices = choices
        _selection = selection
    }

    public var body: some View {
        SDPicker("Icon", selection: $selection) {
            ForEach(choices) { choice in
                Label { Text(choice.title) } icon: { SDIcon(choice.icon, size: .small) }
                    .tag(choice.icon)
            }
        }
    }
}

public struct SDGridSelector: View {
    private let layout: SoftDeckModels.GridLayout
    private let limit: Int
    private let onChange: (SoftDeckModels.GridLayout) -> Void

    public init(
        layout: SoftDeckModels.GridLayout, limit: Int = 32, onChange: @escaping (SoftDeckModels.GridLayout) -> Void
    ) {
        self.layout = layout
        self.limit = min(max(limit, max(layout.rows, layout.columns)), 32)
        self.onChange = onChange
    }

    public var body: some View {
        VStack {
            Stepper("Columns: \(layout.columns)", value: Binding(
                get: { layout.columns }, set: { update(rows: layout.rows, columns: $0) }
            ), in: 1 ... limit)
            Stepper("Rows: \(layout.rows)", value: Binding(
                get: { layout.rows }, set: { update(rows: $0, columns: layout.columns) }
            ), in: 1 ... limit)
        }
    }

    private func update(rows: Int, columns: Int) {
        if let newLayout = try? SoftDeckModels.GridLayout(rows: rows, columns: columns) {
            onChange(newLayout)
        }
    }
}

public struct SDAppearanceSelector: View {
    @Binding private var selection: SDTileVariant

    public init(selection: Binding<SDTileVariant>) {
        _selection = selection
    }

    public var body: some View {
        SDPicker("Tile appearance", selection: $selection) {
            ForEach(SDTileVariant.allCases, id: \.self) { variant in Text(variant.label).tag(variant) }
        }
    }
}

public enum SDTileVariant: String, CaseIterable, Sendable {
    case colored, minimal, outline, gradient, image

    public var label: String {
        rawValue.capitalized
    }

    public func appearance(primary: SDRGB, secondary: SDRGB, imageReference: String) -> SDDeckAppearance {
        switch self {
        case .colored: .colored(primary)
        case .minimal: .minimal
        case .outline: .outline
        case .gradient: .gradient(primary, secondary)
        case .image: .image(reference: imageReference)
        }
    }
}
