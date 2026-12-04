#!/bin/sh
# Name: KPP WebKit Process and Window Owner Check
# Read-only process/mapping and X11 window-ownership metadata probe.
# Keep the PlugWebView name as a tracked native-helper lead; its absence from the last process scan is not proof that no embedded helper exists.
# It does not inspect process memory or read browser/page data.

DOCS="/mnt/us/documents"
REPORT="$DOCS/KPP-WebKit-Process-Check.txt"
DROPBOX_HELPER="$DOCS/.royalroadtools/dropbox-uploader/dropbox-auto-upload.sh"
TEMP="$REPORT.tmp.$"
umask 077

mkdir -p "$DOCS" || {
  echo "ERROR: Cannot access Documents."
  exit 1
}
: > "$TEMP" || {
  echo "ERROR: Cannot create the report in Documents."
  exit 1
}
trap 'rm -f "$TEMP"' EXIT HUP INT TERM

say() {
  printf '%s\n' "$*" | tee -a "$TEMP"
}

say "KPP WEBKIT PROCESS AND WINDOW OWNER CHECK"
say "Generated: $(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null)"
say ""
say "PURPOSE"
say "Identify WebKit-mapped Kindle processes and correlate X11 windows with their owning process IDs."
say "Run this while a normally accessible Royal Road chapter is open in KPP."
say ""
say "PRIVACY AND SAFETY"
say "- Reads process names, executable symlink targets, parent PIDs, /proc/PID/status, and /proc/PID/maps."
say "- Reads only X11 window IDs, _NET_WM_PID, and WM_CLASS; it does not read window titles or page URLs."
say "- Does not read command lines, environment variables, process memory, cookies, browser databases, history, HTML, or page text."
say "- Sends no LIPC requests, browser actions, JavaScript, or network requests."
say "- Does not modify KPP, navigate, reload, or change any process or window."
say ""
say "PROCESS RESULTS"
say "The process list includes KPP/browser-named processes and any process with WebKit or JavaScriptCore mapped."
say ""

CANDIDATE_COUNT=0
WEBKIT_COUNT=0

for MAPS in /proc/[0-9]*/maps; do
  [ -r "$MAPS" ] || continue
  PID="$(printf '%s' "$MAPS" | sed 's#^/proc/##; s#/maps$##')"

  COMM="$(sed -n '1p' "/proc/$PID/comm" 2>/dev/null | tr -d '\r')"
  [ -n "$COMM" ] || COMM="unknown"
  LOWER_COMM="$(printf '%s' "$COMM" | tr '[:upper:]' '[:lower:]')"

  case "$LOWER_COMM" in
    *kppmainapp*|*plugwebview*|*webreader*|*mesquite*|*browser*|*webkit*)
      IS_CANDIDATE=1
      ;;
    *)
      IS_CANDIDATE=0
      ;;
  esac

  LIBS="$(
    awk '
      NF >= 6 {
        path = $6
        if (path ~ /[Ww]eb[Kk]it|[Jj]ava[Ss]cript[Cc]ore|libjsc/) {
          sub(/^.*\//, "", path)
          sub(/ \(deleted\)$/, "", path)
          found[path] = 1
        }
      }
      END {
        for (path in found) print path
      }
    ' "$MAPS" 2>/dev/null | sort
  )"

  [ "$IS_CANDIDATE" -eq 1 ] || [ -n "$LIBS" ] || continue

  PARENT_PID="$(awk '/^PPid:/ { print $2; exit }' "/proc/$PID/status" 2>/dev/null)"
  [ -n "$PARENT_PID" ] || PARENT_PID="unknown"
  EXE="$(readlink "/proc/$PID/exe" 2>/dev/null)"
  [ -n "$EXE" ] || EXE="unavailable"
  PARENT_COMM="$(sed -n '1p' "/proc/$PARENT_PID/comm" 2>/dev/null | tr -d '\r')"
  [ -n "$PARENT_COMM" ] || PARENT_COMM="unavailable"
  PARENT_EXE="$(readlink "/proc/$PARENT_PID/exe" 2>/dev/null)"
  [ -n "$PARENT_EXE" ] || PARENT_EXE="unavailable"

  CANDIDATE_COUNT=$((CANDIDATE_COUNT + 1))
  [ -n "$LIBS" ] && WEBKIT_COUNT=$((WEBKIT_COUNT + 1))

  say "PROCESS name=$COMM pid=$PID ppid=$PARENT_PID exe=$EXE"
  say "  PARENT name=$PARENT_COMM pid=$PARENT_PID exe=$PARENT_EXE"
  if [ -n "$LIBS" ]; then
    say "  WEBKIT_LIBRARIES:"
    printf '%s\n' "$LIBS" | while IFS= read -r LIB; do
      [ -n "$LIB" ] && printf '    %s\n' "$LIB"
    done | tee -a "$TEMP"
  else
    say "  WEBKIT_LIBRARIES: none in this process map"
  fi
  say ""
done

if [ "$CANDIDATE_COUNT" -eq 0 ]; then
  say "No KPP/browser-named process or WebKit-mapped process could be read."
fi

say "SUMMARY"
say "Relevant processes reported: $CANDIDATE_COUNT"
say "Processes with WebKit/JavaScriptCore mapped: $WEBKIT_COUNT"
say ""

say "X11 WINDOW OWNERSHIP"
XPROP="$(command -v xprop 2>/dev/null)"
if [ -z "$XPROP" ]; then
  say "xprop is not installed; window ownership could not be queried."
else
  X_DISPLAY="$DISPLAY"
  [ -n "$X_DISPLAY" ] || X_DISPLAY=":0"
  say "X display queried: $X_DISPLAY"

  ROOT_CLIENTS="$("$XPROP" -display "$X_DISPLAY" -root _NET_CLIENT_LIST 2>/dev/null)"
  ACTIVE_PROP="$("$XPROP" -display "$X_DISPLAY" -root _NET_ACTIVE_WINDOW 2>/dev/null)"
  ACTIVE_ID="$(printf '%s\n' "$ACTIVE_PROP" | sed -n 's/.*window id # //p' | head -n 1 | tr -d '[:space:]')"
  CLIENT_LINE="$(printf '%s\n' "$ROOT_CLIENTS" | sed -n 's/^_NET_CLIENT_LIST(WINDOW): window id # //p' | head -n 1)"
  [ -n "$ACTIVE_ID" ] || ACTIVE_ID="unavailable"
  say "Active X11 window ID: $ACTIVE_ID"

  if [ -z "$CLIENT_LINE" ]; then
    say "The window manager did not expose _NET_CLIENT_LIST on this display."
  else
    WINDOW_COUNT=0
    for WINDOW_ID in $(printf '%s\n' "$CLIENT_LINE" | tr ',' ' '); do
      [ -n "$WINDOW_ID" ] || continue
      WINDOW_COUNT=$((WINDOW_COUNT + 1))
      if [ "$WINDOW_COUNT" -gt 80 ]; then
        say "Window list capped at 80 entries."
        break
      fi

      WINDOW_PROPS="$("$XPROP" -display "$X_DISPLAY" -id "$WINDOW_ID" _NET_WM_PID WM_CLASS 2>/dev/null)"
      WINDOW_PID="$(printf '%s\n' "$WINDOW_PROPS" | sed -n 's/^_NET_WM_PID(CARDINAL) = //p' | head -n 1)"
      WINDOW_CLASS="$(printf '%s\n' "$WINDOW_PROPS" | sed -n 's/^WM_CLASS(STRING) = //p' | head -n 1)"
      [ -n "$WINDOW_PID" ] || WINDOW_PID="unavailable"
      [ -n "$WINDOW_CLASS" ] || WINDOW_CLASS="unavailable"

      WINDOW_COMM="unavailable"
      WINDOW_EXE="unavailable"
      WINDOW_WEBKIT="unknown"
      case "$WINDOW_PID" in
        ''|*[!0-9]*) ;;
        *)
          WINDOW_COMM="$(sed -n '1p' "/proc/$WINDOW_PID/comm" 2>/dev/null | tr -d '\r')"
          [ -n "$WINDOW_COMM" ] || WINDOW_COMM="unavailable"
          WINDOW_EXE="$(readlink "/proc/$WINDOW_PID/exe" 2>/dev/null)"
          [ -n "$WINDOW_EXE" ] || WINDOW_EXE="unavailable"
          if [ -r "/proc/$WINDOW_PID/maps" ]; then
            if grep -Eq '[Ww]eb[Kk]it|[Jj]ava[Ss]cript[Cc]ore|libjsc' "/proc/$WINDOW_PID/maps" 2>/dev/null; then
              WINDOW_WEBKIT="yes"
            else
              WINDOW_WEBKIT="no"
            fi
          fi
          ;;
      esac

      WINDOW_ACTIVE="no"
      [ "$WINDOW_ID" = "$ACTIVE_ID" ] && WINDOW_ACTIVE="yes"
      say "WINDOW id=$WINDOW_ID active=$WINDOW_ACTIVE pid=$WINDOW_PID class=$WINDOW_CLASS process=$WINDOW_COMM exe=$WINDOW_EXE webkit_mapped=$WINDOW_WEBKIT"
    done
    say "X11 windows inspected: $WINDOW_COUNT"
  fi
fi

say ""
say "INTERPRETATION"
say "- A window PID with WebKit mapped identifies its top-level window owner, not a supported DOM-reading API."
say "- If the KPP window maps to KPPMainAppV2, continue static inspection of that app's WebKit integration."
say "- If the KPP window maps to another process, inspect that process and its documented interfaces instead."
say "- Missing xprop or EWMH properties are recorded as unavailable; no substitute browser action is attempted."
say ""
say "Report path: $REPORT"

if ! mv -f "$TEMP" "$REPORT"; then
  echo "ERROR: Could not save the report. Temporary output remains at $TEMP."
  trap - EXIT HUP INT TERM
  exit 1
fi
trap - EXIT HUP INT TERM

echo ""
echo "KPP WebKit process and window-owner check complete."
echo "Saved report: $REPORT"
echo "Relevant processes: $CANDIDATE_COUNT; WebKit-mapped processes: $WEBKIT_COUNT"

# Upload a timestamped copy after the local report has been saved atomically.
# The local report is never removed, including when Dropbox is unavailable.
UPLOAD_STAMP="$(date '+%Y%m%d-%H%M%S' 2>/dev/null)"
[ -n "$UPLOAD_STAMP" ] || UPLOAD_STAMP="unknown-$(date '+%s' 2>/dev/null)"
REMOTE_NAME="KPP-WebKit-Process-Check-$UPLOAD_STAMP.txt"

if [ -x "$DROPBOX_HELPER" ]; then
  if "$DROPBOX_HELPER" "$REPORT" "$REMOTE_NAME"; then
    echo "Dropbox upload: SUCCESS ($REMOTE_NAME)"
  else
    echo "WARNING: Dropbox upload failed. Your report remains on the Kindle at $REPORT."
    exit 2
  fi
else
  echo "WARNING: Dropbox auto-upload helper is not installed. Run KPM-Update-All, then retry."
  echo "Your report remains on the Kindle at $REPORT."
  exit 2
fi
