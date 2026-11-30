import SoftDeckModels
import SwiftUI
import UniformTypeIdentifiers

struct IntegrationCenter: View {
    let model: LibraryModel
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var favorites = false
    @State private var environments = false
    @State private var editing: IntegrationDefinition?
    @State private var assistant: IntegrationDefinition?
    @State private var collection: String?
    @State private var deleting: IntegrationDefinition?
    @State private var exported: IntegrationTemplate?
    @State private var importing = false
    @State private var exporting = false
    @State private var failure = false

    private var controller: IntegrationController {
        model.integrations
    }

    private var items: [IntegrationDefinition] {
        controller.definitions.filter {
            (!favorites || $0.favorite) && (collection == nil || collection == $0.collection)
                && (query.isEmpty || $0.name.localizedCaseInsensitiveContains(query)
                    || $0.collection.localizedCaseInsensitiveContains(query))
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Toggle(localized("Favorites only"), isOn: $favorites)
                collections
                ForEach(items) { item in
                    IntegrationRow(item: item, run: controller.history.first { $0.integration == item.id },
                                   edit: { editing = item }, review: { controller.requestReview(item.id) })
                        .contextMenu {
                            if item.kind.isAI, item.enabled {
                                Button(localized("AI Assistant")) { assistant = item }
                            }
                            Button(localized("Duplicate")) { duplicate(item) }
                            Button(localized("Export template")) {
                                exported = IntegrationTemplate(kind: item.kind)
                                exporting = true
                            }
                            Button(localized("Delete"), role: .destructive) { deleting = item }
                        }
                }
                if controller.review != nil {
                    review
                }
                if controller.working || !controller.output.isEmpty || controller.problem != nil {
                    output
                }
                usage
                history
            }
            .searchable(text: $query)
            .navigationTitle(localized("Integrations & AI"))
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button(localized("Done")) { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button(localized("New Integration")) { editing = IntegrationDefinition() }
                            .accessibilityIdentifier("integration-create")
                        Button(localized("Environments")) { environments = true }
                        Button(localized("Import template")) { importing = true }
                        ForEach(["n8n", "GitHub", "Home Assistant", "CustomerHub"], id: \.self) { name in
                            Button(name) {
                                var template = IntegrationDefinition()
                                template.name = name
                                template.enabled = false
                                editing = template
                            }
                        }
                    } label: { Label(localized("Add Integration"), systemImage: "plus") }
                        .accessibilityIdentifier("integration-add")
                }
            }
            .sheet(isPresented: $environments) { IntegrationEnvironments(controller: controller) }
            .sheet(item: $assistant) { item in
                IntegrationAssistant(integration: item, controller: controller)
            }
            .sheet(item: $editing) { value in
                IntegrationEditor(controller: controller, original: value)
            }
            .confirmationDialog(
                localized("Delete this integration?"), isPresented: deletingBinding, presenting: deleting
            ) { item in
                Button(localized("Delete"), role: .destructive) {
                    Task {
                        do {
                            try await controller.delete(item)
                            try await model.reload()
                        } catch { failure = true }
                    }
                }
            }
            .alert(localized("Could not update integration"), isPresented: $failure) {}
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                Task { await importTemplate(result) }
            }
            .fileExporter(
                isPresented: $exporting, document: exported, contentType: .json, defaultFilename: "SoftDeck-integration"
            ) { result in
                if case .failure = result {
                    failure = true
                }
            }
        }
        .task { await controller.reload() }
    }

    @ViewBuilder private var collections: some View {
        let names = Set(controller.definitions.map(\.collection)).subtracting([""]).sorted()
        if !names.isEmpty {
            Picker(localized("Collections"), selection: $collection) {
                Text(localized("All collections")).tag(String?.none)
                ForEach(names, id: \.self) { Text(verbatim: $0).tag(Optional($0)) }
            }
        }
    }

    private var deletingBinding: Binding<Bool> {
        Binding(get: { deleting != nil }, set: {
            if !$0 {
                deleting = nil
            }
        })
    }

    private var review: some View {
        Section(localized("Review external request")) {
            if let request = controller.review {
                IntegrationReviewDetails(review: request)
                Button(localized("Confirm and Send")) { controller.confirm(request) }
                    .accessibilityIdentifier("integration-confirm")
                Button(localized("Cancel"), role: .cancel) { controller.review = nil }
            }
        }
    }

    private var output: some View {
        Section(localized("Integration result")) {
            if controller.working {
                ProgressView()
                Button(localized("Cancel")) { controller.cancel() }
            }
            if let error = controller.problem {
                Text(integrationError(error))
            }
            if !controller.output.isEmpty {
                Text(verbatim: controller.output).textSelection(.enabled)
            }
        }
    }

    private var usage: some View {
        let recent = controller.history.filter { $0.date >= Date() - 86400 }
        let input = recent.reduce(0) { $0 + ($1.inputTokens ?? 0) }
        let output = recent.reduce(0) { $0 + ($1.outputTokens ?? 0) }
        return Section(localized("Usage in the last 24 hours")) {
            Text(localized("%lld requests", recent.count))
            Text(localized("%lld succeeded · %lld failed",
                           recent.count(where: { $0.status != nil }), recent.count(where: { $0.failure != nil })))
            Text(localized("%lld input · %lld output tokens", input, output))
        }
    }

    private var history: some View {
        Section(localized("Execution History")) {
            ForEach(controller.history.prefix(30)) { run in
                let name = controller.definitions.first { $0.id == run.integration }?.name ?? "—"
                VStack(alignment: .leading) {
                    Text(verbatim: name)
                    Text(run.date.formatted())
                    if let result = run.failure {
                        Text(integrationError(result))
                    }
                    if let status = run.status {
                        Text(verbatim: "HTTP \(status)")
                    }
                    if let input = run.inputTokens, let output = run.outputTokens {
                        Text(localized("%lld input · %lld output tokens", input, output))
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func duplicate(_ item: IntegrationDefinition) {
        let name = String(item.name.prefix(30)) + " " + localized("Copy")
        editing = item.duplicated(name: name)
    }

    private func importTemplate(_ result: Result<URL, any Error>) async {
        do {
            let template = try await IntegrationTemplateReader().read(result.get())
            var draft = IntegrationDefinition()
            draft.kind = template.kind
            draft.enabled = false
            editing = draft
        } catch { failure = true }
    }
}

struct IntegrationRow: View {
    let item: IntegrationDefinition
    let run: IntegrationRun?
    let edit: () -> Void
    let review: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button(action: edit) {
                VStack(alignment: .leading) {
                    Text(verbatim: item.name)
                    Text(integrationKind(item.kind)).font(.caption)
                    Text(status).font(.caption)
                }
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            if item.enabled {
                Button(localized("Review and Run"), action: review).buttonStyle(.borderless)
                    .accessibilityIdentifier("integration-review")
            }
        }
    }

    private var status: String {
        if !item.enabled {
            return localized("Disabled")
        }
        if run?.failure == .invalidCredential {
            return localized("Credential rejected")
        }
        if run?.status != nil {
            return localized("Last request succeeded")
        }
        if item.credential != nil {
            return localized("Credential configured")
        }
        return localized("Not yet verified")
    }
}

struct IntegrationReviewDetails: View {
    let review: IntegrationController.Review

    var body: some View {
        ForEach(review.items) { item in
            Text(verbatim: item.definition.name).font(.headline)
            LabeledContent(localized("Request method"), value: item.definition.kind.isAI
                ? "POST" : item.definition.method.rawValue)
            Text(verbatim: item.target.absoluteString).textSelection(.enabled)
            if item.definition.kind.isAI {
                LabeledContent(localized("Provider model ID"), value: item.definition.providerModel)
                Text(localized("Max output tokens: %lld", item.definition.tokenLimit))
            }
            if !item.definition.instruction.isEmpty, item.definition.kind.isAI {
                Text(verbatim: item.definition.instruction)
            }
            if !item.definition.body.isEmpty {
                Text(verbatim: item.definition.body)
            }
        }
        if review.startsMacro {
            Text(localized("This approval covers these saved requests for one Macro run, including repeated steps."))
                .font(.footnote)
        }
        Text(localized("The service will receive the data above. A request can modify external data or incur charges."))
            .font(.footnote)
    }
}

func integrationKind(_ kind: IntegrationKind) -> String {
    switch kind {
    case .rest: localized("REST API")
    case .webhook: localized("Outbound Webhook")
    case .openAI: "OpenAI"
    case .gemini: "Google Gemini"
    case .claude: "Anthropic Claude"
    case .compatible: localized("Responses-compatible endpoint")
    }
}

func integrationError(_ error: IntegrationFailure) -> String {
    switch error {
    case .blockedEndpoint: localized("Use a public HTTPS endpoint.")
    case .blockedRedirect: localized("The service attempted a redirect.")
    case .invalidCredential: localized("Add or replace the credential for this service.")
    case .throttled, .budgetExceeded: localized("The request limit was reached.")
    case .unknownOutcome, .invalidResponse:
        localized("No final result was confirmed. Check the service before sending again.")
    case .responseTooLarge: localized("The response exceeds the size limit.")
    case .disabled: localized("The integration is disabled or missing.")
    case .busy: localized("An integration is already active.")
    default: localized("The integration request could not be completed.")
    }
}
