import Foundation
import SoftDeckModels
import SwiftUI
import UniformTypeIdentifiers

struct IntegrationEditor: View {
    let controller: IntegrationController
    let original: IntegrationDefinition
    @Environment(\.dismiss) private var dismiss
    @State private var draft: IntegrationDefinition
    @State private var secret = ""
    @State private var removingCredential = false
    @State private var working = false
    @State private var error: IntegrationFailure?

    init(controller: IntegrationController, original: IntegrationDefinition) {
        self.controller = controller
        self.original = original
        _draft = State(initialValue: original)
    }

    var body: some View {
        NavigationStack {
            Form {
                configuration
                if draft.kind.isAI {
                    prompt
                } else {
                    request
                }
                credential
                limits
                if let error {
                    Text(integrationError(error)).foregroundStyle(.red)
                }
            }
            .navigationTitle(localized("Integration"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(localized("Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(localized("Save")) { Task { await save() } }
                        .disabled(working)
                        .accessibilityIdentifier("integration-save")
                }
            }
            .interactiveDismissDisabled(working)
        }
    }

    private var configuration: some View {
        Section {
            TextField(localized("Name"), text: $draft.name).accessibilityIdentifier("integration-name")
            Picker(localized("Integration type"), selection: $draft.kind) {
                ForEach(IntegrationKind.allCases, id: \.self) { kind in Text(integrationKind(kind)).tag(kind) }
            }
            TextField(localized("Collection name"), text: $draft.collection)
            Toggle(localized("Enabled"), isOn: $draft.enabled)
            Toggle(localized("Favorite"), isOn: $draft.favorite)
            if let origin = draft.kind.officialEndpoint {
                Text(verbatim: origin)
            } else {
                TextField(localized(draft.kind.isAI ? "HTTPS origin" : "HTTPS URL"),
                          text: $draft.endpoint, axis: .vertical)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("integration-endpoint")
                if !controller.environments.isEmpty {
                    Menu(localized("Use environment")) {
                        ForEach(controller.environments) { item in
                            Button(item.name) {
                                draft.endpoint = controller.endpoint(draft.endpoint, replacingOriginWith: item)
                            }
                        }
                    }
                }
            }
        }
        .onChange(of: draft.kind) { _, kind in
            if kind == .webhook {
                draft.method = .post
            }
            if kind.isAI || kind != original.kind {
                secret = ""; removingCredential = false
            }
        }
    }

    private var prompt: some View {
        Section(localized("AI prompt")) {
            TextField(localized("Provider model ID"), text: $draft.providerModel)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
            TextField(localized("Instructions"), text: $draft.instruction, axis: .vertical)
            TextField(localized("Prompt"), text: $draft.body, axis: .vertical)
            TextField(localized("JSON response path"), text: $draft.responsePath)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
            Stepper(localized("Max output tokens: %lld", draft.tokenLimit),
                    value: $draft.tokenLimit, in: 1 ... 4096, step: 1)
        }
    }

    private var request: some View {
        Section(localized("HTTP request")) {
            Picker(localized("Request method"), selection: $draft.method) {
                ForEach(IntegrationMethod.allCases, id: \.self) { method in
                    Text(verbatim: method.rawValue).tag(method)
                }
            }
            .disabled(draft.kind == .webhook)
            if draft.method != .get, draft.method != .head {
                Picker(localized("Body format"), selection: $draft.contentType) {
                    ForEach(IntegrationContent.allCases, id: \.self) { item in
                        Text(verbatim: item.rawValue).tag(item)
                    }
                }
                TextField(localized("Request body"), text: $draft.body, axis: .vertical)
            }
            TextField(localized("JSON response path"), text: $draft.responsePath)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
        }
    }

    private var credential: some View {
        Section(localized("Credential")) {
            if !draft.kind.isAI {
                Picker(localized("Authentication"), selection: $draft.authentication) {
                    Text(localized("None")).tag(IntegrationAuthentication.none)
                    Text(localized("Bearer token")).tag(IntegrationAuthentication.bearer)
                    Text(localized("API key header")).tag(IntegrationAuthentication.apiKey)
                    Text(localized("Basic authentication")).tag(IntegrationAuthentication.basic)
                }
            }
            if draft.kind.isAI || draft.authentication != .none {
                SecureField(localized(draft.authentication == .basic && !draft.kind.isAI
                        ? "Username and password as username:password" : "New or replacement secret"), text: $secret)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                if original.credential != nil {
                    Toggle(localized("Remove saved credential"), isOn: $removingCredential)
                        .disabled(!secret.isEmpty)
                }
            }
            Text(localized("Keep credentials out of the URL, prompt and request body."))
                .font(.footnote)
        }
    }

    private var limits: some View {
        Section(localized("Request limits")) {
            Stepper(localized("Requests per 24 hours: %lld", draft.dailyLimit), value: $draft.dailyLimit, in: 1 ... 500)
            let monthly = Binding(get: { draft.monthlyLimit ?? 300 }, set: { draft.monthlyLimit = $0 })
            Stepper(localized("Requests per 30 days: %lld", monthly.wrappedValue), value: monthly, in: 1 ... 1000)
            if draft.kind.isAI {
                let budget = Binding(get: { draft.dailyOutputTokenBudget ?? 20480 },
                                     set: { draft.dailyOutputTokenBudget = $0 })
                Stepper(localized("Daily output token budget: %lld", budget.wrappedValue),
                        value: budget, in: 1024 ... 500_000, step: 1024)
            }
            Stepper(localized("Timeout in seconds: %lld", draft.timeoutSeconds),
                    value: $draft.timeoutSeconds, in: 5 ... 60)
        }
    }

    private func save() async {
        working = true
        defer { working = false }
        if !draft.kind.isAI, draft.method == .get || draft.method == .head {
            draft.body = ""
        }
        if removingCredential {
            draft.credential = nil
        }
        do {
            let revision = original.revision == 0 ? nil : original.revision
            try await controller.save(draft, replacement: secret, expected: revision)
            dismiss()
        } catch let failure as IntegrationFailure {
            error = failure
        } catch {
            self.error = .unavailable
        }
    }
}

struct IntegrationRunSheet: View {
    let controller: IntegrationController
    var startsMacro = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                if let review = controller.review {
                    IntegrationReviewDetails(review: review)
                    Button(localized("Confirm and Send")) {
                        controller.confirm(review)
                        if startsMacro {
                            dismiss()
                        }
                    }
                    .accessibilityIdentifier("integration-confirm")
                }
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
            .navigationTitle(localized("Review external request"))
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(localized("Done")) { dismiss() } } }
        }
        .interactiveDismissDisabled(controller.working)
        .onDisappear {
            controller.review = nil
            if !startsMacro {
                controller.cancel()
            }
        }
    }
}

struct IntegrationTemplate: FileDocument, Codable {
    static let readableContentTypes = [UTType.json]
    let schema: Int
    let kind: IntegrationKind

    init(kind: IntegrationKind) {
        schema = 1
        self.kind = kind
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents, data.count <= 4096 else {
            throw IntegrationFailure.invalidConfiguration
        }
        self = try Self.decode(data)
    }

    func fileWrapper(configuration _: WriteConfiguration) throws -> FileWrapper {
        try FileWrapper(regularFileWithContents: JSONEncoder().encode(self))
    }

    static func decode(_ data: Data) throws -> Self {
        let template = try JSONDecoder().decode(Self.self, from: data)
        guard template.schema == 1 else { throw IntegrationFailure.invalidConfiguration }
        return template
    }
}

actor IntegrationTemplateReader {
    func read(_ url: URL) throws -> IntegrationTemplate {
        let accessible = url.startAccessingSecurityScopedResource()
        defer {
            if accessible {
                url.stopAccessingSecurityScopedResource()
            }
        }
        let input = try FileHandle(forReadingFrom: url)
        defer { try? input.close() }
        guard let data = try input.read(upToCount: 4097), data.count <= 4096 else {
            throw IntegrationFailure.invalidConfiguration
        }
        return try IntegrationTemplate.decode(data)
    }
}

@MainActor
extension View {
    func integrationMacroReview(_ controller: IntegrationController, presented: Bool = true) -> some View {
        sheet(isPresented: Binding(
            get: { presented && controller.review?.startsMacro == true },
            set: {
                if !$0, controller.review?.startsMacro == true {
                    controller.review = nil
                }
            }
        )) { IntegrationRunSheet(controller: controller, startsMacro: true) }
    }
}
