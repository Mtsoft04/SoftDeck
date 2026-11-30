import AVFoundation
import Network
import Observation
import OSLog
import SoftDeckDesignSystem
import SoftDeckModels
import SoftDeckNetworking
import SoftDeckSecurity
import SwiftUI
import VisionKit

@MainActor
@Observable
final class MobilePairingModel {
    private let dependencies: AppDependencies
    private let logger = Logger(subsystem: "com.softmanh.softdeck.ios", category: "pairing")
    private var decision: AsyncStream<Bool>.Continuation?
    private var activeAttempt: UUID?
    private(set) var review: PairingReview?
    private(set) var paired = false
    private(set) var error: PairingError?
    private(set) var agents: [NearbyPairingAgent] = []
    private(set) var state = "Ready to discover"
    private(set) var networkAvailable: Bool?

    init(dependencies: AppDependencies) {
        self.dependencies = dependencies
    }

    func monitor() async {
        for await available in PairingDiscoveryService().networkAvailability() {
            networkAvailable = available
        }
    }

    func search() async {
        agents = []
        for await event in PairingDiscoveryService().browse() {
            switch event {
            case .starting: state = "Starting discovery"
            case .discovering: state = "Discovering nearby agents"
            case .permissionUnavailable: state = "Local Network access unavailable"
            case .networkUnavailable: state = "Network unavailable"
            case .stopped: state = "Discovery stopped"
            case .failed: state = "Discovery failed"
            case let .results(value): agents = value
            }
        }
    }

    struct Input: Identifiable {
        let id = UUID()
        let invitation: PairingInvitation
        let endpoint: NWEndpoint
        let name: String
    }

    func pair(_ input: Input) async {
        decision?.finish()
        decision = nil
        review = nil
        activeAttempt = input.id
        defer {
            if activeAttempt == input.id {
                activeAttempt = nil
            }
        }
        paired = false
        error = nil
        do {
            let existing = try await dependencies.pairingTrust.list()
            let identity = try await dependencies.pairingIdentity.load(
                name: input.name, platform: .iOS, appVersion: dependencies.configuration.version.version,
                hasExistingTrust: !existing.isEmpty
            )
            let confirm: PairingApproval = { [weak self] review in
                await self?.confirm(review, attempt: input.id) ?? false
            }
            let peer = try await PairingClient().pair(
                endpoint: input.endpoint, invitation: input.invitation, identity: identity,
                trust: dependencies.pairingTrust, approve: confirm
            )
            try Task.checkCancellation()
            if activeAttempt == input.id {
                if peer.platform == .windows, case let .hostPort(.ipv4(address), _) = input.endpoint {
                    dependencies.defaults.set([address.debugDescription, "8271"],
                                              forKey: "softdeck.control.address.\(peer.id.rawValue)")
                }
                paired = true
                logger.info("Pairing trust saved")
            }
        } catch is CancellationError {
            return
        } catch let failure as PairingError {
            if !Task.isCancelled, activeAttempt == input.id {
                error = failure
                logger.notice("Pairing failed: \(failure.rawValue, privacy: .public)")
            }
        } catch {
            if !Task.isCancelled, activeAttempt == input.id {
                self.error = .connectionFailed
            }
        }
    }

    func respond(_ approved: Bool) {
        decision?.yield(approved)
        decision?.finish()
    }

    private func confirm(_ value: PairingReview, attempt: UUID) async -> Bool {
        guard activeAttempt == attempt, !Task.isCancelled else { return false }
        let pending = AsyncStream<Bool>.makeStream(bufferingPolicy: .bufferingNewest(1))
        decision = pending.continuation
        review = value
        defer {
            review = nil
            decision = nil
        }
        for await answer in pending.stream {
            return answer
        }
        return false
    }
}

struct MobilePairingView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scene
    @Environment(\.openURL) private var openURL

    @State private var model: MobilePairingModel
    @State private var discovery: UUID?
    @State private var input: MobilePairingModel.Input?
    @State private var manual = false
    @State private var host = ""
    @State private var port = ""
    @State private var invite = ""
    @State private var validation: PairingError?
    @State private var scanner = false
    @State private var selected: NearbyPairingAgent?
    @AppStorage private var name: String

    init(dependencies: AppDependencies) {
        _model = State(initialValue: MobilePairingModel(dependencies: dependencies))
        _name = AppStorage(wrappedValue: "SoftDeck Mobile", "softdeck.pairing.name", store: dependencies.defaults)
    }

    var body: some View {
        NavigationStack {
            Form {
                if model.paired {
                    Label(localized("Device paired"), systemImage: "checkmark.shield")
                    Text(localized("Trust was saved. The device is disconnected."))
                } else if let review = model.review {
                    verification(review)
                } else if input != nil, model.error == nil {
                    SDSpinner(localized("Connecting or waiting for approval"))
                    Button(localized("Cancel")) { input = nil }
                } else {
                    setup
                }
                if let error = model.error {
                    SDBanner(pairingErrorText(error), tone: .error)
                        .accessibilityIdentifier("pairing-error")
                }
            }
            .sdScreen()
            .navigationTitle(localized("Desktop Agent"))
            .alert(localized("Check Pairing Details"), isPresented: validationPresented, presenting: validation) { _ in
                Button(localized("OK"), role: .cancel) { validation = nil }
            } message: { error in
                Text(pairingErrorText(error))
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(localized("Done")) { dismiss() } }
            }
            .task(id: discovery) {
                if discovery != nil {
                    await model.search()
                }
            }
            .task(id: input?.id) {
                if let input {
                    await model.pair(input)
                }
            }
            .task(id: scene) {
                if scene == .active {
                    await model.monitor()
                }
            }
            .onChange(of: model.networkAvailable) { old, new in
                if old == true, new == false, input != nil {
                    input = nil
                    validation = .networkUnavailable
                }
            }
            .onChange(of: scene) { _, phase in
                if phase == .background {
                    discovery = nil
                    input = nil
                    scanner = false
                }
            }
            .sheet(isPresented: $scanner) {
                PairingQRScanner { value in
                    scanner = false
                    if let value {
                        selected = nil
                        begin(text: value, useManual: false)
                    } else {
                        validation = .invalidInvitation
                    }
                }
                .ignoresSafeArea()
            }
        }
    }

    private var validationPresented: Binding<Bool> {
        Binding(get: { validation != nil }, set: {
            if !$0 {
                validation = nil
            }
        })
    }

    @ViewBuilder
    private var setup: some View {
        Section(localized("Find the Desktop Agent")) {
            Text(localized("Start pairing in the desktop Agent. Scan its QR code or paste its private invitation."))
            Button(localized("Find Nearby Agents")) { discovery = UUID() }
                .accessibilityIdentifier("pairing-discover")
            if discovery != nil {
                Text(localized(model.state))
                if model.agents.isEmpty, model.state == "Discovering nearby agents" {
                    Text(localized("No nearby agents found yet."))
                }
                let settingsURL = URL(string: UIApplication.openSettingsURLString)
                if model.state == "Local Network access unavailable", let settings = settingsURL {
                    Button(localized("Open Settings")) { openURL(settings) }
                }
                ForEach(model.agents) { agent in
                    Button {
                        selected = agent
                    } label: {
                        let icon = selected?.id == agent.id ? "checkmark.circle" : "desktopcomputer"
                        Label(agent.name, systemImage: icon)
                    }
                    .accessibilityHint(localized("Network advertisement. Identity is unverified."))
                }
                Button(localized("Stop Discovery")) { discovery = nil }
            }
            if model.networkAvailable == false {
                Text(localized("Network unavailable"))
            }
            ShareLink(item: diagnostics) {
                Label(localized("Share pairing diagnostics"), systemImage: "square.and.arrow.up")
            }
        }
        Section(localized("Pair with an Invitation")) {
            TextField(localized("Device name"), text: $name)
            Button(localized("Scan QR Code")) {
                Task {
                    guard DataScannerViewController.isSupported,
                          await AVCaptureDevice.requestAccess(for: .video),
                          DataScannerViewController.isAvailable, scene == .active
                    else {
                        validation = .cameraUnavailable
                        return
                    }
                    scanner = true
                }
            }
            .accessibilityIdentifier("pairing-scan")
            SecureField(localized("Invitation text"), text: $invite)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityIdentifier("pairing-invitation")
            Toggle(localized("Manual Connection"), isOn: $manual)
                .accessibilityIdentifier("pairing-manual")
            if manual {
                TextField(localized("Local hostname or IP address"), text: $host)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .accessibilityIdentifier("pairing-host")
                TextField(localized("Port"), text: $port).keyboardType(.numberPad)
                    .accessibilityIdentifier("pairing-port")
            }
            Button(localized("Verify Invitation")) { begin(text: invite, useManual: manual) }
                .accessibilityIdentifier("pairing-verify")
        }
    }

    private var diagnostics: String {
        let path = model.networkAvailable.map { $0 ? "available" : "unavailable" } ?? "unknown"
        let error = (validation ?? model.error)?.rawValue ?? "none"
        return "SoftDeck pairing v1\nDiscovery: \(model.state)\nNetwork: \(path)\nError: \(error)"
    }

    private func verification(_ review: PairingReview) -> some View {
        Section(localized("Verify Device")) {
            Text(review.peer.name)
            Text(review.code).font(.title.monospacedDigit())
                .accessibilityLabel(review.code.map(String.init).joined(separator: " "))
            Text(localized("Compare this code with the desktop Agent. Confirm only if both codes match."))
            Button(localized("Codes Match")) { model.respond(true) }
                .accessibilityIdentifier("pairing-approve")
            Button(localized("Reject"), role: .destructive) { model.respond(false) }
        }
    }

    private func begin(text: String, useManual: Bool) {
        do {
            let typedEndpoint = try useManual ? PairingBonjour.manual(host: host, port: port) : nil
            let invitation = try PairingInvitation(text: text.trimmingCharacters(in: .whitespacesAndNewlines))
            if typedEndpoint == nil, invitation.host == nil, let selected, selected.name != invitation.service {
                throw PairingError.invalidInvitation
            }
            let invitationEndpoint = try invitation.host.map { try PairingBonjour.manual(host: $0, port: "8270") }
            let endpoint = typedEndpoint ?? invitationEndpoint ?? selected?.endpoint
                ?? PairingBonjour.endpoint(name: invitation.service)
            validation = nil
            invite = ""
            discovery = nil
            input = MobilePairingModel.Input(invitation: invitation, endpoint: endpoint, name: name)
        } catch let error as PairingError {
            validation = error
        } catch {
            validation = .invalidInvitation
        }
    }
}

private struct PairingQRScanner: UIViewControllerRepresentable {
    let result: (String?) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(result: result)
    }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.qr])],
            recognizesMultipleItems: false, isHighlightingEnabled: true
        )
        scanner.delegate = context.coordinator
        do { try scanner.startScanning() } catch {
            let result = result
            Task { @MainActor in result(nil) }
        }
        return scanner
    }

    func updateUIViewController(_: DataScannerViewController, context _: Context) {}

    static func dismantleUIViewController(_ controller: DataScannerViewController, coordinator _: Coordinator) {
        controller.stopScanning()
    }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let result: (String?) -> Void
        private var scanned = false

        init(result: @escaping (String?) -> Void) {
            self.result = result
        }

        func dataScanner(
            _ scanner: DataScannerViewController, didAdd added: [RecognizedItem], allItems _: [RecognizedItem]
        ) {
            guard !scanned, case let .barcode(barcode)? = added.first else { return }
            scanned = true
            scanner.stopScanning()
            result(barcode.payloadStringValue)
        }
    }
}

func pairingErrorText(_ error: PairingError) -> String {
    localized("pairing.error.\(error.rawValue)")
}
