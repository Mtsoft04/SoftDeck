# Coding standards

- Keep Swift 6 mode and complete concurrency checks. Use `Sendable` across task boundaries and isolate UI state to `@MainActor`. Use structured concurrency for asynchronous work and handle cancellation before applying UI state.
- Define behavior behind protocols where applications need substitutable dependencies. Assemble live dependencies at the application boundary and inject test implementations directly.
- Keep domain models independent of Apple UI frameworks and keep transport, persistence and platform services behind package boundaries.
- Prefer typed identifiers over raw strings. Treat Codable changes as compatibility decisions once a wire protocol or persistent schema is versioned.
- Use Swift Testing for unit and package tests, XCTest for UI tests, SwiftLint for linting and SwiftFormat for consistent source formatting. Run the same checks locally and in CI.
