# SoftDeck v1.0.0 test report

| Test | Status | Evidence |
| --- | --- | --- |
| Android unit tests and lint | Passed | Six portable core tests and lint. Release lint and minification completed during the build. |
| Windows portable test suite | Passed | 13 tests of registry, Deck publishing, lifecycle, protocol and backup contracts. |
| Swift security, networking, action, cloud and storage suites | Passed | 115 tests. The secret scan passed. Networking covered TLS-bound proof, trust, malformed messages and revocation. |
| Dependency security | Passed | Strict Android runtime dependency verification and OSV lookup found zero advisories across 153 Maven coordinates. NuGet reported no known findings in its configured feed. |
| Android physical upgrade and startup | Passed | ZTE Blade A55 Debug build 18 upgraded to 19 with `adb install -r`. Installed APK SHA-256 matched. Cold launch took 4,388 ms. |
| Android physical UI | Passed | Two cases verified profile persistence across relaunch, Devices and Settings navigation, scan start and stop, and local identity display. Earlier accessibility action taps timed out on scan and identity. The assertions passed using Compose semantics. |
| Android physical Room persistence | Passed | Isolated in-memory Room writes serialized and an invalid transaction preserved the previous workspace. |
| Android Release APK runtime | Blocked | Release output is unsigned. The AAB container is not directly installable. |
| iOS Release Simulator installation | Passed | Release simulator app installed and launched in a newly created iPhone 17 simulator. This is separate from the device IPA. |
| iOS Simulator UI | Passed | Three Debug UI cases exercised onboarding and relaunch, Deck editing and persistence, and Vietnamese and theme settings. |
| iOS unsigned Release IPA installation | Blocked | Requires valid code signing and provisioning. |
| macOS native resource opening | Passed | Debug XCTest used the production NSWorkspace adapter to open a generated TXT after registration and approval. The suite passed 12 tests. |
| macOS DMG and PKG inspection | Passed | DMG verified, mounted read-only and detached. PKG was expanded and its app passed bundle and signature checks. |
| macOS candidate upgrade and app installation | Not Run | Existing host app and data were preserved. Intel runtime was not tested. |
| Windows Setup EXE and native VM | Blocked | No connected compiler runner or installer in this checkout. Native Windows Shell dispatch, upgrade and uninstall still need acceptance. |
| PostgreSQL migration and RLS | Passed | PostgreSQL 18 in a disposable container with networking disabled applied the migration. The test exercised owner permissions, idempotent commit, stale revision rejection, isolation between accounts and anonymous denial. |
| Hosted Supabase integration | Not Run | The local PostgreSQL uses fixture auth roles and claims. No hosted project was contacted. |
| Public distribution checks | Not Applicable | The target is a local candidate. |

The release integrity check passed for every artifact. A second check rejected a deliberately modified IPA in a temporary directory.

## Resource Binding over LAN

The LAN fixtures run on the Mac and use the application protocol with controlled launch handlers. Native macOS opening was tested separately.

| Client and target | Status | Evidence |
| --- | --- | --- |
| Android Debug to macOS Swift fixture | Passed | QR image decoding, matching codes, direct IPv4, pin mismatch, authenticated WSS, Studio Deck, resource validation, dispatch and revocation. |
| Android Debug to Windows Core fixture | Passed | Paired over IPv4, rejected the wrong Agent or resource, downloaded a Deck, dispatched Macro steps in order, and rejected the revoked peer. |
| iPhone Debug to macOS Swift fixture | Passed | Signed Debug iPhone build paired, followed two Deck revisions and dispatched an approved resource. All 18 device unit tests passed. |
| iPhone Debug to Windows Core fixture | Passed | Signed Debug iPhone connected, decoded the Windows Deck and dispatched its binding. All 18 device tests passed. |
| Native Windows Shell from Android or iOS | Blocked | Windows Core fixture evidence does not cover a Windows installer, WPF process or Shell effect. |
| Broad Bonjour and unsupported resource combinations | Not Run | Direct IPv4 was used in the current Android regression. Native camera capture and the full resource type matrix remain open. |
