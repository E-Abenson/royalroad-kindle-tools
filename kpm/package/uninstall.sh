#!/bin/sh
# Remove only files and plugins owned by Royal Road Kindle Tools.
# Preserve upstream KPP Mods, its SDK/extensions/settings, browser databases,
# KOReader settings, Dropbox authorization, books, and all user data.
set -eu

DOCS="/mnt/us/documents"
INTERNAL="$DOCS/.royalroadtools"
PROJECT_ROOT="/mnt/us/.royalroadtools"
DROPBOX_DIR="$PROJECT_ROOT/dropbox-uploader"

if [ "${1:-}" = "upgrade" ]; then
  exit 0
fi

# Remove only the Dropbox KOReader plugin installed and marked by this package.
DROPBOX_PLUGIN_DIR="/mnt/us/koreader/plugins/dropbox.koplugin"
DROPBOX_PLUGIN_MARKER="$DROPBOX_PLUGIN_DIR/.royalroad-kpm-managed"
if [ -f "$DROPBOX_PLUGIN_MARKER" ] &&
   grep -Fqx "managed_by=royalroad-kindle-tools" "$DROPBOX_PLUGIN_MARKER"; then
  rm -rf "$DROPBOX_PLUGIN_DIR"
fi

# Remove only the ScreenLockPin code folder installed by this package.
# KOReader's central settings.reader.lua, including any PIN, is preserved.
SCREENLOCKPIN_DIR="/mnt/us/koreader/plugins/screenlockpin.koplugin"
SCREENLOCKPIN_MARKER="$SCREENLOCKPIN_DIR/.royalroad-kpm-managed"
if [ -f "$SCREENLOCKPIN_MARKER" ] &&
   grep -Fqx "managed_by=royalroad-kindle-tools" "$SCREENLOCKPIN_MARKER"; then
  rm -rf "$SCREENLOCKPIN_DIR"
fi

# Retire this project's visible launchers, including legacy KPP launchers.
# These are ordinary Documents files only; no KPP services/settings are touched.
for ITEM in \
  RR-WebReader-Diagnostic.sh RR-WebReader-IPC-Diagnostic.sh RR-WebReader-LIPC-Preflight.sh \
  KPM-Update-All.sh RoyalRoadTools-Version-Info.sh \
  KPP-WebKit-Process-Check.sh RR-Probe-Runtime-Diagnostic.sh \
  KPP-State-Recovery-Diagnostic.sh Install-KPP-Mods.sh \
  Install-RR-WebView-Probe.sh KPP-Recovery.sh \
  RR-KPP-Interface-Inspector.sh RR-KPP-Interface-Inspector-Upload.sh \
  RoyalRoadTools-Cleanup.sh Install-Rav-Zvi-Overlay-Fix.sh \
  Install-Rav-Zvi-USB-Overlay-Fix.sh Rav-Zvi-USB-Overlay-Fix-Install.sh \
  KindleBatchPrepareFix.sh Inspect-USB-Screen.sh KPP-Native-Bridge-Export.sh \
  KPP-JavaScript-Bundle-Export.sh KPP-InPage-Text-Test-Install.sh \
  KPP-Page-Text-Capture.sh RR-KPP-Bytecode-Export.sh \
  Install-Rabbinic-Screensavers.sh RR-LIPC-READONLY-PROBE.sh \
  RR-LIPC-READONLY-UPLOAD.sh; do
  rm -f "$DOCS/$ITEM"
done

# Remove this package's private helper executables but preserve its Dropbox
# authorization file and all diagnostic reports.
rm -f "$INTERNAL/version-info.sh" "$INTERNAL/cleanup.sh"
rm -f "$DROPBOX_DIR/Dropbox-Setup.sh" "$DROPBOX_DIR/dropbox-auto-upload.sh" \
  "$DROPBOX_DIR/dropbox-setup.log"
rmdir "$INTERNAL/dropbox-uploader" 2>/dev/null || true
rmdir "$INTERNAL" 2>/dev/null || true
rmdir "$DROPBOX_DIR" 2>/dev/null || true
rmdir "$PROJECT_ROOT" 2>/dev/null || true

exit 0
