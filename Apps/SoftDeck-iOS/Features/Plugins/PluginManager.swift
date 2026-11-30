import SoftDeckModels
import SoftDeckSecurity
import SoftDeckStorage
import SwiftUI
import UniformTypeIdentifiers

struct PluginManager: View {
    let model: LibraryModel
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var category: PluginCategory?
    @State private var selected: PluginInstallation?
    @State private var preview: PluginRelease?
    @State private var importing = false
    @State private var publisherSettings = false
    @State private var exporting = false
    @State private var document: PluginFile?

    private var plugins: PluginController {
        model.plugins
    }

    var body: some View {
        NavigationStack {
            List {
                categoryFilter
                installed
                catalog
                events
                if let error = plugins.problem {
                    Text(pluginError(error)).foregroundStyle(.red)
                }
            }
            .navigationTitle(localized("Plugins"))
            .searchable(text: $query)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button(localized("Done")) { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) { commands }
            }
            .sheet(item: $selected) { item in
                PluginDetail(initial: item, model: model)
            }
            .sheet(isPresented: previewOpen) {
                if let preview {
                    confirmation(preview)
                }
            }
            .sheet(isPresented: $publisherSettings) { PluginPublishers(plugins: plugins) }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.softDeckPlugin]) { result in
                Task { await read(result) }
            }
            .fileExporter(isPresented: $exporting, document: document, contentType: .softDeckPlugin) { result in
                if case .failure = result {
                    plugins.problem = .invalidPackage
                }
            }
        }
        .task { await plugins.reload() }
    }

    private var categoryFilter: some View {
        Picker(localized("Category"), selection: $category) {
            Text(localized("All Plugins")).tag(PluginCategory?.none)
            ForEach(PluginCategory.allCases, id: \.self) { category in
                Text(localized("plugin.category.\(category.rawValue)")).tag(Optional(category))
            }
        }
    }

    private var commands: some View {
        Menu {
            Button(localized("Import Plugin")) { importing = true }
                .accessibilityIdentifier("plugin-import")
            Button(localized("Trusted Publishers")) { publisherSettings = true }
            Button(localized("Export Plugin Example")) { exportExample() }
        } label: {
            Label(localized("More"), systemImage: "ellipsis.circle")
        }
    }

    private var installed: some View {
        Section(localized("Installed Plugins")) {
            ForEach(plugins.installed.filter { matches($0.release.manifest) }) { item in
                Button { selected = item } label: {
                    VStack(alignment: .leading) {
                        Text(verbatim: item.release.manifest.name)
                        Text(item.enabled ? localized("Enabled") : localized("Disabled")).font(.caption)
                    }
                }
                .accessibilityIdentifier("plugin-installed-\(item.id.rawValue)")
                .contextMenu {
                    if let bytes = item.release.package {
                        Button(localized("Export Package")) {
                            document = PluginFile(bytes: bytes)
                            exporting = true
                        }
                    }
                }
            }
        }
    }

    private var catalog: some View {
        Section(localized("Built-in Catalog")) {
            ForEach(plugins.catalog.filter { release in
                matches(release.manifest) && !plugins.installed.contains { $0.id == release.manifest.id }
            }, id: \.manifest.id) { release in
                Button {
                    preview = release
                } label: {
                    Text(localized(release.manifest.name))
                }
                .accessibilityIdentifier("plugin-catalog-\(release.manifest.id.rawValue)")
            }
        }
    }

    private var events: some View {
        Section(localized("Execution History")) {
            ForEach(plugins.history.prefix(15)) { run in
                LabeledContent {
                    Text(localized("plugin.run.\(run.status.rawValue)")).font(.caption)
                } label: {
                    Text(verbatim: "\(run.plugin.rawValue) · \(run.action)")
                    Text(run.createdAt.formatted())
                }
            }
        }
    }

    private var previewOpen: Binding<Bool> {
        Binding(get: { preview != nil }, set: {
            if !$0 {
                preview = nil
            }
        })
    }

    private func confirmation(_ item: PluginRelease) -> some View {
        NavigationStack {
            Form {
                PluginMetadata(release: item, plugins: plugins)
                Text(localized("A new plugin is installed disabled."))
                if let error = plugins.problem {
                    Text(pluginError(error)).foregroundStyle(.red)
                }
            }
            .navigationTitle(localized("Review Plugin"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(localized("Cancel")) { preview = nil } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(localized("Install")) { Task { await install(item) } }
                        .accessibilityIdentifier("plugin-confirm-install")
                }
            }
        }
    }

    private func matches(_ manifest: PluginManifest) -> Bool {
        (category == nil || manifest.category == category)
            && (query.isEmpty || manifest.name.localizedCaseInsensitiveContains(query)
                || manifest.id.rawValue.localizedCaseInsensitiveContains(query))
    }

    private func install(_ item: PluginRelease) async {
        do {
            try await plugins.install(item)
            preview = nil
        } catch {
            plugins.problem = error as? PluginFailure ?? .invalidPackage
        }
    }

    private func read(_ result: Result<URL, any Error>) async {
        do {
            plugins.problem = nil
            let allowUnsigned = plugins.unsigned && PluginController.localDeveloperAllowed
            preview = try await PluginFileReader().read(result.get(), allowUnsigned: allowUnsigned)
        } catch {
            plugins.problem = error as? PluginFailure ?? .invalidPackage
        }
    }

    private func exportExample() {
        do {
            let key = try PluginKey("com.example.softdeck-note")
            let version = try PluginVersion("1.0.0")
            let manifest = try PluginManifest(
                id: key, version: version, name: "Example Note", summary: "Display a message.",
                publisher: "Example", category: .productivity, minimumHost: PluginVersion("0.0.0"),
                platforms: [.iOS], permissions: [.display],
                actions: [
                    .init(id: "show", name: "Show note", operation: .showMessage, message: "Hello from SoftDeck."),
                ]
            )
            document = try PluginFile(bytes: PluginPackageVerifier.build(manifest))
            exporting = true
        } catch {
            plugins.problem = .invalidPackage
        }
    }
}

struct PluginMetadata: View {
    let release: PluginRelease
    let plugins: PluginController

    var body: some View {
        Section {
            LabeledContent(localized("Name"), value: release.manifest.name)
            LabeledContent(localized("Version"), value: release.manifest.version.description)
            LabeledContent(localized("Publisher"), value: release.manifest.publisher)
            LabeledContent(localized("Source"), value: localized("plugin.source.\(release.source.rawValue)"))
            Text(verbatim: release.manifest.id.rawValue)
            Text(verbatim: release.manifest.summary)
            if let fingerprint = release.fingerprint {
                let publisher = plugins.publishers.first { $0.id == fingerprint }
                Text(verbatim: fingerprint).monospaced().textSelection(.enabled)
                if publisher?.revoked == true {
                    Text(localized("Publisher revoked"))
                } else if let publisher {
                    Text(verbatim: publisher.name)
                } else {
                    Text(localized("Publisher is untrusted"))
                }
            }
            ForEach(release.manifest.dependencies, id: \.id) { dependency in
                Text(verbatim: "\(dependency.id.rawValue) ≥ \(dependency.minimumVersion)")
            }
        }
        Section(localized("Plugin Actions")) {
            ForEach(release.manifest.actions) { action in
                let permission = action.operation.permission.rawValue
                LabeledContent(action.name, value: localized("plugin.permission.\(permission)"))
            }
        }
    }
}

extension UTType {
    static let softDeckPlugin = UTType(exportedAs: "com.softmanh.softdeck.plugin", conformingTo: .json)
}

struct PluginFile: FileDocument {
    static let readableContentTypes: [UTType] = [.softDeckPlugin]
    let bytes: Data

    init(bytes: Data) {
        self.bytes = bytes
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents,
              data.count <= PluginPackageVerifier.maximumBytes
        else {
            throw PluginFailure.oversized
        }
        bytes = data
    }

    func fileWrapper(configuration _: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: bytes)
    }
}

private actor PluginFileReader {
    func read(_ url: URL, allowUnsigned: Bool) throws -> PluginRelease {
        let access = url.startAccessingSecurityScopedResource()
        defer {
            if access {
                url.stopAccessingSecurityScopedResource()
            }
        }
        let data = try EditorFiles.read(url, limit: PluginPackageVerifier.maximumBytes)
        return try PluginPackageVerifier.inspect(data, allowUnsigned: allowUnsigned)
    }
}

func pluginError(_ error: PluginFailure) -> String {
    switch error {
    case .untrustedPublisher: localized("Approve this publisher key before installing.")
    case .revokedPublisher: localized("This publisher key was revoked.")
    case .invalidSignature: localized("The plugin signature could not be verified.")
    case .permissionDenied: localized("Grant the required plugin permission first.")
    case .incompatible: localized("This plugin is incompatible with this host.")
    case .missingConfiguration: localized("Select and approve the required configuration.")
    case .missingDependency, .dependencyCycle: localized("Check the plugin dependencies.")
    case .unsignedDisabled: localized("Unsigned plugin installation is disabled.")
    case .unavailable: localized("Plugin action unavailable")
    default: localized("The plugin operation could not be completed.")
    }
}
