#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
platform=all
mac_arch=universal
windows_arch=both
version="$SOFTDECK_VERSION"
configuration=Release
optional=1
verify=0
output="$ROOT_DIR/Release/v$SOFTDECK_VERSION"
while (( $# )); do
    case "$1" in
        --platform) platform="${2:?platform required}"; shift ;;
        --version) version="${2:?version required}"; shift ;;
        --configuration) configuration="${2:?configuration required}"; shift ;;
        --mac-arch) mac_arch="${2:?macOS architecture required}"; shift ;;
        --windows-arch) windows_arch="${2:?Windows architecture required}"; shift ;;
        --output) output="${2:?output directory required}"; shift ;;
        --skip-optional) optional=0 ;;
        --verify-only) verify=1 ;;
        *) printf 'Usage: %s [--platform all|android|ios|macos|windows] [--version VERSION] [--configuration Release] [--mac-arch universal|arm64|x86_64] [--windows-arch both|arm64|x64] [--output DIRECTORY] [--skip-optional] [--verify-only]\n' "$0" >&2; exit 2 ;;
    esac
    shift
done
[[ "$version" == "$SOFTDECK_VERSION" && "$configuration" == Release ]] || {
    printf 'Version must match Config/Version.xcconfig. This release pipeline uses Release.\n' >&2; exit 2;
}
case "$platform" in all|android|ios|macos|windows) ;; *) exit 2 ;; esac
case "$mac_arch" in universal|arm64|x86_64) ;; *) exit 2 ;; esac
case "$windows_arch" in both|arm64|x64) ;; *) exit 2 ;; esac
require_tool python3 'Install Python 3.'
if [[ "$verify" == 1 ]]; then exec python3 Scripts/release-manifest.py verify "$output"; fi
mkdir -p "$(dirname "$output")" "$SOFTDECK_OUTPUT_DIR/Phase19"
output="$(cd "$(dirname "$output")" && pwd)/$(basename "$output")"
lock="$output.lock"
mkdir "$lock" || exit 1
trap 'rmdir "$lock"' EXIT
[[ ! -e "$output" ]] || { printf 'Output already exists. Choose --output for a new candidate.\n' >&2; exit 1; }
stage="$(mktemp -d "$(dirname "$output")/.softdeck-v$version.XXXXXXXX")"
logs="$(mktemp -d "$SOFTDECK_OUTPUT_DIR/Phase19/release-logs.XXXXXXXX")"
printf 'Build logs are under %s\n' "$logs"
status="$logs/status.tsv"
overall=0
run() {
    local target="$1"; shift
    if [[ "$platform" != all && "$platform" != "$target" ]]; then return; fi
    local result=Passed
    if "$@" >"$logs/$target.log" 2>&1; then result=Passed
    else result=Failed; overall=1; fi
    printf '%s\t%s\n' "$target" "$result" >> "$status"
    printf '%s %s\n' "$target" "$result"
}
android() {
    export SOFTDECK_ANDROID_OUTPUT="$stage/Android"
    Scripts/validate-android-environment.sh && Scripts/test-android.sh && Scripts/build-android.sh all &&
        Scripts/package-apk.sh debug && Scripts/package-apk.sh release && Scripts/package-aab.sh
}
ios() {
    local out="$stage/iOS"
    Scripts/build-ios.sh device Release &&
        Scripts/package-ipa.sh "$SOFTDECK_OUTPUT_DIR/Phase19/iOS/Build/Products/Release-iphoneos/SoftDeck.app" "$out" || return
    if [[ "$optional" == 1 ]]; then
        Scripts/build-ios.sh simulator Release || return
        local simulator="$SOFTDECK_OUTPUT_DIR/Phase19/iOS-iphonesimulator/Build/Products/Release-iphonesimulator/SoftDeck.app"
        local archs archive
        archs="$(xcrun lipo -archs "$simulator/SoftDeck" | sed 's/ /_and_/g')" || return
        archive="$out/SoftDeck-iOS-v$version-simulator-$archs.zip"
        ditto -c -k --keepParent "$simulator" "$archive" || return
        unzip -tq "$archive" || { rm -f "$archive"; return 1; }
    fi
}
macos() {
    local work="$SOFTDECK_OUTPUT_DIR/Phase19/macOS-$mac_arch"
    if [[ "$mac_arch" == universal ]]; then work="$SOFTDECK_OUTPUT_DIR/Phase19/macOS"; fi
    Scripts/build-macos.sh "$mac_arch" Release &&
        Scripts/package-dmg.sh "$work/Build/Products/Release/SoftDeck Agent.app" "$stage/macOS" "$mac_arch" || return
    if [[ "$optional" == 1 ]]; then
        Scripts/package-pkg.sh "$work/Build/Products/Release/SoftDeck Agent.app" "$stage/macOS" "$mac_arch" || return
    fi
}
windows() {
    Scripts/test-windows.sh || return
    local arch flags=0 archs=("$windows_arch")
    if [[ "$windows_arch" == both ]]; then archs=(x64 arm64); fi
    mkdir -p "$stage/Windows" || return
    for arch in "${archs[@]}"; do
        Scripts/build-windows.sh "$arch" Release && Scripts/package-windows.sh "$arch" &&
            cp "$ROOT_DIR/dist/windows-$arch/SoftDeck-Windows-$version-$arch.zip" \
                "$stage/Windows/SoftDeck-Windows-v$version-$arch-portable.zip" || { flags=1; continue; }
        if [[ "${OS:-}" == Windows_NT ]]; then
            pwsh -NoProfile -File Scripts/package-windows.ps1 -Architecture "$arch" -Version "$version" &&
                cp "$ROOT_DIR/dist/windows-$arch/installer/SoftDeck-Windows-v$version-$arch-Setup.exe" "$stage/Windows/" || flags=1
        fi
    done
    return "$flags"
}
if [[ "$platform" == all || "$platform" == ios || "$platform" == macos ]]; then
    if Scripts/test-security.sh >"$logs/security.log" 2>&1; then
        printf 'security\tPassed\n' >> "$status"
    else
        printf 'security\tFailed\n' >> "$status"
        overall=1
    fi
fi
run android android
run ios ios
run macos macos
run windows windows
python3 - "$status" "${OS:-}" > "$logs/status.json" <<'PY'
import json
import sys
from pathlib import Path

status = dict(line.split("\t") for line in Path(sys.argv[1]).read_text().splitlines())
if "windows" in status and sys.argv[2] != "Windows_NT":
    status["windowsInstaller"] = "Blocked: Windows Inno Setup runner required"
print(json.dumps(status))
PY
if [[ "$platform" == all || "$platform" == windows ]]; then
    if [[ "${OS:-}" != Windows_NT ]]; then overall=1; fi
fi
Scripts/generate-sbom.sh "$stage/softdeck-source-sbom.cdx.json" || overall=1
python3 Scripts/release-manifest.py write "$stage" --status "$logs/status.json"
python3 Scripts/release-manifest.py verify "$stage"
mv "$stage" "$output"
printf 'Candidate artifacts under %s\n' "$output"
exit "$overall"
