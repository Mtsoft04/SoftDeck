# Version management

`Config/Version.xcconfig` is the version source. v1.0.0 uses build number 19, raising the Android version code from 18 and the Apple bundle version from 1. Windows assembly version is 1.0.0.0 and file version is 1.0.0.19. Android and Windows read the same source directly. Installer compilation rejects mismatched versions.

The wire protocol, Room and SwiftData schemas and cloud migration identifiers keep their own compatibility rules. Set the Win32 file build and Android upgrade numbers monotonically. Confirm the last distributed build number before increasing it for a later release.
