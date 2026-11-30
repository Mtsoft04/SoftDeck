import SoftDeckModels
import SwiftUI

struct IntegrationEnvironments: View {
    let controller: IntegrationController
    @Environment(\.dismiss) private var dismiss
    @State private var draft: IntegrationEnvironment?
    @State private var failed = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(controller.environments) { entry in
                        Button { draft = entry } label: {
                            VStack(alignment: .leading) {
                                Text(verbatim: entry.name)
                                Text(verbatim: entry.origin).font(.caption)
                            }
                        }
                    }
                    Button(localized("New Environment")) {
                        draft = IntegrationEnvironment(name: "", origin: "")
                    }
                } footer: {
                    Text(localized("Applying an environment copies its origin into the request."))
                }
                if draft != nil {
                    Section {
                        TextField(localized("Name"), text: field(\.name))
                        TextField(localized("HTTPS origin"), text: field(\.origin))
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Button(localized("Save")) { Task { await commit(deleting: false) } }
                        if controller.environments.contains(where: { $0.id == draft?.id }) {
                            Button(localized("Delete"), role: .destructive) { Task { await commit(deleting: true) } }
                        }
                        Button(localized("Cancel")) { draft = nil }
                    }
                }
            }
            .navigationTitle(localized("Environments"))
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(localized("Done")) { dismiss() } } }
            .alert(localized("Could not update integration"), isPresented: $failed) {}
        }
    }

    private func field(_ path: WritableKeyPath<IntegrationEnvironment, String>) -> Binding<String> {
        Binding(get: { draft?[keyPath: path] ?? "" }, set: { draft?[keyPath: path] = $0 })
    }

    private func commit(deleting: Bool) async {
        guard let draft else { return }
        do {
            if deleting {
                try await controller.removeEnvironment(draft.id)
            } else {
                try await controller.saveEnvironment(draft)
            }
            self.draft = nil
        } catch { failed = true }
    }
}
