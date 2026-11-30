#!/usr/bin/env bash
# Shared by the verification entry points.
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"
SOFTDECK_OUTPUT_DIR="${SOFTDECK_BUILD_DIR:-$ROOT_DIR/.build-cache}"

SOFTDECK_VERSION="$(awk '$1 == "MARKETING_VERSION" && $2 == "=" { print $3 }' "$ROOT_DIR/Config/Version.xcconfig")"
SOFTDECK_BUILD_NUMBER="$(awk '$1 == "CURRENT_PROJECT_VERSION" && $2 == "=" { print $3 }' "$ROOT_DIR/Config/Version.xcconfig")"

android_release_signing_configured() {
    [[ -n "${SOFTDECK_ANDROID_KEYSTORE:-}" ||
       -f "${SOFTDECK_ANDROID_SIGNING_PROPERTIES:-$ROOT_DIR/Config/AndroidSigning.local.properties}" ]]
}

require_tool() {
    if ! command -v "$1" >/dev/null 2>&1; then
        printf 'Missing %s. %s\n' "$1" "$2" >&2
        exit 1
    fi
}

require_xcode() {
    require_tool xcodebuild "Install Xcode from the App Store and select it using DEVELOPER_DIR."
    require_tool xcrun "Install and open Xcode to complete first-launch setup."
    xcrun --sdk iphoneos --show-sdk-path >/dev/null
    xcrun --sdk iphonesimulator --show-sdk-path >/dev/null
    xcrun --sdk macosx --show-sdk-path >/dev/null
}

ios_destination() {
    require_tool python3 "Install Python 3 with brew install python."
    local devices sdk_version
    sdk_version="$(xcrun --sdk iphonesimulator --show-sdk-version)"
    if ! devices="$(xcrun simctl list devices booted available -j)"; then
        printf 'CoreSimulator could not list booted devices. Check Xcode > Settings > Components.\n' >&2
        return 1
    fi
    local identifier
    identifier="$(printf '%s' "$devices" | python3 "$ROOT_DIR/Scripts/select-simulator.py" "$sdk_version")"
    if [[ -z "$identifier" ]]; then
        if ! devices="$(xcrun simctl list devices available -j)"; then
            printf 'CoreSimulator could not list available devices. Check Xcode > Settings > Components.\n' >&2
            return 1
        fi
        identifier="$(printf '%s' "$devices" | python3 "$ROOT_DIR/Scripts/select-simulator.py" "$sdk_version")"
    fi
    if [[ -z "$identifier" ]]; then
        printf 'No compatible iOS Simulator device. Install a runtime in Xcode > Settings > Components and create an iPhone or iPad.\n' >&2
        return 1
    fi
    printf 'platform=iOS Simulator,id=%s\n' "$identifier"
}
