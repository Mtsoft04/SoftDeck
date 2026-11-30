import SwiftUI

public enum SDSpacing: CGFloat, CaseIterable, Sendable {
    case hairline = 2
    case tight = 4
    case compact = 8
    case small = 12
    case standard = 16
    case spacious = 24
    case large = 32
    case generous = 48
    case extraLarge = 64
}

public enum SDRadius: CGFloat, CaseIterable, Sendable {
    case small = 6
    case medium = 10
    case large = 16
    case extraLarge = 24

    public static func capsule(in size: CGSize) -> CGFloat {
        min(size.width, size.height) / 2
    }

    public static func circle(in size: CGSize) -> CGFloat {
        capsule(in: size)
    }
}

public enum SDSize {
    public static let touchTarget: CGFloat = 44
    public static let deckMinimum: CGFloat = 72
    public static let deckComfortable: CGFloat = 100
    public static let deckAccessibilityMinimum: CGFloat = 192
    public static let gridSpacing = SDSpacing.small.rawValue
    public static let readableWidth: CGFloat = 680
    public static let galleryWidth: CGFloat = 960
    public static let galleryMinimumHeight: CGFloat = 520
    public static let settingsMinimumWidth: CGFloat = 360
    public static let iconSmall: CGFloat = 14
    public static let iconMedium: CGFloat = 20
    public static let iconLarge: CGFloat = 28
    public static let imageThumbnail: CGFloat = 64
}

public enum SDBorder {
    public static let regular: CGFloat = 1
    public static let emphasis: CGFloat = 2
}

public enum SDOpacity {
    public static let pressed = 0.82
    public static let imageScrim = 0.32
    public static let shadow = 0.18
}

public enum SDShadow {
    public static let radius: CGFloat = 10
    public static let offset: CGFloat = 4
}

public enum SDTypography: String, CaseIterable, Sendable {
    case largeTitle, titleOne, titleTwo, titleThree, headline, body, callout, subheadline, footnote, caption
    case buttonLabel, technical

    public var font: Font {
        switch self {
        case .largeTitle: .largeTitle.weight(.semibold)
        case .titleOne: .title
        case .titleTwo: .title2
        case .titleThree: .title3
        case .headline: .headline
        case .body: .body
        case .callout: .callout
        case .subheadline: .subheadline
        case .footnote: .footnote
        case .caption: .caption
        case .buttonLabel: .body.weight(.semibold)
        case .technical: .system(.footnote, design: .monospaced)
        }
    }
}
