# Resource testing

- Run `swift test --package-path Packages/SoftDeckNetworking` for the wire shape, locator injection, replay and cross-session checks.
- Run the macOS unit target for registry approval, stable relink and persistence. Set `TEST_RUNNER_SOFTDECK_TEST_NATIVE_RESOURCE=1` on an Xcode test invocation to enable the test that opens a generated text file through NSWorkspace.
- Use `Scripts/test-android-lan.sh --address MAC_LAN_IP` with a physical phone. The test reads a QR, pairs, verifies the approved resource catalog and a Studio Deck revision, rejects an unknown resource and opens the matching ID through a test handler. It also tests pin mismatch, audio authorization and revocation.
- Use `Scripts/test-ios-resource-lan.sh IPHONE_DEVICE_ID MAC_LAN_IPV4` to run the signed iPhone suite with isolated pairing and the same test resource fixture.
- Run `Scripts/test-windows.sh` for the portable Windows tests. Run `Scripts/test-windows-mobile-lan.sh MAC_PRIVATE_IPV4` on the Mac with a physical USB Android phone to verify pinned pairing, Windows Deck decoding, owner checks, ordered Android Macro dispatch and revocation using the Windows Core listener and a test launch handler.
- In a Windows VM, launch the ARM64 app, register and share a generated TXT in Resource Library, pair each phone with the Windows QR and open the file from each phone. Confirm Notepad displays the expected contents. Repeat with a disabled resource, revocation and Emergency Stop. [Windows VM checklist](../Windows/VM_TESTING.md).

Runtime results for actual devices and launch modes are recorded in the [phase report](../PHASE_18_11_REPORT.md).
