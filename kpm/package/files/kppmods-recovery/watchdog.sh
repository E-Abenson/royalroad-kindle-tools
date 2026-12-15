#!/bin/sh
# Independent monitor for KPPMainApp and WebReader; never run inside KPPMainApp.
set -u

ROOT=/mnt/us/.royalroadtools/kppmods-recovery
LOG="$ROOT/watchdog.log"
RECOVERY=/mnt/us/documents/KPP-Recovery.sh
HELPER=/mnt/us/.royalroadtools/dropbox-uploader/dropbox-auto-upload.sh
COMMON="$ROOT/common.sh"
SDK_ROOT=/mnt/us/.eink-sdk
DISABLED_FILE="$SDK_ROOT/var/lib/kppmods/disabled.json"
EXTENSIONS="$SDK_ROOT/usr/lib/kppmods/extensions"
LAST_GOOD="$ROOT/last-good-disabled.json"
LAST_GOOD_ENABLED="$ROOT/last-good-enabled-extensions.txt"
LAST_GOOD_INVENTORY="$ROOT/last-good-enabled-inventory.txt"
PREVIOUS_GOOD="$ROOT/previous-good-disabled.json"
PREVIOUS_GOOD_ENABLED="$ROOT/previous-good-enabled-extensions.txt"
PREVIOUS_GOOD_INVENTORY="$ROOT/previous-good-inventory.txt"
PENDING_DISABLED="$ROOT/pending-disabled.json"
PENDING_ENABLED="$ROOT/pending-enabled-extensions.txt"
PENDING_INVENTORY="$ROOT/pending-enabled-inventory.txt"
ROLLBACK_DISABLED="$ROOT/rollback-disabled.json"

mkdir -p "$ROOT"
chmod 700 "$ROOT" 2>/dev/null || true
touch "$LOG"
chmod 600 "$LOG" 2>/dev/null || true
[ -s "$COMMON" ] && . "$COMMON"

say() {
  printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo now)" "$*" >> "$LOG"
}
show() {
  if command -v eips >/dev/null 2>&1; then
    eips 1 1 "KPP RECOVERY MONITOR" >/dev/null 2>&1 || true
    eips 1 3 "$1" >/dev/null 2>&1 || true
    eips 1 5 "$2" >/dev/null 2>&1 || true
    eips 1 7 "$3" >/dev/null 2>&1 || true
  fi
}
job_status() {
  /sbin/initctl status "$1" 2>&1 || true
}
job_pid_from_status() {
  printf '%s\n' "$1" | sed -n 's/.*process \([0-9][0-9]*\).*/\1/p' | head -n 1
}
kpp_status() {
  STATUS="$(job_status kppmainapp)"
  case "$STATUS" in
    *"Unknown job"*|*"unknown job"*) STATUS="$(job_status KPPMainApp)" ;;
  esac
  printf '%s\n' "$STATUS"
}
checksum_file() {
  [ -s "$1" ] || { printf 'missing'; return 0; }
  cksum "$1" 2>/dev/null | awk '{print $1 ":" $2}'
}
checksum_text() {
  printf '%s\n' "$1" | cksum 2>/dev/null | awk '{print $1 ":" $2}'
}
state_fingerprint() {
  printf '%s/%s' "$(checksum_file "$1")" "$(checksum_text "$2")"
}
inventory_fingerprint() {
  checksum_text "$1"
}
write_text_atomic() {
  target="$1"
  value="$2"
  temporary="$target.new.$$"
  printf '%s\n' "$value" > "$temporary" || return 1
  chmod 600 "$temporary" 2>/dev/null || true
  mv -f "$temporary" "$target"
}
copy_file_atomic() {
  source="$1"
  target="$2"
  temporary="$target.new.$$"
  cp "$source" "$temporary" || { rm -f "$temporary"; return 1; }
  chmod 600 "$temporary" 2>/dev/null || true
  mv -f "$temporary" "$target"
}
read_file_text() {
  [ -s "$1" ] && cat "$1" || true
}
current_enabled_ids() {
  if [ -s "$COMMON" ] && [ -d "$EXTENSIONS" ]; then
    build_enabled_extension_ids "$EXTENSIONS" "$DISABLED_FILE"
  fi
}
current_enabled_inventory() {
  if [ -s "$COMMON" ] && [ -d "$EXTENSIONS" ]; then
    build_enabled_extension_inventory "$EXTENSIONS" "$DISABLED_FILE"
  fi
}

CURRENT_ENABLED=
CURRENT_INVENTORY=
NEW_ENABLED_IDS=
CHANGED_ENABLED_IDS=
AFFECTED_EXTENSION_IDS=
CONFIG_PENDING=0
CONFIG_STATE_CHANGED=0

refresh_configuration_state() {
  CURRENT_ENABLED="$(current_enabled_ids)"
  CURRENT_INVENTORY="$(current_enabled_inventory)"
  CURRENT_STATE_FINGERPRINT="$(state_fingerprint "$DISABLED_FILE" "$CURRENT_ENABLED")"
  CURRENT_INVENTORY_FINGERPRINT="$(inventory_fingerprint "$CURRENT_INVENTORY")"

  if [ -s "$LAST_GOOD" ]; then
    LAST_GOOD_ENABLED_TEXT="$(read_file_text "$LAST_GOOD_ENABLED")"
    LAST_GOOD_INVENTORY_TEXT="$(read_file_text "$LAST_GOOD_INVENTORY")"
    LAST_GOOD_STATE_FINGERPRINT="$(state_fingerprint "$LAST_GOOD" "$LAST_GOOD_ENABLED_TEXT")"
    LAST_GOOD_INVENTORY_FINGERPRINT="$(inventory_fingerprint "$LAST_GOOD_INVENTORY_TEXT")"

    if [ "$CURRENT_STATE_FINGERPRINT" = "$LAST_GOOD_STATE_FINGERPRINT" ] &&
       [ "$CURRENT_INVENTORY_FINGERPRINT" = "$LAST_GOOD_INVENTORY_FINGERPRINT" ]; then
      if [ "$CONFIG_PENDING" -eq 1 ]; then
        say "Current configuration and enabled extension files match last-known-good again."
      fi
      CONFIG_PENDING=0
      CONFIG_STATE_CHANGED=0
      NEW_ENABLED_IDS=
      CHANGED_ENABLED_IDS=
      AFFECTED_EXTENSION_IDS=
      rm -f "$PENDING_DISABLED" "$PENDING_ENABLED" "$PENDING_INVENTORY" "$ROLLBACK_DISABLED"
      return 0
    fi

    CONFIG_PENDING=1
    CONFIG_STATE_CHANGED=0
    NEW_ENABLED_IDS=
    CHANGED_ENABLED_IDS=
    if [ "$CURRENT_STATE_FINGERPRINT" != "$LAST_GOOD_STATE_FINGERPRINT" ]; then
      CONFIG_STATE_CHANGED=1
      NEW_ENABLED_IDS="$(build_newly_enabled_ids "$LAST_GOOD_ENABLED_TEXT" "$CURRENT_ENABLED")"
    fi
    if [ "$CURRENT_INVENTORY_FINGERPRINT" != "$LAST_GOOD_INVENTORY_FINGERPRINT" ]; then
      CHANGED_ENABLED_IDS="$(build_changed_enabled_ids "$LAST_GOOD_INVENTORY_TEXT" "$CURRENT_INVENTORY")"
    fi
    AFFECTED_EXTENSION_IDS="$(printf '%s\n%s\n' "$NEW_ENABLED_IDS" "$CHANGED_ENABLED_IDS" |
      awk 'NF && !seen[$0]++' | LC_ALL=C sort)"

    PENDING_CHANGED=0
    if [ ! -s "$PENDING_DISABLED" ] ||
       [ "$(checksum_file "$PENDING_DISABLED")" != "$(checksum_file "$DISABLED_FILE")" ]; then
      copy_file_atomic "$DISABLED_FILE" "$PENDING_DISABLED" 2>/dev/null || true
      PENDING_CHANGED=1
    fi
    CURRENT_INVENTORY_CHECKSUM="$(checksum_text "$CURRENT_INVENTORY")"
    if [ ! -s "$PENDING_INVENTORY" ] ||
       [ "$(checksum_file "$PENDING_INVENTORY")" != "$CURRENT_INVENTORY_CHECKSUM" ]; then
      write_text_atomic "$PENDING_INVENTORY" "$CURRENT_INVENTORY" 2>/dev/null || true
      PENDING_CHANGED=1
    fi
    if [ "$PENDING_CHANGED" -eq 1 ]; then
      write_text_atomic "$PENDING_ENABLED" "$AFFECTED_EXTENSION_IDS" 2>/dev/null || true
      ROLLBACK_JSON="$(build_disabled_json_with_ids "$LAST_GOOD" "$AFFECTED_EXTENSION_IDS")"
      write_text_atomic "$ROLLBACK_DISABLED" "$ROLLBACK_JSON" 2>/dev/null || true
      say "Provisional KPP activation/update detected. Newly enabled: $NEW_ENABLED_IDS. Changed active files: $CHANGED_ENABLED_IDS."
      say "The last-known-good settings remain preserved while the candidate is checked."
    fi
  else
    # A new installation has no known-good baseline yet; it is not a pending
    # activation. Do not disable optional extensions merely because the Kindle
    # has not opened KPPMainApp for the first time.
    CONFIG_PENDING=0
    CONFIG_STATE_CHANGED=0
    NEW_ENABLED_IDS=
    CHANGED_ENABLED_IDS=
    AFFECTED_EXTENSION_IDS=
    if [ "$NO_BASELINE_LOGGED" -eq 0 ]; then
      say "No last-known-good baseline exists yet; it will be recorded after the first healthy KPP session."
      NO_BASELINE_LOGGED=1
    fi
  fi
}

save_last_good() {
  [ -s "$DISABLED_FILE" ] || {
    say "Cannot save last-known-good state: KPP Mods disabled state is missing."
    return 1
  }
  if [ -s "$LAST_GOOD" ]; then
    copy_file_atomic "$LAST_GOOD" "$PREVIOUS_GOOD" || return 1
    [ ! -e "$LAST_GOOD_ENABLED" ] || copy_file_atomic "$LAST_GOOD_ENABLED" "$PREVIOUS_GOOD_ENABLED" || return 1
    [ ! -e "$LAST_GOOD_INVENTORY" ] || copy_file_atomic "$LAST_GOOD_INVENTORY" "$PREVIOUS_GOOD_INVENTORY" || return 1
  fi
  copy_file_atomic "$DISABLED_FILE" "$LAST_GOOD" || return 1
  write_text_atomic "$LAST_GOOD_ENABLED" "$CURRENT_ENABLED" || return 1
  write_text_atomic "$LAST_GOOD_INVENTORY" "$CURRENT_INVENTORY" || return 1
  rm -f "$PENDING_DISABLED" "$PENDING_ENABLED" "$PENDING_INVENTORY" "$ROLLBACK_DISABLED"
  CONFIG_PENDING=0
  CONFIG_STATE_CHANGED=0
  NEW_ENABLED_IDS=
  CHANGED_ENABLED_IDS=
  AFFECTED_EXTENSION_IDS=
  say "Last-known-good state committed after 60 seconds of KPPMainApp LIPC health and stable WebReader status when active."
  return 0
}

upload_report() {
  [ -x "$HELPER" ] || { say "Dropbox helper unavailable; watchdog report remains local."; return 0; }
  command -v setsid >/dev/null 2>&1 || { say "setsid unavailable; watchdog report remains local."; return 0; }
  STAMP="$(date '+%Y%m%d-%H%M%S' 2>/dev/null || echo unknown)"
  SNAPSHOT="$ROOT/KPP-Recovery-Watchdog-$STAMP.txt"
  {
    printf 'KPP recovery watchdog incident\n'
    printf 'reason=%s\n' "$RECOVERY_REASON"
    printf 'time=%s\n' "$(date '+%Y-%m-%dT%H:%M:%S%z' 2>/dev/null || echo unknown)"
    printf 'recovery_action=%s\n' "$RECOVERY_ACTION"
    printf 'newly_enabled_extensions=%s\n' "$NEW_ENABLED_IDS"
    printf 'changed_enabled_extensions=%s\n' "$CHANGED_ENABLED_IDS"
    printf 'affected_extensions=%s\n' "$AFFECTED_EXTENSION_IDS"
    printf 'kppmainapp=%s\n' "$KPP_STATUS"
    printf 'kppmainapp_lipc=%s\n' "$APP_PROBE"
    printf 'webreader=%s\n' "$WEBREADER_STATUS"
    printf 'appmgrd=%s\n' "$(job_status appmgrd)"
    printf 'kppmods=%s\n' "$(job_status kppmods)"
    printf '\nlast_good_disabled_state:\n'
    cat "$LAST_GOOD" 2>/dev/null || true
    printf '\npending_disabled_state:\n'
    cat "$PENDING_DISABLED" 2>/dev/null || true
    printf '\nrollback_disabled_state:\n'
    cat "$ROLLBACK_DISABLED" 2>/dev/null || true
    printf '\nlast_good_enabled_extensions:\n'
    cat "$LAST_GOOD_ENABLED" 2>/dev/null || true
    printf '\nlast_good_enabled_inventory:\n'
    cat "$LAST_GOOD_INVENTORY" 2>/dev/null || true
    printf '\ncurrent_enabled_inventory:\n%s\n' "$CURRENT_INVENTORY"
    printf '\ncurrent_enabled_extensions:\n%s\n' "$CURRENT_ENABLED"
    if [ -x "$SDK_ROOT/usr/bin/kppmod" ]; then
      printf '\nkppmod_health='
      "$SDK_ROOT/usr/bin/kppmod" --request health </dev/null 2>&1 || true
      printf '\nkppmod_extensions='
      "$SDK_ROOT/usr/bin/kppmod" list 2>&1 || true
    fi
    printf '\nwatchdog_log_tail:\n'
    tail -n 120 "$LOG" 2>/dev/null || true
  } > "$SNAPSHOT"
  chmod 600 "$SNAPSHOT" 2>/dev/null || true
  say "Saved detailed local watchdog report $SNAPSHOT."
  setsid /bin/sh -c '
    sleep 2
    "$1" "$2" "$3" "$4" "$5" >/dev/null 2>&1
  ' sh "$HELPER" "$SNAPSHOT" "KPP-Recovery-Watchdog-$STAMP.txt" \
    "$ROOT/watchdog-upload-$STAMP.log" "$ROOT/watchdog-upload-$STAMP.status" \
    </dev/null >/dev/null 2>&1 &
}

trigger_recovery() {
  RECOVERY_REASON="$1"
  [ ! -e "$ROOT/incident-active" ] || return 0
  HAS_LAST_GOOD=0
  [ ! -s "$LAST_GOOD" ] || HAS_LAST_GOOD=1
  RECOVERY_ACTION="$(select_recovery_action "$CONFIG_PENDING" "$HAS_LAST_GOOD" "$AFFECTED_EXTENSION_IDS")"
  if [ "$RECOVERY_ACTION" = --disable-offending ] && [ ! -s "$ROLLBACK_DISABLED" ]; then
    RECOVERY_ACTION=--safe-mode
  fi
  : > "$ROOT/incident-active"
  chmod 600 "$ROOT/incident-active" 2>/dev/null || true
  say "KPP recovery cause: $RECOVERY_REASON; selected $RECOVERY_ACTION."
  say "Extensions associated with the provisional activation/update: $AFFECTED_EXTENSION_IDS."
  show "KPP UI FAILED" "$RECOVERY_REASON" "Automatic recovery"
  upload_report
  if [ -x "$RECOVERY" ] && command -v setsid >/dev/null 2>&1; then
    setsid /bin/sh "$RECOVERY" "$RECOVERY_ACTION" \
      </dev/null >>"$ROOT/recovery-worker.log" 2>&1 &
    say "Started detached KPP recovery worker using $RECOVERY_ACTION."
  else
    say "CRITICAL: KPP Recovery launcher or setsid is unavailable; automatic recovery could not start."
    show "KPP UI FAILED" "Recovery tool missing" "Use USB/SSH"
  fi
}

say "Watchdog started as an Upstart service independent of KPPMainApp and KPP Mods activation."
KPP_NO_PID_SINCE="$(date '+%s' 2>/dev/null || echo 0)"
KPP_LIPC_FAILURE_SINCE=0
LAST_KPP_PID=
KPP_CHANGE_WINDOW=0
KPP_CHANGE_COUNT=0
WEBREADER_NO_PID_SINCE=0
LAST_WEBREADER_PID=
WEBREADER_CHANGE_WINDOW=0
WEBREADER_CHANGE_COUNT=0
HEALTHY_SINCE=0
INCIDENT_SEEN=0
STARTUP_GRACE=45
NO_BASELINE_LOGGED=0
refresh_configuration_state

while :; do
  NOW="$(date '+%s' 2>/dev/null || echo 0)"
  KPP_STATUS="$(kpp_status)"
  KPP_PID="$(job_pid_from_status "$KPP_STATUS")"
  WEBREADER_STATUS="$(job_status webreader)"
  WEBREADER_PID="$(job_pid_from_status "$WEBREADER_STATUS")"
  APP_PROBE="$(/usr/bin/lipc-probe com.lab126.KPPMainApp 2>&1 || :)"
  APP_TAB="$(printf '\t')"

  KPP_UP=0
  case "$KPP_STATUS" in *start/running*) [ -n "$KPP_PID" ] && KPP_UP=1 ;; esac
  KPP_LIPC=0
  case "$APP_PROBE" in *"$APP_TAB"go*) KPP_LIPC=1 ;; esac
  refresh_configuration_state

  if [ -n "$KPP_PID" ]; then
    KPP_NO_PID_SINCE=0
    if [ -n "$LAST_KPP_PID" ] && [ "$KPP_PID" != "$LAST_KPP_PID" ]; then
      if [ "$((NOW - KPP_CHANGE_WINDOW))" -gt 120 ] || [ "$KPP_CHANGE_WINDOW" -eq 0 ]; then
        KPP_CHANGE_WINDOW="$NOW"
        KPP_CHANGE_COUNT=0
      fi
      KPP_CHANGE_COUNT=$((KPP_CHANGE_COUNT + 1))
      say "KPPMainApp PID changed from $LAST_KPP_PID to $KPP_PID; rapid changes=$KPP_CHANGE_COUNT."
      HEALTHY_SINCE=0
      if [ "$KPP_CHANGE_COUNT" -ge 3 ]; then
        trigger_recovery "KPPMainApp restart loop"
        INCIDENT_SEEN=1
      fi
    fi
    LAST_KPP_PID="$KPP_PID"
  else
    [ "$KPP_NO_PID_SINCE" -ne 0 ] || KPP_NO_PID_SINCE="$NOW"
    if [ "$CONFIG_PENDING" -eq 1 ] && [ -s "$LAST_GOOD" ] &&
       [ "$((NOW - KPP_NO_PID_SINCE))" -ge "$STARTUP_GRACE" ]; then
      say "A provisional extension activation left KPPMainApp without a process for at least $STARTUP_GRACE seconds: $KPP_STATUS"
      trigger_recovery "KPPMainApp failed to start after an extension change"
      INCIDENT_SEEN=1
    elif [ "$KPP_STATUS" != *"stop/waiting"* ] &&
         [ "$KPP_STATUS" != *"Unknown job"* ] &&
         [ "$((NOW - KPP_NO_PID_SINCE))" -ge 25 ]; then
      say "KPPMainApp Upstart job reports it should be active but has no process: $KPP_STATUS"
      trigger_recovery "KPPMainApp Upstart process missing"
      INCIDENT_SEEN=1
    fi
  fi

  if [ "$KPP_UP" -eq 1 ] && [ "$KPP_LIPC" -eq 1 ]; then
    KPP_LIPC_FAILURE_SINCE=0
  elif [ "$KPP_UP" -eq 1 ]; then
    [ "$KPP_LIPC_FAILURE_SINCE" -ne 0 ] || KPP_LIPC_FAILURE_SINCE="$NOW"
    if [ "$((NOW - KPP_LIPC_FAILURE_SINCE))" -ge 90 ]; then
      say "KPPMainApp has remained running without LIPC readiness for at least 90 seconds."
      trigger_recovery "KPPMainApp LIPC did not become ready"
      INCIDENT_SEEN=1
    fi
  else
    KPP_LIPC_FAILURE_SINCE=0
  fi

  WEBREADER_OK=1
  case "$WEBREADER_STATUS" in
    *start/running*)
      WEBREADER_OK=0
      if [ -n "$WEBREADER_PID" ]; then
        WEBREADER_NO_PID_SINCE=0
        WEBREADER_OK=1
        if [ -n "$LAST_WEBREADER_PID" ] && [ "$WEBREADER_PID" != "$LAST_WEBREADER_PID" ]; then
          if [ "$((NOW - WEBREADER_CHANGE_WINDOW))" -gt 120 ] || [ "$WEBREADER_CHANGE_WINDOW" -eq 0 ]; then
            WEBREADER_CHANGE_WINDOW="$NOW"
            WEBREADER_CHANGE_COUNT=0
          fi
          WEBREADER_CHANGE_COUNT=$((WEBREADER_CHANGE_COUNT + 1))
          say "WebReader PID changed from $LAST_WEBREADER_PID to $WEBREADER_PID; rapid changes=$WEBREADER_CHANGE_COUNT."
          HEALTHY_SINCE=0
          if [ "$WEBREADER_CHANGE_COUNT" -ge 3 ]; then
            trigger_recovery "WebReader restart loop"
            INCIDENT_SEEN=1
          fi
        fi
        LAST_WEBREADER_PID="$WEBREADER_PID"
      else
        [ "$WEBREADER_NO_PID_SINCE" -ne 0 ] || WEBREADER_NO_PID_SINCE="$NOW"
        if [ "$((NOW - WEBREADER_NO_PID_SINCE))" -ge 25 ]; then
          trigger_recovery "WebReader Upstart job has no process"
          INCIDENT_SEEN=1
        fi
      fi
      ;;
    *stop/waiting*|*"Unknown job"*|*"unknown job"*)
      WEBREADER_OK=1
      WEBREADER_NO_PID_SINCE=0
      LAST_WEBREADER_PID=
      ;;
    *)
      WEBREADER_OK=0
      ;;
  esac

  if [ "$KPP_UP" -eq 1 ] && [ "$KPP_LIPC" -eq 1 ] && [ "$WEBREADER_OK" -eq 1 ]; then
    [ "$HEALTHY_SINCE" -ne 0 ] || HEALTHY_SINCE="$NOW"
    if [ "$((NOW - HEALTHY_SINCE))" -ge 60 ] &&
       { [ "$CONFIG_PENDING" -eq 1 ] || [ ! -s "$LAST_GOOD" ]; }; then
      save_last_good || say "ERROR: Could not persist the last-known-good extension state."
    fi
    if [ "$INCIDENT_SEEN" -eq 1 ] && [ "$((NOW - HEALTHY_SINCE))" -ge 60 ]; then
      say "KPPMainApp and active WebReader remained healthy after automatic recovery."
      show "KPP RECOVERED" "Recovery completed" "No reinstall needed"
      INCIDENT_SEEN=0
      KPP_CHANGE_COUNT=0
      WEBREADER_CHANGE_COUNT=0
      KPP_CHANGE_WINDOW=0
      WEBREADER_CHANGE_WINDOW=0
      rm -f "$ROOT/incident-active"
    fi
  else
    HEALTHY_SINCE=0
  fi

  sleep 3
done
