import SoftDeckModels
import SwiftUI

struct IntegrationAssistant: View {
    private struct Exchange: Identifiable {
        let id = UUID()
        let question: String
        let answer: String
    }

    let integration: IntegrationDefinition
    let controller: IntegrationController
    @Environment(\.dismiss) private var dismiss
    @State private var prompt = ""
    @State private var asked: String?
    @State private var exchanges: [Exchange] = []
    @State private var includePrevious = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent(localized("Integration"), value: integration.name)
                    LabeledContent(localized("Provider model ID"), value: integration.providerModel)
                    TextField(localized("Prompt"), text: $prompt, axis: .vertical)
                        .accessibilityIdentifier("assistant-prompt")
                    if !exchanges.isEmpty {
                        Toggle(localized("Include the previous exchange"), isOn: $includePrevious)
                    }
                    Button(localized("Review and Run")) { requestReview() }
                        .disabled(controller.working || controller.review != nil
                            || prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                if let review = controller.review {
                    Section(localized("Review external request")) {
                        IntegrationReviewDetails(review: review)
                        Button(localized("Confirm and Send")) {
                            asked = prompt
                            controller.confirm(review)
                        }
                        Button(localized("Cancel"), role: .cancel) { controller.review = nil }
                    }
                }
                if controller.working {
                    ProgressView()
                    Button(localized("Cancel")) { controller.cancel() }
                    Text(verbatim: controller.output).textSelection(.enabled)
                }
                if let failure = controller.problem {
                    Text(integrationError(failure))
                }
                if !exchanges.isEmpty {
                    Section(localized("This conversation")) {
                        ForEach(exchanges.reversed()) { item in
                            VStack(alignment: .leading) {
                                Text(verbatim: item.question).font(.headline)
                                Text(verbatim: item.answer).textSelection(.enabled)
                            }
                        }
                    }
                }
            }
            .navigationTitle(localized("AI Assistant"))
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(localized("Done")) { dismiss() } } }
        }
        .interactiveDismissDisabled(controller.working)
        .onDisappear { controller.dismissAssistant() }
        .onChange(of: controller.working) { _, working in
            guard !working, let asked else { return }
            if controller.problem == nil, !controller.output.isEmpty {
                exchanges.append(Exchange(question: asked, answer: controller.output))
                if exchanges.count > 10 {
                    exchanges.removeFirst()
                }
                prompt = ""
            }
            self.asked = nil
        }
    }

    private func requestReview() {
        let outgoing: String
        if includePrevious, let last = exchanges.last {
            let earlierQuestion = String(last.question.prefix(1500))
            let earlierAnswer = String(last.answer.prefix(3000))
            outgoing = localized("Previous question: %@\nPrevious reply: %@\nNew question: %@",
                                 earlierQuestion, earlierAnswer, prompt)
        } else {
            outgoing = prompt
        }
        controller.requestReview(integration.id, prompt: outgoing)
    }
}
