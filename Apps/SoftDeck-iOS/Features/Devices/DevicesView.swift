import SoftDeckDesignSystem
import SoftDeckModels
import SoftDeckSecurity
import SwiftUI

struct DevicesView: View {
    let model: LibraryModel
    let navigation: AppNavigation
    @State private var devices: [Device]?
    @State private var failed = false
    @State private var paired: [PairedDevice] = []
    @State private var trustError = false

    var body: some View {
        List {
            SDConnectionIndicator(state: model.home.sessionState,
                                  label: localized(SDConnectionPresentation(state: model.home.sessionState).label))
            if failed {
                let message = localized("Try loading the local device list again.")
                let retry: () -> Void = { Task { await load() } }
                SDErrorState(localized("Unable to load devices"), message: message,
                             retryLabel: localized("Try Again"), retry: retry)
            } else if let devices {
                if devices.isEmpty, paired.isEmpty {
                    let message = localized("Start pairing on your Mac to add a trusted device.")
                    SDEmptyState(localized("No known devices"), message: message,
                                 symbol: "desktopcomputer")
                        .accessibilityIdentifier("devices-empty")
                }
                ForEach(devices) { device in
                    NavigationLink(value: AppRoute.deviceDetail(device.id)) {
                        LocalDeviceCard(device: device)
                    }
                }
            } else {
                SDSpinner(localized("Loading devices"))
            }
            ForEach(paired) { peer in
                PairedMobileDevice(peer: peer, store: model.dependencies.pairingTrust,
                                   control: model.control, refresh: loadTrust)
            }
            if trustError {
                SDBanner(localized("Trusted devices could not be loaded"), tone: .error)
            }
            Button(localized("Add Device")) { navigation.present(.pairing) }.accessibilityIdentifier("devices-add")
            Button(localized("Desktop Agent Information")) { navigation.present(.agentSetup) }
            MobileControlPanel(control: model.control)
        }
        .sdScreen()
        .navigationTitle(localized("Devices"))
        .task {
            await load()
            await loadTrust()
        }
        .onChange(of: navigation.modal?.id) { old, new in
            if old == "pairing", new == nil {
                Task { await loadTrust() }
            }
        }
    }

    private func loadTrust() async {
        do {
            paired = try await model.dependencies.pairingTrust.list()
            model.control.restoreSelection(from: paired)
            trustError = false
        } catch is CancellationError {
            return
        } catch {
            trustError = true
        }
    }

    private func load() async {
        do {
            let result = try await model.dependencies.services.devices.listKnownDevices()
            try Task.checkCancellation()
            devices = result
            failed = false
        } catch is CancellationError {
            return
        } catch {
            model.dependencies.logger.record(.localOperationFailed)
            failed = true
        }
    }
}

struct DeviceDetail: View {
    let id: DeviceID
    let model: LibraryModel
    @State private var device: Device?
    @State private var loaded = false

    var body: some View {
        Group {
            if let device {
                LocalDeviceCard(device: device)
                    .padding(SDSpacing.standard.rawValue)
            } else if loaded {
                SDEmptyState(localized("Device unavailable"), message: localized("This device is no longer available."))
            } else {
                SDSpinner(localized("Loading devices"))
            }
        }
        .sdScreen()
        .navigationTitle(localized("Device"))
        .task(id: id) {
            do {
                let value = try await model.dependencies.repositories.devices.device(id: id)
                try Task.checkCancellation()
                device = value
                loaded = true
            } catch is CancellationError {
                return
            } catch {
                model.dependencies.logger.record(.localOperationFailed)
                loaded = true
            }
        }
    }
}

private struct LocalDeviceCard: View {
    let device: Device

    var body: some View {
        let presentation = SDDevicePresentation(device: device, state: .disconnected)
        return SDDeviceCard(presentation, statusLabel: localized("Disconnected"))
    }
}

struct AgentInformationView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: SDSpacing.standard.rawValue) {
                    let hint = "Pair the Mac, start Control Service, and allow audio commands for this session."
                    let message = localized(hint)
                    SDBanner(localized("Connection unavailable"), message: message, tone: .information)
                    SDSection(localized("Desktop Agent Requirements")) {
                        let status = "Open Devices in the macOS Agent."
                        let future = " Enable pairing to show a private invitation."
                        Text(localized(status + future))
                        Text(localized("You can create and edit decks offline today."))
                    }
                }
                .padding(SDSpacing.standard.rawValue)
                .frame(maxWidth: SDSize.readableWidth)
            }
            .sdScreen()
            .navigationTitle(localized("Desktop Agent"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(localized("Done")) { dismiss() } }
            }
        }
    }
}

private struct PairedMobileDevice: View {
    enum Change { case revoke, forget, reset }

    let peer: PairedDevice
    let store: PairingTrustStore
    let control: MobileControlModel
    let refresh: () async -> Void
    @State private var name = ""
    @State private var host = ""
    @State private var port = ""
    @State private var addressResult: String?
    @State private var change = Change.revoke
    @State private var confirming = false
    @State private var failure = false

    var body: some View {
        DisclosureGroup(peer.name) {
            LabeledContent(localized("Trust"), value: localized("pairing.trust.\(peer.status.rawValue)"))
            let state = control.selected == peer.id ? control.phase.rawValue : "Disconnected"
            Text(localized(state))
            LabeledContent(localized("Platform"), value: peer.peer.platform.rawValue)
            LabeledContent(localized("Version"), value: peer.peer.applicationVersion)
            LabeledContent(localized("Paired"), value: peer.pairedAt.formatted(date: .abbreviated, time: .omitted))
            Text(peer.peer.fingerprint.map { String(format: "%02x", $0) }.joined())
                .font(.caption.monospaced()).textSelection(.enabled)
            TextField(localized("Device name"), text: $name)
            Button(localized("Rename")) {
                Task {
                    do {
                        try await store.rename(peer.id, to: name)
                        await refresh()
                    } catch { failure = true }
                }
            }
            if peer.status == .trusted {
                if control.enabled {
                    let switching = control.busy && control.selected != peer.id
                    let title = switching ? "Switch Agent" : "Connect"
                    Button(localized(title)) {
                        if switching {
                            control.switchTo(peer)
                        } else {
                            control.connect(peer)
                        }
                    }
                    .disabled(control.busy && !switching)
                    .accessibilityIdentifier("control-connect")
                }
                DisclosureGroup(localized("Manual control address")) {
                    TextField(localized("Local IPv4 address"), text: $host)
                        .keyboardType(.decimalPad)
                    TextField(localized("Control port"), text: $port)
                        .keyboardType(.numberPad)
                    Button(localized("Save address")) {
                        do {
                            try control.saveControlAddress(host: host, port: port, for: peer.id)
                            addressResult = "Address saved. Reconnect to use it."
                        } catch {
                            addressResult = "Enter a local IPv4 address and the Agent's control port."
                        }
                    }
                    Button(localized("Clear address")) {
                        control.clearControlAddress(for: peer.id)
                        host = ""
                        port = ""
                        addressResult = nil
                    }
                    if let addressResult { Text(localized(addressResult)) }
                }
                Button(localized("Revoke Trust"), role: .destructive) { confirm(.revoke) }
                Button(localized("Forget Locally"), role: .destructive) { confirm(.forget) }
            } else {
                Button(localized("Allow New Pairing")) { confirm(.reset) }
            }
            if failure {
                Text(localized("Could not update trust"))
            }
        }
        .onAppear {
            let address = control.controlAddress(for: peer.id)
            host = address?.host ?? ""
            port = address?.port ?? ""
        }
        .confirmationDialog(localized("Change local trust?"), isPresented: $confirming) {
            Button(localized("Confirm"), role: .destructive) {
                let operation = change
                Task { await apply(operation) }
            }
        } message: {
            Text(localized("This affects this device only. The other device keeps its own trust settings."))
        }
    }

    private func confirm(_ operation: Change) {
        change = operation
        confirming = true
    }

    private func apply(_ operation: Change) async {
        do {
            switch operation {
            case .revoke: try await store.revoke(peer.id)
            case .forget: try await store.forget(peer.id)
            case .reset: try await store.allowNewPairing(peer.id)
            }
            control.clearControlAddress(for: peer.id)
            control.trustChanged(peer.id)
            await refresh()
        } catch { failure = true }
    }
}
