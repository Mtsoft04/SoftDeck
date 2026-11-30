import SoftDeckModels
import SoftDeckSecurity
import SwiftUI

struct PluginDetail: View {
    let initial: PluginInstallation
    let model: LibraryModel
    @Environment(\.dismiss) private var dismiss
    @State private var enabled: Bool
    @State private var grants: Set<PluginPermission>
    @State private var integration: IntegrationID?
    @State private var issue: PluginFailure?
    @State private var showReview = false
    @State private var showUninstall = false

    init(initial: PluginInstallation, model: LibraryModel) {
        self.initial = initial
        self.model = model
        _enabled = State(initialValue: initial.enabled)
        _grants = State(initialValue: Set(initial.grants))
        _integration = State(initialValue: initial.integration)
    }

    private var plugin: PluginInstallation {
        model.plugins.installed.first { $0.id == initial.id } ?? initial
    }

    var body: some View {
        NavigationStack {
            Form {
                PluginMetadata(release: plugin.release, plugins: model.plugins)
                configuration
                runtime
                if let issue {
                    Text(pluginError(issue)).foregroundStyle(.red)
                }
                maintenance
            }
            .navigationTitle(localized("Plugin Details"))
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button(localized("Done")) { dismiss() } }
            }
            .sheet(isPresented: $showReview, onDismiss: model.plugins.completedReview) {
                IntegrationRunSheet(controller: model.integrations)
            }
            .confirmationDialog(localized("Uninstall this plugin?"), isPresented: $showUninstall) {
                Button(localized("Uninstall"), role: .destructive) { Task { await uninstall() } }
            }
        }
    }

    private var configuration: some View {
        Section(localized("Plugin Permissions")) {
            Toggle(localized("Enabled"), isOn: $enabled).accessibilityIdentifier("plugin-enabled")
            ForEach(plugin.release.manifest.permissions, id: \.self) { permission in
                Toggle(localized("plugin.permission.\(permission.rawValue)"), isOn: grant(permission))
                    .accessibilityIdentifier("plugin-grant-\(permission.rawValue)")
            }
            let operations = plugin.release.manifest.actions.map(\.operation)
            if operations.contains(where: \.hasIntegration) {
                Picker(localized("Integration"), selection: $integration) {
                    Text(localized("None")).tag(IntegrationID?.none)
                    ForEach(model.integrations.definitions.filter { item in
                        item.enabled && operations.contains(item.kind.isAI ? .reviewAI : .reviewHTTP)
                    }) { item in
                        Text(verbatim: item.name).tag(Optional(item.id))
                    }
                }
            }
            Button(localized("Save Plugin Permissions")) { Task { await save() } }
                .accessibilityIdentifier("plugin-save-grants")
        }
    }

    private var runtime: some View {
        Section(localized("Try Plugin Action")) {
            ForEach(model.plugins.choices.filter { $0.reference.plugin == plugin.id }) { item in
                Button(item.title) {
                    Task {
                        let result = await model.plugins.runFromDeck(item.reference, library: model)
                        showReview = result == .reviewRequired
                    }
                }
                .accessibilityIdentifier("plugin-run-\(item.reference.action)")
            }
            if let message = model.plugins.message {
                Text(verbatim: message).accessibilityIdentifier("plugin-result")
            }
            if let problem = model.plugins.problem {
                Text(pluginError(problem)).foregroundStyle(.red)
            }
        }
    }

    private var maintenance: some View {
        Section {
            if plugin.enabled {
                Button(localized("Revoke Plugin Permissions"), role: .destructive) { Task { await revoke() } }
                    .accessibilityIdentifier("plugin-revoke-permissions")
            }
            if plugin.previous?.source == .signed {
                Button(localized("Roll Back Plugin")) { Task { await rollback() } }
            }
            Button(localized("Uninstall"), role: .destructive) { showUninstall = true }
        }
    }

    private func grant(_ permission: PluginPermission) -> Binding<Bool> {
        Binding(get: { grants.contains(permission) }, set: { value in
            if value {
                grants.insert(permission)
            } else {
                grants.remove(permission)
            }
        })
    }

    private func save() async {
        do {
            try await model.plugins.configure(plugin, grants: grants, integration: integration, enable: enabled)
            issue = nil
        } catch {
            issue = error as? PluginFailure ?? .unavailable
        }
    }

    private func revoke() async {
        do {
            try await model.plugins.disable(plugin.id)
            grants = []
            enabled = false
            issue = nil
        } catch { issue = error as? PluginFailure ?? .unavailable }
    }

    private func uninstall() async {
        do {
            try await model.plugins.uninstall(plugin.id)
            dismiss()
        } catch { issue = error as? PluginFailure ?? .unavailable }
    }

    private func rollback() async {
        do {
            try await model.plugins.rollback(plugin)
            grants = []
            enabled = false
            issue = nil
        } catch { issue = error as? PluginFailure ?? .unavailable }
    }
}

struct PluginPublishers: View {
    let plugins: PluginController
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var key = ""
    @State private var approve = false
    @State private var revoke: PluginPublisher?
    @State private var issue: PluginFailure?

    var body: some View {
        NavigationStack {
            Form {
                Section(localized("Trusted Publishers")) {
                    ForEach(plugins.publishers) { publisher in
                        Text(verbatim: publisher.name)
                        Text(verbatim: publisher.id).monospaced().textSelection(.enabled)
                        if publisher.revoked {
                            Text(localized("Publisher revoked"))
                        } else {
                            Button(localized("Revoke Publisher"), role: .destructive) { revoke = publisher }
                        }
                    }
                }
                Section(localized("Approve Publisher Key")) {
                    TextField(localized("Name"), text: $name)
                    TextField(localized("Public key in Base64"), text: $key)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button(localized("Review Publisher Key")) { approve = true }.disabled(fingerprint == nil)
                }
                if PluginController.localDeveloperAllowed {
                    unsignedPolicy
                }
                if let issue {
                    Text(pluginError(issue)).foregroundStyle(.red)
                }
            }
            .navigationTitle(localized("Trusted Publishers"))
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button(localized("Done")) { dismiss() } } }
            .confirmationDialog(localized("Approve Publisher Key"), isPresented: $approve) {
                Button(localized("Approve Publisher Key")) { Task { await approvePublisher() } }
            } message: {
                Text(localized("Verify this fingerprint with the publisher before approving."))
                Text(verbatim: fingerprint ?? "")
            }
            .confirmationDialog(localized("Revoke Publisher"), isPresented: revocation, presenting: revoke) { item in
                Button(localized("Revoke Publisher"), role: .destructive) { Task { await revokePublisher(item) } }
            }
        }
    }

    private var unsignedPolicy: some View {
        Section {
            Toggle(localized("Allow unsigned message plugins"), isOn: Binding(
                get: { plugins.unsigned },
                set: { value in Task { await setUnsigned(value) } }
            ))
            Text(localized("Debug only. Unsigned plugins can display messages.")).font(.footnote)
        }
    }

    private var fingerprint: String? {
        guard key.utf8.count <= 128, let raw = Data(base64Encoded: key) else { return nil }
        return try? PluginPackageVerifier.fingerprint(raw)
    }

    private var revocation: Binding<Bool> {
        Binding(get: { revoke != nil }, set: {
            if !$0 {
                revoke = nil
            }
        })
    }

    private func approvePublisher() async {
        do {
            try await plugins.trustPublisher(name: name, key: key)
            name = ""
            key = ""
            issue = nil
        } catch { issue = error as? PluginFailure ?? .invalidSignature }
    }

    private func revokePublisher(_ item: PluginPublisher) async {
        do {
            try await plugins.revokePublisher(item.id)
            issue = nil
        } catch { issue = error as? PluginFailure ?? .invalidSignature }
    }

    private func setUnsigned(_ value: Bool) async {
        do {
            try await plugins.setUnsigned(value)
            issue = nil
        } catch { issue = error as? PluginFailure ?? .unsignedDisabled }
    }
}
