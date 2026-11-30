# Testing

Run `Scripts/test-android.sh` for the portable core and Android lint. Run `Scripts/test-android.sh --device` against one authorized Android test target. The connected suite passed on a ZTE Blade A55 running Android 14/API 34. Gradle may uninstall the Debug app during cleanup. Use a test device without Debug app data you need to keep. The Room test covers concurrent writes and preserving the last valid workspace. The UI tests cover creating a profile, persistence, navigation and discovery controls. Check the [Phase 18 report](../PHASE_18_REPORT.md) for coverage gaps.

## Live Android and Mac interoperability

Connect one unlocked Android phone over USB and put both devices on the same LAN. Run `Scripts/test-android-lan.sh --discovery` to exercise Bonjour discovery. If the local network does not deliver service advertisements, run `Scripts/test-android-lan.sh --address MAC_LAN_IP` to exercise the same transport over the Mac's Wi-Fi address. The script installs Debug and its instrumentation, starts an isolated version of the production Swift pairing and control servers, and transfers a generated QR image to the app's private files. The test compares both codes and records the action through a test handler without changing system audio. Normal Android test runs skip this opt-in test.

Run `Scripts/test-windows-mobile-lan.sh MAC_PRIVATE_IPV4` with a USB-connected ZTE or other test phone to exercise the Windows Core protocol on macOS. The test records resource dispatch through a mock, including failed certificate pin, wrong Agent ID, unknown resource and revoked-session behavior. Run the separate Windows VM checklist for native Shell execution. [Windows VM testing](../Windows/VM_TESTING.md).
