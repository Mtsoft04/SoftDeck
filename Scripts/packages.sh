#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

require_tool swift "Install Xcode 16 or later."
case "${1:-}" in
    test|verify) mode="$1" ;;
    *) printf 'Usage: %s {test|verify}\n' "$0" >&2; exit 2 ;;
esac

for manifest in Packages/*/Package.swift; do
    package_dir="$(dirname "$manifest")"
    package_name="$(basename "$package_dir")"
    args=(--package-path "$package_dir" --scratch-path "$SOFTDECK_OUTPUT_DIR/packages/$package_name")
    printf '\n%s\n' "$package_name"
    if [[ "$mode" == verify ]]; then
        swift package "${args[@]}" dump-package >/dev/null
        swift package "${args[@]}" resolve
        swift build "${args[@]}"
    fi
    swift test "${args[@]}"
done
