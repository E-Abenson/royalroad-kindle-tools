#!/bin/sh
# Name: Install Royal Road WebView Probe
# One-time source-store install. The probe is deliberately disabled and activation is deferred to a later KPP Mods start.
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
RECOVERY_SCHEMA=deferred-activation-no-live-cache-mutation-v1
STATE_DIR="$SDK_ROOT/var/lib/kppmods"
DISABLED_FILE="$STATE_DIR/disabled.json"
LOG="$PROBE_DIR/rr-webview-probe-install.log"
TOOLS_VERSION=1.1.215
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
APPMGRD_STOPPED_BY_INSTALLER=0
RESUME_CONTEXT=app://com.lab126.booklet.home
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
  diag_command "upstart-kppmainapp-status" /sbin/initctl status kppmainapp
  diag_command "upstart-webreader-status" /sbin/initctl status webreader
  diag_command "upstart-appmgrd-status" /sbin/initctl status appmgrd
  if probe_module_loaded_in_job kppmainapp; then say "DIAG_PROBE_MAPPED_KPPMAINAPP=true"; else say "DIAG_PROBE_MAPPED_KPPMAINAPP=false"; fi
  if probe_module_loaded_in_job webreader; then say "DIAG_PROBE_MAPPED_WEBREADER=true"; else say "DIAG_PROBE_MAPPED_WEBREADER=false"; fi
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
  if [ "$APPMGRD_STOPPED_BY_INSTALLER" -eq 1 ]; then
    if ! restore_appmgrd_after_reload; then
      say "CRITICAL: appmgrd restoration did not fully complete; see the Upstart/LIPC diagnostics below."
    fi
  fi
  say "ERROR: $*"
  screen_status "Failed - local log saved"
  emit_failure_diagnostics "$*"
  upload_failure_log_async
  exit 1
}
ensure_probe_disabled_for_next_start() {
  [ -d "$STATE_DIR" ] && [ ! -L "$STATE_DIR" ] ||
    fail "The KPP Mods persistent state directory is missing or unsafe."
  [ ! -L "$DISABLED_FILE" ] ||
    fail "The KPP Mods disabled-extension state is a symbolic link; refusing to change it."
  command -v flock >/dev/null 2>&1 ||
    fail "flock is required to update the next-start safe state atomically."

  RUNTIME_STATE_DIR="/var/local/kppmods/state"
  RUNTIME_STATE_LOCK="$RUNTIME_STATE_DIR/state.lock"
  [ -d "$RUNTIME_STATE_DIR" ] && [ ! -L "$RUNTIME_STATE_DIR" ] ||
    fail "The KPP Mods runtime state directory is unavailable."
  [ ! -L "$RUNTIME_STATE_LOCK" ] ||
    fail "The KPP Mods state lock is a symbolic link; refusing to change it."
  : >> "$RUNTIME_STATE_LOCK" ||
    fail "Could not open the KPP Mods state lock."
  exec 8<>"$RUNTIME_STATE_LOCK"
  flock -x 8 || fail "Could not lock KPP Mods state before changing the next-start safe state."

  if [ -s "$DISABLED_FILE" ]; then
    CURRENT_DISABLED="$(tr -d '[:space:]' < "$DISABLED_FILE")"
    printf '%s\n' "$CURRENT_DISABLED" |
      grep -Eq '^\[\]$|^\["[a-z0-9.-]+"(,"[a-z0-9.-]+")*\]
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
  if [ "$APPMGRD_STOPPED_BY_INSTALLER" -eq 1 ]; then
    if ! restore_appmgrd_after_reload; then
      say "CRITICAL: final appmgrd recovery attempt failed; the diagnostic report will include current Upstart state."
    fi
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
find_webreader_pid() {
  for PROC in /proc/[0-9]*; do
    EXE="$(readlink "$PROC/exe" 2>/dev/null || :)"
    case "$EXE" in */webreader) basename "$PROC"; return 0 ;; esac
  done
  return 0
}

probe_module_loaded_in_job() {
  TARGET_JOB="$1"
  for PROC in /proc/[0-9]*; do
    [ -r "$PROC/maps" ] || continue
    EXE="$(readlink "$PROC/exe" 2>/dev/null || :)"
    case "$TARGET_JOB:$EXE" in
      kppmainapp:*/KPPMainApp|kppmainapp:*/KPPMainAppV1|kppmainapp:*/KPPMainAppV2|webreader:*/webreader) ;;
      *) continue ;;
    esac
    if grep -Fq 'libkppmods-rr-webview-probe.so' "$PROC/maps" 2>/dev/null; then
      return 0
    fi
  done
  return 1
}

wait_for_probe_in_both_targets() {
  WAIT_COUNT=0
  while [ "$WAIT_COUNT" -lt 60 ]; do
    if probe_module_loaded_in_job kppmainapp &&
       probe_module_loaded_in_job webreader; then
      return 0
    fi
    sleep 1
    WAIT_COUNT=$((WAIT_COUNT + 1))
  done
  return 1
}

# Mirror KPP Mods' safe reload ordering: stop appmgrd first, remember the
# active KPP settings context, then stop/restart KPPMainApp. KPP Mods r32
# otherwise uses a normal Upstart stop that can loop for ~90 seconds.
prepare_appmgrd_for_reload() {
  APPMGRD_STATUS="$(/sbin/initctl status appmgrd 2>&1 || :)"
  case "$APPMGRD_STATUS" in
    *start/running*)
      ACTIVE_CONTEXT="$(/usr/bin/lipc-get-prop com.lab126.appmgrd activeContext 2>&1 || :)"
      case "$ACTIVE_CONTEXT" in
        *KPP_SETTINGS*)
          SAVED_CONTEXT="$(printf '%s\n' "$ACTIVE_CONTEXT" | sed -n 's/.*\(app:\/\/[^[:space:]]*\).*/\1/p' | head -n 1)"
          [ -z "$SAVED_CONTEXT" ] || RESUME_CONTEXT="$SAVED_CONTEXT"
          ;;
      esac
      say "Saved Kindle interface resume context: $RESUME_CONTEXT"
      if /sbin/initctl stop appmgrd; then
        APPMGRD_STOPPED_BY_INSTALLER=1
        say "Stopped appmgrd before KPPMainApp reload."
      else
        fail "Could not stop appmgrd before the controlled KPPMainApp reload: $APPMGRD_STATUS"
      fi
      ;;
    *stop/waiting*)
      say "appmgrd was already stopped; installer will not claim ownership of it."
      ;;
    *)
      fail "appmgrd is in an unexpected state; refusing to begin KPPMainApp reload: $APPMGRD_STATUS"
      ;;
  esac
}

restore_appmgrd_after_reload() {
  [ "$APPMGRD_STOPPED_BY_INSTALLER" -eq 1 ] || return 0
  APPMGRD_STATUS="$(/sbin/initctl status appmgrd 2>&1 || :)"
  case "$APPMGRD_STATUS" in
    *start/running*)
      say "appmgrd is already running after KPP Mods activation."
      APPMGRD_STOPPED_BY_INSTALLER=0
      ;;
    *)
      if /sbin/initctl start appmgrd; then
        APPMGRD_STOPPED_BY_INSTALLER=0
        say "Restarted appmgrd after KPPMainApp reload."
      else
        say "ERROR: Could not restart appmgrd."
        return 1
      fi
      ;;
  esac

  APPMGRD_READY=0
  APPMGRD_WAIT=0
  APPMGRD_TAB="$(printf '\t')"
  while [ "$APPMGRD_WAIT" -lt 60 ]; do
    APPMGRD_PROBE="$(/usr/bin/lipc-probe com.lab126.KPPMainApp 2>&1 || :)"
    case "$APPMGRD_PROBE" in
      *"$APPMGRD_TAB"go*) APPMGRD_READY=1; break ;;
    esac
    sleep 1
    APPMGRD_WAIT=$((APPMGRD_WAIT + 1))
  done
  [ "$APPMGRD_READY" -eq 1 ] || {
    say "ERROR: KPPMainApp did not register with LIPC after appmgrd restart: $APPMGRD_PROBE"
    return 1
  }

  if /usr/bin/lipc-set-prop com.lab126.appmgrd start "$RESUME_CONTEXT"; then
    say "Restored Kindle interface context: $RESUME_CONTEXT"
    return 0
  fi
  say "ERROR: Could not reopen the previous Kindle interface context: $RESUME_CONTEXT"
  return 1
}

safe_kppmainapp_stop_abort() {
  if [ "$SAFE_STOP_PAUSED" -eq 1 ]; then
    if [ "$SAFE_STOP_REQUESTED" -eq 1 ]; then
      kill -KILL "$SAFE_STOP_PID" 2>/dev/null || true
    else
      kill -CONT "$SAFE_STOP_PID" 2>/dev/null || true
    fi
  fi
  fail "$1"
}

# KPP Mods r32's restartJob() sends a normal stop to KPPMainApp. Newer upstream
# code first pauses the exact Upstart-owned process, clears only its own crash
# marker, then asks Upstart to stop it. Doing this here makes r32 see
# stop/waiting and avoids its repeated stop/start timeout and crash-recovery path.
safe_stop_kppmainapp_for_reload() {
  SAFE_STOP_PID=
  SAFE_STOP_PAUSED=0
  SAFE_STOP_REQUESTED=0
  SAFE_STOP_STATUS=
  SAFE_STOP_DEADLINE=$(($(date '+%s' 2>/dev/null || echo 0) + 30))

  while :; do
    SAFE_STOP_STATUS="$(/sbin/initctl status kppmainapp 2>&1 || :)"
    case "$SAFE_STOP_STATUS" in
      *stop/waiting*)
        say "KPPMainApp Upstart job is already stopped; safe pre-reload stop is unnecessary."
        return 0
        ;;
      *start/running*) break ;;
    esac
    SAFE_STOP_NOW="$(date '+%s' 2>/dev/null || echo 0)"
    [ "$SAFE_STOP_NOW" -lt "$SAFE_STOP_DEADLINE" ] ||
      fail "KPPMainApp Upstart job did not reach a stable start/running or stop/waiting state: $SAFE_STOP_STATUS"
    sleep 1
  done

  SAFE_STOP_PID="$(printf '%s\n' "$SAFE_STOP_STATUS" | sed -n 's/.*process \([0-9][0-9]*\).*/\1/p')"
  case "$SAFE_STOP_PID" in
    ''|*[!0-9]*) fail "Could not identify the Upstart-owned KPPMainApp process from: $SAFE_STOP_STATUS" ;;
  esac
  SAFE_STOP_PROC="/proc/$SAFE_STOP_PID"
  SAFE_STOP_EXE="$(readlink "$SAFE_STOP_PROC/exe" 2>/dev/null || :)"
  case "$SAFE_STOP_EXE" in
    */KPPMainApp|*/KPPMainAppV1|*/KPPMainAppV2) ;;
    *) fail "Refusing to stop PID $SAFE_STOP_PID: it is not the stock KPPMainApp executable ($SAFE_STOP_EXE)." ;;
  esac

  kill -STOP "$SAFE_STOP_PID" 2>/dev/null ||
    fail "Could not safely pause the Upstart-owned KPPMainApp process."
  SAFE_STOP_PAUSED=1
  SAFE_STOP_COUNT=0
  SAFE_STOP_STATE=
  while [ "$SAFE_STOP_COUNT" -lt 5 ]; do
    SAFE_STOP_STATE="$(sed 's/.*) //' "$SAFE_STOP_PROC/stat" 2>/dev/null | cut -d ' ' -f 1 || :)"
    case "$SAFE_STOP_STATE" in T|t) break ;; esac
    sleep 1
    SAFE_STOP_COUNT=$((SAFE_STOP_COUNT + 1))
  done
  case "$SAFE_STOP_STATE" in
    T|t) ;;
    *) safe_kppmainapp_stop_abort "KPPMainApp did not enter the stopped state after SIGSTOP." ;;
  esac

  SAFE_STOP_FLAG="$(tr '\000' '\n' < "$SAFE_STOP_PROC/environ" 2>/dev/null | sed -n 's/^KPPMAINAPP_FLAG_FILE=//p' | head -n 1 || :)"
  SAFE_STOP_MARKER_ID=
  if [ -n "$SAFE_STOP_FLAG" ]; then
    case "$SAFE_STOP_FLAG" in
      /tmp/*|/var/run/*) ;;
      *) safe_kppmainapp_stop_abort "Refusing to alter KPP's crash marker outside /tmp or /var/run." ;;
    esac
    case "$SAFE_STOP_FLAG" in
      *'/../'*|*'/./'*|*/..|*/.|*'//'*) safe_kppmainapp_stop_abort "KPP's crash marker path is not normalized; refusing to alter it." ;;
    esac
    if [ -e "$SAFE_STOP_FLAG" ] || [ -L "$SAFE_STOP_FLAG" ]; then
      [ -f "$SAFE_STOP_FLAG" ] && [ ! -L "$SAFE_STOP_FLAG" ] ||
        safe_kppmainapp_stop_abort "KPP's crash marker is not a regular file; refusing to alter it."
      SAFE_STOP_MARKER_ID="$(stat -c '%d:%i' "$SAFE_STOP_FLAG" 2>/dev/null)" ||
        safe_kppmainapp_stop_abort "Could not safely identify KPP's crash marker."
    fi
  fi

  if ! /sbin/initctl stop --no-wait kppmainapp; then
    safe_kppmainapp_stop_abort "Upstart refused the safe no-wait stop request for KPPMainApp."
  fi
  SAFE_STOP_REQUESTED=1

  if [ -n "$SAFE_STOP_MARKER_ID" ] && { [ -e "$SAFE_STOP_FLAG" ] || [ -L "$SAFE_STOP_FLAG" ]; }; then
    SAFE_STOP_CURRENT_ID="$(stat -c '%d:%i' "$SAFE_STOP_FLAG" 2>/dev/null || :)"
    [ "$SAFE_STOP_CURRENT_ID" = "$SAFE_STOP_MARKER_ID" ] ||
      safe_kppmainapp_stop_abort "KPP's crash marker changed during the safe stop; it was not removed."
    rm -f "$SAFE_STOP_FLAG" ||
      safe_kppmainapp_stop_abort "Could not clear KPP's verified crash marker before terminating the paused process."
    say "Cleared the verified KPPMainApp crash marker for this controlled reload."
  fi

  kill -KILL "$SAFE_STOP_PID" 2>/dev/null ||
    [ ! -d "$SAFE_STOP_PROC" ] ||
    safe_kppmainapp_stop_abort "Could not terminate the paused KPPMainApp process after Upstart accepted the stop."
  SAFE_STOP_COUNT=0
  SAFE_STOP_CONFIRMED=0
  while [ "$SAFE_STOP_COUNT" -lt 30 ]; do
    SAFE_STOP_STATUS="$(/sbin/initctl status kppmainapp 2>&1 || :)"
    case "$SAFE_STOP_STATUS" in
      *stop/waiting*) SAFE_STOP_CONFIRMED=1; break ;;
    esac
    sleep 1
    SAFE_STOP_COUNT=$((SAFE_STOP_COUNT + 1))
  done
  [ "$SAFE_STOP_CONFIRMED" -eq 1 ] ||
    fail "KPPMainApp did not reach stop/waiting after its controlled stop: $SAFE_STOP_STATUS"

  SAFE_STOP_PAUSED=0
  SAFE_STOP_REQUESTED=0
  say "KPPMainApp is safely stopped under Upstart; KPP Mods can now start it with the new probe configuration."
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

# Clean only the old private transaction directories left by earlier probe
# installers. Do not rebuild/switch the active KPP runtime cache here: its
# current process may still be using files from the old immutable cache.
mkdir -p "$EXTENSION_PARENT" || fail "Could not create the KPP Mods source extension directory."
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

screen_status "Checking KPP scan directories"
recover_legacy_extension_artifacts "$EXTENSION_PARENT" source 1
recover_legacy_extension_artifacts "$RUNTIME_EXTENSION_PARENT" runtime 0

# Record the state currently held by the live broker for diagnostics only.
PREINSTALL_LIST_OUTPUT="$("$KPPMOD_CLI" list 2>&1)" ||
  fail "Could not inspect the existing KPP Mods extension list: $PREINSTALL_LIST_OUTPUT"
PREINSTALL_PROBE_ENTRY="$(printf '%s\n' "$PREINSTALL_LIST_OUTPUT" | tr '{' '\n' | grep -F 'royalroad-webview-probe' | head -n 1)"
PREINSTALL_PROBE_ENABLED=not-installed
if [ -n "$PREINSTALL_PROBE_ENTRY" ]; then
  if printf '%s\n' "$PREINSTALL_PROBE_ENTRY" | grep -Eq '"enabled"[[:space:]]*:[[:space:]]*true'; then
    PREINSTALL_PROBE_ENABLED=true
  elif printf '%s\n' "$PREINSTALL_PROBE_ENTRY" | grep -Eq '"enabled"[[:space:]]*:[[:space:]]*false'; then
    PREINSTALL_PROBE_ENABLED=false
  else
    PREINSTALL_PROBE_ENABLED=unknown
  fi
fi
say "Live broker state before source-store update: probe enabled=$PREINSTALL_PROBE_ENABLED."

[ ! -e "$INSTALL_STAGE" ] || fail "A previous incomplete private probe staging directory exists."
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
  fail "The staged probe extension directory failed its file checks."

screen_status "Installing disabled probe"
if [ -e "$EXTENSION_DIR" ]; then
  mv "$EXTENSION_DIR" "$BACKUP_DIR" ||
    fail "Could not preserve the previous probe directory before replacement."
  BACKUP_MOVED=1
fi
mv "$INSTALL_STAGE" "$EXTENSION_DIR" ||
  fail "Could not place the probe files in the KPP Mods SDK source store."
INSTALL_STAGE_CREATED=0
[ -s "$EXTENSION_DIR/manifest.json" ] &&
[ -s "$EXTENSION_DIR/lib/libkppmods-rr-webview-probe.so" ] ||
  fail "The installed SDK extension directory failed its final file checks."
say "Verified the source-store manifest and native module."
say "The active runtime cache and running KPPMainApp/WebReader processes were not touched."

# Keep the native probe disabled until the user deliberately enables it from
# KPP Mods Settings after the system has started normally. The saved state is
# imported on the next KPP Mods start; no live broker reload is attempted here.
screen_status "Saving safe startup state"
ensure_probe_disabled_for_next_start

if [ "$BACKUP_MOVED" -eq 1 ]; then
  rm -rf "$BACKUP_DIR" ||
    fail "The new probe is installed, but the previous private backup could not be retired."
  BACKUP_MOVED=0
fi

{
  printf '%s\n' "installed_version=$PROBE_VERSION"
  printf '%s\n' "runtime_recovery_schema=$RECOVERY_SCHEMA"
  printf '%s\n' "extension_id=royalroad-webview-probe"
  printf '%s\n' "enabled=false"
  printf '%s\n' "enabled_before_install=$PREINSTALL_PROBE_ENABLED"
  printf '%s\n' "install_method=direct-sdk-source-store"
  printf '%s\n' "activation=deferred-next-kppmods-start"
  printf '%s\n' "runtime_cache=unchanged"
  printf '%s\n' "native_target=kppmainapp+webreader"
  printf '%s\n' "installed_at=$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo unknown)"
} > "$PROBE_DIR/rr-webview-probe-installed"
chmod 600 "$PROBE_DIR/rr-webview-probe-installed"

INSTALL_SUCCEEDED=1
say "SUCCESS: the Royal Road WebView probe payload is installed in the KPP Mods source store."
say "The probe is disabled for the next KPP Mods start. This installer did not rebuild the live runtime cache, stop appmgrd, restart KPPMainApp/WebReader, or change KPP Mods' running configuration."
say "This deliberately avoids the failed Upstart activation path seen in the latest reports. Enable the probe manually only after KPP has started normally."
screen_status "Installed - activation deferred"
exit 0
 ||
      fail "The saved KPP Mods disabled-extension list is not a simple valid JSON string array."
  else
    CURRENT_DISABLED='["fake-registration","koreader"]'
  fi

  if printf '%s\n' "$CURRENT_DISABLED" | grep -Fq '"royalroad-webview-probe"'; then
    say "The probe is already disabled for the next KPP Mods start."
    return 0
  fi

  CURRENT_ITEMS="\${CURRENT_DISABLED#\[}"
  CURRENT_ITEMS="\${CURRENT_ITEMS%\]}"
  if [ -z "$CURRENT_ITEMS" ]; then
    NEXT_DISABLED='["royalroad-webview-probe"]'
  else
    NEXT_DISABLED="[$CURRENT_ITEMS,\\"royalroad-webview-probe\\"]"
  fi

  TEMP_STATE="$DISABLED_FILE.new.$"
  printf '%s\n' "$NEXT_DISABLED" > "$TEMP_STATE" ||
    fail "Could not stage the KPP Mods safe disabled-extension list."
  chmod 600 "$TEMP_STATE" ||
    fail "Could not protect the staged KPP Mods safe state."
  mv -f "$TEMP_STATE" "$DISABLED_FILE" ||
    fail "Could not atomically save the KPP Mods safe disabled-extension list."
  TEMP_STATE=
  say "Saved royalroad-webview-probe as disabled for the next KPP Mods start."
  say "The active broker's in-memory configuration and current KPP processes were not changed."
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
  if [ "$APPMGRD_STOPPED_BY_INSTALLER" -eq 1 ]; then
    if ! restore_appmgrd_after_reload; then
      say "CRITICAL: final appmgrd recovery attempt failed; the diagnostic report will include current Upstart state."
    fi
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
find_webreader_pid() {
  for PROC in /proc/[0-9]*; do
    EXE="$(readlink "$PROC/exe" 2>/dev/null || :)"
    case "$EXE" in */webreader) basename "$PROC"; return 0 ;; esac
  done
  return 0
}

probe_module_loaded_in_job() {
  TARGET_JOB="$1"
  for PROC in /proc/[0-9]*; do
    [ -r "$PROC/maps" ] || continue
    EXE="$(readlink "$PROC/exe" 2>/dev/null || :)"
    case "$TARGET_JOB:$EXE" in
      kppmainapp:*/KPPMainApp|kppmainapp:*/KPPMainAppV1|kppmainapp:*/KPPMainAppV2|webreader:*/webreader) ;;
      *) continue ;;
    esac
    if grep -Fq 'libkppmods-rr-webview-probe.so' "$PROC/maps" 2>/dev/null; then
      return 0
    fi
  done
  return 1
}

wait_for_probe_in_both_targets() {
  WAIT_COUNT=0
  while [ "$WAIT_COUNT" -lt 60 ]; do
    if probe_module_loaded_in_job kppmainapp &&
       probe_module_loaded_in_job webreader; then
      return 0
    fi
    sleep 1
    WAIT_COUNT=$((WAIT_COUNT + 1))
  done
  return 1
}

# Mirror KPP Mods' safe reload ordering: stop appmgrd first, remember the
# active KPP settings context, then stop/restart KPPMainApp. KPP Mods r32
# otherwise uses a normal Upstart stop that can loop for ~90 seconds.
prepare_appmgrd_for_reload() {
  APPMGRD_STATUS="$(/sbin/initctl status appmgrd 2>&1 || :)"
  case "$APPMGRD_STATUS" in
    *start/running*)
      ACTIVE_CONTEXT="$(/usr/bin/lipc-get-prop com.lab126.appmgrd activeContext 2>&1 || :)"
      case "$ACTIVE_CONTEXT" in
        *KPP_SETTINGS*)
          SAVED_CONTEXT="$(printf '%s\n' "$ACTIVE_CONTEXT" | sed -n 's/.*\(app:\/\/[^[:space:]]*\).*/\1/p' | head -n 1)"
          [ -z "$SAVED_CONTEXT" ] || RESUME_CONTEXT="$SAVED_CONTEXT"
          ;;
      esac
      say "Saved Kindle interface resume context: $RESUME_CONTEXT"
      if /sbin/initctl stop appmgrd; then
        APPMGRD_STOPPED_BY_INSTALLER=1
        say "Stopped appmgrd before KPPMainApp reload."
      else
        fail "Could not stop appmgrd before the controlled KPPMainApp reload: $APPMGRD_STATUS"
      fi
      ;;
    *stop/waiting*)
      say "appmgrd was already stopped; installer will not claim ownership of it."
      ;;
    *)
      fail "appmgrd is in an unexpected state; refusing to begin KPPMainApp reload: $APPMGRD_STATUS"
      ;;
  esac
}

restore_appmgrd_after_reload() {
  [ "$APPMGRD_STOPPED_BY_INSTALLER" -eq 1 ] || return 0
  APPMGRD_STATUS="$(/sbin/initctl status appmgrd 2>&1 || :)"
  case "$APPMGRD_STATUS" in
    *start/running*)
      say "appmgrd is already running after KPP Mods activation."
      APPMGRD_STOPPED_BY_INSTALLER=0
      ;;
    *)
      if /sbin/initctl start appmgrd; then
        APPMGRD_STOPPED_BY_INSTALLER=0
        say "Restarted appmgrd after KPPMainApp reload."
      else
        say "ERROR: Could not restart appmgrd."
        return 1
      fi
      ;;
  esac

  APPMGRD_READY=0
  APPMGRD_WAIT=0
  APPMGRD_TAB="$(printf '\t')"
  while [ "$APPMGRD_WAIT" -lt 60 ]; do
    APPMGRD_PROBE="$(/usr/bin/lipc-probe com.lab126.KPPMainApp 2>&1 || :)"
    case "$APPMGRD_PROBE" in
      *"$APPMGRD_TAB"go*) APPMGRD_READY=1; break ;;
    esac
    sleep 1
    APPMGRD_WAIT=$((APPMGRD_WAIT + 1))
  done
  [ "$APPMGRD_READY" -eq 1 ] || {
    say "ERROR: KPPMainApp did not register with LIPC after appmgrd restart: $APPMGRD_PROBE"
    return 1
  }

  if /usr/bin/lipc-set-prop com.lab126.appmgrd start "$RESUME_CONTEXT"; then
    say "Restored Kindle interface context: $RESUME_CONTEXT"
    return 0
  fi
  say "ERROR: Could not reopen the previous Kindle interface context: $RESUME_CONTEXT"
  return 1
}

safe_kppmainapp_stop_abort() {
  if [ "$SAFE_STOP_PAUSED" -eq 1 ]; then
    if [ "$SAFE_STOP_REQUESTED" -eq 1 ]; then
      kill -KILL "$SAFE_STOP_PID" 2>/dev/null || true
    else
      kill -CONT "$SAFE_STOP_PID" 2>/dev/null || true
    fi
  fi
  fail "$1"
}

# KPP Mods r32's restartJob() sends a normal stop to KPPMainApp. Newer upstream
# code first pauses the exact Upstart-owned process, clears only its own crash
# marker, then asks Upstart to stop it. Doing this here makes r32 see
# stop/waiting and avoids its repeated stop/start timeout and crash-recovery path.
safe_stop_kppmainapp_for_reload() {
  SAFE_STOP_PID=
  SAFE_STOP_PAUSED=0
  SAFE_STOP_REQUESTED=0
  SAFE_STOP_STATUS=
  SAFE_STOP_DEADLINE=$(($(date '+%s' 2>/dev/null || echo 0) + 30))

  while :; do
    SAFE_STOP_STATUS="$(/sbin/initctl status kppmainapp 2>&1 || :)"
    case "$SAFE_STOP_STATUS" in
      *stop/waiting*)
        say "KPPMainApp Upstart job is already stopped; safe pre-reload stop is unnecessary."
        return 0
        ;;
      *start/running*) break ;;
    esac
    SAFE_STOP_NOW="$(date '+%s' 2>/dev/null || echo 0)"
    [ "$SAFE_STOP_NOW" -lt "$SAFE_STOP_DEADLINE" ] ||
      fail "KPPMainApp Upstart job did not reach a stable start/running or stop/waiting state: $SAFE_STOP_STATUS"
    sleep 1
  done

  SAFE_STOP_PID="$(printf '%s\n' "$SAFE_STOP_STATUS" | sed -n 's/.*process \([0-9][0-9]*\).*/\1/p')"
  case "$SAFE_STOP_PID" in
    ''|*[!0-9]*) fail "Could not identify the Upstart-owned KPPMainApp process from: $SAFE_STOP_STATUS" ;;
  esac
  SAFE_STOP_PROC="/proc/$SAFE_STOP_PID"
  SAFE_STOP_EXE="$(readlink "$SAFE_STOP_PROC/exe" 2>/dev/null || :)"
  case "$SAFE_STOP_EXE" in
    */KPPMainApp|*/KPPMainAppV1|*/KPPMainAppV2) ;;
    *) fail "Refusing to stop PID $SAFE_STOP_PID: it is not the stock KPPMainApp executable ($SAFE_STOP_EXE)." ;;
  esac

  kill -STOP "$SAFE_STOP_PID" 2>/dev/null ||
    fail "Could not safely pause the Upstart-owned KPPMainApp process."
  SAFE_STOP_PAUSED=1
  SAFE_STOP_COUNT=0
  SAFE_STOP_STATE=
  while [ "$SAFE_STOP_COUNT" -lt 5 ]; do
    SAFE_STOP_STATE="$(sed 's/.*) //' "$SAFE_STOP_PROC/stat" 2>/dev/null | cut -d ' ' -f 1 || :)"
    case "$SAFE_STOP_STATE" in T|t) break ;; esac
    sleep 1
    SAFE_STOP_COUNT=$((SAFE_STOP_COUNT + 1))
  done
  case "$SAFE_STOP_STATE" in
    T|t) ;;
    *) safe_kppmainapp_stop_abort "KPPMainApp did not enter the stopped state after SIGSTOP." ;;
  esac

  SAFE_STOP_FLAG="$(tr '\000' '\n' < "$SAFE_STOP_PROC/environ" 2>/dev/null | sed -n 's/^KPPMAINAPP_FLAG_FILE=//p' | head -n 1 || :)"
  SAFE_STOP_MARKER_ID=
  if [ -n "$SAFE_STOP_FLAG" ]; then
    case "$SAFE_STOP_FLAG" in
      /tmp/*|/var/run/*) ;;
      *) safe_kppmainapp_stop_abort "Refusing to alter KPP's crash marker outside /tmp or /var/run." ;;
    esac
    case "$SAFE_STOP_FLAG" in
      *'/../'*|*'/./'*|*/..|*/.|*'//'*) safe_kppmainapp_stop_abort "KPP's crash marker path is not normalized; refusing to alter it." ;;
    esac
    if [ -e "$SAFE_STOP_FLAG" ] || [ -L "$SAFE_STOP_FLAG" ]; then
      [ -f "$SAFE_STOP_FLAG" ] && [ ! -L "$SAFE_STOP_FLAG" ] ||
        safe_kppmainapp_stop_abort "KPP's crash marker is not a regular file; refusing to alter it."
      SAFE_STOP_MARKER_ID="$(stat -c '%d:%i' "$SAFE_STOP_FLAG" 2>/dev/null)" ||
        safe_kppmainapp_stop_abort "Could not safely identify KPP's crash marker."
    fi
  fi

  if ! /sbin/initctl stop --no-wait kppmainapp; then
    safe_kppmainapp_stop_abort "Upstart refused the safe no-wait stop request for KPPMainApp."
  fi
  SAFE_STOP_REQUESTED=1

  if [ -n "$SAFE_STOP_MARKER_ID" ] && { [ -e "$SAFE_STOP_FLAG" ] || [ -L "$SAFE_STOP_FLAG" ]; }; then
    SAFE_STOP_CURRENT_ID="$(stat -c '%d:%i' "$SAFE_STOP_FLAG" 2>/dev/null || :)"
    [ "$SAFE_STOP_CURRENT_ID" = "$SAFE_STOP_MARKER_ID" ] ||
      safe_kppmainapp_stop_abort "KPP's crash marker changed during the safe stop; it was not removed."
    rm -f "$SAFE_STOP_FLAG" ||
      safe_kppmainapp_stop_abort "Could not clear KPP's verified crash marker before terminating the paused process."
    say "Cleared the verified KPPMainApp crash marker for this controlled reload."
  fi

  kill -KILL "$SAFE_STOP_PID" 2>/dev/null ||
    [ ! -d "$SAFE_STOP_PROC" ] ||
    safe_kppmainapp_stop_abort "Could not terminate the paused KPPMainApp process after Upstart accepted the stop."
  SAFE_STOP_COUNT=0
  SAFE_STOP_CONFIRMED=0
  while [ "$SAFE_STOP_COUNT" -lt 30 ]; do
    SAFE_STOP_STATUS="$(/sbin/initctl status kppmainapp 2>&1 || :)"
    case "$SAFE_STOP_STATUS" in
      *stop/waiting*) SAFE_STOP_CONFIRMED=1; break ;;
    esac
    sleep 1
    SAFE_STOP_COUNT=$((SAFE_STOP_COUNT + 1))
  done
  [ "$SAFE_STOP_CONFIRMED" -eq 1 ] ||
    fail "KPPMainApp did not reach stop/waiting after its controlled stop: $SAFE_STOP_STATUS"

  SAFE_STOP_PAUSED=0
  SAFE_STOP_REQUESTED=0
  say "KPPMainApp is safely stopped under Upstart; KPP Mods can now start it with the new probe configuration."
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

# Record the previous state for diagnostics only. Do not edit disabled.json:
# KPP Mods' broker keeps the active state in memory, so changing the file alone
# cannot enable an extension in the running runtime.
PREINSTALL_LIST_OUTPUT="$("$KPPMOD_CLI" list 2>&1)" ||
  fail "Could not inspect the existing KPP Mods extension list: $PREINSTALL_LIST_OUTPUT"
PREINSTALL_PROBE_ENTRY="$(printf '%s\n' "$PREINSTALL_LIST_OUTPUT" | tr '{' '\n' | grep -F 'royalroad-webview-probe' | head -n 1)"
PREINSTALL_PROBE_ENABLED=unknown
if [ -n "$PREINSTALL_PROBE_ENTRY" ]; then
  if printf '%s\n' "$PREINSTALL_PROBE_ENTRY" | grep -Eq '"enabled"[[:space:]]*:[[:space:]]*true'; then
    PREINSTALL_PROBE_ENABLED=true
  elif printf '%s\n' "$PREINSTALL_PROBE_ENTRY" | grep -Eq '"enabled"[[:space:]]*:[[:space:]]*false'; then
    PREINSTALL_PROBE_ENABLED=false
  fi
fi
say "KPP Mods previously reported probe enabled=$PREINSTALL_PROBE_ENABLED."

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

screen_status "Installing WebView probe"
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

# Prepare the generated KPP cache before the broker handles the official
# enable request. At this point source and runtime copies are verified.
screen_status "Refreshing runtime cache"
PREPARE_OUTPUT="$("$KPPMOD_CLI" --prepare-runtime 2>&1)" ||
  fail "KPP Mods could not refresh its source-store cache: $PREPARE_OUTPUT"
[ -z "$PREPARE_OUTPUT" ] || say "KPP Mods cache preparation: $PREPARE_OUTPUT"

# The source/runtime payload is now committed. Do not roll it back after the
# broker accepts an enable request: upstream publishes the new configuration
# before applying process activation, so on activation error the new payload
# must remain available for diagnosis and a safe retry.
if [ "$BACKUP_MOVED" -eq 1 ]; then
  rm -rf "$BACKUP_DIR"
  BACKUP_MOVED=0
  say "Committed the verified probe payload before requesting activation."
fi

KPP_PID_BEFORE_ENABLE="$(find_kppmainapp_pid)"
WEBREADER_PID_BEFORE_ENABLE="$(find_webreader_pid)"
ACTIVATION_COMMAND=enable
ACTIVATE_RC=0
ACTIVATE_OUTPUT=

if [ "$PREINSTALL_PROBE_ENABLED" = true ]; then
  if probe_module_loaded_in_job kppmainapp && probe_module_loaded_in_job webreader; then
    ACTIVATE_OUTPUT="Probe was already enabled and its native module was mapped in both target processes."
    say "$ACTIVATE_OUTPUT"
  else
    ACTIVATION_COMMAND=reload
    say "The broker already has the probe enabled, but runtime verification found a missing native mapping; requesting a targeted reload."
  fi
else
  say "The probe is not enabled yet; requesting broker-managed enable."
fi

if [ -z "$ACTIVATE_OUTPUT" ]; then
  screen_status "Preparing safe KPP reload"
  say "Stopping appmgrd and preserving its active context before the KPPMainApp reload."
  prepare_appmgrd_for_reload
  say "Pausing and safely stopping the current KPPMainApp before broker activation."
  safe_stop_kppmainapp_for_reload

  screen_status "Activating probe - KPP reload"
  say "Requesting KPP Mods broker command: $ACTIVATION_COMMAND royalroad-webview-probe."
  say "The Kindle interface will be reloaded; this does not reboot the Kindle or reinstall KPP Mods."
  if ACTIVATE_OUTPUT="$("$KPPMOD_CLI" "$ACTIVATION_COMMAND" royalroad-webview-probe </dev/null 2>&1)"; then
    ACTIVATE_RC=0
    [ -z "$ACTIVATE_OUTPUT" ] || say "KPP Mods activation result: $ACTIVATE_OUTPUT"
  else
    ACTIVATE_RC=$?
    say "KPP Mods returned exit code $ACTIVATE_RC during activation: $ACTIVATE_OUTPUT"
    say "Checking committed broker state and actual native-library mappings before treating this as a failure."
  fi
fi

if [ "$APPMGRD_STOPPED_BY_INSTALLER" -eq 1 ]; then
  screen_status "Restoring Kindle interface"
  restore_appmgrd_after_reload ||
    fail "The KPP broker command returned, but the Kindle interface could not be fully restored."
fi

KPP_PID_AFTER_ENABLE="$(find_kppmainapp_pid)"
KPP_PID_AFTER="$KPP_PID_AFTER_ENABLE"
WEBREADER_PID_AFTER_ENABLE="$(find_webreader_pid)"
say "KPPMainApp PID after activation: ${KPP_PID_AFTER_ENABLE:-not-running} (before: ${KPP_PID_BEFORE_ENABLE:-not-running})."
say "WebReader PID after activation: ${WEBREADER_PID_AFTER_ENABLE:-not-running} (before: ${WEBREADER_PID_BEFORE_ENABLE:-not-running})."

screen_status "Verifying enabled state"
HEALTH_AFTER_OUTPUT=
HEALTH_AFTER_READY=0
HEALTH_WAIT=0
while [ "$HEALTH_WAIT" -lt 20 ]; do
  if HEALTH_AFTER_OUTPUT="$("$KPPMOD_CLI" --request health </dev/null 2>&1)" &&
     printf '%s\n' "$HEALTH_AFTER_OUTPUT" | grep -Fq '"ready":true'; then
    HEALTH_AFTER_READY=1
    break
  fi
  sleep 1
  HEALTH_WAIT=$((HEALTH_WAIT + 1))
done
[ "$HEALTH_AFTER_READY" -eq 1 ] ||
  fail "KPP Mods did not return to a ready state after activation: $HEALTH_AFTER_OUTPUT"

LIST_OUTPUT="$("$KPPMOD_CLI" list 2>&1)" ||
  fail "Could not verify the extension list after KPP Mods activation: $LIST_OUTPUT"
PROBE_ENTRY="$(printf '%s\n' "$LIST_OUTPUT" | tr '{' '\n' | grep -F 'royalroad-webview-probe' | head -n 1)"
[ -n "$PROBE_ENTRY" ] ||
  fail "KPP Mods did not list the installed Royal Road probe after activation."
if printf '%s\n' "$PROBE_ENTRY" | grep -Eq '"enabled"[[:space:]]*:[[:space:]]*true'; then
  PROBE_ENABLED=true
else
  PROBE_ENABLED=false
  fail "KPP Mods does not report royalroad-webview-probe enabled=true after activation."
fi
say "Verified: KPP Mods reports royalroad-webview-probe enabled=true."

if wait_for_probe_in_both_targets; then
  say "Verified: the native probe library is mapped in both KPPMainApp and WebReader."
else
  PROBE_MAINAPP_MAPPED=false
  PROBE_WEBREADER_MAPPED=false
  probe_module_loaded_in_job kppmainapp && PROBE_MAINAPP_MAPPED=true
  probe_module_loaded_in_job webreader && PROBE_WEBREADER_MAPPED=true
  fail "KPP Mods reports enabled=true, but the native probe is not loaded in both target processes (KPPMainApp=$PROBE_MAINAPP_MAPPED, WebReader=$PROBE_WEBREADER_MAPPED; activation exit=$ACTIVATE_RC; output=$ACTIVATE_OUTPUT)."
fi

if [ "$ACTIVATE_RC" -ne 0 ]; then
  say "The broker returned an activation error, but its enabled state, ready health, and both native-library mappings are verified; treating the completed runtime state as success."
fi
say "Verified: KPP Mods reports royalroad-webview-probe enabled=true and both target processes have loaded the native module."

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

INSTALL_SUCCEEDED=1
say "SUCCESS: the KPPMainApp/WebReader Royal Road page-text probe was installed and activated by KPP Mods."
say "KPP Mods confirmed enabled=true, healthy broker state, and the native module mapped in both target processes."
say "The Kindle interface was reloaded without a Kindle reboot or KPP Mods reinstall."
say "The URL is used only for an internal royalroad.com host check and is never logged; no cookies or JavaScript execution are used."
screen_status "Installed - probe enabled"
exit 0
