# Menu bar and windows

The native menu includes version, local lifecycle, connected device count, verified permission count and available capability count. It can open the Dashboard, show a selected sidebar destination, open Settings, control the local lifecycle or quit.

The Dashboard is a single SwiftUI Window scene with a native split view and eight typed destinations. Settings uses macOS Settings both as an independent scene and as a Dashboard destination. The Dock preference selects the supported AppKit regular or accessory activation policy. The static bundle starts as a menu-bar agent. macOS can delay Dock updates, and policy changes can affect the active window or menu bar. The status item remains the entry point.
