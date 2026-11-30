import AppKit
import CoreImage.CIFilterBuiltins
import Observation
import OSLog
import SoftDeckDesignSystem
import SoftDeckModels
import SoftDeckNetworking
import SoftDeckSecurity
import SwiftUI

@MainActor
@Observable
final class AgentPairingModel {
    private let identity: PairingIdentityStore
    let trust: PairingTrustStore
    private let logger = Logger(subsystem: "com.softmanh.softdeck.agent", category: "pairing")
    private var window: Task<Void, Never>?
    private var windowID: UUID?
    private var decision: AsyncStream<Bool>.Continuation?
    private(set) var invitation: PairingInvitation?
    private(set) var qrImage: NSImage?
    private(set) var port: UInt16?
    private(set) var review: PairingReview?
    private(set) var devices: [PairedDevice] = []
    private(set) var lastFailure: PairingError?
    private(set) var paired = false
    private(set) var networkAvailable: Bool?
    var seconds = 120

    var isOpen: Bool {
        windowID != nil
    }

    var trustedCount: Int {
        devices.count { $0.status == .trusted }
    }

    init(storage: any SecureStorage = KeychainSecureStorage()) {
        let namespace = "com.softmanh.softdeck.agent.pairing"
        identity = PairingIdentityStore(storage: storage, namespace: namespace)
        trust = PairingTrustStore(storage: storage, namespace: namespace)
    }

    func controlIdentity(device: DeviceInfo, version: String) async throws -> LocalPairingIdentity {
        guard try await trust.list().contains(where: { $0.status == .trusted }) else {
            throw ControlFailure.deviceNotTrusted
        }
        return try await identity.load(name: device.name, platform: .macOS, appVersion: version,
                                       preferredID: device.id, hasExistingTrust: true)
    }

    func observeNetwork() async {
        for await available in PairingDiscoveryService().networkAvailability() {
            networkAvailable = available
            if !available, isOpen {
                stop()
                lastFailure = .networkUnavailable
            }
        }
    }

    func refresh() async {
        do {
            devices = try await trust.list()
        } catch is CancellationError {
            return
        } catch {
            lastFailure = .trustPersistenceFailed
        }
    }

    func start(device: DeviceInfo, agentVersion: String) {
        guard !isOpen else { return }
        lastFailure = nil
        paired = false
        let attempt = UUID()
        let duration = seconds
        windowID = attempt
        window = Task { [weak self] in
            guard let self else { return }
            defer {
                if windowID == attempt {
                    stop()
                }
            }
            do {
                let tls = try PairingServerIdentity.provisioned()
                let existing = try await trust.list()
                let local = try await identity.load(name: device.name, platform: .macOS, appVersion: agentVersion,
                                                    preferredID: device.id, hasExistingTrust: !existing.isEmpty)
                try Task.checkCancellation()
                let configuration = PairingPublisher.Configuration(
                    server: tls, identity: local, trust: trust, seconds: duration, agentVersion: agentVersion
                )
                try await PairingPublisher().publish(configuration) { [weak self] event in
                    await self?.handle(event, attempt: attempt)
                } approve: { [weak self] request in
                    await self?.authorize(request, attempt: attempt) ?? false
                }
            } catch is CancellationError {
                return
            } catch let error as PairingError {
                if windowID == attempt {
                    lastFailure = error
                }
            } catch {
                if windowID == attempt {
                    lastFailure = .connectionFailed
                }
            }
        }
    }

    func stop() {
        windowID = nil
        decision?.finish()
        decision = nil
        review = nil
        window?.cancel()
        window = nil
        invitation = nil
        qrImage = nil
        port = nil
    }

    func respond(_ approved: Bool) {
        decision?.yield(approved)
        decision?.finish()
    }

    private func handle(_ event: PairingPublisherEvent, attempt: UUID) async {
        guard windowID == attempt else { return }
        switch event {
        case let .ready(invite, port):
            invitation = invite
            self.port = port
            qrImage = generateQR(invite)
            logger.info("Pairing window registered")
        case .paired:
            lastFailure = nil
            paired = true
            logger.info("Pairing trust saved")
            // Refresh before ending the task that is providing this callback.
            await refresh()
            if windowID == attempt {
                stop()
            }
        case let .failed(error):
            lastFailure = error
            logger.notice("Pairing failed: \(error.rawValue, privacy: .public)")
            if error == .rejected {
                stop()
            }
        }
    }

    private func authorize(_ request: PairingReview, attempt: UUID) async -> Bool {
        guard windowID == attempt else { return false }
        let pending = AsyncStream<Bool>.makeStream(bufferingPolicy: .bufferingNewest(1))
        decision = pending.continuation
        review = request
        // The invitation is consumed by the time the peer appears here.
        invitation = nil
        qrImage = nil
        defer {
            if windowID == attempt {
                decision = nil
                review = nil
            }
        }
        for await answer in pending.stream {
            return answer && windowID == attempt
        }
        return false
    }

    private func generateQR(_ invitation: PairingInvitation) -> NSImage? {
        guard let text = try? invitation.text() else { return nil }
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage,
              let image = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return NSImage(cgImage: image, size: output.extent.size)
    }
}

struct AgentPairingSection: View {
    let state: AgentState

    var body: some View {
        @Bindable var pairing = state.pairing
        Section(agentText("Pair a Device")) {
            if pairing.isOpen {
                if let review = pairing.review {
                    approval(review)
                } else if let invitation = pairing.invitation {
                    invitationView(invitation)
                    Button(agentText("Regenerate Invitation")) {
                        if let identity = state.identity {
                            pairing.stop()
                            pairing.start(device: identity.device, agentVersion: state.configuration.version.version)
                        }
                    }
                } else {
                    SDSpinner(agentText("Starting pairing"))
                }
                Button(agentText("Close Pairing Window"), action: pairing.stop)
            } else {
                Picker(agentText("Pairing window duration"), selection: $pairing.seconds) {
                    ForEach([60, 120, 180], id: \.self) { seconds in
                        Text(agentText("%lld seconds", seconds)).tag(seconds)
                    }
                }
                Button(agentText("Enable Pairing")) {
                    if let identity = state.identity {
                        pairing.start(device: identity.device, agentVersion: state.configuration.version.version)
                    }
                }
                .disabled(!state.status.isRunning || state.identity == nil)
                .accessibilityIdentifier("enable-pairing")
            }
            LabeledContent(agentText("Trusted devices"), value: pairing.trustedCount.formatted())
            LabeledContent(agentText("Pending approvals"), value: pairing.review == nil ? "0" : "1")
            if pairing.paired {
                Text(agentText("Device paired. No remote session is open."))
            }
            if let error = pairing.lastFailure {
                SDBanner(agentText("pairing.error.\(error.rawValue)"), tone: .warning)
            }
        }
        .task { await pairing.observeNetwork() }
    }

    @ViewBuilder private func invitationView(_ invitation: PairingInvitation) -> some View {
        if let image = state.pairing.qrImage {
            Image(nsImage: image).interpolation(.none).resizable().scaledToFit()
                .frame(width: 240, height: 240).padding(12).background(.white)
                .accessibilityLabel(agentText("Private pairing QR code"))
        }
        LabeledContent(agentText("Expires"), value: invitation.expires.formatted(date: .omitted, time: .standard))
        if let port = state.pairing.port {
            LabeledContent(agentText("Port"), value: String(port))
        }
        Text(agentText("Scan this code using SoftDeck on your Android, iPhone, or iPad."))
        DisclosureGroup(agentText("Invitation text")) {
            if let text = try? invitation.text() {
                Text(text).font(.caption.monospaced()).textSelection(.enabled)
            }
        }
    }

    private func approval(_ review: PairingReview) -> some View {
        VStack(alignment: .leading) {
            Text(review.peer.name).sdTypography(.headline)
            Text(review.code).font(.title.monospacedDigit())
                .accessibilityLabel(review.code.map(String.init).joined(separator: " "))
            Text(agentText("Compare this code with the mobile device before approving."))
            HStack {
                Button(agentText("Approve Matching Code")) { state.pairing.respond(true) }
                Button(agentText("Reject"), role: .destructive) { state.pairing.respond(false) }
            }
        }
    }
}

struct AgentTrustedDevice: View {
    let peer: PairedDevice
    let pairing: AgentPairingModel
    let control: AgentControlModel
    @State private var name = ""
    @State private var operation = Operation.revoke
    @State private var confirming = false
    @State private var failure = false

    enum Operation { case revoke, forget, reset }

    var body: some View {
        DisclosureGroup(peer.name) {
            LabeledContent(agentText("Trust"), value: agentText("pairing.trust.\(peer.status.rawValue)"))
            let connected = control.sessions.contains { $0.session.deviceID == peer.id }
            Text(agentText(connected ? "Connected" : "Disconnected"))
            LabeledContent(agentText("Platform"), value: peer.peer.platform.rawValue)
            LabeledContent(agentText("Version"), value: peer.peer.applicationVersion)
            LabeledContent(agentText("Paired"), value: peer.pairedAt.formatted())
            Text(peer.peer.fingerprint.map { String(format: "%02x", $0) }.joined())
                .font(.caption.monospaced()).textSelection(.enabled)
            TextField(agentText("Device name"), text: $name)
            Button(agentText("Rename")) {
                Task {
                    do {
                        try await pairing.trust.rename(peer.id, to: name)
                        await pairing.refresh()
                    } catch { failure = true }
                }
            }
            if peer.status == .trusted {
                Button(agentText("Revoke Trust"), role: .destructive) { confirm(.revoke) }
                Button(agentText("Forget Locally"), role: .destructive) { confirm(.forget) }
            } else {
                Button(agentText("Allow New Pairing")) { confirm(.reset) }
            }
            if failure {
                Text(agentText("Could not update trust"))
            }
        }
        .confirmationDialog(agentText("Change local trust?"), isPresented: $confirming) {
            Button(agentText("Confirm"), role: .destructive) {
                let change = operation
                Task { await apply(change) }
            }
        } message: {
            let message = "This affects this device only. The other device keeps its own trust settings."
            Text(agentText(message))
        }
    }

    private func confirm(_ change: Operation) {
        operation = change
        confirming = true
    }

    private func apply(_ operation: Operation) async {
        pairing.stop()
        do {
            switch operation {
            case .revoke: try await pairing.trust.revoke(peer.id)
            case .forget: try await pairing.trust.forget(peer.id)
            case .reset: try await pairing.trust.allowNewPairing(peer.id)
            }
            await control.revoke(peer.id)
            await pairing.refresh()
        } catch { failure = true }
    }
}
