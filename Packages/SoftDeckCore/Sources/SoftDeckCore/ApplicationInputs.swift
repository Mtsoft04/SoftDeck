import Foundation
import SoftDeckModels

public struct ApplicationClock: Sendable {
    public let now: @Sendable () -> Date

    public init(now: @escaping @Sendable () -> Date) {
        self.now = now
    }

    public static var system: Self {
        Self(now: { Date() })
    }
}

public struct IdentifierGenerator: Sendable {
    private let generate: @Sendable () -> UUID

    public init(generate: @escaping @Sendable () -> UUID) {
        self.generate = generate
    }

    public func next<Tag: Sendable>() -> Identifier<Tag> {
        Identifier(generate())
    }

    public static var random: Self {
        Self(generate: { UUID() })
    }
}

public struct MutationContext: Sendable {
    public let clock: ApplicationClock
    public let identifiers: IdentifierGenerator
    public let events: any EventPublishing

    public init(clock: ApplicationClock, identifiers: IdentifierGenerator, events: any EventPublishing) {
        self.clock = clock
        self.identifiers = identifiers
        self.events = events
    }
}
