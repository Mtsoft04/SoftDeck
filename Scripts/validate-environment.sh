#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

require_tool git "Install the Xcode command line tools with xcode-select --install."
require_tool swift "Install Xcode 16 or later."
require_tool swiftlint "Run brew install swiftlint."
require_tool swiftformat "Run brew install swiftformat."
require_xcode

sw_vers
uname -m
df -h "$ROOT_DIR"
xcode-select -p
for tool in hdiutil pkgbuild productbuild codesign ditto shasum lipo; do
    command -v "$tool" || { printf 'Missing Apple packaging tool %s\n' "$tool" >&2; exit 1; }
done
if ! "$ROOT_DIR/Scripts/validate-android-environment.sh"; then
    printf 'Android prerequisites are incomplete.\n' >&2
    exit 1
fi
dotnet_tool="${SOFTDECK_DOTNET:-dotnet}"
require_tool "$dotnet_tool" "Install .NET 10 SDK or set SOFTDECK_DOTNET."
"$dotnet_tool" --version
if command -v gh >/dev/null; then gh --version | sed -n '1p'; else printf 'Optional gh is unavailable.\n'; fi
if [[ -n "${SOFTDECK_BUNDLETOOL_JAR:-}" ]]; then java -jar "$SOFTDECK_BUNDLETOOL_JAR" version; fi
xcodebuild -version
swift_version="$(swift --version)"
printf '%s\n' "$swift_version"
if ! [[ "$swift_version" =~ Swift[[:space:]]version[[:space:]][6-9][0-9]*\. ]]; then
    printf 'Swift 6 or later is required. Select an Xcode 16+ installation.\n' >&2
    exit 1
fi
xcodebuild -showsdks
git --version
if command -v brew >/dev/null 2>&1; then
    brew --version
fi
swiftlint version
swiftformat --version
xcrun simctl list devices available
ios_destination
