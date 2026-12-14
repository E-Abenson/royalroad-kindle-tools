#!/bin/sh
# Independent monitor for repeated KPPMainApp start/crash cycles.
set -u
ROOT=/mnt/us/.royalroadtools/kppmods-recovery
LOG="$ROOT/watchdog.log"
RECOVERY=/mnt/us/documents/KPP-Recovery.sh
HELPER=/mnt/us/.royalroadtools/dropbox-uploader/dropbox-auto-upload.sh
STATE="$ROOT/watchdog-state"
mkdir -p "$ROOT"
chmod 700 "$ROOT" 2>/dev/null || true
touch "$LOG"
chmod 600 "$LOG" 2>/dev/null || true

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
  /sbin/initctl status kppmainapp 2>&1 || /sbin/initctl status KPPMainApp 2>&1 || true
}
job_pid() {
  STATUS="$(job_status)"
  printf '%s\n' "$STATUS" | sed -n 's/.*process \([0-9][0-9]*\).*/\1/p' | head -n 1
}
upload_report() {
  [ -x "$HELPER" ] || return 0
  command -v setsid >/dev/null 2>&1 || return 0
  STAMP="$(date '+%Y%m%d-%H%M%S' 2>/dev/null || echo unknown)"
  SNAPSHOT="$ROOT/KPP-Recovery-Watchdog-$STAMP.txt"
  {
    printf 'KPP recovery watchdog incident\n'
    printf 'reason=%s\n' "$RECOVERY_REASON"
    printf 'time=%s\n' "$(date '+%Y-%m-%dT%H:%M:%S%z' 2>/dev/null || echo unknown)"
    printf 'kppmainapp=%s\n' "$(job_status)"
    printf 'appmgrd=%s\n' "$(/sbin/initctl status appmgrd 2>&1 || true)"
    printf 'kppmods=%s\n' "$(/sbin/initctl status kppmods 2>&1 || true)"
    if [ -x /mnt/us/.eink-sdk/usr/bin/kppmod ]; then
      printf 'health='
      /mnt/us/.eink-sdk/usr/bin/kppmod --request health </dev/null 2>&1 || true
      printf '\nextensions='
      /mnt/us/.eink-sdk/usr/bin/kppmod list 2>&1 || true
    fi
    printf '\n'
    tail -n 100 "$LOG" 2>/dev/null || true
  } > "$SNAPSHOT"
  chmod 600 "$SNAPSHOT" 2>/dev/null || true
  say "Saved local watchdog report $SNAPSHOT."
  setsid /bin/sh -c '
    sleep 2
    "$1" "$2" "$3" "$4" "$5" >/dev/null 2>&1
  ' sh "$HELPER" "$SNAPSHOT" "KPP-Recovery-Watchdog-$STAMP.txt" \
    "$ROOT/watchdog-upload-$STAMP.log" "$ROOT/watchdog-upload-$STAMP.status" \
    </dev/null >/dev/null 2>&1 &
}
trigger_recovery() {
  RECOVERY_REASON="${1:-Repeated KPPMainApp startup failure}"
  [ ! -e "$ROOT/incident-active" ] || return 0
  : > "$ROOT/incident-active"
  : > "$ROOT/safe-mode-active"
  chmod 600 "$ROOT/incident-active" "$ROOT/safe-mode-active" 2>/dev/null || true
  cp "$ROOT/last-good-disabled.json" "$ROOT/pre-recovery-last-good-disabled.json" 2>/dev/null || true
  say "KPP recovery cause: $RECOVERY_REASON; requesting automatic safe mode."
  show "KPP UI FAILED" "$RECOVERY_REASON" "Safe mode starting"
  upload_report
  if [ -x "$RECOVERY" ] && command -v setsid >/dev/null 2>&1; then
    setsid /bin/sh "$RECOVERY" --safe-mode \
      </dev/null >>"$ROOT/recovery-worker.log" 2>&1 &
    say "Started detached KPP safe-mode recovery worker."
  else
    say "CRITICAL: KPP Recovery launcher or setsid is unavailable; automatic safe mode could not start."
    show "KPP UI FAILED" "Recovery tool missing" "Use USB/SSH"
  fi
}

say "Watchdog started; it monitors Upstart state/PID only."
LAST_PID=
WINDOW_START=0
CHANGE_COUNT=0
NO_PID_START=0
STABLE_START=0
UI_FAILURE_START=0
INCIDENT_SEEN=0

while :; do
  NOW="$(date '+%s' 2>/dev/null || echo 0)"
  PID="$(job_pid)"
  STATUS="$(job_status)"

  if [ -n "$PID" ]; then
    NO_PID_START=0
    if [ -z "$LAST_PID" ]; then
      LAST_PID="$PID"
      STABLE_START="$NOW"
      UI_FAILURE_START=0
      say "Observed initial KPPMainApp PID $PID."
    elif [ "$PID" != "$LAST_PID" ]; then
      if [ "$((NOW - WINDOW_START))" -gt 120 ] || [ "$WINDOW_START" -eq 0 ]; then
        WINDOW_START="$NOW"
        CHANGE_COUNT=0
      fi
      CHANGE_COUNT=$((CHANGE_COUNT + 1))
      say "KPPMainApp PID changed from $LAST_PID to $PID; rapid changes=$CHANGE_COUNT."
      LAST_PID="$PID"
      STABLE_START="$NOW"
      UI_FAILURE_START=0
      if [ "$CHANGE_COUNT" -ge 3 ]; then
        trigger_recovery "KPPMainApp restarted repeatedly"
        INCIDENT_SEEN=1
      fi
    else
      APP_PROBE="$(/usr/bin/lipc-probe com.lab126.KPPMainApp 2>&1 || :)"
      APP_TAB="$(printf '\t')"
      case "$APP_PROBE" in
        *"$APP_TAB"go*) UI_FAILURE_START=0 ;;
        *)
          [ "$UI_FAILURE_START" -ne 0 ] || UI_FAILURE_START="$NOW"
          if [ "$((NOW - UI_FAILURE_START))" -ge 90 ]; then
            say "KPPMainApp has remained running without LIPC readiness for at least 90 seconds."
            trigger_recovery "KPPMainApp LIPC did not become ready"
            INCIDENT_SEEN=1
          fi
          ;;
      esac
      if [ "$((NOW - STABLE_START))" -ge 120 ]; then
        # Do not overwrite the known-good settings with the all-disabled safe
        # configuration after an automatic recovery.
        if [ ! -e "$ROOT/safe-mode-active" ] &&
           [ -s /mnt/us/.eink-sdk/var/lib/kppmods/disabled.json ] &&
           [ ! -L /mnt/us/.eink-sdk/var/lib/kppmods/disabled.json ]; then
          cp /mnt/us/.eink-sdk/var/lib/kppmods/disabled.json "$ROOT/last-good-disabled.json.new" 2>/dev/null &&
            chmod 600 "$ROOT/last-good-disabled.json.new" 2>/dev/null &&
            mv -f "$ROOT/last-good-disabled.json.new" "$ROOT/last-good-disabled.json" 2>/dev/null || true
        fi
        if [ "$INCIDENT_SEEN" -eq 1 ]; then
          say "KPPMainApp remained stable after safe-mode recovery."
          show "KPP RECOVERED" "Safe mode active" "No reinstall needed"
          INCIDENT_SEEN=0
          CHANGE_COUNT=0
          WINDOW_START=0
          rm -f "$ROOT/incident-active"
        fi
      fi
    fi
  else
    if [ -n "$LAST_PID" ]; then
      [ "$NO_PID_START" -ne 0 ] || NO_PID_START="$NOW"
      if [ "$((NOW - NO_PID_START))" -ge 25 ]; then
        say "KPPMainApp has no running Upstart process for at least 25 seconds: $STATUS"
        trigger_recovery "KPPMainApp process stopped"
        INCIDENT_SEEN=1
      fi
    fi
  fi

  if [ -e "$ROOT/incident-active" ]; then
    if [ "$INCIDENT_SEEN" -eq 1 ]; then
      show "KPP UI RECOVERING" "Safe mode requested" "Report saved locally"
    else
      show "KPP RECOVERED" "Optional extensions" "remain disabled"
    fi
  fi
  sleep 3
done
