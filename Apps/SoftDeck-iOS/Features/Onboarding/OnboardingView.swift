import SoftDeckDesignSystem
import SwiftUI

struct OnboardingView: View {
    @Environment(\.sdTheme) private var theme
    @State private var page = 0
    let saving: Bool
    let finish: () -> Void

    private static let steps = [
        ("Welcome to SoftDeck", "Use your iPhone or iPad as a control surface for your desktop.", "square.grid.2x2"),
        ("Control your desktop", "Build a deck of buttons for the tools you use most.", "cursorarrow.click.2"),
        ("Connect your device", "A future update will connect to SoftDeck Desktop Agent."
            + " You can set up your decks offline now.", "desktopcomputer"),
        ("Make it yours", "Switch profiles, change appearance and edit your tiles.", "paintpalette"),
    ]

    var body: some View {
        let step = Self.steps[page]
        ScrollView {
            VStack(alignment: .leading, spacing: SDSpacing.spacious.rawValue) {
                SDIcon(.symbol(step.2), size: .large).foregroundStyle(theme[.selection])
                Text(localized(step.0)).sdTypography(.largeTitle).accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("onboarding-title")
                Text(localized(step.1)).sdTypography(.body).foregroundStyle(theme[.textSecondary])
                HStack(spacing: SDSpacing.compact.rawValue) {
                    ForEach(Self.steps.indices, id: \.self) { index in
                        Capsule().fill(theme[index == page ? .selection : .border])
                            .frame(width: index == page ? SDSpacing.spacious.rawValue : SDSpacing.compact.rawValue,
                                   height: SDSpacing.tight.rawValue)
                    }
                }
                .accessibilityHidden(true)
                Text(localized("Step %lld of %lld", page + 1, Self.steps.count))
                    .sdTypography(.footnote).foregroundStyle(theme[.textSecondary])
            }
            .frame(maxWidth: SDSize.readableWidth, alignment: .leading)
            .padding(SDSpacing.large.rawValue)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .sdScreen()
        .safeAreaInset(edge: .bottom) { controls.background(theme[.surface]) }
    }

    private var controls: some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                HStack { secondaryControls }.fixedSize(horizontal: true, vertical: false)
                Spacer()
                nextButton.fixedSize(horizontal: true, vertical: false)
            }
            VStack(spacing: SDSpacing.compact.rawValue) {
                nextButton
                ViewThatFits(in: .horizontal) {
                    HStack { secondaryControls }.fixedSize(horizontal: true, vertical: false)
                    VStack { secondaryControls }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .disabled(saving)
        .padding(SDSpacing.standard.rawValue)
    }

    @ViewBuilder
    private var secondaryControls: some View {
        if page > 0 {
            SDButton(localized("Back"), variant: .ghost) { page -= 1 }
        }
        SDButton(localized("Skip"), variant: .ghost, action: finish)
            .accessibilityIdentifier("onboarding-skip")
    }

    private var nextButton: some View {
        let last = page == Self.steps.count - 1
        return SDButton(localized(last ? "Get Started" : "Continue"), loading: saving) {
            if last {
                finish()
            } else {
                page += 1
            }
        }
        .accessibilityIdentifier("onboarding-next")
    }
}
