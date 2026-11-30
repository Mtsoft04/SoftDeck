#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
require_xcode
sdk="${SOFTDECK_DOTNET:-dotnet}"
require_tool "$sdk" "Install .NET 10 or set SOFTDECK_DOTNET."
case "${1:-}" in ""|--advisories) ;; *) printf 'Usage: %s [--advisories]\n' "$0" >&2; exit 2 ;; esac

for manifest in "$ROOT_DIR"/Packages/*/Package.swift; do
    swift package --package-path "$(dirname "$manifest")" show-dependencies --format text
done
cd "$ROOT_DIR/Apps/SoftDeck-Windows"
"$sdk" package list --project SoftDeck.Windows.slnx --include-transitive --no-restore
if [[ "${1:-}" == --advisories ]]; then
    "$sdk" restore SoftDeck.Windows.slnx -p:NuGetAudit=true -p:NuGetAuditMode=all
else
    printf 'Dependency inventory only. Use --advisories to query NuGet vulnerability data.\n'
fi
