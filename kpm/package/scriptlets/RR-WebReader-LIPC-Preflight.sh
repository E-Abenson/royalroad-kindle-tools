#!/bin/sh
# Read-only LIPC command preflight for Kindle WebReader diagnostics.
set -u
umask 077

DOCS=/mnt/us/documents
SELF="$DOCS/RR-WebReader-LIPC-Preflight.sh"
ROOT=/mnt/us/.royalroadtools
WORK="$ROOT/webreader-diagnostic"
DROPBOX="$ROOT/dropbox-uploader/dropbox-auto-upload.sh"
LOCK=/tmp/rr-webreader-lipc-preflight.lock
STAMP="$(date '+%Y%m%d-%H%M%S' 2>/dev/null || echo unknown)"
REPORT=
TMP_REPORT=
OUT=
ERR=
CANDIDATES=
COMMAND_RC=1

say() { printf '%s\n' "$*"; }

print_excerpt() {
  PREFIX="$1"
  FILE="$2"
  MAX_LINES="$3"
  if [ -s "$FILE" ]; then
    awk -v max="$MAX_LINES" '
      NR <= max {
        gsub(/[[:cntrl:]]/, " ")
        print substr($0, 1, 240)
      }
      NR == max + 1 {
        print "[additional lines omitted]"
        exit
      }
    ' "$FILE" | while IFS= read -r LINE; do
      say "$PREFIX: $LINE"
    done
  else
    say "$PREFIX: <empty>"
  fi
}

capture_probe() {
  LABEL="$1"
  shift
  OUT="$WORK/.rr-lipc-preflight-$STAMP-$$.out"
  ERR="$WORK/.rr-lipc-preflight-$STAMP-$$.err"
  : > "$OUT" || return 1
  : > "$ERR" || return 1
  chmod 600 "$OUT" "$ERR" 2>/dev/null || true

  if "$@" > "$OUT" 2> "$ERR"; then
    COMMAND_RC=0
  else
    COMMAND_RC=$?
  fi

  say "COMMAND=$LABEL"
  say "COMMAND_EXIT_CODE=$COMMAND_RC"
  say "STDOUT_EXCERPT_BEGIN"
  print_excerpt "STDOUT" "$OUT" 20
  say "STDOUT_EXCERPT_END"
  say "STDERR_EXCERPT_BEGIN"
  print_excerpt "STDERR" "$ERR" 12
  say "STDERR_EXCERPT_END"
}

cleanup() {
  [ -z "$OUT" ] || rm -f "$OUT"
  [ -z "$ERR" ] || rm -f "$ERR"
  [ -z "$CANDIDATES" ] || rm -f "$CANDIDATES"
  if [ -n "$TMP_REPORT" ] && [ -s "$TMP_REPORT" ] && [ ! -e "$REPORT" ]; then
    printf '%s\n' "Worker stopped early; partial report retained." >> "$TMP_REPORT"
    mv -f "$TMP_REPORT" "$REPORT" 2>/dev/null || true
  else
    [ -z "$TMP_REPORT" ] || rm -f "$TMP_REPORT"
  fi
  if [ -f "$LOCK/stamp" ] && [ "$(cat "$LOCK/stamp" 2>/dev/null)" = "$STAMP" ]; then
    rm -f "$LOCK/stamp" "$LOCK/pid"
    rmdir "$LOCK" 2>/dev/null || true
  fi
}

worker() {
  REPORT="$WORK/RR-WebReader-LIPC-Preflight-$STAMP.txt"
  TMP_REPORT="$REPORT.tmp"
  WORKER_LOG="$WORK/RR-WebReader-LIPC-Preflight-$STAMP-worker.log"
  UPLOAD_LOG="$WORK/RR-WebReader-LIPC-Preflight-$STAMP-upload.log"
  UPLOAD_STATUS="$WORK/RR-WebReader-LIPC-Preflight-$STAMP-upload.status"
  REMOTE="RR-WebReader-LIPC-Preflight-$STAMP.txt"
  CANDIDATES="$WORK/.rr-lipc-preflight-$STAMP-$$.services"

  [ -d "$LOCK" ] || exit 1
  [ "$(cat "$LOCK/stamp" 2>/dev/null || :)" = "$STAMP" ] || exit 1
  [ "$(id -u 2>/dev/null || echo 1)" = 0 ] || exit 1
  [ ! -L "$WORK" ] || exit 1
  : > "$TMP_REPORT" || exit 1
  : > "$WORKER_LOG" || exit 1
  : > "$CANDIDATES" || exit 1
  chmod 600 "$TMP_REPORT" "$WORKER_LOG" "$CANDIDATES" 2>/dev/null || true
  trap cleanup 0
  trap 'exit 1' HUP INT TERM
  exec >>"$TMP_REPORT" 2>>"$WORKER_LOG"

  say "ROYAL ROAD WEBREADER LIPC PREFLIGHT"
  say "Schema: RR-WEBREADER-LIPC-PREFLIGHT-V1"
  say "Version: 1.0.0"
  say "Generated: $(date '+%Y-%m-%dT%H:%M:%S%z' 2>/dev/null || echo unknown)"
  say ""
  say "SAFETY AND SCOPE"
  say "- Runs lipc-probe -l and lipc-probe -a without -v."
  say "- Probes selected service names individually using lipc-probe <service>, without -v."
  say "- Records only service/property metadata and bounded command output excerpts."
  say "- Does not query property values, send events, set properties, or call hash properties."
  say "- Does not read process memory, command lines, environment, cookies, browser databases, or page content."
  say "- Does not start, stop, signal, or restart any Kindle process or service."
  say "- Does not change Kindle, browser, extension, or KPP settings."
  say "- Does not load a KPP extension or native module."
  say ""
  say "DEVICE"
  say "UNAME=$(uname -a 2>/dev/null || echo unavailable)"
  if [ -r /etc/prettyversion.txt ]; then
    sed -n '1,8p' /etc/prettyversion.txt | sed 's/^/FIRMWARE=/'
  else
    say "FIRMWARE=unavailable"
  fi
  say ""

  if ! command -v lipc-probe >/dev/null 2>&1; then
    say "LIPC_PROBE=unavailable"
  else
    say "LIPC_PROBE=available"
    say ""
    say "STEP_1_LIST_SERVICES"
    capture_probe "lipc-probe -l" lipc-probe -l
    LIST_EXIT_CODE="$COMMAND_RC"
    awk '
      NF == 1 &&
      $1 ~ /^[[:alnum:]_.-]+$/ &&
      tolower($1) ~ /(web|browser|webkit|reader|booklet|appmgr)/ {
        print $1
      }
    ' "$OUT" | sort -u | head -n 12 > "$CANDIDATES"
    rm -f "$OUT" "$ERR"
    OUT=
    ERR=

    say ""
    say "STEP_2_FULL_METADATA_INVENTORY"
    capture_probe "lipc-probe -a" lipc-probe -a
    ALL_EXIT_CODE="$COMMAND_RC"
    if [ ! -s "$CANDIDATES" ]; then
      awk '
        /^[^[:space:]]/ &&
        $1 ~ /^[[:alnum:]_.-]+$/ &&
        tolower($1) ~ /(web|browser|webkit|reader|booklet|appmgr)/ {
          print $1
        }
      ' "$OUT" | sort -u | head -n 12 > "$CANDIDATES"
    fi
    rm -f "$OUT" "$ERR"
    OUT=
    ERR=

    say ""
    say "STEP_3_TARGETED_SERVICE_PROBES"
    TARGET_COUNT="$(wc -l < "$CANDIDATES" | tr -d ' ')"
    say "TARGETED_SERVICE_COUNT=$TARGET_COUNT"
    if [ "$TARGET_COUNT" -eq 0 ]; then
      say "TARGETED_SERVICES=none-matched"
    else
      while IFS= read -r SERVICE; do
        case "$SERVICE" in
          ""|*[!A-Za-z0-9._-]*) continue ;;
        esac
        say "TARGET_SERVICE=$SERVICE"
        capture_probe "lipc-probe $SERVICE" lipc-probe "$SERVICE"
        rm -f "$OUT" "$ERR"
        OUT=
        ERR=
        say "TARGET_SERVICE_END=$SERVICE"
      done < "$CANDIDATES"
    fi
    say ""
    say "SUMMARY"
    say "SERVICE_LIST_EXIT_CODE=$LIST_EXIT_CODE"
    say "FULL_INVENTORY_EXIT_CODE=$ALL_EXIT_CODE"
    say "TARGETED_SERVICE_COUNT=$TARGET_COUNT"
    say "TARGETED_SERVICES:"
    if [ -s "$CANDIDATES" ]; then
      while IFS= read -r SERVICE; do
        say "SERVICE=$SERVICE"
      done < "$CANDIDATES"
    else
      say "SERVICE=none"
    fi
  fi

  say ""
  say "END OF REPORT"
  say "Finished: $(date '+%Y-%m-%dT%H:%M:%S%z' 2>/dev/null || echo unknown)"
  say "Local report: $REPORT"
  mv -f "$TMP_REPORT" "$REPORT" || exit 1
  TMP_REPORT=
  chmod 600 "$REPORT" 2>/dev/null || true

  if [ -x "$DROPBOX" ]; then
    if "$DROPBOX" "$REPORT" "$REMOTE" > "$UPLOAD_LOG" 2>&1; then
      {
        printf 'upload=success\n'
        printf 'remote_name=%s\n' "$REMOTE"
        printf 'completed_at=%s\n' "$(date '+%Y-%m-%dT%H:%M:%S%z' 2>/dev/null || echo unknown)"
      } > "$UPLOAD_STATUS"
    else
      RC=$?
      printf 'upload=failed\nexit_code=%s\nlocal_report=%s\n' "$RC" "$REPORT" > "$UPLOAD_STATUS"
    fi
  else
    printf 'upload=unavailable\nlocal_report=%s\n' "$REPORT" > "$UPLOAD_STATUS"
  fi
  chmod 600 "$UPLOAD_STATUS" 2>/dev/null || true
}

if [ "$#" -eq 2 ] && [ "$1" = "--worker" ]; then
  STAMP="$2"
  mkdir -p "$WORK" || exit 1
  worker
  exit 0
fi

[ "$#" -eq 0 ] || { say "This launcher takes no arguments."; exit 2; }
[ "$(id -u 2>/dev/null || echo 1)" = 0 ] || { say "ERROR: Run from the root-enabled script menu."; exit 1; }
[ -d "$DOCS" ] && [ ! -L "$DOCS" ] || { say "ERROR: Kindle Documents is not mounted."; exit 1; }
[ -x "$SELF" ] || { say "ERROR: Installed launcher is missing or not executable."; exit 1; }
command -v setsid >/dev/null 2>&1 || { say "ERROR: setsid is unavailable; nothing was started."; exit 1; }
[ ! -L "$ROOT" ] && [ ! -L "$WORK" ] || { say "ERROR: Refusing to write through a symbolic link."; exit 1; }
mkdir -p "$WORK" || { say "ERROR: Could not create the private report directory."; exit 1; }
chmod 700 "$WORK" 2>/dev/null || true
mkdir "$LOCK" 2>/dev/null || { say "An LIPC preflight is already running; not starting another."; exit 0; }
printf '%s\n' "$STAMP" > "$LOCK/stamp"
setsid /bin/sh -c 'sleep 1; exec /bin/sh "$1" --worker "$2"' sh "$SELF" "$STAMP" </dev/null >/dev/null 2>&1 &
printf '%s\n' "$!" > "$LOCK/pid" 2>/dev/null || true
say "LIPC preflight started. Keep Royal Road open while it runs; it should finish quickly."
say "It tests service listing, full metadata inventory, and selected per-service metadata probes."
say "One report will upload automatically to Dropbox /Kindle tests."
say "It does not query property values or change Kindle state."
exit 0
