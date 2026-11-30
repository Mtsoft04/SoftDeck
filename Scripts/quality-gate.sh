#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
case "${1:-}" in ""|--release) ;; *) printf 'Usage: %s [--release]\n' "$0" >&2; exit 2 ;; esac

"$ROOT_DIR/Scripts/scan-secrets.sh"
"$ROOT_DIR/Scripts/lint.sh"
"$ROOT_DIR/Scripts/format.sh" --check

if [[ "${1:-}" == --release ]]; then
    evidence="$ROOT_DIR/Documentation/Testing/release-blockers.tsv"
    if ! awk -F '\t' '
        NR == 1 { if ($1 != "id" || $2 != "status" || $4 != "evidence reference") exit 2; next }
        NF < 3 || ($2 != "open" && $2 != "closed") { invalid = 1; next }
        $2 == "open" { print $1 ": " $3; open = 1 }
        $2 == "closed" && $4 !~ /[^[:space:]]/ { print $1 ": missing evidence reference"; invalid = 1 }
        END { if (NR < 2 || invalid || open) exit 1 }
    ' "$evidence"; then
        printf 'Release gate blocked by open or invalid evidence.\n' >&2
        exit 1
    fi
    "$ROOT_DIR/Scripts/test-regression.sh"
    "$ROOT_DIR/Scripts/audit-dependencies.sh" --advisories
    for arch in arm64 x64; do
        "$ROOT_DIR/Scripts/build-windows.sh" "$arch"
        "$ROOT_DIR/Scripts/package-windows.sh" "$arch"
    done
fi
