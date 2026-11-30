import AppKit
import SoftDeckModels
import SoftDeckNetworking
import SoftDeckStorage
import SwiftUI

struct StudioDeckPane: View {
    let studio: StudioController
    let editor: DeckEditorModel
    let agent: AgentState
    @State private var focused: GridPosition?
    @State private var device = StudioPreviewDevice.phone
    @State private var zoom = 1.0
    @State private var gridOpen = false

    var body: some View {
        VStack(spacing: 0) {
            controls
            recovery
            if editor.preview {
                StudioDevicePreview(editor: editor, device: device)
            } else {
                HSplitView {
                    StudioCanvas(editor: editor, agent: agent, focused: $focused, size: 86 * zoom)
                        .frame(minWidth: 280)
                    VStack(spacing: 0) {
                        inspector
                        DisclosureGroup(agentText("Resource Library")) {
                            ScrollView {
                                LazyVStack(alignment: .leading) {
                                    ForEach(agent.desktopResources.entries.filter { $0.agentID == agent.identity?.device.id }) { item in
                                        Label(item.name, systemImage: item.icon)
                                            .draggable("softdeck-resource:" + item.id.rawValue.uuidString)
                                    }
                                }
                            }
                            .frame(maxHeight: 150)
                        }
                        .padding(10)
                    }
                    .frame(minWidth: 220, idealWidth: 270, maxWidth: 320)
                }
                .disabled(studio.recovered != nil || studio.status == .conflict)
            }
        }
        .sheet(isPresented: $gridOpen) { StudioGridForm(editor: editor) }
    }

    private var controls: some View {
        HStack {
            Text(editor.document.deck.name).font(.title3).lineLimit(1)
            Spacer()
            if editor.preview {
                Picker(agentText("Device"), selection: $device) {
                    ForEach(StudioPreviewDevice.allCases, id: \.self) { mode in
                        Text(agentText(mode.rawValue)).tag(mode)
                    }
                }
            } else {
                editingTools
            }
            Button(editor.preview ? agentText("Exit Preview") : agentText("Preview")) {
                editor.togglePreview()
                focused = nil
            }
            .accessibilityIdentifier("studio-preview")
        }
        .padding(12)
        .background(.thinMaterial)
    }

    private var editingTools: some View {
        Group {
            Slider(value: $zoom, in: 0.65 ... 1.6) { Text(agentText("Zoom")) }
                .frame(maxWidth: 105)
            Button(agentText("Grid")) { gridOpen = true }
            Button(agentText("Select Multiple")) { editor.toggleSelection() }
                .accessibilityAddTraits(editor.multiple ? .isSelected : [])
            Button { editor.undo() } label: { Image(systemName: "arrow.uturn.backward") }
                .help(agentText("Undo")).accessibilityLabel(agentText("Undo"))
                .keyboardShortcut("z", modifiers: .command).disabled(editor.undoHistory.isEmpty)
            Button { editor.redo() } label: { Image(systemName: "arrow.uturn.forward") }
                .help(agentText("Redo")).accessibilityLabel(agentText("Redo"))
                .keyboardShortcut("z", modifiers: [.command, .shift]).disabled(editor.redoHistory.isEmpty)
            Button(agentText("Save")) { Task { await studio.save() } }
                .keyboardShortcut("s", modifiers: .command).accessibilityIdentifier("studio-save")
        }
        .disabled(studio.recovered != nil || studio.status == .conflict)
    }

    private var recovery: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(agentText("studio.save.\(studio.status.rawValue)"))
                .font(.caption).foregroundStyle(.secondary).accessibilityIdentifier("studio-save-status")
            if studio.recovered != nil {
                HStack {
                    Text(agentText("A recovery draft is available."))
                    Button(agentText("Recover Draft"), action: studio.recover)
                    Button(agentText("Discard Draft")) { Task { await studio.discardRecovery() } }
                }
            } else if studio.status == .conflict {
                HStack {
                    Button(agentText("Reload Saved Version")) { Task { await studio.reloadSaved() } }
                    Button(agentText("Save as Copy")) { Task { await studio.resolveWithCopy() } }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12).padding(.vertical, 8)
    }

    @ViewBuilder
    private var inspector: some View {
        if editor.multiple {
            Form {
                Text(agentText("%lld selected", editor.selected.count))
                Button(agentText("Enable Selected")) { editor.setEnabled(true) }.disabled(editor.selected.isEmpty)
                Button(agentText("Disable Selected")) { editor.setEnabled(false) }.disabled(editor.selected.isEmpty)
                Button(agentText("Delete Selected"), role: .destructive) { editor.delete(editor.selected) }
                    .disabled(editor.selected.isEmpty)
            }
            .formStyle(.grouped)
        } else if let focused {
            let button = editor.document.buttons.first { $0.position == focused }
            StudioInspector(studio: studio, editor: editor, position: focused, original: button, agent: agent)
                .id(StudioInspectorID(position: focused, button: button?.id, revision: editor.revision))
        } else {
            ContentUnavailableView(agentText("Select a cell"), systemImage: "square.dashed")
        }
    }
}

private struct StudioInspectorID: Hashable {
    let position: GridPosition
    let button: ButtonID?
    let revision: Int
}

struct StudioCanvas: View {
    let editor: DeckEditorModel
    let agent: AgentState

    private struct ResourceDrop {
        let urls: [URL]
        let resource: DesktopResource?
        let position: GridPosition
        let replaces: ButtonID?
    }

    @State private var resourceDrop: ResourceDrop?
    @State private var dropProblem: String?
    @Binding var focused: GridPosition?
    let size: CGFloat
    @State private var thumbnails: [String: NSImage] = [:]

    var body: some View {
        ScrollView([.horizontal, .vertical]) {
            StudioGrid(document: editor.document, size: size) { position, button in
                cell(position, button)
            }
            .padding(24)
        }
        .background(.quaternary.opacity(0.35))
        .onChange(of: editor.document.images, initial: true) { _, data in
            thumbnails = data.compactMapValues(NSImage.init(data:))
        }
        .accessibilityIdentifier("studio-canvas")
        .confirmationDialog(agentText("Replace the binding in this slot?"), isPresented: Binding(
            get: { resourceDrop != nil }, set: { if !$0 { resourceDrop = nil } }
        ), presenting: resourceDrop) { drop in
            Button(agentText("Replace")) { applyDrop(drop) }
        }
        .alert(agentText("Could not assign resources"), isPresented: Binding(
            get: { dropProblem != nil }, set: { if !$0 { dropProblem = nil } }
        )) { Button(agentText("OK"), role: .cancel) {} } message: { Text(dropProblem ?? "") }
    }

    private func cell(_ position: GridPosition, _ button: DeckButton?) -> some View {
        let selected = button.map { editor.selected.contains($0.id) } ?? false
        let label = button?.title ?? agentText("Empty slot")
        return Button {
            focused = position
            if let button {
                editor.select(button.id)
            }
        } label: {
            StudioCell(button: button, image: thumbnail(button), size: size, selected: selected || focused == position)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier("studio-cell-\(position.row)-\(position.column)")
        .modifier(StudioDragToken(token: button.map { token($0.id) }))
        .dropDestination(for: String.self) { items, _ in
            guard items.count == 1, let value = items.first else { return false }
            let resourcePrefix = "softdeck-resource:"
            if value.hasPrefix(resourcePrefix),
               let id = UUID(uuidString: String(value.dropFirst(resourcePrefix.count))),
               let resource = agent.desktopResources.entries.first(where: {
                   $0.id == ResourceID(id) && $0.agentID == agent.identity?.device.id
               }) {
                acceptDrop(ResourceDrop(urls: [], resource: resource, position: position, replaces: button?.id))
                return true
            }
            let prefix = editor.sessionID.uuidString + ":"
            guard value.hasPrefix(prefix), let id = UUID(uuidString: String(value.dropFirst(prefix.count))) else {
                return false
            }
            let result = editor.move(ButtonID(id), to: position)
            if result {
                focused = position
            }
            return result
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard !urls.isEmpty, urls.count <= 32 else { return false }
            acceptDrop(ResourceDrop(urls: urls, resource: nil, position: position, replaces: button?.id))
            return true
        }
        .contextMenu { actions(position, button) }
    }

    private func acceptDrop(_ drop: ResourceDrop) {
        if drop.replaces == nil { applyDrop(drop) } else { resourceDrop = drop }
    }

    private func applyDrop(_ drop: ResourceDrop) {
        let registry = agent.desktopResources
        let before = Set(registry.entries.map(\.id))
        do {
            guard let owner = agent.identity?.device.id,
                  editor.document.buttons.first(where: { $0.position == drop.position })?.id == drop.replaces
            else { throw ControlFailure.resourceChanged }
            let selected = try drop.resource.map { [$0] } ?? registry.register(drop.urls, owner: owner)
            try registry.assign(selected, startingAt: drop.position, replacing: drop.replaces != nil, editor: editor)
            focused = drop.position
        } catch {
            let created = Set(registry.entries.map(\.id)).subtracting(before)
            if !created.isEmpty { try? registry.remove(created) }
            dropProblem = agentText((error as? ControlFailure)?.rawValue ?? "Check the resource types and available slots.")
        }
    }

    @ViewBuilder
    private func actions(_ position: GridPosition, _ button: DeckButton?) -> some View {
        if let button {
            Button(agentText("Copy")) { editor.copy(button) }
            Button(agentText("Duplicate")) { editor.duplicate(button) }
            Button(agentText("Delete"), role: .destructive) { editor.delete([button.id]) }
        } else {
            Button(agentText("Paste")) { editor.paste(at: position) }.disabled(editor.copied == nil)
        }
    }

    private func token(_ id: ButtonID) -> String {
        editor.sessionID.uuidString + ":" + id.rawValue.uuidString
    }

    private func thumbnail(_ button: DeckButton?) -> NSImage? {
        button?.appearance.icon.flatMap { thumbnails[$0.rawValue] }
    }
}

private struct StudioDragToken: ViewModifier {
    let token: String?

    func body(content: Content) -> some View {
        if let token {
            content.draggable(token)
        } else {
            content
        }
    }
}

struct StudioGrid<Cell: View>: View {
    let document: DeckDocument
    let size: CGFloat
    var spacing: CGFloat = 8
    @ViewBuilder let cell: (GridPosition, DeckButton?) -> Cell

    var body: some View {
        let layout = document.deck.layout
        let slots = Dictionary(uniqueKeysWithValues: document.buttons.map { ($0.position, $0) })
        let columns = Array(repeating: GridItem(.fixed(size), spacing: spacing), count: layout.columns)
        LazyVGrid(columns: columns, spacing: spacing) {
            ForEach(0 ..< (layout.rows * layout.columns), id: \.self) { index in
                if let position = try? GridPosition(row: index / layout.columns, column: index % layout.columns) {
                    cell(position, slots[position])
                }
            }
        }
    }
}

struct StudioCell: View {
    let button: DeckButton?
    let image: NSImage?
    let size: CGFloat
    let selected: Bool

    var body: some View {
        VStack(spacing: 5) {
            if let image {
                Image(nsImage: image).resizable().scaledToFit().frame(width: size * 0.42, height: size * 0.42)
                    .accessibilityHidden(true)
            } else {
                let icon = button?.appearance.icon?.rawValue ?? (button == nil ? "plus" : "bolt")
                Image(systemName: icon).font(.system(size: min(22, size * 0.26))).accessibilityHidden(true)
            }
            if let button, size >= 36 {
                Text(button.title).font(.caption).lineLimit(2)
            }
        }
        .frame(width: size, height: size)
        .background(tint, in: RoundedRectangle(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10).strokeBorder(selected ? Color.accentColor : .secondary.opacity(0.18),
                                                            lineWidth: selected ? 2 : 1)
        }
        .opacity(button?.isEnabled == false ? 0.48 : 1)
    }

    private var tint: Color {
        guard let color = button?.appearance.tint else { return .secondary.opacity(0.11) }
        return Color(red: Double((color >> 16) & 255) / 255, green: Double((color >> 8) & 255) / 255,
                     blue: Double(color & 255) / 255).opacity(0.45)
    }
}

enum StudioPreviewDevice: String, CaseIterable {
    case phone = "iPhone"
    case tablet = "iPad"

    var width: CGFloat {
        self == .phone ? 326 : 555
    }

    var height: CGFloat {
        self == .phone ? 590 : 430
    }
}

struct StudioDevicePreview: View {
    let editor: DeckEditorModel
    let device: StudioPreviewDevice
    @State private var thumbnails: [String: NSImage] = [:]

    var body: some View {
        ScrollView([.horizontal, .vertical]) {
            VStack(alignment: .leading, spacing: 14) {
                Text(agentText("Preview · Actions inactive")).font(.caption).foregroundStyle(.secondary)
                Text(editor.document.deck.name).font(.title2)
                let count = CGFloat(editor.document.deck.layout.columns)
                let available = device.width - 40
                let spacing = min(8, available / (count * 4))
                let size = min(100, (available - (count - 1) * spacing) / count)
                StudioGrid(document: editor.document, size: size, spacing: spacing) { _, button in
                    let image = button?.appearance.icon.flatMap { thumbnails[$0.rawValue] }
                    StudioCell(button: button, image: image, size: size, selected: false)
                        .accessibilityLabel(button?.title ?? agentText("Empty slot"))
                }
                Spacer(minLength: 0)
            }
            .padding(20).frame(width: device.width).frame(minHeight: device.height, alignment: .topLeading)
            .background(.background, in: RoundedRectangle(cornerRadius: 22))
            .overlay { RoundedRectangle(cornerRadius: 22).strokeBorder(.secondary.opacity(0.35), lineWidth: 2) }
            .padding(24)
        }
        .onChange(of: editor.document.images, initial: true) { _, data in
            thumbnails = data.compactMapValues(NSImage.init(data:))
        }
        .accessibilityIdentifier("studio-device-preview")
    }
}
