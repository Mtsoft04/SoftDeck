# Action validation

The domain schema rejects unknown or missing keys and incorrect types. The macOS local boundary separately validates live Agent eligibility, current inventory membership and bundle identity. The AppKit adapter rejects symlink substitutions, changed bundle identifiers and non-application bundles. Audio validates the percentage before reading hardware and checks whether the active HAL property is writable before setting it.
