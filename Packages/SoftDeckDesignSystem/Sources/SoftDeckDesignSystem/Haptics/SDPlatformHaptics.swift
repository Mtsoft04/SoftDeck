#if os(iOS)
    import UIKit

    @MainActor
    public struct SDPlatformHaptics: SDHapticFeedback {
        public init() {}

        public func play(_ feedback: SDFeedback) {
            switch feedback {
            case .selection: UISelectionFeedbackGenerator().selectionChanged()
            case .lightImpact: UIImpactFeedbackGenerator(style: .light).impactOccurred()
            case .mediumImpact: UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            case .heavyImpact: UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
            case .success: UINotificationFeedbackGenerator().notificationOccurred(.success)
            case .warning: UINotificationFeedbackGenerator().notificationOccurred(.warning)
            case .error: UINotificationFeedbackGenerator().notificationOccurred(.error)
            }
        }
    }
#else
    public typealias SDPlatformHaptics = SDNoHaptics
#endif
