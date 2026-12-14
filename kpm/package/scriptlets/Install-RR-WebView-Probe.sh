#!/bin/sh
# Name: Install Royal Road WebView Probe
# One-time direct install into the KPP Mods SDK source store. Preserve an existing user enable choice; first installs remain disabled.
set -eu
umask 077

DOCS=/mnt/us/documents
SELF="$DOCS/Install-RR-WebView-Probe.sh"
PROJECT_ROOT=/mnt/us/.royalroadtools
PROBE_DIR="$PROJECT_ROOT/kppmods"
PAYLOAD_NAME=rr-webview-probe-payload.tar.gz
PROBE_VERSION=1.0.8-r3
PAYLOAD="$PROBE_DIR/$PAYLOAD_NAME"
CHECKSUM="$PAYLOAD.sha256"
SDK_ROOT=/mnt/us/.eink-sdk
SDK_ENV="$SDK_ROOT/control/env"
KPPMODS_MARKER="$DOCS/.royalroadtools/kppmods-setup-complete"
EXTENSION_PARENT="$SDK_ROOT/usr/lib/kppmods/extensions"
EXTENSION_DIR="$EXTENSION_PARENT/royalroad-webview-probe"
# Pinned KPP Mods r32 scans this generated runtime cache, not the SDK source tree.
RUNTIME_EXTENSION_PARENT="/var/local/kppmods/current/lib/kppmods/extensions"
RUNTIME_EXTENSION_DIR="$RUNTIME_EXTENSION_PARENT/royalroad-webview-probe"
RECOVERY_SCHEMA=runtime-cache-scan-cleanup-v2-kppmainapp-job-id
STATE_DIR="$SDK_ROOT/var/lib/kppmods"
DISABLED_FILE="$STATE_DIR/disabled.json"
LOG="$PROBE_DIR/rr-webview-probe-install.log"
TOOLS_VERSION=1.1.210
CURRENT_STAGE=launcher
FAILURE_RECORDED=0
INSTALL_SUCCEEDED=0
STATUS_FILE="$PROBE_DIR/rr-webview-probe-install-status"
LOCK=/tmp/rr-webview-probe-install.lock
TXN_ID="$(date '+%Y%m%d%H%M%S' 2>/dev/null || echo unknown)"
STAGE_DIR="$PROBE_DIR/.rr-webview-probe-stage.$$"
# Keep every transaction directory outside the directory KPP Mods scans.
INSTALL_STAGE="$PROBE_DIR/.royalroad-webview-probe.new.$TXN_ID"
BACKUP_DIR="$PROBE_DIR/.royalroad-webview-probe.backup.$TXN_ID"
LOCK_OWNED=0
HEARTBEAT_PID=
WORKER_MODE=0
BACKUP_MOVED=0
STAGE_CREATED=0
INSTALL_STAGE_CREATED=0
TEMP_STATE=

if [ "$#" -eq 1 ] && [ "$1" = "--worker" ]; then
  WORKER_MODE=1
elif [ "$#" -ne 0 ]; then
  echo "This one-time installer does not accept user arguments." >&2
  exit 2
fi

mkdir -p "$PROBE_DIR"
: > "$LOG"
chmod 600 "$LOG"
exec >>"$LOG" 2>&1

say() {
  printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo now)" "$*"
}
say "INSTALLER_CONTEXT tools_version=$TOOLS_VERSION probe_payload_version=$PROBE_VERSION recovery_schema=$RECOVERY_SCHEMA run_id=$TXN_ID"
say "INSTALLER_CONTEXT local_time=$(date '+%Y-%m-%dT%H:%M:%S%z' 2>/dev/null || echo unknown) utc_time=$(date -u '+%Y-%m-%dT%H:%M:%SZ' 2>/dev/null || echo unknown)"
draw_status() {
  STATUS_TEXT="$(printf '%s\n' "$1" | awk '{print substr($0,1,28)}')"
  ELAPSED_TEXT="$2"
  if command -v eips >/dev/null 2>&1; then
    eips 1 1 "Royal Road WebView Probe" >/dev/null 2>&1 || true
    eips 1 3 "$STATUS_TEXT" >/dev/null 2>&1 || true
    eips 1 5 "$ELAPSED_TEXT" >/dev/null 2>&1 || true
  fi
}
screen_status() {
  CURRENT_STAGE="$1"
  STATUS_TEXT="$(printf '%s\n' "$1" | awk '{print substr($0,1,28)}')"
  STATUS_STARTED="$(date '+%s' 2>/dev/null || echo 0)"
  printf '%s\n%s\n' "$STATUS_TEXT" "$STATUS_STARTED" > "$STATUS_FILE"
  say "SCREEN: $STATUS_TEXT"
  draw_status "$STATUS_TEXT" "Starting"
}
progress_heartbeat() {
  # Repaint the current stage and elapsed time while the detached worker is
  # active. Kindle may redraw the launcher/blanker over an earlier eips update.
  while [ -d "$LOCK" ]; do
    if [ -s "$STATUS_FILE" ]; then
      STATUS_TEXT="$(sed -n '1p' "$STATUS_FILE" 2>/dev/null || :)"
      STATUS_STARTED="$(sed -n '2p' "$STATUS_FILE" 2>/dev/null || echo 0)"
      case "$STATUS_STARTED" in
        ''|*[!0-9]*) STATUS_STARTED=0 ;;
      esac
      NOW="$(date '+%s' 2>/dev/null || echo "$STATUS_STARTED")"
      ELAPSED=$((NOW - STATUS_STARTED))
      [ "$ELAPSED" -ge 0 ] || ELAPSED=0
      [ -z "$STATUS_TEXT" ] || draw_status "$STATUS_TEXT" "Working: $ELAPSED s"
    fi
    sleep 3
  done
}
upload_failure_log_async() {
  # Failure handling is local-first. Never wait for Dropbox network I/O here.
  exec 9<&- 2>/dev/null || true
  UPLOAD_HELPER="/mnt/us/.royalroadtools/dropbox-uploader/dropbox-auto-upload.sh"
  if [ ! -x "$UPLOAD_HELPER" ] || [ ! -s "$LOG" ]; then
    say "Failure log is saved locally; Dropbox helper is unavailable."; return 0
  fi
  if ! command -v setsid >/dev/null 2>&1; then
    say "Failure log is saved locally; background upload is unavailable."; return 0
  fi
  UPLOAD_STAMP="$(date '+%Y%m%d-%H%M%S' 2>/dev/null || echo unknown)"
  FAILURE_SNAPSHOT="$PROBE_DIR/RR-WebView-Probe-Install-Failure-$UPLOAD_STAMP.txt"
  UPLOAD_OUTPUT="$PROBE_DIR/rr-webview-probe-upload-$UPLOAD_STAMP.log"
  UPLOAD_STATUS="$PROBE_DIR/rr-webview-probe-upload-$UPLOAD_STAMP.status"
  REMOTE_NAME="RR-WebView-Probe-Install-Failure-$UPLOAD_STAMP.txt"
  cp "$LOG" "$FAILURE_SNAPSHOT" || { say "Failure log retained at $LOG; snapshot copy failed."; return 0; }
  chmod 600 "$FAILURE_SNAPSHOT" 2>/dev/null || true
  say "Failure report saved locally; Dropbox upload queued in the background."
  setsid /bin/sh -c '
    sleep 2
    if "$1" "$2" "$3" > "$4" 2>&1; then
      printf "%s\\n" "uploaded" > "$5"
    else
      rc=$?
      printf "failed exit=%s\\n" "$rc" > "$5"
    fi
  ' sh "$UPLOAD_HELPER" "$FAILURE_SNAPSHOT" "$REMOTE_NAME" "$UPLOAD_OUTPUT" "$UPLOAD_STATUS" \
    </dev/null >/dev/null 2>&1 &
  return 0
}

diag_command() {
  DIAG_LABEL="$1"
  shift
  if DIAG_OUTPUT="$("$@" 2>&1)"; then DIAG_RC=0; else DIAG_RC=$?; fi
  say "DIAG_COMMAND label=$DIAG_LABEL exit_code=$DIAG_RC"
  printf '%s\n' "$DIAG_OUTPUT" | head -c 8192
  printf '\n'
}
diag_tree() {
  DIAG_SCOPE="$1"
  DIAG_PARENT="$2"
  say "DIAG_TREE_BEGIN scope=$DIAG_SCOPE path=$DIAG_PARENT"
  if [ -L "$DIAG_PARENT" ]; then say "DIAG_TREE scope=$DIAG_SCOPE result=symlink"; return 0; fi
  if [ ! -d "$DIAG_PARENT" ]; then say "DIAG_TREE scope=$DIAG_SCOPE result=missing-or-not-directory"; return 0; fi
  ls -lan "$DIAG_PARENT" 2>&1 | head -n 80 || true
  for DIAG_CHILD in "$DIAG_PARENT"/* "$DIAG_PARENT"/.[!.]* "$DIAG_PARENT"/..?*; do
    [ -d "$DIAG_CHILD" ] && [ ! -L "$DIAG_CHILD" ] || continue
    DIAG_MANIFEST="$DIAG_CHILD/manifest.json"
    if [ -s "$DIAG_MANIFEST" ]; then
      say "DIAG_EXTENSION path=${DIAG_CHILD##*/}"
      grep -E '"(id|version|process|path)"[[:space:]]*:' "$DIAG_MANIFEST" 2>/dev/null | head -n 20 || true
    else
      say "DIAG_EXTENSION path=${DIAG_CHILD##*/} manifest=missing"
    fi
  done
  say "DIAG_TREE_END scope=$DIAG_SCOPE"
}
emit_failure_diagnostics() {
  DIAG_REASON="$1"
  say "FAILURE_DIAGNOSTICS_BEGIN"
  say "DIAG_CONTEXT reason=$DIAG_REASON stage=${CURRENT_STAGE:-unknown} tools_version=$TOOLS_VERSION probe_payload_version=$PROBE_VERSION recovery_schema=$RECOVERY_SCHEMA run_id=$TXN_ID"
  say "DIAG_TIME local=$(date '+%Y-%m-%dT%H:%M:%S%z' 2>/dev/null || echo unknown) utc=$(date -u '+%Y-%m-%dT%H:%M:%SZ' 2>/dev/null || echo unknown)"
  diag_command "uname" uname -a
  diag_command "uid" id -u
  say "DIAG_PATHS self=$SELF payload=$PAYLOAD checksum=$CHECKSUM sdk_root=$SDK_ROOT source_scan=$EXTENSION_PARENT runtime_scan=$RUNTIME_EXTENSION_PARENT probe_dir=$PROBE_DIR"
  say "DIAG_KPPMAINAPP_PID_BEFORE=${KPP_PID_BEFORE:-not-recorded} PID_AFTER=${KPP_PID_AFTER:-not-recorded}"
  if command -v sha256sum >/dev/null 2>&1; then diag_command "installer-and-payload-sha256" sha256sum "$SELF" "$PAYLOAD" "$CHECKSUM"; else say "DIAG_SHA256 unavailable"; fi
  if [ -s "$PAYLOAD" ] && command -v tar >/dev/null 2>&1; then diag_command "payload-archive-members" tar -tzf "$PAYLOAD"; fi
  say "DIAG_KPPMODS_SETUP_MARKER_BEGIN"
  if [ -s "$KPPMODS_MARKER" ] && [ ! -L "$KPPMODS_MARKER" ]; then
    grep -E '^(package_version|kppmods_version|sdk_version|setup_version)=' "$KPPMODS_MARKER" 2>/dev/null | head -n 20 || true
  else say "DIAG_KPPMODS_SETUP_MARKER missing-or-unreadable"; fi
  say "DIAG_KPPMODS_SETUP_MARKER_END"
  say "DIAG_PROBE_INSTALL_MARKER_BEGIN"
  if [ -s "$PROBE_DIR/rr-webview-probe-installed" ] && [ ! -L "$PROBE_DIR/rr-webview-probe-installed" ]; then
    grep -E '^(installed_version|runtime_recovery_schema|extension_id|enabled|enabled_before_install|install_method|native_target|installed_at)=' "$PROBE_DIR/rr-webview-probe-installed" 2>/dev/null | head -n 20 || true
  else say "DIAG_PROBE_INSTALL_MARKER missing-or-unreadable"; fi
  say "DIAG_PROBE_INSTALL_MARKER_END"
  say "DIAG_DISABLED_STATE_BEGIN"
  if [ -s "$DISABLED_FILE" ] && [ ! -L "$DISABLED_FILE" ]; then head -c 2048 "$DISABLED_FILE" 2>/dev/null || true; printf '\n'; else say "DIAG_DISABLED_STATE missing-or-unreadable"; fi
  say "DIAG_DISABLED_STATE_END"
  diag_tree source "$EXTENSION_PARENT"
  diag_tree runtime "$RUNTIME_EXTENSION_PARENT"
  diag_tree probe-private "$PROBE_DIR"
  say "DIAG_BROWSER_PROCESSES_BEGIN"
  for DIAG_PROC in /proc/[0-9]*; do
    [ -r "$DIAG_PROC/comm" ] || continue
    DIAG_COMM="$(cat "$DIAG_PROC/comm" 2>/dev/null || :)"
    case "$DIAG_COMM" in
      KPPMainApp|webreader)
        DIAG_PID="${DIAG_PROC##*/}"
        say "DIAG_PROCESS name=$DIAG_COMM pid=$DIAG_PID exe=$(readlink "$DIAG_PROC/exe" 2>/dev/null || echo unavailable)"
        if [ -r "$DIAG_PROC/status" ]; then grep -E '^(Name|State|PPid|Threads|VmRSS):' "$DIAG_PROC/status" 2>/dev/null | head -n 12 || true; fi
        ;;
    esac
  done
  say "DIAG_BROWSER_PROCESSES_END"
  if [ -n "${KPPMOD_CLI:-}" ] && [ -x "$KPPMOD_CLI" ]; then
    diag_command "kppmod-health" "$KPPMOD_CLI" --request health
    diag_command "kppmod-list" "$KPPMOD_CLI" list
  else say "DIAG_KPPMOD_CLI unavailable path=${KPPMOD_CLI:-not-resolved}"; fi
  say "FAILURE_DIAGNOSTICS_END"
}

cleanup() {
  if [ -n "$HEARTBEAT_PID" ]; then
    kill "$HEARTBEAT_PID" 2>/dev/null || true
    wait "$HEARTBEAT_PID" 2>/dev/null || true
    HEARTBEAT_PID=
  fi
  [ -z "$TEMP_STATE" ] || rm -f "$TEMP_STATE"
  [ "$STAGE_CREATED" -eq 0 ] || rm -rf "$STAGE_DIR"
  [ "$INSTALL_STAGE_CREATED" -eq 0 ] || rm -rf "$INSTALL_STAGE"
  if [ "$BACKUP_MOVED" -eq 1 ] && [ -d "$BACKUP_DIR" ]; then
    rm -rf "$EXTENSION_DIR"
    mv "$BACKUP_DIR" "$EXTENSION_DIR" 2>/dev/null || true
  fi
  if [ "$LOCK_OWNED" -eq 1 ]; then
    rm -f "$STATUS_FILE"
    rmdir "$LOCK" 2>/dev/null || true
  fi
}
fail() {
  FAILURE_RECORDED=1
  say "ERROR: $*"
  screen_status "Failed - local log saved"
  emit_failure_diagnostics "$*"
  upload_failure_log_async
  exit 1
}
recover_legacy_extension_artifacts() {
  RECOVERY_PARENT="$1"
  RECOVERY_SCOPE="$2"
  RESTORE_ALLOWED="$3"
  RECOVERY_LIVE="$RECOVERY_PARENT/royalroad-webview-probe"
  LEGACY_ARTIFACT_ROOT="$PROBE_DIR/legacy-extension-artifacts"
  LEGACY_SCOPE_DIR="$LEGACY_ARTIFACT_ROOT/$RECOVERY_SCOPE"
  LEGACY_ARTIFACT_ROOT_READY=0
  LEGACY_FOUND=0

  [ -d "$RECOVERY_PARENT" ] ||
    fail "KPP Mods extension scan directory is missing: $RECOVERY_PARENT"
  [ ! -L "$RECOVERY_PARENT" ] ||
    fail "Refusing to recover probe data through a symbolic-link scan directory: $RECOVERY_PARENT"
  say "Checking KPP Mods extension scan directory: $RECOVERY_PARENT"

  # KPP Mods r32 installedPackages() enumerates every immediate child of
  # runtimeRoot/extensions and rejects any directory whose manifest ID differs
  # from its basename. This includes hidden transaction directories.
  for LEGACY_ARTIFACT in \
    "$RECOVERY_PARENT"/.royalroad-webview-probe.backup.* \
    "$RECOVERY_PARENT"/.royalroad-webview-probe.new.*; do
    [ -e "$LEGACY_ARTIFACT" ] || [ -L "$LEGACY_ARTIFACT" ] || continue
    LEGACY_FOUND=1
    [ -d "$LEGACY_ARTIFACT" ] && [ ! -L "$LEGACY_ARTIFACT" ] ||
      fail "A legacy probe transaction path is not a real directory; refusing to alter it: $LEGACY_ARTIFACT"

    LEGACY_NAME="${LEGACY_ARTIFACT##*/}"
    case "$LEGACY_NAME" in
      .royalroad-webview-probe.backup.*)
        LEGACY_SUFFIX="${LEGACY_NAME##*.backup.}"
        case "$LEGACY_SUFFIX" in
          ''|*[!0-9]*) fail "A legacy probe backup has an unexpected name; refusing to alter it: $LEGACY_NAME" ;;
        esac
        # Restore only a complete backup from the canonical SDK source tree,
        # and only when the live source extension is absent. Never restore a
        # cache-only backup into the active runtime tree.
        if [ "$RESTORE_ALLOWED" = 1 ] &&
           [ -s "$LEGACY_ARTIFACT/manifest.json" ] &&
           grep -Fq '"id": "royalroad-webview-probe"' "$LEGACY_ARTIFACT/manifest.json" &&
           [ -s "$LEGACY_ARTIFACT/lib/libkppmods-rr-webview-probe.so" ] &&
           [ ! -e "$RECOVERY_LIVE" ] && [ ! -L "$RECOVERY_LIVE" ]; then
          mv "$LEGACY_ARTIFACT" "$RECOVERY_LIVE" ||
            fail "Could not restore the previous probe from its legacy source-store backup."
          say "Restored the previous probe from legacy source-store backup $LEGACY_NAME."
          continue
        fi
        ;;
      .royalroad-webview-probe.new.*)
        LEGACY_SUFFIX="${LEGACY_NAME##*.new.}"
        case "$LEGACY_SUFFIX" in
          ''|*[!0-9]*) fail "A legacy probe staging directory has an unexpected name; refusing to alter it: $LEGACY_NAME" ;;
        esac
        ;;
      *)
        continue
        ;;
    esac

    if [ "$LEGACY_ARTIFACT_ROOT_READY" -eq 0 ]; then
      [ ! -L "$PROBE_DIR" ] || fail "Refusing to archive legacy probe data through a symbolic link."
      [ ! -L "$LEGACY_ARTIFACT_ROOT" ] || fail "Refusing to archive legacy probe data through a symbolic link."
      if [ ! -d "$LEGACY_ARTIFACT_ROOT" ]; then
        [ ! -e "$LEGACY_ARTIFACT_ROOT" ] ||
          fail "The legacy probe recovery root exists but is not a directory."
        mkdir "$LEGACY_ARTIFACT_ROOT" ||
          fail "Could not create the private legacy probe recovery directory."
      fi
      [ ! -L "$LEGACY_SCOPE_DIR" ] || fail "Refusing to archive legacy probe data through a symbolic link."
      if [ ! -d "$LEGACY_SCOPE_DIR" ]; then
        [ ! -e "$LEGACY_SCOPE_DIR" ] ||
          fail "The legacy probe recovery scope exists but is not a directory."
        mkdir "$LEGACY_SCOPE_DIR" ||
          fail "Could not create the private legacy probe recovery scope."
      fi
      LEGACY_ARTIFACT_ROOT_READY=1
    fi

    LEGACY_DEST="$LEGACY_SCOPE_DIR/$LEGACY_NAME"
    if [ -e "$LEGACY_DEST" ] || [ -L "$LEGACY_DEST" ]; then
      LEGACY_DEST="$LEGACY_SCOPE_DIR/$LEGACY_NAME.$TXN_ID"
    fi
    [ ! -e "$LEGACY_DEST" ] && [ ! -L "$LEGACY_DEST" ] ||
      fail "A preserved legacy probe artifact already exists at $LEGACY_DEST; refusing to overwrite it."
    mv "$LEGACY_ARTIFACT" "$LEGACY_DEST" ||
      fail "Could not move a legacy probe transaction directory out of the KPP Mods scan path."
    say "Preserved legacy probe transaction directory from $RECOVERY_SCOPE scan path: $LEGACY_NAME"
  done

  if [ "$LEGACY_FOUND" -eq 0 ]; then
    say "No legacy probe transaction directories found in $RECOVERY_SCOPE scan path."
  fi
}
installer_exit() {
  EXIT_STATUS="$1"
  trap - EXIT
  if [ "$EXIT_STATUS" -ne 0 ] && [ "$FAILURE_RECORDED" -eq 0 ]; then
    FAILURE_RECORDED=1
    say "ERROR: Installer exited unexpectedly with status $EXIT_STATUS."
    screen_status "Failed - local log saved"
    emit_failure_diagnostics "unexpected shell exit status $EXIT_STATUS"
    upload_failure_log_async
  fi
  cleanup
  # Retire the one-time launcher only after the worker has finished all script commands.
  # Unlinking SELF in the main body can truncate the shell's unread input on Kindle storage.
  if [ "$EXIT_STATUS" -eq 0 ] && [ "$INSTALL_SUCCEEDED" -eq 1 ] && [ "$WORKER_MODE" -eq 1 ]; then
    if [ -f "$SELF" ] && [ ! -L "$SELF" ]; then
      if rm -f "$SELF"; then
        say "Retired the one-time installer after successful worker exit."
      else
        say "WARNING: Could not retire the one-time installer; KPM can remove it on the next Update All."
      fi
    fi
  fi
  exit "$EXIT_STATUS"
}
trap 'installer_exit "$?"' EXIT
trap 'exit 1' HUP INT TERM

if [ "$WORKER_MODE" -eq 0 ]; then
  [ "$(id -u)" = 0 ] || {
    echo "This installer must be launched with Kindle root privileges." >&2
    exit 1
  }
  command -v setsid >/dev/null 2>&1 || {
    echo "The detached worker utility is unavailable; no installation was started." >&2
    exit 1
  }
  mkdir "$LOCK" 2>/dev/null || {
    echo "The WebView probe installer is already running." >&2
    exit 1
  }
  say "Starting detached one-time WebView probe installation."
  screen_status "Preparing WebView probe"
  setsid /bin/sh -c 'sleep 2; exec /bin/sh "$1" --worker' sh "$SELF" \
    </dev/null >/dev/null 2>&1 &
  exit 0
fi

[ -d "$LOCK" ] || fail "The detached worker has no installation lock; tap the launcher again."
LOCK_OWNED=1
screen_status "Checking Kindle"
progress_heartbeat &
HEARTBEAT_PID=$!
[ "$(id -u)" = 0 ] || fail "Root privileges are required."
[ -s "$SDK_ENV" ] || fail "The eInk SDK environment is missing; complete KPP Mods setup first."
[ ! -L "$SDK_ROOT" ] || fail "Refusing to install through a symbolic link at the SDK root."
[ -s "$KPPMODS_MARKER" ] || fail "The KPP Mods setup marker is missing; complete KPP Mods setup first."
grep -Fqx 'package_version=2.0.0+git.r32.172e9a9-r1' "$KPPMODS_MARKER" ||
  fail "The installed KPP Mods version is not the reviewed 2.0.0+git.r32.172e9a9-r1 build."
[ -s "$PAYLOAD" ] || fail "The direct-install WebView probe payload is missing from the private installation folder."
[ -s "$CHECKSUM" ] || fail "The WebView probe payload checksum is missing."
command -v tar >/dev/null 2>&1 || fail "The Kindle tar utility is unavailable."
command -v sha256sum >/dev/null 2>&1 || fail "sha256sum is required to verify the probe payload."

# Do not race the SDK userstore handover used by the USB overlay.
if [ -f /var/run/eink-sdk-userstore.lock ]; then
  command -v flock >/dev/null 2>&1 || fail "The SDK userstore lock exists but flock is unavailable."
  exec 9</var/run/eink-sdk-userstore.lock
  flock -sn 9 || fail "The SDK userstore is busy; safely eject USB and retry when the Kindle is back in local mode."
  if [ -r /var/run/kppmods/userstore ]; then
    USERSTORE_PHASE="$(cat /var/run/kppmods/userstore 2>/dev/null || :)"
    [ "$USERSTORE_PHASE" = local ] || fail "The SDK userstore is not local; safely eject USB and retry."
  fi
fi

screen_status "Checking KPP Mods"
. "$SDK_ENV"
KPPMOD_CLI="$(command -v kppmod 2>/dev/null || :)"
[ -n "$KPPMOD_CLI" ] && [ -x "$KPPMOD_CLI" ] || fail "The KPP Mods command is unavailable."

HEALTH_OUTPUT="$("$KPPMOD_CLI" --request health </dev/null 2>&1)" ||
  fail "KPP Mods did not answer its health request: $HEALTH_OUTPUT"
case "$HEALTH_OUTPUT" in
  *'"ready":true'*) ;;
  *) fail "KPP Mods is not ready: $HEALTH_OUTPUT" ;;
esac

find_kppmainapp_pid() {
  for PROC in /proc/[0-9]*; do
    EXE="$(readlink "$PROC/exe" 2>/dev/null || :)"
    case "$EXE" in */KPPMainAppV2) basename "$PROC"; return 0 ;; esac
  done
  return 0
}
KPP_PID_BEFORE="$(find_kppmainapp_pid)"
say "KPPMainApp PID before installation: ${KPP_PID_BEFORE:-not-running}"

screen_status "Verifying probe payload"
(cd "$PROBE_DIR" && sha256sum -c "$PAYLOAD_NAME.sha256") ||
  fail "The direct-install probe payload failed its SHA-256 check."

# The SDK opkg 'overlay_root' option does not redirect extraction: opkg still
# writes to dest root '/'. KPP Mods discovers manifest directories in
# $SDK_ROOT/usr/lib/kppmods/extensions, so install the two verified files there
# directly rather than creating another stale opkg registration.
ARCHIVE_LIST="$(tar -tzf "$PAYLOAD")" ||
  fail "The direct-install probe payload is not a readable tar.gz archive."
EXPECTED_MANIFEST='usr/lib/kppmods/extensions/royalroad-webview-probe/manifest.json'
EXPECTED_MODULE='usr/lib/kppmods/extensions/royalroad-webview-probe/lib/libkppmods-rr-webview-probe.so'
ENTRY_COUNT="$(printf '%s\n' "$ARCHIVE_LIST" | wc -l | tr -d ' ')"
[ "$ENTRY_COUNT" = 2 ] || fail "The probe payload must contain exactly two files; unexpected archive entries were found."
printf '%s\n' "$ARCHIVE_LIST" | grep -Fqx "$EXPECTED_MANIFEST" ||
  fail "The probe payload is missing its KPP Mods manifest."
printf '%s\n' "$ARCHIVE_LIST" | grep -Fqx "$EXPECTED_MODULE" ||
  fail "The probe payload is missing its native module."

mkdir "$STAGE_DIR" || fail "Could not create a private payload staging directory."
STAGE_CREATED=1
tar -xzf "$PAYLOAD" -C "$STAGE_DIR" ||
  fail "Could not extract the verified WebView probe payload."
STAGED_EXTENSION="$STAGE_DIR/usr/lib/kppmods/extensions/royalroad-webview-probe"
[ -s "$STAGED_EXTENSION/manifest.json" ] ||
  fail "The staged probe manifest is missing or empty."
[ -s "$STAGED_EXTENSION/lib/libkppmods-rr-webview-probe.so" ] ||
  fail "The staged probe native module is missing or empty."
grep -Fq '"id": "royalroad-webview-probe"' "$STAGED_EXTENSION/manifest.json" ||
  fail "The staged manifest has an unexpected extension ID."
grep -Fq "\"version\": \"$PROBE_VERSION\"" "$STAGED_EXTENSION/manifest.json" ||
  fail "The staged manifest has an unexpected extension version."

# Repair leftover transaction directories from pre-v1.1.207 installers
# before asking KPP Mods to enumerate extensions. KPP Mods rejects these old
# hidden backup/staging directories as extension manifest mismatches.
mkdir -p "$EXTENSION_PARENT" || fail "Could not create the KPP Mods extension directory."
[ ! -L "$PROBE_DIR" ] || fail "Refusing to recover legacy probe data through a symbolic link."
[ ! -L "$EXTENSION_PARENT" ] || fail "Refusing to inspect a symbolic link at the KPP Mods extension directory."
[ ! -L "$EXTENSION_DIR" ] || fail "Refusing to recover over a symbolic link at the WebView probe destination."
[ ! -e "$EXTENSION_DIR" ] || [ -d "$EXTENSION_DIR" ] ||
  fail "The WebView probe destination exists but is not a directory."
case "$INSTALL_STAGE" in
  "$EXTENSION_PARENT"/*) fail "Refusing to place an install staging directory inside the KPP Mods extension scan path." ;;
esac
case "$BACKUP_DIR" in
  "$EXTENSION_PARENT"/*) fail "Refusing to place a rollback directory inside the KPP Mods extension scan path." ;;
esac
screen_status "Cleaning KPP scan directories"
recover_legacy_extension_artifacts "$EXTENSION_PARENT" source 1
recover_legacy_extension_artifacts "$RUNTIME_EXTENSION_PARENT" runtime 0

# Refresh the generated cache after removing legacy cache entries and repairing
# the canonical source tree. This must happen BEFORE kppmod list: the CLI scans
# /var/local/kppmods/current/lib/kppmods/extensions, not the source store.
screen_status "Refreshing clean KPP cache"
RECOVERY_CACHE_OUTPUT="$("$KPPMOD_CLI" --prepare-runtime 2>&1)" ||
  fail "KPP Mods could not rebuild its active runtime cache after legacy cleanup: $RECOVERY_CACHE_OUTPUT"
[ -z "$RECOVERY_CACHE_OUTPUT" ] || say "KPP Mods clean-cache preparation: $RECOVERY_CACHE_OUTPUT"

# Inspect the current package state before touching the disabled-ID list. An
# already-installed and enabled probe reflects an explicit choice in KPP Mods
# Settings; a repair must not silently undo that choice.
PREINSTALL_LIST_OUTPUT="$("$KPPMOD_CLI" list 2>&1)" ||
  fail "Could not inspect the existing KPP Mods extension list: $PREINSTALL_LIST_OUTPUT"
PREINSTALL_PROBE_ENTRY="$(printf '%s\n' "$PREINSTALL_LIST_OUTPUT" | tr '{' '\n' | grep -F 'royalroad-webview-probe' | head -n 1)"
PREINSTALL_PROBE_PRESENT=0
PREINSTALL_PROBE_ENABLED=unknown
if [ -n "$PREINSTALL_PROBE_ENTRY" ]; then
  PREINSTALL_PROBE_PRESENT=1
  if printf '%s\n' "$PREINSTALL_PROBE_ENTRY" | grep -Eq '"enabled"[[:space:]]*:[[:space:]]*true'; then
    PREINSTALL_PROBE_ENABLED=true
  elif printf '%s\n' "$PREINSTALL_PROBE_ENTRY" | grep -Eq '"enabled"[[:space:]]*:[[:space:]]*false'; then
    PREINSTALL_PROBE_ENABLED=false
  fi
fi

screen_status "Preserving probe setting"
ARRAY_PATTERN="^[[:space:]]*\\[([[:space:]]*\"[a-z0-9][a-z0-9.-]*\"([[:space:]]*,[[:space:]]*\"[a-z0-9][a-z0-9.-]*\")*)?[[:space:]]*\\][[:space:]]*$"
if [ "$PREINSTALL_PROBE_PRESENT" -eq 1 ]; then
  if [ "$PREINSTALL_PROBE_ENABLED" = true ]; then
    say "The existing probe is enabled; preserving the user's setting."
    # A previous installer run may have left this ID in disabled.json even
    # though KPP Mods reports the extension enabled. Remove only this exact ID
    # from a known-good string array so that the enabled choice also survives
    # the next KPP Mods reload. Never rewrite a malformed or linked state file.
    if [ -s "$DISABLED_FILE" ] && [ ! -L "$DISABLED_FILE" ] &&
       [ ! -L "$STATE_DIR" ] &&
       [ "$(awk 'END { print NR }' "$DISABLED_FILE")" -eq 1 ] &&
       grep -Eq "$ARRAY_PATTERN" "$DISABLED_FILE" &&
       grep -Eq '"royalroad-webview-probe"' "$DISABLED_FILE"; then
      TEMP_STATE="$DISABLED_FILE.new.$$"
      sed -E \
        's/,"royalroad-webview-probe"//g; s/"royalroad-webview-probe",//g; s/"royalroad-webview-probe"//g; s/\[,/[/g; s/,,/,/g; s/,\]/\]/g' \
        "$DISABLED_FILE" > "$TEMP_STATE"
      if grep -Eq "$ARRAY_PATTERN" "$TEMP_STATE" &&
         ! grep -Eq '"royalroad-webview-probe"' "$TEMP_STATE" &&
         mv -f "$TEMP_STATE" "$DISABLED_FILE"; then
        TEMP_STATE=
        say "Removed the stale disabled marker for the already-enabled probe."
      else
        rm -f "$TEMP_STATE"
        TEMP_STATE=
        say "WARNING: Could not safely remove the stale disabled marker; the original state file was left unchanged."
      fi
    fi
  elif [ "$PREINSTALL_PROBE_ENABLED" = false ]; then
    say "The existing probe is disabled; preserving the user's setting."
  else
    say "NOTICE: The existing probe's enabled state is not exposed; leaving the disabled-state file untouched."
  fi
else
  # First-time installation: keep the optional extension disabled until the
  # user deliberately enables it in KPP Mods Settings.
  mkdir -p "$STATE_DIR"
  [ ! -L "$STATE_DIR" ] || fail "Refusing to edit a symlink at the KPP Mods state directory."
  [ ! -L "$DISABLED_FILE" ] || fail "Refusing to edit a symlink at the disabled-state file."
  if [ -s "$DISABLED_FILE" ]; then
    # KPP Mods r32 serializes Disabled (std::set<string>) as one compact JSON array.
    if [ "$(awk 'END { print NR }' "$DISABLED_FILE")" -ne 1 ] ||
       ! grep -Eq "$ARRAY_PATTERN" "$DISABLED_FILE"; then
      fail "The KPP Mods disabled-state file is not a valid compact JSON string array; it was left unchanged."
    fi
    if ! grep -Eq '"royalroad-webview-probe"' "$DISABLED_FILE"; then
      TEMP_STATE="$DISABLED_FILE.new.$$"
      if grep -Eq "^[[:space:]]*\\[[[:space:]]*\\][[:space:]]*$" "$DISABLED_FILE"; then
        printf '%s\n' '["royalroad-webview-probe"]' > "$TEMP_STATE"
      else
        sed -E 's/][[:space:]]*$/,"royalroad-webview-probe"]/' "$DISABLED_FILE" > "$TEMP_STATE"
      fi
      grep -Eq "$ARRAY_PATTERN" "$TEMP_STATE" ||
        fail "The updated disabled-state data did not pass JSON-array validation; the original was left unchanged."
      grep -Eq '"royalroad-webview-probe"' "$TEMP_STATE" ||
        fail "Could not verify the disabled-extension list update."
      mv -f "$TEMP_STATE" "$DISABLED_FILE" ||
        fail "Could not save the disabled-extension list."
      TEMP_STATE=
      say "Added royalroad-webview-probe to the disabled-extension set for its first installation."
    else
      say "The probe ID is already present in the disabled-extension set."
    fi
  else
    printf '%s\n' '["fake-registration","koreader","royalroad-webview-probe"]' > "$DISABLED_FILE" ||
      fail "Could not create the disabled-extension list."
    say "Created the default disabled set including royalroad-webview-probe."
  fi
  chmod 600 "$DISABLED_FILE" 2>/dev/null || true
fi

[ ! -e "$INSTALL_STAGE" ] || fail "A previous incomplete private probe staging directory exists."
case "$INSTALL_STAGE" in
  "$EXTENSION_PARENT"/*) fail "Refusing to place an install staging directory inside the KPP Mods extension scan path." ;;
esac
case "$BACKUP_DIR" in
  "$EXTENSION_PARENT"/*) fail "Refusing to place a rollback directory inside the KPP Mods extension scan path." ;;
esac
[ ! -e "$BACKUP_DIR" ] || fail "A previous private probe backup directory exists; refusing to overwrite it."

mkdir "$INSTALL_STAGE" || fail "Could not create the atomic probe install staging directory."
INSTALL_STAGE_CREATED=1
cp -R "$STAGED_EXTENSION/." "$INSTALL_STAGE/" ||
  fail "Could not copy the verified probe payload into the SDK store."
chmod 644 "$INSTALL_STAGE/manifest.json" ||
  fail "Could not set the probe manifest permissions."
chmod 755 "$INSTALL_STAGE/lib/libkppmods-rr-webview-probe.so" ||
  fail "Could not set the native module permissions."
[ -s "$INSTALL_STAGE/manifest.json" ] &&
[ -s "$INSTALL_STAGE/lib/libkppmods-rr-webview-probe.so" ] ||
  fail "The staged SDK extension directory failed its file checks."

screen_status "Copying disabled probe"
if [ -e "$EXTENSION_DIR" ]; then
  mv "$EXTENSION_DIR" "$BACKUP_DIR" ||
    fail "Could not preserve the previous probe directory before replacement."
  BACKUP_MOVED=1
fi
if ! mv "$INSTALL_STAGE" "$EXTENSION_DIR"; then
  fail "Could not place the probe files in the KPP Mods SDK source store."
fi
INSTALL_STAGE_CREATED=0
[ -s "$EXTENSION_DIR/manifest.json" ] &&
[ -s "$EXTENSION_DIR/lib/libkppmods-rr-webview-probe.so" ] ||
  fail "The installed SDK extension directory failed its final file checks."
say "Installed and verified the manifest and native module directly under the KPP Mods SDK source store."
say "No opkg package registration or read-only root filesystem write was attempted."

# Refresh the KPP Mods source-store cache only. Never reconcile, restart an
# Upstart job, replace the kppmod executable, or stop/relaunch KPPMainApp.
screen_status "Refreshing runtime cache"
say "Preparing KPP Mods runtime cache without restarting KPP or changing its runtime."
PREPARE_OUTPUT="$("$KPPMOD_CLI" --prepare-runtime 2>&1)" ||
  fail "KPP Mods could not refresh its source-store cache (no restart was requested): $PREPARE_OUTPUT"
[ -z "$PREPARE_OUTPUT" ] || say "KPP Mods cache preparation: $PREPARE_OUTPUT"

KPP_PID_AFTER="$(find_kppmainapp_pid)"
if [ -n "$KPP_PID_BEFORE" ] && [ "$KPP_PID_BEFORE" = "$KPP_PID_AFTER" ]; then
  say "KPPMainApp PID unchanged ($KPP_PID_AFTER); the running browser process was preserved."
else
  say "NOTICE: KPPMainApp PID changed independently (before=${KPP_PID_BEFORE:-not-running} after=${KPP_PID_AFTER:-not-running}). No restart command was issued."
fi
screen_status "Checking extension list"

LIST_OUTPUT="$("$KPPMOD_CLI" list 2>&1)" ||
  fail "Could not verify the extension list: $LIST_OUTPUT"
PROBE_ENTRY="$(printf '%s\n' "$LIST_OUTPUT" | tr '{' '\n' | grep -F 'royalroad-webview-probe' | head -n 1)"
[ -n "$PROBE_ENTRY" ] ||
  fail "The probe extension directory was not discovered by kppmod list after cache refresh."

PROBE_ENABLED=unknown
if printf '%s\n' "$PROBE_ENTRY" | grep -Eq '"enabled"[[:space:]]*:[[:space:]]*true'; then
  PROBE_ENABLED=true
elif printf '%s\n' "$PROBE_ENTRY" | grep -Eq '"enabled"[[:space:]]*:[[:space:]]*false'; then
  PROBE_ENABLED=false
fi
if [ "$PROBE_ENABLED" = unknown ]; then
  say "NOTICE: KPP Mods discovered the probe but did not expose a boolean enabled state; this does not invalidate file installation."
else
  say "KPP Mods reports the probe enabled=$PROBE_ENABLED."
fi
if [ "$PREINSTALL_PROBE_PRESENT" -eq 1 ] &&
   [ "$PREINSTALL_PROBE_ENABLED" != unknown ] &&
   [ "$PROBE_ENABLED" != unknown ] &&
   [ "$PREINSTALL_PROBE_ENABLED" != "$PROBE_ENABLED" ]; then
  say "WARNING: The reported enable state changed from $PREINSTALL_PROBE_ENABLED to $PROBE_ENABLED during cache preparation; the installer did not request this change."
fi

if [ "$BACKUP_MOVED" -eq 1 ]; then
  rm -rf "$BACKUP_DIR"
  BACKUP_MOVED=0
fi

{
  printf '%s\n' "installed_version=$PROBE_VERSION"
  printf '%s\n' "runtime_recovery_schema=$RECOVERY_SCHEMA"
  printf '%s\n' "extension_id=royalroad-webview-probe"
  printf '%s\n' "enabled=$PROBE_ENABLED"
  printf '%s\n' "enabled_before_install=$PREINSTALL_PROBE_ENABLED"
  printf '%s\n' "install_method=direct-sdk-source-store"
  printf '%s\n' "native_target=kppmainapp+webreader"
  printf '%s\n' "installed_at=$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo unknown)"
} > "$PROBE_DIR/rr-webview-probe-installed"

# The EXIT handler removes the launcher after the worker has finished parsing and executing it.
INSTALL_SUCCEEDED=1
say "SUCCESS: the KPPMainApp/WebReader Royal Road page-text probe was installed and discovered without restarting KPP."
say "The existing enable choice was preserved. No KPP service or kppmod executable was restarted or replaced."
say "The updated module is picked up the next time KPPMainApp or WebReader starts normally; no Kindle reboot or KPP Mods reinstall is required."
say "The URL is used only for an internal royalroad.com host check and is never logged; no cookies or JavaScript execution are used."
if [ "$PROBE_ENABLED" = true ]; then
  screen_status "Installed - probe enabled"
elif [ "$PROBE_ENABLED" = false ]; then
  say "Next action, only if desired: enable Royal Road WebView Probe in KPP Mods Settings > Extensions."
  screen_status "Installed - still disabled"
else
  screen_status "Installed - state unknown"
fi
exit 0
