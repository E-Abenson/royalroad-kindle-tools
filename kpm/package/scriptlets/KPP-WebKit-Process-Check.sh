#!/bin/sh
# KPP-RAW-RUNTIME-SNAPSHOT-V3
# One short, read-only process/WebKit/X11 snapshot. All interpretation is performed off-device.
# This shell collector does not inspect page data, process memory, command lines, environments, or browser databases.
# It includes bounded full WebView URI records emitted by the optional native probe; query strings may contain sensitive values.

DOCS="/mnt/us/documents"
HELPER_DIR="/mnt/us/.royalroadtools/dropbox-uploader"
DROPBOX_HELPER="/mnt/us/.royalroadtools/dropbox-uploader/dropbox-auto-upload.sh"
NATIVE_X11_HELPER="/mnt/us/.royalroadtools/bin/kpp-x11-active-window"
AUTO_MODE=0
case "$#" in
  0) ;;
  1)
    [ "$1" = "--auto" ] || { echo "Unsupported argument." >&2; exit 2; }
    AUTO_MODE=1
    ;;
  *)
    echo "Unsupported arguments." >&2
    exit 2
    ;;
esac
STAMP="$(date '+%Y%m%d-%H%M%S')"
REPORT="$HELPER_DIR/KPP-WebKit-Process-Check-$STAMP.txt"
TEMP="$REPORT.tmp"
umask 077

[ ! -L "/mnt/us/.royalroadtools" ] && [ ! -L "$HELPER_DIR" ] || {
  echo "ERROR: Refusing to write through a symbolic-link Dropbox helper directory."
  exit 1
}
mkdir -p "$HELPER_DIR" || {
  echo "ERROR: Cannot access the private diagnostic folder."
  exit 1
}
chmod 700 "$HELPER_DIR" 2>/dev/null || true
: > "$TEMP" || {
  echo "ERROR: Cannot create the private diagnostic report."
  exit 1
}
if [ "$AUTO_MODE" -eq 1 ]; then
  # Let KPP Mods flush the just-recorded native status line before collection.
  sleep 1
fi
trap 'rm -f "$TEMP"' EXIT HUP INT TERM

say() {
  printf '%s\n' "$*" >> "$TEMP"
}

show_progress() {
  [ "$AUTO_MODE" -eq 0 ] || return 0
  if command -v eips >/dev/null 2>&1; then
    eips 1 1 "KPP RAW SNAPSHOT" >/dev/null 2>&1 || true
    eips 1 3 "One read-only data pass" >/dev/null 2>&1 || true
  fi
}

quick() {
  if [ -n "$TIMEOUT_BIN" ]; then
    "$TIMEOUT_BIN" 4 "$@"
  else
    "$@"
  fi
}

say "KPP RAW BROWSER RUNTIME SNAPSHOT"
say "Collector: KPP-RAW-RUNTIME-SNAPSHOT-V3"
say "Generated: $(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null)"
say "Purpose: collect raw process, mapped-library, X11-window and X11-socket evidence for offline analysis."
say ""
say "COLLECTION LIMITS"
say "- One pass through /proc process maps; only candidate browser processes and relevant mapping rows are recorded."
say "- Captures process state, memory-size fields, thread count, raw /proc/PID/stat counters, executable paths and mapped-library rows."
say "- Captures X11 top-level client window IDs, process IDs and WM_CLASS using one bounded read-only X11 query."
say "- Reads only local X11 socket metadata and matching file-descriptor links for candidate processes."
say "- The raw collector does not read /proc/PID/mem, cmdline, environ, page URLs, window titles, cookies, browser databases, HTML, DOM, JavaScript values or page text."
say "- The native probe logs full WebKit URI values when any of up to 8 tracked views changes, including paths, query strings and fragments (maximum 4096 bytes per URI)."
say "- Full URLs can contain private identifiers or sensitive query parameters; treat this report as sensitive."
say "- Separately, the native probe may record at most 768 bytes of text from a visible Royal Road WebView; it does not access cookies."
say "- The native probe does not access cookies, execute JavaScript, or modify the DOM."
say "- Does not run Python, ELF inspection, disassembly, hashing, recursive filesystem scans, network discovery, LIPC writes or browser actions."
say "- The authenticated Dropbox uploader runs once, only after the report has been saved."
say ""

show_progress

say "1. DEVICE"
say "UNAME $(uname -srm 2>/dev/null)"
if [ -r /etc/prettyversion.txt ]; then
  while IFS= read -r LINE; do say "FIRMWARE $LINE"; done < /etc/prettyversion.txt
else
  say "FIRMWARE unavailable"
fi
say ""

TIMEOUT_BIN="$(command -v timeout 2>/dev/null)"
CANDIDATE_COUNT=0
WEBKIT_COUNT=0
CANDIDATE_PIDS=""

say "2. RAW PROCESS AND MAPPED-LIBRARY INVENTORY"
for MAPS in /proc/[0-9]*/maps; do
  [ -r "$MAPS" ] || continue
  PID="$(printf '%s' "$MAPS" | sed 's#^/proc/##; s#/maps$##')"
  COMM="$(sed -n '1p' "/proc/$PID/comm" 2>/dev/null | tr -d '\r')"
  [ -n "$COMM" ] || COMM="unknown"
  LOWER_COMM="$(printf '%s' "$COMM" | tr '[:upper:]' '[:lower:]')"

  case "$LOWER_COMM" in
    *kppmainapp*|*plugwebview*|*webreader*|*mesquite*|*pillowd*|*browser*|*webkit*|*renderer*|*kfxview*|*kfxreader*)
      IS_CANDIDATE=1
      ;;
    *)
      IS_CANDIDATE=0
      ;;
  esac

  MAP_ROWS="$(
    awk -v include_x11="$IS_CANDIDATE" '
      NF >= 6 {
        low = tolower($0)
        if (low ~ /webkit|javascriptcore|libjsc|libreactnative|libhermes/ ||
            (include_x11 == "1" && low ~ /libgtk-x11|libgdk-x11|libx11[.]so|libxcb[.]so/)) {
          print $0
        }
      }
    ' "$MAPS" 2>/dev/null
  )"

  [ "$IS_CANDIDATE" -eq 1 ] || [ -n "$MAP_ROWS" ] || continue

  STATUS_FILE="/proc/$PID/status"
  STAT_FILE="/proc/$PID/stat"
  PARENT_PID="$(awk '/^PPid:/ { print $2; exit }' "$STATUS_FILE" 2>/dev/null)"
  [ -n "$PARENT_PID" ] || PARENT_PID="unknown"
  EXE="$(readlink "/proc/$PID/exe" 2>/dev/null)"
  [ -n "$EXE" ] || EXE="unavailable"
  PARENT_COMM="$(sed -n '1p' "/proc/$PARENT_PID/comm" 2>/dev/null | tr -d '\r')"
  [ -n "$PARENT_COMM" ] || PARENT_COMM="unavailable"
  PARENT_EXE="$(readlink "/proc/$PARENT_PID/exe" 2>/dev/null)"
  [ -n "$PARENT_EXE" ] || PARENT_EXE="unavailable"

  CANDIDATE_COUNT=$((CANDIDATE_COUNT + 1))
  case "$MAP_ROWS" in
    *[Ww]eb[Kk]it*|*[Jj]ava[Ss]cript[Cc]ore*|*libjsc*) WEBKIT_COUNT=$((WEBKIT_COUNT + 1)) ;;
  esac
  CANDIDATE_PIDS="$CANDIDATE_PIDS $PID $PARENT_PID"

  say "PROCESS name=$COMM pid=$PID ppid=$PARENT_PID exe=$EXE"
  say "PROCESS_PARENT name=$PARENT_COMM pid=$PARENT_PID exe=$PARENT_EXE"
  if [ -r "$STATUS_FILE" ]; then
    awk '
      /^(Name|State|Tgid|Pid|PPid|Threads|VmPeak|VmSize|VmRSS|VmData|VmStk|voluntary_ctxt_switches|nonvoluntary_ctxt_switches):/ {
        print "PROCESS_STATUS_RAW " $0
      }
    ' "$STATUS_FILE" 2>/dev/null >> "$TEMP"
  fi
  if [ -r "$STAT_FILE" ]; then
    say "PROCESS_STAT_RAW_BEGIN pid=$PID"
    sed -n '1p' "$STAT_FILE" 2>/dev/null | while IFS= read -r LINE; do
      printf 'PROCESS_STAT_RAW %s\n' "$LINE"
    done >> "$TEMP"
  fi
  if [ -n "$MAP_ROWS" ]; then
    printf '%s\n' "$MAP_ROWS" | while IFS= read -r LINE; do
      [ -n "$LINE" ] && printf 'MAPPED_ROW %s\n' "$LINE"
    done >> "$TEMP"
  else
    say "MAPPED_ROW none"
  fi
  say "PROCESS_END pid=$PID"
  say ""
done
say "CANDIDATE_PROCESS_COUNT=$CANDIDATE_COUNT"
say "WEBKIT_OR_JS_ENGINE_PROCESS_COUNT=$WEBKIT_COUNT"
say ""

say "3. X11 TOP-LEVEL WINDOWS (WINDOW ID, PID, WM_CLASS ONLY)"
if [ -x "$NATIVE_X11_HELPER" ]; then
  X11_OUTPUT="$(quick "$NATIVE_X11_HELPER" 2>/dev/null)"
  X11_RC=$?
  if [ -n "$X11_OUTPUT" ]; then
    printf '%s\n' "$X11_OUTPUT" | while IFS= read -r LINE; do
      [ -n "$LINE" ] && say "X11_RAW $LINE"
    done
  else
    say "X11_RAW unavailable exit=$X11_RC"
  fi
else
  say "X11_RAW helper unavailable at $NATIVE_X11_HELPER"
fi
say ""

say "4. X11 SOCKETS AND CANDIDATE PROCESS FD LINKS"
X11_SOCKET_ROWS=""
if [ -r /proc/net/unix ]; then
  X11_SOCKET_ROWS="$(awk 'NR > 1 && $7 ~ /^[0-9]+$/ && $8 ~ /[.]X11-unix\/X[0-9]+$/ { print $7 "|" $8 }' /proc/net/unix 2>/dev/null)"
fi
if [ -n "$X11_SOCKET_ROWS" ]; then
  printf '%s\n' "$X11_SOCKET_ROWS" | while IFS='|' read -r INODE SOCKET_PATH; do
    [ -n "$INODE" ] && say "X11_SOCKET inode=$INODE path=$SOCKET_PATH"
  done

  SEEN_PIDS=" "
  for PID in $CANDIDATE_PIDS; do
    case "$PID" in ''|*[!0-9]*) continue ;; esac
    case "$SEEN_PIDS" in *" $PID "*) continue ;; esac
    SEEN_PIDS="$SEEN_PIDS$PID "
    PROC_COMM="$(sed -n '1p' "/proc/$PID/comm" 2>/dev/null | tr -d '\r')"
    [ -n "$PROC_COMM" ] || PROC_COMM="unavailable"
    for FD in /proc/"$PID"/fd/*; do
      [ -e "$FD" ] || [ -L "$FD" ] || continue
      FD_TARGET="$(readlink "$FD" 2>/dev/null)"
      case "$FD_TARGET" in
        socket:\[*\])
          SOCKET_INODE="$(printf '%s' "$FD_TARGET" | sed 's/^socket:\[//; s/\]$//')"
          SOCKET_PATH="$(printf '%s\n' "$X11_SOCKET_ROWS" | awk -F '|' -v inode="$SOCKET_INODE" '$1 == inode { print $2; exit }')"
          if [ -n "$SOCKET_PATH" ]; then
            say "X11_FD_CLIENT name=$PROC_COMM pid=$PID fd=$(basename "$FD") inode=$SOCKET_INODE path=$SOCKET_PATH"
          fi
          ;;
      esac
    done
  done
else
  say "X11_SOCKET inventory unavailable or empty"
fi
say ""

say "5. NATIVE SNAPSHOT STATUS (PER-PROCESS KPP MODS RECORDS)"
NATIVE_STATUS_DIR="/var/run/kppmods/native"
STATUS_FOUND=0
if [ -d "$NATIVE_STATUS_DIR" ]; then
  for PID in $CANDIDATE_PIDS; do
    case "$PID" in ''|*[!0-9]*) continue ;; esac
    PROC_COMM="$(sed -n '1p' "/proc/$PID/comm" 2>/dev/null | tr -d '\r')"
    case "$(printf '%s' "$PROC_COMM" | tr '[:upper:]' '[:lower:]')" in
      *kppmainapp*|*webreader*) ;;
      *) continue ;;
    esac
    for STATUS in "$NATIVE_STATUS_DIR"/*-"$PID".status "$NATIVE_STATUS_DIR"/*_"$PID".status; do
      [ -r "$STATUS" ] || continue
      STATUS_FOUND=1
      say "NATIVE_STATUS_FILE $(basename "$STATUS")"
      tail -n 80 "$STATUS" 2>/dev/null | while IFS= read -r LINE; do
        case "$LINE" in
          *"RRWVPROBE v10 webview-uri "*)
            # Full URIs were explicitly requested for diagnosis. Preserve query strings,
            # even when they contain words that would suppress ordinary native log lines.
            say "NATIVE_STATUS $LINE"
            ;;
          *token*|*TOKEN*|*password*|*PASSWORD*|*secret*|*SECRET*|*authorization*|*Authorization*)
            say "NATIVE_STATUS [sensitive-looking line suppressed]"
            ;;
          *) say "NATIVE_STATUS $LINE" ;;
        esac
      done
    done
  done
fi
[ "$STATUS_FOUND" -eq 1 ] || say "NATIVE_STATUS no KPPMainApp/WebReader status file found"
say ""

PROBE_MARKER="/mnt/us/.royalroadtools/kppmods/rr-webview-probe-installed"
if [ -r "$PROBE_MARKER" ]; then
  say "PROBE_INSTALL_MARKER_BEGIN"
  while IFS= read -r LINE; do
    case "$LINE" in
      installed_version=*|extension_id=*|enabled=*|native_target=*|installed_at=*)
        say "PROBE_INSTALL_MARKER $LINE"
        ;;
    esac
  done < "$PROBE_MARKER"
  say "PROBE_INSTALL_MARKER_END"
fi

say "END OF RAW SNAPSHOT"
say "Report path: $REPORT"

if ! mv -f "$TEMP" "$REPORT"; then
  echo "ERROR: Could not save the raw runtime snapshot."
  exit 1
fi

show_progress
echo "Saved raw runtime snapshot: $REPORT"
echo "Candidate processes: $CANDIDATE_COUNT; WebKit/JS-engine mapped: $WEBKIT_COUNT"

REMOTE_NAME="KPP-Consolidated-Runtime-Diagnostic-$STAMP.txt"
if [ -x "$DROPBOX_HELPER" ]; then
  if "$DROPBOX_HELPER" "$REPORT" "$REMOTE_NAME"; then
    echo "Dropbox upload: SUCCESS ($REMOTE_NAME)"
  else
    echo "WARNING: Dropbox upload failed. The raw report remains at $REPORT."
  fi
else
  echo "WARNING: Dropbox uploader is unavailable. The raw report remains at $REPORT."
fi
exit 0
