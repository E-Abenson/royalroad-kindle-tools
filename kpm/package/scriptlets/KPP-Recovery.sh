#!/bin/sh
# Name: KPP Recovery
# Restores missing KPP Mods core files if necessary, then enters reversible safe mode.
set -u
umask 077

DOCS=/mnt/us/documents
SELF="$DOCS/KPP-Recovery.sh"
SDK_ROOT=/mnt/us/.eink-sdk
SDK_ENV="$SDK_ROOT/control/env"
SDK_RUN="$SDK_ROOT/control/run"
SDK_ACTIVATE="$SDK_ROOT/control/activate"
SDK_START=/var/run/eink-sdk/usr/bin/kppmods-start
SOURCE_EXTENSIONS="$SDK_ROOT/usr/lib/kppmods/extensions"
STATE_DIR="$SDK_ROOT/var/lib/kppmods"
DISABLED_FILE="$STATE_DIR/disabled.json"
RUNTIME_STATE_DIR=/var/local/kppmods/state
BACKUP_ROOT=/mnt/us/.royalroadtools/kppmods-recovery
BACKUP_ARCHIVE="$BACKUP_ROOT/kppmods-core-backup.tar.gz"
COMMON="$BACKUP_ROOT/common.sh"
LOG="$BACKUP_ROOT/recovery.log"
LOCK=/tmp/kppmods-recovery.lock
HELPER=/mnt/us/.royalroadtools/dropbox-uploader/dropbox-auto-upload.sh
MODE=manual
WORKER=0
LOCK_OWNED=0
TEMP_DIR=
TEMP_STATE=
STAMP="$(date '+%Y%m%d-%H%M%S' 2>/dev/null || echo unknown)"

if [ "$#" -eq 1 ]; then
  case "$1" in
    --safe-mode) MODE=safe; WORKER=1 ;;
    --restore-last-good) MODE=restore-last-good; WORKER=1 ;;
    --recover-worker) MODE=manual; WORKER=1 ;;
    *) echo "Unknown KPP Recovery mode." >&2; exit 2 ;;
  esac
elif [ "$#" -ne 0 ]; then
  echo "KPP Recovery does not accept these arguments." >&2
  exit 2
fi

mkdir -p "$BACKUP_ROOT"
chmod 700 "$BACKUP_ROOT" 2>/dev/null || true
say() {
  printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo now)" "$*"
}
screen_status() {
  TEXT="$(printf '%s\n' "$1" | awk '{print substr($0,1,28)}')"
  say "SCREEN: $TEXT"
  if command -v eips >/dev/null 2>&1; then
    eips 1 1 "KPP RECOVERY" >/dev/null 2>&1 || true
    eips 1 3 "$TEXT" >/dev/null 2>&1 || true
    eips 1 5 "$2" >/dev/null 2>&1 || true
    eips 1 7 "$3" >/dev/null 2>&1 || true
  fi
}
upload_log_async() {
  [ -x "$HELPER" ] && [ -s "$LOG" ] || return 0
  command -v setsid >/dev/null 2>&1 || return 0
  SNAPSHOT="$BACKUP_ROOT/KPP-Recovery-$STAMP.txt"
  cp "$LOG" "$SNAPSHOT" || return 0
  chmod 600 "$SNAPSHOT" 2>/dev/null || true
  setsid /bin/sh -c '
    sleep 2
    "$1" "$2" "$3" "$4" "$5" >/dev/null 2>&1
  ' sh "$HELPER" "$SNAPSHOT" "KPP-Recovery-$STAMP.txt" \
    "$BACKUP_ROOT/upload-$STAMP.log" "$BACKUP_ROOT/upload-$STAMP.status" \
    </dev/null >/dev/null 2>&1 &
}
cleanup() {
  [ -z "$TEMP_STATE" ] || rm -f "$TEMP_STATE"
  [ -z "$TEMP_DIR" ] || rm -rf "$TEMP_DIR"
  if [ "$LOCK_OWNED" -eq 1 ]; then rmdir "$LOCK" 2>/dev/null || true; fi
}
fail() {
  say "ERROR: $*"
  screen_status "Recovery failed" "KPP Mods files kept" "See Dropbox report"
  upload_log_async
  cleanup
  exit 1
}
finish() {
  RC="$1"
  trap - EXIT HUP INT TERM
  cleanup
  if [ "$RC" -ne 0 ]; then upload_log_async; fi
  exit "$RC"
}

if [ "$WORKER" -eq 0 ]; then
  [ "$(id -u)" = 0 ] || { echo "KPP Recovery requires Kindle root privileges." >&2; exit 1; }
  command -v setsid >/dev/null 2>&1 || { echo "setsid is unavailable; recovery was not started." >&2; exit 1; }
  if ! mkdir "$LOCK" 2>/dev/null; then
    echo "KPP Recovery is already running." >&2
    exit 1
  fi
  screen_status "Starting recovery" "No packages deleted" "Preparing safe mode"
  setsid /bin/sh -c 'sleep 1; exec /bin/sh "$1" --recover-worker' sh "$SELF" \
    </dev/null >/dev/null 2>&1 &
  exit 0
fi

if ! mkdir "$LOCK" 2>/dev/null; then
  say "Another recovery worker already owns the lock."
  exit 0
fi
LOCK_OWNED=1
: > "$LOG"
chmod 600 "$LOG"
exec >>"$LOG" 2>&1
trap 'finish "$?"' EXIT
trap 'exit 1' HUP INT TERM

say "KPP_RECOVERY_CONTEXT mode=$MODE time=$(date '+%Y-%m-%dT%H:%M:%S%z' 2>/dev/null || echo unknown)"
screen_status "Checking Kindle" "Safe recovery" "No user data removed"
[ "$(id -u)" = 0 ] || fail "Recovery requires root privileges."
[ -d "$DOCS" ] || fail "Kindle userstore is not mounted."
[ ! -L "$SDK_ROOT" ] || fail "The eInk SDK root is a symbolic link; refusing to modify it."
command -v tar >/dev/null 2>&1 || fail "The stock tar utility is unavailable."

# If core files disappeared during an interrupted operation, restore the last
# KPP Mods snapshot kept outside the opkg-managed tree.
CORE_MISSING=0
[ -x "$SDK_ROOT/usr/bin/kppmod" ] || CORE_MISSING=1
[ -d "$SDK_ROOT/usr/lib/kppmods" ] || CORE_MISSING=1
[ -d "$SDK_ROOT/usr/share/kppmods" ] || CORE_MISSING=1
if [ "$CORE_MISSING" -eq 1 ]; then
  screen_status "Restoring KPP Mods files" "Using private backup" "No settings deleted"
  [ -s "$BACKUP_ARCHIVE" ] || fail "KPP Mods core files are missing and the private core backup is unavailable."
  TEMP_DIR="$BACKUP_ROOT/.restore-$STAMP-$$"
  mkdir "$TEMP_DIR" || fail "Could not create a private core-restore staging directory."
  MEMBERS="$(tar -tzf "$BACKUP_ARCHIVE")" || fail "The saved KPP Mods core backup is corrupt."
  for MEMBER in $MEMBERS; do
    case "$MEMBER" in
      /*|..|../*|*/../*|*/..) fail "The core backup contains an unsafe archive path: $MEMBER" ;;
    esac
  done
  printf '%s\n' "$MEMBERS" | grep -Fq 'usr/bin/kppmod' ||
    fail "The core backup does not contain the KPP Mods runtime executable."
  printf '%s\n' "$MEMBERS" | grep -Fq 'usr/lib/kppmods/' ||
    fail "The core backup does not contain the KPP Mods libraries."
  tar -xzf "$BACKUP_ARCHIVE" -C "$TEMP_DIR" ||
    fail "Could not extract the saved KPP Mods core backup."
  [ -x "$TEMP_DIR/usr/bin/kppmod" ] &&
  [ -d "$TEMP_DIR/usr/lib/kppmods" ] &&
  [ -d "$TEMP_DIR/usr/share/kppmods" ] ||
    fail "The extracted KPP Mods core backup is incomplete."
  mkdir -p "$SDK_ROOT/usr/bin" "$SDK_ROOT/usr/lib" "$SDK_ROOT/usr/share"
  cp -R "$TEMP_DIR/usr/bin/." "$SDK_ROOT/usr/bin/" ||
    fail "Could not restore the KPP Mods command/startup files."
  cp -R "$TEMP_DIR/usr/lib/kppmods" "$SDK_ROOT/usr/lib/" ||
    fail "Could not restore the KPP Mods libraries/extensions."
  cp -R "$TEMP_DIR/usr/share/kppmods" "$SDK_ROOT/usr/share/" ||
    fail "Could not restore the KPP Mods startup configuration."
  [ -x "$SDK_ROOT/usr/bin/kppmod" ] || fail "The restored KPP Mods command is not executable."
  say "Restored KPP Mods core binaries, host libraries, bundled extensions and startup definitions from the verified local snapshot."
fi

[ -s "$SDK_ACTIVATE" ] || fail "The SDK activation script is missing; KPP Mods files alone cannot start."
/bin/sh "$SDK_ACTIVATE" || fail "The eInk SDK could not be activated for this boot."
[ -s "$SDK_ENV" ] || fail "The SDK environment is missing after activation."
. "$SDK_ENV"
KPPMOD_CLI="$(command -v kppmod 2>/dev/null || :)"
[ -n "$KPPMOD_CLI" ] && [ -x "$KPPMOD_CLI" ] || fail "The KPP Mods command is still unavailable after core restoration."

# Build a reversible safe-mode set from installed manifests. Core ui-host and
# mod-manager remain enabled; optional extensions stay on disk and are disabled.
if [ "$MODE" = restore-last-good ]; then
  LAST_GOOD="$BACKUP_ROOT/last-good-disabled.json"
  [ -s "$LAST_GOOD" ] || fail "There is no saved last-known-good extension configuration."
  NEW_DISABLED="$(tr -d '[:space:]' < "$LAST_GOOD")"
  RESTORE_LABEL="Restoring last known-good extension choices"
else
  [ -s "$COMMON" ] || fail "The shared safe-mode helper is missing."
  . "$COMMON"
  NEW_DISABLED="$(build_safe_mode_disabled_json "$SDK_ROOT/usr/lib/kppmods/extensions")"
  RESTORE_LABEL="Applying safe mode (optional extensions disabled)"
  if [ -s "$DISABLED_FILE" ]; then
    cp "$DISABLED_FILE" "$BACKUP_ROOT/pre-recovery-disabled-$STAMP.json" 2>/dev/null || true
  fi
fi
printf '%s\n' "$NEW_DISABLED" |
  grep -Eq '^\[\]$|^\["[a-z0-9.-]+"(,"[a-z0-9.-]+")*\]$' ||
  fail "The proposed extension configuration is not a valid JSON string array."

[ -d "$STATE_DIR" ] && [ ! -L "$STATE_DIR" ] ||
  fail "KPP Mods persistent state directory is missing."
[ -d "$RUNTIME_STATE_DIR" ] && [ ! -L "$RUNTIME_STATE_DIR" ] ||
  fail "KPP Mods runtime state directory is missing."
STATE_LOCK="$RUNTIME_STATE_DIR/state.lock"
[ ! -L "$STATE_LOCK" ] || fail "KPP Mods state lock is a symbolic link."
: >> "$STATE_LOCK" || fail "Could not open KPP Mods state lock."
exec 8<>"$STATE_LOCK"
flock -x 8 || fail "Could not lock KPP Mods state for recovery."
TEMP_STATE="$DISABLED_FILE.new.$$"
printf '%s\n' "$NEW_DISABLED" > "$TEMP_STATE" || fail "Could not stage the recovery extension configuration."
chmod 600 "$TEMP_STATE" || fail "Could not protect the recovery extension configuration."
mv -f "$TEMP_STATE" "$DISABLED_FILE" || fail "Could not atomically save the recovery extension configuration."
TEMP_STATE=
say "$RESTORE_LABEL."
say "Saved disabled extension set: $NEW_DISABLED"

screen_status "Restarting KPP safely" "Optional extensions off" "KPP Mods not removed"
HEALTH_OUTPUT="$("$KPPMOD_CLI" --request health </dev/null 2>&1 || :)"
case "$HEALTH_OUTPUT" in
  *'"ready":true'*)
    say "KPP Mods broker is reachable; applying the recovery configuration through its supported command."
    if "$KPPMOD_CLI" apply "$NEW_DISABLED" </dev/null >>"$LOG" 2>&1; then
      say "KPP Mods broker accepted the recovery configuration."
    else
      say "WARNING: broker activation returned an error; the persistent safe configuration is saved and startup recovery will retry."
      [ -s "$SDK_RUN" ] && [ -x "$SDK_START" ] &&
        /bin/sh "$SDK_RUN" "$SDK_START" >>"$LOG" 2>&1 &
    fi
    ;;
  *)
    say "KPP Mods broker is not ready; requesting the normal startup sequence with the saved safe state."
    [ -s "$SDK_RUN" ] && [ -x "$SDK_START" ] ||
      fail "The SDK runner or KPP Mods startup helper is unavailable."
    /bin/sh "$SDK_RUN" "$SDK_START" >>"$LOG" 2>&1 &
    ;;
esac

screen_status "Waiting for Kindle UI" "Safe mode active" "KPP Mods not removed"
READY_COUNT=0
WAIT=0
while [ "$WAIT" -lt 150 ]; do
  STATUS="$(/sbin/initctl status kppmainapp 2>&1 || /sbin/initctl status KPPMainApp 2>&1 || :)"
  PROBE="$(/usr/bin/lipc-probe com.lab126.KPPMainApp 2>&1 || :)"
  TAB="$(printf '\t')"
  case "$STATUS" in *start/running*) ;; *) STATUS=not-running ;; esac
  case "$PROBE" in *"$TAB"go*) READY_COUNT=$((READY_COUNT + 1)) ;; *) READY_COUNT=0 ;; esac
  if [ "$READY_COUNT" -ge 5 ]; then break; fi
  if [ "$((WAIT % 5))" -eq 0 ]; then
    screen_status "Waiting for Kindle UI" "Safe mode active" "Elapsed $WAIT s"
    say "UI recovery check: upstart=$STATUS lipc=$(printf '%s' "$PROBE" | tr '\n' ' ')"
  fi
  sleep 1
  WAIT=$((WAIT + 1))
done
[ "$READY_COUNT" -ge 5 ] ||
  fail "KPPMainApp did not become LIPC-ready within 150 seconds. KPP Mods and user data were preserved; see the report."

if [ "$MODE" = restore-last-good ]; then
  say "SUCCESS: the last-known-good extension choices were restored."
  screen_status "KPP RECOVERED" "Previous settings restored" "No packages removed"
else
  say "SUCCESS: KPPMainApp returned in safe mode; optional extensions remain installed but disabled."
  screen_status "KPP RECOVERED" "Safe mode active" "No reinstall needed"
fi

say "KPP Mods package files, extension directories, extension settings and user data were not deleted."
upload_log_async
exit 0
