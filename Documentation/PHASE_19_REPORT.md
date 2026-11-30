# Phase 19 — SoftDeck v1.0.0 local release candidate

**Status: incomplete.** The verified local collection contains nine artifacts. Native Windows installer output, production Android release signing, and Apple Release Desktop Control remain blocked. The manifest marks each artifact's actual signing and runtime status.

## Audit and versioning

The Phase 01–18.11 reports and current app entry points establish native Android, iOS, macOS Agent/Studio and Windows WPF implementations. The audit reviewed the workspace, build variants, signing inputs, Phase 17 release blockers, authenticated protocol and Resource Binding, Room/SwiftData and Supabase migrations, dependencies, licenses and existing CI. Git has no HEAD or configured remote, so work-tree artifacts have no source commit. Source modifications were kept in the working tree.

`Config/Version.xcconfig` now defines 1.0.0 and build 19. Android, Xcode, Windows assembly/file metadata, package names, installer and manifest read that source. Protocol, database and portable configuration versions remain independently versioned. The iOS workspace builds the `SoftDeck-iOS` scheme and the integrated Agent/Studio uses `SoftDeck-macOS`.

## Delivery and runtime gates

- Android Debug is development-signed and upgraded on the physical ZTE. The Release APK and AAB are unsigned because release signing inputs are absent. Validation includes R8, Android metadata, artifact signatures where applicable, bundletool and current dependency advisories.
- iOS has a verified unsigned arm64 device IPA and a separate dual-architecture Simulator archive. The Simulator app launched, and three Simulator UI cases passed. The signed Debug app passed physical iPhone fixture acceptance. Release Apple builds maintain the pre-existing remote-control gate.
- macOS has a verified Universal DMG and PKG. The application is ad-hoc signed and the candidate has no Developer ID or notarization. A separate Debug native test opened a generated local file through NSWorkspace.
- Windows x64 and ARM64 publish archives contain the self-contained WPF payload and redistributable notices. The Inno Setup definition and PowerShell verification are present. Windows CI dispatch and fetch require a reachable approved repository and committed revision. No Setup EXE, MSI or native VM verification is claimed.
- Five Swift suites, the Windows portable suite, Android core and lint, two physical Android UI tests, a physical Room test, four LAN fixture client/target combinations, and local PostgreSQL 18 migration and RLS tests passed. Remaining Phase 17 issues such as production LAN readiness, Cloud isolation on a configured environment, HTTP DNS/transport policy and distribution hardening still apply.

## Automation and source inventory

Added central version configuration, Apple build and package scripts, release orchestration, format checks, manifest generation, Windows installer source and retrieval, and the release candidate workflow. Updated existing Android packaging and signing checks, WPF version metadata, Windows CI, baseline environment validation and SBOM collection. Release documentation covers installation in English and Vietnamese, signing, troubleshooting, known limitations and the release checklist. No repository commit, public publication or deployment was performed.

## Repository owner dependencies

Windows installer generation requires an approved remote and committed revision on the Windows runner. Signed Android Release upgrades require the retained release identity. Apple distribution requires the appropriate maintained signing and provisioning setup. Production readiness requires a reviewed Apple Release pairing and control path with native acceptance.

[Build report](Release/BUILD_REPORT.md) · [Test report](Release/TEST_REPORT.md) · [Việt ngữ](Release/INSTALLATION_GUIDE_VI.md) · [Release manifest](../Release/v1.0.0/release-manifest.json).
