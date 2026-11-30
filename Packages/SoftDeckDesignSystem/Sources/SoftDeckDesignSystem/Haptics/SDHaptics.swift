import SwiftUI

public enum SDFeedback: String, CaseIterable, Sendable {
    case selection, lightImpact, mediumImpact, heavyImpact, success, warning, error
}

@MainActor
public protocol SDHapticFeedback {
    func play(_ feedback: SDFeedback)
}

@MainActor
public struct SDHaptics {
    private let output: any SDHapticFeedback

    public init(output: any SDHapticFeedback) {
        self.output = output
    }

    public func play(_ feedback: SDFeedback, enabled: Bool) {
        if enabled {
            output.play(feedback)
        }
    }
}

@MainActor
public struct SDNoHaptics: SDHapticFeedback {
    public init() {}
    public func play(_: SDFeedback) {}
}
