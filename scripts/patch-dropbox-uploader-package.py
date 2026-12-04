#!/usr/bin/env python3
"""Patch the Dropbox KPM add-on: one visible setup launcher, private helpers."""
import json
from pathlib import Path

root = Path("kpm/dropbox-uploader")
source = Path("scripts/Dropbox-Setup.sh")
target = root / "files" / "Dropbox-Setup.sh"
manifest_path = root / "manifest.json"
install_path = root / "install.sh"
uninstall_path = root / "uninstall.sh"

required = [
    source, target, manifest_path, install_path, uninstall_path,
    root / "files" / "Dropbox-Test-Upload.sh",
    root / "files" / "dropbox-test-upload.sh",
]
missing = [str(path) for path in required if not path.is_file()]
if missing:
    raise SystemExit("Dropbox uploader package input is missing: " + ", ".join(missing))

target.write_text(source.read_text(encoding="utf-8"), encoding="utf-8")

# Keep only the bookmark-creating setup launcher in Documents. The upload
# scripts remain available, but live under Documents/.royalroadtools so they
# do not clutter the user's visible file list.
install_script = r'''#!/bin/sh
set -eu

DOCS="/mnt/us/documents"
INTERNAL="$DOCS/.royalroadtools"
HELPERS="$INTERNAL/dropbox-uploader"
TEMP_SETUP="$DOCS/.Dropbox-Setup.sh.new.$$"

say() { printf '%s\n' "$*"; }
fail() { say "Dropbox uploader install failed: $1" >&2; exit 1; }

[ -s "files/Dropbox-Setup.sh" ] || fail "the bookmark setup script is missing"
[ -s "files/Dropbox-Test-Upload.sh" ] || fail "the upload launcher is missing"
[ -s "files/dropbox-test-upload.sh" ] || fail "the upload helper is missing"

mkdir -p "$DOCS" "$INTERNAL" "$HELPERS"
chmod 700 "$INTERNAL" "$HELPERS"

cp "files/Dropbox-Setup.sh" "$TEMP_SETUP" || fail "could not stage Dropbox-Setup.sh"
chmod 755 "$TEMP_SETUP" || fail "could not set setup script permissions"
mv -f "$TEMP_SETUP" "$DOCS/Dropbox-Setup.sh" || fail "could not install Dropbox-Setup.sh"

cp "files/Dropbox-Test-Upload.sh" "$HELPERS/Dropbox-Test-Upload.sh" || fail "could not install the private upload launcher"
cp "files/dropbox-test-upload.sh" "$HELPERS/dropbox-test-upload.sh" || fail "could not install the private upload helper"
chmod 700 "$HELPERS/Dropbox-Test-Upload.sh" "$HELPERS/dropbox-test-upload.sh"

# Remove the old duplicate visible launchers left by versions 1.0.0–1.0.2.
rm -f "$DOCS/Dropbox-Test-Upload.sh" "$DOCS/dropbox-test-upload.sh"

say "Installed one visible Dropbox file: Documents/Dropbox-Setup.sh"
say "Upload helper files are kept in Documents/.royalroadtools/dropbox-uploader/"
'''

uninstall_script = r'''#!/bin/sh
DOCS="/mnt/us/documents"
if [ "${1:-}" = "upgrade" ]; then
    exit 0
fi

# Remove only this add-on's visible launchers and private helper files.
rm -f "$DOCS/Dropbox-Setup.sh" "$DOCS/Dropbox-Test-Upload.sh" "$DOCS/dropbox-test-upload.sh" "$DOCS/Dropbox-Setup.log"
rm -f "$DOCS/.royalroadtools/dropbox-uploader/Dropbox-Test-Upload.sh" \
      "$DOCS/.royalroadtools/dropbox-uploader/dropbox-test-upload.sh"
rmdir "$DOCS/.royalroadtools/dropbox-uploader" 2>/dev/null || true

# Preserve the private Dropbox authorization file and all unrelated user data.
'''

install_path.write_text(install_script, encoding="utf-8")
uninstall_path.write_text(uninstall_script, encoding="utf-8")
install_path.chmod(0o755)
uninstall_path.chmod(0o755)

manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
if manifest.get("id") != "dropbox-test-uploader":
    raise SystemExit("Unexpected Dropbox package ID")
manifest["version"] = [1, 0, 7]
# Keep embedded package metadata consistent with the KPM repository index.
manifest["dependencies"] = []
manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
print("Patched Dropbox add-on 1.0.7: dependency-free manifest aligned with KPM index; startup-safe diagnostics; native LIPC bookmark request; one visible setup launcher.")
