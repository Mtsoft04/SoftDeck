public struct SemanticVersion: Equatable, Sendable {
    public let major: UInt16
    public let minor: UInt16
    public let patch: UInt16
    public let prerelease: String?
    public let buildMetadata: String?

    public init(major: UInt16, minor: UInt16, patch: UInt16) {
        self.major = major
        self.minor = minor
        self.patch = patch
        prerelease = nil
        buildMetadata = nil
    }

    public init(_ value: String) throws {
        guard value.utf8.count <= 120 else { throw DomainError.invalidVersion }
        let build = value.split(separator: "+", maxSplits: 1, omittingEmptySubsequences: false)
        let release = (build.first ?? "").split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        let parts = (release.first ?? "").split(separator: ".", omittingEmptySubsequences: false)
        let numbers = parts.compactMap { UInt16($0) }
        guard parts.count == 3, numbers.count == 3,
              zip(parts, numbers).allSatisfy({ $0.0 == String($0.1) }),
              release.count == 1 || Self.isValidSuffix(release[1], allowLeadingZero: false),
              build.count == 1 || Self.isValidSuffix(build[1], allowLeadingZero: true)
        else { throw DomainError.invalidVersion }
        major = numbers[0]
        minor = numbers[1]
        patch = numbers[2]
        prerelease = release.count == 2 ? String(release[1]) : nil
        buildMetadata = build.count == 2 ? String(build[1]) : nil
    }

    private static func isValidSuffix(_ value: Substring, allowLeadingZero: Bool) -> Bool {
        let digits = "0123456789"
        let allowed = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ-" + digits
        return value.split(separator: ".", omittingEmptySubsequences: false).allSatisfy { part in
            guard !part.isEmpty, part.allSatisfy(allowed.contains) else { return false }
            return allowLeadingZero || part.count == 1 || part.first != "0" || !part.allSatisfy(digits.contains)
        }
    }
}

public struct ProtocolVersion: Codable, Comparable, Hashable, Sendable {
    public let major: UInt16
    public let minor: UInt16

    public init(major: UInt16, minor: UInt16) {
        self.major = major
        self.minor = minor
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.major, lhs.minor) < (rhs.major, rhs.minor)
    }
}

public struct TimeoutConfiguration: Equatable, Sendable {
    public let limit: Duration

    public static let connection = Self(validatedLimit: .seconds(5))

    private init(validatedLimit: Duration) {
        limit = validatedLimit
    }

    public init(limit: Duration) throws {
        guard limit > .zero, limit <= .seconds(600) else { throw DomainError.invalidTimeout }
        self.init(validatedLimit: limit)
    }
}

public struct RetryPolicy: Codable, Equatable, Sendable {
    public let maximumRetries: Int
    public let initialDelayMilliseconds: Int
    public let maximumDelayMilliseconds: Int

    public static let disabled = Self(retries: 0, initialDelayMilliseconds: 250, maximumDelayMilliseconds: 2000)

    private init(retries: Int, initialDelayMilliseconds: Int, maximumDelayMilliseconds: Int) {
        maximumRetries = retries
        self.initialDelayMilliseconds = initialDelayMilliseconds
        self.maximumDelayMilliseconds = maximumDelayMilliseconds
    }

    public init(maximumRetries: Int, initialDelayMilliseconds: Int, maximumDelayMilliseconds: Int) throws {
        guard (0 ... 8).contains(maximumRetries), (1 ... 60000).contains(initialDelayMilliseconds),
              (initialDelayMilliseconds ... 60000).contains(maximumDelayMilliseconds)
        else { throw DomainError.invalidRetry }
        self.init(
            retries: maximumRetries, initialDelayMilliseconds: initialDelayMilliseconds,
            maximumDelayMilliseconds: maximumDelayMilliseconds
        )
    }

    private enum CodingKeys: String, CodingKey {
        case maximumRetries, initialDelayMilliseconds, maximumDelayMilliseconds
    }

    public init(from decoder: any Decoder) throws {
        let data = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(maximumRetries: data.decode(Int.self, forKey: .maximumRetries),
                      initialDelayMilliseconds: data.decode(Int.self, forKey: .initialDelayMilliseconds),
                      maximumDelayMilliseconds: data.decode(Int.self, forKey: .maximumDelayMilliseconds))
    }

    public func delay(forRetry retry: Int) -> Duration? {
        guard retry >= 1, retry <= maximumRetries else { return nil }
        let delay = initialDelayMilliseconds * (1 << (retry - 1))
        return .milliseconds(min(delay, maximumDelayMilliseconds))
    }
}

public struct ExecutionPolicy: Equatable, Sendable {
    public let timeout: TimeoutConfiguration
    public let retry: RetryPolicy?

    public init(timeout: TimeoutConfiguration, retry: RetryPolicy? = nil) {
        self.timeout = timeout
        self.retry = retry
    }
}
