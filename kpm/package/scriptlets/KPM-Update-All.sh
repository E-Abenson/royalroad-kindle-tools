#!/bin/sh
# KPM Update All: refresh repositories, upgrade packages, clean retired files, update versions.
# Retirement rules are code in this launcher; no separate cleanup helper, queue, or completed-items log.
KPM="/var/local/kmc/bin/kpm"
DOCS="/mnt/us/documents"
INTERNAL="$DOCS/.royalroadtools"
DROPBOX_ROOT="/mnt/us/.royalroadtools"
DROPBOX_DIR="$DROPBOX_ROOT/dropbox-uploader"
LEGACY_DROPBOX_DIR="$INTERNAL/dropbox-uploader"
LOG="$DOCS/KPM-Update-All.log"
VERSION_REPORT="$INTERNAL/version-info.sh"
PACKAGE_DIR="/mnt/us/kmc/kpm/packages/royalroad-kindle-tools"
POLICY="$PACKAGE_DIR/deployment-policy.tsv"
mkdir -p "$DOCS" "$INTERNAL"
if [ "${1:-}" != "--cleanup-only" ]; then : > "$LOG"; fi
say() { LINE="[$(date '+%Y-%m-%d %H:%M:%S')] $*"; printf '%s\n' "$LINE" | tee -a "$LOG"; }
policy_has() {
  [ -s "$POLICY" ] && awk -F '|' -v action="$1" -v item="$2" '$1 == action && $2 == item { found=1 } END { exit !found }' "$POLICY"
}
run_and_show() {
  STATUS_FILE="$INTERNAL/.KPM-Update-All-status.$$"; rm -f "$STATUS_FILE"
  ( "$@"; RC=$?; printf '%s\n' "$RC" > "$STATUS_FILE"; exit "$RC" ) 2>&1 | tee -a "$LOG"
  if [ -f "$STATUS_FILE" ]; then RC="$(cat "$STATUS_FILE" 2>/dev/null)"; else RC=1; say "ERROR: command status was not returned."; fi
  rm -f "$STATUS_FILE"; return "$RC"
}
cleanup_retired_files() {
  CLEANED=0; FAILED=0
  remove_file() {
    TARGET="$1"
    if [ -f "$TARGET" ] || [ -L "$TARGET" ]; then
      if rm -f "$TARGET" 2>/dev/null && [ ! -e "$TARGET" ] && [ ! -L "$TARGET" ]; then CLEANED=$((CLEANED + 1)); else FAILED=$((FAILED + 1)); fi
    fi
  }
  remove_names() { for NAME in "$@"; do remove_file "$DOCS/$NAME"; done; }
  remove_patterns() { for PATTERN in "$@"; do for TARGET in "$DOCS"/$PATTERN; do if [ -f "$TARGET" ] || [ -L "$TARGET" ]; then remove_file "$TARGET"; fi; done; done; }

  # Try known old remote paste deletion URLs, then remove their local private URL files.
  for NAME in RR-JS-Smoke-Test-delete-url.txt RR-KPP-Bundle-Scan-delete-url.txt RR-LIPC-READONLY-UPLOAD-DELETE-URL.txt KPP-Comprehensive-Diagnostic-delete-url.txt KPP-Last-Open-Page-Check-delete-url.txt; do
    LINK="$DOCS/$NAME"
    if [ -s "$LINK" ]; then
      URL="$(sed -n '1p' "$LINK" | tr -d '\r\n')"
      case "$URL" in https://pasters.io/d/*) if command -v curl >/dev/null 2>&1; then curl -sS --connect-timeout 8 --max-time 20 -X DELETE -o /dev/null "$URL" >/dev/null 2>&1 || true; fi ;; esac
      remove_file "$LINK"
    fi
  done

  # Old page-text experiments and their test bookmarks are retired here.
  # The native exporter, Hermes exporter and USB inspector are retired by the
  # shared deployment policy below. Preserve the WebKit process-check utility,
  # books, EPUBs, unrelated bookmarks, and browser data.
  # These single-file test helpers are obsolete now that uploads are handled
  # automatically for KPP reports or manually by the KOReader plugin.
  # Keep only the configuration importer and the automatic KPP uploader.
  remove_file "$LEGACY_DROPBOX_DIR/Dropbox-Test-Upload.sh"
  remove_file "$LEGACY_DROPBOX_DIR/dropbox-test-upload.sh"
  remove_file "$LEGACY_DROPBOX_DIR/Dropbox-Test-Upload.log"
  remove_file "$LEGACY_DROPBOX_DIR/dropbox-test-upload.log"

  # Remove legacy Dropbox launchers from the visible Documents root and the
  # retired helper copies from the former hidden Documents subfolder. The
  # active helpers now live outside Documents in /mnt/us/.royalroadtools/.
  remove_names \
    Dropbox-Setup.sh dropbox-setup.sh Dropbox-Auto-Upload.sh dropbox-auto-upload.sh \
    Dropbox-Setup.log Dropbox-Test-Upload.sh dropbox-test-upload.sh \
    Dropbox-Test-Upload.log dropbox-test-upload.log Dropbox-Test-Upload.txt dropbox-test-upload.txt \
    dropbox-uploader.txt dropbox-uploader.conf \
    RR-JS-Smoke-Test.sh RR-JS-Smoke-Test.log RR-JS-Smoke-Test-upload-url.txt \
    RR-LIPC-Metadata-Check.sh RR-LIPC-Metadata-Check.log RR-Upload-Diagnostic.sh RR-Upload-Diagnostic.log \
    RR-KPP-Bundle-Scan.sh RR-KPP-Bundle-Scan.log RR-KPP-Bundle-Scan-upload-url.txt \
    RR-Upload-Bundle-Scan.sh RR-Upload-Bundle-Scan.log KindleBatchPrepareDiagnostics.sh KindleBatchPrepareDiagnostics.log \
    RoyalRoadTools.sh RoyalRoadTools-installed-version.txt RoyalRoadTools-package.log RoyalRoadTools-install.log \
    RoyalRoadTools-launch.log RoyalRoadTools-bookmark.log RoyalRoadTools.log RR-LIPC-READONLY-PROBE.sh \
    RR-LIPC-READONLY-PROBE.log RR-LIPC-READONLY-UPLOAD.sh RR-LIPC-READONLY-UPLOAD-URL.txt \
    RoyalRoadTools-Version-Info.sh Kindle-Version-Report.sh RR-KPP-Interface-Inspector.sh KPP-InPage-Text-Test-Install.sh \
    RR-KPP-Interface-Inspector-Upload.sh RR-KPP-Interface-Inspector.log .RR-KPP-Interface-Inspector-delete-url.txt \
    RoyalRoadTools-Cleanup.sh RoyalRoadTools-Cleanup-Queue.txt RoyalRoadTools-Cleanup-Completed.txt RoyalRoadTools-Cleanup.log \
    Install-RoyalRoadTools.sh KPP-Comprehensive-Diagnostic-upload-url.txt KPP-Last-Open-Page-Check-upload-url.txt \
    KPP-Comprehensive-Diagnostic.txt KPP-Last-Open-Page-Check.txt KPP-Comprehensive-Diagnostic.sh KPP-Last-Open-Page-Check.sh \
    KPP-Page-Text-Capture.sh RR-KPP-Bytecode-Export.sh KPP-Bytecode-Export.txt Install-Rabbinic-Screensavers.sh Install-Rabbinic-Screensavers.log \
    KindleBatchPrepareFix.sh KindleBatchPrepareFix.log KindleBatchPrepare-main.lua.gz \
    KPP-Native-Bridge-Full-Export.sh KPP-Native-Bridge-Full-Export.txt \
    Dropbox-Test-Upload.sh dropbox-test-upload.sh

  # One retired uploader can also survive inside a nested Documents folder.
  # Search only for these exact legacy filenames; do not sweep other content.
  if command -v find >/dev/null 2>&1; then
    if find "$DOCS" \( -type f -o -type l \) \( -name 'dropbox-test-upload.sh' -o -name 'Dropbox-Test-Upload.sh' -o -name 'dropbox-test-ipload.sh' -o -name 'dropboc-test-ipload.sh' \) -print 2>/dev/null | grep -q .; then
      find "$DOCS" \( -type f -o -type l \) \( -name 'dropbox-test-upload.sh' -o -name 'Dropbox-Test-Upload.sh' -o -name 'dropbox-test-ipload.sh' -o -name 'dropboc-test-ipload.sh' \) -exec rm -f {} \; 2>/dev/null || true
      if find "$DOCS" \( -type f -o -type l \) \( -name 'dropbox-test-upload.sh' -o -name 'Dropbox-Test-Upload.sh' -o -name 'dropbox-test-ipload.sh' -o -name 'dropboc-test-ipload.sh' \) -print 2>/dev/null | grep -q .; then
        FAILED=$((FAILED + 1))
        say "ERROR — a nested legacy Dropbox test uploader remains under Documents."
      else
        CLEANED=$((CLEANED + 1))
        say "Removed nested legacy Dropbox test uploader copy/copies from Documents."
      fi
    fi
  else
    FAILED=$((FAILED + 1))
    say "ERROR — find is unavailable; nested Dropbox test uploader cleanup could not be verified."
  fi

  # Generated test/status patterns; only the obsolete Dropbox script gets
  # the targeted recursive sweep above.
  remove_patterns \
    RoyalRoadTools-test-*.log RoyalRoad-Page-Capture-*.txt Dropbox-Test-Upload* dropbox-test-upload* .RoyalRoadTools-launch-status.* .RoyalRoadTools-install-status.* \
    .KindleBatchPrepareFix-status.* .RR-JS-Smoke-Test-upload-*.txt .RR-JS-Smoke-Test-response-*.txt \
    .RR-JS-Smoke-Test-headers-*.txt .RR-KPP-Bundle-Scan-upload-*.txt .RR-KPP-Bundle-Scan-response-*.txt \
    .RR-KPP-Bundle-Scan-headers-*.txt .RR-KPP-Interface-Inspector-* .KPM-Update-All-status.* \
    .RoyalRoadTools-installed-version.txt.tmp.* .Kindle-Version-Report.txt.tmp.* \
    RR-JS-Smoke-Test* RR-KPP-Bundle-Scan* RR-LIPC-* RR-Upload-Diagnostic* RR-Upload-Bundle-Scan* \
    RR-KPP-Interface-Inspector* KindleBatchPrepareDiagnostics* KPP-Comprehensive-Diagnostic* \
    KPP-Last-Open-Page-Check* RR-KPP-Bytecode-Export* .KPP-Comprehensive-Diagnostic-* \
    .KPP-Last-Open-Page-Check-* .RR-JS-Smoke-Test-* .RR-KPP-Bundle-Scan-* .RR-LIPC-* \
    .RR-Upload-Diagnostic-* .RR-Upload-Bundle-Scan-* .KindleBatchPrepareDiagnostics-*

  # Retire old hidden helpers, keeping the active version-info helper.
  remove_file "$INTERNAL/cleanup.sh"
  remove_file "$LEGACY_DROPBOX_DIR/Dropbox-Setup.sh"
  remove_file "$LEGACY_DROPBOX_DIR/dropbox-auto-upload.sh"
  remove_file "$LEGACY_DROPBOX_DIR/dropbox-setup.log"
  rmdir "$LEGACY_DROPBOX_DIR" 2>/dev/null || true
  remove_file "$INTERNAL/inspector-upload.sh"
  remove_file "$INTERNAL/bytecode-export.sh"
  remove_file "$INTERNAL/last-open-page-private.txt"
  remove_file "$INTERNAL/kpp-page-capture"
  remove_file "$DOCS/.rr-kpp-research/KPPMainApp.js.hbc"
  rmdir "$DOCS/.rr-kpp-research" 2>/dev/null || true

  # Apply the shared retired launcher/output/cache inventory used by install.sh.
  if [ -s "$POLICY" ]; then
    while IFS='|' read -r ACTION ITEM; do
      case "$ACTION" in
        retire-launcher|retire-output)
          case "$ITEM" in ""|*/*|*[!A-Za-z0-9._-]*) FAILED=$((FAILED + 1)); continue ;; esac
          remove_file "$DOCS/$ITEM"
          ;;
        retire-cache)
          case "$ITEM" in ""|/*|..|../*|*/..|*/../*|*[!A-Za-z0-9._/-]*) FAILED=$((FAILED + 1)); continue ;; esac
          remove_file "$PACKAGE_DIR/$ITEM"
          ;;
      esac
    done < "$POLICY"
  else
    FAILED=$((FAILED + 1))
    say "ERROR: deployment-policy.tsv is missing; retired-launcher cleanup could not be verified."
  fi

  # Stale files from this package's cache only.
  for ITEM in scriptlets/RoyalRoadTools-Cleanup.sh scriptlets/RoyalRoadTools-Cleanup-Queue.txt \
    scriptlets/KindleBatchPrepareFix.sh files/kindle_batch_prepare_main.lua.gz \
    scriptlets/RR-LIPC-READONLY-PROBE.sh scriptlets/RR-LIPC-READONLY-UPLOAD.sh \
    scriptlets/RR-KPP-Bundle-Scan.sh scriptlets/RR-Upload-Bundle-Scan.sh \
    scriptlets/RR-KPP-Interface-Inspector.sh scriptlets/RR-KPP-Interface-Inspector-Upload.sh \
    scriptlets/KPP-Comprehensive-Diagnostic.sh scriptlets/KPP-Last-Open-Page-Check.sh \
    scriptlets/KPP-Page-Text-Capture.sh files/kpp-page-capture.gz scriptlets/KPP-InPage-Text-Test-Install.sh \
    scriptlets/RR-KPP-Bytecode-Export.sh scriptlets/RR-JS-Smoke-Test.sh \
    scriptlets/RR-LIPC-Metadata-Check.sh scriptlets/RR-Upload-Diagnostic.sh \
    scriptlets/KindleBatchPrepareDiagnostics.sh scriptlets/RoyalRoadTools.sh \
    scriptlets/Kindle-Version-Report.sh bookmarklets/chapter-session-test.jsurl \
    tools/add-browser-bookmark.sh tools/remove-browser-bookmark.sh \
    files/koreader-screensavers-inverted/01_Rav_Zvi_Kushelevsky.png \
    files/koreader-screensavers-inverted/02_Rav_Osher_Arieli.png \
    files/koreader-screensavers-inverted/03_Chofetz_Chaim.jpg files/koreader-screensavers-inverted/SHA256SUMS; do
    case "$ITEM" in ""|/*|..|../*|*/..|*/../*|*[!A-Za-z0-9._/-]*) FAILED=$((FAILED + 1)); continue ;; esac
    remove_file "$PACKAGE_DIR/$ITEM"
  done
  rmdir "$PACKAGE_DIR/bookmarklets" "$PACKAGE_DIR/tools" "$PACKAGE_DIR/files/koreader-screensavers-inverted" 2>/dev/null || true

  # Only exact legacy images installed by this project.
  for NAME in 01_Rav_Zvi_Kushelevsky.png 02_Rav_Osher_Arieli.png 03_Chofetz_Chaim.jpg SHA256SUMS; do remove_file "/mnt/us/koreader-screensavers-inverted/$NAME"; done
  for NAME in 01_Rav_Zvi_Kushelevsky.png 02_Rav_Osher_Arieli.png; do remove_file "/mnt/us/screensavers/$NAME"; done
  rmdir /mnt/us/koreader-screensavers-inverted 2>/dev/null || true

  # Remove only the known project test bookmarks, including the failed in-page test marker; back up DB privately first.
  DB="/var/local/KPPBrowser.db"
  if [ -f "$DB" ] && command -v sqlite3 >/dev/null 2>&1; then
    TABLE_COUNT="$(sqlite3 -cmd '.timeout 5000' "$DB" "SELECT COUNT(*) FROM sqlite_master WHERE type='table' AND name='bookmark';" 2>/dev/null)"
    if [ "$TABLE_COUNT" = "1" ]; then
      EXISTING="$(sqlite3 -cmd '.timeout 5000' "$DB" "SELECT COUNT(*) FROM bookmark WHERE (title IN ('Royal Road Session Test','RR Chapter Session Test') AND url LIKE 'javascript:%') OR instr(url,'RR_INPAGE_TEXT_TEST_V1')>0;" 2>/dev/null)"
      case "$EXISTING" in
        0) ;;
        ''|*[!0-9]*) FAILED=$((FAILED + 1)) ;;
        *)
          BACKUP="$INTERNAL/.KPPBrowser-cleanup-$$.db"
          if sqlite3 -cmd '.timeout 5000' "$DB" ".backup '$BACKUP'" >/dev/null 2>&1 &&
            sqlite3 -cmd '.timeout 5000' "$DB" "DELETE FROM bookmark WHERE (title IN ('Royal Road Session Test','RR Chapter Session Test') AND url LIKE 'javascript:%') OR instr(url,'RR_INPAGE_TEXT_TEST_V1')>0;" >/dev/null 2>&1 &&
            [ "$(sqlite3 -cmd '.timeout 5000' "$DB" "SELECT COUNT(*) FROM bookmark WHERE (title IN ('Royal Road Session Test','RR Chapter Session Test') AND url LIKE 'javascript:%') OR instr(url,'RR_INPAGE_TEXT_TEST_V1')>0;" 2>/dev/null)" = "0" ]; then
            rm -f "$BACKUP"; CLEANED=$((CLEANED + 1))
          else FAILED=$((FAILED + 1)); fi
          ;;
      esac
    else FAILED=$((FAILED + 1)); fi
  fi
  say "Retired-artifact cleanup: $CLEANED old items removed; $FAILED could not be removed or verified."
  [ "$FAILED" -eq 0 ]
}

retire_legacy_dropbox_addon() {
  LEGACY_ADDON_ID="dropbox-test-uploader"
  LEGACY_ADDON_DIR="/mnt/us/kmc/kpm/packages/$LEGACY_ADDON_ID"

  if [ ! -d "$LEGACY_ADDON_DIR" ]; then
    say "Legacy Dropbox Test Uploader package is not installed."
    return 0
  fi

  say "Uninstalling the retired Dropbox Test Uploader KPM package..."
  if run_and_show "$KPM" -y uninstall "$LEGACY_ADDON_ID"; then
    if [ -d "$LEGACY_ADDON_DIR" ]; then
      say "ERROR — KPM reported success but the legacy Dropbox package folder remains."
      return 1
    fi
    say "SUCCESS — retired Dropbox KPM package removed."
    return 0
  else
    RC=$?
  fi

  if [ ! -d "$LEGACY_ADDON_DIR" ]; then
    say "The retired Dropbox package folder is gone; treating the uninstall as complete."
    return 0
  fi
  say "ERROR — could not uninstall the retired Dropbox package (exit code $RC)."
  return "$RC"
}

restore_private_dropbox_helpers() {
  SOURCE_DIR="$PACKAGE_DIR/files"
  PRIVATE_DIR="$DROPBOX_DIR"
  [ ! -L "$DROPBOX_ROOT" ] || { say "ERROR — Dropbox helper root is a symbolic link."; return 1; }
  mkdir -p "$DROPBOX_ROOT" "$PRIVATE_DIR" || { say "ERROR — could not create private Dropbox helper directory."; return 1; }
  [ ! -L "$DROPBOX_ROOT" ] && [ ! -L "$PRIVATE_DIR" ] || {
    say "ERROR — refusing to restore Dropbox helpers through a symbolic link."
    return 1
  }
  chmod 700 "$DROPBOX_ROOT" "$PRIVATE_DIR" 2>/dev/null || true

  for ITEM in Dropbox-Setup.sh dropbox-auto-upload.sh; do
    SOURCE="$SOURCE_DIR/$ITEM"
    DEST="$PRIVATE_DIR/$ITEM"
    TEMP="$DEST.new.$(date +%s)"
    if [ ! -s "$SOURCE" ]; then
      say "ERROR — core package is missing private Dropbox helper: $SOURCE"
      return 1
    fi
    if [ -f "$DEST" ] && cmp -s "$SOURCE" "$DEST"; then
      chmod 700 "$DEST" 2>/dev/null || true
      continue
    fi
    rm -f "$TEMP"
    if ! cp "$SOURCE" "$TEMP" || ! chmod 700 "$TEMP" || ! mv -f "$TEMP" "$DEST"; then
      rm -f "$TEMP"
      say "ERROR — could not restore private Dropbox helper: $ITEM"
      return 1
    fi
    say "Restored private Dropbox helper: $ITEM"
  done

  # Remove obsolete single-file test launchers from the old add-on, but retain
  # the shared private configuration consumed by the KOReader plugin.
  rm -f "$PRIVATE_DIR/Dropbox-Test-Upload.sh" "$PRIVATE_DIR/dropbox-test-upload.sh" \
    "$PRIVATE_DIR/Dropbox-Test-Upload.log" "$PRIVATE_DIR/dropbox-test-upload.log"

  # Remove old copies from the Documents library after the outside-Documents
  # replacements are confirmed in place. The shared config stays untouched.
  rm -f "$LEGACY_DROPBOX_DIR/Dropbox-Setup.sh" "$LEGACY_DROPBOX_DIR/dropbox-auto-upload.sh" \
    "$LEGACY_DROPBOX_DIR/dropbox-setup.log" "$LEGACY_DROPBOX_DIR/Dropbox-Test-Upload.sh" \
    "$LEGACY_DROPBOX_DIR/dropbox-test-upload.sh" "$LEGACY_DROPBOX_DIR/Dropbox-Test-Upload.log" \
    "$LEGACY_DROPBOX_DIR/dropbox-test-upload.log"
  rmdir "$LEGACY_DROPBOX_DIR" 2>/dev/null || true
  return 0
}

# Install-hook handoff: the regular updater calls this exact same cleanup code
# after package files have been installed, without restarting the KPM upgrade.
if [ "${1:-}" = "--cleanup-only" ]; then
  say "Running the post-install Dropbox retirement and artifact cleanup pass..."
  retire_legacy_dropbox_addon
  RETIRE_STATUS=$?
  cleanup_retired_files
  CLEANUP_STATUS=$?
  restore_private_dropbox_helpers
  RESTORE_STATUS=$?
  if [ "$RETIRE_STATUS" -eq 0 ] && [ "$CLEANUP_STATUS" -eq 0 ] && [ "$RESTORE_STATUS" -eq 0 ]; then
    say "SUCCESS — old Dropbox package removed, private upload support restored, and retired files cleaned."
    exit 0
  fi
  say "WARNING — Dropbox retirement, helper restoration, or artifact cleanup reported unresolved items."
  exit 1
fi

say "============================================================"
say "KPM UPDATE ALL — starting"
say "Device time: $(date)"
say "Progress will appear here and be saved to $LOG."
if [ ! -x "$KPM" ]; then say "ERROR: KPM executable not found at $KPM"; exit 1; fi
say ""
APPSTORE_REPO_ID="dominikdorn"
APPSTORE_REPO_URL="https://raw.githubusercontent.com/domdorn/kindlepw2-kpm/main/manifest.v2.json"
APPSTORE_PACKAGE_ID="koplugin-appstore"
APPSTORE_KPM_DIR="/mnt/us/kmc/kpm/packages/koplugin-appstore"
APPSTORE_PLUGIN_DIR="/mnt/us/koreader/plugins/appstore.koplugin"

say "Checking the KOReader App Store package source..."
if "$KPM" list-repo 2>&1 | grep -Fq "$APPSTORE_REPO_ID"; then
  say "KOReader App Store repository is already registered."
else
  say "Registering the KOReader App Store package repository..."
  if run_and_show "$KPM" add-repo "$APPSTORE_REPO_URL"; then
    say "KOReader App Store repository registered."
  else
    RC=$?
    say "ERROR — could not register the KOReader App Store repository (exit code $RC)."
    exit "$RC"
  fi
fi
say ""

say "STEP 1 OF 2 — Refreshing registered KPM repositories..."
if run_and_show "$KPM" update; then say "Repository refresh succeeded."
else RC=$?; say "ERROR — KPM repository refresh failed (exit code $RC). Package upgrades and cleanup skipped."; exit "$RC"; fi
say ""
say "Ensuring the KOReader App Store is installed and KPM-managed..."
if [ -d "$APPSTORE_KPM_DIR" ] && [ -d "$APPSTORE_PLUGIN_DIR" ]; then
  say "KOReader App Store is installed; KPM will check it for updates below."
else
  if [ ! -d "/mnt/us/koreader" ]; then
    say "ERROR — KOReader was not found at /mnt/us/koreader; App Store installation skipped."
    exit 1
  fi
  say "App Store package is missing or incomplete; installing it through KPM..."
  if run_and_show "$KPM" -y install "$APPSTORE_PACKAGE_ID"; then
    say "SUCCESS — KOReader App Store package installed through KPM."
  else
    RC=$?
    say "ERROR — KOReader App Store installation failed (exit code $RC)."
    exit "$RC"
  fi
fi
say ""

say "STEP 2 OF 2 — Upgrading installed KPM packages..."
if run_and_show "$KPM" -y upgrade; then
  say "SUCCESS — KPM upgrade completed."
  say ""
  say "The retired Dropbox add-on is removed; core helpers are restored outside Documents under /mnt/us/.royalroadtools/."
  say ""
  say "Running cleanup from the newly installed package version..."
  if [ -x "$DOCS/KPM-Update-All.sh" ]; then
    if run_and_show sh "$DOCS/KPM-Update-All.sh" --cleanup-only; then
      say "SUCCESS — the newly installed deployment policy was applied immediately."
    else
      say "WARNING — the newly installed cleanup pass reported unresolved items."
    fi
  else
    retire_legacy_dropbox_addon
    RETIRE_STATUS=$?
    cleanup_retired_files
    CLEANUP_STATUS=$?
    restore_private_dropbox_helpers
    RESTORE_STATUS=$?
    if [ "$RETIRE_STATUS" -eq 0 ] && [ "$CLEANUP_STATUS" -eq 0 ] && [ "$RESTORE_STATUS" -eq 0 ]; then
      say "SUCCESS — legacy Dropbox package removed and private helpers restored."
    else
      say "WARNING — unresolved Dropbox retirement or cleanup items will be checked again next time."
    fi
  fi
  say ""
  say "Regenerating the Kindle software version report..."
  if [ -x "$VERSION_REPORT" ]; then
    if run_and_show sh "$VERSION_REPORT"; then say "SUCCESS — Kindle-Version-Report.txt was regenerated and replaced."; else say "WARNING — version report refresh failed."; fi
  else say "WARNING — internal version-report helper is missing: $VERSION_REPORT"; fi
  say "Finished: $(date)"
  exit 0
else RC=$?; say "ERROR — KPM upgrade failed (exit code $RC). Cleanup was not run."; say "Finished: $(date)"; exit "$RC"; fi
