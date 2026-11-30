import Foundation
import Network
import SoftDeckSecurity

public enum PairingBonjour {
    public static let type = "_softdeck._tcp"
    public static let domain = "local."

    public static func endpoint(name: String) -> NWEndpoint {
        .service(name: name, type: type, domain: domain, interface: nil)
    }

    public static func manual(host value: String, port rawPort: String) throws -> NWEndpoint {
        var host = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if host.hasPrefix("["), host.hasSuffix("]") {
            host = String(host.dropFirst().dropLast())
        }
        guard !rawPort.isEmpty, rawPort.utf8.allSatisfy({ (48 ... 57).contains($0) }),
              let port = UInt16(rawPort), port > 0, let endpointPort = NWEndpoint.Port(rawValue: port)
        else { throw PairingError.invalidEndpoint }

        if let address = IPv4Address(host), localIPv4(address) {
            return .hostPort(host: .ipv4(address), port: endpointPort)
        }
        if let address = IPv6Address(host), localIPv6(address) {
            return .hostPort(host: .ipv6(address), port: endpointPort)
        }
        let hostname = host.lowercased()
        let name = hostname.hasSuffix(".") ? String(hostname.dropLast()) : hostname
        let labels = name.split(separator: ".", omittingEmptySubsequences: false)
        let letters = Set("abcdefghijklmnopqrstuvwxyz")
        let allowed = letters.union("0123456789-")
        guard name.utf8.count <= 253, labels.count == 1 || labels.last == "local",
              labels.allSatisfy({ label in
                  (1 ... 63).contains(label.count) && label.first != "-" && label.last != "-"
                      && label.allSatisfy(allowed.contains) && label.contains(where: letters.contains)
              })
        else { throw PairingError.invalidEndpoint }
        return .hostPort(host: .name(hostname, nil), port: endpointPort)
    }

    private static func localIPv4(_ address: IPv4Address) -> Bool {
        let bytes = Array(address.rawValue)
        return bytes[0] == 10 || bytes[0] == 127 || (bytes[0] == 172 && (16 ... 31).contains(bytes[1]))
            || (bytes[0] == 192 && bytes[1] == 168) || (bytes[0] == 169 && bytes[1] == 254)
    }

    private static func localIPv6(_ address: IPv6Address) -> Bool {
        let bytes = Array(address.rawValue)
        return address == .loopback || bytes[0] & 0xFE == 0xFC || (bytes[0] == 0xFE && bytes[1] & 0xC0 == 0x80)
    }
}

public struct NearbyPairingAgent: Identifiable, Sendable {
    public let name: String
    public let endpoint: NWEndpoint
    public let compatibleHint: Bool
    public var id: String {
        name
    }
}

public enum PairingDiscoveryEvent: Sendable {
    case starting, discovering, permissionUnavailable, networkUnavailable, stopped, failed
    case results([NearbyPairingAgent])
}

public struct PairingDiscoveryService: Sendable {
    public init() {}

    public func browse() -> AsyncStream<PairingDiscoveryEvent> {
        AsyncStream(bufferingPolicy: .bufferingNewest(8)) { stream in
            let parameters = NWParameters.tcp
            let domain = PairingBonjour.domain
            let target = NWBrowser.Descriptor.bonjourWithTXTRecord(type: PairingBonjour.type, domain: domain)
            let browser = NWBrowser(for: target, using: parameters)
            stream.yield(.starting)
            browser.stateUpdateHandler = { state in
                switch state {
                case .ready: stream.yield(.discovering)
                case .waiting(.dns(-65570)): stream.yield(.permissionUnavailable)
                case .waiting: stream.yield(.networkUnavailable)
                case .failed:
                    stream.yield(.failed)
                    stream.finish()
                case .cancelled:
                    stream.yield(.stopped)
                    stream.finish()
                default: break
                }
            }
            browser.browseResultsChangedHandler = { results, _ in
                let candidates = Set(results.compactMap { result -> String? in
                    guard case let .service(name, type, domain, _) = result.endpoint,
                          type == PairingBonjour.type || type == PairingBonjour.type + ".",
                          domain == PairingBonjour.domain, (1 ... 63).contains(name.utf8.count),
                          !name.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
                    else { return nil }
                    return name
                })
                let peers = candidates.sorted().prefix(32).map { name in
                    let record = results.contains { result in
                        guard case let .service(found, _, _, _) = result.endpoint, found == name,
                              case let .bonjour(txt) = result.metadata else { return false }
                        return txt.dictionary["pv"] == "1" && txt.dictionary["platform"] == "macos"
                    }
                    return NearbyPairingAgent(name: name, endpoint: PairingBonjour.endpoint(name: name),
                                              compatibleHint: record)
                }
                stream.yield(.results(peers))
            }
            stream.onTermination = { _ in browser.cancel() }
            browser.start(queue: DispatchQueue(label: "softdeck.pairing.discovery"))
        }
    }

    public func networkAvailability() -> AsyncStream<Bool> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { stream in
            let monitor = NWPathMonitor()
            monitor.pathUpdateHandler = { stream.yield($0.status == .satisfied) }
            stream.onTermination = { _ in monitor.cancel() }
            monitor.start(queue: DispatchQueue(label: "softdeck.pairing.path"))
        }
    }
}
