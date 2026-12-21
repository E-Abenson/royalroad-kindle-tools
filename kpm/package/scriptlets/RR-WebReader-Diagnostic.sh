#!/bin/sh
# Name: Royal Road WebReader Diagnostic
# Passive shell-only observation of Kindle UI/WebReader health with Dropbox upload.
# This script does not load code into a browser process or manage KPP Mods.
set -u
umask 077

DOCS=/mnt/us/documents
SELF="$DOCS/RR-WebReader-Diagnostic.sh"
PROJECT_ROOT=/mnt/us/.royalroadtools
WORK_DIR="$PROJECT_ROOT/webreader-diagnostic"
DROPBOX_HELPER="$PROJECT_ROOT/dropbox-uploader/dropbox-auto-upload.sh"
LOCK=/tmp/rr-webreader-diagnostic.lock
STAMP="$(date '+%Y%m%d-%H%M%S' 2>/dev/null || echo unknown)"

say() {
  printf '%s\n' "$*"
}

redact_log_line() {
  # Log context can contain URLs with private query strings. Keep the URL path,
  # but omit query parameters from this diagnostic report.
  sed 's#?[^[:space:]]*#?[query-redacted]#g'
}

worker_cleanup() {
  if [ -n "${TEMP_REPORT:-}" ] && [ -s "$TEMP_REPORT" ] && [ ! -e "$REPORT" ]; then
    printf '%s\n' "Diagnostic worker exited before normal completion; partial report retained." >> "$TEMP_REPORT"
    mv -f "$TEMP_REPORT" "$REPORT" 2>/dev/null || true
  else
    [ -z "${TEMP_REPORT:-}" ] || rm -f "$TEMP_REPORT"
  fi
  if [ -f "$LOCK/stamp" ] && [ "$(cat "$LOCK/stamp" 2>/dev/null)" = "$STAMP" ]; then
    rm -f "$LOCK/stamp" "$LOCK/launcher.pid"
    rmdir "$LOCK" 2>/dev/null || true
  fi
}
worker_fail() {
  say "ERROR: $*"
  exit 1
}

capture_command() {
  LABEL="$1"
  shift
  if ! command -v "$1" >/dev/null 2>&1; then
    say "COMMAND label=$LABEL result=unavailable"
    return 0
  fi
  OUTPUT="$("$@" 2>&1)"
  RC=$?
  say "COMMAND label=$LABEL exit_code=$RC"
  [ -z "$OUTPUT" ] || printf '%s\n' "$OUTPUT" | head -n 40
  say ""
}

capture_process_snapshot() {
  SAMPLE_LABEL="$1"
  say "PROCESS_SNAPSHOT=$SAMPLE_LABEL"
  FOUND=0

  for PROC in /proc/[0-9]*; do
    [ -d "$PROC" ] || continue
    PID="${PROC##*/}"
    COMM="$(cat "$PROC/comm" 2>/dev/null || :)"
    COMM_LOWER="$(printf '%s' "$COMM" | tr '[:upper:]' '[:lower:]')"
    case "$COMM_LOWER" in
      *appmgrd*|*webreader*|*kppmainapp*|*kindle*home*) ;;
      *) continue ;;
    esac
    FOUND=$((FOUND + 1))
    STAT_REST="$(sed 's/^[0-9][0-9]* (.*) //' "$PROC/stat" 2>/dev/null || :)"
    STATE="$(printf '%s\n' "$STAT_REST" | awk '{print $1}')"
    PPID_VALUE="$(printf '%s\n' "$STAT_REST" | awk '{print $2}')"
    RSS="$(awk '/^VmRSS:/ {print $2 " " $3}' "$PROC/status" 2>/dev/null)"
    THREADS="$(awk '/^Threads:/ {print $2}' "$PROC/status" 2>/dev/null)"
    EXE="$(readlink "$PROC/exe" 2>/dev/null || :)"
    say "PROCESS pid=$PID name=$COMM state=${STATE:-unknown} ppid=${PPID_VALUE:-unknown} rss=${RSS:-unknown} threads=${THREADS:-unknown} exe=${EXE:-unavailable}"

    if [ -r "$PROC/maps" ]; then
      MAPS="$(grep -Ei 'libwebkit|libgtk|libjavascriptcore|libjscore' "$PROC/maps" 2>/dev/null | awk '{print $NF}' | sort -u | head -n 12)"
      if [ -n "$MAPS" ]; then
        say "WEBKIT_LIBRARIES pid=$PID"
        printf '%s\n' "$MAPS"
      else
        say "WEBKIT_LIBRARIES pid=$PID none-found"
      fi
    else
      say "WEBKIT_LIBRARIES pid=$PID maps-unreadable"
    fi
  done

  [ "$FOUND" -gt 0 ] || say "PROCESS_RESULT=no-matching-Kindle-UI-or-WebReader-process-found"
  say "PROCESS_COUNT=$FOUND"
  say ""
}

capture_service_status() {
  JOB="$1"
  if command -v initctl >/dev/null 2>&1; then
    OUTPUT="$(initctl status "$JOB" 2>&1)"
    RC=$?
    say "SERVICE_STATUS job=$JOB exit_code=$RC"
    printf '%s\n' "$OUTPUT" | head -n 20
  else
    say "SERVICE_STATUS job=$JOB unavailable-initctl"
  fi
}

capture_snapshot() {
  LABEL="$1"
  say "============================================================"
  say "SAMPLE=$LABEL"
  say "SAMPLE_TIME=$(date '+%Y-%m-%dT%H:%M:%S%z' 2>/dev/null || echo unknown)"
  capture_service_status appmgrd
  capture_service_status webreader
  say ""
  capture_process_snapshot "$LABEL"
  say "MEMORY"
  if [ -r /proc/meminfo ]; then
    grep -E '^(MemTotal|MemFree|MemAvailable|Buffers|Cached|SwapTotal|SwapFree):' /proc/meminfo 2>/dev/null || :
  else
    say "meminfo-unavailable"
  fi
  say ""
}

capture_recent_logs() {
  FILTER='appmgrd|webreader|WebReader|KPPMainApp|webkit|SIGSEGV|segfault|out of memory|oom-killer|killed process|application error|failed to start|crash|LIPC'
  for LOGFILE in /var/log/messages /var/log/system.log /var/log/kern.log; do
    [ -r "$LOGFILE" ] || continue
    say "RECENT_LOG_MATCHES source=$LOGFILE"
    tail -n 500 "$LOGFILE" 2>/dev/null |
      grep -Eai "$FILTER" 2>/dev/null |
      tail -n 100 |
      redact_log_line
    say ""
  done

  if command -v dmesg >/dev/null 2>&1; then
    say "RECENT_KERNEL_LOG_MATCHES source=dmesg"
    dmesg 2>/dev/null |
      tail -n 500 |
      grep -Eai "$FILTER" 2>/dev/null |
      tail -n 100 |
      redact_log_line
    say ""
  fi
}

run_worker() {
  REPORT="$WORK_DIR/RR-WebReader-Diagnostic-$STAMP.txt"
  TEMP_REPORT="$REPORT.tmp"
  WORKER_LOG="$WORK_DIR/RR-WebReader-Diagnostic-$STAMP-worker.log"
  UPLOAD_LOG="$WORK_DIR/RR-WebReader-Diagnostic-$STAMP-upload.log"
  UPLOAD_STATUS="$WORK_DIR/RR-WebReader-Diagnostic-$STAMP-upload.status"
  REMOTE_NAME="RR-WebReader-Diagnostic-$STAMP.txt"

  [ -d "$LOCK" ] || exit 1
  [ "$(cat "$LOCK/stamp" 2>/dev/null || :)" = "$STAMP" ] || exit 1
  [ "$(id -u 2>/dev/null || echo 1)" = 0 ] || exit 1
  [ ! -L "$WORK_DIR" ] || exit 1
  : > "$WORKER_LOG" || exit 1
  chmod 600 "$WORKER_LOG" 2>/dev/null || true
  : > "$TEMP_REPORT" || exit 1
  chmod 600 "$TEMP_REPORT" 2>/dev/null || true
  trap worker_cleanup EXIT
  trap 'exit 1' HUP INT TERM

  # All diagnostic output is written to a private local report. The launcher
  # stays detached so the user can use WebReader during the observation window.
  exec >>"$TEMP_REPORT" 2>>"$WORKER_LOG"
  exec 3>>"$WORKER_LOG"
  printf '[%s] Standalone WebReader diagnostic started.\n' "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo now)" >&3

  say "ROYAL ROAD WEBREADER DIAGNOSTIC"
  say "Schema: RR-WEBREADER-SHELL-DIAGNOSTIC-V1"
  say "Version: 1.0.0"
  say "Generated: $(date '+%Y-%m-%dT%H:%M:%S%z' 2>/dev/null || echo unknown)"
  say ""
  say "SAFETY AND SCOPE"
  say "- Standalone POSIX shell diagnostic; no native module is loaded into any app."
  say "- Passive only: no application, service, browser, or Kindle process is started, stopped, signalled, or restarted."
  say "- Does not call the KPP Mods CLI, opkg, SDK activation, or KPP runtime tools."
  say "- Does not read browser memory, cookies, page text, browser databases, command lines, or environment variables."
  say "- Does not change extension settings, system settings, bookmarks, or browser history."
  say "- WebKit's live page URL is not available to this shell-only diagnostic; no URL is guessed."
  say "- URL query strings found incidentally in selected system log lines are redacted."
  say ""

  say "DEVICE"
  say "UNAME=$(uname -a 2>/dev/null || echo unavailable)"
  if [ -r /etc/prettyversion.txt ]; then
    sed -n '1,8p' /etc/prettyversion.txt | sed 's/^/FIRMWARE=/'
  else
    say "FIRMWARE=unavailable"
  fi
  say "UPTIME=$(uptime 2>&1 || echo unavailable)"
  say ""
  capture_command disk_space df -h /mnt/us /var
  say ""

  capture_snapshot "immediate"
  for WAIT in 30 60 90 120; do
    sleep 30
    capture_snapshot "elapsed_${WAIT}s"
  done

  say "============================================================"
  say "RECENT SYSTEM AND KERNEL LOGS"
  capture_recent_logs
  say "============================================================"
  say "END OF REPORT"
  say "Finished: $(date '+%Y-%m-%dT%H:%M:%S%z' 2>/dev/null || echo unknown)"
  say "Local report: $REPORT"

  mv -f "$TEMP_REPORT" "$REPORT" || worker_fail "Could not commit the local report."
  TEMP_REPORT=
  chmod 600 "$REPORT" 2>/dev/null || true

  if [ -x "$DROPBOX_HELPER" ]; then
    if "$DROPBOX_HELPER" "$REPORT" "$REMOTE_NAME" > "$UPLOAD_LOG" 2>&1; then
      {
        printf 'upload=success\n'
        printf 'remote_name=%s\n' "$REMOTE_NAME"
        printf 'completed_at=%s\n' "$(date '+%Y-%m-%dT%H:%M:%S%z' 2>/dev/null || echo unknown)"
      } > "$UPLOAD_STATUS"
      chmod 600 "$UPLOAD_STATUS" 2>/dev/null || true
      printf '[%s] Dropbox upload succeeded: %s\n' "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo now)" "$REMOTE_NAME" >&3
    else
      RC=$?
      {
        printf 'upload=failed\n'
        printf 'exit_code=%s\n' "$RC"
        printf 'local_report=%s\n' "$REPORT"
      } > "$UPLOAD_STATUS"
      chmod 600 "$UPLOAD_STATUS" 2>/dev/null || true
      printf '[%s] Dropbox upload failed (exit %s); local report retained.\n' "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo now)" "$RC" >&3
    fi
  else
    {
      printf 'upload=unavailable\n'
      printf 'reason=Dropbox helper not found\n'
      printf 'local_report=%s\n' "$REPORT"
    } > "$UPLOAD_STATUS"
    chmod 600 "$UPLOAD_STATUS" 2>/dev/null || true
  fi
}

if [ "${1:-}" = "--worker" ]; then
  [ "$#" -eq 2 ] || exit 2
  STAMP="$2"
  mkdir -p "$WORK_DIR" || exit 1
  run_worker
  exit 0
fi

[ "$#" -eq 0 ] || {
  say "This launcher takes no arguments."
  exit 2
}
[ "$(id -u 2>/dev/null || echo 1)" = 0 ] || {
  say "ERROR: Run this launcher from the Kindle's root-enabled script menu."
  exit 1
}
[ -d "$DOCS" ] && [ ! -L "$DOCS" ] || {
  say "ERROR: Kindle Documents is not mounted."
  exit 1
}
[ -x "$SELF" ] || {
  say "ERROR: The installed launcher path is missing or not executable: $SELF"
  exit 1
}
command -v setsid >/dev/null 2>&1 || {
  say "ERROR: setsid is unavailable; no diagnostic was started."
  exit 1
}
[ ! -L "$PROJECT_ROOT" ] || {
  say "ERROR: Private project directory is a symbolic link; refusing to write."
  exit 1
}
[ ! -L "$WORK_DIR" ] || {
  say "ERROR: Diagnostic directory is a symbolic link; refusing to write."
  exit 1
}
mkdir -p "$WORK_DIR" || {
  say "ERROR: Could not create the private diagnostic directory."
  exit 1
}
chmod 700 "$WORK_DIR" 2>/dev/null || true
mkdir "$LOCK" 2>/dev/null || {
  say "A WebReader diagnostic is already running. Do not launch a second copy."
  exit 0
}
printf '%s\n' "$STAMP" > "$LOCK/stamp"
setsid /bin/sh -c 'sleep 1; exec /bin/sh "$1" --worker "$2"' sh "$SELF" "$STAMP" \
  </dev/null >/dev/null 2>&1 &
WORKER_PID=$!
printf '%s\n' "$WORKER_PID" > "$LOCK/launcher.pid" 2>/dev/null || true
say "WebReader diagnostic started."
say "Use the Kindle and open Royal Road normally during the next two minutes."
say "It will collect passive snapshots and upload a report to Dropbox automatically."
say "It does not activate KPP Mods, load the probe, or restart any Kindle application."
say "You do not need to leave this script open."
exit 0
