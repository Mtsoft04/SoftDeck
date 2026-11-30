import SwiftUI

public struct SDAccessibility: Equatable, Sendable {
    public let label: String
    public let hint: String
    public let value: String
    public let identifier: String

    public init(label: String, hint: String = "", value: String = "", identifier: String = "") {
        self.label = label
        self.hint = hint
        self.value = value
        self.identifier = identifier
    }
}

public extension View {
    func sdAccessibility(_ metadata: SDAccessibility) -> some View {
        modifier(SDAccessibilityModifier(metadata: metadata))
    }

    func sdAnnounce(_ message: String?) -> some View {
        onChange(of: message) { _, value in
            guard let value, !value.isEmpty else { return }
            AccessibilityNotification.Announcement(value).post()
        }
    }
}

private struct SDAccessibilityModifier: ViewModifier {
    let metadata: SDAccessibility

    func body(content: Content) -> some View {
        let labeled = content.accessibilityLabel(Text(metadata.label))
            .accessibilityHint(Text(metadata.hint))
            .accessibilityValue(Text(metadata.value))
        if metadata.identifier.isEmpty {
            labeled
        } else {
            labeled.accessibilityIdentifier(metadata.identifier)
        }
    }
}
