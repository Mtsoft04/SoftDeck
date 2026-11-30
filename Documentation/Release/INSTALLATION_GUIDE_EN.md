# SoftDeck v1.0.0 installation

Check the artifact name and its SHA-256 against the release manifest before installing. This collection is a local release candidate.

| Platform | Installation |
| --- | --- |
| Android | The development-signed Debug APK can be installed with `adb install -r <apk>`. Keep the same package ID and signing key for upgrades. The unsigned Release APK requires the maintainer’s release signature. The AAB is an input to a store or bundletool. |
| iOS and iPadOS | The unsigned IPA contains an iPhone device build. Use a legitimate development-signing and provisioning workflow for your device. The separate Simulator ZIP is for CoreSimulator. |
| macOS | Open the DMG and copy the app to a test location or Applications when authorized. The PKG targets Applications and normally requests administrator approval. Developer ID and notarization status are in the manifest. Follow normal Gatekeeper policy. |
| Windows | Choose the native x64 or ARM64 package. When available, run the Setup EXE as the current user. The fallback ZIP contains the complete self-contained WPF app. Extract it before starting `SoftDeck.Windows.exe`. Follow the current Windows security policy. |

For initial pairing, start the Desktop Agent and keep both devices on the same trusted network. See the [quick-start guide](QUICK_START_GUIDE.md) for release-capability limits.
