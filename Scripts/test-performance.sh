#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
require_xcode
swift test --package-path "$ROOT_DIR/Packages/SoftDeckStorage" \
    --filter 'studioMeasuresStableDiffForLargeDecks|measuresReadingPopulatedWorkspaceSummaries'
