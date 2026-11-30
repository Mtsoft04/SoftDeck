import Foundation
import ImageIO
import SoftDeckModels

public enum DeckDocumentError: Error, Equatable, Sendable {
    case exceedsLimit, invalidLayout, invalidAsset, unsupportedVersion
}

/// Validated snapshot exchanged by the editor and the local library.
public struct DeckDocument: Equatable, Sendable {
    public static let byteLimit = 12 * 1024 * 1024
    public static let imageByteLimit = 256 * 1024
    public let deck: Deck
    public let buttons: [DeckButton]
    public let images: [String: Data]

    public init(deck: Deck, buttons: [DeckButton], images: [String: Data] = [:]) throws {
        let references = Self.imageReferences(buttons)
        let bindingIDs = buttons.flatMap(\.bindings).map(\.id)
        guard Set(buttons.map(\.id)).count == buttons.count,
              Set(buttons.map(\.position)).count == buttons.count,
              Set(bindingIDs).count == bindingIDs.count,
              buttons.allSatisfy({ $0.deckID == deck.id && deck.layout.contains($0.position) })
        else { throw DeckDocumentError.invalidLayout }
        guard Set(images.keys) == references, images.count <= 64,
              images.values.allSatisfy({ !$0.isEmpty && $0.count <= Self.imageByteLimit }),
              images.values.reduce(0, { $0 + $1.count }) <= 8 * 1024 * 1024
        else { throw DeckDocumentError.invalidAsset }
        self.deck = deck
        self.buttons = buttons.sorted {
            ($0.position.row, $0.position.column) < ($1.position.row, $1.position.column)
        }
        self.images = images
    }

    public static func imageReferences(_ buttons: [DeckButton]) -> Set<String> {
        Set(buttons.compactMap { $0.appearance.icon?.rawValue }.filter { $0.hasPrefix("asset.") })
    }

    /// File interchange keeps typed resource IDs disabled for later review.
    /// Only the authenticated Studio publication may preserve the enabled state.
    public func exported(allowing actionTypes: Set<ActionTypeID>, portableResources: Bool = false) throws -> Data {
        let sanitized = try buttons.map { button in
            let bindings = try button.bindings.map { binding in
                if ResourceBinding(binding) != nil {
                    if portableResources { return binding }
                    return try ActionBinding(id: binding.id, typeID: binding.typeID, trigger: binding.trigger,
                                             configuration: binding.configuration, executionOrder: binding.executionOrder,
                                             isEnabled: false)
                }
                return try ActionBinding(id: binding.id, typeID: binding.typeID, trigger: binding.trigger,
                                  configuration: ActionConfiguration(), executionOrder: binding.executionOrder,
                                  isEnabled: binding.isEnabled && actionTypes.contains(binding.typeID)
                                      && binding.configuration.values.isEmpty)
            }
            return try DeckButton(id: button.id, deckID: deck.id, title: button.title, position: button.position,
                                  appearance: button.appearance, isEnabled: button.isEnabled, bindings: bindings)
        }
        return try DeckDocument(deck: deck, buttons: sanitized, images: images).encoded()
    }

    public static func importing(_ data: Data, allowing actionTypes: Set<ActionTypeID>, portableResources: Bool = false) throws -> Self {
        let decoded = try decode(data)
        let redacted = try decode(decoded.exported(allowing: actionTypes, portableResources: portableResources))
        guard !redacted.images.isEmpty else { return redacted }

        var images: [String: Data] = [:]
        var remapped: [String: IconReference] = [:]
        for (key, data) in redacted.images {
            guard let icon = IconReference(rawValue: "asset." + UUID().uuidString) else {
                throw DeckDocumentError.invalidAsset
            }
            images[icon.rawValue] = try sanitizedImage(data)
            remapped[key] = icon
        }
        let buttons = try redacted.buttons.map { button in
            guard let oldIcon = button.appearance.icon?.rawValue, let icon = remapped[oldIcon] else { return button }
            let appearance = try ButtonAppearance(icon: icon, tint: button.appearance.tint)
            return try DeckButton(id: button.id, deckID: button.deckID, title: button.title, position: button.position,
                                  appearance: appearance, isEnabled: button.isEnabled, bindings: button.bindings)
        }
        return try Self(deck: redacted.deck, buttons: buttons, images: images)
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(Wire(format: 1, deck: StoredDeck(deck), buttons: buttons.map(StoredButton.init),
                                           images: images))
        guard data.count <= Self.byteLimit else { throw DeckDocumentError.exceedsLimit }
        return data
    }

    public static func decode(_ data: Data) throws -> Self {
        guard data.count <= byteLimit else { throw DeckDocumentError.exceedsLimit }
        let wire = try JSONDecoder().decode(Wire.self, from: data)
        guard wire.format == 1 else { throw DeckDocumentError.unsupportedVersion }
        guard wire.buttons.count <= 1024 else { throw DeckDocumentError.exceedsLimit }
        let document = try Self(deck: wire.deck.validated(), buttons: wire.buttons.map { try $0.validated() },
                                images: wire.images)
        try document.validateImages()
        return document
    }

    func validateImages() throws {
        for image in images.values {
            _ = try Self.decodedImage(image)
        }
    }

    private static func decodedImage(_ image: Data) throws -> CGImage {
        guard let source = CGImageSourceCreateWithData(image as CFData, nil),
              CGImageSourceGetType(source) as String? == "public.jpeg",
              CGImageSourceGetCount(source) == 1,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int, (1 ... 512).contains(width),
              let height = properties[kCGImagePropertyPixelHeight] as? Int, (1 ... 512).contains(height),
              let decoded = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { throw DeckDocumentError.invalidAsset }
        return decoded
    }

    private static func sanitizedImage(_ data: Data) throws -> Data {
        let image = try decodedImage(data)
        let result = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(result, "public.jpeg" as CFString, 1, nil) else {
            throw DeckDocumentError.invalidAsset
        }
        let options = [kCGImageDestinationLossyCompressionQuality: 0.72] as CFDictionary
        CGImageDestinationAddImage(destination, image, options)
        guard CGImageDestinationFinalize(destination), result.length <= imageByteLimit else {
            throw DeckDocumentError.invalidAsset
        }
        return result as Data
    }

    private struct Wire: Codable {
        let format: Int
        let deck: StoredDeck
        let buttons: [StoredButton]
        let images: [String: Data]
    }
}

public extension SwiftDataLibrary {
    func deckDocument(id: DeckID) throws -> DeckDocument {
        try Self.document(id: id, in: current())
    }

    func saveDeckDocument(_ document: DeckDocument, replacing expected: DeckDocument) throws {
        try document.validateImages()
        try commit { state in
            guard document.deck.id == expected.deck.id,
                  try Self.document(id: expected.deck.id, in: state) == expected
            else { throw RepositoryFailure.conflict }
            try Self.install(document, replacing: expected, in: &state)
        }
    }

    func insertDeckDocument(_ document: DeckDocument, activate: Bool = false) throws {
        try document.validateImages()
        try commit { state in
            try Self.install(document, replacing: nil, in: &state)
            if activate {
                state.preferences.activeProfileID = document.deck.profileID
                state.preferences.activeDeckID = document.deck.id
            }
        }
    }

    internal static func install(
        _ document: DeckDocument, replacing expected: DeckDocument?, in state: inout LocalLibraryState
    ) throws {
        if let expected {
            for button in expected.buttons {
                try state.records.deleteButton(id: button.id)
            }
            try state.records.updateDeck(document.deck, replacing: expected.deck)
        } else {
            try state.records.createDeck(document.deck)
        }
        for button in document.buttons {
            try state.records.createButton(button)
        }
        for (id, data) in document.images {
            guard state.images[id].map({ $0 == data }) ?? true else { throw RepositoryFailure.conflict }
            state.images[id] = data
        }
    }

    internal static func document(id: DeckID, in state: LocalLibraryState) throws -> DeckDocument {
        guard let deck = state.records.deck(id: id) else { throw RepositoryFailure.notFound }
        let buttons = try state.records.buttons(deckID: id)
        let assets = DeckDocument.imageReferences(buttons)
        return try DeckDocument(deck: deck, buttons: buttons, images: state.images.filter { assets.contains($0.key) })
    }
}
