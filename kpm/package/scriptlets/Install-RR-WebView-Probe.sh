#!/bin/sh
# Name: Install Royal Road WebView Probe
# Install the verified probe source payload, then refresh the active KPP Mods runtime through its supported startup path.
set -eu
umask 077

DOCS=/mnt/us/documents
SELF="$DOCS/Install-RR-WebView-Probe.sh"
PROJECT_ROOT=/mnt/us/.royalroadtools
PROBE_DIR="$PROJECT_ROOT/kppmods"
PAYLOAD="$PROBE_DIR/rr-webview-probe-payload.tar.gz"
CHECKSUM="$PAYLOAD.sha256"
SDK_ROOT=/mnt/us/.eink-sdk
SDK_ENV="$SDK_ROOT/control/env"
SDK_ACTIVATE="$SDK_ROOT/control/activate"
SDK_RUN="$SDK_ROOT/control/run"
SDK_START=/var/run/eink-sdk/usr/bin/kppmods-start
KPPMODS_MARKER="$DOCS/.royalroadtools/kppmods-setup-complete"
EXTENSION_PARENT="$SDK_ROOT/usr/lib/kppmods/extensions"
EXTENSION_DIR="$EXTENSION_PARENT/royalroad-webview-probe"
RUNTIME_EXTENSION_PARENT=/var/local/kppmods/current/lib/kppmods/extensions
STATE_DIR="$SDK_ROOT/var/lib/kppmods"
DISABLED_FILE="$STATE_DIR/disabled.json"
RUNTIME_STATE_DIR=/var/local/kppmods/state
LOG="$PROBE_DIR/rr-webview-probe-install.log"
STATUS_FILE="$PROBE_DIR/rr-webview-probe-install-status"
RUNTIME_CURRENT=/var/local/kppmods/current
TOOLS_VERSION=1.1.219
PROBE_VERSION=1.0.8-r4
RECOVERY_SCHEMA=runtime-refresh-verified-v1
LOCK=/tmp/rr-webview-probe-install.lock
WORKER_MODE=0
LOCK_OWNED=0
FAILURE_RECORDED=0
INSTALL_SUCCEEDED=0
ACTIVATION_STARTED=0
STAGE_CREATED=0
INSTALL_STAGE_CREATED=0
BACKUP_MOVED=0
TEMP_STATE=
STAGE_DIR="$PROBE_DIR/.rr-webview-probe-stage.$$"
INSTALL_STAGE="$PROBE_DIR/.royalroad-webview-probe.new.$$"
BACKUP_DIR="$PROBE_DIR/.royalroad-webview-probe.backup.$$"
CURRENT_STAGE=launcher
TXN_ID="$(date '+%Y%m%d%H%M%S' 2>/dev/null || echo unknown)"

if [ "$#" -eq 1 ] && [ "$1" = "--worker" ]; then
  WORKER_MODE=1
elif [ "$#" -ne 0 ]; then
  echo "This one-time installer does not accept user arguments." >&2
  exit 2
fi

mkdir -p "$PROBE_DIR"
chmod 700 "$PROJECT_ROOT" "$PROBE_DIR" 2>/dev/null || true

say() {
  printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo now)" "$*"
}
screen_status() {
  CURRENT_STAGE="$1"
  STATUS_TEXT="$(printf '%s\n' "$1" | awk '{print substr($0,1,28)}')"
  printf '%s\n%s\n' "$STATUS_TEXT" "$(date '+%s' 2>/dev/null || echo 0)" > "$STATUS_FILE"
  say "SCREEN: $STATUS_TEXT"
  if command -v eips >/dev/null 2>&1; then
    eips 1 1 "Royal Road WebView Probe" >/dev/null 2>&1 || true
    eips 1 3 "$STATUS_TEXT" >/dev/null 2>&1 || true
  fi
}
upload_failure_log_async() {
  exec 9<&- 2>/dev/null || true
  UPLOAD_HELPER=/mnt/us/.royalroadtools/dropbox-uploader/dropbox-auto-upload.sh
  [ -x "$UPLOAD_HELPER" ] && [ -s "$LOG" ] || {
    say "Failure log is retained locally; Dropbox helper is unavailable."
    return 0
  }
  command -v setsid >/dev/null 2>&1 || {
    say "Failure log is retained locally; detached Dropbox upload is unavailable."
    return 0
  }
  STAMP="$(date '+%Y%m%d-%H%M%S' 2>/dev/null || echo unknown)"
  SNAPSHOT="$PROBE_DIR/RR-WebView-Probe-Install-Failure-$STAMP.txt"
  cp "$LOG" "$SNAPSHOT" || {
    say "Could not snapshot the failure log; original remains at $LOG."
    return 0
  }
  chmod 600 "$SNAPSHOT" 2>/dev/null || true
  say "Failure report saved locally; Dropbox upload queued in the background."
  setsid /bin/sh -c '
    sleep 2
    "$1" "$2" "$3" "$4" "$5" >/dev/null 2>&1
  ' sh "$UPLOAD_HELPER" "$SNAPSHOT" "RR-WebView-Probe-Install-Failure-$STAMP.txt" \
    "$PROBE_DIR/rr-webview-probe-upload-$STAMP.log" \
    "$PROBE_DIR/rr-webview-probe-upload-$STAMP.status" \
    </dev/null >/dev/null 2>&1 &
  return 0
}
diag_command() {
  LABEL="$1"
  shift
  if OUTPUT="$("$@" 2>&1)"; then RC=0; else RC=$?; fi
  say "DIAG_COMMAND label=$LABEL exit_code=$RC"
  printf '%s\n' "$OUTPUT" | head -c 4096
  printf '\n'
}
emit_failure_diagnostics() {
  say "FAILURE_DIAGNOSTICS_BEGIN"
  say "DIAG_CONTEXT stage=$CURRENT_STAGE tools_version=$TOOLS_VERSION probe_payload_version=$PROBE_VERSION recovery_schema=$RECOVERY_SCHEMA"
  say "DIAG_TIME local=$(date '+%Y-%m-%dT%H:%M:%S%z' 2>/dev/null || echo unknown) utc=$(date -u '+%Y-%m-%dT%H:%M:%SZ' 2>/dev/null || echo unknown)"
  diag_command uname uname -a
  diag_command uid id -u
  diag_command upstart-kppmainapp /sbin/initctl status kppmainapp
  diag_command upstart-webreader /sbin/initctl status webreader
  diag_command upstart-appmgrd /sbin/initctl status appmgrd
  if [ -x "$SDK_ROOT/usr/bin/kppmod" ]; then
    diag_command kppmod-health "$SDK_ROOT/usr/bin/kppmod" --request health
    diag_command kppmod-list "$SDK_ROOT/usr/bin/kppmod" list
  else
    say "DIAG_KPPMOD_CLI missing"
  fi
  say "DIAG_SOURCE_EXTENSION_DIR=$EXTENSION_DIR"
  if [ -s "$EXTENSION_DIR/manifest.json" ]; then
    grep -E '"(id|version)"[[:space:]]*:' "$EXTENSION_DIR/manifest.json" 2>/dev/null | head -n 8 || true
  else
    say "DIAG_SOURCE_MANIFEST missing"
  fi
  say "DIAG_RUNTIME_EXTENSION_DIR=$RUNTIME_EXTENSION_PARENT/royalroad-webview-probe"
  if [ -s "$DISABLED_FILE" ]; then
    say "DIAG_NEXT_START_DISABLED_STATE_BEGIN"
    head -c 2048 "$DISABLED_FILE" 2>/dev/null || true
    printf '\n'
    say "DIAG_NEXT_START_DISABLED_STATE_END"
  else
    say "DIAG_NEXT_START_DISABLED_STATE missing"
  fi
  say "FAILURE_DIAGNOSTICS_END"
}
cleanup() {
  [ -z "$TEMP_STATE" ] || rm -f "$TEMP_STATE"
  [ "$STAGE_CREATED" -eq 0 ] || rm -rf "$STAGE_DIR"
  [ "$INSTALL_STAGE_CREATED" -eq 0 ] || rm -rf "$INSTALL_STAGE"
  if [ "$BACKUP_MOVED" -eq 1 ] && [ -d "$BACKUP_DIR" ]; then
    if [ "$ACTIVATION_STARTED" -eq 0 ]; then
      rm -rf "$EXTENSION_DIR"
      mv "$BACKUP_DIR" "$EXTENSION_DIR" 2>/dev/null || true
    else
      say "The previous verified probe source is preserved at $BACKUP_DIR; automatic rollback was not attempted after KPP activation began."
    fi
  fi
  if [ "$LOCK_OWNED" -eq 1 ]; then
    rm -f "$STATUS_FILE"
    rmdir "$LOCK" 2>/dev/null || true
  fi
}
fail() {
  FAILURE_RECORDED=1
  say "ERROR: $*"
  screen_status "Failed - log saved locally"
  emit_failure_diagnostics
  upload_failure_log_async
  exit 1
}
finish() {
  EXIT_STATUS="$1"
  trap - EXIT HUP INT TERM
  if [ "$EXIT_STATUS" -ne 0 ] && [ "$FAILURE_RECORDED" -eq 0 ]; then
    FAILURE_RECORDED=1
    say "ERROR: Installer exited unexpectedly with status $EXIT_STATUS."
    screen_status "Failed - log saved locally"
    emit_failure_diagnostics
    upload_failure_log_async
  fi
  cleanup
  if [ "$EXIT_STATUS" -eq 0 ] && [ "$INSTALL_SUCCEEDED" -eq 1 ] && [ "$WORKER_MODE" -eq 1 ]; then
    if [ -f "$SELF" ] && [ ! -L "$SELF" ]; then
      rm -f "$SELF" && say "Retired the one-time launcher after successful installation." ||
        say "WARNING: could not retire the one-time launcher; KPM Update All can remove it later."
    fi
  fi
  exit "$EXIT_STATUS"
}

if [ "$WORKER_MODE" -eq 0 ]; then
  [ "$(id -u)" = 0 ] || {
    echo "This installer requires Kindle root privileges." >&2
    exit 1
  }
  command -v setsid >/dev/null 2>&1 || {
    echo "setsid is unavailable; no installation was started." >&2
    exit 1
  }
  mkdir "$LOCK" 2>/dev/null || {
    echo "The probe installer is already running." >&2
    exit 1
  }
  say "Starting detached probe refresh using the supported KPP Mods runtime activation."
  screen_status "Preparing probe refresh"
  setsid /bin/sh -c 'sleep 2; exec /bin/sh "$1" --worker' sh "$SELF" \
    </dev/null >/dev/null 2>&1 &
  exit 0
fi

[ -d "$LOCK" ] || {
  echo "The detached worker has no installation lock; run the launcher again." >&2
  exit 1
}
LOCK_OWNED=1
: > "$LOG"
chmod 600 "$LOG"
exec >>"$LOG" 2>&1
trap 'finish "$?"' EXIT
trap 'exit 1' HUP INT TERM

say "INSTALLER_CONTEXT tools_version=$TOOLS_VERSION probe_payload_version=$PROBE_VERSION recovery_schema=$RECOVERY_SCHEMA"
say "INSTALLER_CONTEXT local_time=$(date '+%Y-%m-%dT%H:%M:%S%z' 2>/dev/null || echo unknown)"
screen_status "Checking Kindle"
[ "$(id -u)" = 0 ] || fail "Root privileges are required."
[ -d "$DOCS" ] || fail "Kindle Documents is not mounted."
[ -s "$SDK_ENV" ] || fail "The eInk SDK environment is missing; complete KPP Mods setup first."
[ ! -L "$SDK_ROOT" ] || fail "Refusing to install through a symbolic link at the SDK root."
[ -s "$KPPMODS_MARKER" ] || fail "The KPP Mods setup marker is missing; complete KPP Mods setup first."
grep -Fqx 'package_version=2.0.0+git.r32.172e9a9-r1' "$KPPMODS_MARKER" ||
  fail "The installed KPP Mods version is not the reviewed 2.0.0+git.r32.172e9a9-r1 build."
[ -d "$EXTENSION_PARENT" ] && [ ! -L "$EXTENSION_PARENT" ] ||
  fail "The KPP Mods SDK extension scan directory is unavailable or unsafe."
[ -s "$PAYLOAD" ] && [ -s "$CHECKSUM" ] ||
  fail "The probe payload or checksum is missing."
command -v tar >/dev/null 2>&1 || fail "The Kindle tar utility is unavailable."
command -v sha256sum >/dev/null 2>&1 || fail "sha256sum is required to verify the payload."
command -v flock >/dev/null 2>&1 || fail "flock is required for safe userstore/state access."

if [ -f /var/run/eink-sdk-userstore.lock ]; then
  exec 9</var/run/eink-sdk-userstore.lock
  flock -sn 9 || fail "The SDK userstore is busy; safely eject USB and retry after the Kindle returns to local mode."
  if [ -r /var/run/kppmods/userstore ]; then
    PHASE="$(cat /var/run/kppmods/userstore 2>/dev/null || :)"
    [ "$PHASE" = local ] || fail "The SDK userstore is not local; safely eject USB and retry."
  fi
fi

screen_status "Checking KPP Mods"
. "$SDK_ENV"
KPPMOD_CLI="$(command -v kppmod 2>/dev/null || :)"
[ -n "$KPPMOD_CLI" ] && [ -x "$KPPMOD_CLI" ] ||
  fail "The KPP Mods command is unavailable."
HEALTH_OUTPUT="$("$KPPMOD_CLI" --request health </dev/null 2>&1)" ||
  fail "KPP Mods did not answer its health request: $HEALTH_OUTPUT"
case "$HEALTH_OUTPUT" in *'"ready":true'*) ;; *) fail "KPP Mods is not ready: $HEALTH_OUTPUT" ;; esac

screen_status "Verifying payload"
(cd "$PROBE_DIR" && sha256sum -c "$(basename "$PAYLOAD").sha256") ||
  fail "The probe payload failed its SHA-256 check."
ARCHIVE_LIST="$(tar -tzf "$PAYLOAD")" || fail "The probe payload is not a valid tar.gz archive."
EXPECTED_MANIFEST=usr/lib/kppmods/extensions/royalroad-webview-probe/manifest.json
EXPECTED_MODULE=usr/lib/kppmods/extensions/royalroad-webview-probe/lib/libkppmods-rr-webview-probe.so
[ "$(printf '%s\n' "$ARCHIVE_LIST" | wc -l | tr -d ' ')" = 2 ] ||
  fail "The probe archive contains an unexpected number of files."
printf '%s\n' "$ARCHIVE_LIST" | grep -Fqx "$EXPECTED_MANIFEST" ||
  fail "The probe manifest is missing from the payload."
printf '%s\n' "$ARCHIVE_LIST" | grep -Fqx "$EXPECTED_MODULE" ||
  fail "The probe native module is missing from the payload."

mkdir "$STAGE_DIR" || fail "Could not create a private payload staging directory."
STAGE_CREATED=1
tar -xzf "$PAYLOAD" -C "$STAGE_DIR" || fail "Could not extract the verified probe payload."
STAGED_EXTENSION="$STAGE_DIR/usr/lib/kppmods/extensions/royalroad-webview-probe"
[ -s "$STAGED_EXTENSION/manifest.json" ] && [ -s "$STAGED_EXTENSION/lib/libkppmods-rr-webview-probe.so" ] ||
  fail "The staged probe files are incomplete."
grep -Fq '"id": "royalroad-webview-probe"' "$STAGED_EXTENSION/manifest.json" ||
  fail "The staged manifest has an unexpected extension ID."
grep -Fq '"version": "1.0.8-r4"' "$STAGED_EXTENSION/manifest.json" ||
  fail "The staged manifest has an unexpected extension version."

# Recover interrupted folders from earlier installers. A complete source-store
# backup is restored only if the live source extension is absent; runtime-cache
# backups are preserved outside the scan path, never copied into the live cache.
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
recover_legacy_extension_artifacts "$EXTENSION_PARENT" source 1
if [ -d "$RUNTIME_EXTENSION_PARENT" ]; then
  say "The active runtime cache will be refreshed by KPP Mods itself; the installer will not edit that cache directly."
else
  say "No current runtime extension directory was found; KPP Mods startup will prepare the cache from the SDK source store."
fi

PREINSTALL_LIST="$("$KPPMOD_CLI" list 2>&1)" || fail "Could not inspect the current KPP Mods extension list: $PREINSTALL_LIST"
PREINSTALL_PROBE_ENTRY="$(printf '%s\n' "$PREINSTALL_LIST" | tr '{' '\n' | grep -F 'royalroad-webview-probe' | head -n 1)"
PREINSTALL_PROBE_ENABLED=unknown
if [ -n "$PREINSTALL_PROBE_ENTRY" ]; then
  case "$PREINSTALL_PROBE_ENTRY" in
    *'"enabled":true'*) PREINSTALL_PROBE_ENABLED=true ;;
    *'"enabled":false'*) PREINSTALL_PROBE_ENABLED=false ;;
    *) PREINSTALL_PROBE_ENABLED=unknown ;;
  esac
fi
case "$PREINSTALL_PROBE_ENABLED" in
  true|false) ;;
  *) fail "The live broker did not provide a definite probe enabled state; refusing to guess or change Settings." ;;
esac
PREINSTALL_KPPMAINAPP_STATUS="$(/sbin/initctl status kppmainapp 2>&1 || :)"
case "$PREINSTALL_KPPMAINAPP_STATUS" in
  *start/running*) KPPMAINAPP_WAS_RUNNING=1 ;;
  *stop/waiting*) KPPMAINAPP_WAS_RUNNING=0 ;;
  *) fail "KPPMainApp has an unexpected state; refusing runtime activation: $PREINSTALL_KPPMAINAPP_STATUS" ;;
esac
PREINSTALL_WEBREADER_STATUS="$(/sbin/initctl status webreader 2>&1 || :)"
case "$PREINSTALL_WEBREADER_STATUS" in
  *start/running*) WEBREADER_WAS_RUNNING=1 ;;
  *stop/waiting*) WEBREADER_WAS_RUNNING=0 ;;
  *) fail "WebReader has an unexpected state; refusing runtime activation: $PREINSTALL_WEBREADER_STATUS" ;;
esac
say "Live broker state before install: probe enabled=$PREINSTALL_PROBE_ENABLED."
say "Pre-activation process state: KPPMainApp=$PREINSTALL_KPPMAINAPP_STATUS; WebReader=$PREINSTALL_WEBREADER_STATUS."

[ ! -e "$INSTALL_STAGE" ] && [ ! -L "$INSTALL_STAGE" ] || fail "A previous staging folder exists; refusing to overwrite it."
[ ! -e "$BACKUP_DIR" ] && [ ! -L "$BACKUP_DIR" ] || fail "A previous backup folder exists; refusing to overwrite it."
mkdir "$INSTALL_STAGE" || fail "Could not create the atomic source-store staging folder."
INSTALL_STAGE_CREATED=1
cp -R "$STAGED_EXTENSION/." "$INSTALL_STAGE/" || fail "Could not stage the verified probe files."
chmod 644 "$INSTALL_STAGE/manifest.json" || fail "Could not set manifest permissions."
chmod 755 "$INSTALL_STAGE/lib/libkppmods-rr-webview-probe.so" || fail "Could not set module permissions."
[ -s "$INSTALL_STAGE/manifest.json" ] && [ -s "$INSTALL_STAGE/lib/libkppmods-rr-webview-probe.so" ] ||
  fail "The staged source-store folder failed final verification."

screen_status "Installing latest probe"
if [ -e "$EXTENSION_DIR" ]; then
  mv "$EXTENSION_DIR" "$BACKUP_DIR" || fail "Could not preserve the previous probe version."
  BACKUP_MOVED=1
fi
mv "$INSTALL_STAGE" "$EXTENSION_DIR" || fail "Could not atomically install the probe source-store folder."
INSTALL_STAGE_CREATED=0
[ -s "$EXTENSION_DIR/manifest.json" ] && [ -s "$EXTENSION_DIR/lib/libkppmods-rr-webview-probe.so" ] ||
  fail "The installed source-store folder failed verification."

# Reconcile saved state with the actual live broker choice before activation.
# An earlier source-only installer may have left disabled.json out of sync.
[ -d "$STATE_DIR" ] && [ ! -L "$STATE_DIR" ] || fail "KPP Mods persistent state directory is missing."
[ ! -L "$DISABLED_FILE" ] || fail "KPP Mods disabled state is a symbolic link."
[ -d "$RUNTIME_STATE_DIR" ] && [ ! -L "$RUNTIME_STATE_DIR" ] || fail "KPP Mods runtime state directory is missing."
STATE_LOCK="$RUNTIME_STATE_DIR/state.lock"
[ ! -L "$STATE_LOCK" ] || fail "KPP Mods runtime state lock is a symbolic link."
: >> "$STATE_LOCK" || fail "Could not open KPP Mods runtime state lock."
exec 8<>"$STATE_LOCK"
flock -x 8 || fail "Could not lock KPP Mods state."
if [ -s "$DISABLED_FILE" ]; then
  CURRENT_DISABLED="$(tr -d '[:space:]' < "$DISABLED_FILE")"
  printf '%s\n' "$CURRENT_DISABLED" | grep -Eq '^\[\]$|^\["[a-z0-9.-]+"(,"[a-z0-9.-]+")*\]$' ||
    fail "KPP Mods disabled state is not a valid simple JSON string array."
else
  CURRENT_DISABLED='["fake-registration","koreader"]'
fi
if [ "$PREINSTALL_PROBE_ENABLED" = true ]; then
  NEXT_DISABLED="$(printf '%s\n' "$CURRENT_DISABLED" | sed \
    -e 's/,"royalroad-webview-probe"//g' \
    -e 's/"royalroad-webview-probe",//g' \
    -e 's/"royalroad-webview-probe"//g')"
else
  NEXT_DISABLED="$CURRENT_DISABLED"
  if ! printf '%s\n' "$CURRENT_DISABLED" | grep -Fq '"royalroad-webview-probe"'; then
    ITEMS="$(printf '%s' "$CURRENT_DISABLED" | sed 's/^\[//;s/\]$//')"
    if [ -z "$ITEMS" ]; then
      NEXT_DISABLED='["royalroad-webview-probe"]'
    else
      NEXT_DISABLED="[$ITEMS,\"royalroad-webview-probe\"]"
    fi
  fi
fi
printf '%s\n' "$NEXT_DISABLED" | grep -Eq '^\[\]$|^\["[a-z0-9.-]+"(,"[a-z0-9.-]+")*\]$' ||
  fail "The reconciled KPP Mods disabled state is invalid."
TEMP_STATE="$DISABLED_FILE.new.$$"
printf '%s\n' "$NEXT_DISABLED" > "$TEMP_STATE" || fail "Could not stage the safe disabled state."
chmod 600 "$TEMP_STATE" || fail "Could not protect the safe disabled state."
mv -f "$TEMP_STATE" "$DISABLED_FILE" || fail "Could not atomically save the safe disabled state."
TEMP_STATE=
EXPECTED_PROBE_ENABLED="$PREINSTALL_PROBE_ENABLED"
say "Saved KPP Mods disabled.json consistently with the live broker: probe enabled=$EXPECTED_PROBE_ENABLED."
flock -u 8 || fail "Could not release the KPP Mods state lock before runtime activation."
exec 8>&-

screen_status "Refreshing KPP runtime"
[ -s "$SDK_ACTIVATE" ] && [ -s "$SDK_RUN" ] ||
  fail "The SDK activation or command runner is missing; the new probe source remains staged."
/bin/sh "$SDK_ACTIVATE" || fail "The eInk SDK could not be activated for this boot."
[ -s "$SDK_ENV" ] || fail "The SDK environment is missing after activation."
. "$SDK_ENV"
KPPMOD_CLI="$(command -v kppmod 2>/dev/null || :)"
[ -n "$KPPMOD_CLI" ] && [ -x "$KPPMOD_CLI" ] ||
  fail "The KPP Mods command is unavailable after SDK activation."
[ -s "$SDK_START" ] && [ -x "$SDK_START" ] ||
  fail "The official KPP Mods startup helper is unavailable after SDK activation."
grep -Fq 'kppmod --prepare-runtime' "$SDK_START" ||
  fail "The startup helper is missing the reviewed KPP Mods runtime preparation command."
grep -Fq '"$runtime/bin/kppmod" reload "$@"' "$SDK_START" ||
  fail "The startup helper is missing the reviewed KPP Mods process reload command."

ACTIVATION_STARTED=1
say "Starting the official KPP Mods startup helper. It prepares the active runtime cache from the SDK source store, then reloads KPP."
say "KPPMainApp/WebReader restart is expected; open browser navigation will be cleared."
/bin/sh "$SDK_RUN" "$SDK_START" >>"$LOG" 2>&1 </dev/null &
STARTUP_PID=$!

screen_status "Waiting for KPP Mods startup"
STARTUP_WAIT=0
while [ "$STARTUP_WAIT" -lt 180 ]; do
  if [ ! -r "/proc/$STARTUP_PID/stat" ]; then
    break
  fi
  STARTUP_STATE="$(sed 's/.*) //' "/proc/$STARTUP_PID/stat" 2>/dev/null | cut -d ' ' -f 1)"
  case "$STARTUP_STATE" in Z|X) break ;; esac
  if [ "$((STARTUP_WAIT % 10))" -eq 0 ]; then
    say "Waiting for the official KPP Mods startup to finish: elapsed $STARTUP_WAIT seconds."
    screen_status "Waiting for KPP Mods"
  fi
  sleep 1
  STARTUP_WAIT=$((STARTUP_WAIT + 1))
done
[ "$STARTUP_WAIT" -lt 180 ] ||
  fail "The official KPP Mods startup helper did not finish within 180 seconds; the previous source backup is preserved."
if wait "$STARTUP_PID"; then
  say "The official KPP Mods startup helper completed successfully."
else
  STARTUP_RC=$?
  fail "The official KPP Mods startup helper exited with status $STARTUP_RC; the previous source backup is preserved."
fi

STARTUP_WAIT=0
BROKER_READY=0
while [ "$STARTUP_WAIT" -lt 180 ]; do
  HEALTH_OUTPUT="$("$KPPMOD_CLI" --request health </dev/null 2>&1 || :)"
  case "$HEALTH_OUTPUT" in
    *'"ready":true'*) BROKER_READY=1; break ;;
  esac
  if [ "$((STARTUP_WAIT % 10))" -eq 0 ]; then
    say "Waiting for KPP Mods broker: elapsed $STARTUP_WAIT seconds; health=$HEALTH_OUTPUT"
    screen_status "Waiting for KPP Mods"
  fi
  sleep 1
  STARTUP_WAIT=$((STARTUP_WAIT + 1))
done
[ "$BROKER_READY" -eq 1 ] ||
  fail "KPP Mods did not become ready after runtime preparation. The previous source backup is preserved; inspect the recovery report."

POSTINSTALL_LIST="$("$KPPMOD_CLI" list 2>&1)" ||
  fail "Could not read KPP Mods extension state after refresh: $POSTINSTALL_LIST"
POSTINSTALL_PROBE_ENTRY="$(printf '%s\n' "$POSTINSTALL_LIST" | tr '{' '\n' | grep -F 'royalroad-webview-probe' | head -n 1)"
case "$EXPECTED_PROBE_ENABLED:$POSTINSTALL_PROBE_ENTRY" in
  true:*'"enabled":true'*'"available":true'*) ;;
  false:*'"enabled":false'*'"available":true'*) ;;
  *) fail "The live broker did not preserve the probe's enabled/available state after refresh: $POSTINSTALL_PROBE_ENTRY" ;;
esac

RUNTIME_LINK="$(readlink "$RUNTIME_CURRENT" 2>/dev/null || :)"
case "$RUNTIME_LINK" in
  runtimes/runtime.*) RUNTIME_ROOT="/var/local/kppmods/$RUNTIME_LINK" ;;
  /var/local/kppmods/runtimes/runtime.*) RUNTIME_ROOT="$RUNTIME_LINK" ;;
  *) fail "The active KPP Mods runtime symlink has an unexpected target: $RUNTIME_LINK" ;;
esac
RUNTIME_EXTENSION_DIR="$RUNTIME_ROOT/lib/kppmods/extensions/royalroad-webview-probe"
RUNTIME_MODULE="$RUNTIME_EXTENSION_DIR/lib/libkppmods-rr-webview-probe.so"
SOURCE_MODULE="$EXTENSION_DIR/lib/libkppmods-rr-webview-probe.so"
[ -s "$RUNTIME_EXTENSION_DIR/manifest.json" ] && [ -s "$RUNTIME_MODULE" ] ||
  fail "The rebuilt active runtime cache does not contain the probe."
grep -Fq '"version": "1.0.8-r4"' "$RUNTIME_EXTENSION_DIR/manifest.json" ||
  fail "The active runtime cache manifest is not r4."
cmp -s "$EXTENSION_DIR/manifest.json" "$RUNTIME_EXTENSION_DIR/manifest.json" ||
  fail "The SDK source-store and active runtime manifests differ."
SOURCE_SHA="$(sha256sum "$SOURCE_MODULE" | awk '{print $1}')"
RUNTIME_SHA="$(sha256sum "$RUNTIME_MODULE" | awk '{print $1}')"
[ -n "$SOURCE_SHA" ] && [ "$SOURCE_SHA" = "$RUNTIME_SHA" ] ||
  fail "The active runtime native library hash differs from the verified source-store payload."
say "Source-store and active-runtime native SHA-256 values match: $RUNTIME_SHA"

KPPMAINAPP_MAPPED=not-expected
WEBREADER_MAPPED=not-expected
if [ "$EXPECTED_PROBE_ENABLED" = true ]; then
  process_maps_probe() {
    WANTED_COMM="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')"
    MAPPED_PID=
    for COMM_FILE in /proc/[0-9]*/comm; do
      [ -r "$COMM_FILE" ] || continue
      COMM_VALUE="$(cat "$COMM_FILE" 2>/dev/null | tr '[:upper:]' '[:lower:]' || :)"
      case "$COMM_VALUE" in *"$WANTED_COMM"*) ;; *) continue ;; esac
      CANDIDATE_PID="$(basename "$(dirname "$COMM_FILE")")"
      if grep -F "$RUNTIME_MODULE" "/proc/$CANDIDATE_PID/maps" >/dev/null 2>&1; then
        MAPPED_PID="$CANDIDATE_PID"
        return 0
      fi
    done
    return 1
  }
  KPPMAINAPP_MAPPED=0
  WEBREADER_MAPPED=0
  MAP_WAIT=0
  while [ "$MAP_WAIT" -lt 120 ]; do
    if [ "$KPPMAINAPP_WAS_RUNNING" -eq 1 ] && [ "$KPPMAINAPP_MAPPED" -eq 0 ] && process_maps_probe KPPMainApp; then
      KPPMAINAPP_MAPPED=1
      say "Verified r4 native library mapped in KPPMainApp pid=$MAPPED_PID."
    fi
    if [ "$WEBREADER_WAS_RUNNING" -eq 1 ] && [ "$WEBREADER_MAPPED" -eq 0 ] && process_maps_probe webreader; then
      WEBREADER_MAPPED=1
      say "Verified r4 native library mapped in WebReader pid=$MAPPED_PID."
    fi
    if { [ "$KPPMAINAPP_WAS_RUNNING" -eq 0 ] || [ "$KPPMAINAPP_MAPPED" -eq 1 ]; } &&
       { [ "$WEBREADER_WAS_RUNNING" -eq 0 ] || [ "$WEBREADER_MAPPED" -eq 1 ]; }; then
      break
    fi
    if [ "$((MAP_WAIT % 10))" -eq 0 ]; then
      screen_status "Verifying browser modules"
      say "Waiting for mapped r4 modules: elapsed $MAP_WAIT seconds; KPPMainApp=$KPPMAINAPP_MAPPED WebReader=$WEBREADER_MAPPED"
    fi
    sleep 1
    MAP_WAIT=$((MAP_WAIT + 1))
  done
  [ "$KPPMAINAPP_MAPPED" -eq 1 ] ||
    fail "KPPMainApp did not map the refreshed r4 native library."
  [ "$WEBREADER_MAPPED" -eq 1 ] ||
    fail "WebReader did not map the refreshed r4 native library."
fi

if [ "$BACKUP_MOVED" -eq 1 ]; then
  rm -rf "$BACKUP_DIR" || fail "The runtime is verified but the previous source backup could not be retired."
  BACKUP_MOVED=0
fi

{
  printf 'installed_version=%s\n' "$PROBE_VERSION"
  printf 'runtime_recovery_schema=%s\n' "$RECOVERY_SCHEMA"
  printf 'extension_id=royalroad-webview-probe\n'
  printf 'enabled=%s\n' "$EXPECTED_PROBE_ENABLED"
  printf 'enabled_before_install=%s\n' "$PREINSTALL_PROBE_ENABLED"
  printf 'install_method=direct-sdk-source-store\n'
  printf 'activation=official-kppmods-start\n'
  printf 'runtime_cache=verified-r4\n'
  printf 'source_sha256=%s\n' "$SOURCE_SHA"
  printf 'runtime_sha256=%s\n' "$RUNTIME_SHA"
  printf 'kppmainapp_mapping=%s\n' "$KPPMAINAPP_MAPPED"
  printf 'webreader_mapping=%s\n' "$WEBREADER_MAPPED"
  printf 'native_target=kppmainapp+webreader\n'
  printf 'installed_at=%s\n' "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo unknown)"
} > "$PROBE_DIR/rr-webview-probe-installed"
chmod 600 "$PROBE_DIR/rr-webview-probe-installed"

INSTALL_SUCCEEDED=1
say "SUCCESS: r4 is installed in both the SDK source store and the active KPP Mods runtime cache."
say "The broker's pre-existing enabled state ($EXPECTED_PROBE_ENABLED) was preserved."
say "KPP Mods prepared the runtime cache and reloaded the active processes through its official startup helper; no manual runtime file copy or KPP Mods package reinstall was used."
screen_status "Probe r4 installed"
exit 0