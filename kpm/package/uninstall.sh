#!/bin/sh
DOCS="/mnt/us/documents"
INTERNAL="$DOCS/.royalroadtools"
if [ "$1" = "upgrade" ]; then exit 0; fi

# Remove only the ScreenLockPin code folder installed by this package.
# KOReader's central settings.reader.lua, including the PIN, is never deleted.
SCREENLOCKPIN_DIR="/mnt/us/koreader/plugins/screenlockpin.koplugin"
SCREENLOCKPIN_MARKER="$SCREENLOCKPIN_DIR/.royalroad-kpm-managed"
if [ -f "$SCREENLOCKPIN_MARKER" ] &&
   grep -Fqx "managed_by=royalroad-kindle-tools" "$SCREENLOCKPIN_MARKER"; then
  rm -rf "$SCREENLOCKPIN_DIR"
fi

for ITEM in RR-KPP-Interface-Inspector.sh RR-KPP-Interface-Inspector-Upload.sh RoyalRoadTools-Cleanup.sh \
  RoyalRoadTools-Version-Info.sh KPM-Update-All.sh KindleBatchPrepareFix.sh Inspect-USB-Screen.sh \
  KPP-Native-Bridge-Export.sh KPP-JavaScript-Bundle-Export.sh \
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
for ITEM in "$DOCS"/RoyalRoad-Page-Capture-*.txt; do
  [ -f "$ITEM" ] && rm -f "$ITEM"
done

# Remove only the exact bookmarklet installed by this package; leave all other bookmarks intact.
DB="/var/local/KPPBrowser.db"
if [ -f "$DB" ] && command -v sqlite3 >/dev/null 2>&1; then
  sqlite3 -cmd '.timeout 5000' "$DB" \
    "DELETE FROM bookmark WHERE instr(url,'RR_INPAGE_TEXT_TEST_V1')>0;" >/dev/null 2>&1 || true
fi

rm -f "$INTERNAL/version-info.sh" "$INTERNAL/cleanup.sh" \
  "$INTERNAL/bytecode-export.sh" "$INTERNAL/inspector-upload.sh" \
  "$INTERNAL/kpp-page-capture" "$INTERNAL/KPPBrowser.db.before-inpage-test"
rm -f "$DOCS/.rr-kpp-research/KPPMainApp.js.hbc"
rm -rf "$DOCS/USB-Screen-Inspection"
rmdir "$INTERNAL" "$DOCS/.rr-kpp-research" 2>/dev/null || true

# Remove only the exact legacy project-managed sleep images. The third-party
# Custom Screensaver extension and every other user's image/settings remain.
rm -f /mnt/us/koreader-screensavers-inverted/01_Rav_Zvi_Kushelevsky.png \
  /mnt/us/koreader-screensavers-inverted/02_Rav_Osher_Arieli.png \
  /mnt/us/koreader-screensavers-inverted/03_Chofetz_Chaim.jpg \
  /mnt/us/koreader-screensavers-inverted/SHA256SUMS \
  /mnt/us/screensavers/01_Rav_Zvi_Kushelevsky.png \
  /mnt/us/screensavers/02_Rav_Osher_Arieli.png
rmdir /mnt/us/koreader-screensavers-inverted 2>/dev/null || true
