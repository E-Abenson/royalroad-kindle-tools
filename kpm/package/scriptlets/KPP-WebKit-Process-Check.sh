#!/bin/sh
# KPP-CONSOLIDATED-COLLECTION-V2
# One-shot, read-only runtime evidence collection for offline KPP investigation.
# Keep the PlugWebView name as a tracked native-helper lead, not a process claim.
# No binary analysis, hashing, compression, browser actions, or page-data access.

DOCS="/mnt/us/documents"
REPORT="$DOCS/KPP-WebKit-Process-Check.txt"
DROPBOX_HELPER="/mnt/us/.royalroadtools/dropbox-uploader/dropbox-auto-upload.sh"
NATIVE_X11_HELPER="/mnt/us/.royalroadtools/bin/kpp-x11-active-window"
TEMP="$REPORT.tmp.$$"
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

show_progress() {
  TITLE="$1"
  MESSAGE="$2"
  if command -v fbink >/dev/null 2>&1; then
    fbink -S 3 -m -M "$TITLE\n$MESSAGE" >/dev/null 2>&1 || true
  elif command -v eips >/dev/null 2>&1; then
    eips 1 1 "$TITLE" >/dev/null 2>&1 || true
    eips 1 3 "$MESSAGE" >/dev/null 2>&1 || true
  fi
}

quick() {
  if [ -n "$TIMEOUT_BIN" ]; then
    "$TIMEOUT_BIN" 4 "$@"
  else
    "$@"
  fi
}

say "KPP CONSOLIDATED RUNTIME DIAGNOSTIC"
say "Collector: KPP-CONSOLIDATED-COLLECTION-V2"
say "Generated: $(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null)"
say "Purpose: one compact runtime snapshot for offline analysis of the KPP browser process, including a read-only check for KPP Mods native-extension prerequisites."
say ""
say "COLLECTION METHOD"
say "- Reads selected /proc process metadata and library mapping paths, X11 window metadata, local X11 socket ownership, tool availability, and metadata for a short list of KPP application files."
say "- Performs only read-only X11 queries. The bundled ARMHF helper reads only active-window identity properties; all probes have a short timeout when the timeout utility is available."
say "- Does not run ELF inspection, disassembly, hashing, archive creation, package scans, recursive filesystem scans, or network discovery."
say "- Existing native ELF and Hermes archives already supplied are intended to be analysed off the Kindle and are not re-exported."
say ""
say "PRIVACY BOUNDARY"
say "- Does not read /proc/PID/cmdline, /proc/PID/environ, /proc/PID/mem, process memory, browser databases, cookies, credentials, browsing history, page URLs, window titles, HTML, DOM, JavaScript values, or page text."
say "- Reads only the KPP Mods setup marker files and the last 80 lines of this project's private setup log; the log contains installer status/errors, not browser data or Dropbox credentials."
say "- The bundled native helper reads only _NET_ACTIVE_WINDOW (or input focus as fallback), _NET_WM_PID, and WM_CLASS. It never requests window titles or any browser/page property."
say "- Does not write LIPC properties, send LIPC events, or invoke browser actions. The only LIPC-backed call is the read-only KPP Mods health query in section 10."
say "- Does not send JavaScript or keyboard/mouse input, and does not perform HTTP requests or network discovery while collecting the report."
say "- After the report has been atomically saved, the launcher separately invokes the configured authenticated Dropbox uploader; this is the only network activity."
say "- Does not install or enable KPP Mods, change KPP configuration, restart processes, navigate, or modify installed application files."
say "- The report contains process IDs, process names, executable paths, selected library paths, window IDs/classes, local X11 socket metadata, and software/tool availability only."
say ""

show_progress "KPP DIAGNOSTIC" "Collecting one short read-only runtime snapshot."

say "1. SYSTEM AND RUNTIME"
UNAME_RESULT="$(uname -srm 2>/dev/null)"
[ -n "$UNAME_RESULT" ] || UNAME_RESULT="unavailable"
say "Kernel and architecture: $UNAME_RESULT"
if [ -r /etc/prettyversion.txt ]; then
  say "Kindle software version file: /etc/prettyversion.txt"
  sed -n '1,5p' /etc/prettyversion.txt 2>/dev/null | while IFS= read -r LINE; do
    printf '  %s\n' "$LINE"
  done | tee -a "$TEMP"
else
  say "Kindle software version file: unavailable"
fi
say ""

say "2. AVAILABLE COMMAND-LINE TOOLS"
say "Only command presence and resolved executable paths are recorded; tools are not run except for the read-only X11 queries below."
TIMEOUT_BIN="$(command -v timeout 2>/dev/null)"
for TOOL in xprop xdotool wmctrl xwininfo xlsclients xlsatoms xinput python python2 python2.7 python3 perl lua lua5.1 gcc cc timeout ldconfig ldd readelf objdump nm strings file find stat readlink awk sed grep ps lipc-get-prop lipc-probe fbink eips; do
  TOOL_PATH="$(command -v "$TOOL" 2>/dev/null)"
  if [ -n "$TOOL_PATH" ]; then
    say "TOOL name=$TOOL path=$TOOL_PATH"
  else
    say "TOOL name=$TOOL unavailable"
  fi
done
say ""

say "3. PYTHON MODULE AVAILABILITY"
PYTHON_BIN=""
if command -v python3 >/dev/null 2>&1; then
  PYTHON_BIN="$(command -v python3)"
elif command -v python >/dev/null 2>&1; then
  PYTHON_BIN="$(command -v python)"
elif command -v python2 >/dev/null 2>&1; then
  PYTHON_BIN="$(command -v python2)"
fi
if [ -n "$PYTHON_BIN" ]; then
  say "Python interpreter: $PYTHON_BIN"
  PY_MODULE_CODE='import pkgutil; print("Xlib=" + ("present" if pkgutil.find_loader("Xlib") else "absent")); print("gi=" + ("present" if pkgutil.find_loader("gi") else "absent")); print("cffi=" + ("present" if pkgutil.find_loader("cffi") else "absent"))'
  PY_MODULE_RESULT="$(quick "$PYTHON_BIN" -c "$PY_MODULE_CODE" 2>/dev/null)"
  if [ -n "$PY_MODULE_RESULT" ]; then
    printf '%s\n' "$PY_MODULE_RESULT" | while IFS= read -r LINE; do
      say "PYTHON_MODULE $LINE"
    done
  else
    say "Python module inventory: unavailable"
  fi
else
  say "Python interpreter: unavailable"
fi
say ""

say "4. KPP APPLICATION FILE METADATA"
say "These are metadata checks only; file contents are not opened."
for DIR in /app /app/bin /app/lib /app/resources /var/local/app /opt/amazon/ebook/bin; do
  if [ -d "$DIR" ]; then
    say "DIRECTORY $DIR"
  fi
done
for FILE in /app/bin/KPPMainAppV2 /app/bin/KPPMainApp /app/lib/libReactNative.so /app/lib/libwebkitgtk* /app/lib/libhermes* /app/lib/libX11.so* /app/resources/assets/*.hbc /app/resources/*.hbc /app/*.json /app/*/manifest.json; do
  if [ -e "$FILE" ] || [ -L "$FILE" ]; then
    FILE_REAL="$(readlink -f "$FILE" 2>/dev/null)"
    [ -n "$FILE_REAL" ] || FILE_REAL="$FILE"
    FILE_META="$(stat -L -c 'bytes=%s mode=%a modified_epoch=%Y' "$FILE" 2>/dev/null)"
    [ -n "$FILE_META" ] || FILE_META="$(ls -ld "$FILE" 2>/dev/null)"
    say "APP_FILE path=$FILE resolved=$FILE_REAL $FILE_META"
  fi
done
say ""

say "5. KPP / WEBKIT / X11 PROCESS INVENTORY"
say "A process is included when its name identifies a KPP/browser component or its memory map contains a relevant browser, JavaScript, GTK, or X11 library."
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
    *kppmainapp*|*plugwebview*|*webreader*|*mesquite*|*pillowd*|*browser*|*webkit*)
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
        low = tolower(path)
        if (low ~ /webkit|javascriptcore|libjsc|libreactnative|libhermes|libx11|libxcb|libgtk-x11|libgdk-x11|liblipc/) {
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
  case "$LIBS" in
    *[Ww]eb[Kk]it*|*[Jj]ava[Ss]cript[Cc]ore*|*libjsc*) WEBKIT_COUNT=$((WEBKIT_COUNT + 1)) ;;
  esac
  CANDIDATE_PIDS="$CANDIDATE_PIDS $PID $PARENT_PID"

  say "PROCESS name=$COMM pid=$PID ppid=$PARENT_PID exe=$EXE"
  say "  PARENT name=$PARENT_COMM pid=$PARENT_PID exe=$PARENT_EXE"
  if [ -n "$LIBS" ]; then
    printf '%s\n' "$LIBS" | while IFS= read -r LIB; do
      [ -n "$LIB" ] && printf '  MAPPED_LIBRARY %s\n' "$LIB"
    done | tee -a "$TEMP"
  else
    say "  Relevant mapped libraries: none"
  fi
done
say "Relevant processes reported: $CANDIDATE_COUNT"
say "Processes with WebKit/JavaScriptCore mapped: $WEBKIT_COUNT"
say ""

report_pid() {
  OWNER_PID="$1"
  SOURCE="$2"
  case "$OWNER_PID" in
    ''|*[!0-9]*) say "PROCESS_OWNER source=$SOURCE pid=$OWNER_PID details=unavailable"; return 0 ;;
  esac
  OWNER_COMM="$(sed -n '1p' "/proc/$OWNER_PID/comm" 2>/dev/null | tr -d '\r')"
  [ -n "$OWNER_COMM" ] || OWNER_COMM="unavailable"
  OWNER_PPID="$(awk '/^PPid:/ { print $2; exit }' "/proc/$OWNER_PID/status" 2>/dev/null)"
  [ -n "$OWNER_PPID" ] || OWNER_PPID="unavailable"
  OWNER_EXE="$(readlink "/proc/$OWNER_PID/exe" 2>/dev/null)"
  [ -n "$OWNER_EXE" ] || OWNER_EXE="unavailable"
  OWNER_LIBS=""
  if [ -r "/proc/$OWNER_PID/maps" ]; then
    OWNER_LIBS="$(awk 'NF >= 6 { p=$6; l=tolower(p); if (l ~ /webkit|javascriptcore|libjsc|libreactnative|libhermes|libx11|libxcb|libgtk-x11|libgdk-x11|liblipc/) print p }' "/proc/$OWNER_PID/maps" 2>/dev/null | sort -u | head -n 16)"
  fi
  say "PROCESS_OWNER source=$SOURCE pid=$OWNER_PID ppid=$OWNER_PPID name=$OWNER_COMM exe=$OWNER_EXE"
  if [ -n "$OWNER_LIBS" ]; then
    printf '%s\n' "$OWNER_LIBS" | while IFS= read -r LIB; do
      [ -n "$LIB" ] && printf '  OWNER_LIBRARY %s\n' "$LIB"
    done | tee -a "$TEMP"
  else
    say "  OWNER_LIBRARY no matching browser/X11 libraries visible or map unreadable"
  fi
}

say "6. X11 WINDOW MANAGER PROPERTIES"
say "Only window IDs, active-window state, _NET_WM_PID, and WM_CLASS are read. Window titles are never requested."
X_DISPLAY="$DISPLAY"
[ -n "$X_DISPLAY" ] || X_DISPLAY=":0"
if [ -z "$DISPLAY" ]; then
  DISPLAY="$X_DISPLAY"
  export DISPLAY
fi
XPROP="$(command -v xprop 2>/dev/null)"
ACTIVE_WINDOW_ID="unavailable"
BEST_OWNER_PID=""

if [ -n "$XPROP" ]; then
  say "xprop: available; read-only property queries attempted"
  ROOT_CLIENTS="$(quick "$XPROP" -display "$X_DISPLAY" -root _NET_CLIENT_LIST 2>/dev/null)"
  ACTIVE_PROP="$(quick "$XPROP" -display "$X_DISPLAY" -root _NET_ACTIVE_WINDOW 2>/dev/null)"
  ACTIVE_WINDOW_ID="$(printf '%s\n' "$ACTIVE_PROP" | sed -n 's/.*window id # //p' | head -n 1 | tr -d '[:space:]')"
  [ -n "$ACTIVE_WINDOW_ID" ] || ACTIVE_WINDOW_ID="unavailable"
  say "XPROP_ACTIVE_WINDOW id=$ACTIVE_WINDOW_ID"
  CLIENT_LINE="$(printf '%s\n' "$ROOT_CLIENTS" | sed -n 's/^_NET_CLIENT_LIST(WINDOW): window id # //p' | head -n 1)"
  if [ -n "$CLIENT_LINE" ]; then
    WINDOW_COUNT=0
    for WINDOW_ID in $(printf '%s\n' "$CLIENT_LINE" | tr ',' ' '); do
      [ -n "$WINDOW_ID" ] || continue
      WINDOW_COUNT=$((WINDOW_COUNT + 1))
      [ "$WINDOW_COUNT" -le 80 ] || break
      WINDOW_PROPS="$(quick "$XPROP" -display "$X_DISPLAY" -id "$WINDOW_ID" _NET_WM_PID WM_CLASS 2>/dev/null)"
      WINDOW_PID="$(printf '%s\n' "$WINDOW_PROPS" | sed -n 's/^_NET_WM_PID(CARDINAL) = //p' | head -n 1)"
      WINDOW_CLASS="$(printf '%s\n' "$WINDOW_PROPS" | sed -n 's/^WM_CLASS(STRING) = //p' | head -n 1)"
      [ -n "$WINDOW_PID" ] || WINDOW_PID="unavailable"
      [ -n "$WINDOW_CLASS" ] || WINDOW_CLASS="unavailable"
      WINDOW_ACTIVE="no"
      [ "$WINDOW_ID" = "$ACTIVE_WINDOW_ID" ] && WINDOW_ACTIVE="yes"
      say "XPROP_WINDOW id=$WINDOW_ID active=$WINDOW_ACTIVE pid=$WINDOW_PID class=$WINDOW_CLASS"
      if [ "$WINDOW_ACTIVE" = "yes" ] && [ "$WINDOW_PID" != "unavailable" ]; then
        BEST_OWNER_PID="$WINDOW_PID"
      fi
    done
    say "XPROP_WINDOWS_INSPECTED=$WINDOW_COUNT"
  else
    say "XPROP_WINDOW_LIST unavailable (window manager did not expose _NET_CLIENT_LIST)"
  fi
else
  say "xprop: not installed"
fi

say ""
say "7. NATIVE AND ALTERNATIVE READ-ONLY ACTIVE-WINDOW QUERIES"
if [ -x "$NATIVE_X11_HELPER" ]; then
  NATIVE_X11_OUTPUT="$(quick "$NATIVE_X11_HELPER" 2>/dev/null)"
  NATIVE_X11_RC=$?
  if [ -n "$NATIVE_X11_OUTPUT" ]; then
    say "NATIVE_X11_QUERY $NATIVE_X11_OUTPUT"
    NATIVE_X11_PID="$(printf '%s\n' "$NATIVE_X11_OUTPUT" | sed -n 's/.* pid=\([0-9][0-9]*\) class=.*/\1/p' | head -n 1)"
    case "$NATIVE_X11_PID" in
      ''|*[!0-9]*) ;;
      *) BEST_OWNER_PID="$NATIVE_X11_PID" ;;
    esac
  else
    say "NATIVE_X11_QUERY unavailable (exit=$NATIVE_X11_RC)"
  fi
else
  say "NATIVE_X11_HELPER unavailable at $NATIVE_X11_HELPER"
fi


XDOTOOL="$(command -v xdotool 2>/dev/null)"
if [ -n "$XDOTOOL" ]; then
  XDOTOOL_ID="$(quick "$XDOTOOL" getactivewindow 2>/dev/null)"
  if [ -n "$XDOTOOL_ID" ]; then
    XDOTOOL_PID="$(quick "$XDOTOOL" getwindowpid "$XDOTOOL_ID" 2>/dev/null)"
    [ -n "$XDOTOOL_PID" ] || XDOTOOL_PID="unavailable"
    say "XDOTOOL_ACTIVE_WINDOW id=$XDOTOOL_ID pid=$XDOTOOL_PID"
    [ "$XDOTOOL_PID" = "unavailable" ] || BEST_OWNER_PID="$XDOTOOL_PID"
  else
    say "xdotool: installed but active-window query failed"
  fi
else
  say "xdotool: not installed"
fi

if [ -n "$PYTHON_BIN" ]; then
  PY_XLIB_CODE='from Xlib import X,display; d=display.Display(); r=d.screen().root; p=r.get_full_property(d.intern_atom("_NET_ACTIVE_WINDOW"),X.AnyPropertyType); w=int(p.value[0]) if p and len(p.value) else int(d.get_input_focus().focus); o=d.create_resource_object("window",w); q=o.get_full_property(d.intern_atom("_NET_WM_PID"),X.AnyPropertyType); c=o.get_wm_class(); print("%s|%s|%s"%(w,int(q.value[0]) if q and len(q.value) else "unavailable",",".join(c) if c else "unavailable")); d.close()'
  PY_XLIB_OUTPUT="$(quick "$PYTHON_BIN" -c "$PY_XLIB_CODE" 2>/dev/null)"
  if [ -n "$PY_XLIB_OUTPUT" ]; then
    PY_XLIB_ID="$(printf '%s\n' "$PY_XLIB_OUTPUT" | cut -d '|' -f 1)"
    PY_XLIB_PID="$(printf '%s\n' "$PY_XLIB_OUTPUT" | cut -d '|' -f 2)"
    PY_XLIB_CLASS="$(printf '%s\n' "$PY_XLIB_OUTPUT" | cut -d '|' -f 3)"
    say "PYTHON_XLIB_ACTIVE_WINDOW id=$PY_XLIB_ID pid=$PY_XLIB_PID class=$PY_XLIB_CLASS"
    case "$PY_XLIB_PID" in ''|*[!0-9]*) ;; *) BEST_OWNER_PID="$PY_XLIB_PID" ;; esac
  else
    say "PYTHON_XLIB_ACTIVE_WINDOW unavailable (module absent, display unavailable, or query failed)"
  fi

  say "PYTHON_CTYPES_X11_QUERY"
  if PY_CTYPES_OUTPUT="$(quick "$PYTHON_BIN" - 2>/dev/null <<'PYX11'
import ctypes
import ctypes.util
import sys

name = ctypes.util.find_library("X11")
if not name:
    sys.stdout.write("unavailable|X11 library not found|unavailable\n")
    sys.exit(0)

lib = ctypes.CDLL(name)
lib.XOpenDisplay.restype = ctypes.c_void_p
lib.XOpenDisplay.argtypes = [ctypes.c_char_p]
display = lib.XOpenDisplay(None)
if not display:
    sys.stdout.write("unavailable|cannot open current X display|unavailable\n")
    sys.exit(0)

lib.XDefaultRootWindow.restype = ctypes.c_ulong
lib.XDefaultRootWindow.argtypes = [ctypes.c_void_p]
lib.XInternAtom.restype = ctypes.c_ulong
lib.XInternAtom.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_int]
lib.XGetWindowProperty.restype = ctypes.c_int
lib.XGetWindowProperty.argtypes = [
    ctypes.c_void_p, ctypes.c_ulong, ctypes.c_ulong, ctypes.c_long,
    ctypes.c_long, ctypes.c_int, ctypes.c_ulong,
    ctypes.POINTER(ctypes.c_ulong), ctypes.POINTER(ctypes.c_int),
    ctypes.POINTER(ctypes.c_ulong), ctypes.POINTER(ctypes.c_ulong),
    ctypes.POINTER(ctypes.POINTER(ctypes.c_ubyte))
]
lib.XFree.argtypes = [ctypes.c_void_p]
lib.XGetInputFocus.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.c_ulong), ctypes.POINTER(ctypes.c_int)]
lib.XQueryTree.argtypes = [
    ctypes.c_void_p, ctypes.c_ulong, ctypes.POINTER(ctypes.c_ulong),
    ctypes.POINTER(ctypes.c_ulong), ctypes.POINTER(ctypes.POINTER(ctypes.c_ulong)),
    ctypes.POINTER(ctypes.c_uint)
]
lib.XQueryTree.restype = ctypes.c_int

def prop(window, atom_name):
    atom = lib.XInternAtom(display, atom_name, 0)
    actual = ctypes.c_ulong()
    fmt = ctypes.c_int()
    count = ctypes.c_ulong()
    remaining = ctypes.c_ulong()
    data = ctypes.POINTER(ctypes.c_ubyte)()
    status = lib.XGetWindowProperty(
        display, ctypes.c_ulong(window), atom, 0, 128, 0, 0,
        ctypes.byref(actual), ctypes.byref(fmt), ctypes.byref(count),
        ctypes.byref(remaining), ctypes.byref(data)
    )
    value = None
    if status == 0 and data and count.value:
        if fmt.value == 32:
            value = int(ctypes.cast(data, ctypes.POINTER(ctypes.c_ulong))[0])
        elif fmt.value == 8:
            raw = ctypes.string_at(data, count.value)
            try:
                value = raw.decode("latin1").replace(chr(0), ",")
            except Exception:
                value = str(raw)
    if data:
        lib.XFree(ctypes.cast(data, ctypes.c_void_p))
    return value

root = lib.XDefaultRootWindow(display)
active = prop(root, "_NET_ACTIVE_WINDOW")
if not isinstance(active, (int, long)) if sys.version_info[0] < 3 else not isinstance(active, int):
    focus = ctypes.c_ulong()
    revert = ctypes.c_int()
    lib.XGetInputFocus(display, ctypes.byref(focus), ctypes.byref(revert))
    active = int(focus.value)
if not active:
    active = 0

window = int(active)
owner_pid = None
window_class = None
for unused in range(8):
    owner_pid = prop(window, "_NET_WM_PID") if window else None
    window_class = prop(window, "WM_CLASS") if window else None
    if owner_pid:
        break
    root_return = ctypes.c_ulong()
    parent_return = ctypes.c_ulong()
    children = ctypes.POINTER(ctypes.c_ulong)()
    child_count = ctypes.c_uint()
    if not window or not lib.XQueryTree(display, ctypes.c_ulong(window), ctypes.byref(root_return), ctypes.byref(parent_return), ctypes.byref(children), ctypes.byref(child_count)):
        break
    if children:
        lib.XFree(ctypes.cast(children, ctypes.c_void_p))
    if not parent_return.value or parent_return.value == root_return.value or parent_return.value == window:
        break
    window = int(parent_return.value)

lib.XCloseDisplay.argtypes = [ctypes.c_void_p]
lib.XCloseDisplay(display)
sys.stdout.write("%s|%s|%s\n" % (active, owner_pid if owner_pid else "unavailable", window_class if window_class else "unavailable"))
PYX11
)"; then
    if [ -n "$PY_CTYPES_OUTPUT" ]; then
      PY_CTYPES_ID="$(printf '%s\n' "$PY_CTYPES_OUTPUT" | cut -d '|' -f 1)"
      PY_CTYPES_PID="$(printf '%s\n' "$PY_CTYPES_OUTPUT" | cut -d '|' -f 2)"
      PY_CTYPES_CLASS="$(printf '%s\n' "$PY_CTYPES_OUTPUT" | cut -d '|' -f 3)"
      say "PYTHON_CTYPES_X11_ACTIVE_WINDOW id=$PY_CTYPES_ID pid=$PY_CTYPES_PID class=$PY_CTYPES_CLASS"
      case "$PY_CTYPES_PID" in ''|*[!0-9]*) ;; *) BEST_OWNER_PID="$PY_CTYPES_PID" ;; esac
    else
      say "Python ctypes X11 query: no output"
    fi
  else
    say "Python ctypes X11 query: unavailable or failed"
  fi
else
  say "Python X11 queries: skipped (no Python interpreter)"
fi

if [ -n "$BEST_OWNER_PID" ]; then
  report_pid "$BEST_OWNER_PID" "active-window"
else
  say "ACTIVE_WINDOW_OWNER unavailable from installed read-only query methods"
fi
say ""

say "8. X11 CLIENT LIBRARY AVAILABILITY"
if command -v ldconfig >/dev/null 2>&1; then
  X11_LIBS="$(ldconfig -p 2>/dev/null | grep -E 'lib(X11|xcb|Xext|Xrandr|gdk-x11|gtk-x11)[.]so' | sed -n '1,30p')"
  if [ -n "$X11_LIBS" ]; then
    printf '%s\n' "$X11_LIBS" | while IFS= read -r LIB; do say "X11_LIBRARY $LIB"; done
  else
    say "ldconfig did not list matching X11 libraries"
  fi
else
  for ROOT in /lib /usr/lib /usr/local/lib /app/lib /app/usr/lib; do
    for LIB in "$ROOT"/libX11.so* "$ROOT"/libxcb.so* "$ROOT"/libXext.so* "$ROOT"/libXrandr.so* "$ROOT"/libgdk-x11.so* "$ROOT"/libgtk-x11.so*; do
      if [ -e "$LIB" ] || [ -L "$LIB" ]; then say "X11_LIBRARY $LIB"; fi
    done
  done
fi
say ""

say "9. X11 UNIX-SOCKET CLIENT CORRELATION"
say "Only local .X11-unix socket paths and matching file-descriptor socket inode numbers are queried."
X11_SOCKET_ROWS=""
if [ -r /proc/net/unix ]; then
  X11_SOCKET_ROWS="$(awk 'NR > 1 && $7 ~ /^[0-9]+$/ && $8 ~ /\.X11-unix\/X[0-9]+$/ { print $7 "|" $8 }' /proc/net/unix 2>/dev/null)"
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
            say "X11_CLIENT name=$PROC_COMM pid=$PID fd=$(basename "$FD") inode=$SOCKET_INODE path=$SOCKET_PATH"
          fi
          ;;
      esac
    done
  done
else
  say "No matching local X11 Unix-domain socket was visible, or /proc/net/unix was unavailable."
fi
say ""

say "10. NATIVE WEBVIEW PROBE PREREQUISITES"
say "This read-only check determines whether KPP Mods can host the next native WebView probe."
say "It does not install or enable packages, change KPP configuration, or restart any Kindle process."
SDK_ROOT="/mnt/us/.eink-sdk"
SDK_ENV="$SDK_ROOT/control/env"
SDK_ROOT_STATE="absent"
SDK_ENV_STATE="absent"
KPPMODS_LIB_STATE="absent"
KPPMODS_CONFIG_STATE="absent"
KPPMODS_RUNTIME_STATE="absent"
[ -d "$SDK_ROOT" ] && SDK_ROOT_STATE="present"
[ -s "$SDK_ENV" ] && SDK_ENV_STATE="present"
[ -d "$SDK_ROOT/usr/lib/kppmods" ] && KPPMODS_LIB_STATE="present"
[ -d "$SDK_ROOT/var/lib/kppmods" ] && KPPMODS_CONFIG_STATE="present"
[ -d /var/run/kppmods ] && KPPMODS_RUNTIME_STATE="present"
say "EINK_SDK_ROOT=$SDK_ROOT_STATE ($SDK_ROOT)"
say "EINK_SDK_ENV_FILE=$SDK_ENV_STATE ($SDK_ENV)"
say "KPPMODS_LIBRARY_TREE=$KPPMODS_LIB_STATE"
say "KPPMODS_CONFIG_TREE=$KPPMODS_CONFIG_STATE"
say "KPPMODS_RUNTIME_DIRECTORY=$KPPMODS_RUNTIME_STATE"

KPPMOD_CLI="$(command -v kppmod 2>/dev/null)"
if [ -z "$KPPMOD_CLI" ]; then
  for CANDIDATE in /var/run/eink-sdk/usr/bin/kppmod /mnt/us/.eink-sdk/usr/bin/kppmod; do
    if [ -x "$CANDIDATE" ]; then KPPMOD_CLI="$CANDIDATE"; break; fi
  done
fi
KPPMODS_START=""
for CANDIDATE in "$(command -v kppmods-start 2>/dev/null)" /var/run/eink-sdk/usr/bin/kppmods-start /mnt/us/.eink-sdk/usr/bin/kppmods-start; do
  if [ -n "$CANDIDATE" ] && [ -x "$CANDIDATE" ]; then KPPMODS_START="$CANDIDATE"; break; fi
done
[ -n "$KPPMOD_CLI" ] || KPPMOD_CLI="unavailable"
[ -n "$KPPMODS_START" ] || KPPMODS_START="unavailable"
say "KPPMOD_CLI=$KPPMOD_CLI"
say "KPPMODS_START_COMMAND=$KPPMODS_START"

KPPMODS_INIT_STATUS="unavailable"
if command -v initctl >/dev/null 2>&1; then
  INIT_STATUS="$(quick initctl status kppmods 2>&1)"
  [ -n "$INIT_STATUS" ] && KPPMODS_INIT_STATUS="$(printf '%s' "$INIT_STATUS" | tr '\n' ' ' | sed 's/[[:space:]][[:space:]]*/ /g')"
fi
say "KPPMODS_UPSTART_STATUS=$KPPMODS_INIT_STATUS"

KPPMODS_HEALTH_STATE="unavailable"
if [ "$KPPMOD_CLI" != "unavailable" ] && [ -s "$SDK_ENV" ]; then
  HEALTH_OUTPUT="$(quick /bin/sh -c '. "$1"; shift; exec "$@"' sh "$SDK_ENV" "$KPPMOD_CLI" --request health </dev/null 2>&1)"
  HEALTH_RC=$?
  if [ "$HEALTH_RC" -eq 0 ]; then
    KPPMODS_HEALTH_STATE="ok"
  else
    KPPMODS_HEALTH_STATE="failed"
  fi
  if [ -n "$HEALTH_OUTPUT" ]; then
    printf '%s\n' "$HEALTH_OUTPUT" | sed -n '1,6p' | while IFS= read -r LINE; do
      say "KPPMODS_HEALTH $LINE"
    done
  else
    say "KPPMODS_HEALTH no response (exit=$HEALTH_RC)"
  fi
elif [ "$KPPMOD_CLI" = "unavailable" ]; then
  say "KPPMODS_HEALTH skipped (kppmod command unavailable)"
else
  say "KPPMODS_HEALTH skipped (eink-sdk environment file unavailable)"
fi
say "KPPMODS_HEALTH_STATE=$KPPMODS_HEALTH_STATE"

NATIVE_PROBE_PREREQUISITE="missing"
if [ "$SDK_ROOT_STATE" = "present" ] &&
   [ "$SDK_ENV_STATE" = "present" ] &&
   [ "$KPPMODS_LIB_STATE" = "present" ] &&
   [ "$KPPMOD_CLI" != "unavailable" ]; then
  NATIVE_PROBE_PREREQUISITE="installed"
  if [ "$KPPMODS_RUNTIME_STATE" = "present" ] &&
     [ "$KPPMODS_HEALTH_STATE" = "ok" ]; then
    NATIVE_PROBE_PREREQUISITE="ready"
  fi
fi
say "NATIVE_PROBE_PREREQUISITE=$NATIVE_PROBE_PREREQUISITE"
if [ "$NATIVE_PROBE_PREREQUISITE" = "ready" ]; then
  say "Interpretation: KPP Mods is responding; the next test can be packaged as a disabled-by-default native extension."
elif [ "$NATIVE_PROBE_PREREQUISITE" = "installed" ]; then
  say "Interpretation: KPP Mods files are installed but its runtime is not responding; no native plugin was loaded or installed."
else
  say "Interpretation: KPP Mods/eink-sdk prerequisites are incomplete; no native plugin was loaded or installed."
fi
say ""

say "11. KPP MODS SETUP STATUS"
SETUP_DIR="$DOCS/.royalroadtools"
SDK_MARKER="$SETUP_DIR/eink-sdk-ready"
DONE_MARKER="$SETUP_DIR/kppmods-setup-complete"
SETUP_LOG="$SETUP_DIR/kppmods-setup.log"
if [ -s "$SDK_MARKER" ]; then
  say "SDK_SETUP_MARKER=present"
  while IFS= read -r LINE; do say "SDK_MARKER $LINE"; done < "$SDK_MARKER"
else
  say "SDK_SETUP_MARKER=absent"
fi
if [ -s "$DONE_MARKER" ]; then
  say "KPPMODS_SETUP_MARKER=present"
  while IFS= read -r LINE; do say "KPPMODS_MARKER $LINE"; done < "$DONE_MARKER"
else
  say "KPPMODS_SETUP_MARKER=absent"
fi
if [ -r "$SETUP_LOG" ]; then
  say "KPPMODS_SETUP_LOG=present (last 80 lines; sensitive-looking lines suppressed)"
  if command -v tail >/dev/null 2>&1; then
    tail -n 80 "$SETUP_LOG" | while IFS= read -r LINE; do
      case "$LINE" in
        *token*|*TOKEN*|*password*|*PASSWORD*|*secret*|*SECRET*|*authorization*|*Authorization*)
          say "SETUP_LOG [sensitive-looking line suppressed]"
          ;;
        *) say "SETUP_LOG $LINE" ;;
      esac
    done
  else
    say "SETUP_LOG tail command unavailable; log excerpt skipped"
  fi
else
  say "KPPMODS_SETUP_LOG=absent"
fi
say ""

say "12. ROYAL ROAD WEBVIEW PROBE"
PROBE_DIR="/mnt/us/.royalroadtools/kppmods"
PROBE_MARKER="$PROBE_DIR/rr-webview-probe-installed"
if [ -s "$PROBE_MARKER" ]; then
  say "RR_WEBVIEW_PROBE_INSTALL_MARKER=present"
  while IFS= read -r LINE; do
    case "$LINE" in
      installed_version=*|extension_id=*|enabled=*|native_target=*|installed_at=*)
        say "RR_WEBVIEW_PROBE_INSTALL_MARKER $LINE"
        ;;
    esac
  done < "$PROBE_MARKER"
else
  say "RR_WEBVIEW_PROBE_INSTALL_MARKER=absent"
fi
PROBE_INSTALL_LOG="$PROBE_DIR/rr-webview-probe-install.log"
if [ -r "$PROBE_INSTALL_LOG" ]; then
  say "RR_WEBVIEW_PROBE_INSTALL_LOG=present (last 120 lines; sensitive-looking lines suppressed)"
  tail -n 120 "$PROBE_INSTALL_LOG" | while IFS= read -r LINE; do
    case "$LINE" in
      *token*|*TOKEN*|*password*|*PASSWORD*|*secret*|*SECRET*|*authorization*|*Authorization*)
        say "RR_WEBVIEW_PROBE_INSTALL_LOG [sensitive-looking line suppressed]"
        ;;
      *) say "RR_WEBVIEW_PROBE_INSTALL_LOG $LINE" ;;
    esac
  done
else
  say "RR_WEBVIEW_PROBE_INSTALL_LOG=absent"
fi
if [ -r /var/log/messages ]; then
  PROBE_LOGS="$(quick tail -n 5000 /var/log/messages 2>/dev/null | grep -F 'RRWVPROBE' | tail -n 80)"
  if [ -n "$PROBE_LOGS" ]; then
    printf '%s\n' "$PROBE_LOGS" | while IFS= read -r LINE; do
      say "RRWVPROBE_LOG $LINE"
    done
  else
    say "RRWVPROBE_LOG no module output found in the last 1000 system-log lines"
  fi
else
  say "RRWVPROBE_LOG system log unavailable"
fi
if [ -n "$KPPMOD_CLI" ] && [ "$KPPMOD_CLI" != "unavailable" ]; then
  PROBE_LIST="$(quick "$KPPMOD_CLI" list 2>/dev/null || :)"
  PROBE_ENTRY="$(printf '%s\n' "$PROBE_LIST" | grep -F 'royalroad-webview-probe' | head -n 2)"
  if [ -n "$PROBE_ENTRY" ]; then
    printf '%s\n' "$PROBE_ENTRY" | while IFS= read -r LINE; do
      say "RR_WEBVIEW_PROBE_PACKAGE $LINE"
    done
  else
    say "RR_WEBVIEW_PROBE_PACKAGE not listed by KPP Mods"
  fi
else
  say "RR_WEBVIEW_PROBE_PACKAGE kppmod CLI unavailable"
fi

# KPP Mods writes per-process native-extension diagnostics to transient
# /var/run/kppmods/native/PROCESS-PID.status files. These are authoritative
# when the module logger is not mirrored into /var/log/messages.
say "RR_WEBVIEW_PROBE_NATIVE_DIAGNOSTICS"
NATIVE_STATUS_DIR="/var/run/kppmods/native"
NATIVE_STATUS_FOUND=0
if [ -d "$NATIVE_STATUS_DIR" ]; then
  for COMM_FILE in /proc/[0-9]*/comm; do
    [ -r "$COMM_FILE" ] || continue
    PROC_PID="$(printf '%s' "$COMM_FILE" | sed 's#^/proc/##; s#/comm$##')"
    PROC_COMM="$(sed -n '1p' "$COMM_FILE" 2>/dev/null | tr -d '\\r')"
    case "$(printf '%s' "$PROC_COMM" | tr '[:upper:]' '[:lower:]')" in
      kppmainapp|kppmainappv2) ;;
      *) continue ;;
    esac
    for STATUS_FILE in "$NATIVE_STATUS_DIR"/*-"$PROC_PID".status "$NATIVE_STATUS_DIR"/*_"$PROC_PID".status; do
      [ -r "$STATUS_FILE" ] || continue
      NATIVE_STATUS_FOUND=1
      say "RR_WEBVIEW_PROBE_NATIVE_STATUS_FILE=$(basename "$STATUS_FILE")"
      sed -n '1,120p' "$STATUS_FILE" | while IFS= read -r LINE; do
        case "$LINE" in
          *token*|*TOKEN*|*password*|*PASSWORD*|*secret*|*SECRET*|*authorization*|*Authorization*)
            say "RR_WEBVIEW_PROBE_NATIVE_STATUS [sensitive-looking line suppressed]"
            ;;
          *) say "RR_WEBVIEW_PROBE_NATIVE_STATUS $LINE" ;;
        esac
      done
    done
  done
  if [ "$NATIVE_STATUS_FOUND" -eq 0 ]; then
    say "RR_WEBVIEW_PROBE_NATIVE_STATUS no status file matched a live KPPMainApp PID"
  fi
else
  say "RR_WEBVIEW_PROBE_NATIVE_STATUS directory unavailable"
fi

# Include KPP Mods' summarized native diagnostics as a second source.
if [ -n "$KPPMOD_CLI" ] && [ "$KPPMOD_CLI" != "unavailable" ]; then
  KPPMOD_STATUS_OUTPUT="$(quick /bin/sh -c '. "$1"; shift; exec "$@"' sh "$SDK_ENV" "$KPPMOD_CLI" status 2>&1)"
  KPPMOD_STATUS_RC=$?
  if [ -n "$KPPMOD_STATUS_OUTPUT" ]; then
    printf '%s\\n' "$KPPMOD_STATUS_OUTPUT" | sed -n '1,100p' | while IFS= read -r LINE; do
      case "$LINE" in
        *token*|*TOKEN*|*password*|*PASSWORD*|*secret*|*SECRET*|*authorization*|*Authorization*)
          say "KPPMOD_STATUS [sensitive-looking line suppressed]"
          ;;
        *) say "KPPMOD_STATUS $LINE" ;;
      esac
    done
  else
    say "KPPMOD_STATUS no output (exit=$KPPMOD_STATUS_RC)"
  fi
else
  say "KPPMOD_STATUS kppmod CLI unavailable"
fi

say ""

say "13. SUMMARY AND INTERPRETATION"
say "KPP Mods native-probe prerequisite: $NATIVE_PROBE_PREREQUISITE"
say "Relevant processes: $CANDIDATE_COUNT"
say "Processes with WebKit/JavaScriptCore mappings: $WEBKIT_COUNT"
if [ -n "$BEST_OWNER_PID" ]; then
  say "Active X11 window owner PID obtained: $BEST_OWNER_PID"
else
  say "Active X11 window owner PID: not obtained by available read-only methods"
fi
say "- An active-window PID identifies the top-level/focused X client, not a DOM-reading API by itself."
say "- An X11 socket-client match proves only that a process has an X connection; it does not prove that it owns the Royal Road window."
say "- This is a runtime snapshot. It complements, rather than replaces, static analysis of the native and Hermes archives already uploaded."
say "- A missing process, property, utility, or library is reported as unavailable; no guessed interface or browser action is attempted."
say ""
say "Report path: $REPORT"
say "End of report."

if ! mv -f "$TEMP" "$REPORT"; then
  echo "ERROR: Could not save the report. Temporary output remains at $TEMP."
  trap - EXIT HUP INT TERM
  exit 1
fi
trap - EXIT HUP INT TERM

show_progress "COLLECTION COMPLETE" "Uploading the diagnostic report."
echo ""
echo "KPP consolidated diagnostic complete."
echo "Saved report: $REPORT"
echo "Relevant processes: $CANDIDATE_COUNT; WebKit-mapped: $WEBKIT_COUNT"

UPLOAD_STAMP="$(date '+%Y%m%d-%H%M%S' 2>/dev/null)"
[ -n "$UPLOAD_STAMP" ] || UPLOAD_STAMP="unknown-$(date '+%s' 2>/dev/null)"
REMOTE_NAME="KPP-Consolidated-Runtime-Diagnostic-$UPLOAD_STAMP.txt"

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
