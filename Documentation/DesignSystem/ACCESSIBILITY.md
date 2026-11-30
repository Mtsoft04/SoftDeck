# Accessibility

Controls use native interaction semantics and a minimum 44 by 44 pt target for buttons on iOS. Inputs keep native focus and keyboard handling. Styles provide a semantic focus outline. Decorative icons are hidden from assistive technologies. Tile titles and state remain available as separate label and value even if the text wraps or truncates visually.

Layouts adapt to large Dynamic Type. Semantics avoid relying on red/green or accent color alone. Focus and status use a mix of text, symbols and borders. Increased Contrast updates the semantic palette. Reduce Motion suppresses custom animation. Use `.sdAnnounce(...)` for a meaningful status change and supply `SDAccessibility` metadata when the visible copy is abbreviated. [Apple accessibility announcements](https://developer.apple.com/documentation/accessibility/accessibilitynotification/announcement)

Verification covers programmatic accessibility labels, values, identifiers and touch targets, and large-text gallery behavior on Simulator. A complete manual VoiceOver, Switch Control and Full Keyboard Access audit remains separate from these automated checks.
