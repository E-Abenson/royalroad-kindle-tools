#!/usr/bin/env python3
"""Build private Dropbox support files for KPP uploads and the KOReader plugin."""
import json
from pathlib import Path

root = Path("kpm/dropbox-uploader")
source = Path("scripts/Dropbox-Setup.sh")
target = root / "files" / "Dropbox-Setup.sh"
manifest_path = root / "manifest.json"
install_path = root / "install.sh"
uninstall_path = root / "uninstall.sh"
auto_upload_source = Path("scripts/dropbox-auto-upload.sh")
auto_upload_target = root / "files" / "dropbox-auto-upload.sh"

required = [
    source, target, manifest_path, install_path, uninstall_path,
    auto_upload_source, Path("scripts/Dropbox-PC-Authorize.ps1"),
    Path("scripts/Dropbox-PC-Authorize.cmd"),
]
missing = [str(path) for path in required if not path.is_file()]
if missing:
    raise SystemExit("Private Dropbox support input is missing: " + ", ".join(missing))

# The configuration importer and auto-uploader are kept as private helpers.
# The old interactive test launcher/helper are deliberately removed.
target.write_text(source.read_text(encoding="utf-8"), encoding="utf-8")
auto_upload_target.write_text(auto_upload_source.read_text(encoding="utf-8"), encoding="utf-8")
for retired in ("Dropbox-Test-Upload.sh", "dropbox-test-upload.sh"):
    (root / "files" / retired).unlink(missing_ok=True)

install_script = r'''#!/bin/sh
set -eu

DOCS="/mnt/us/documents"
INTERNAL="$DOCS/.royalroadtools"
HELPERS="$INTERNAL/dropbox-uploader"
TEMP_SETUP="$HELPERS/.Dropbox-Setup.sh.new.$$"
TEMP_AUTO="$HELPERS/.dropbox-auto-upload.sh.new.$$"

say() { printf '%s\n' "$*"; }
fail() {
  rm -f "$TEMP_SETUP" "$TEMP_AUTO"
  say "Private Dropbox support install failed: $1" >&2
  exit 1
}

[ -s "files/Dropbox-Setup.sh" ] || fail "the private configuration importer is missing"
[ -s "files/dropbox-auto-upload.sh" ] || fail "the automatic report uploader is missing"
mkdir -p "$DOCS" "$INTERNAL" "$HELPERS" || fail "could not create the private helper folder"
[ ! -L "$INTERNAL" ] && [ ! -L "$HELPERS" ] || fail "refusing to write through a symbolic link"
chmod 700 "$INTERNAL" "$HELPERS" || fail "could not secure the private helper folder"

cp "files/Dropbox-Setup.sh" "$TEMP_SETUP" || fail "could not stage the configuration importer"
cp "files/dropbox-auto-upload.sh" "$TEMP_AUTO" || fail "could not stage the automatic report uploader"
chmod 700 "$TEMP_SETUP" "$TEMP_AUTO" || fail "could not secure the private helper scripts"
mv -f "$TEMP_SETUP" "$HELPERS/Dropbox-Setup.sh" || fail "could not install the private configuration importer"
mv -f "$TEMP_AUTO" "$HELPERS/dropbox-auto-upload.sh" || fail "could not install the automatic report uploader"

# Remove the old visible setup/test scripts and their log. Retain the shared
# authorization file, which is used by both automatic KPP uploads and KOReader.
rm -f "$DOCS/Dropbox-Setup.sh" "$DOCS/Dropbox-Setup.log" \
  "$DOCS/Dropbox-Test-Upload.sh" "$DOCS/dropbox-test-upload.sh"
# Remove obsolete private test-only helpers from earlier package versions.
rm -f "$HELPERS/Dropbox-Test-Upload.sh" "$HELPERS/dropbox-test-upload.sh"

# Once the private configuration is present, remove stray visible copies of
# the one-time transfer file. Never delete an unimported file if setup is pending.
if [ -s "$INTERNAL/dropbox-uploader.conf" ]; then
  rm -f "$DOCS/dropbox-uploader.txt" "$DOCS/dropbox-uploader.conf" \
    "$DOCS/Downloads/dropbox-uploader.txt" "$DOCS/Downloads/dropbox-uploader.conf" \
    "/mnt/us/downloads/dropbox-uploader.txt" "/mnt/us/downloads/dropbox-uploader.conf" \
    "/mnt/us/Downloads/dropbox-uploader.txt" "/mnt/us/Downloads/dropbox-uploader.conf"
fi

say "Installed private Dropbox support for automatic KPP report uploads."
say "Manual file uploads remain available in KOReader; no Dropbox launcher or test is added to Documents."
'''

uninstall_script = r'''#!/bin/sh
DOCS="/mnt/us/documents"
HELPERS="$DOCS/.royalroadtools/dropbox-uploader"
if [ "$1" = "upgrade" ]; then
    exit 0
fi

# Remove this add-on's private executable helpers and obsolete visible files.
# Preserve dropbox-uploader.conf because the KOReader plugin shares it.
rm -f "$DOCS/Dropbox-Setup.sh" "$DOCS/Dropbox-Setup.log" \
  "$DOCS/Dropbox-Test-Upload.sh" "$DOCS/dropbox-test-upload.sh" \
  "$HELPERS/Dropbox-Setup.sh" "$HELPERS/dropbox-setup.log" \
  "$HELPERS/Dropbox-Test-Upload.sh" "$HELPERS/dropbox-test-upload.sh" \
  "$HELPERS/dropbox-auto-upload.sh"
rmdir "$HELPERS" 2>/dev/null || true

# Preserve the shared private Dropbox authorization file and KOReader plugin.
'''

install_path.write_text(install_script, encoding="utf-8")
uninstall_path.write_text(uninstall_script, encoding="utf-8")
install_path.chmod(0o755)
uninstall_path.chmod(0o755)

manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
if manifest.get("id") != "dropbox-test-uploader":
    raise SystemExit("Unexpected private Dropbox package ID")
manifest["name"] = "Dropbox Private Upload Support"
manifest["description"] = (
    "Private configuration-import and automatic KPP report-upload helpers. "
    "Manual file uploads are provided by the separate KOReader plugin; "
    "no Dropbox scripts or test launcher are installed in Documents."
)
manifest["version"] = [1, 0, 12]
manifest["dependencies"] = []
manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
print("Built Dropbox Private Upload Support 1.0.12; only private helpers are installed, with no visible Dropbox launcher or test.")
