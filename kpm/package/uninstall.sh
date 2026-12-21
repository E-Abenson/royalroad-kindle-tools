#!/bin/sh
DOCS="/mnt/us/documents"
if [ "$1" = "upgrade" ]; then exit 0; fi


# Remove only the Dropbox KOReader plugin installed and marked by this package.
# Preserve the shared Dropbox authorization file; automatic upload support is owned by the core package.
DROPBOX_PLUGIN_DIR="/mnt/us/koreader/plugins/dropbox.koplugin"
DROPBOX_PLUGIN_MARKER="$DROPBOX_PLUGIN_DIR/.royalroad-kpm-managed"
if [ -f "$DROPBOX_PLUGIN_MARKER" ] &&
   grep -Fqx "managed_by=royalroad-kindle-tools" "$DROPBOX_PLUGIN_MARKER"; then
  rm -rf "$DROPBOX_PLUGIN_DIR"
fi

# Remove only the ScreenLockPin code folder installed by this package.
# KOReader's central settings.reader.lua, including the PIN, is never deleted.
SCREENLOCKPIN_DIR="/mnt/us/koreader/plugins/screenlockpin.koplugin"
SCREENLOCKPIN_MARKER="$SCREENLOCKPIN_DIR/.royalroad-kpm-managed"
if [ -f "$SCREENLOCKPIN_MARKER" ] &&
   grep -Fqx "managed_by=royalroad-kindle-tools" "$SCREENLOCKPIN_MARKER"; then
  rm -rf "$SCREENLOCKPIN_DIR"
fi

for ITEM in RR-WebReader-Diagnostic.sh Install-KPP-Mods.sh Install-RR-WebView-Probe.sh RR-Probe-Runtime-Diagnostic.sh KPP-State-Recovery-Diagnostic.sh RR-KPP-Interface-Inspector.sh RR-KPP-Interface-Inspector-Upload.sh RoyalRoadTools-Cleanup.sh \
  Install-Rav-Zvi-Overlay-Fix.sh Install-Rav-Zvi-USB-Overlay-Fix.sh Rav-Zvi-USB-Overlay-Fix-Install.sh \
  RoyalRoadTools-Version-Info.sh KPM-Update-All.sh KPP-WebKit-Process-Check.sh KindleBatchPrepareFix.sh Inspect-USB-Screen.sh \
  KPP-Native-Bridge-Export.sh KPP-JavaScript-Bundle-Export.sh KPP-WebKit-Process-Check.sh \
  KPP-InPage-Text-Test-Install.sh KPP-Page-Text-Capture.sh \
  RR-KPP-Bytecode-Export.sh Install-Rabbinic-Screensavers.sh \
  RR-LIPC-READONLY-PROBE.sh RR-LIPC-READONLY-UPLOAD.sh; do
  rm -f "$DOCS/$ITEM"
done
for ITEM in Kindle-Version-Report.txt .RoyalRoadTools-installed-version.txt \
  RoyalRoadTools-Cleanup.log RoyalRoadTools-Cleanup-Queue.txt RoyalRoadTools-Cleanup-Completed.txt \
  RR-KPP-Interface-Inspector.log \
  RR-LIPC-READONLY-PROBE.log RR-LIPC-READONLY-UPLOAD-URL.txt \
  KPP-Bytecode-Export.txt KPP-JavaScript-Bundle-Export.txt KPPMainApp.js.hbc \
  .RR-KPP-Interface-Inspector-delete-url.txt \
  KPM-Update-All.log KindleBatchPrepareFix.log KindleBatchPrepare-main.lua.gz \
  USB-Screen-Inspection.tar.gz USB-Screen-Inspection.txt USB-Screen-Inspection-Paste.txt \
  .USB-Screen-Inspection-delete-url.txt; do
  rm -f "$DOCS/$ITEM"
done
rm -f "/mnt/us/.royalroadtools/bin/kpp-x11-active-window"
rmdir "/mnt/us/.royalroadtools/bin" 2>/dev/null || true
rm -f "/mnt/us/.royalroadtools/kppmods/rr-probe-runtime-diagnostic-complete"
rm -f "/mnt/us/.royalroadtools/kppmods-recovery/state-diagnostic-complete"
rm -f "/mnt/us/.royalroadtools/kppmods/rr-webview-probe-source-installed"
rm -f "$DOCS/.royalroadtools/version-info.sh" "$DOCS/.royalroadtools/cleanup.sh" \
  "$DOCS/.royalroadtools/bytecode-export.sh" \
  "$DOCS/.royalroadtools/inspector-upload.sh" \
  "$DOCS/.royalroadtools/kpp-page-capture" \
  "$DOCS/.royalroadtools/dropbox-uploader/Dropbox-Setup.sh" \
  "$DOCS/.royalroadtools/dropbox-uploader/dropbox-auto-upload.sh" \
  "$DOCS/.royalroadtools/dropbox-uploader/dropbox-setup.log" \
  "/mnt/us/.royalroadtools/dropbox-uploader/Dropbox-Setup.sh" \
  "/mnt/us/.royalroadtools/dropbox-uploader/dropbox-auto-upload.sh" \
  "/mnt/us/.royalroadtools/dropbox-uploader/dropbox-setup.log" \
  "/mnt/us/.royalroadtools/dropbox-uploader/.dropbox-auto-upload."* \
  "$DOCS/.royalroadtools/KPPBrowser.db.before-inpage-test" \
  "$DOCS/.rr-kpp-research/KPPMainApp.js.hbc"

# Remove only this package's diagnostic bookmark; leave all other bookmarks alone.
if [ -f /var/local/KPPBrowser.db ] && command -v sqlite3 >/dev/null 2>&1; then
  sqlite3 -cmd '.timeout 5000' /var/local/KPPBrowser.db \
    "DELETE FROM bookmark WHERE instr(url,'RR_INPAGE_TEXT_TEST_V1')>0;" >/dev/null 2>&1 || true
fi
for ITEM in "$DOCS"/RoyalRoad-Page-Capture-*.txt; do
  [ -f "$ITEM" ] && rm -f "$ITEM"
done
rm -rf "$DOCS/USB-Screen-Inspection"
rmdir "$DOCS/.royalroadtools/dropbox-uploader" 2>/dev/null || true
rmdir "$DOCS/.royalroadtools" "$DOCS/.rr-kpp-research" 2>/dev/null || true
rmdir "/mnt/us/.royalroadtools/dropbox-uploader" "/mnt/us/.royalroadtools" 2>/dev/null || true

# Remove only the exact legacy project-managed sleep images. The third-party
# Custom Screensaver extension and every other user's image/settings remain.
rm -f /mnt/us/koreader-screensavers-inverted/01_Rav_Zvi_Kushelevsky.png \
  /mnt/us/koreader-screensavers-inverted/02_Rav_Osher_Arieli.png \
  /mnt/us/koreader-screensavers-inverted/03_Chofetz_Chaim.jpg \
  /mnt/us/koreader-screensavers-inverted/SHA256SUMS \
  /mnt/us/screensavers/01_Rav_Zvi_Kushelevsky.png \
  /mnt/us/screensavers/02_Rav_Osher_Arieli.png
rmdir /mnt/us/koreader-screensavers-inverted 2>/dev/null || true
