import SoftDeckModels
import SoftDeckNetworking
import SoftDeckStorage
import SwiftUI

struct StudioDownloadView: View {
    let model: LibraryModel
    @Environment(\.dismiss) private var dismiss
    @State private var deck: DeckDocument?
    @State private var revision = 0
    @State private var source: DeviceID?
    @State private var activeFollow: DeckID?
    @State private var loading = false
    @State private var error: String?
    @State private var work: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            Form {
                if let deck {
                    LabeledContent(localized("Deck"), value: deck.deck.name)
                    LabeledContent(localized("Studio Revision"), value: revision.formatted())
                    LabeledContent(localized("Buttons"), value: deck.buttons.count.formatted())
                    Text(localized("This creates a new Deck in the active Profile. Approved resource buttons use the selected Desktop Agent."))
                    Button(localized("Import a Copy")) { startImport(deck) }
                        .disabled(loading || model.settings.activeProfileID == nil)
                    Button(localized("Follow Studio Updates")) {
                        if let source { startFollow(deck, agent: source) }
                    }
                    .disabled(loading || source == nil || model.settings.activeProfileID == nil)
                } else {
                    Button(localized("Request Published Deck")) { startDownload() }.disabled(loading)
                }
                if let activeFollow {
                    Button(localized("Stop Following Active Deck")) {
                        work = Task {
                            if await model.stopFollowingStudioDeck(activeFollow) { self.activeFollow = nil }
                        }
                    }
                    .disabled(loading)
                }
                if model.studioFollowConflict {
                    Text(localized("Studio changed this Deck after a local edit. Your local changes were kept."))
                        .foregroundStyle(.orange)
                }
                if loading {
                    ProgressView()
                }
                if let error {
                    Text(error).foregroundStyle(.orange)
                }
            }
            .navigationTitle(localized("Download Studio Deck"))
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(localized("Done")) { dismiss() } } }
        }
        .task {
            if let id = model.settings.activeDeckID, (try? await model.store.isFollowingStudioDeck(id)) == true {
                activeFollow = id
            }
        }
        .onDisappear { work?.cancel() }
    }

    private func startDownload() {
        loading = true
        error = nil
        work = Task {
            defer { loading = false }
            do {
                guard let agent = model.control.selected else { throw ControlFailure.deviceNotTrusted }
                let snapshot = try await model.control.requestStudioDeck()
                let document = try await StudioDocumentDecoder().decode(snapshot)
                try Task.checkCancellation()
                source = agent
                revision = snapshot.revision
                deck = document
            } catch is CancellationError {
                return
            } catch {
                let message = "Connect to a trusted Desktop Agent and share a saved Studio Deck."
                self.error = localized(message)
            }
        }
    }

    private func startFollow(_ deck: DeckDocument, agent: DeviceID) {
        loading = true
        work = Task {
            defer { loading = false }
            if await model.followStudioDeck(deck, revision: revision, agent: agent) {
                dismiss()
            } else {
                error = localized("Could not follow this Studio Deck.")
            }
        }
    }

    private func startImport(_ deck: DeckDocument) {
        guard let profile = model.settings.activeProfileID else { return }
        loading = true
        work = Task {
            defer { loading = false }
            do {
                let newDeck = try DeckEditorModel.cloned(deck, to: profile, now: Date())
                if await model.insertEditorDocument(newDeck) {
                    dismiss()
                } else {
                    error = localized("Could not import this Deck.")
                }
            } catch {
                self.error = localized("Could not import this Deck.")
            }
        }
    }
}

actor StudioDocumentDecoder {
    func decode(_ snapshot: ControlStudioDeck) throws -> DeckDocument {
        let document = try DeckDocument.importing(snapshot.document, allowing: [], portableResources: true)
        guard document.deck.id == snapshot.deck else { throw ControlFailure.invalidMessage }
        return document
    }
}
