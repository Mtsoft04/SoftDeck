# SoftDeck

SoftDeck includes a native iPhone and iPad controller, a macOS menu bar companion, an evaluation Windows Agent, and a native Android development build. The Android build provides an offline workspace, encrypted local backup and LAN service discovery. Android and iOS can open approved resources through the macOS development Agent. The Windows development Agent has a local Resource Library, QR pairing and authenticated control of explicitly shared resources. See the Phase 18.11 report for runtime coverage.

## v1.0.0 local candidate

Run `Scripts/build-all.sh --version 1.0.0` for locally supported outputs. The release directory reports the checksums and signing state. The Windows Setup EXE needs a Windows CI run. [Phase 19 status](Documentation/PHASE_19_REPORT.md) · [Build system](Documentation/Release/BUILD_SYSTEM.md) · [Cài đặt](Documentation/Release/INSTALLATION_GUIDE_VI.md).

## Get started

1. Open [SoftDeck.xcworkspace](SoftDeck.xcworkspace) in Xcode 16.4 or newer.
2. Run **SoftDeck-iOS** on an installed iPhone or iPad simulator.
3. Run **SoftDeck-macOS** on **My Mac**, then click the grid icon in the menu bar.

The minimum deployment targets are iOS 17 and macOS 14. The targets use Swift 6 language mode with complete concurrency checking.

```sh
Scripts/validate-environment.sh
Scripts/lint.sh
Scripts/format.sh --check
Scripts/packages.sh verify
Scripts/build.sh all
Scripts/test.sh all
```

See [development setup](Documentation/DEVELOPMENT_SETUP.md) for tools, configuration and signing, and [the Phase 02 report](Documentation/PHASE_02_REPORT.md) for verification results. The [Phase 01 report](Documentation/PHASE_01_REPORT.md) records the baseline.

- [Discovery and pairing](Documentation/Networking/README.md)
- [Phase 06 verification](Documentation/PHASE_06_REPORT.md)
- [Phase 07 communication and verification](Documentation/PHASE_07_REPORT.md)
- [Macro and automation engine](Documentation/Macros/README.md)
- [Phase 11 verification](Documentation/PHASE_11_REPORT.md)
- [HTTP and AI integrations](Documentation/Integrations/README.md)
- [Phase 12 verification](Documentation/PHASE_12_REPORT.md)
- [Declarative plugins](Documentation/Plugins/README.md)
- [Phase 13 verification](Documentation/PHASE_13_REPORT.md)
- [SoftDeck Studio](Documentation/Studio/README.md)
- [Phase 14 verification](Documentation/PHASE_14_REPORT.md)
- [Phase 15 Cloud & Backup](Documentation/Cloud/README.md)
- [Phase 15 verification](Documentation/PHASE_15_REPORT.md)
- [Windows Agent evaluation build](Documentation/Windows/README.md)
- [Phase 16 verification](Documentation/PHASE_16_REPORT.md)
- [Phase 09–16 physical iPhone acceptance](Documentation/PHASE_09_16_ACCEPTANCE.md)
- [Phase 17 security assessment and test evidence](Documentation/PHASE_17_REPORT.md)
- [Android development build and installation](Documentation/Android/README.md)
- [Phase 18 verification and remaining acceptance gates](Documentation/PHASE_18_REPORT.md)
- [Desktop resource launcher and Phase 18.11 verification](Documentation/PHASE_18_11_REPORT.md)
- [Profiles and folders](Documentation/Profiles/README.md)
- [Phase 10 verification](Documentation/PHASE_10_REPORT.md)
- [Visual Deck Editor](Documentation/DeckEditor/README.md)
- [Phase 09 editor verification](Documentation/PHASE_09_REPORT.md)
- [Phase 08 local action engine](Documentation/PHASE_08_REPORT.md)
- [macOS Agent guide](Documentation/macOS/README.md)
- [Phase 05 verification](Documentation/PHASE_05_REPORT.md)
- [iOS app guide](Documentation/iOS/README.md)
- [Phase 04 verification](Documentation/PHASE_04_REPORT.md)
- [Design System](Documentation/DesignSystem/README.md)
- [Phase 03 verification](Documentation/PHASE_03_REPORT.md)
- [Architecture](Documentation/ARCHITECTURE.md)
- [Project structure](Documentation/PROJECT_STRUCTURE.md)
- [Coding standards](Documentation/CODING_STANDARDS.md)
- [Security guidelines](Documentation/SECURITY_GUIDELINES.md)
- [Roadmap](Documentation/ROADMAP.md)
