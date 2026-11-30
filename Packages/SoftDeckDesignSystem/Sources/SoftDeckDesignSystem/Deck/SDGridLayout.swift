import SoftDeckModels
import SwiftUI

public enum SDGridColumns: Sendable {
    case fixed
    case adaptive
}

public enum SDGridTileShape: String, CaseIterable, Sendable {
    case square, rectangular

    var ratio: CGFloat {
        self == .square ? 1 : 1.45
    }
}

public enum SDGridError: Error, Equatable {
    case invalidSpacing, invalidMinimum, invalidSlot, invalidColumnLimit
}

public struct SDGridMetrics: Equatable, Sendable {
    public let columns: Int
    public let rows: Int
    public let itemWidth: CGFloat
    public let minimumItemHeight: CGFloat
    public let requiredWidth: CGFloat
}

public struct SDGridLayout: Sendable {
    public let layout: SoftDeckModels.GridLayout
    public let columns: SDGridColumns
    public let spacing: CGFloat
    public let radius: SDRadius
    public let shape: SDGridTileShape
    public let minimum: CGFloat
    public let columnLimit: Int?

    public init(
        layout: SoftDeckModels.GridLayout, columns: SDGridColumns = .adaptive, spacing: CGFloat = SDSize.gridSpacing,
        radius: SDRadius = .large, shape: SDGridTileShape = .square, minimum: CGFloat = SDSize.deckMinimum,
        columnLimit: Int? = nil
    ) throws {
        guard spacing.isFinite, (0 ... SDSpacing.extraLarge.rawValue).contains(spacing) else {
            throw SDGridError.invalidSpacing
        }
        guard minimum.isFinite, (SDSize.touchTarget ... SDSize.readableWidth).contains(minimum) else {
            throw SDGridError.invalidMinimum
        }
        if let columnLimit, !(1 ... 32).contains(columnLimit) {
            throw SDGridError.invalidColumnLimit
        }
        self.columnLimit = columnLimit
        self.layout = layout
        self.columns = columns
        self.spacing = spacing
        self.radius = radius
        self.shape = shape
        self.minimum = minimum
    }

    public var slotCount: Int {
        layout.rows * layout.columns
    }

    public func measure(width: CGFloat, accessibilitySize: Bool = false) -> SDGridMetrics {
        let available = width.isFinite ? max(0, width) : 0
        let minimum = accessibilitySize ? max(minimum, SDSize.deckAccessibilityMinimum) : minimum
        let fit = ((min(available, SDSize.galleryWidth) + spacing) / (minimum + spacing)).rounded(.down)
        let preferred = min(layout.columns, columnLimit ?? layout.columns)
        let count = columns == .fixed ? preferred : min(preferred, max(1, Int(fit)))
        let minimumWidth = CGFloat(count) * minimum + CGFloat(count - 1) * spacing
        let contentWidth = max(min(available, SDSize.galleryWidth), minimumWidth)
        let itemWidth = (contentWidth - CGFloat(count - 1) * spacing) / CGFloat(count)
        return SDGridMetrics(
            columns: count, rows: (slotCount + count - 1) / count, itemWidth: itemWidth,
            minimumItemHeight: max(minimum, itemWidth / shape.ratio), requiredWidth: contentWidth
        )
    }
}
