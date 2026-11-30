import SwiftUI

struct SDDeckStyle: ButtonStyle {
    @Environment(\.sdTheme) private var theme
    @Environment(\.sdImages) private var images
    @Environment(\.isFocused) private var focused
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let presentation: SDDeckPresentation

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed || presentation.state == .pressed
        let motion: SDMotion = presentation.state == .success ? .success : .normal
        let shape = RoundedRectangle(cornerRadius: presentation.radius.rawValue)
        configuration.label
            .frame(minWidth: SDSize.touchTarget, minHeight: SDSize.deckMinimum, alignment: .leading)
            .background {
                if usesTextPlate {
                    theme[.surface].clipShape(shape)
                }
            }
            .padding(usesTextPlate ? SDSpacing.tight.rawValue : 0)
            .foregroundStyle(foreground)
            .background { background.clipShape(shape) }
            .overlay {
                shape.strokeBorder(stroke, style: StrokeStyle(lineWidth: focused ? SDBorder.emphasis : SDBorder.regular,
                                                              dash: presentation.state == .emptySlot ? [4, 3] : []))
                    .allowsHitTesting(false)
            }
            .contentShape(shape)
            .opacity(pressed ? SDOpacity.pressed : 1)
            .animation(SDMotion.fast.animation(reduceMotion: reduceMotion), value: pressed)
            .animation(motion.animation(reduceMotion: reduceMotion), value: presentation.state)
    }

    private var usesTextPlate: Bool {
        switch presentation.appearance {
        case .gradient, .image: true
        default: false
        }
    }

    private var foreground: Color {
        // Empty, loading and externally disabled tiles retain legibility.
        if case let .colored(fill) = presentation.appearance {
            return fill.readableForeground.color
        }
        return theme[enabled || presentation.state == .loading ? .textPrimary : .textSecondary]
    }

    @ViewBuilder
    private var background: some View {
        switch presentation.appearance {
        case let .colored(fill): fill.color
        case .minimal, .outline: theme[.surface]
        case let .gradient(first, second):
            LinearGradient(colors: [first.color, second.color], startPoint: .topLeading, endPoint: .bottomTrailing)
        case let .image(reference):
            theme[.surface].overlay {
                if let image = images.image(for: reference) {
                    image.resizable().scaledToFill().opacity(SDOpacity.imageScrim).clipped()
                }
            }
        }
    }

    private var stroke: Color {
        if focused {
            return theme[.focus]
        }
        switch presentation.state {
        case .selected, .editing: return theme[.selection]
        case .success: return theme[.success]
        case .error: return theme[.error]
        default:
            if let border = presentation.border {
                return border.color
            }
            return theme[presentation.appearance == .outline ? .textSecondary : .border]
        }
    }
}
