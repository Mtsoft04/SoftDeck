import SoftDeckModels
import SwiftUI

public enum SDDeckSlotID: Hashable, Sendable {
    case occupied(ButtonID)
    case empty(GridPosition)
}

public struct SDDeckSlot: Identifiable, Sendable {
    public let position: GridPosition
    public let buttonID: ButtonID?

    public init(position: GridPosition, buttonID: ButtonID? = nil) {
        self.position = position
        self.buttonID = buttonID
    }

    public var id: SDDeckSlotID {
        buttonID.map(SDDeckSlotID.occupied) ?? .empty(position)
    }

    public static func slots(in layout: SoftDeckModels.GridLayout, occupied: [SDDeckSlot]) throws -> [SDDeckSlot] {
        var byPosition: [GridPosition: SDDeckSlot] = [:]
        var ids: Set<ButtonID> = []
        for slot in occupied {
            guard layout.contains(slot.position), byPosition[slot.position] == nil else {
                throw SDGridError.invalidSlot
            }
            if let id = slot.buttonID, !ids.insert(id).inserted {
                throw SDGridError.invalidSlot
            }
            byPosition[slot.position] = slot
        }
        return try (0 ..< layout.rows).flatMap { row in
            try (0 ..< layout.columns).map { column in
                let position = try GridPosition(row: row, column: column)
                return byPosition[position] ?? SDDeckSlot(position: position)
            }
        }
    }
}

public struct SDDeckBoard: Sendable {
    public let layout: SoftDeckModels.GridLayout
    let slots: [SDDeckSlot]

    public init(layout: SoftDeckModels.GridLayout, occupied: [SDDeckSlot]) throws {
        self.layout = layout
        slots = try SDDeckSlot.slots(in: layout, occupied: occupied)
    }
}

public struct SDDeckGrid<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var textSize
    private let layout: SDGridLayout
    private let slots: [SDDeckSlot]
    private let editing: Bool
    private let content: (SDDeckSlot, SDRadius, Bool) -> Content

    public init(
        configuration: SDGridLayout, occupied: [SDDeckSlot], editing: Bool = false,
        @ViewBuilder content: @escaping (SDDeckSlot, SDRadius, Bool) -> Content
    ) throws {
        let board = try SDDeckBoard(layout: configuration.layout, occupied: occupied)
        try self.init(configuration: configuration, board: board, editing: editing, content: content)
    }

    public init(
        configuration: SDGridLayout, board: SDDeckBoard, editing: Bool = false,
        @ViewBuilder content: @escaping (SDDeckSlot, SDRadius, Bool) -> Content
    ) throws {
        guard configuration.layout == board.layout else { throw SDGridError.invalidSlot }
        layout = configuration
        slots = board.slots
        self.editing = editing
        self.content = content
    }

    public var body: some View {
        GeometryReader { proxy in
            let grid = layout.measure(width: proxy.size.width, accessibilitySize: textSize.isAccessibilitySize)
            let axes: Axis.Set = grid.requiredWidth > proxy.size.width ? [.horizontal, .vertical] : .vertical
            ScrollView(axes) {
                LazyVGrid(
                    columns: Array(repeating: GridItem(.fixed(grid.itemWidth), spacing: layout.spacing,
                                                       alignment: .top), count: grid.columns),
                    alignment: .leading, spacing: layout.spacing
                ) {
                    ForEach(slots) { slot in
                        content(slot, layout.radius, editing)
                            .frame(minHeight: grid.minimumItemHeight)
                    }
                }
                .frame(width: grid.requiredWidth)
            }
        }
    }
}
