# Development setup

## Install and select the tools

Use macOS with Xcode 16.4 or newer. Install Xcode, open it to complete first-launch setup and install an iOS runtime in **Xcode > Settings > Components**. Create an iPhone or iPad simulator in **Window > Devices and Simulators** if necessary. [Apple Xcode downloads](https://developer.apple.com/xcode/)

If your shell uses a different Xcode installation, set its developer directory for that shell.

```sh
export DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer"
```

If Git is missing, run `xcode-select --install` and complete the installer. If Homebrew is missing, install it using the following command and follow the printed PATH instructions. [Homebrew installation](https://brew.sh/)

```sh
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
brew install swiftlint swiftformat
```

Xcode supplies Swift and normally provides `python3` through its command line tools. Install Python with `brew install python` if the Simulator selection script reports it missing. Use `Scripts/validate-environment.sh` to list tool versions, SDKs, installed devices and the default destination.

## Build and verify

| Command | Purpose |
| --- | --- |
| `Scripts/build.sh all` | Debug builds for iOS Simulator and macOS |
| `Scripts/build.sh ios Staging` | iOS Simulator build using Staging metadata |
| `Scripts/build.sh macos Release` | macOS build using Release metadata |
| `Scripts/packages.sh verify` | Parse, resolve, build and test each Swift package |
| `Scripts/test.sh all` | Run package, iOS unit and UI, and macOS unit and UI tests |
| `Scripts/test.sh ios` | Run the iOS tests only |
| `Scripts/test.sh macos` | Run the Agent tests only |
| `Scripts/lint.sh` | Run SwiftLint |
| `Scripts/format.sh --check` | Check SwiftFormat without editing files |
| `Scripts/format.sh` | Format Swift sources in place |

The Simulator selector prefers a compatible booted device. It then selects an available device on the newest installed runtime supported by the active SDK and prioritizes iPhone when the runtime is the same. Set `SOFTDECK_IOS_DESTINATION='platform=iOS Simulator,id=<UDID>'` to test a specific device from `xcrun simctl list devices available`. Set `SOFTDECK_BUILD_DIR` to override the default `.build-cache/` output directory. Use the default or another non-symlinked path for local macOS UI tests. The tests need a macOS desktop session.

The GitHub Actions workflow uses the ARM64 `macos-15` image and selects Xcode 16.4 for compilation. Its jobs run the same scripts and require no team or production signing secrets. [GitHub runner image inventory](https://github.com/actions/runner-images/blob/main/images/macos/macos-15-arm64-Readme.md)

## Configuration and signing

| Configuration | Environment | Minimum log level | Diagnostics flag |
| --- | --- | --- | --- |
| Debug | development | debug | YES |
| Staging | staging | info | YES |
| Release | production | error | NO |

The three configurations include `Config/Base.xcconfig`, which defines app names, identifiers, version and build number. Each can load an ignored `Config/Local.xcconfig` and an optional configuration-specific override such as `Config/Staging.local.xcconfig`. The diagnostics flag is available as metadata for consumers and currently grants no capabilities.

Simulator and local verification builds require no Apple Developer Team. To run on a physical iPhone or enable signing for distribution, use **Signing & Capabilities** or set these overrides in `Config/Local.xcconfig`. Use identifiers that belong to your team.

```xcconfig
DEVELOPMENT_TEAM = YOUR_TEAM_ID
SOFTDECK_IOS_BUNDLE_IDENTIFIER = com.example.softdeck.ios
SOFTDECK_AGENT_BUNDLE_IDENTIFIER = com.example.softdeck.agent
```

Xcode can manage development signing after you add your Apple account and choose a valid team. Distribution requires the appropriate Apple signing identity and, for macOS outside the App Store, the relevant Developer ID and notarization workflow. Use the workspace schemes' Run configuration selector to launch with Staging settings.
