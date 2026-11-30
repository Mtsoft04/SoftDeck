import Foundation
import SoftDeckStorage
import SwiftUI
import UniformTypeIdentifiers

@MainActor
public struct CloudPanel: View {
    @State private var model: CloudPanelModel
    @Environment(\.dismiss) private var dismiss
    @State private var importing = false
    @State private var exporting = false
    @State private var confirmUpload = false
    @State private var confirmBase = false
    @State private var confirmRestore = false
    private let restored: @MainActor () async -> Void

    public init(
        library: SwiftDataLibrary, vault: CloudKeyVault = CloudKeyVault(), allowsDailyBackups: Bool = true,
        restored: @escaping @MainActor () async -> Void = {}
    ) {
        _model = State(initialValue: CloudPanelModel(
            library: library, vault: vault, allowsDailyBackups: allowsDailyBackups
        ))
        self.restored = restored
    }

    public var body: some View {
        NavigationStack {
            Form {
                keys
                backup
                account
                workspace
                if let status = model.status {
                    Text(status).foregroundStyle(.secondary)
                }
                if model.working {
                    ProgressView()
                }
            }
            .disabled(model.working)
            .navigationTitle(cloudText("Cloud & Backup"))
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(cloudText("Done")) { dismiss() } } }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            model.perform { try await model.readBackup(from: result.get()) }
        }
        .fileExporter(isPresented: $exporting, document: model.backup, contentType: .json,
                      defaultFilename: "SoftDeck-encrypted-backup") { _ in model.backup = nil }
        .confirmationDialog(cloudText("Upload the current local snapshot?"), isPresented: $confirmUpload) {
            Button(cloudText("Queue and Upload")) { model.perform { try await model.publish() } }
        } message: {
            Text(cloudText("The encrypted snapshot will become the latest version if the base version still matches."))
        }
        .confirmationDialog(cloudText("Restore profiles as copies?"), isPresented: $confirmRestore) {
            Button(cloudText("Restore Copies")) {
                model.perform {
                    try await model.restore()
                    await restored()
                }
            }
        } message: {
            Text(cloudText("Existing profiles are retained. Review imported actions on this device."))
        }
        .confirmationDialog(cloudText("Use the downloaded revision for the next upload?"), isPresented: $confirmBase) {
            Button(cloudText("Use as Upload Base"), role: model.pending ? .destructive : nil) {
                model.perform { try await model.acceptCloudRevision(discardingPending: model.pending) }
            }
        } message: {
            Text(cloudText("This discards any queued upload. Your local profiles are kept."))
        }
        .task { await model.loadAutomatic() }
        .onDisappear { model.close() }
    }

    private var keys: some View {
        Section(cloudText("Encryption")) {
            TextField(cloudText("Workspace ID"), text: Binding(get: { model.workspace }, set: { model.workspace = $0 }))
                .disabled(model.outbox != nil)
                .accessibilityIdentifier("cloud-workspace")
            SecureField(cloudText("Recovery key"), text: Binding(get: { model.recovery }, set: { model.recovery = $0 }))
            Button(cloudText("Generate Workspace and Key"), action: model.generate).disabled(model.outbox != nil)
            if let code = model.visibleCode {
                Text(verbatim: code).textSelection(.enabled)
                Text(cloudText("Save this recovery key separately from the backup."))
            }
            Button(cloudText("Save Key to Keychain")) { model.perform { try await model.saveKey() } }
                .disabled(model.recovery.isEmpty)
        }
    }

    private var backup: some View {
        Section(cloudText("Encrypted Backup")) {
            if model.allowsDailyBackups {
                Button(cloudText(model.automatic ? "Turn Off Daily Backups" : "Enable Daily Backups")) {
                    model.perform { try await model.chooseAutomatic() }
                }
            }
            ForEach(model.localArchives, id: \.self) { file in
                Button(cloudText("Preview Local Backup %@", file.deletingPathExtension().lastPathComponent)) {
                    model.perform { try await model.readBackup(from: file) }
                }
            }
            Button(cloudText("Export Backup")) {
                model.perform {
                    try await model.prepareBackup()
                    exporting = true
                }
            }
            Button(cloudText("Open Backup")) { importing = true }
                .accessibilityIdentifier("cloud-open-backup")
            if let preview = model.preview {
                LabeledContent(cloudText("Profiles in Snapshot"), value: preview.profiles.count.formatted())
                ForEach(preview.profiles.prefix(10), id: \.profile.id) { item in Text(verbatim: item.profile.name) }
                Button(cloudText("Restore Copies")) { confirmRestore = true }
            }
        }
    }

    private var account: some View {
        Section(cloudText("Optional Cloud Account")) {
            if model.session == nil {
                let origin = Binding(get: { model.host }, set: { model.host = $0 })
                TextField(cloudText("Supabase Project URL"), text: origin).autocorrectionDisabled()
                TextField(cloudText("Publishable Key"), text: Binding(
                    get: { model.publishableKey }, set: { model.publishableKey = $0 }
                )).autocorrectionDisabled()
                TextField(cloudText("Email"), text: Binding(get: { model.email }, set: { model.email = $0 }))
                    .autocorrectionDisabled()
                SecureField(cloudText("Password"), text: Binding(get: { model.password }, set: { model.password = $0 }))
                Button(cloudText("Sign In")) { model.perform { try await model.signIn() } }
            } else {
                Button(cloudText("Sign Out"), action: model.signOut)
            }
        }
    }

    @ViewBuilder
    private var workspace: some View {
        if model.session != nil {
            Section(cloudText("Cloud Workspace")) {
                if model.outbox == nil {
                    Button(cloudText("Create Cloud Workspace")) { model.perform { try await model.enroll() } }
                    Button(cloudText("Connect Cloud Workspace")) { model.perform { try await model.connect() } }
                } else {
                    LabeledContent(cloudText("Saved Cloud Revision"), value: model.revision.formatted())
                    if model.pending {
                        Button(cloudText("Retry Queued Upload")) { model.perform { try await model.publish() } }
                    } else {
                        Button(cloudText("Review Upload")) { confirmUpload = true }
                    }
                    Button(cloudText("Preview Cloud Version")) { model.perform { try await model.fetch() } }
                    if model.download != nil {
                        Button(cloudText("Use as Upload Base")) { confirmBase = true }
                    }
                }
            }
        }
    }
}

struct CloudBackupFile: FileDocument {
    static let readableContentTypes = [UTType.json]
    let bytes: Data

    init(bytes: Data) {
        self.bytes = bytes
    }

    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents, bytes.count <= EncryptedWorkspace.maximumFile else {
            throw CloudFailure.tooLarge
        }
        self.bytes = bytes
    }

    func fileWrapper(configuration _: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: bytes)
    }
}

func cloudText(_ key: String, _ values: CVarArg...) -> String {
    let text = String(localized: String.LocalizationValue(key), bundle: .main)
    return String(format: text, locale: .current, arguments: values)
}
