public enum ApplicationAppearance: String, Codable, CaseIterable, Sendable {
    case system, light, dark, oled
}

public struct DeckPreferences: Codable, Equatable, Sendable {
    public let columns: Int
    public let spacing: Int
    public let radius: Int
    public let showTitles: Bool
    public let keepAwake: Bool
    public let animations: Bool

    public init() {
        columns = 4
        spacing = 12
        radius = 16
        showTitles = true
        keepAwake = false
        animations = true
    }

    public init(columns: Int, spacing: Int, radius: Int, showTitles: Bool, keepAwake: Bool, animations: Bool) throws {
        guard (1 ... 8).contains(columns), (0 ... 32).contains(spacing), [6, 10, 16, 24].contains(radius) else {
            throw DomainError.invalidGrid
        }
        self.columns = columns
        self.spacing = spacing
        self.radius = radius
        self.showTitles = showTitles
        self.keepAwake = keepAwake
        self.animations = animations
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            columns: values.decode(Int.self, forKey: .columns),
            spacing: values.decode(Int.self, forKey: .spacing),
            radius: values.decode(Int.self, forKey: .radius),
            showTitles: values.decode(Bool.self, forKey: .showTitles),
            keepAwake: values.decode(Bool.self, forKey: .keepAwake),
            animations: values.decode(Bool.self, forKey: .animations)
        )
    }
}

public struct ApplicationSettings: Codable, Equatable, Sendable {
    public var hapticsEnabled: Bool
    public var reconnectAutomatically: Bool
    public var appearance: ApplicationAppearance
    public var onboardingCompleted: Bool
    public var activeProfileID: ProfileID?
    public var activeDeckID: DeckID?
    public var deck: DeckPreferences

    public init(hapticsEnabled: Bool = true, reconnectAutomatically: Bool = false) {
        self.hapticsEnabled = hapticsEnabled
        self.reconnectAutomatically = reconnectAutomatically
        appearance = .dark
        onboardingCompleted = false
        activeProfileID = nil
        activeDeckID = nil
        deck = DeckPreferences()
    }
}
