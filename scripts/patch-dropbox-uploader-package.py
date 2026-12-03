#!/usr/bin/env python3
"""Apply the maintained Dropbox setup launcher to the packaged KPM add-on."""
import json
from pathlib import Path

root = Path("kpm/dropbox-uploader")
source = Path("scripts/Dropbox-Setup.sh")
target = root / "files" / "Dropbox-Setup.sh"
manifest_path = root / "manifest.json"

if not source.is_file() or not target.is_file() or not manifest_path.is_file():
    raise SystemExit("Dropbox uploader package input is missing")

target.write_text(source.read_text(encoding="utf-8"), encoding="utf-8")
manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
if manifest.get("id") != "dropbox-test-uploader":
    raise SystemExit("Unexpected Dropbox package ID")
manifest["version"] = [1, 0, 2]
manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
print("Applied browser-based PKCE setup and set Dropbox uploader version to 1.0.2")
