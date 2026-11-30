#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
sdk="${SOFTDECK_DOTNET:-dotnet}"
require_tool "$sdk" "Install .NET 10 or set SOFTDECK_DOTNET."
cd "$ROOT_DIR/Apps/SoftDeck-Windows"
"$sdk" run --project SoftDeck.Windows.Tests -c Release
printf 'Portable tests complete. Windows runtime verification uses Documentation/Windows/VM_TESTING.md.\n'
