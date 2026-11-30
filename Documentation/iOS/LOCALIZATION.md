# Localization

`Apps/SoftDeck-iOS/Resources/Localizable.xcstrings` supplies English and Vietnamese shell copy. Localized values include navigation, onboarding, settings, connection states, editor messages, recovery feedback and spoken labels. Code identifiers, routes, device identifiers and user-managed content keep their original values. Starter templates use the current app language when seeded. Their stored names and titles keep that language until the user edits them.

Use the system's per-app language preference in iOS Settings under Apps → SoftDeck. iOS can require a second preferred language to show the language picker. Xcode scheme language or the XCTest launch overrides can exercise English and Vietnamese on a simulator. Dynamic numeric values use locale-aware formatting. Debug gallery copy follows the existing Design System gallery.
