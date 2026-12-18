#!/bin/sh
# Name: Install Royal Road Content Diagnostic
# Stage and verify r4 in the KPP Mods SDK source store only.
# This script does not enable/disable extensions or reload/restart KPP processes.
set -eu
umask 077

DOCS=/mnt/us/documents
SELF="$DOCS/Install-RR-WebView-Probe.sh"
PROJECT_ROOT=/mnt/us/.royalroadtools
PROBE_DIR="$PROJECT_ROOT/kppmods"
PAYLOAD="$PROBE_DIR/rr-webview-probe-payload.tar.gz"
CHECKSUM="$PAYLOAD.sha256"
SDK_ROOT=/mnt/us/.eink-sdk
KPPMODS_MARKER="$DOCS/.royalroadtools/kppmods-setup-complete"
EXTENSION_PARENT="$SDK_ROOT/usr/lib/kppmods/extensions"
EXTENSION_DIR="$EXTENSION_PARENT/royalroad-webview-probe"
COMPLETE_MARKER="$PROBE_DIR/rr-webview-probe-source-installed"
LOG="$PROBE_DIR/rr-webview-probe-source-install.log"
LOCK="$PROBE_DIR/.rr-webview-probe-source-install.lock"
STAGE_ROOT="$PROBE_DIR/.rr-webview-probe-stage.$$"
NEW_EXTENSION_DIR="$PROBE_DIR/.rr-webview-probe-source-new.$$"
BACKUP_DIR="$PROBE_DIR/.rr-webview-probe-source-backup.$$"
LEGACY_PARENT="$PROBE_DIR/legacy-extension-artifacts"
LEGACY_ROOT="$LEGACY_PARENT/source"
TXN_ID="$(date '+%Y%m%d%H%M%S' 2>/dev/null || echo unknown)"
TOOLS_VERSION=1.1.221
PROBE_VERSION=1.0.8-r4
STAGE_CREATED=0
NEW_CREATED=0
BACKUP_MOVED=0
INSTALL_MOVED=0
INSTALL_SUCCEEDED=0
TEMP_MARKER=

say() {
  printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo now)" "$*"
}

queue_report_upload() {
  UPLOAD_HELPER=/mnt/us/.royalroadtools/dropbox-uploader/dropbox-auto-upload.sh
  [ -x "$UPLOAD_HELPER" ] && [ -s "$LOG" ] || {
    say "Dropbox uploader unavailable; the complete log remains at $LOG."
    return 0
  }
  command -v setsid >/dev/null 2>&1 || {
    say "Detached upload unavailable; the complete log remains at $LOG."
    return 0
  }
  STAMP="$(date '+%Y%m%d-%H%M%S' 2>/dev/null || echo unknown)"
  SNAPSHOT="$PROBE_DIR/RR-WebView-Probe-Source-Install-$STAMP.txt"
  cp "$LOG" "$SNAPSHOT" || {
    say "Could not snapshot the install log; the original remains at $LOG."
    return 0
  }
  chmod 600 "$SNAPSHOT" 2>/dev/null || true
  setsid /bin/sh -c '
    sleep 2
    "$1" "$2" "$3" "$4" "$5" >/dev/null 2>&1
  ' sh "$UPLOAD_HELPER" "$SNAPSHOT" "RR-WebView-Probe-Source-Install-$STAMP.txt" \
    "$PROBE_DIR/rr-webview-probe-source-upload-$STAMP.log" \
    "$PROBE_DIR/rr-webview-probe-source-upload-$STAMP.status" \
    </dev/null >/dev/null 2>&1 &
  say "Install report queued for Dropbox."
}

finish() {
  EXIT_STATUS="$1"
  trap - EXIT HUP INT TERM

  if [ "$EXIT_STATUS" -ne 0 ]; then
    say "ERROR: Source-store installation failed with status $EXIT_STATUS."
    if [ "$INSTALL_MOVED" -eq 1 ] && [ -d "$EXTENSION_DIR" ] && [ ! -L "$EXTENSION_DIR" ]; then
      rm -rf "$EXTENSION_DIR"
    fi
    if [ "$BACKUP_MOVED" -eq 1 ] && [ -d "$BACKUP_DIR" ] && [ ! -L "$BACKUP_DIR" ]; then
      mv "$BACKUP_DIR" "$EXTENSION_DIR" 2>/dev/null ||
        say "WARNING: Previous source-store copy remains preserved at $BACKUP_DIR."
    fi
  elif [ "$INSTALL_SUCCEEDED" -eq 1 ]; then
    [ "$BACKUP_MOVED" -eq 0 ] || rm -rf "$BACKUP_DIR"
    if [ -f "$SELF" ] && [ ! -L "$SELF" ]; then
      rm -f "$SELF" && say "Removed the one-time installer after verifying r4 in the SDK source store."
    fi
  fi

  [ "$STAGE_CREATED" -eq 0 ] || rm -rf "$STAGE_ROOT"
  [ "$NEW_CREATED" -eq 0 ] || rm -rf "$NEW_EXTENSION_DIR"
  [ -z "$TEMP_MARKER" ] || rm -f "$TEMP_MARKER"
  queue_report_upload || true
  rmdir "$LOCK" 2>/dev/null || true
  exit "$EXIT_STATUS"
}

fail() {
  say "ERROR: $*"
  exit 1
}

if [ "$(id -u)" != 0 ]; then
  echo "This installer requires Kindle root privileges." >&2
  exit 1
fi
[ -d "$DOCS" ] && [ ! -L "$DOCS" ] || {
  echo "Kindle Documents is not mounted or is a symbolic link." >&2
  exit 1
}
[ -d "$PROJECT_ROOT" ] && [ ! -L "$PROJECT_ROOT" ] || {
  echo "The private Royal Road tools directory is missing or unsafe." >&2
  exit 1
}
[ -d "$DOCS/.royalroadtools" ] && [ ! -L "$DOCS/.royalroadtools" ] || {
  echo "The private Documents metadata directory is missing or unsafe." >&2
  exit 1
}
[ -d "$PROBE_DIR" ] && [ ! -L "$PROBE_DIR" ] || {
  echo "The private probe payload directory is missing or unsafe." >&2
  exit 1
}
[ ! -L "$LOG" ] && [ ! -L "$LOCK" ] || {
  echo "A source-installer control path is a symbolic link; refusing to proceed." >&2
  exit 1
}
mkdir "$LOCK" 2>/dev/null || {
  echo "The source-only probe installer is already running." >&2
  exit 1
}
if ! : > "$LOG"; then
  rmdir "$LOCK" 2>/dev/null || true
  echo "Could not create the private source-install log." >&2
  exit 1
fi
chmod 600 "$LOG" || {
  rmdir "$LOCK" 2>/dev/null || true
  echo "Could not protect the source-install log." >&2
  exit 1
}
exec >>"$LOG" 2>&1
trap 'finish "$?"' EXIT
trap 'exit 1' HUP INT TERM

say "INSTALLER_CONTEXT tools_version=$TOOLS_VERSION payload_version=$PROBE_VERSION mode=source-store-only"
say "INSTALLER_CONTEXT local_time=$(date '+%Y-%m-%dT%H:%M:%S%z' 2>/dev/null || echo unknown)"
say "This installer writes only to the SDK source store. It makes no KPP process or extension-setting changes."

[ -s "$KPPMODS_MARKER" ] && [ ! -L "$KPPMODS_MARKER" ] ||
  fail "The KPP Mods setup marker is missing; complete KPP Mods setup first."
grep -Fqx 'package_version=2.0.0+git.r32.172e9a9-r1' "$KPPMODS_MARKER" ||
  fail "The installed KPP Mods version is not the reviewed 2.0.0+git.r32.172e9a9-r1 build."

for SDK_PATH in "$SDK_ROOT" "$SDK_ROOT/usr" "$SDK_ROOT/usr/lib" \
  "$SDK_ROOT/usr/lib/kppmods" "$EXTENSION_PARENT"; do
  [ -d "$SDK_PATH" ] && [ ! -L "$SDK_PATH" ] ||
    fail "The SDK source-store directory is missing or unsafe: $SDK_PATH"
done
[ ! -L "$EXTENSION_DIR" ] ||
  fail "The existing probe source-store path is a symbolic link."
if [ -e "$EXTENSION_DIR" ] && [ ! -d "$EXTENSION_DIR" ]; then
  fail "The existing probe source-store path is not a directory."
fi
[ -s "$PAYLOAD" ] && [ ! -L "$PAYLOAD" ] &&
[ -s "$CHECKSUM" ] && [ ! -L "$CHECKSUM" ] ||
  fail "The private r4 probe payload or checksum is missing or unsafe."
command -v tar >/dev/null 2>&1 || fail "The Kindle tar utility is unavailable."
command -v sha256sum >/dev/null 2>&1 || fail "sha256sum is required to verify the payload."
command -v flock >/dev/null 2>&1 || fail "flock is required to check userstore availability."

if [ -f /var/run/eink-sdk-userstore.lock ]; then
  [ ! -L /var/run/eink-sdk-userstore.lock ] ||
    fail "The SDK userstore lock path is a symbolic link."
  exec 9</var/run/eink-sdk-userstore.lock
  flock -sn 9 || fail "The SDK userstore is busy; safely eject USB and retry in local mode."
  if [ -r /var/run/kppmods/userstore ]; then
    USERSTORE_PHASE="$(cat /var/run/kppmods/userstore 2>/dev/null || :)"
    [ "$USERSTORE_PHASE" = local ] ||
      fail "The SDK userstore is not local; safely eject USB and retry."
  fi
fi

say "Verifying the r4 payload checksum."
(cd "$PROBE_DIR" && sha256sum -c "$(basename "$CHECKSUM")") ||
  fail "The probe payload failed its SHA-256 check."

ARCHIVE_LIST="$(tar -tzf "$PAYLOAD")" ||
  fail "The probe payload is not a valid tar.gz archive."
EXPECTED_MANIFEST=usr/lib/kppmods/extensions/royalroad-webview-probe/manifest.json
EXPECTED_MODULE=usr/lib/kppmods/extensions/royalroad-webview-probe/lib/libkppmods-rr-webview-probe.so
[ "$(printf '%s\n' "$ARCHIVE_LIST" | wc -l | tr -d ' ')" = 2 ] ||
  fail "The probe archive contains an unexpected number of entries."
printf '%s\n' "$ARCHIVE_LIST" | grep -Fqx "$EXPECTED_MANIFEST" ||
  fail "The r4 manifest is missing from the payload."
printf '%s\n' "$ARCHIVE_LIST" | grep -Fqx "$EXPECTED_MODULE" ||
  fail "The r4 native module is missing from the payload."

[ ! -e "$STAGE_ROOT" ] && [ ! -L "$STAGE_ROOT" ] ||
  fail "A previous temporary payload directory exists; refusing to overwrite it."
mkdir "$STAGE_ROOT" || fail "Could not create the temporary payload directory."
STAGE_CREATED=1
tar -xzf "$PAYLOAD" -C "$STAGE_ROOT" ||
  fail "Could not extract the checksum-verified payload."
STAGED_EXTENSION="$STAGE_ROOT/usr/lib/kppmods/extensions/royalroad-webview-probe"
[ -d "$STAGED_EXTENSION" ] && [ ! -L "$STAGED_EXTENSION" ] &&
[ -s "$STAGED_EXTENSION/manifest.json" ] && [ ! -L "$STAGED_EXTENSION/manifest.json" ] &&
[ -s "$STAGED_EXTENSION/lib/libkppmods-rr-webview-probe.so" ] &&
[ ! -L "$STAGED_EXTENSION/lib/libkppmods-rr-webview-probe.so" ] ||
  fail "The staged extension files are incomplete or unsafe."
grep -Fq '"id": "royalroad-webview-probe"' "$STAGED_EXTENSION/manifest.json" ||
  fail "The staged manifest has an unexpected extension ID."
grep -Fq '"version": "1.0.8-r4"' "$STAGED_EXTENSION/manifest.json" ||
  fail "The staged manifest is not version 1.0.8-r4."

# KPP Mods r32 scans every immediate child of the source-store extension
# directory. Move remnants of old interrupted source transactions outside that
# scan directory; never inspect or modify the active runtime cache.
LEGACY_FOUND=0
for LEGACY_ARTIFACT in \
  "$EXTENSION_PARENT"/.royalroad-webview-probe.backup.* \
  "$EXTENSION_PARENT"/.royalroad-webview-probe.new.*; do
  [ -e "$LEGACY_ARTIFACT" ] || [ -L "$LEGACY_ARTIFACT" ] || continue
  LEGACY_FOUND=1
  [ -d "$LEGACY_ARTIFACT" ] && [ ! -L "$LEGACY_ARTIFACT" ] ||
    fail "A legacy source transaction path is not a real directory: $LEGACY_ARTIFACT"
  [ ! -L "$LEGACY_PARENT" ] ||
    fail "The private legacy-artifact parent is a symbolic link."
  if [ ! -d "$LEGACY_PARENT" ]; then
    [ ! -e "$LEGACY_PARENT" ] ||
      fail "The private legacy-artifact parent exists but is not a directory."
    mkdir "$LEGACY_PARENT" ||
      fail "Could not create the private legacy-artifact parent."
  fi
  [ ! -L "$LEGACY_ROOT" ] ||
    fail "The private legacy-artifact scope is a symbolic link."
  if [ ! -d "$LEGACY_ROOT" ]; then
    [ ! -e "$LEGACY_ROOT" ] ||
      fail "The private legacy-artifact scope exists but is not a directory."
    mkdir "$LEGACY_ROOT" ||
      fail "Could not create the private legacy-artifact scope."
  fi
  LEGACY_NAME="$(basename "$LEGACY_ARTIFACT")"
  LEGACY_DEST="$LEGACY_ROOT/$LEGACY_NAME.$TXN_ID"
  [ ! -e "$LEGACY_DEST" ] && [ ! -L "$LEGACY_DEST" ] ||
    fail "A preserved legacy artifact already exists at $LEGACY_DEST."
  mv "$LEGACY_ARTIFACT" "$LEGACY_DEST" ||
    fail "Could not move a legacy source transaction out of the KPP Mods scan directory."
  say "Preserved old source transaction outside the SDK scan path: $LEGACY_NAME"
done
[ "$LEGACY_FOUND" -eq 1 ] || say "No legacy source transaction directories needed cleanup."

[ ! -e "$NEW_EXTENSION_DIR" ] && [ ! -L "$NEW_EXTENSION_DIR" ] ||
  fail "A previous temporary source extension exists; refusing to overwrite it."
mkdir "$NEW_EXTENSION_DIR" || fail "Could not create the new source extension directory."
NEW_CREATED=1
cp "$STAGED_EXTENSION/manifest.json" "$NEW_EXTENSION_DIR/manifest.json" ||
  fail "Could not copy the verified extension manifest."
mkdir "$NEW_EXTENSION_DIR/lib" ||
  fail "Could not create the new source extension library directory."
cp "$STAGED_EXTENSION/lib/libkppmods-rr-webview-probe.so" \
  "$NEW_EXTENSION_DIR/lib/libkppmods-rr-webview-probe.so" ||
  fail "Could not copy the verified native module."
chmod 644 "$NEW_EXTENSION_DIR/manifest.json" ||
  fail "Could not set manifest permissions."
chmod 755 "$NEW_EXTENSION_DIR/lib" \
  "$NEW_EXTENSION_DIR/lib/libkppmods-rr-webview-probe.so" ||
  fail "Could not set native module permissions."
cmp -s "$STAGED_EXTENSION/manifest.json" "$NEW_EXTENSION_DIR/manifest.json" ||
  fail "The copied manifest does not match the verified payload."
cmp -s "$STAGED_EXTENSION/lib/libkppmods-rr-webview-probe.so" \
  "$NEW_EXTENSION_DIR/lib/libkppmods-rr-webview-probe.so" ||
  fail "The copied native module does not match the verified payload."

[ ! -e "$BACKUP_DIR" ] && [ ! -L "$BACKUP_DIR" ] ||
  fail "A previous source backup exists; refusing to overwrite it."
if [ -d "$EXTENSION_DIR" ]; then
  mv "$EXTENSION_DIR" "$BACKUP_DIR" ||
    fail "Could not preserve the previous SDK source-store probe."
  BACKUP_MOVED=1
fi
mv "$NEW_EXTENSION_DIR" "$EXTENSION_DIR" ||
  fail "Could not install the verified probe into the SDK source store."
NEW_CREATED=0
INSTALL_MOVED=1
[ -s "$EXTENSION_DIR/manifest.json" ] &&
[ -s "$EXTENSION_DIR/lib/libkppmods-rr-webview-probe.so" ] ||
  fail "The installed source-store files failed final verification."
grep -Fq '"version": "1.0.8-r4"' "$EXTENSION_DIR/manifest.json" ||
  fail "The installed source-store manifest is not r4."

NATIVE_SHA="$(sha256sum "$EXTENSION_DIR/lib/libkppmods-rr-webview-probe.so" | awk '{print $1}')"
[ -n "$NATIVE_SHA" ] || fail "Could not calculate the installed native module hash."
TEMP_MARKER="$COMPLETE_MARKER.new.$$"
[ ! -L "$COMPLETE_MARKER" ] ||
  fail "The source-install completion marker is a symbolic link."
{
  printf '%s\n' "installed_version=$PROBE_VERSION"
  printf '%s\n' "source_store=verified-r4"
  printf '%s\n' "native_sha256=$NATIVE_SHA"
  printf '%s\n' "tools_version=$TOOLS_VERSION"
  printf '%s\n' "extension_settings_changed=no"
  printf '%s\n' "runtime_reload=requested-no"
} > "$TEMP_MARKER" || fail "Could not write the source-install completion marker."
chmod 600 "$TEMP_MARKER" || fail "Could not protect the source-install completion marker."
mv -f "$TEMP_MARKER" "$COMPLETE_MARKER" ||
  fail "Could not commit the source-install completion marker."
TEMP_MARKER=
INSTALL_SUCCEEDED=1

say "SUCCESS: Royal Road Content Diagnostic 1.0.8-r4 is installed and SHA-256 verified in the SDK source store."
say "The probe's enabled/disabled setting was not read or changed."
say "The active runtime cache was not read or changed."
say "No KPP Mods command, startup helper, Upstart command or browser-process restart was run."
say "KPP Mods can pick up this source-store version at its next normal startup; this installer does not force one."
