import CoreImage
import Foundation
import SoftDeckModels
@testable import SoftDeckNetworking
import SoftDeckSecurity
import Testing

#if os(macOS)
    @available(macOS 15, *)
    @Test(.enabled(if: ProcessInfo.processInfo.environment["SOFTDECK_ANDROID_LAN_TEST_DIRECTORY"] != nil))
    func physicalAndroidPairsAndControlsARealLANServer() async throws {
        let env = ProcessInfo.processInfo.environment
        let directory = try URL(fileURLWithPath: #require(env["SOFTDECK_ANDROID_LAN_TEST_DIRECTORY"]))
        let expectsIOS = env["SOFTDECK_EXPECT_IOS_TEST_PEER"] == "1"
        let tls = try importTestIdentity(directory.appendingPathComponent("identity.p12").path)
        let storage = FixturePairingStorage()
        let local = try await PairingIdentityStore(storage: storage, namespace: "android-lan-test").load(
            name: "SoftDeck LAN Test", platform: .macOS, appVersion: "0.18.0", hasExistingTrust: false
        )
        let trust = PairingTrustStore(storage: storage, namespace: "android-lan-test")
        let reports = AndroidLANReports(directory: directory)
        let target = ResourceBinding(agentID: local.peer.id, resourceID: ResourceID(), mode: .open)
        let deck = try resourceFixtureDeck(target)
        var document = try #require(JSONSerialization.jsonObject(with: deck.document) as? [String: Any])
        var buttons = try #require(document["buttons"] as? [[String: Any]])
        buttons[0]["title"] = "Updated Fixture Document"
        document["buttons"] = buttons
        let next = try ControlStudioDeck(deck: deck.deck, revision: deck.revision + 1,
                                         document: JSONSerialization.data(withJSONObject: document))
        let server = ControlServer(configuration: .init(
            serverIdentity: tls, local: local, trust: trust, audio: { context, action in
                try await context.checkTrust()
                try await reports.audio(action, session: context.session, trust: trust)
            }, resource: { context, binding in
                try await context.checkTrust()
                guard binding == target else { throw ControlFailure.resourceNotFound }
                await reports.write("resource-action", value: "approved fixture")
            }, resourceList: { _ in
                [ResourceSummary(id: target.resourceID, agentID: target.agentID, name: "Fixture Document",
                                 kind: .file, modes: [.open], availability: .available)]
            }, studioDeck: { _ in
                if expectsIOS { return await reports.studioPublication(first: deck, latest: next) }
                return deck
            }, resources: { controlTestResources() }
        ), sessions: ControlSessions())

        try await ControlDeadline.run(.seconds(180), failure: .connectionTimeout) {
            try await withThrowingTaskGroup(of: Void.self) { group in
                group.addTask {
                    try await server.run { update in
                        if case let .ready(port) = update {
                            await reports.write("control-port", value: String(port))
                        }
                    }
                }
                group.addTask {
                    try await PairingPublisher().publish(
                        .init(server: tls, identity: local, trust: trust, seconds: 170, agentVersion: "0.18.0")
                    ) { event in
                        switch event {
                        case let .ready(invitation, port):
                            if let text = try? invitation.text() {
                                await reports.write("pairing-port", value: String(port))
                                if expectsIOS { await reports.write("ios-invitation", value: text) }
                                await reports.writeQRCode(text)
                            }
                        case .paired: await reports.write("paired", value: "verified Android identity")
                        case let .failed(error): await reports.write("pairing-error", value: error.rawValue)
                        }
                    } approve: { review in
                        guard review.peer.platform == (expectsIOS ? .iOS : .android) else { return false }
                        await reports.write("code", value: review.code)
                        return true
                    }
                }
                group.addTask { try await reports.waitForFinish() }
                defer { group.cancelAll() }
                _ = try await group.next()
            }
        }
        if expectsIOS {
            #expect(FileManager.default.fileExists(atPath: directory.appendingPathComponent("resource-action").path))
        } else {
            #expect(await reports.acceptedCount == 1)
        }
    }

    private func resourceFixtureDeck(_ target: ResourceBinding) throws -> ControlStudioDeck {
        let deck = DeckID()
        let binding = try target.action()
        let config = try JSONEncoder().encode(binding.configuration)
        let owner = deck.rawValue.uuidString
        let now = Date().timeIntervalSinceReferenceDate
        let type = try JSONEncoder().encode(binding.typeID)
        let data = try JSONSerialization.data(withJSONObject: [
            "format": 1, "deck": [
                "id": owner, "name": "Fixture Studio Deck", "rows": 1, "columns": 1, "owner": UUID().uuidString,
                "order": 0, "created": now, "updated": now,
            ],
            "buttons": [[
                "id": UUID().uuidString, "owner": owner, "title": "Fixture Document", "row": 0, "column": 0, "enabled": true,
                "bindings": [[
                    "id": binding.id.rawValue.uuidString,
                    "type": try JSONSerialization.jsonObject(with: type, options: .fragmentsAllowed),
                    "trigger": "press", "order": 0, "enabled": true,
                    "configuration": try JSONSerialization.jsonObject(with: config),
                ]],
            ]],
            "images": [:],
        ] as [String: Any])
        return try ControlStudioDeck(deck: deck, revision: 7, document: data)
    }

    private actor AndroidLANReports {
        let directory: URL
        private var attempts = 0
        private var sentStudioRevision = false
        private(set) var acceptedCount = 0

        init(directory: URL) { self.directory = directory }

        func write(_ name: String, value: String) {
            do {
                try Data(value.utf8).write(to: directory.appendingPathComponent(name), options: .atomic)
            } catch { Issue.record("Could not write LAN test outcome") }
        }

        func studioPublication(first: ControlStudioDeck, latest: ControlStudioDeck) -> ControlStudioDeck {
            if sentStudioRevision { return latest }
            sentStudioRevision = true
            return first
        }

        func writeQRCode(_ text: String) {
            do {
                let filter = try #require(CIFilter(name: "CIQRCodeGenerator"))
                filter.setValue(Data(text.utf8), forKey: "inputMessage")
                let qr = try #require(filter.outputImage).transformed(by: CGAffineTransform(scaleX: 12, y: 12))
                let extent = qr.extent.insetBy(dx: -48, dy: -48)
                let image = qr.composited(over: CIImage(color: .white).cropped(to: extent))
                let color = try #require(CGColorSpace(name: CGColorSpace.sRGB))
                let data = try #require(CIContext().pngRepresentation(of: image, format: .RGBA8, colorSpace: color))
                try data.write(to: directory.appendingPathComponent("invitation.png"), options: .atomic)
            } catch { Issue.record("Could not write the LAN test QR image") }
        }

        func audio(_ action: ControlAudioAction, session: AuthenticatedSession, trust: PairingTrustStore) async throws {
            attempts += 1
            if attempts == 1 {
                write("denied", value: "Session grant denied")
                throw ControlFailure.unauthorized
            }
            guard attempts == 2, action == .mute else { throw ControlFailure.unauthorized }
            acceptedCount += 1
            write("action", value: action.rawValue)
            // The host is an isolated test server. Record the action without changing system volume.
            let peer = session.deviceID
            Task {
                do {
                    try await Task.sleep(for: .seconds(2))
                    try await trust.revoke(peer)
                    self.write("revoked", value: "Peer revoked")
                } catch { Issue.record("Could not revoke the test identity") }
            }
        }

        func waitForFinish() async throws {
            let marker = directory.appendingPathComponent("finished").path
            while !FileManager.default.fileExists(atPath: marker) {
                try await Task.sleep(for: .milliseconds(250))
            }
        }
    }
#endif
