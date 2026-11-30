#!/usr/bin/env python3
"""Copy redistribution notices from resolved NuGet package directories."""
import json
from pathlib import Path
import sys

assets_path, output, architecture = sys.argv[1:]
assets = json.loads(Path(assets_path).read_text())
package_folders = [Path(folder) for folder in assets["packageFolders"]]
runtime_names = {
    f"Microsoft.NETCore.App.Runtime.win-{architecture}",
    f"Microsoft.WindowsDesktop.App.Runtime.win-{architecture}",
}
packages = {tuple(item.split("/", 1)) for item, record in assets["libraries"].items()
            if record["type"] == "package"}
for framework in assets["project"]["frameworks"].values():
    for item in framework.get("downloadDependencies", []):
        if item["name"] in runtime_names:
            packages.add((item["name"], item["version"].strip("[]").split(",")[0].strip()))
if not runtime_names <= {name for name, _ in packages}:
    raise SystemExit("Windows runtime notices could not be resolved.")

output_dir = Path(output) / "ThirdPartyNotices"
output_dir.mkdir()
for name, version in sorted(packages):
    relative = Path(name.lower()) / version.lower()
    cached = next((folder / relative for folder in package_folders if (folder / relative).is_dir()), None)
    if cached is None:
        raise SystemExit(f"Missing NuGet package {name}/{version}")
    notices = [path for path in cached.iterdir() if path.is_file() and
               path.name.lower().split(".")[0] in {"license", "notice", "third-party-notices"}]
    if not notices:
        raise SystemExit(f"Missing redistribution notice in {name}/{version}")
    target = output_dir / f"{name}-{version}"
    target.mkdir()
    for notice in notices:
        (target / notice.name).write_bytes(notice.read_bytes())
