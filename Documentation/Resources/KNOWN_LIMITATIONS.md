# Known limitations

- Windows has a QR and private IPv4 route for authenticated resource control. Native phone-to-Windows Shell verification, Windows DNS-SD discovery, native Deck Editor acceptance in a Windows VM, resource event delivery, and installed application indexing remain open.
- Automatic Bonjour discovery from the ZTE test phone did not complete in the current LAN environment. Both mobile apps support a private IPv4 route. Windows QR carries the address, while the Mac exposes separate pairing and control ports.
- iOS and Android follow published revisions in the foreground. Android keeps the copy read-only. iOS keeps local edits when an incoming revision conflicts. Android can author and run local ordered resource Macros. Full Apple Macro interoperability, including transferring Studio Macro definitions, conditions and loops, remains open.
- Shortcuts and aliases, script execution, custom executable arguments, system settings, Open With and graceful Close are not implemented. macOS supports app bundles but not arbitrary standalone executables. Windows supports locally selected EXEs with checksum validation.
- Resource favorites, recents, templates, continuous availability, platform-independent icons for every resource, security-scoped bookmarks, enriched cloud merge and signed distribution are pending.
