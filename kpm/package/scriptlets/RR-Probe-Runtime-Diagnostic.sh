#!/bin/sh
# Name: Royal Road Probe Runtime Diagnostic
# Read-only comparison of the staged extension, immutable runtime cache and
# currently mapped native module. Saves privately, then uploads to Dropbox.
set -u
umask 077

DOCS=/mnt/us/documents
SELF="$DOCS/RR-Probe-Runtime-Diagnostic.sh"
PROJECT_ROOT=/mnt/us/.royalroadtools
PROBE_ROOT="$PROJECT_ROOT/kppmods"
WORK_DIR="$PROBE_ROOT/runtime-diagnostic"
DROPBOX_HELPER=/mnt/us/.royalroadtools/dropbox-uploader/dropbox-auto-upload.sh
SDK_ROOT=/mnt/us/.eink-sdk
SDK_ENV="$SDK_ROOT/control/env"
SOURCE_EXT="$SDK_ROOT/usr/lib/kppmods/extensions/royalroad-webview-probe"
RUNTIME_CURRENT=/var/local/kppmods/current
RUNTIME_EXT="$RUNTIME_CURRENT/lib/kppmods/extensions/royalroad-webview-probe"
RUNTIME_FILES="$RUNTIME_CURRENT/files"
SOURCE_DISABLED="$SDK_ROOT/var/lib/kppmods/disabled.json"
RUNTIME_DISABLED=/var/local/kppmods/state/disabled.json
INSTALL_MARKER="$PROBE_ROOT/rr-webview-probe-installed"
PAYLOAD="$PROBE_ROOT/rr-webview-probe-payload.tar.gz"
NATIVE_STATUS_DIR=/var/run/kppmods/native
COMPLETE_MARKER="$PROBE_ROOT/rr-probe-runtime-diagnostic-complete"
LOCK=/tmp/rr-probe-runtime-diagnostic.lock
STAMP="$(date '+%Y%m%d-%H%M%S' 2>/dev/null || echo unknown)"
REPORT="$WORK_DIR/RR-Probe-Runtime-Diagnostic-$STAMP.txt"
TEMP="$REPORT.tmp"
UPLOAD_LOG="$WORK_DIR/RR-Probe-Runtime-Diagnostic-$STAMP-upload.log"
UPLOAD_STATUS="$WORK_DIR/RR-Probe-Runtime-Diagnostic-$STAMP-upload.status"
REMOTE_NAME="RR-Probe-Runtime-Diagnostic-$STAMP.txt"
SOURCE_VERSION=missing
RUNTIME_VERSION=missing
SOURCE_HASH=missing
RUNTIME_HASH=missing
TARGET_PIDS=""
LOCK_OWNED=0
TIMEOUT_BIN="$(command -v timeout 2>/dev/null || :)"

say() {
  printf '%s\n' "$*" >> "$TEMP"
}

progress() {
  MESSAGE="$1"
  printf '%s\n' "$MESSAGE"
  if command -v eips >/dev/null 2>&1; then
    eips 1 1 "RR PROBE DIAGNOSTIC" >/dev/null 2>&1 || true
    eips 1 3 "$MESSAGE" >/dev/null 2>&1 || true
  fi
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
[ ! -L "$PROJECT_ROOT" ] && [ ! -L "$PROBE_ROOT" ] || {
  echo "ERROR: Refusing to write through a symbolic-link diagnostic directory." >&2
  exit 1
}
[ ! -L "$WORK_DIR" ] || {
  echo "ERROR: Refusing to write through a symbolic-link diagnostic directory." >&2
  exit 1
}
mkdir -p "$WORK_DIR" || {
  echo "ERROR: Could not create the private diagnostic directory." >&2
  exit 1
}
chmod 700 "$WORK_DIR" 2>/dev/null || true
mkdir "$LOCK" 2>/dev/null || {
  echo "The Royal Road probe diagnostic is already running."
  exit 1
}
LOCK_OWNED=1
: > "$TEMP" || {
  echo "ERROR: Could not create the diagnostic report." >&2
  exit 1
}
chmod 600 "$TEMP" 2>/dev/null || true

say "ROYAL ROAD PROBE RUNTIME DIAGNOSTIC"
say "Diagnostic schema: RR-PROBE-RUNTIME-DIAGNOSTIC-V1"
say "Generated local: $(date '+%Y-%m-%dT%H:%M:%S%z' 2>/dev/null || echo unknown)"
say "Generated UTC: $(date -u '+%Y-%m-%dT%H:%M:%SZ' 2>/dev/null || echo unknown)"
say "Tools package marker: $(sed -n 's/^version=/ /p' "$DOCS/.RoyalRoadTools-installed-version.txt" 2>/dev/null | head -n 1)"
say ""
say "SAFETY"
say "- Read-only with respect to KPP Mods, its settings, extension source store and runtime cache."
say "- Does not enable/disable/reload extensions, prepare/rebuild the runtime cache, stop/restart jobs, or restart the Kindle."
say "- Writes this report and upload status only under the private Royal Road Tools directory."
say "- Does not read process memory, command lines, environment variables, cookies, browser databases, page text or full WebView URLs."
say "- Native RRWVPROBE lines are limited to version/status fields; URI and page-sample values are redacted."
say "- The current KPP Mods broker list is the authority for its live enabled state."
say "- disabled.json and the install marker are shown separately as saved/next-start state, not as proof of the current Settings switch."
say ""

progress "Checking KPP Mods state"
say "1. DEVICE AND KPP MODS"
say "UNAME $(uname -srm 2>/dev/null || echo unavailable)"
if [ -r /etc/prettyversion.txt ]; then
  while IFS= read -r LINE; do say "FIRMWARE $LINE"; done < /etc/prettyversion.txt
else
  say "FIRMWARE unavailable"
fi
if [ -s "$SDK_ENV" ]; then
  . "$SDK_ENV" 2>/dev/null || say "SDK_ENV could not be sourced."
fi
KPPMOD_CLI="$SDK_ROOT/usr/bin/kppmod"
if [ -x "$KPPMOD_CLI" ]; then
  say "KPPMOD_CLI=$KPPMOD_CLI"
  capture_command() {
    LABEL="$1"
    shift
    if [ -z "$TIMEOUT_BIN" ]; then
      say "COMMAND label=$LABEL skipped=timeout-utility-unavailable"
      return 0
    fi
    OUTPUT="$("$TIMEOUT_BIN" 8 "$@" 2>&1)"
    RC=$?
    say "COMMAND label=$LABEL exit_code=$RC"
    printf '%s\n' "$OUTPUT" | head -c 8192 >> "$TEMP"
    printf '\n' >> "$TEMP"
  }
  capture_command kppmod_health "$KPPMOD_CLI" --request health
  capture_command kppmod_list "$KPPMOD_CLI" list
  capture_command kppmod_status "$KPPMOD_CLI" status
else
  say "KPPMOD_CLI missing at $KPPMOD_CLI"
fi
say ""

progress "Comparing source and runtime files"
say "2. INSTALLED PACKAGE AND PROBE MARKER"
if [ -r "$DOCS/.RoyalRoadTools-installed-version.txt" ]; then
  sed -n '1,8p' "$DOCS/.RoyalRoadTools-installed-version.txt" | sed 's/^/TOOLS_INSTALL_MARKER /' >> "$TEMP"
else
  say "TOOLS_INSTALL_MARKER missing"
fi
if [ -r "$INSTALL_MARKER" ]; then
  say "PROBE_INSTALL_MARKER_BEGIN"
  sed -n '1,24p' "$INSTALL_MARKER" | sed 's/^/PROBE_INSTALL_MARKER /' >> "$TEMP"
  say "PROBE_INSTALL_MARKER_END"
  say "NOTE: PROBE_INSTALL_MARKER enabled=false is installer metadata; it is not the current Settings or broker state."
else
  say "PROBE_INSTALL_MARKER missing"
fi
say ""

report_extension() {
  LABEL="$1"
  EXT_DIR="$2"
  MANIFEST="$EXT_DIR/manifest.json"
  MODULE="$EXT_DIR/lib/libkppmods-rr-webview-probe.so"
  say "EXTENSION_COPY_BEGIN label=$LABEL"
  say "extension_dir=$EXT_DIR"
  if [ -d "$EXT_DIR" ]; then
    if [ -r "$MANIFEST" ]; then
      grep -E '"(id|version|title)"[[:space:]]*:' "$MANIFEST" 2>/dev/null | head -n 8 | sed "s/^/manifest $LABEL /" >> "$TEMP"
      VERSION_VALUE="$(sed -n 's/.*"version"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$MANIFEST" | head -n 1)"
      [ -n "$VERSION_VALUE" ] || VERSION_VALUE=unknown
      if [ "$LABEL" = source-store ]; then SOURCE_VERSION="$VERSION_VALUE"; fi
      if [ "$LABEL" = runtime-cache ]; then RUNTIME_VERSION="$VERSION_VALUE"; fi
    else
      say "manifest missing or unreadable"
    fi
    if [ -f "$MODULE" ]; then
      ls -ln "$MODULE" 2>/dev/null | sed "s/^/module_file $LABEL /" >> "$TEMP"
      if command -v sha256sum >/dev/null 2>&1; then
        HASH_LINE="$(sha256sum "$MODULE" 2>/dev/null || :)"
        say "module_sha256 $LABEL $HASH_LINE"
        HASH_VALUE="$(printf '%s\n' "$HASH_LINE" | awk 'NR==1 {print $1}')"
        if [ "$LABEL" = source-store ]; then SOURCE_HASH="$HASH_VALUE"; fi
        if [ "$LABEL" = runtime-cache ]; then RUNTIME_HASH="$HASH_VALUE"; fi
      else
        say "module_sha256 $LABEL unavailable"
      fi
      if command -v strings >/dev/null 2>&1; then
        STRING_MARKERS="$(strings "$MODULE" 2>/dev/null | grep -E 'RRWVPROBE v[0-9]+' | sort -u | head -n 12 || :)"
        if [ -n "$STRING_MARKERS" ]; then
          printf '%s\n' "$STRING_MARKERS" | while IFS= read -r LINE; do
            [ -n "$LINE" ] && say "module_build_marker $LABEL $LINE"
          done
        else
          say "module_build_marker $LABEL unavailable"
        fi
      else
        say "module_build_marker $LABEL strings-tool-unavailable"
      fi
    else
      say "module missing: $MODULE"
    fi
  else
    say "extension directory missing"
  fi
  say "EXTENSION_COPY_END label=$LABEL"
}

say "SOURCE_STORE_ROOT=$SDK_ROOT"
report_extension source-store "$SOURCE_EXT"
say ""
say "RUNTIME_CACHE_ROOT=$RUNTIME_CURRENT"
if [ -L "$RUNTIME_CURRENT" ]; then
  say "RUNTIME_CURRENT_LINK=$(readlink "$RUNTIME_CURRENT" 2>/dev/null || echo unavailable)"
elif [ -d "$RUNTIME_CURRENT" ]; then
  say "RUNTIME_CURRENT_LINK=not-a-symlink"
else
  say "RUNTIME_CURRENT_LINK=missing"
fi
report_extension runtime-cache "$RUNTIME_EXT"
say ""
say "SOURCE_RUNTIME_COMPARISON source_version=$SOURCE_VERSION runtime_version=$RUNTIME_VERSION source_sha256=$SOURCE_HASH runtime_sha256=$RUNTIME_HASH"
if [ "$SOURCE_HASH" != missing ] && [ "$RUNTIME_HASH" != missing ]; then
  if [ "$SOURCE_HASH" = "$RUNTIME_HASH" ]; then
    say "SOURCE_RUNTIME_MODULE_EQUAL=yes"
  else
    say "SOURCE_RUNTIME_MODULE_EQUAL=no"
  fi
else
  say "SOURCE_RUNTIME_MODULE_EQUAL=not-comparable"
fi
if [ -r "$RUNTIME_FILES" ]; then
  grep -F 'extensions/royalroad-webview-probe/' "$RUNTIME_FILES" 2>/dev/null | head -n 8 | sed 's/^/RUNTIME_CACHE_FILE_LIST /' >> "$TEMP"
else
  say "RUNTIME_CACHE_FILE_LIST missing"
fi
if [ -s "$PAYLOAD" ]; then
  if command -v sha256sum >/dev/null 2>&1; then
    say "PRIVATE_PAYLOAD_SHA256 $(sha256sum "$PAYLOAD" 2>/dev/null || :)"
  fi
  if command -v tar >/dev/null 2>&1; then
    PAYLOAD_MANIFEST="$(tar -xOzf "$PAYLOAD" usr/lib/kppmods/extensions/royalroad-webview-probe/manifest.json 2>/dev/null || :)"
    if [ -n "$PAYLOAD_MANIFEST" ]; then
      printf '%s\n' "$PAYLOAD_MANIFEST" | grep -E '"(id|version|title)"[[:space:]]*:' | head -n 8 | sed 's/^/PACKAGE_PAYLOAD_MANIFEST /' >> "$TEMP"
    else
      say "PACKAGE_PAYLOAD_MANIFEST unreadable"
    fi
  fi
else
  say "PRIVATE_PAYLOAD missing: $PAYLOAD"
fi
say ""

progress "Checking loaded browser modules"
say "3. LIVE PROCESS MODULE MAPS"
say "Only process names, executable paths and mappings for the Royal Road probe library are recorded."
MAP_PROCESS_COUNT=0
MAP_ROW_COUNT=0
for COMM_FILE in /proc/[0-9]*/comm; do
  [ -r "$COMM_FILE" ] || continue
  PID="$(printf '%s' "$COMM_FILE" | sed 's#^/proc/##; s#/comm$##')"
  COMM="$(sed -n '1p' "$COMM_FILE" 2>/dev/null | tr -d '\r')"
  LOWER_COMM="$(printf '%s' "$COMM" | tr '[:upper:]' '[:lower:]')"
  case "$LOWER_COMM" in
    *kppmainapp*|*webreader*) ;;
    *) continue ;;
  esac
  MAP_PROCESS_COUNT=$((MAP_PROCESS_COUNT + 1))
  TARGET_PIDS="$TARGET_PIDS $PID"
  EXE="$(readlink "/proc/$PID/exe" 2>/dev/null || echo unavailable)"
  say "TARGET_PROCESS name=$COMM pid=$PID exe=$EXE"
  MAPS="/proc/$PID/maps"
  if [ -r "$MAPS" ]; then
    MAP_ROWS="$(awk 'tolower($0) ~ /libkppmods-rr-webview-probe[.]so/ {print}' "$MAPS" 2>/dev/null)"
    if [ -n "$MAP_ROWS" ]; then
      ROWS_THIS_PROCESS="$(printf '%s\n' "$MAP_ROWS" | wc -l | tr -d ' ')"
      MAP_ROW_COUNT=$((MAP_ROW_COUNT + ROWS_THIS_PROCESS))
      SEEN_MAPPED_OBJECTS="|"
      while IFS= read -r LINE; do
        [ -n "$LINE" ] || continue
        say "PROBE_MODULE_MAP pid=$PID $LINE"
        MAP_ADDRESS="${LINE%% *}"
        MAPPED_DISPLAY="${LINE##* }"
        MAPPED_FILE="$MAPPED_DISPLAY"
        case "$MAPPED_FILE" in
          *" (deleted)")
            MAPPED_FILE="${MAPPED_FILE% (deleted)}"
            MAP_OBJECT_DELETED=1
            ;;
          *) MAP_OBJECT_DELETED=0 ;;
        esac
        case "$SEEN_MAPPED_OBJECTS" in
          *"|$MAPPED_FILE|"*) continue ;;
        esac
        SEEN_MAPPED_OBJECTS="$SEEN_MAPPED_OBJECTS$MAPPED_FILE|"
        MAP_OBJECT=""
        if [ -f "$MAPPED_FILE" ] && [ -r "$MAPPED_FILE" ]; then
          MAP_OBJECT="$MAPPED_FILE"
        elif [ -r "/proc/$PID/map_files/$MAP_ADDRESS" ]; then
          MAP_OBJECT="/proc/$PID/map_files/$MAP_ADDRESS"
        fi
        if [ -n "$MAP_OBJECT" ]; then
          say "PROBE_MAPPED_OBJECT pid=$PID map_path=$MAPPED_DISPLAY object_path=$MAP_OBJECT deleted=$MAP_OBJECT_DELETED"
          if command -v sha256sum >/dev/null 2>&1; then
            MAP_HASH_LINE="$(sha256sum "$MAP_OBJECT" 2>/dev/null || :)"
            MAP_HASH_VALUE="$(printf '%s\n' "$MAP_HASH_LINE" | awk 'NR==1 {print $1}')"
            say "PROBE_MAPPED_OBJECT_SHA256 pid=$PID value=${MAP_HASH_VALUE:-unavailable}"
          else
            say "PROBE_MAPPED_OBJECT_SHA256 pid=$PID unavailable"
          fi
          if command -v strings >/dev/null 2>&1; then
            MAP_MARKERS="$(strings "$MAP_OBJECT" 2>/dev/null | grep -E 'RRWVPROBE v[0-9]+' | sort -u | head -n 12 || :)"
            if [ -n "$MAP_MARKERS" ]; then
              printf '%s\n' "$MAP_MARKERS" | while IFS= read -r MARKER; do
                [ -n "$MARKER" ] && say "PROBE_MAPPED_OBJECT_MARKER pid=$PID $MARKER"
              done
            else
              say "PROBE_MAPPED_OBJECT_MARKER pid=$PID unavailable"
            fi
          else
            say "PROBE_MAPPED_OBJECT_MARKER pid=$PID strings-tool-unavailable"
          fi
        else
          say "PROBE_MAPPED_OBJECT pid=$PID map_path=$MAPPED_DISPLAY object_path=unreadable deleted=$MAP_OBJECT_DELETED"
        fi
      done <<EOF_MAP_ROWS
$MAP_ROWS
EOF_MAP_ROWS
    else
      say "PROBE_MODULE_MAP pid=$PID none"
    fi
  else
    say "PROCESS_MAPS pid=$PID unreadable"
  fi
  if [ -r "/proc/$PID/stat" ]; then
    START_TICKS="$(awk '{print $22}' "/proc/$PID/stat" 2>/dev/null)"
    [ -n "$START_TICKS" ] || START_TICKS=unknown
    say "PROCESS_START_TICKS pid=$PID value=$START_TICKS"
  fi
  say "TARGET_PROCESS_END pid=$PID"
done
say "TARGET_PROCESS_COUNT=$MAP_PROCESS_COUNT"
say "PROBE_MODULE_MAP_ROW_COUNT=$MAP_ROW_COUNT"
if [ "$MAP_PROCESS_COUNT" -eq 0 ]; then
  say "TARGET_PROCESS_RESULT=no-running-KPPMainApp-or-WebReader-process-found"
fi
say ""

progress "Reading current probe log records"
say "4. NATIVE PROBE STATUS FOR CURRENT PROCESS IDS"
STATUS_FOUND=0
for PID in $TARGET_PIDS; do
  for STATUS in "$NATIVE_STATUS_DIR"/*-"$PID".status "$NATIVE_STATUS_DIR"/*_"$PID".status; do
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
    ' | tail -n 80 | while IFS= read -r LINE; do
      say "NATIVE_PROBE_RECORD pid=$PID $LINE"
    done
  done
done
[ "$STATUS_FOUND" -eq 1 ] || say "NATIVE_PROBE_RECORD no-status-file-for-current-browser-processes"
say ""

say "5. SAVED DISABLED STATE (NOT THE LIVE SETTINGS SWITCH)"
if [ -r "$SOURCE_DISABLED" ]; then
  say "SOURCE_NEXT_START_DISABLED_JSON_BEGIN"
  head -c 2048 "$SOURCE_DISABLED" 2>/dev/null >> "$TEMP"
  printf '\n' >> "$TEMP"
  say "SOURCE_NEXT_START_DISABLED_JSON_END"
else
  say "SOURCE_NEXT_START_DISABLED_JSON missing"
fi
if [ -r "$RUNTIME_DISABLED" ]; then
  say "RUNTIME_SAVED_DISABLED_JSON_BEGIN"
  head -c 2048 "$RUNTIME_DISABLED" 2>/dev/null >> "$TEMP"
  printf '\n' >> "$TEMP"
  say "RUNTIME_SAVED_DISABLED_JSON_END"
else
  say "RUNTIME_SAVED_DISABLED_JSON missing"
fi
say ""

say "6. AUTOMATIC INTERPRETATION HINTS"
if [ "$SOURCE_VERSION" = 1.0.8-r4 ] && [ "$RUNTIME_VERSION" != 1.0.8-r4 ]; then
  say "RESULT=SOURCE_STORE_HAS_R4_BUT_RUNTIME_CACHE_DOES_NOT; the next safe correction must refresh the runtime cache before changing extension state."
elif [ "$SOURCE_VERSION" = 1.0.8-r4 ] && [ "$RUNTIME_VERSION" = 1.0.8-r4 ] && [ "$MAP_ROW_COUNT" -eq 0 ]; then
  say "RESULT=SOURCE_AND_RUNTIME_CACHE_HAVE_R4_BUT_NO_CURRENT_PROCESS_MAPPING_WAS_FOUND; inspect KPP broker enabled/available state and the native records above."
elif [ "$SOURCE_VERSION" = 1.0.8-r4 ] && [ "$RUNTIME_VERSION" = 1.0.8-r4 ] && [ "$SOURCE_HASH" != missing ] && [ "$RUNTIME_HASH" != missing ] && [ "$SOURCE_HASH" != "$RUNTIME_HASH" ]; then
  say "RESULT=MANIFESTS_SAY_R4_BUT_NATIVE_MODULE_HASHES_DIFFER; the payload/cache contents are inconsistent."
elif [ "$SOURCE_VERSION" = 1.0.8-r4 ] && [ "$RUNTIME_VERSION" = 1.0.8-r4 ]; then
  say "RESULT=SOURCE_AND_RUNTIME_MANIFESTS_BOTH_SAY_R4; use mapped paths and native record versions above to confirm which image is running."
else
  say "RESULT=R4_NOT_CONFIRMED_IN_BOTH_SOURCE_AND_RUNTIME; inspect exact version/hash evidence above before any repair."
fi
say ""
say "END OF DIAGNOSTIC"
say "Local report: $REPORT"
say "No KPP Mods configuration, runtime file, process, or browser state was changed."

if ! mv -f "$TEMP" "$REPORT"; then
  echo "ERROR: Could not commit the private diagnostic report." >&2
  exit 1
fi
chmod 600 "$REPORT" 2>/dev/null || true
progress "Report saved; preparing Dropbox upload"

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
  echo "The launcher will remove itself only after Dropbox confirms the upload."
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
    echo "Dropbox upload failed. The report remains saved privately and this launcher remains available."
    exit 1
  fi
fi

echo "WARNING: Dropbox uploader unavailable. Report saved privately at $REPORT."
echo "The launcher remains available; no KPP Mods changes were made."
exit 0
