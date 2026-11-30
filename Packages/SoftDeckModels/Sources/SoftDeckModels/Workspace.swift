import Foundation

public enum FolderTag: Sendable {}
public typealias FolderID = Identifier<FolderTag>
public enum ProfileRuleTag: Sendable {}
public typealias ProfileRuleID = Identifier<ProfileRuleTag>

public enum WorkspaceError: Error, Equatable, Sendable {
    case invalidReference, invalidHierarchy, limitExceeded, invalidRule, deckInUse
}

public struct Folder: Codable, Equatable, Identifiable, Sendable {
    public let id: FolderID
    public let profileID: ProfileID
    public var parentID: FolderID?
    public let deckID: DeckID
    public var name: String

    public init(
        id: FolderID = FolderID(), profileID: ProfileID, parentID: FolderID? = nil, deckID: DeckID, name: String
    ) {
        self.id = id
        self.profileID = profileID
        self.parentID = parentID
        self.deckID = deckID
        self.name = name
    }

    public var isValidName: Bool {
        (try? DomainValidation.name(name)) == name
    }
}

public struct ProfileAppearanceEdit: Sendable {
    public let icon: IconReference?
    public let accent: UInt32?

    public init(icon: IconReference?, accent: UInt32?) {
        self.icon = icon
        self.accent = accent
    }
}

public struct ProfilePreferences: Codable, Equatable, Sendable {
    public var favorite = false
    public var disabled = false
    public var rootDeck: DeckID?
    public var defaultDeck: DeckID?
    public var lastDeck: DeckID?
    public var accent: UInt32?

    public init() {}
}

public struct ProfileSwitchRule: Codable, Equatable, Identifiable, Sendable {
    public let id: ProfileRuleID
    public let bundleIdentifier: String
    public let profileID: ProfileID
    public let deckID: DeckID?
    public let deviceID: DeviceID?
    public var priority: Int
    public var enabled: Bool

    public init(
        id: ProfileRuleID = ProfileRuleID(), bundleIdentifier: String, profileID: ProfileID,
        deckID: DeckID? = nil, deviceID: DeviceID? = nil, priority: Int = 0, enabled: Bool = true
    ) {
        self.id = id
        self.bundleIdentifier = bundleIdentifier
        self.profileID = profileID
        self.deckID = deckID
        self.deviceID = deviceID
        self.priority = priority
        self.enabled = enabled
    }

    public var isValid: Bool {
        Self.validBundleID(bundleIdentifier) && (-1000 ... 1000).contains(priority)
    }

    public static func validBundleID(_ value: String) -> Bool {
        let alphabet = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-."
        let components = value.split(separator: ".", omittingEmptySubsequences: false)
        return value.utf8.count <= 255 && components.count > 1 && components.allSatisfy { !$0.isEmpty }
            && value.allSatisfy(alphabet.contains)
    }
}

public struct DeviceProfileAssignment: Codable, Equatable, Sendable {
    public let profileID: ProfileID
    public let deckID: DeckID?
    public var automatic: Bool

    public init(profileID: ProfileID, deckID: DeckID? = nil, automatic: Bool = true) {
        self.profileID = profileID
        self.deckID = deckID
        self.automatic = automatic
    }
}

public struct WorkspacePreferences: Codable, Equatable, Sendable {
    public var profiles: [ProfileID: ProfilePreferences] = [:]
    public var recent: [ProfileID] = []
    public var defaultProfile: ProfileID?
    public var automaticSwitching = false
    public var locked = false
    public var protectFullscreen = true
    public var rules: [ProfileSwitchRule] = []
    public var assignments: [DeviceID: DeviceProfileAssignment] = [:]

    public init() {}

    public func preferredProfile(device: DeviceID, bundleID: String?) -> (ProfileID, DeckID?)? {
        guard automaticSwitching, !locked else { return nil }
        let assignment = assignments[device]
        guard assignment?.automatic != false else { return nil }
        let rule = rules.filter {
            $0.isValid && $0.enabled && $0.bundleIdentifier == bundleID && ($0.deviceID == nil || $0.deviceID == device)
                && profiles[$0.profileID]?.disabled != true
        }.sorted {
            ($0.deviceID == nil ? 1 : 0, -$0.priority, $0.id.rawValue.uuidString)
                < ($1.deviceID == nil ? 1 : 0, -$1.priority, $1.id.rawValue.uuidString)
        }.first
        if let rule {
            return (rule.profileID, rule.deckID)
        }
        if let assignment, profiles[assignment.profileID]?.disabled != true {
            return (assignment.profileID, assignment.deckID)
        }
        if let defaultProfile, profiles[defaultProfile]?.disabled != true {
            return (defaultProfile, nil)
        }
        return nil
    }
}

public enum LocalNavigation: Hashable, Sendable {
    case folder(FolderID), deck(DeckID), profile(ProfileID), back, home

    public init?(binding: ActionBinding) {
        guard binding.isEnabled, binding.trigger == .press else { return nil }
        let values = binding.configuration.values
        switch binding.typeID.rawValue {
        case "navigation.folder.back" where values.isEmpty: self = .back
        case "navigation.home" where values.isEmpty, "softdeck.navigation.home" where values.isEmpty:
            self = .home
        default:
            guard values.count == 1, case let .string(value) = values["target"],
                  let id = UUID(uuidString: value) else { return nil }
            switch binding.typeID.rawValue {
            case "navigation.folder.open": self = .folder(FolderID(id))
            case "navigation.deck.open": self = .deck(DeckID(id))
            case "navigation.profile.switch": self = .profile(ProfileID(id))
            default: return nil
            }
        }
    }

    public func binding(order: Int) throws -> ActionBinding {
        let (name, target): (String, UUID?) = switch self {
        case let .folder(id): ("navigation.folder.open", id.rawValue)
        case let .deck(id): ("navigation.deck.open", id.rawValue)
        case let .profile(id): ("navigation.profile.switch", id.rawValue)
        case .back: ("navigation.folder.back", nil)
        case .home: ("softdeck.navigation.home", nil)
        }
        guard let type = ActionTypeID(rawValue: name) else { throw WorkspaceError.invalidReference }
        let configuration = try ActionConfiguration(target.map { ["target": .string($0.uuidString)] } ?? [:])
        return try ActionBinding(id: ActionBindingID(), typeID: type, trigger: .press, configuration: configuration,
                                 executionOrder: order, isEnabled: true)
    }
}
