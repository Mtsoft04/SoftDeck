import Foundation
import Observation
import SoftDeckModels

@MainActor
@Observable
public final class DeckEditorModel {
    public let original: DeckDocument
    public private(set) var sessionID = UUID()
    public private(set) var document: DeckDocument
    public private(set) var selected: Set<ButtonID> = []
    public private(set) var undoHistory: [DeckDocument] = []
    public private(set) var redoHistory: [DeckDocument] = []
    public private(set) var revision = 0
    public private(set) var multiple = false
    public private(set) var preview = false
    public private(set) var copied: DeckButton?
    private var copiedImage: Data?
    public var problem: String?
    public var onMutation: (@MainActor () -> Void)?

    public init(document: DeckDocument) {
        original = document
        self.document = document
    }

    public var isDirty: Bool {
        original != document
    }

    public func select(_ id: ButtonID) {
        if multiple {
            if !selected.insert(id).inserted {
                selected.remove(id)
            }
        } else {
            selected = [id]
        }
    }

    public func toggleSelection() {
        multiple.toggle()
        selected = []
        sessionID = UUID()
    }

    public func togglePreview() {
        preview.toggle()
        multiple = false
        selected = []
        sessionID = UUID()
    }

    public func copy(_ button: DeckButton) {
        copied = button
        copiedImage = button.appearance.icon.flatMap { document.images[$0.rawValue] }
    }

    public func paste(at position: GridPosition) {
        guard let copied, !document.buttons.contains(where: { $0.position == position }) else { return }
        do {
            let button = try Self.copy(copied, to: document.deck.id, at: position)
            put(button, image: copiedImage)
        } catch {
            problem = deckEditorText("Could not update this button.")
        }
    }

    public func restore(_ recovered: DeckDocument) {
        change { recovered }
    }

    @discardableResult
    public func updateGrid(name: String, rows: Int, columns: Int) -> Bool {
        change {
            let old = document.deck
            let layout = try GridLayout(rows: rows, columns: columns)
            let deck = try Deck(id: old.id, profileID: old.profileID, name: name, layout: layout,
                                sortOrder: old.sortOrder, createdAt: old.createdAt, updatedAt: old.updatedAt)
            return try DeckDocument(deck: deck, buttons: document.buttons, images: document.images)
        }
    }

    @discardableResult
    public func put(_ button: DeckButton, image: Data? = nil) -> Bool {
        putBatch([(button, image)])
    }

    @discardableResult
    public func putBatch(_ updates: [(DeckButton, Data?)]) -> Bool {
        change {
            let ids = Set(updates.map { $0.0.id })
            let buttons = document.buttons.filter { !ids.contains($0.id) } + updates.map { $0.0 }
            var images = document.images
            for (button, image) in updates {
                if let image, let key = button.appearance.icon?.rawValue {
                    images[key] = image
                }
            }
            return try snapshot(buttons: buttons, images: images)
        }
    }

    @discardableResult
    public func move(_ id: ButtonID, to position: GridPosition) -> Bool {
        change {
            guard let source = document.buttons.first(where: { $0.id == id }) else {
                throw RepositoryFailure.notFound
            }
            let buttons = try document.buttons.map { button in
                if button.id == id {
                    return try button.moved(to: position)
                }
                if button.position == position {
                    return try button.moved(to: source.position)
                }
                return button
            }
            return try snapshot(buttons: buttons, images: document.images)
        }
    }

    public func nudge(_ button: DeckButton, row: Int, column: Int) {
        guard let position = try? GridPosition(row: button.position.row + row, column: button.position.column + column),
              document.deck.layout.contains(position) else { return }
        move(button.id, to: position)
    }

    public func duplicate(_ button: DeckButton) {
        change {
            guard let position = firstEmptyPosition() else { throw DeckDocumentError.invalidLayout }
            let copy = try Self.copy(button, to: document.deck.id, at: position)
            return try snapshot(buttons: document.buttons + [copy], images: document.images)
        }
    }

    public func delete(_ ids: Set<ButtonID>) {
        change {
            try snapshot(buttons: document.buttons.filter { !ids.contains($0.id) }, images: document.images)
        }
    }

    public func setEnabled(_ enabled: Bool) {
        updateSelection { button in
            try DeckButton(id: button.id, deckID: button.deckID, title: button.title, position: button.position,
                           appearance: button.appearance, isEnabled: enabled, bindings: button.bindings)
        }
    }

    public func setTint(_ tint: UInt32?) {
        updateSelection { button in
            let appearance = try ButtonAppearance(icon: button.appearance.icon, tint: tint)
            return try DeckButton(id: button.id, deckID: button.deckID, title: button.title, position: button.position,
                                  appearance: appearance, isEnabled: button.isEnabled, bindings: button.bindings)
        }
    }

    private func updateSelection(_ edit: (DeckButton) throws -> DeckButton) {
        change {
            let buttons = try document.buttons.map { button in
                try selected.contains(button.id) ? edit(button) : button
            }
            return try snapshot(buttons: buttons, images: document.images)
        }
    }

    public func undo() {
        guard let previous = undoHistory.popLast() else { return }
        redoHistory.append(document)
        setDocument(previous)
    }

    public func redo() {
        guard let next = redoHistory.popLast() else { return }
        undoHistory.append(document)
        setDocument(next)
    }

    public func finalized(now: Date) throws -> DeckDocument {
        let old = document.deck
        let deck = try Deck(id: old.id, profileID: old.profileID, name: old.name, layout: old.layout,
                            sortOrder: old.sortOrder, createdAt: old.createdAt, updatedAt: max(now, old.updatedAt))
        return try DeckDocument(deck: deck, buttons: document.buttons, images: document.images)
    }

    public static func cloned(_ source: DeckDocument, to profile: ProfileID, now: Date) throws -> DeckDocument {
        let deck = try Deck(id: DeckID(), profileID: profile, name: source.deck.name, layout: source.deck.layout,
                            createdAt: now, updatedAt: now)
        let buttons = try source.buttons.map { try copy($0, to: deck.id, at: $0.position) }
        return try DeckDocument(deck: deck, buttons: buttons, images: source.images)
    }

    private static func copy(_ button: DeckButton, to deck: DeckID, at position: GridPosition) throws -> DeckButton {
        let bindings = try button.bindings.map {
            try ActionBinding(id: ActionBindingID(), typeID: $0.typeID, trigger: $0.trigger,
                              configuration: $0.configuration, executionOrder: $0.executionOrder,
                              isEnabled: $0.isEnabled)
        }
        return try DeckButton(id: ButtonID(), deckID: deck, title: button.title, position: position,
                              appearance: button.appearance, isEnabled: button.isEnabled, bindings: bindings)
    }

    private func firstEmptyPosition() -> GridPosition? {
        let occupied = Set(document.buttons.map(\.position))
        let slots = try? (0 ..< document.deck.layout.rows).flatMap { row in
            try (0 ..< document.deck.layout.columns).map { try GridPosition(row: row, column: $0) }
        }
        return slots?.first { !occupied.contains($0) }
    }

    private func snapshot(buttons: [DeckButton], images: [String: Data]) throws -> DeckDocument {
        let references = DeckDocument.imageReferences(buttons)
        let usedImages = images.filter { references.contains($0.key) }
        return try DeckDocument(deck: document.deck, buttons: buttons, images: usedImages)
    }

    @discardableResult
    private func change(_ build: () throws -> DeckDocument) -> Bool {
        do {
            let next = try build()
            guard next != document else { return true }
            undoHistory.append(document)
            if undoHistory.count > 20 {
                undoHistory.removeFirst()
            }
            redoHistory.removeAll()
            setDocument(next)
            return true
        } catch {
            let message = "The change does not fit this deck. Move buttons to open cells or enlarge the grid."
            problem = deckEditorText(message)
            return false
        }
    }

    private func setDocument(_ value: DeckDocument) {
        document = value
        let ids = Set(value.buttons.map(\.id))
        selected.formIntersection(ids)
        problem = nil
        revision += 1
        onMutation?()
    }
}

private func deckEditorText(_ key: String) -> String {
    String(localized: String.LocalizationValue(key))
}
