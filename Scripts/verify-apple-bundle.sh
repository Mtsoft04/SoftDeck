#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
bundle="${1:?APP path required}"
platform="${2:?platform required}"
case "$platform" in
    macos) info="$bundle/Contents/Info.plist"; bin="$bundle/Contents/MacOS"; identifier=com.softmanh.softdeck.agent; macho=MACOS ;;
    iphoneos) info="$bundle/Info.plist"; bin="$bundle"; identifier=com.softmanh.softdeck.ios; macho=IOS ;;
    iphonesimulator) info="$bundle/Info.plist"; bin="$bundle"; identifier=com.softmanh.softdeck.ios; macho=IOSSIMULATOR ;;
    *) exit 2 ;;
esac
plist() { /usr/libexec/PlistBuddy -c "Print :$1" "$info"; }
[[ "$(plist CFBundleIdentifier)" == "$identifier" && "$(plist CFBundleShortVersionString)" == "$SOFTDECK_VERSION" &&
    "$(plist CFBundleVersion)" == "$SOFTDECK_BUILD_NUMBER" ]]
if [[ "$platform" == macos ]]; then
    [[ -s "$bundle/Contents/Resources/PrivacyInfo.xcprivacy" ]]
    plist LSMinimumSystemVersion
else
    [[ -s "$bundle/PrivacyInfo.xcprivacy" ]]
    plist MinimumOSVersion
fi
executable="$bin/$(plist CFBundleExecutable)"
verify_macho() {
    local executable="$1" archs actual
    archs="$(xcrun lipo -archs "$executable")"
    if [[ "$platform" == iphoneos ]]; then [[ "$archs" == arm64 ]] || return 1; fi
    if [[ "$platform" == macos ]]; then
        case "${expected:-}" in
            universal) [[ " $archs " == *' arm64 '* && " $archs " == *' x86_64 '* ]] || return 1 ;;
            arm64|x86_64) [[ "$archs" == "$expected" ]] || return 1 ;;
        esac
    fi
    actual="$(xcrun vtool -show-build "$executable" | awk '$1 == "platform" { print $2 }' | sort -u)"
    [[ "$actual" == "$macho" ]] || { printf 'Unexpected Mach-O platform %s\n' "$actual" >&2; return 1; }
    printf '%s %s\n' "$macho" "$archs"
}
expected="${3:-}"
verify_macho "$executable"
if [[ -d "$bundle/Contents/Frameworks" || -d "$bundle/Frameworks" ]]; then
    while IFS= read -r -d '' embedded; do
        if file -b "$embedded" | grep -q 'Mach-O'; then verify_macho "$embedded"; fi
    done < <(find "$bundle" \( -path '*/Frameworks/*' -o -path '*/PlugIns/*' \) -type f -print0)
fi
if [[ "$platform" == macos ]]; then
    codesign --verify --deep --strict "$bundle"
    codesign -dv --verbose=2 "$bundle" 2>&1 | grep -E '^(Signature=|Authority=|TeamIdentifier=)'
elif [[ "$platform" == iphoneos ]]; then
    [[ ! -e "$bundle/embedded.mobileprovision" ]]
    if codesign -dv "$bundle" >/dev/null 2>&1; then
        printf 'Expected unsigned iPhone app.\n' >&2
        exit 1
    fi
fi
