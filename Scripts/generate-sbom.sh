#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
require_tool python3 "Install Python 3."
output="${1:-$ROOT_DIR/dist/softdeck-source-sbom.cdx.json}"
python3 - "$ROOT_DIR" "$output" <<'PY'
import json
from pathlib import Path
import re
import sys

root = Path(sys.argv[1])
output = Path(sys.argv[2])
version = re.search(r"^MARKETING_VERSION\s*=\s*(\S+)", (root / "Config/Version.xcconfig").read_text(), re.M)[1]
components = {}
for manifest in sorted(root.glob("Packages/*/Package.swift")):
    name = manifest.parent.name
    reference = f"softdeck:swift:{name}"
    components[reference] = {"bom-ref": reference, "type": "library", "name": name, "version": version}
for project in sorted(root.glob("Apps/SoftDeck-Windows/*/*.csproj")):
    reference = f"softdeck:dotnet:{project.stem}"
    components[reference] = {"bom-ref": reference, "type": "application", "name": project.stem, "version": version}
    assets = project.parent / "obj/project.assets.json"
    if assets.is_file():
        for item, definition in json.loads(assets.read_text())["libraries"].items():
            if definition["type"] != "package":
                continue
            name, revision = item.rsplit("/", 1)
            ref = f"pkg:nuget/{name}@{revision}"
            components[ref] = {"bom-ref": ref, "type": "library", "name": name, "version": revision, "purl": ref}
android_runtime = root / "Apps/SoftDeck-Android/app/build/reports/release-runtime-coordinates.txt"
if android_runtime.is_file():
    for line in android_runtime.read_text().splitlines():
        group, artifact, revision = line.split(":", 2)
        ref = f"pkg:maven/{group}/{artifact}@{revision}"
        components[ref] = {"bom-ref": ref, "type": "library", "group": group, "name": artifact,
                           "version": revision, "purl": ref}
document = {
    "bomFormat": "CycloneDX",
    "specVersion": "1.6",
    "version": 1,
    "metadata": {
        "component": {"type": "application", "name": "SoftDeck", "version": version},
        "properties": [{"name": "softdeck:inventory-scope", "value": "local source packages and available restore metadata"}],
    },
    "components": list(components.values()),
}
output.parent.mkdir(parents=True, exist_ok=True)
output.write_text(json.dumps(document, indent=2) + "\n")
print(output)
PY
