import AppKit
import SoftDeckModels
import SoftDeckNetworking
import SoftDeckSecurity
import SoftDeckStorage
import SwiftUI
import UniformTypeIdentifiers

struct StudioAssets: View {
    let studio: StudioController
    @State private var images: [String: NSImage] = [:]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 14)], spacing: 14) {
                ForEach(images.keys.sorted(), id: \.self) { key in
                    if let preview = images[key] {
                        Image(nsImage: preview).resizable().scaledToFit().frame(height: 84)
                            .accessibilityLabel(agentText("Deck image"))
                    }
                }
            }
            .padding(22)
            if images.isEmpty {
                ContentUnavailableView(agentText("No Deck images"), systemImage: "photo")
            }
        }
        .task(id: studio.editor?.document.deck.id) {
            images = studio.editor?.document.images.compactMapValues(NSImage.init(data:)) ?? [:]
        }
    }
}

struct StudioHistory: View {
    let studio: StudioController

    var body: some View {
        List(studio.history) { entry in
            VStack(alignment: .leading, spacing: 5) {
                Text(agentText("Revision %lld", entry.sequence)).font(.headline)
                Text(entry.date.formatted())
                let diff = entry.difference
                Text(agentText("%lld added · %lld removed · %lld changed · %lld moved",
                               diff.added, diff.removed, diff.modified, diff.moved))
                    .font(.caption)
                if diff.assetsChanged {
                    Text(agentText("Assets changed")).font(.caption)
                }
            }
        }
        .overlay {
            if studio.history.isEmpty {
                ContentUnavailableView(agentText("No saved revisions"), systemImage: "clock")
            }
        }
    }
}

struct StudioDevices: View {
    let studio: StudioController
    let agent: AgentState

    var body: some View {
        Form {
            Section(agentText("Share Saved Deck")) {
                Button(agentText("Publish Selected Deck")) { Task { await studio.publish() } }
                    .disabled(studio.editor == nil)
                if let name = studio.publicationName, let revision = studio.publication?.revision {
                    LabeledContent(name, value: agentText("Revision %lld", revision))
                    Button(agentText("Stop Sharing"), action: studio.stopSharing)
                }
            }
            Section(agentText("Connected devices")) {
                ForEach(agent.control.sessions) { entry in
                    LabeledContent(entry.deviceName, value: agentText("Connected"))
                    Toggle(agentText("Allow this session to download the published Deck"), isOn: Binding(
                        get: { studio.grants.contains(entry.id) },
                        set: { studio.grant($0, to: entry.id, active: Set(agent.control.sessions.map(\.id))) }
                    ))
                    .disabled(studio.publication == nil)
                }
                if agent.control.sessions.isEmpty {
                    Text(agentText("No connected devices")).foregroundStyle(.secondary)
                }
            }
            Section(agentText("Trusted devices")) {
                ForEach(agent.pairing.devices) { peer in
                    Text(peer.name)
                }
            }
        }
        .formStyle(.grouped)
        .task { await agent.pairing.refresh() }
    }
}

struct StudioPlugins: View {
    let studio: StudioController
    @State private var entries: [PluginInstallation] = []
    @State private var importing = false
    @State private var inspected: PluginRelease?
    @State private var issue: String?

    var body: some View {
        Form {
            Section(agentText("Installed Plugins")) {
                ForEach(entries) { item in
                    LabeledContent(item.release.manifest.name, value: item.release.manifest.version.description)
                }
                if entries.isEmpty {
                    Text(agentText("No plugins in this workspace"))
                }
                Button(agentText("Validate Plugin Package")) { importing = true }
            }
            if let inspected {
                Section(agentText("Package Review")) {
                    LabeledContent(inspected.manifest.name, value: inspected.manifest.version.description)
                    Text(verbatim: inspected.manifest.id.rawValue)
                    if let fingerprint = inspected.fingerprint {
                        Text(verbatim: fingerprint).textSelection(.enabled)
                    }
                    ForEach(inspected.manifest.actions) { item in
                        LabeledContent(item.name, value: item.operation.permission.rawValue)
                    }
                }
            }
            if let issue {
                Text(issue).foregroundStyle(.orange)
            }
        }
        .formStyle(.grouped)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.studioPlugin]) { result in
            Task {
                do {
                    inspected = try await StudioPluginReader().read(result.get())
                    issue = nil
                } catch {
                    inspected = nil
                    issue = agentText("Could not validate this Plugin package.")
                }
            }
        }
        .task { entries = await (try? studio.store?.installedPlugins()) ?? [] }
    }
}

private extension UTType {
    static let studioPlugin = UTType(importedAs: "com.softmanh.softdeck.plugin", conformingTo: .json)
}

private actor StudioPluginReader {
    func read(_ url: URL) throws -> PluginRelease {
        let access = url.startAccessingSecurityScopedResource()
        defer {
            if access {
                url.stopAccessingSecurityScopedResource()
            }
        }
        let data = try EditorFiles.read(url, limit: PluginPackageVerifier.maximumBytes)
        return try PluginPackageVerifier.inspect(data, allowUnsigned: false)
    }
}
