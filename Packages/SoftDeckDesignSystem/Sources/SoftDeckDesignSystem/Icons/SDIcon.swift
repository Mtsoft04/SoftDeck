import SoftDeckModels
import SwiftUI

public enum SDIconSource: Hashable, Sendable {
    case symbol(String)
    case asset(String)
    case emoji(String)
    case userImage(String)
}

public enum SDIconSize: Sendable {
    case small, medium, large

    var points: CGFloat {
        switch self {
        case .small: SDSize.iconSmall
        case .medium: SDSize.iconMedium
        case .large: SDSize.iconLarge
        }
    }
}

public struct SDImageProvider: Sendable {
    private let thumbnail: @MainActor @Sendable (String) -> Image?

    public init(thumbnail: @escaping @MainActor @Sendable (String) -> Image? = { _ in nil }) {
        self.thumbnail = thumbnail
    }

    @MainActor public func image(for reference: String) -> Image? {
        thumbnail(reference)
    }
}

public extension EnvironmentValues {
    @Entry var sdImages = SDImageProvider()
}

public struct SDIcon: View {
    public static let fallback = "questionmark.square.dashed"
    @Environment(\.sdImages) private var images
    @ScaledMetric(relativeTo: .body) private var points: CGFloat = SDSize.iconMedium
    private let source: SDIconSource
    private let weight: Font.Weight
    private let rendering: SymbolRenderingMode

    public init(
        _ source: SDIconSource, size: SDIconSize = .medium, weight: Font.Weight = .medium,
        rendering: SymbolRenderingMode = .monochrome
    ) {
        self.source = source
        self.weight = weight
        self.rendering = rendering
        _points = ScaledMetric(wrappedValue: size.points, relativeTo: .body)
    }

    public var body: some View {
        Group {
            switch source {
            case let .symbol(name):
                Image(systemName: Self.resolvedSymbol(name)).symbolRenderingMode(rendering)
            case let .asset(name):
                if SDIconLookup.containsAsset(name) {
                    Image(name, bundle: .module).resizable().scaledToFit()
                        .frame(width: points, height: points)
                } else {
                    Image(systemName: Self.fallback)
                }
            case let .emoji(value):
                if value.isEmpty {
                    Image(systemName: Self.fallback)
                } else {
                    Text(value)
                }
            case let .userImage(reference):
                if let image = images.image(for: reference) {
                    image.resizable().scaledToFit().frame(width: points, height: points)
                } else {
                    Image(systemName: Self.fallback)
                }
            }
        }
        .font(.system(size: points, weight: weight))
        .accessibilityHidden(true)
    }

    public static func resolvedSymbol(_ name: String) -> String {
        SDIconLookup.containsSymbol(name) ? name : fallback
    }
}

public struct SDActionAppearance: Equatable, Sendable {
    public let icon: SDIconSource
    public let color: SDRGB

    public init(icon: SDIconSource, color: SDRGB) {
        self.icon = icon
        self.color = color
    }

    public static func resolve(
        category: ActionCategory, override: SDActionAppearance? = nil
    ) -> SDActionAppearance {
        if let override {
            return override
        }
        let pair: (String, UInt32) = switch category {
        case .application: ("app.dashed", 0x6366F1)
        case .keyboard: ("keyboard", 0x8B5CF6)
        case .system: ("gearshape", 0x64748B)
        case .media: ("play.rectangle", 0xDB2777)
        case .http: ("globe", 0x06B6D4)
        case .macro: ("square.stack.3d.up", 0xF59E0B)
        case .artificialIntelligence: ("sparkles", 0x7C3AED)
        case .navigation: ("arrow.turn.up.right", 0x16A34A)
        case .plugin: ("puzzlepiece.extension", 0x0E7490)
        }
        return SDActionAppearance(icon: .symbol(pair.0), color: SDRGB(pair.1))
    }
}
