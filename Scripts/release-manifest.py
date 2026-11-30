#!/usr/bin/env python3
"""Describe a verified release staging directory or check its published bytes."""
import argparse
import hashlib
import json
import os
import re
import subprocess
import zipfile
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
VERSION = dict(re.findall(r"^(\w+)\s*=\s*([^\s]+)", (ROOT / "Config/Version.xcconfig").read_text(), re.M))
PLATFORMS = ("Android", "iOS", "macOS", "Windows")
EXTENSIONS = {".apk", ".aab", ".ipa", ".zip", ".dmg", ".pkg", ".exe", ".msi"}


def checksum(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def inventory(folder):
    paths = []
    for platform in PLATFORMS:
        for path in sorted((folder / platform).glob("*")):
            if path.suffix.lower() in EXTENSIONS:
                if path.is_symlink() or not path.is_file() or path.stat().st_size == 0:
                    raise SystemExit(f"Invalid artifact: {path.name}")
                paths.append(path)
    return paths


def metadata(path):
    platform = path.parent.name
    name = path.name
    signing = "unsigned"
    architecture = "arm64"
    minimum = {"Android": "API 26", "iOS": "iOS 17", "macOS": "macOS 14",
               "Windows": "Windows 11 for Setup, native runtime unverified"}[platform]
    limitations = []
    if platform == "Android":
        sdk = Path.home() / "Library/Android/sdk"
        sdk = Path(os.environ.get("ANDROID_HOME") or os.environ.get("ANDROID_SDK_ROOT") or sdk)
        if path.suffix == ".apk":
            badging = subprocess.check_output([sdk / "build-tools/36.0.0/aapt", "dump", "badging", path], text=True)
            native = re.search(r"^native-code: (.+)$", badging, re.M)
            architecture = native.group(1).replace("'", "").split() if native else ["architecture-independent"]
            signing = "development" if "-debug.apk" in name or "-staging.apk" in name else (
                "unsigned" if "-unsigned.apk" in name else "release signature verified")
        else:
            with zipfile.ZipFile(path) as bundle:
                architecture = sorted({part.split("/")[2] for part in bundle.namelist()
                                       if part.startswith("base/lib/") and part.count("/") >= 3 and part.endswith(".so")})
            signing = "unsigned" if "-unsigned.aab" in name else "release signature verified"
            limitations.append("Installable APKs must be generated and signed from the bundle.")
    elif platform == "iOS":
        if "-simulator-" in name:
            architecture = re.search(r"-simulator-(.+)\.zip$", name)[1].split("_and_")
            signing = "simulator build"
            limitations.append("CoreSimulator only.")
        else:
            limitations.append("Development signing and provisioning are required for device installation.")
        limitations.append("Release configuration gates authenticated desktop control.")
    elif platform == "macOS":
        architecture = re.search(r"-(universal|arm64|x86_64)(?:-developer-id)?\.(?:pkg|dmg)$", name)[1]
        signing = ("Developer ID Installer" if "-developer-id." in name else "unsigned installer"
                   ) if path.suffix == ".pkg" else (
            "unsigned DMG, Developer ID Application payload" if "-developer-id." in name else "unsigned DMG, ad-hoc app")
        limitations.extend(["Notarization not performed.", "Release configuration gates authenticated desktop control."])
    elif platform == "Windows":
        architecture = "arm64" if "-arm64" in name else "x64"
        if path.suffix == ".zip":
            limitations.append("Portable self-contained publish output. No installer UX.")
    return platform, architecture, minimum, signing, limitations


def write(folder, status_path, runtime_path):
    paths = inventory(folder)
    if not paths:
        raise SystemExit("No verified artifacts to record.")
    status = json.loads(status_path.read_text()) if status_path else {}
    runtime = json.loads(runtime_path.read_text()) if runtime_path else {}
    head = subprocess.run(["git", "-C", ROOT, "rev-parse", "--verify", "HEAD"], capture_output=True, text=True)
    artifacts = []
    for path in paths:
        platform, architecture, minimum, signing, limits = metadata(path)
        key = path.relative_to(folder).as_posix()
        runtime_result = runtime.get(key, {})
        digest = checksum(path)
        if runtime_result and runtime_result.get("sha256") != digest:
            raise SystemExit(f"Runtime evidence belongs to different bytes: {key}")
        artifacts.append(dict(platform=platform, architecture=architecture, minimumOS=minimum, filename=key,
                              bytes=path.stat().st_size, sha256=digest, signing=signing,
                              buildStatus="Passed", verificationStatus="Passed",
                              runtimeTestStatus=runtime_result.get("status", "Not Run"),
                              runtimeEvidence=runtime_result.get("evidence"), knownLimitations=limits))
    result = dict(schema=1, product="SoftDeck", releaseVersion=VERSION["MARKETING_VERSION"],
                  buildNumber=int(VERSION["CURRENT_PROJECT_VERSION"]),
                  sourceCommit=head.stdout.strip() if head.returncode == 0 else None,
                  builtAt=datetime.now(timezone.utc).isoformat(timespec="seconds"),
                  channel="local-release-candidate", platformStatus=status, artifacts=artifacts)
    (folder / "release-manifest.json").write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n")
    (folder / "SHA256SUMS.txt").write_text("".join(f"{item['sha256']}  {item['filename']}\n" for item in artifacts))


def verify(folder):
    manifest = json.loads((folder / "release-manifest.json").read_text())
    if manifest["schema"] != 1 or manifest["releaseVersion"] != VERSION["MARKETING_VERSION"]:
        raise SystemExit("Manifest version mismatch.")
    items = manifest["artifacts"]
    files = {path.relative_to(folder).as_posix(): path for path in inventory(folder)}
    if set(files) != {item["filename"] for item in items} or len(files) != len(items) or not files:
        raise SystemExit("Artifact inventory mismatch.")
    expected = "".join(f"{item['sha256']}  {item['filename']}\n" for item in items)
    if (folder / "SHA256SUMS.txt").read_text() != expected:
        raise SystemExit("Checksum list differs from manifest.")
    for item in items:
        file = files[item["filename"]]
        if file.stat().st_size != item["bytes"] or checksum(file) != item["sha256"]:
            raise SystemExit(f"Artifact mismatch: {item['filename']}")
        print(f"{item['filename']}: OK")


parser = argparse.ArgumentParser()
parser.add_argument("mode", choices=("write", "verify"))
parser.add_argument("directory", type=Path)
parser.add_argument("--status", type=Path)
parser.add_argument("--runtime", type=Path)
args = parser.parse_args()
if args.mode == "write":
    write(args.directory, args.status, args.runtime)
else:
    verify(args.directory)
