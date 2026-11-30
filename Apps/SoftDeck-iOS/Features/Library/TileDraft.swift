import Foundation
import SoftDeckCore
import SoftDeckModels
import SoftDeckNetworking

struct TileDraft: Identifiable {
    let id = UUID()
    let deckID: DeckID
    let position: GridPosition
    let original: DeckButton?
    var title: String
    var tint: UInt32?
    var audio: ControlAudioAction?
    var resources: [ResourceBinding]
    var navigationAction: LocalNavigation?
    var macro: MacroID?
    var integration: IntegrationID?
    var plugin: PluginActionReference?
    var icon: IconReference?
    var enabled: Bool

    init(deckID: DeckID, position: GridPosition, button: DeckButton?) {
        self.deckID = deckID
        self.position = position
        original = button
        title = button?.title ?? ""
        tint = button?.appearance.tint
        icon = button?.appearance.icon
        enabled = button?.isEnabled ?? true
        audio = button?.bindings.lazy.compactMap(\.configuredAudio).first
        resources = button?.bindings.filter { $0.isEnabled && $0.trigger == .press }
            .compactMap(ResourceBinding.init) ?? []
        navigationAction = button?.bindings.lazy.compactMap(LocalNavigation.init(binding:)).first
        macro = button?.bindings.lazy.compactMap(MacroID.init(binding:)).first
        integration = button?.bindings.lazy.compactMap(IntegrationID.init(binding:)).first
        plugin = button?.bindings.lazy.compactMap(PluginActionReference.init(binding:)).first
    }

    func input() throws -> DeckButtonInput {
        let appearance = try ButtonAppearance(icon: icon, tint: tint)
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, title.utf8.count <= 120 else { throw DomainError.invalidName }
        return try DeckButtonInput(
            title: title, position: position, appearance: appearance, isEnabled: enabled,
            bindings: updatedBindings()
        )
    }

    private func updatedBindings() throws -> [ActionBinding] {
        var bindings = (original?.bindings ?? []).filter { binding in
            let type = binding.typeID.rawValue
            return binding.typeID != ResourceBinding.actionType && ControlAudioAction(bindingID: type) == nil && LocalNavigation(binding: binding) == nil
                && type != "softdeck.macro.execute" && type != IntegrationID.bindingType && !type.hasPrefix("plugin.")
        }
        if !resources.isEmpty {
            for resource in resources {
                let used = Set(bindings.map(\.executionOrder))
                guard let order = (0 ... 1023).first(where: { !used.contains($0) }) else {
                    throw DomainError.invalidBindings
                }
                bindings.append(try resource.action(order: order))
            }
            return bindings
        }
        let used = Set(bindings.map(\.executionOrder))
        if plugin != nil || integration != nil || macro != nil || navigationAction != nil {
            guard let order = (0 ... 1023).first(where: { !used.contains($0) }) else {
                throw DomainError.invalidBindings
            }
            if let binding = try configurableBinding(order: order) {
                bindings.append(binding)
            }
            return bindings
        }
        guard let audio else { return bindings }
        if let existing = original?.bindings.first(where: { $0.configuredAudio == audio }) {
            bindings.append(existing)
            return bindings
        }
        let existingOrders = Set(bindings.map(\.executionOrder))
        guard let type = ActionTypeID(rawValue: audio.bindingID),
              let order = (0 ... 1023).first(where: { !existingOrders.contains($0) })
        else { throw DomainError.invalidBindings }
        try bindings.append(ActionBinding(
            id: ActionBindingID(), typeID: type, trigger: .press, configuration: ActionConfiguration(),
            executionOrder: order, isEnabled: true
        ))
        return bindings
    }

    private func configurableBinding(order: Int) throws -> ActionBinding? {
        if let plugin {
            return try plugin.binding(order: order)
        }
        if let integration {
            return try integration.binding(order: order)
        }
        if let macro {
            return try macro.executionBinding(order: order)
        }
        return try navigationAction?.binding(order: order)
    }
}
