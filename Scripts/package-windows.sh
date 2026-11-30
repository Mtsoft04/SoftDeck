#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
root="$ROOT_DIR"
arch="${1:-}"
case "$arch" in arm64|x64) ;; *) printf 'Usage: %s [arm64|x64]\n' "$0" >&2; exit 2 ;; esac
output="$root/dist/windows-$arch/Release"
lock="$output/.build-lock"
if ! mkdir "$lock"; then
    printf 'Build output is unavailable or in use at %s.\n' "$output" >&2
    exit 1
fi
trap 'rmdir -- "$lock"' EXIT
"$root/Scripts/verify-artifacts.sh" "$output/publish" "$arch"
archive="SoftDeck-Windows-${SOFTDECK_VERSION}-$arch.zip"
python_exec=python3
if [[ "${OS:-}" == Windows_NT ]]; then python_exec=python; fi
"$python_exec" - "$output" "$archive" <<'PY'
import hashlib
from pathlib import Path
import sys
import tempfile
import zipfile

output = Path(sys.argv[1])
target = output.parent / sys.argv[2]
with tempfile.TemporaryDirectory(dir=output) as work:
    archive = Path(work) / target.name
    payload = output / "publish"
    with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as z:
        for entry in sorted(payload.rglob("*")):
            if entry.is_file():
                z.write(entry, entry.relative_to(payload))
    with zipfile.ZipFile(archive) as z:
        bad = z.testzip()
        if bad is not None:
            raise SystemExit(f"Invalid ZIP member: {bad}")
    checksum = hashlib.sha256()
    with archive.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            checksum.update(block)
    receipt = archive.with_suffix(".zip.sha256")
    receipt.write_text(f"{checksum.hexdigest()}  {target.name}\n", encoding="ascii")
    archive.replace(target)
    receipt.replace(target.with_suffix(".zip.sha256"))
    print(target)
PY
