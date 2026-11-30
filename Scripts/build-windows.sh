#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
root="$ROOT_DIR"
cd "$root/Apps/SoftDeck-Windows"
arch="${1:-}"
configuration="${2:-Release}"
case "$arch" in arm64|x64) ;; *) printf 'Usage: %s [arm64|x64] [Debug|Release]\n' "$0" >&2; exit 2 ;; esac
case "$configuration" in Debug|Release) ;; *) printf 'Expected Debug or Release.\n' >&2; exit 2 ;; esac

sdk="${SOFTDECK_DOTNET:-dotnet}"
if ! command -v "$sdk" >/dev/null; then
    if [[ -x /usr/local/share/dotnet/dotnet ]]; then sdk=/usr/local/share/dotnet/dotnet
    else printf 'Install .NET 10 SDK on the Mac or set SOFTDECK_DOTNET.\n' >&2; exit 1; fi
fi
if ! version="$("$sdk" --version)" || [[ "$version" != 10.* ]]; then
    printf 'SoftDeck requires a .NET 10 SDK. Set SOFTDECK_DOTNET to its executable.\n' >&2
    exit 1
fi
output="$root/dist/windows-$arch/$configuration"
mkdir -p "$output"
temp="$(mktemp -d "$output/.publish.XXXXXXXX")"
lock="$output/.build-lock"
if ! mkdir "$lock"; then
    rm -rf -- "$temp"
    printf 'Another build is publishing to %s.\n' "$output" >&2
    exit 1
fi
trap 'rm -rf -- "$temp"; rmdir -- "$lock"' EXIT
printf 'Publishing for win-%s with .NET SDK %s\n' "$arch" "$version"
if ! "$sdk" publish SoftDeck.Windows.App/SoftDeck.Windows.App.csproj -c "$configuration" -r "win-$arch" \
    --self-contained true -o "$temp/app"; then
    printf 'Publish failed. If WPF cross-targeting is unsupported locally, use the Windows build workflow.\n' >&2
    exit 1
fi
python_exec=python3
if [[ "${OS:-}" == Windows_NT ]]; then python_exec=python; fi
"$python_exec" "$root/Scripts/collect-windows-notices.py" SoftDeck.Windows.App/obj/project.assets.json "$temp/app" "$arch"
"$root/Scripts/verify-artifacts.sh" "$temp/app" "$arch"
cp "$root/Documentation/Windows/VM_TESTING.md" "$temp/app/TESTING.md"
printf 'Version: %s\nRID: win-%s\nConfiguration: %s\nSDK: %s\nSigning: unsigned\n' \
    "$SOFTDECK_VERSION" "$arch" "$configuration" "$version" > "$temp/app/BUILD.txt"
# The publish result becomes visible only after all verification succeeds.
publish="$output/publish"
if [[ -e "$publish" ]]; then
    mv "$publish" "$temp/previous"
fi
if ! mv "$temp/app" "$publish"; then
    [[ ! -e "$temp/previous" ]] || mv "$temp/previous" "$publish"
    exit 1
fi
printf '%s\n' "$publish"
