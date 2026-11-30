import CryptoKit
import dnssd
import Foundation
import Network
import SoftDeckModels

public enum ControlDiscovery {
    public static let serviceType = "_softdeck-ws._tcp"

    static func serviceName(for id: DeviceID) -> String {
        let input = Data(("SoftDeck control name v1 " + id.rawValue.uuidString.lowercased()).utf8)
        let hint = SHA256.hash(data: input).prefix(6).map { String(format: "%02x", $0) }.joined()
        return "SoftDeck Control " + hint
    }

    public static func resolve(_ id: DeviceID) async throws -> NWEndpoint {
        let expected = serviceName(for: id)
        return try await ControlDeadline.run(.seconds(6), failure: .endpointNotFound) {
            let browser = NWBrowser(for: .bonjour(type: serviceType, domain: "local."), using: .tcp)
            defer { browser.cancel() }
            for try await endpoint in browse(browser, expectedName: expected) {
                try Task.checkCancellation()
                return try await WebSocketServiceResolver().resolve(endpoint)
            }
            throw ControlFailure.endpointNotFound
        }
    }

    public static func manualIPv4(host: String, port: String) throws -> NWEndpoint {
        guard case let .hostPort(.ipv4(address), tcpPort) = try PairingBonjour.manual(host: host, port: port),
              let url = URL(string: "wss://\(address.debugDescription):\(tcpPort.rawValue)/")
        else { throw ControlFailure.protocolMismatch }
        return .url(url)
    }

    private static func browse(
        _ browser: NWBrowser, expectedName: String
    ) -> AsyncThrowingStream<NWEndpoint, any Error> {
        AsyncThrowingStream(bufferingPolicy: .bufferingNewest(1)) { events in
            browser.browseResultsChangedHandler = { results, _ in
                if let endpoint = results.first(where: { result in
                    guard case let .service(name, _, _, _) = result.endpoint else { return false }
                    return name == expectedName
                })?.endpoint {
                    events.yield(endpoint)
                }
            }
            browser.stateUpdateHandler = { state in
                switch state {
                case .waiting(.dns(-65570)), .failed:
                    events.finish(throwing: ControlFailure.networkUnavailable)
                case .cancelled: events.finish()
                default: break
                }
            }
            browser.start(queue: DispatchQueue(label: "softdeck.control.discovery"))
        }
    }

    static func webSocketURL(host: String, port: UInt16) -> URL? {
        // The resolver accepts only qualified mDNS targets. The resulting URL is a routing hint.
        let name = host.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        guard name.hasSuffix(".local"), name.utf8.count <= 253, port > 0 else { return nil }
        let labels = name.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.allSatisfy({ label in
            (1 ... 63).contains(label.utf8.count) &&
                label.utf8.allSatisfy { (97 ... 122).contains($0) || (48 ... 57).contains($0) || $0 == 45 }
        }) else { return nil }
        var parts = URLComponents()
        parts.scheme = "wss"
        parts.host = name + "."
        parts.port = Int(port)
        parts.path = "/"
        return parts.url
    }
}

@MainActor
private final class WebSocketServiceResolver {
    private final class Callback: Sendable {
        let response = AsyncStream<URL>.makeStream(bufferingPolicy: .bufferingNewest(1))
    }

    func resolve(_ endpoint: NWEndpoint) async throws -> NWEndpoint {
        guard case let .service(name, type, domain, interface) = endpoint else { throw ControlFailure.endpointNotFound }
        var reference: DNSServiceRef?
        let callback = Callback()
        let context = Unmanaged.passUnretained(callback).toOpaque()
        let index = UInt32(clamping: interface?.index ?? 0)
        let status = DNSServiceResolve(&reference, 0, index, name, type, domain,
                                       Self.receive, context)
        guard status == kDNSServiceErr_NoError, let reference else { throw ControlFailure.endpointNotFound }
        defer {
            DNSServiceRefDeallocate(reference)
            withExtendedLifetime(callback) {}
        }
        guard DNSServiceSetDispatchQueue(reference, .main) == kDNSServiceErr_NoError else {
            throw ControlFailure.endpointNotFound
        }
        for await url in callback.response.stream {
            try Task.checkCancellation()
            return .url(url)
        }
        try Task.checkCancellation()
        throw ControlFailure.endpointNotFound
    }

    private nonisolated static let receive: DNSServiceResolveReply = { _, _, _, error, _, host, port, _, _, context in
        guard let context else { return }
        let target = error == kDNSServiceErr_NoError ? host.flatMap { String(validatingCString: $0) } : nil
        let url = target.flatMap { ControlDiscovery.webSocketURL(host: $0, port: UInt16(bigEndian: port)) }
        let callback = Unmanaged<Callback>.fromOpaque(context).takeUnretainedValue()
        if let url {
            callback.response.continuation.yield(url)
        }
        callback.response.continuation.finish()
    }
}
