import SwiftUI

public enum SDMotion: Int, CaseIterable, Sendable {
    case instant = 80
    case fast = 150
    case normal = 250
    case slow = 350
    case page = 300
    case success = 400

    public var seconds: Double {
        Double(rawValue) / 1000
    }

    public func animation(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .easeInOut(duration: seconds)
    }
}
