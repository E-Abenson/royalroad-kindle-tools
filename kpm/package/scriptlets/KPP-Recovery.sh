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
FAILURE_REPORTED=0
APPMGRD_RESTORE_REQUIRED=0
APPMGRD_RESTORE_ATTEMPTS=0
APPMGRD_CONTEXT_REQUESTED=0
RESUME_CONTEXT=app://com.lab126.booklet.home
SAFE_STOP_PID=
SAFE_STOP_PAUSED=0
SAFE_STOP_REQUESTED=0
WEBREADER_RESTART_REQUIRED=0
TEMP_DIR=
TEMP_STATE=
STAMP="$(date '+%Y%m%d-%H%M%S' 2>/dev/null || echo unknown)"

if [ "$#" -eq 1 ]; then
  case "$1" in
    --safe-mode) MODE=safe; WORKER=1 ;;
    --restore-last-good) MODE=restore-last-good; WORKER=1 ;;
    --restore-previous-good) MODE=restore-previous-good; WORKER=1 ;;
    --disable-offending) MODE=disable-offending; WORKER=1 ;;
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
  if [ "$SAFE_STOP_PAUSED" -eq 1 ]; then
    if [ "$SAFE_STOP_REQUESTED" -eq 1 ]; then
      kill -KILL "$SAFE_STOP_PID" 2>/dev/null || true
    else
      kill -CONT "$SAFE_STOP_PID" 2>/dev/null || true
    fi
    SAFE_STOP_PAUSED=0
  fi
  [ -z "$TEMP_STATE" ] || rm -f "$TEMP_STATE"
  [ -z "$TEMP_DIR" ] || rm -rf "$TEMP_DIR"
  if [ "$LOCK_OWNED" -eq 1 ]; then rmdir "$LOCK" 2>/dev/null || true; fi
}
fail() {
  FAILURE_REPORTED=1
  say "ERROR: $*"
  screen_status "Recovery failed" "KPP Mods files kept" "See Dropbox report"
  if [ "$APPMGRD_CONTEXT_REQUESTED" -eq 1 ]; then
    say "A request to launch the saved Kindle UI context was accepted by appmgrd before the readiness failure."
  fi
  if [ "$APPMGRD_RESTORE_REQUIRED" -eq 1 ] && [ "$APPMGRD_RESTORE_ATTEMPTS" -lt 2 ]; then
    restore_appmgrd_after_reload || say "CRITICAL: Kindle Home could not be relaunched automatically."
  fi
  if [ "$WEBREADER_RESTART_REQUIRED" -eq 1 ]; then
    restore_webreader_after_reload || say "CRITICAL: WebReader could not be restored automatically."
  fi
  upload_log_async
  cleanup
  exit 1
}
finish() {
  RC="$1"
  trap - EXIT HUP INT TERM
  if [ "$APPMGRD_RESTORE_REQUIRED" -eq 1 ] && [ "$APPMGRD_RESTORE_ATTEMPTS" -lt 2 ]; then
    restore_appmgrd_after_reload || say "CRITICAL: Kindle Home restoration failed during final cleanup."
  fi
  if [ "$WEBREADER_RESTART_REQUIRED" -eq 1 ]; then
    restore_webreader_after_reload || say "CRITICAL: WebReader restoration failed during final cleanup."
  fi
  cleanup
  if [ "$RC" -ne 0 ] && [ "$FAILURE_REPORTED" -eq 0 ]; then upload_log_async; fi
  exit "$RC"
}

if [ "$WORKER" -eq 0 ]; then
  [ "$(id -u)" = 0 ] || { echo "KPP Recovery requires Kindle root privileges." >&2; exit 1; }
  command -v setsid >/dev/null 2>&1 || { echo "setsid is unavailable; recovery was not started." >&2; exit 1; }
  # The detached worker owns the recovery lock. The launcher must not take it.
  screen_status "Starting recovery" "No packages deleted" "Preparing safe mode"
  setsid /bin/sh -c 'sleep 1; exec /bin/sh "$1" --recover-worker' sh "$SELF" \
    </dev/null >/dev/null 2>&1 &
  say "Detached recovery worker launched; it will acquire the recovery lock."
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
if [ "$MODE" = restore-last-good ] || [ "$MODE" = restore-previous-good ]; then
  if [ "$MODE" = restore-last-good ]; then
    LAST_GOOD="$BACKUP_ROOT/last-good-disabled.json"
    RESTORE_LABEL="Restoring last known-good extension choices"
  else
    LAST_GOOD="$BACKUP_ROOT/previous-good-disabled.json"
    RESTORE_LABEL="Rolling back the most recently accepted extension activation"
  fi
  [ -s "$LAST_GOOD" ] && [ ! -L "$LAST_GOOD" ] || fail "The requested saved extension configuration is unavailable."
  NEW_DISABLED="$(tr -d '[:space:]' < "$LAST_GOOD")"
elif [ "$MODE" = disable-offending ]; then
  ROLLBACK_FILE="$BACKUP_ROOT/rollback-disabled.json"
  [ -s "$ROLLBACK_FILE" ] && [ ! -L "$ROLLBACK_FILE" ] ||
    fail "The targeted extension rollback set is unavailable."
  NEW_DISABLED="$(tr -d '[:space:]' < "$ROLLBACK_FILE")"
  RESTORE_LABEL="Disabling only extensions changed by the failed activation"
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
[ ! -L "$RUNTIME_STATE_DIR" ] || fail "KPP Mods runtime state directory is a symbolic link."
mkdir -p "$RUNTIME_STATE_DIR" || fail "Could not create KPP Mods runtime state directory."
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
# Release the runtime settings lock before asking the broker to apply the same
# state; the broker mirrors disabled.json under this lock.
flock -u 8 || fail "Could not release the KPP Mods state lock after saving safe mode."
exec 8>&-
say "$RESTORE_LABEL."
say "Saved disabled extension set: $NEW_DISABLED"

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
      APPMGRD_RESTORE_REQUIRED=1
      /sbin/initctl stop appmgrd ||
        fail "Could not stop appmgrd before the controlled recovery reload: $APPMGRD_STATUS"
      say "Stopped appmgrd and saved the Kindle UI context."
      ;;
    *stop/waiting*)
      APPMGRD_RESTORE_REQUIRED=1
      say "appmgrd was already stopped; recovery will restore the Kindle interface after KPP starts."
      ;;
    *)
      fail "appmgrd is in an unexpected state; refusing a controlled KPP recovery: $APPMGRD_STATUS"
      ;;
  esac
}

restore_appmgrd_after_reload() {
  [ "$APPMGRD_RESTORE_REQUIRED" -eq 1 ] || return 0
  [ "$APPMGRD_RESTORE_ATTEMPTS" -lt 2 ] || {
    say "ERROR: Kindle Home restoration already failed twice; refusing another restart loop."
    return 1
  }
  APPMGRD_RESTORE_ATTEMPTS=$((APPMGRD_RESTORE_ATTEMPTS + 1))

  APPMGRD_STATUS="$(/sbin/initctl status appmgrd 2>&1 || :)"
  case "$APPMGRD_STATUS" in
    *start/running*) ;;
    *stop/waiting*)
      /sbin/initctl start appmgrd || {
        say "ERROR: Could not start appmgrd."
        return 1
      }
      ;;
    *)
      say "ERROR: appmgrd has an unexpected state: $APPMGRD_STATUS"
      return 1
      ;;
  esac

  # Restore the Kindle UI context BEFORE waiting for KPPMainApp's LIPC
  # registration. KPPMainApp is launched by appmgrd when it receives this
  # context request; waiting for KPPMainApp first creates a circular wait and
  # leaves the Kindle on a blank screen.
  APPMGRD_WAIT=0
  APPMGRD_READY=0
  while [ "$APPMGRD_WAIT" -lt 25 ]; do
    APPMGRD_STATUS="$(/sbin/initctl status appmgrd 2>&1 || :)"
    case "$APPMGRD_STATUS" in
      *start/running*)
        if /usr/bin/lipc-get-prop com.lab126.appmgrd activeContext >/dev/null 2>&1; then
          APPMGRD_READY=1
          break
        fi
        ;;
      *stop/waiting*)
        say "WARNING: appmgrd returned to stop/waiting while its LIPC service was starting."
        return 1
        ;;
    esac
    sleep 1
    APPMGRD_WAIT=$((APPMGRD_WAIT + 1))
  done
  [ "$APPMGRD_READY" -eq 1 ] || {
    say "ERROR: appmgrd did not expose its LIPC service within 25 seconds: $APPMGRD_STATUS"
    return 1
  }

  /usr/bin/lipc-set-prop com.lab126.appmgrd start "$RESUME_CONTEXT" || {
    say "ERROR: appmgrd rejected the Kindle UI context request: $RESUME_CONTEXT"
    return 1
  }
  APPMGRD_CONTEXT_REQUESTED=1
  APPMGRD_RESTORE_REQUIRED=0
  say "Requested Kindle UI context before KPPMainApp readiness check: $RESUME_CONTEXT"
  say "KPPMainApp LIPC readiness will now be checked separately from appmgrd restoration and KPP Mods health."
  return 0
}

stop_webreader_for_cache_safety() {
  WEBREADER_STATUS="$(/sbin/initctl status webreader 2>&1 || :)"
  case "$WEBREADER_STATUS" in
    *start/running*)
      WEBREADER_RESTART_REQUIRED=1
      /sbin/initctl stop --no-wait webreader ||
        fail "Upstart refused to stop WebReader before KPP runtime recovery."
      WEBREADER_WAIT=0
      while [ "$WEBREADER_WAIT" -lt 30 ]; do
        WEBREADER_STATUS="$(/sbin/initctl status webreader 2>&1 || :)"
        case "$WEBREADER_STATUS" in *stop/waiting*) break ;; esac
        sleep 1
        WEBREADER_WAIT=$((WEBREADER_WAIT + 1))
      done
      case "$WEBREADER_STATUS" in *stop/waiting*) ;; *)
        fail "WebReader did not stop before runtime recovery: $WEBREADER_STATUS"
        ;;
      esac
      say "Stopped WebReader so no active browser process can retain the old runtime cache."
      ;;
    *stop/waiting*)
      say "WebReader was already stopped."
      ;;
    *)
      fail "Cannot verify WebReader is stopped before any runtime-cache preparation: $WEBREADER_STATUS"
      ;;
  esac
}

restore_webreader_after_reload() {
  [ "$WEBREADER_RESTART_REQUIRED" -eq 1 ] || return 0
  WEBREADER_STATUS="$(/sbin/initctl status webreader 2>&1 || :)"
  case "$WEBREADER_STATUS" in
    *start/running*)
      say "WebReader was restarted by the KPP Mods activation."
      WEBREADER_RESTART_REQUIRED=0
      return 0
      ;;
    *stop/waiting*)
      /sbin/initctl start webreader || {
        say "ERROR: Could not restart WebReader after KPP recovery."
        return 1
      }
      ;;
    *)
      say "ERROR: WebReader has an unexpected state after KPP recovery: $WEBREADER_STATUS"
      return 1
      ;;
  esac
  WEBREADER_WAIT=0
  while [ "$WEBREADER_WAIT" -lt 30 ]; do
    WEBREADER_STATUS="$(/sbin/initctl status webreader 2>&1 || :)"
    case "$WEBREADER_STATUS" in *start/running*) WEBREADER_RESTART_REQUIRED=0; return 0 ;; esac
    sleep 1
    WEBREADER_WAIT=$((WEBREADER_WAIT + 1))
  done
  say "ERROR: WebReader did not return to start/running after KPP recovery: $WEBREADER_STATUS"
  return 1
}
start_kppmods_from_saved_state() {
  # A previous apply may have partially restarted KPP. Quiesce both UI
  # processes again before kppmods-start prepares or switches the runtime cache.
  safe_stop_kppmainapp_for_reload
  stop_webreader_for_cache_safety
  [ -s "$SDK_RUN" ] && [ -x "$SDK_START" ] ||
    fail "The SDK runner or KPP Mods startup helper is unavailable."
  say "Starting KPP Mods from the saved safe configuration with KPPMainApp and WebReader stopped."
  /bin/sh "$SDK_RUN" "$SDK_START" >>"$LOG" 2>&1 &
}


safe_kppmainapp_stop_abort() {
  if [ "$SAFE_STOP_PAUSED" -eq 1 ]; then
    if [ "$SAFE_STOP_REQUESTED" -eq 1 ]; then
      kill -KILL "$SAFE_STOP_PID" 2>/dev/null || true
    else
      kill -CONT "$SAFE_STOP_PID" 2>/dev/null || true
    fi
    SAFE_STOP_PAUSED=0
  fi
  fail "$1"
}

# Match the r32-compatible stop sequence already tested by the probe reload
# helper: pause only the Upstart-owned stock KPPMainApp PID, validate its crash
# marker, issue a no-wait Upstart stop, then terminate the paused PID.
safe_stop_kppmainapp_for_reload() {
  SAFE_STOP_STATUS="$(/sbin/initctl status kppmainapp 2>&1 || :)"
  case "$SAFE_STOP_STATUS" in
    *stop/waiting*) say "KPPMainApp is already stopped."; return 0 ;;
    *start/running*) ;;
    *) fail "KPPMainApp has an unexpected Upstart state: $SAFE_STOP_STATUS" ;;
  esac
  SAFE_STOP_PID="$(printf '%s\n' "$SAFE_STOP_STATUS" | sed -n 's/.*process \([0-9][0-9]*\).*/\1/p')"
  case "$SAFE_STOP_PID" in ''|*[!0-9]*) fail "Could not identify Upstart's KPPMainApp PID." ;; esac
  SAFE_STOP_PROC="/proc/$SAFE_STOP_PID"
  SAFE_STOP_EXE="$(readlink "$SAFE_STOP_PROC/exe" 2>/dev/null || :)"
  case "$SAFE_STOP_EXE" in */KPPMainApp|*/KPPMainAppV1|*/KPPMainAppV2) ;;
    *) fail "Refusing to stop non-stock KPPMainApp process $SAFE_STOP_PID ($SAFE_STOP_EXE)." ;;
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
  case "$SAFE_STOP_STATE" in T|t) ;; *) safe_kppmainapp_stop_abort "KPPMainApp did not pause after SIGSTOP." ;; esac

  SAFE_STOP_FLAG="$(tr '\000' '\n' < "$SAFE_STOP_PROC/environ" 2>/dev/null | sed -n 's/^KPPMAINAPP_FLAG_FILE=//p' | head -n 1 || :)"
  SAFE_STOP_MARKER_ID=
  if [ -n "$SAFE_STOP_FLAG" ]; then
    case "$SAFE_STOP_FLAG" in /tmp/*|/var/run/*) ;; *) safe_kppmainapp_stop_abort "Refusing to alter KPP crash marker outside /tmp or /var/run." ;; esac
    case "$SAFE_STOP_FLAG" in *'/../'*|*'/./'*|*/..|*/.|*'//'*) safe_kppmainapp_stop_abort "KPP crash marker path is not normalized." ;; esac
    if [ -e "$SAFE_STOP_FLAG" ] || [ -L "$SAFE_STOP_FLAG" ]; then
      [ -f "$SAFE_STOP_FLAG" ] && [ ! -L "$SAFE_STOP_FLAG" ] ||
        safe_kppmainapp_stop_abort "KPP crash marker is not a regular file."
      SAFE_STOP_MARKER_ID="$(stat -c '%d:%i' "$SAFE_STOP_FLAG" 2>/dev/null)" ||
        safe_kppmainapp_stop_abort "Could not identify KPP crash marker."
    fi
  fi
  /sbin/initctl stop --no-wait kppmainapp ||
    safe_kppmainapp_stop_abort "Upstart refused the no-wait KPPMainApp stop."
  SAFE_STOP_REQUESTED=1
  if [ -n "$SAFE_STOP_MARKER_ID" ] && { [ -e "$SAFE_STOP_FLAG" ] || [ -L "$SAFE_STOP_FLAG" ]; }; then
    SAFE_STOP_CURRENT_ID="$(stat -c '%d:%i' "$SAFE_STOP_FLAG" 2>/dev/null || :)"
    [ "$SAFE_STOP_CURRENT_ID" = "$SAFE_STOP_MARKER_ID" ] ||
      safe_kppmainapp_stop_abort "KPP crash marker changed during safe stop; it was not removed."
    rm -f "$SAFE_STOP_FLAG" || safe_kppmainapp_stop_abort "Could not clear the verified KPP crash marker."
    say "Cleared only the verified crash marker belonging to the paused KPPMainApp PID."
  fi
  kill -KILL "$SAFE_STOP_PID" 2>/dev/null ||
    [ ! -d "$SAFE_STOP_PROC" ] ||
    safe_kppmainapp_stop_abort "Could not terminate paused KPPMainApp."
  SAFE_STOP_COUNT=0
  SAFE_STOP_CONFIRMED=0
  while [ "$SAFE_STOP_COUNT" -lt 30 ]; do
    SAFE_STOP_STATUS="$(/sbin/initctl status kppmainapp 2>&1 || :)"
    case "$SAFE_STOP_STATUS" in *stop/waiting*) SAFE_STOP_CONFIRMED=1; break ;; esac
    sleep 1
    SAFE_STOP_COUNT=$((SAFE_STOP_COUNT + 1))
  done
  [ "$SAFE_STOP_CONFIRMED" -eq 1 ] ||
    fail "KPPMainApp did not reach stop/waiting after controlled stop: $SAFE_STOP_STATUS"
  SAFE_STOP_PAUSED=0
  SAFE_STOP_REQUESTED=0
  say "KPPMainApp is safely stopped under Upstart for recovery."
}

screen_status "Restarting KPP safely" "Optional extensions off" "KPP Mods not removed"
prepare_appmgrd_for_reload
safe_stop_kppmainapp_for_reload
stop_webreader_for_cache_safety
HEALTH_OUTPUT="$("$KPPMOD_CLI" --request health </dev/null 2>&1 || :)"
case "$HEALTH_OUTPUT" in
  *'"ready":true'*)
    say "KPP Mods broker is reachable; applying the recovery configuration through its supported command."
    if "$KPPMOD_CLI" apply "$NEW_DISABLED" </dev/null >>"$LOG" 2>&1; then
      say "KPP Mods broker accepted the recovery configuration."
    else
      say "WARNING: broker activation returned an error; the persistent safe configuration is saved."
      start_kppmods_from_saved_state
    fi
    ;;
  *)
    say "KPP Mods broker is not ready; requesting the normal startup sequence with the saved safe state."
    start_kppmods_from_saved_state
    ;;
esac

# appmgrd owns the Kindle UI context. Restart it before waiting for
# KPPMainApp LIPC readiness; otherwise the service we stopped may be unable
# to create the process the following loop is waiting for.
restore_appmgrd_after_reload || fail "appmgrd could not relaunch the saved Kindle UI context."

screen_status "Restoring Kindle UI" "KPP Mods independent" "Safe mode active"
READY_COUNT=0
WAIT=0
APP_CONTEXT_RETRIED=0
while [ "$WAIT" -lt 150 ]; do
  STATUS="$(/sbin/initctl status kppmainapp 2>&1 || /sbin/initctl status KPPMainApp 2>&1 || :)"
  PROBE="$(/usr/bin/lipc-probe com.lab126.KPPMainApp 2>&1 || :)"
  TAB="$(printf '\t')"
  case "$STATUS" in *start/running*) APP_UPSTART_READY=1 ;; *) APP_UPSTART_READY=0; STATUS=not-running ;; esac
  case "$PROBE" in
    *"$TAB"go*)
      if [ "$APP_UPSTART_READY" -eq 1 ]; then READY_COUNT=$((READY_COUNT + 1)); else READY_COUNT=0; fi
      ;;
    *) READY_COUNT=0 ;;
  esac
  if [ "$READY_COUNT" -ge 5 ]; then break; fi

  # If the first context request did not create KPPMainApp, retry it once.
  # This is a UI launch request only; it does not enable extensions or reload
  # the KPP Mods runtime.
  if [ "$WAIT" -eq 30 ] && [ "$APP_CONTEXT_RETRIED" -eq 0 ]; then
    if /usr/bin/lipc-set-prop com.lab126.appmgrd start "$RESUME_CONTEXT"; then
      APP_CONTEXT_RETRIED=1
      say "KPPMainApp was not ready after 30 seconds; reissued the Kindle UI context request once."
    else
      say "WARNING: The one permitted Kindle UI context retry failed."
      APP_CONTEXT_RETRIED=1
    fi
  fi

  if [ "$((WAIT % 5))" -eq 0 ]; then
    screen_status "Restoring Kindle UI" "KPP Mods independent" "Elapsed $WAIT s"
    say "UI recovery check: upstart=$STATUS lipc=$(printf '%s' "$PROBE" | tr '\n' ' ') consecutive_ready=$READY_COUNT"
  fi
  sleep 1
  WAIT=$((WAIT + 1))
done
[ "$READY_COUNT" -ge 5 ] ||
  fail "Kindle UI context was requested, but KPPMainApp did not become LIPC-ready within 150 seconds. KPP Mods and user data were preserved; see the report."

# Browser restoration is independent of the KPP Mods broker health check.
restore_webreader_after_reload || fail "WebReader could not be restored after KPP safe mode."

# Do not hold the Kindle UI hostage while KPP Mods initializes. Report broker
# health only after the UI and WebReader have been restored.
KPPMODS_READY=0
KPPMODS_HEALTH_OUTPUT=
KPPMODS_WAIT=0
while [ "$KPPMODS_WAIT" -lt 25 ]; do
  KPPMODS_HEALTH_OUTPUT="$("$KPPMOD_CLI" --request health </dev/null 2>&1 || :)"
  case "$KPPMODS_HEALTH_OUTPUT" in
    *'"ready":true'*) KPPMODS_READY=1; break ;;
  esac
  sleep 1
  KPPMODS_WAIT=$((KPPMODS_WAIT + 1))
done
if [ "$KPPMODS_READY" -eq 1 ]; then
  say "KPP Mods broker reports ready after the Kindle UI has been restored."
else
  say "WARNING: Kindle UI is restored, but KPP Mods broker is still unavailable after 25 seconds: $(printf '%s' "$KPPMODS_HEALTH_OUTPUT" | tr '\n' ' ')"
  say "Optional extensions remain disabled; do not try to enable the Royal Road probe."
fi

if [ "$MODE" = restore-last-good ] || [ "$MODE" = restore-previous-good ] || [ "$MODE" = disable-offending ]; then
  rm -f "$BACKUP_ROOT/safe-mode-active"
else
  : > "$BACKUP_ROOT/safe-mode-active"
  chmod 600 "$BACKUP_ROOT/safe-mode-active" 2>/dev/null || true
fi

if [ "$KPPMODS_READY" -eq 1 ]; then
  if [ "$MODE" = disable-offending ]; then
    say "SUCCESS: Kindle UI and KPP Mods are ready; only extensions changed by the failed activation remain disabled."
    screen_status "KPP RECOVERED" "Failed extension off" "Other settings kept"
  elif [ "$MODE" = restore-last-good ] || [ "$MODE" = restore-previous-good ]; then
    say "SUCCESS: Kindle UI and KPP Mods are ready; saved known-good extension choices were restored."
    screen_status "KPP RECOVERED" "Previous settings restored" "No packages removed"
  else
    say "SUCCESS: Kindle UI and KPP Mods are ready in safe mode; optional extensions remain installed but disabled."
    screen_status "KPP RECOVERED" "Safe mode active" "No reinstall needed"
  fi
else
  say "PARTIAL SUCCESS: Kindle UI and WebReader were restored in safe mode, but KPP Mods is not ready. Its package and user data were preserved."
  screen_status "KINDLE UI RESTORED" "KPP Mods not ready" "Probe remains disabled"
fi

say "KPP Mods package files, extension directories, extension settings and user data were not deleted."
upload_log_async
exit 0
