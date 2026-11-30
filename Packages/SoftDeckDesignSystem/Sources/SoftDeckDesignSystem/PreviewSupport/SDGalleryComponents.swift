#if DEBUG
    import SoftDeckModels
    import SwiftUI

    struct SDGalleryComponents: View {
        @Environment(\.sdTheme) private var theme
        @Environment(\.accessibilityReduceMotion) private var reducesMotion
        @State private var name = ""
        @State private var notes = ""
        @State private var query = ""
        @State private var toggle = true
        @State private var motionSample = false
        @State private var reduceSampleMotion = false
        @State private var tabSample = 0
        @State private var icon = SDIconSource.symbol("square.grid.2x2")
        @State private var profile: ProfileID?
        @State private var color = SDBrandColor.primary.rgb.color
        @State private var toast = false
        @State private var alert = false

        var body: some View {
            icons
            buttons
            inputs
            statusAndFeedback
            profilesAndDevices
            motion
        }

        private var icons: some View {
            SDSection("Icons") {
                ForEach(SDGalleryFixtures.actionCategories, id: \.self) { category in
                    let appearance = SDActionAppearance.resolve(category: category)
                    HStack {
                        SDIcon(appearance.icon, size: .small)
                            .foregroundStyle(appearance.color.readableForeground.color)
                            .frame(width: SDSize.iconLarge, height: SDSize.iconLarge)
                            .background(appearance.color.color, in: Circle())
                        Text(SDGalleryFixtures.categoryLabel(category))
                    }
                }
                SDIconPicker(choices: SDGalleryFixtures.iconChoices, selection: $icon)
                SDIcon(icon)
                SDIcon(.symbol("invalid.softdeck.symbol"))
                    .accessibilityHidden(false)
                    .accessibilityLabel("Fallback icon")
            }
        }

        private var buttons: some View {
            SDSection("Buttons") {
                ForEach(SDButtonVariant.allCases, id: \.self) { variant in
                    SDButton(variant.rawValue.capitalized, variant: variant, leading: .symbol("bolt")) {
                        toast = true
                    }
                }
                SDButton("Loading", size: .small, loading: true) {}
                SDButton("Disabled", size: .large) {}.disabled(true)
                SDIconButton(.symbol("info.circle"), accessibility: SDAccessibility(label: "Show sample alert")) {
                    alert = true
                }
            }
            .modifier(SDAlert("Sample alert", message: "This example uses the native alert.", isPresented: $alert))
        }

        private var inputs: some View {
            SDSection("Inputs") {
                SDPanel {
                    VStack(alignment: .leading, spacing: SDSpacing.small.rawValue) {
                        SDTextField("Deck name", text: $name, placeholder: "Untitled",
                                    help: SDFieldHelp(message: "Shown in the deck header."))
                        SDSearchField(query: $query)
                        SDTextEditor("Notes", text: $notes, placeholder: "Add notes")
                        SDToggle("Show tile labels", isOn: $toggle)
                        SDSegmentedControl("Preview size", selection: $tabSample) {
                            Text("Compact").tag(0)
                            Text("Expanded").tag(1)
                        }
                        SDColorPicker("Sample color", color: $color)
                        RoundedRectangle(cornerRadius: SDRadius.small.rawValue)
                            .fill(color).frame(height: SDSpacing.standard.rawValue)
                    }
                }
            }
        }

        private var statusAndFeedback: some View {
            SDSection("Feedback") {
                if toast {
                    SDToast("Sample interaction received", tone: .information) { toast = false }
                }
                ForEach(SDTone.allCases, id: \.self) { tone in
                    SDBanner(tone.label, message: "Sample message", tone: tone)
                }
                SDProgressBar("Sample upload", progress: 0.62)
                SDSpinner()
                SDSkeleton()
                SDEmptyState("No decks", message: "A sample empty state.")
                SDErrorState("Unable to load", message: "A sample error state.")
            }
        }

        private var profilesAndDevices: some View {
            SDSection("Profiles and devices") {
                SDProfileSelector(profiles: SDGalleryFixtures.profiles, selection: $profile)
                ForEach(SDGalleryFixtures.profiles) { item in
                    SDProfileCard(item, selected: profile == item.id) { profile = item.id }
                }
                SDDeviceCard(SDGalleryFixtures.device)
                SDConnectionIndicator(state: .authenticating)
                SDConnectionIndicator(state: .failed(.timeout))
            }
        }

        private var motion: some View {
            SDSection("Motion and accessibility") {
                SDToggle("Preview reduced motion", isOn: $reduceSampleMotion)
                SDButton("Toggle sample selection", variant: .outline) { motionSample.toggle() }
                let symbol = motionSample ? "checkmark.circle" : "circle"
                Label(motionSample ? "Selected" : "Unselected", systemImage: symbol)
                    .foregroundStyle(theme[motionSample ? .selection : .textSecondary])
                    .padding(SDSpacing.compact.rawValue)
                    .animation(SDMotion.normal.animation(reduceMotion: reducesMotion || reduceSampleMotion),
                               value: motionSample)
            }
        }
    }
#endif
