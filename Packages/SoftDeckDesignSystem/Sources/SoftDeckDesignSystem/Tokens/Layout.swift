import SwiftUI

public protocol SpacingScale {
    static var compact: CGFloat { get }
    static var standard: CGFloat { get }
    static var spacious: CGFloat { get }
}

public enum DeckSpacing: SpacingScale {
    public static let compact = SDSpacing.compact.rawValue
    public static let standard = SDSpacing.standard.rawValue
    public static let spacious = SDSpacing.spacious.rawValue
}
