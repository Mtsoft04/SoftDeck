#!/usr/bin/env bash
set -euo pipefail
python_exec=python3
if [[ "${OS:-}" == Windows_NT ]]; then python_exec=python; fi
"$python_exec" - "${1:?publish directory required}" "${2:?arm64 or x64 required}" <<'PY'
from pathlib import Path
import struct
import sys

root = Path(sys.argv[1])
machine = {"arm64": 0xAA64, "x64": 0x8664}[sys.argv[2]]
files = ("SoftDeck.Windows.exe", "SoftDeck.Windows.dll", "SoftDeck.Windows.Core.dll",
         "SoftDeck.Windows.runtimeconfig.json", "SoftDeck.Windows.deps.json", "coreclr.dll", "hostfxr.dll",
         "PresentationFramework.dll", "WindowsBase.dll", "System.Windows.Forms.dll")
for name in files:
    file = root / name
    if not file.is_file() or file.stat().st_size == 0:
        raise SystemExit(f"Missing artifact: {name}")
for name in ("SoftDeck.Windows.exe", "coreclr.dll", "hostfxr.dll"):
    with (root / name).open("rb") as f:
        header = f.read(64)
        if len(header) != 64 or header[:2] != b"MZ":
            raise SystemExit(f"Invalid executable header: {name}")
        f.seek(struct.unpack_from("<I", header, 60)[0])
        if f.read(4) != b"PE\0\0" or f.read(2) != struct.pack("<H", machine):
            raise SystemExit(f"Unexpected architecture for {name}: wanted {sys.argv[2]}")
print(f"Verified self-contained WPF file inventory and {sys.argv[2]} PE headers.")
PY
