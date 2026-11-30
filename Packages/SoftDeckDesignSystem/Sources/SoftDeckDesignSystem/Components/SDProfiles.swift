import SoftDeckModels
import SwiftUI

public struct SDProfilePresentation: Identifiable, Sendable {
    public let id: ProfileID
    public let name: String
    public let description: String?
    public let icon: SDIconSource
    public let color: SDRGB

    public init(
        id: ProfileID, name: String, description: String? = nil, icon: SDIconSource = .symbol("square.stack"),
        color: SDRGB = SDBrandColor.primary.rgb
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.icon = icon
        self.color = color
    }

    public init(profile: Profile, color: SDRGB = SDBrandColor.primary.rgb) {
        let icon = profile.icon.map { SDIconSource.symbol($0.rawValue) } ?? .symbol("square.stack")
        self.init(id: profile.id, name: profile.name, description: profile.description, icon: icon, color: color)
    }
}

public struct SDProfileBadge: View {
    @Environment(\.sdTheme) private var theme
    private let profile: SDProfilePresentation

    public init(_ profile: SDProfilePresentation) {
        self.profile = profile
    }

    public var body: some View {
        HStack(spacing: SDSpacing.compact.rawValue) {
            SDIcon(profile.icon, size: .small)
                .frame(width: SDSize.iconLarge, height: SDSize.iconLarge)
                .foregroundStyle(profile.color.readableForeground.color)
                .background(profile.color.color, in: Circle())
            Text(profile.name).sdTypography(.headline).foregroundStyle(theme[.textPrimary])
        }
    }
}

public struct SDProfileCard: View {
    @Environment(\.sdTheme) private var theme
    private let profile: SDProfilePresentation
    private let selected: Bool
    private let action: (() -> Void)?

    public init(_ profile: SDProfilePresentation, selected: Bool = false, action: (() -> Void)? = nil) {
        self.profile = profile
        self.selected = selected
        self.action = action
    }

    public var body: some View {
        SDCard(surface: selected ? .interactive : .standard, action: action) {
            VStack(alignment: .leading, spacing: SDSpacing.compact.rawValue) {
                SDProfileBadge(profile)
                if selected {
                    Label("Selected", systemImage: "checkmark").sdTypography(.caption)
                }
                if let description = profile.description, !description.isEmpty {
                    Text(description).sdTypography(.subheadline).foregroundStyle(theme[.textSecondary])
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(selected ? .isSelected : [])
        }
    }
}

public struct SDProfileSelector: View {
    @Binding private var selection: ProfileID?
    private let profiles: [SDProfilePresentation]
    private let title: String
    private let emptyTitle: String

    public init(
        profiles: [SDProfilePresentation], selection: Binding<ProfileID?>,
        title: String = "Profile", emptyTitle: String = "No profile"
    ) {
        self.title = title
        self.emptyTitle = emptyTitle
        self.profiles = profiles
        _selection = selection
    }

    public var body: some View {
        SDPicker(title, selection: $selection) {
            Text(emptyTitle).tag(nil as ProfileID?)
            ForEach(profiles) { profile in Text(profile.name).tag(Optional(profile.id)) }
        }
    }
}
