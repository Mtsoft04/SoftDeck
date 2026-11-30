import SoftDeckModels
import SoftDeckNetworking
import SoftDeckStorage
import SwiftUI
import UniformTypeIdentifiers

enum StudioActionChoice: String, CaseIterable {
    case keep = "Keep configured actions"
    case none = "No action"
    case home = "Go to Deck Home"
    case back = "Go Back"
    case volumeUp = "Volume Up"
    case volumeDown = "Volume Down"
    case mute = "Mute"
    case unmute = "Unmute"
    case macro = "Saved Macro"
    case integration = "Saved Integration"
    case resource = "Approved Resource"

    func bindings(preserving existing: [ActionBinding]) throws -> [ActionBinding] {
        switch self {
        case .keep: existing
        case .none: []
        case .home: try [LocalNavigation.home.binding(order: 0)]
        case .back: try [LocalNavigation.back.binding(order: 0)]
        case .volumeUp: try audio(.volumeUp)
        case .volumeDown: try audio(.volumeDown)
        case .mute: try audio(.mute)
        case .unmute: try audio(.unmute)
        case .macro, .integration, .resource: throw DomainError.invalidBindings
        }
    }

    private func audio(_ audio: ControlAudioAction) throws -> [ActionBinding] {
        guard let type = ActionTypeID(rawValue: audio.bindingID) else { throw DomainError.invalidBindings }
        let binding = try ActionBinding(id: ActionBindingID(), typeID: type, trigger: .press, configuration: .init(),
                                        executionOrder: 0, isEnabled: true)
        return [binding]
    }
}

struct StudioInspector: View {
    let studio: StudioController
    let editor: DeckEditorModel
    let position: GridPosition
    let original: DeckButton?
    let agent: AgentState
    @State private var selectedResource: ResourceID?
    @State private var mode: ResourceLaunchMode = .open
    @State private var title = ""
    @State private var icon = ""
    @State private var color = ""
    @State private var enabled = true
    @State private var choice: StudioActionChoice = .keep
    @State private var macro: MacroID?
    @State private var integration: IntegrationID?
    @State private var macros: [MacroDefinition] = []
    @State private var integrations: [IntegrationDefinition] = []
    @State private var image: Data?
    @State private var picker = false
    @State private var problem: String?

    var body: some View {
        Form {
            Section(agentText("Button Properties")) {
                TextField(agentText("Button Title"), text: $title).accessibilityIdentifier("studio-tile-title")
                Toggle(agentText("Enabled"), isOn: $enabled)
                TextField(agentText("Symbol or asset"), text: $icon)
                TextField(agentText("Tint in hexadecimal"), text: $color)
                Button(agentText("Import Image")) { picker = true }
            }
            Section(agentText("Action Library")) {
                Picker(agentText("Action"), selection: $choice) {
                    ForEach(StudioActionChoice.allCases, id: \.self) { value in
                        Text(agentText(value.rawValue)).tag(value)
                    }
                }
                if choice == .macro {
                    macroChoice
                }
                if choice == .integration {
                    integrationChoice
                }
                if choice == .resource { resourceChoice }
                if let original {
                    ForEach(original.bindings, id: \.id) { item in
                        Text(verbatim: item.typeID.rawValue).font(.caption)
                    }
                }
            }
            Section {
                Button(agentText("Apply")) { apply() }.accessibilityIdentifier("studio-tile-apply")
                if let original {
                    Button(agentText("Delete"), role: .destructive) { editor.delete([original.id]) }
                }
            }
            if let problem = problem ?? editor.problem {
                Text(problem).foregroundStyle(.orange)
            }
        }
        .formStyle(.grouped)
        .task {
            title = original?.title ?? ""
            icon = original?.appearance.icon?.rawValue ?? ""
            color = original?.appearance.tint.map { String(format: "%06X", $0) } ?? ""
            enabled = original?.isEnabled ?? true
            macros = await (try? studio.store?.macros()) ?? []
            integrations = await (try? studio.store?.integrations()) ?? []
        }
        .fileImporter(isPresented: $picker, allowedContentTypes: [.image]) { result in
            Task {
                do {
                    image = try await StudioFileReader().image(result.get())
                    icon = "asset." + UUID().uuidString
                } catch { problem = agentText("Could not prepare this image.") }
            }
        }
    }

    private var macroChoice: some View {
        Picker(agentText("Macro"), selection: $macro) {
            Text(agentText("No action")).tag(MacroID?.none)
            ForEach(macros) { entry in Text(entry.name).tag(Optional(entry.id)) }
        }
    }

    private var integrationChoice: some View {
        Picker(agentText("Integration"), selection: $integration) {
            Text(agentText("No action")).tag(IntegrationID?.none)
            ForEach(integrations) { entry in Text(entry.name).tag(Optional(entry.id)) }
        }
    }

    private var resourceChoice: some View {
        let resources = agent.desktopResources.entries.filter { $0.agentID == agent.identity?.device.id }
        return Group {
            Picker(agentText("Resource"), selection: $selectedResource) {
                Text(agentText("No action")).tag(ResourceID?.none)
                ForEach(resources) { resource in Text(resource.name).tag(Optional(resource.id)) }
            }
            if let resource = resources.first(where: { $0.id == selectedResource }) {
                Picker(agentText("Launch mode"), selection: $mode) {
                    ForEach(resource.modes, id: \.self) { Text(agentText($0.rawValue.capitalized)).tag($0) }
                }
            }
        }
        .onChange(of: selectedResource) { _, selected in
            mode = .open
            if title.isEmpty, let resource = resources.first(where: { $0.id == selected }) { title = resource.name }
        }
    }

    private func bindings() throws -> [ActionBinding] {
        switch choice {
        case .resource:
            guard let resource = agent.desktopResources.entries.first(where: {
                $0.id == selectedResource && $0.agentID == agent.identity?.device.id
            }), resource.modes.contains(mode) else { throw DomainError.invalidBindings }
            let binding = try ResourceBinding(agentID: resource.agentID, resourceID: resource.id, mode: mode)
                .action()
            let alternatives = (original?.bindings ?? []).filter {
                guard let existing = ResourceBinding($0) else { return false }
                return existing.agentID != resource.agentID
            }
            return try [binding] + alternatives.enumerated().map { index, original in
                try ActionBinding(id: original.id, typeID: original.typeID, trigger: original.trigger,
                                  configuration: original.configuration, executionOrder: index + 1,
                                  isEnabled: original.isEnabled)
            }
        case .macro:
            guard let macro else { throw DomainError.invalidBindings }
            return try [macro.executionBinding(order: 0)]
        case .integration:
            guard let integration else { throw DomainError.invalidBindings }
            return try [integration.binding(order: 0)]
        default:
            return try choice.bindings(preserving: original?.bindings ?? [])
        }
    }

    private func apply() {
        do {
            var bindingIcon = try parsedIcon()
            var bindingImage = image
            if bindingIcon == nil, choice == .resource,
               let resource = agent.desktopResources.entries.first(where: { $0.id == selectedResource }) {
                (bindingIcon, bindingImage) = agent.desktopResources.asset(for: resource)
            }
            let appearance = try ButtonAppearance(icon: bindingIcon, tint: tint())
            let bindings = try bindings()
            let button = try DeckButton(id: original?.id ?? ButtonID(), deckID: editor.document.deck.id,
                                        title: title, position: position, appearance: appearance,
                                        isEnabled: enabled, bindings: bindings)
            if editor.put(button, image: bindingImage) {
                problem = nil
            }
        } catch { problem = agentText("Could not update this button.") }
    }

    private func parsedIcon() throws -> IconReference? {
        if icon.isEmpty {
            return nil
        }
        guard let parsed = IconReference(rawValue: icon) else { throw DomainError.invalidIcon }
        return parsed
    }

    private func tint() throws -> UInt32? {
        if color.isEmpty {
            return nil
        }
        guard color.utf8.count == 6, let result = UInt32(color, radix: 16) else {
            throw DomainError.invalidAppearance
        }
        return result
    }
}

struct StudioGridForm: View {
    let editor: DeckEditorModel
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var rows = 3
    @State private var columns = 4

    var body: some View {
        Form {
            TextField(agentText("Deck Name"), text: $name)
            Stepper(agentText("Rows: %lld", rows), value: $rows, in: 1 ... 32)
            Stepper(agentText("Columns: %lld", columns), value: $columns, in: 1 ... 32)
            if let message = editor.problem {
                Text(message).foregroundStyle(.orange)
            }
            HStack {
                Button(agentText("Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(agentText("Apply")) {
                    if editor.updateGrid(name: name, rows: rows, columns: columns) {
                        dismiss()
                    }
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .formStyle(.grouped).frame(width: 360)
        .onAppear {
            name = editor.document.deck.name
            rows = editor.document.deck.layout.rows
            columns = editor.document.deck.layout.columns
        }
    }
}
