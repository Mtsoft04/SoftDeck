import Darwin
import Foundation
import SoftDeckModels

public struct IntegrationEndpoint: Sendable {
    public let url: URL
    public let origin: String
    let host: String

    public init(_ value: String) throws {
        guard !value.contains("\\"),
              !value.unicodeScalars.contains(where: CharacterSet.whitespacesAndNewlines.contains),
              let parts = URLComponents(string: value), parts.scheme?.lowercased() == "https",
              parts.user == nil, parts.password == nil, parts.fragment == nil,
              parts.port == nil || parts.port == 443, let name = parts.host?.lowercased(),
              Self.isPublicHostname(name), let url = parts.url
        else { throw IntegrationFailure.blockedEndpoint }

        let sensitive = ["access_token", "api_key", "apikey", "key", "password", "secret", "signature", "token"]
        guard !(parts.queryItems ?? []).contains(where: { sensitive.contains($0.name.lowercased()) }) else {
            throw IntegrationFailure.invalidConfiguration
        }
        self.url = url
        host = name
        origin = "https://\(name)"
    }

    private static func isPublicHostname(_ name: String) -> Bool {
        let labels = name.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2, name.utf8.count <= 253, let suffix = labels.last,
              !["local", "localhost", "internal", "test", "invalid", "onion", "home", "lan"].contains(suffix),
              suffix.utf8.contains(where: { (97 ... 122).contains($0) })
        else { return false }
        return labels.allSatisfy {
            !$0.isEmpty && $0.utf8.count <= 63 && !$0.hasPrefix("-") && !$0.hasSuffix("-")
                && $0.utf8.allSatisfy { (48 ... 57).contains($0) || (97 ... 122).contains($0) || $0 == 45 }
        }
    }

    public static func publicAddress(_ value: String) -> Bool {
        var ipv4 = in_addr()
        if inet_pton(AF_INET, value, &ipv4) == 1 {
            let address = UInt32(bigEndian: ipv4.s_addr)
            let first = address >> 24
            let second = (address >> 16) & 255
            let third = (address >> 8) & 255
            return first > 0 && first < 224 && ![10, 127].contains(first)
                && !(first == 100 && (64 ... 127).contains(second))
                && !(first == 169 && second == 254)
                && !(first == 172 && (16 ... 31).contains(second))
                && !(first == 192 && ((second == 0 && [0, 2].contains(third)) || [88, 168].contains(second)))
                && !(first == 198 && ([18, 19].contains(second) || (second == 51 && third == 100)))
                && !(first == 203 && second == 0 && third == 113)
        }

        var ipv6 = in6_addr()
        guard inet_pton(AF_INET6, value, &ipv6) == 1 else { return false }
        return withUnsafeBytes(of: ipv6) { bytes in
            guard bytes[0] & 224 == 32, !(bytes[0] == 32 && bytes[1] == 2) else { return false }
            if bytes[0] == 32, bytes[1] == 1 {
                return bytes[2] >= 2 && !(bytes[2] == 13 && bytes[3] == 184)
            }
            return !(bytes[0] == 63 && bytes[1] == 255)
        }
    }

    public static func checkDNS(_ endpoint: IntegrationEndpoint) async throws {
        let addresses = await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(returning: resolvedAddresses(endpoint.host))
            }
        }
        try Task.checkCancellation()
        guard !addresses.isEmpty, addresses.allSatisfy(Self.publicAddress) else {
            throw IntegrationFailure.blockedEndpoint
        }
    }

    private static func resolvedAddresses(_ host: String) -> [String] {
        var result: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(host, nil, nil, &result) == 0 else { return [] }
        defer {
            if let result {
                freeaddrinfo(result)
            }
        }
        var addresses: [String] = []
        var cursor = result
        while let current = cursor?.pointee {
            var name = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(current.ai_addr, current.ai_addrlen, &name, socklen_t(name.count),
                              nil, 0, NI_NUMERICHOST) == 0
            else { return [] }
            let octets = name.prefix(while: { $0 != 0 }).map { UInt8(bitPattern: $0) }
            guard let address = String(bytes: octets, encoding: .utf8) else { return [] }
            addresses.append(address)
            cursor = current.ai_next
        }
        return addresses
    }
}
