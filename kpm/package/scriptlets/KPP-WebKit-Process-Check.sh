#!/bin/sh
# Name: KPP WebKit Process Check
# Read-only process and memory-map metadata probe for the next KPP browser test.
# It does not inspect process memory or read browser/page data.

DOCS="/mnt/us/documents"
REPORT="$DOCS/KPP-WebKit-Process-Check.txt"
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

say "KPP WEBKIT PROCESS CHECK"
say "Generated: $(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null)"
say ""
say "PURPOSE"
say "Identify which running Kindle process has WebKit/JavaScriptCore libraries mapped."
say "Run this while a normally accessible Royal Road chapter is open in KPP."
say ""
say "PRIVACY AND SAFETY"
say "- Reads process names, executable symlink targets, parent PIDs, and /proc/PID/maps only."
say "- Does not read command lines, environment variables, process memory, cookies, browser databases, history, URLs, HTML, or page text."
say "- Sends no LIPC requests, browser actions, JavaScript, or network requests."
say "- Does not modify KPP, navigate, reload, or change any process."
say ""
say "PROCESS RESULTS"
say "The process list below includes KPP/browser-named processes and any process with WebKit or JavaScriptCore mapped."
say ""

CANDIDATE_COUNT=0
WEBKIT_COUNT=0

for MAPS in /proc/[0-9]*/maps; do
  [ -r "$MAPS" ] || continue
  PID="${MAPS#/proc/}"
  PID="${PID%/maps}"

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

  CANDIDATE_COUNT=$((CANDIDATE_COUNT + 1))
  [ -n "$LIBS" ] && WEBKIT_COUNT=$((WEBKIT_COUNT + 1))

  say "PROCESS name=$COMM pid=$PID ppid=$PARENT_PID exe=$EXE"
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
say "INTERPRETATION"
say "- If PlugWebView has WebKit mapped while the Royal Road chapter is open, it is a candidate renderer to investigate next."
say "- If only KPPMainAppV2 has WebKit mapped, the next investigation stays inside KPPMainApp."
say "- A process/library match is not proof that it owns the Royal Road page; it only identifies the next target for static inspection."
say ""
say "Report path: $REPORT"

if ! mv -f "$TEMP" "$REPORT"; then
  echo "ERROR: Could not save the report. Temporary output remains at $TEMP."
  trap - EXIT HUP INT TERM
  exit 1
fi
trap - EXIT HUP INT TERM

echo ""
echo "KPP WebKit process check complete."
echo "Saved report: $REPORT"
echo "Relevant processes: $CANDIDATE_COUNT; WebKit-mapped processes: $WEBKIT_COUNT"
