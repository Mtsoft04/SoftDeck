# SoftDeck v1.0.0 build report

Build 19 was assembled from the local working tree on 30 November 2026. Git HEAD and a remote are absent. The manifest records a null source commit. The host is macOS 27.2.1 on arm64. Xcode 27.1 build 27A9275 uses iPhoneOS 27.1 and macOS 27.0 SDKs. Android used Temurin JDK 25.0.4.1, Gradle 9.2.0, SDK and Build Tools 36.0.0, and bundletool 1.18.3. Windows cross-publish used .NET SDK 10.0.404 with runtime 10.0.15.

| Platform | Build and verification |
| --- | --- |
| Android | `Scripts/build-android.sh all` built Debug, Staging, Release and the Release AAB. R8 and resource shrinking ran. Verify scripts checked package IDs, version 1.0.0, code 19, API 26 minimum, target 36, permissions, signatures and ABIs. Bundletool checked the actual AAB and its manifest. Staging was built and checked separately. |
| iOS | `Scripts/build-ios.sh device Release` and `Scripts/package-ipa.sh` produced the unsigned arm64 iPhoneOS artifact. A separate Release Simulator build contains x86_64 and arm64 slices. Both declare iOS 17 minimum. |
| macOS | `Scripts/build-macos.sh universal Release` and the DMG and PKG scripts produced arm64 and x86_64 payloads, minimum macOS 14. DMG integrity, read-only mount, English and Vietnamese guides, contents and detach passed. PKG extraction and app verification passed. The app signature is ad-hoc. |
| Windows | `Scripts/build-windows.sh x64 Release` and its arm64 counterpart produced self-contained WPF payloads. PE architecture and required files passed. The ZIPs include NuGet redistribution notices. No Setup EXE or MSI was produced. |

The first Android build encountered a Kotlin DSL import collision. It was corrected and all variants built. The end-to-end build returned nonzero for the missing Windows installer runner after preserving the nine verified outputs. Apple tooling emitted hdiutil deprecation notices and bundletool emitted JDK Unsafe deprecation notices.

## Artifact inventory

All paths are relative to `Release/v1.0.0`. The [manifest](../../Release/v1.0.0/release-manifest.json) is authoritative for SHA-256 and per-artifact runtime status.

| File | Bytes | Signing | SHA-256 |
| --- | ---: | --- | --- |
| `Android/SoftDeck-Android-v1.0.0-debug.apk` | 47175239 | development | `1aed93e588ad8c686b4aab21b8f8bfcbca02807fa224b1629c3f3f19263c5148` |
| `Android/SoftDeck-Android-v1.0.0-unsigned.aab` | 20204724 | unsigned | `c94a7a715f3c93a83651e96474e017d6ef8ede34ca428c3e0077b2d15bfbd666` |
| `Android/SoftDeck-Android-v1.0.0-unsigned.apk` | 34749339 | unsigned | `007cabf1272f4edd15d04e572c9bc005472cbc65a3f49eaaf749124a6a8a24e1` |
| `iOS/SoftDeck-iOS-v1.0.0-simulator-x86_64_and_arm64.zip` | 7808317 | simulator build | `a2d1839764ea41f467363a9c5f8e439e5cbc48257d8507231b776eb6d8b0135e` |
| `iOS/SoftDeck-iOS-v1.0.0-unsigned.ipa` | 3801079 | unsigned | `6a1653d4308ec708a91006a0e0bae3ec79883cb93c2297f2e50584565c8dcf73` |
| `macOS/SoftDeck-macOS-v1.0.0-universal.dmg` | 8443170 | unsigned DMG, ad-hoc app | `f61f6d3001e4bba8043f510dea6bbbb73148ded3d9bd68051c9a06622dc811f5` |
| `macOS/SoftDeck-macOS-v1.0.0-universal.pkg` | 6547384 | unsigned installer | `63d576ad4078977f247b0471f22ff6d7dc70a3d39be04bbd86e1c5211990d414` |
| `Windows/SoftDeck-Windows-v1.0.0-arm64-portable.zip` | 71510861 | unsigned | `91e48ec0e06e62ad93449e95081289d7016d22f24db6a91ae266c0b92968d178` |
| `Windows/SoftDeck-Windows-v1.0.0-x64-portable.zip` | 76598228 | unsigned | `f2e2f7767a8a600caf358a14f1f49b89eb3d31e1e2fb10c91d5b27cef9733dd1` |
