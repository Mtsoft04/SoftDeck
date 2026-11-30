#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
require_xcode
swift test --package-path "$ROOT_DIR/Packages/SoftDeckNetworking"
swift test --package-path "$ROOT_DIR/Packages/SoftDeckCloud" --filter windowsBackupFixtureMatchesAppleEncryptionEnvelope
"$ROOT_DIR/Scripts/test-windows.sh"
