#if DEBUG
    import SoftDeckModels
    import SwiftUI

    enum SDGalleryFixtures {
        static let actionCategories: [ActionCategory] = [
            .application, .keyboard, .system, .media, .http, .macro, .artificialIntelligence, .navigation, .plugin,
        ]
        static let iconChoices: [SDIconChoice] = [
            SDIconChoice(id: "grid", title: "Grid", icon: .symbol("square.grid.2x2")),
            SDIconChoice(id: "custom", title: "Sample mark", icon: .asset("SampleDeckMark")),
            SDIconChoice(id: "emoji", title: "Sparkle", icon: .emoji("✨")),
        ]
        static let profiles = [
            SDProfilePresentation(id: ProfileID(uuid(1)), name: "Editing",
                                  description: "Tools for a sample editing session.", icon: .symbol("film")),
            SDProfilePresentation(id: ProfileID(uuid(2)), name: "Studio", icon: .symbol("mic"),
                                  color: SDBrandColor.secondary.rgb),
        ]
        static let device = SDDevicePresentation(id: DeviceID(uuid(3)), name: "Sample Mac", platform: .macOS,
                                                 state: .disconnected)
        static let sampleImage = "gallery-mark"
        static let images = SDImageProvider { reference in
            reference == sampleImage ? Image("SampleDeckMark", bundle: .module) : nil
        }

        static func categoryLabel(_ category: ActionCategory) -> String {
            switch category {
            case .http: "HTTP"
            case .artificialIntelligence: "AI"
            default: category.rawValue.capitalized
            }
        }

        static func uuid(_ index: Int) -> UUID {
            UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, UInt8((index >> 8) & 255), UInt8(index & 255)))
        }
    }

#endif
