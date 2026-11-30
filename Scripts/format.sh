#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

require_tool swiftformat "Run brew install swiftformat."
case "${1:-}" in
    "") swiftformat Apps Packages --cache ignore ;;
    --check) swiftformat Apps Packages --lint --cache ignore ;;
    *) printf 'Usage: %s [--check]\n' "$0" >&2; exit 2 ;;
esac
