#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

platform="${1:-all}"
configuration="${2:-Debug}"
case "$platform" in
    all|ios|macos) ;;
    *) printf 'Usage: %s [all|ios|macos] [Debug|Staging|Release]\n' "$0" >&2; exit 2 ;;
esac
case "$configuration" in
    Debug|Staging|Release) ;;
    *) printf 'Unknown configuration: %s\n' "$configuration" >&2; exit 2 ;;
esac
require_xcode

build() {
    local scheme="$1" destination="$2"
    shift 2
    xcodebuild -workspace SoftDeck.xcworkspace -scheme "$scheme" -configuration "$configuration" \
        -destination "$destination" -derivedDataPath "$SOFTDECK_OUTPUT_DIR/$scheme" "$@" build
}

if [[ "$platform" == all || "$platform" == ios ]]; then
    build SoftDeck-iOS 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
fi
if [[ "$platform" == all || "$platform" == macos ]]; then
    if [[ -n "${SOFTDECK_MACOS_DEVELOPMENT_TEAM:-}" ]]; then
        build SoftDeck-macOS 'platform=macOS' \
            -allowProvisioningUpdates -allowProvisioningDeviceRegistration \
            DEVELOPMENT_TEAM="$SOFTDECK_MACOS_DEVELOPMENT_TEAM" 'CODE_SIGN_IDENTITY=Apple Development' \
            CODE_SIGN_ENTITLEMENTS="$ROOT_DIR/Config/SoftDeckAgent.entitlements" PROVISIONING_PROFILE_REQUIRED=YES
    else
        build SoftDeck-macOS 'platform=macOS' CODE_SIGN_IDENTITY=-
    fi
fi
