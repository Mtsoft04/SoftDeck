# Platform compatibility

| Area | API | Availability |
| --- | --- | --- |
| Launch and running applications | AppKit | Built for macOS 14+ |
| Default output audio | Core Audio HAL | Main output property must exist and be writable |
| iPhone and iPad | Existing Deck and Phase 07 connectivity | Remote commands remain disabled |
| Signed distribution | Keychain, local network, optional platform permissions | Requires separate signed device validation |

No new entitlements are required for the current local operations. Signed distribution, sandbox application-launch behavior, and device-specific audio behavior remain unverified.
