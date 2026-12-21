#!/bin/sh
# Name: KPP State and Recovery Diagnostic
# Read-only snapshot of KPP Mods package registration, SDK/runtime core files,
# Upstart jobs, browser processes and the independent recovery watchdog.
# Saves a private report and uploads it to Dropbox. Never repairs or restarts.
set -u
umask 077

DOCS=/mnt/us/documents
SELF="$DOCS/KPP-State-Recovery-Diagnostic.sh"
PROJECT_ROOT=/mnt/us/.royalroadtools
RECOVERY_ROOT="$PROJECT_ROOT/kppmods-recovery"
WORK_DIR="$RECOVERY_ROOT/state-diagnostic"
DROPBOX_HELPER="$PROJECT_ROOT/dropbox-uploader/dropbox-auto-upload.sh"
SDK_ROOT=/mnt/us/.eink-sdk
SDK_ENV="$SDK_ROOT/control/env"
SDK_ACTIVATE="$SDK_ROOT/control/activate"
SDK_RUN="$SDK_ROOT/control/run"
SDK_START=/var/run/eink-sdk/usr/bin/kppmods-start
OPKG="$SDK_ROOT/usr/bin/opkg"
KPPMOD="$SDK_ROOT/usr/bin/kppmod"
RUNTIME_CURRENT=/var/local/kppmods/current
RUNTIME_STATE=/var/local/kppmods/state
RUNTIME_UPSTART=/var/run/kppmods-upstart
ACTIVE_UPSTART=/var/run/kppmods-upstart
SOURCE_EXT="$SDK_ROOT/usr/lib/kppmods/extensions/royalroad-webview-probe"
RUNTIME_EXT="$RUNTIME_CURRENT/lib/kppmods/extensions/royalroad-webview-probe"
STATUS_DIR=/var/run/kppmods/native
STAMP="$(date '+%Y%m%d-%H%M%S' 2>/dev/null || echo unknown)"
REPORT="$WORK_DIR/KPP-State-Recovery-Diagnostic-$STAMP.txt"
TEMP="$REPORT.tmp"
UPLOAD_LOG="$WORK_DIR/KPP-State-Recovery-Diagnostic-$STAMP-upload.log"
UPLOAD_STATUS="$WORK_DIR/KPP-State-Recovery-Diagnostic-$STAMP-upload.status"
REMOTE_NAME="KPP-State-Recovery-Diagnostic-$STAMP.txt"
COMPLETE_MARKER="$RECOVERY_ROOT/state-diagnostic-complete"
LOCK=/tmp/kpp-state-recovery-diagnostic.lock
TIMEOUT_BIN="$(command -v timeout 2>/dev/null || :)"
LOCK_OWNED=0
TARGET_PIDS=""

say() {
  printf '%s\n' "$*" >> "$TEMP"
}

progress() {
  printf '%s\n' "$1"
}

cleanup() {
  rm -f "$TEMP"
  if [ "$LOCK_OWNED" -eq 1 ]; then rmdir "$LOCK" 2>/dev/null || true; fi
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM

if [ "$(id -u 2>/dev/null || echo 1)" != 0 ]; then
  echo "ERROR: Run this diagnostic from the KPM launcher with root privileges." >&2
  exit 1
fi
[ ! -L "$PROJECT_ROOT" ] && [ ! -L "$RECOVERY_ROOT" ] || {
  echo "ERROR: Refusing to use a symbolic-link Royal Road Tools recovery directory." >&2
  exit 1
}
[ ! -L "$WORK_DIR" ] || {
  echo "ERROR: Refusing to use a symbolic-link diagnostic directory." >&2
  exit 1
}
mkdir -p "$WORK_DIR" || {
  echo "ERROR: Could not create the private diagnostic directory." >&2
  exit 1
}
chmod 700 "$WORK_DIR" 2>/dev/null || true
mkdir "$LOCK" 2>/dev/null || {
  echo "The KPP state diagnostic is already running."
  exit 1
}
LOCK_OWNED=1
: > "$TEMP" || {
  echo "ERROR: Could not create the diagnostic report." >&2
  exit 1
}
chmod 600 "$TEMP" 2>/dev/null || true

run_capture() {
  LABEL="$1"
  shift
  if [ -z "$TIMEOUT_BIN" ]; then
    say "COMMAND label=$LABEL skipped=timeout-utility-unavailable"
    return 0
  fi
  OUTPUT="$("$TIMEOUT_BIN" 8 "$@" 2>&1)"
  RC=$?
  say "COMMAND label=$LABEL exit_code=$RC"
  if [ -n "$OUTPUT" ]; then
    printf '%s\n' "$OUTPUT" | head -c 8192 >> "$TEMP"
    printf '\n' >> "$TEMP"
  fi
}
show_path() {
  LABEL="$1"
  PATH_VALUE="$2"
  if [ -L "$PATH_VALUE" ]; then
    say "PATH label=$LABEL state=symlink target=$(readlink "$PATH_VALUE" 2>/dev/null || echo unavailable)"
    ls -ld "$PATH_VALUE" 2>/dev/null | sed 's/^/  /' >> "$TEMP"
  elif [ -e "$PATH_VALUE" ]; then
    say "PATH label=$LABEL state=present"
    ls -ld "$PATH_VALUE" 2>/dev/null | sed 's/^/  /' >> "$TEMP"
  else
    say "PATH label=$LABEL state=missing path=$PATH_VALUE"
  fi
}
capture_text_file() {
  LABEL="$1"
  PATH_VALUE="$2"
  LIMIT="${3:-120}"
  say "FILE_BEGIN label=$LABEL path=$PATH_VALUE"
  if [ -f "$PATH_VALUE" ] && [ -r "$PATH_VALUE" ] && [ ! -L "$PATH_VALUE" ]; then
    sed -n "1,${LIMIT}p" "$PATH_VALUE" 2>/dev/null >> "$TEMP"
  else
    say "FILE unavailable-or-not-regular"
  fi
  say "FILE_END label=$LABEL"
}
capture_log_tail() {
  LABEL="$1"
  PATH_VALUE="$2"
  LIMIT="${3:-120}"
  say "LOG_BEGIN label=$LABEL path=$PATH_VALUE"
  if [ -f "$PATH_VALUE" ] && [ -r "$PATH_VALUE" ] && [ ! -L "$PATH_VALUE" ]; then
    tail -n "$LIMIT" "$PATH_VALUE" 2>/dev/null | tail -c 16000 >> "$TEMP"
    printf '\n' >> "$TEMP"
  else
    say "LOG unavailable-or-not-regular"
  fi
  say "LOG_END label=$LABEL"
}
capture_job_status() {
  JOB="$1"
  if [ -x /sbin/initctl ]; then
    run_capture "upstart_$JOB" /sbin/initctl status "$JOB"
  else
    say "COMMAND label=upstart_$JOB skipped=initctl-missing"
  fi
}

say "KPP STATE AND RECOVERY DIAGNOSTIC"
say "Diagnostic schema: KPP-STATE-RECOVERY-DIAGNOSTIC-V1"
say "Generated local: $(date '+%Y-%m-%dT%H:%M:%S%z' 2>/dev/null || echo unknown)"
say "Generated UTC: $(date -u '+%Y-%m-%dT%H:%M:%SZ' 2>/dev/null || echo unknown)"
say ""
say "SAFETY"
say "- Read-only snapshot. It does not enable/disable extensions or write disabled.json."
say "- It does not run opkg install/remove, kppmod enable/disable/reload/apply/reconcile, or --prepare-runtime."
say "- It does not run SDK activation/startup helpers, Upstart start/stop/restart/reload, or reboot."
say "- It does not change the KPP Mods package, SDK source store, runtime cache, watchdog, or Kindle settings."
say "- It writes only this report and Dropbox upload bookkeeping under the private Royal Road Tools directory."
say "- It does not read process memory, command lines, environment variables, cookies, browser databases or page text."
say "- Native probe URI and sample fields are redacted from status logs."
say "- Broker and service queries are bounded by an 8-second timeout when timeout is available."
say ""

progress "Checking KPP Mods package registration"
say "1. DEVICE AND PACKAGE MANAGER"
say "UNAME $(uname -srm 2>/dev/null || echo unavailable)"
if [ -r /etc/prettyversion.txt ]; then
  while IFS= read -r LINE; do say "FIRMWARE $LINE"; done < /etc/prettyversion.txt
else
  say "FIRMWARE unavailable"
fi
show_path sdk_root "$SDK_ROOT"
show_path sdk_opkg "$OPKG"
show_path sdk_kppmod "$KPPMOD"
show_path sdk_env "$SDK_ENV"
show_path sdk_activate "$SDK_ACTIVATE"
show_path sdk_run "$SDK_RUN"
show_path sdk_start "$SDK_START"
if [ -s "$SDK_ENV" ]; then
  . "$SDK_ENV" 2>/dev/null || say "SDK_ENV source_result=failed"
fi
if [ -x "$OPKG" ]; then
  run_capture opkg_version "$OPKG" --version
  run_capture opkg_status_kppmods "$OPKG" status kppmods
  run_capture opkg_status_toolchain "$OPKG" status toolchain-libstdcpp
else
  say "OPKG_RESULT=missing"
fi
capture_text_file kppmods_setup_complete "$DOCS/.royalroadtools/kppmods-setup-complete" 40
capture_text_file tools_package_version "$DOCS/.RoyalRoadTools-installed-version.txt" 40
show_path kppmods_manual_launcher "$DOCS/kppmods.sh"
show_path kpp_recovery_launcher "$DOCS/KPP-Recovery.sh"
show_path kpp_setup_launcher "$DOCS/Install-KPP-Mods.sh"
capture_text_file sdk_ready_marker "$DOCS/.royalroadtools/eink-sdk-ready" 40
capture_log_tail kppmods_setup_log "$DOCS/.royalroadtools/kppmods-setup.log" 100
say ""

progress "Checking core files and backup"
say "2. KPP MODS CORE FILES"
show_path kppmod_binary "$SDK_ROOT/usr/bin/kppmod"
show_path kppmods_start_source "$SDK_ROOT/usr/bin/kppmods-start"
show_path kppmods_library_root "$SDK_ROOT/usr/lib/kppmods"
show_path kppmods_share_root "$SDK_ROOT/usr/share/kppmods"
show_path opkg_status_database "$SDK_ROOT/var/lib/opkg/status"
show_path source_disabled_json "$SDK_ROOT/var/lib/kppmods/disabled.json"
show_path runtime_disabled_json "$RUNTIME_STATE/disabled.json"
capture_text_file source_disabled_json "$SDK_ROOT/var/lib/kppmods/disabled.json" 40
capture_text_file runtime_disabled_json "$RUNTIME_STATE/disabled.json" 40
if [ -x "$KPPMOD" ]; then
  run_capture kppmod_health "$KPPMOD" --request health
  run_capture kppmod_list "$KPPMOD" list
  run_capture kppmod_status "$KPPMOD" status
else
  say "BROKER_RESULT=kppmod-cli-missing"
fi
BACKUP="$RECOVERY_ROOT/kppmods-core-backup.tar.gz"
show_path private_core_backup "$BACKUP"
if [ -s "$BACKUP" ] && command -v tar >/dev/null 2>&1; then
  say "CORE_BACKUP_ARCHIVE_BEGIN"
  tar -tzf "$BACKUP" 2>&1 | head -n 80 >> "$TEMP"
  say "CORE_BACKUP_ARCHIVE_END"
  if command -v sha256sum >/dev/null 2>&1; then
    say "CORE_BACKUP_SHA256 $(sha256sum "$BACKUP" 2>/dev/null || :)"
  fi
else
  say "CORE_BACKUP_ARCHIVE unavailable"
fi
say ""

progress "Checking KPP services and processes"
say "3. UPSTART JOB STATUS"
capture_job_status kppmods
capture_job_status kppmainapp
capture_job_status KPPMainApp
capture_job_status webreader
capture_job_status appmgrd
capture_job_status royalroad-kppmods-recovery
capture_job_status eink-sdk
show_path kppmods_upstart_overlay "$ACTIVE_UPSTART"
show_path recovery_upstart_source "$SDK_ROOT/usr/share/kppmods/upstart/royalroad-kppmods-recovery.conf"
show_path recovery_upstart_private "$RECOVERY_ROOT/royalroad-kppmods-recovery.conf"
show_path recovery_upstart_runtime "$RUNTIME_CURRENT/share/kppmods/upstart/royalroad-kppmods-recovery.conf"
say ""
say "4. CURRENT KPP PROCESSES"
PROC_COUNT=0
for COMM_FILE in /proc/[0-9]*/comm; do
  [ -r "$COMM_FILE" ] || continue
  PID="$(printf '%s' "$COMM_FILE" | sed 's#^/proc/##; s#/comm$##')"
  COMM="$(sed -n '1p' "$COMM_FILE" 2>/dev/null | tr -d '\r')"
  LOWER_COMM="$(printf '%s' "$COMM" | tr '[:upper:]' '[:lower:]')"
  case "$LOWER_COMM" in
    *kppmainapp*|*webreader*|*kppmods*) ;;
    *) continue ;;
  esac
  PROC_COUNT=$((PROC_COUNT + 1))
  TARGET_PIDS="$TARGET_PIDS $PID"
  say "PROCESS name=$COMM pid=$PID exe=$(readlink "/proc/$PID/exe" 2>/dev/null || echo unavailable)"
  if [ -r "/proc/$PID/stat" ]; then
    say "PROCESS_START_TICKS pid=$PID value=$(awk '{print $22}' "/proc/$PID/stat" 2>/dev/null)"
  fi
  if [ -r "/proc/$PID/maps" ]; then
    awk 'tolower($0) ~ /(libkppmods|libwebkit|libgtk|libkppmods-rr-webview-probe)/ {print}' "/proc/$PID/maps" 2>/dev/null |
      head -n 40 | while IFS= read -r LINE; do say "PROCESS_MAP pid=$PID $LINE"; done
  fi
done
say "CURRENT_KPP_PROCESS_COUNT=$PROC_COUNT"
say ""

progress "Checking runtime cache and extension state"
say "5. SDK SOURCE STORE AND ACTIVE RUNTIME"
show_path runtime_current "$RUNTIME_CURRENT"
if [ -L "$RUNTIME_CURRENT" ]; then
  say "RUNTIME_CURRENT_TARGET=$(readlink "$RUNTIME_CURRENT" 2>/dev/null || echo unavailable)"
fi
show_path runtime_kppmods_root "$RUNTIME_CURRENT/lib/kppmods"
show_path runtime_extensions_root "$RUNTIME_CURRENT/lib/kppmods/extensions"
show_path probe_source_extension "$SOURCE_EXT"
show_path probe_runtime_extension "$RUNTIME_EXT"
show_path runtime_files_manifest "$RUNTIME_CURRENT/files"
for EXT in "$SOURCE_EXT" "$RUNTIME_EXT"; do
  if [ -s "$EXT/manifest.json" ]; then
    say "EXTENSION_MANIFEST_BEGIN path=$EXT/manifest.json"
    grep -E '"(id|version|title)"[[:space:]]*:' "$EXT/manifest.json" | head -n 12 >> "$TEMP"
    say "EXTENSION_MANIFEST_END"
  else
    say "EXTENSION_MANIFEST missing path=$EXT/manifest.json"
  fi
  if [ -s "$EXT/lib/libkppmods-rr-webview-probe.so" ]; then
    if command -v sha256sum >/dev/null 2>&1; then
      say "EXTENSION_MODULE_SHA256 path=$EXT/lib/libkppmods-rr-webview-probe.so value=$(sha256sum "$EXT/lib/libkppmods-rr-webview-probe.so" 2>/dev/null | awk '{print $1}')"
    fi
    if command -v strings >/dev/null 2>&1; then
      strings "$EXT/lib/libkppmods-rr-webview-probe.so" 2>/dev/null |
        grep -E 'RRWVPROBE v[0-9]+' | sort -u | head -n 8 |
        while IFS= read -r MARKER; do say "EXTENSION_BUILD_MARKER path=$EXT $MARKER"; done
    fi
  fi
done
say ""

progress "Checking recovery watchdog records"
say "6. RECOVERY SUPERVISOR STATE"
for PATH_VALUE in \
  "$RECOVERY_ROOT/watchdog.sh" \
  "$RECOVERY_ROOT/common.sh" \
  "$RECOVERY_ROOT/royalroad-kppmods-recovery.conf" \
  "$RECOVERY_ROOT/last-good-disabled.json" \
  "$RECOVERY_ROOT/last-good-enabled-extensions.txt" \
  "$RECOVERY_ROOT/last-good-enabled-inventory.txt" \
  "$RECOVERY_ROOT/previous-good-disabled.json" \
  "$RECOVERY_ROOT/pending-disabled.json" \
  "$RECOVERY_ROOT/pending-enabled-extensions.txt" \
  "$RECOVERY_ROOT/pending-inventory.txt" \
  "$RECOVERY_ROOT/rollback-disabled.json" \
  "$RECOVERY_ROOT/incident-active" \
  "$RECOVERY_ROOT/safe-mode-active"; do
  show_path "recovery_state_$(basename "$PATH_VALUE")" "$PATH_VALUE"
done
capture_text_file last_good_disabled "$RECOVERY_ROOT/last-good-disabled.json" 20
capture_text_file last_good_enabled_extensions "$RECOVERY_ROOT/last-good-enabled-extensions.txt" 100
capture_text_file last_good_enabled_inventory "$RECOVERY_ROOT/last-good-enabled-inventory.txt" 120
capture_text_file previous_good_enabled_extensions "$RECOVERY_ROOT/previous-good-enabled-extensions.txt" 100
capture_text_file previous_good_enabled_inventory "$RECOVERY_ROOT/previous-good-inventory.txt" 120
capture_text_file previous_good_disabled "$RECOVERY_ROOT/previous-good-disabled.json" 20
capture_text_file pending_disabled "$RECOVERY_ROOT/pending-disabled.json" 20
capture_text_file pending_enabled "$RECOVERY_ROOT/pending-enabled-extensions.txt" 80
capture_text_file pending_inventory "$RECOVERY_ROOT/pending-inventory.txt" 120
capture_text_file rollback_disabled "$RECOVERY_ROOT/rollback-disabled.json" 20
capture_log_tail watchdog_log "$RECOVERY_ROOT/watchdog.log" 180
capture_log_tail recovery_log "$RECOVERY_ROOT/recovery.log" 180
capture_log_tail recovery_worker_log "$RECOVERY_ROOT/recovery-worker.log" 180
for SNAPSHOT in "$RECOVERY_ROOT"/KPP-Recovery-Watchdog-*.txt; do
  [ -f "$SNAPSHOT" ] && [ ! -L "$SNAPSHOT" ] || continue
  capture_log_tail "watchdog_snapshot_$(basename "$SNAPSHOT")" "$SNAPSHOT" 160
done
for UPLOAD_STATE in "$RECOVERY_ROOT"/watchdog-upload-*.status "$RECOVERY_ROOT"/upload-*.status; do
  [ -f "$UPLOAD_STATE" ] && [ ! -L "$UPLOAD_STATE" ] || continue
  capture_text_file "recovery_upload_$(basename "$UPLOAD_STATE")" "$UPLOAD_STATE" 20
done
say ""

progress "Checking recent crash records"
say "7. RECENT KPP CRASH/STARTUP LOG EVIDENCE"
for LOG_FILE in /var/log/messages /var/log/syslog /var/log/kern.log /var/log/dmesg; do
  if [ -f "$LOG_FILE" ] && [ -r "$LOG_FILE" ] && [ ! -L "$LOG_FILE" ]; then
    say "SYSTEM_LOG_BEGIN path=$LOG_FILE"
    tail -n 800 "$LOG_FILE" 2>/dev/null |
      grep -Ei 'kppmainapp|webreader|kppmods|royalroad-kppmods-recovery|segfault|SIGSEGV|out of memory|oom-killer|killed process' |
      tail -n 100 >> "$TEMP" || true
    say "SYSTEM_LOG_END path=$LOG_FILE"
  fi
done
if command -v dmesg >/dev/null 2>&1 && [ -n "$TIMEOUT_BIN" ]; then
  DMESG_OUTPUT="$("$TIMEOUT_BIN" 5 dmesg 2>&1 | grep -Ei 'kppmainapp|webreader|kppmods|segfault|SIGSEGV|out of memory|oom-killer|killed process' | tail -n 100 || :)"
  if [ -n "$DMESG_OUTPUT" ]; then
    say "DMESG_RELEVANT_BEGIN"
    printf '%s\n' "$DMESG_OUTPUT" >> "$TEMP"
    say "DMESG_RELEVANT_END"
  else
    say "DMESG_RELEVANT none-or-unavailable"
  fi
fi
say ""

progress "Preparing the Dropbox report"
say "8. NATIVE PROBE STATUS (URI AND SAMPLE VALUES REDACTED)"
STATUS_FOUND=0
for PID in $TARGET_PIDS; do
  for STATUS in "$STATUS_DIR"/*-"$PID".status "$STATUS_DIR"/*_"$PID".status; do
    [ -r "$STATUS" ] || continue
    STATUS_FOUND=1
    say "NATIVE_STATUS_FILE pid=$PID name=$(basename "$STATUS")"
    tail -n 160 "$STATUS" 2>/dev/null | awk '
      /RRWVPROBE/ {
        line = $0
        sub(/ uri=.*/, " uri=[redacted]", line)
        sub(/ sample=.*/, " sample=[redacted]", line)
        print line
      }
    ' | tail -n 80 | while IFS= read -r LINE; do say "NATIVE_PROBE_RECORD pid=$PID $LINE"; done
  done
done
[ "$STATUS_FOUND" -eq 1 ] || say "NATIVE_PROBE_RECORD none-for-current-processes"
say ""
say "9. DIAGNOSTIC CONCLUSION GUIDANCE"
say "- OPKG status identifies whether the kppmods package registration is present; SDK file presence alone does not prove package registration."
say "- If opkg says installed but the KPP Mods CLI/core files are missing, the core backup and setup logs show whether local recovery material exists."
say "- If opkg says not installed but the backup exists, restoring core files alone will not recreate the package-manager registration."
say "- Watchdog incident, pending rollback and safe-mode markers show whether automatic recovery ran."
say "- Upstart job states distinguish a stopped KPP service from missing SDK package files."
say "- This report does not attempt any repair. Do not enable the Royal Road probe or force a KPP restart based only on this report."
say ""
say "END OF DIAGNOSTIC"
say "Local report: $REPORT"
say "No KPP Mods configuration, package, runtime cache, process, or browser state was changed."

if ! mv -f "$TEMP" "$REPORT"; then
  echo "ERROR: Could not commit the private diagnostic report." >&2
  exit 1
fi
chmod 600 "$REPORT" 2>/dev/null || true
progress "Report saved; uploading to Dropbox"

if [ -x "$DROPBOX_HELPER" ] && command -v setsid >/dev/null 2>&1; then
  setsid /bin/sh -c '
    sleep 2
    if "$1" "$2" "$3" > "$4" 2>&1; then
      printf "upload=success\ncompleted_at=%s\n" "$(date "+%Y-%m-%dT%H:%M:%S%z" 2>/dev/null || echo unknown)" > "$5.tmp"
      mv -f "$5.tmp" "$5"
      printf "completed_at=%s\nremote_name=%s\n" "$(date "+%Y-%m-%dT%H:%M:%S%z" 2>/dev/null || echo unknown)" "$3" > "$6.tmp"
      mv -f "$6.tmp" "$6"
      [ ! -f "$7" ] || [ -L "$7" ] || rm -f "$7"
    else
      RC=$?
      printf "upload=failed\nexit_code=%s\n" "$RC" > "$5.tmp"
      mv -f "$5.tmp" "$5"
    fi
  ' sh "$DROPBOX_HELPER" "$REPORT" "$REMOTE_NAME" "$UPLOAD_LOG" "$UPLOAD_STATUS" "$COMPLETE_MARKER" "$SELF" \
    </dev/null >/dev/null 2>&1 &
  echo "Dropbox upload queued for /Kindle tests/$REMOTE_NAME."
  echo "This launcher will remove itself only after Dropbox confirms the upload."
  progress "Dropbox upload queued"
  exit 0
fi

if [ -x "$DROPBOX_HELPER" ]; then
  echo "setsid is unavailable; uploading synchronously."
  if "$DROPBOX_HELPER" "$REPORT" "$REMOTE_NAME" > "$UPLOAD_LOG" 2>&1; then
    printf "upload=success\nremote_name=%s\n" "$REMOTE_NAME" > "$UPLOAD_STATUS"
    printf "completed_at=%s\nremote_name=%s\n" "$(date '+%Y-%m-%dT%H:%M:%S%z' 2>/dev/null || echo unknown)" "$REMOTE_NAME" > "$COMPLETE_MARKER"
    [ ! -f "$SELF" ] || [ -L "$SELF" ] || rm -f "$SELF"
    echo "Dropbox upload succeeded; the one-time launcher was retired."
    exit 0
  else
    RC=$?
    printf "upload=failed\nexit_code=%s\n" "$RC" > "$UPLOAD_STATUS"
    echo "Dropbox upload failed. Report remains saved privately at $REPORT."
    exit 1
  fi
fi

echo "WARNING: Dropbox uploader unavailable. Report saved privately at $REPORT."
echo "The launcher remains available; no KPP Mods changes were made."
exit 0
