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
say "Identify WebKit-mapped Kindle processes and discover read-only ways to query the active X11 window owner when xprop is absent."
say "Run this while a normally accessible Royal Road chapter is open in KPP."
say ""
say "PRIVACY AND SAFETY"
say "- Reads process names, executable symlink targets, parent PIDs, /proc/PID/status, and /proc/PID/maps."
say "- Reads only active X11 window ID, _NET_WM_PID, and WM_CLASS when a safe query tool is available; never reads window titles."
say "- Checks X11 client libraries and matches candidate /proc file-descriptor socket inode links only to local .X11-unix sockets."
say "- Does not read command lines, environment variables, process memory, cookies, browser databases, history, HTML, or page text."
say "- Sends no LIPC requests, browser actions, JavaScript, or network requests."
say "- Does not modify KPP, navigate, reload, or change any process or window."
say ""
say "PROCESS RESULTS"
say "The process list includes KPP/browser-named processes and any process with WebKit or JavaScriptCore mapped."
say ""

CANDIDATE_COUNT=0
WEBKIT_COUNT=0
CANDIDATE_PIDS=""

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
  CANDIDATE_PIDS="$CANDIDATE_PIDS $PID $PARENT_PID"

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

say "ALTERNATIVE ACTIVE WINDOW CHECK"
X_DISPLAY="$DISPLAY"
[ -n "$X_DISPLAY" ] || X_DISPLAY=":0"
XDOTOOL="$(command -v xdotool 2>/dev/null)"
PYTHON_BIN=""
if command -v python3 >/dev/null 2>&1; then PYTHON_BIN="$(command -v python3)"
elif command -v python >/dev/null 2>&1; then PYTHON_BIN="$(command -v python)"
fi
say "xdotool: $([ -n "$XDOTOOL" ] && printf '%s' "$XDOTOOL" || printf 'not installed')"
say "python: $([ -n "$PYTHON_BIN" ] && printf '%s' "$PYTHON_BIN" || printf 'not installed')"
ACTIVE_WINDOW_ID="unavailable"
ACTIVE_WINDOW_PID="unavailable"
ACTIVE_WINDOW_CLASS="unavailable"
ACTIVE_QUERY_METHOD="none"
if [ -n "$XDOTOOL" ]; then
  ACTIVE_WINDOW_ID="$("$XDOTOOL" getactivewindow 2>/dev/null)"
  [ -n "$ACTIVE_WINDOW_ID" ] || ACTIVE_WINDOW_ID="unavailable"
  if [ "$ACTIVE_WINDOW_ID" != "unavailable" ]; then
    ACTIVE_WINDOW_PID="$("$XDOTOOL" getwindowpid "$ACTIVE_WINDOW_ID" 2>/dev/null)"
    [ -n "$ACTIVE_WINDOW_PID" ] || ACTIVE_WINDOW_PID="unavailable"
    ACTIVE_QUERY_METHOD="xdotool"
  fi
fi
if [ "$ACTIVE_QUERY_METHOD" = "none" ] && [ -n "$PYTHON_BIN" ]; then
  if PYTHON_OUTPUT="$("$PYTHON_BIN" -c 'from Xlib import X,display; d=display.Display(); r=d.screen().root; p=r.get_full_property(d.intern_atom("_NET_ACTIVE_WINDOW"),X.AnyPropertyType); w=int(p.value[0]); o=d.create_resource_object("window",w); q=o.get_full_property(d.intern_atom("_NET_WM_PID"),X.AnyPropertyType); c=o.get_wm_class(); print("%s|%s|%s"%(w,int(q.value[0]) if q and len(q.value) else "unavailable",",".join(c) if c else "unavailable")); d.close()' 2>/dev/null)"; then
    ACTIVE_WINDOW_ID="$(printf '%s\n' "$PYTHON_OUTPUT" | cut -d '|' -f 1)"
    ACTIVE_WINDOW_PID="$(printf '%s\n' "$PYTHON_OUTPUT" | cut -d '|' -f 2)"
    ACTIVE_WINDOW_CLASS="$(printf '%s\n' "$PYTHON_OUTPUT" | cut -d '|' -f 3)"
    [ -n "$ACTIVE_WINDOW_ID" ] && ACTIVE_QUERY_METHOD="python-xlib"
  fi
fi
if [ "$ACTIVE_QUERY_METHOD" = "none" ]; then
  say "No installed xdotool or working Python Xlib binding could query the active window."
else
  say "ACTIVE_WINDOW method=$ACTIVE_QUERY_METHOD id=$ACTIVE_WINDOW_ID pid=$ACTIVE_WINDOW_PID class=$ACTIVE_WINDOW_CLASS"
  case "$ACTIVE_WINDOW_PID" in
    ''|*[!0-9]*) ;;
    *)
      ACTIVE_PROCESS="$(sed -n '1p' "/proc/$ACTIVE_WINDOW_PID/comm" 2>/dev/null | tr -d '\r')"
      ACTIVE_EXE="$(readlink "/proc/$ACTIVE_WINDOW_PID/exe" 2>/dev/null)"
      [ -n "$ACTIVE_PROCESS" ] || ACTIVE_PROCESS="unavailable"
      [ -n "$ACTIVE_EXE" ] || ACTIVE_EXE="unavailable"
      ACTIVE_WEBKIT="no"
      if [ -r "/proc/$ACTIVE_WINDOW_PID/maps" ] && grep -Eq '[Ww]eb[Kk]it|[Jj]ava[Ss]cript[Cc]ore|libjsc' "/proc/$ACTIVE_WINDOW_PID/maps" 2>/dev/null; then ACTIVE_WEBKIT="yes"; fi
      say "ACTIVE_WINDOW_OWNER name=$ACTIVE_PROCESS pid=$ACTIVE_WINDOW_PID exe=$ACTIVE_EXE webkit_mapped=$ACTIVE_WEBKIT"
      ;;
  esac
fi
say ""

say "X11 CLIENT LIBRARY AVAILABILITY"
if command -v ldconfig >/dev/null 2>&1; then
  X11_LIBS="$(ldconfig -p 2>/dev/null | grep -E 'lib(X11|xcb|Xext|Xrandr)[.]so' | sed -n '1,20p')"
  if [ -n "$X11_LIBS" ]; then printf '%s\n' "$X11_LIBS" | while IFS= read -r LIB; do [ -n "$LIB" ] && say "LIBRARY $LIB"; done
  else say "No X11 client libraries listed by ldconfig."; fi
else
  for DIRECTORY in /lib /usr/lib /usr/local/lib /app/lib /app/usr/lib; do
    for LIBRARY in "$DIRECTORY"/libX11.so* "$DIRECTORY"/libxcb.so* "$DIRECTORY"/libXext.so* "$DIRECTORY"/libXrandr.so*; do
      if [ -e "$LIBRARY" ] || [ -L "$LIBRARY" ]; then say "LIBRARY $LIBRARY"; fi
    done
  done
fi
say ""

say "X11 SOCKET CLIENT CORRELATION"
X11_SOCKET_AVAILABLE="no"
if [ -r /proc/net/unix ]; then
  DISPLAY_NUMBER="$(printf '%s' "$X_DISPLAY" | sed 's/^.*://; s/[.].*$//')"
  case "$DISPLAY_NUMBER" in ''|*[!0-9]*) DISPLAY_NUMBER="" ;; esac
  if [ -n "$DISPLAY_NUMBER" ]; then X_SOCKET_NAME="X$DISPLAY_NUMBER"; else X_SOCKET_NAME=""; fi
  SOCKET_ROWS="$(awk -v xname="$X_SOCKET_NAME" 'NR > 1 && $7 ~ /^[0-9]+$/ && index($8, ".X11-unix/") > 0 && (xname == "" || $8 ~ ("/" xname "$")) { print $7 "|" $8 }' /proc/net/unix 2>/dev/null)"
  if [ -n "$SOCKET_ROWS" ]; then
    X11_SOCKET_AVAILABLE="yes"
    printf '%s\n' "$SOCKET_ROWS" | while IFS='|' read -r INODE SOCKET_PATH; do [ -n "$INODE" ] && say "X11_SOCKET inode=$INODE path=$SOCKET_PATH"; done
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
            SOCKET_PATH="$(awk -v inode="$SOCKET_INODE" -v xname="$X_SOCKET_NAME" 'NR > 1 && $7 == inode && index($8, ".X11-unix/") > 0 && (xname == "" || $8 ~ ("/" xname "$")) { print $8; exit }' /proc/net/unix 2>/dev/null)"
            if [ -n "$SOCKET_PATH" ]; then say "X11_CLIENT name=$PROC_COMM pid=$PID fd=$(basename "$FD") socket_inode=$SOCKET_INODE path=$SOCKET_PATH"; fi
            ;;
        esac
      done
    done
  else say "No matching local X11 Unix-domain socket was visible in /proc/net/unix."; fi
else say "/proc/net/unix is not readable; X11 socket ownership could not be checked."; fi
if [ "$ACTIVE_QUERY_METHOD" = "none" ] && [ "$X11_SOCKET_AVAILABLE" = "no" ]; then say "No direct active-window query or local X11 socket metadata was available."; fi
say ""
say ""
say "INTERPRETATION"
say "- An active-window PID is the top-level window owner; it does not itself prove a DOM-reading API exists."
say "- An X11 socket-client match shows that a process has an X connection, not that it owns the active window."
say "- No window titles, URLs, page contents, process command lines, environment variables, or process memory are inspected."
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
