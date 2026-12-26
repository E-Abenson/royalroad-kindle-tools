#!/bin/sh
# Read-only LIPC inventory and URI-property test for Kindle WebReader.
set -u
umask 077
DOCS=/mnt/us/documents
SELF="$DOCS/RR-WebReader-IPC-Diagnostic.sh"
ROOT=/mnt/us/.royalroadtools
WORK="$ROOT/webreader-diagnostic"
DROPBOX="$ROOT/dropbox-uploader/dropbox-auto-upload.sh"
LOCK=/tmp/rr-webreader-ipc-diagnostic.lock
STAMP="$(date '+%Y%m%d-%H%M%S' 2>/dev/null || echo unknown)"
RAW=
CANDIDATES=
REPORT=
TMP_REPORT=

say() { printf '%s\n' "$*"; }

safe_url() {
  printf '%s' "$1" |
    sed -e 's#://[^/@[:space:]]*@#://[credentials-redacted]@#g' \
        -e 's/[?].*/?[query-redacted]/' \
        -e 's/#.*/#[fragment-redacted]/' |
    tr '\r\n\t' '   ' | cut -c 1-512
}

cleanup() {
  [ -z "$RAW" ] || rm -f "$RAW"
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

build_inventory() {
  RAW="$WORK/.rr-ipc-raw-$STAMP-$$"
  CANDIDATES="$WORK/.rr-ipc-candidates-$STAMP-$$"
  : > "$CANDIDATES" || exit 1
  chmod 600 "$CANDIDATES" 2>/dev/null || true
  if ! command -v lipc-probe >/dev/null 2>&1; then
    INVENTORY_RESULT=lipc-probe-unavailable
    return
  fi

  # -a lists names/access flags only. Omit -v to avoid unrelated live values.
  lipc-probe -a > "$RAW" 2>&1
  RC=$?
  chmod 600 "$RAW" 2>/dev/null || true
  if [ "$RC" -ne 0 ]; then
    INVENTORY_RESULT="lipc-probe-failed-exit-$RC"
    {
      printf 'INVENTORY_ERROR=%s\n' "$INVENTORY_RESULT"
      sed -n '1,4p' "$RAW" | tr '\r\n\t' '   ' | cut -c 1-160
    } >> "$REPORT"
    rm -f "$RAW"
    RAW=
    return
  fi

  # Record candidate metadata, never property values. Only strictly read-only
  # string URI/URL properties (permission r) are queried later.
  awk '
    /^[^[:space:]]/ && $1 ~ /^[[:alnum:]_.-]+$/ {
      service=$1
      if (tolower(service) ~ /(webreader|browser|webkit)/)
        printf "SERVICE|%s\n", service
      next
    }
    ($1=="r" || $1=="rw" || $1=="w") {
      perm=$1; type=$2; prop=$3; low=tolower(prop)
      if (low ~ /(url|uri)/ &&
          tolower(service) ~ /(webreader|browser|webkit)/) {
        printf "PROPERTY|%s|%s|%s|%s\n", service,perm,type,prop
        if (perm=="r" && type=="Str")
          printf "QUERY_URI|%s|%s\n", service,prop
      } else if (service=="com.lab126.appmgrd" &&
                 prop=="activeApp" && perm=="r" && type=="Str") {
        printf "QUERY_ACTIVE_APP|%s|%s\n", service,prop
      } else if (tolower(service) ~ /(webreader|browser|webkit)/ &&
                 low ~ /(browser|web|page|title|address|active|current|tab|view|navigation|location)/) {
        printf "PROPERTY|%s|%s|%s|%s\n", service,perm,type,prop
      }
    }
  ' "$RAW" > "$CANDIDATES"
  rm -f "$RAW"
  RAW=
  INVENTORY_RESULT=success
}

show_inventory() {
  say "LIPC_INVENTORY_RESULT=$INVENTORY_RESULT"
  if [ -s "$CANDIDATES" ]; then
    say "RELEVANT_SERVICES_AND_PROPERTIES"
    grep -E '^(SERVICE|PROPERTY)\|' "$CANDIDATES" | head -n 80
    say "READONLY_URI_STRING_PROPERTIES=$(awk 'BEGIN { n=0 } /^QUERY_URI[|]/ { n++ } END { print n }' "$CANDIDATES")"
    say "READONLY_ACTIVE_APP_PROPERTIES=$(awk 'BEGIN { n=0 } /^QUERY_ACTIVE_APP[|]/ { n++ } END { print n }' "$CANDIDATES")"
  else
    say "RELEVANT_SERVICES_AND_PROPERTIES=none-found"
    say "READONLY_URI_STRING_PROPERTIES=0"
    say "READONLY_ACTIVE_APP_PROPERTIES=0"
  fi
}

query_properties() {
  if ! command -v lipc-get-prop >/dev/null 2>&1; then
    say "LIPC_QUERY_RESULT=lipc-get-prop-unavailable"
    return
  fi
  COUNT=0
  while IFS='|' read -r KIND SERVICE PROPERTY EXTRA; do
    case "$KIND" in
      QUERY_URI)
        case "$SERVICE" in ""|*[!A-Za-z0-9._-]*) continue ;; esac
        case "$PROPERTY" in ""|*[!A-Za-z0-9_]*) continue ;; esac
        COUNT=$((COUNT + 1))
        [ "$COUNT" -le 25 ] || continue
        VALUE="$(lipc-get-prop "$SERVICE" "$PROPERTY" 2>&1)"
        RC=$?
        VALUE="$(printf '%s' "$VALUE" | tr '\r\n\t' '   ' | cut -c 1-1024)"
        if [ "$RC" -ne 0 ]; then
          say "URI_PROPERTY service=$SERVICE property=$PROPERTY result=read-failed exit_code=$RC"
        else
          case "$VALUE" in
            http://*|https://*)
              say "URI_PROPERTY service=$SERVICE property=$PROPERTY result=url value=$(safe_url "$VALUE")"
              ;;
            about:*)
              say "URI_PROPERTY service=$SERVICE property=$PROPERTY result=internal-uri value=$(safe_url "$VALUE")"
              ;;
            "") say "URI_PROPERTY service=$SERVICE property=$PROPERTY result=empty" ;;
            *) say "URI_PROPERTY service=$SERVICE property=$PROPERTY result=non-web-value-not-recorded" ;;
          esac
        fi
        ;;
      QUERY_ACTIVE_APP)
        VALUE="$(lipc-get-prop "$SERVICE" "$PROPERTY" 2>&1)"
        RC=$?
        VALUE="$(printf '%s' "$VALUE" | tr '\r\n\t' '   ' | cut -c 1-160)"
        case "$VALUE" in
          *[!A-Za-z0-9._:/-]*|"") VALUE="[redacted]" ;;
        esac
        if [ "$RC" -eq 0 ]; then
          say "ACTIVE_APP service=$SERVICE property=$PROPERTY value=$VALUE"
        else
          say "ACTIVE_APP service=$SERVICE property=$PROPERTY result=read-failed exit_code=$RC"
        fi
        ;;
    esac
  done < "$CANDIDATES"
  if [ "$COUNT" -eq 0 ]; then
    say "LIPC_QUERY_RESULT=no-strictly-readonly-url-or-uri-property-found"
  else
    say "LIPC_QUERY_RESULT=completed_uri_queries=$COUNT"
  fi
}

snapshot() {
  say "============================================================"
  say "SAMPLE=$1"
  say "SAMPLE_TIME=$(date '+%Y-%m-%dT%H:%M:%S%z' 2>/dev/null || echo unknown)"
  query_properties
}

worker() {
  REPORT="$WORK/RR-WebReader-IPC-Diagnostic-$STAMP.txt"
  TMP_REPORT="$REPORT.tmp"
  WORKER_LOG="$WORK/RR-WebReader-IPC-Diagnostic-$STAMP-worker.log"
  UPLOAD_LOG="$WORK/RR-WebReader-IPC-Diagnostic-$STAMP-upload.log"
  UPLOAD_STATUS="$WORK/RR-WebReader-IPC-Diagnostic-$STAMP-upload.status"
  REMOTE="RR-WebReader-IPC-Diagnostic-$STAMP.txt"
  [ -d "$LOCK" ] || exit 1
  [ "$(cat "$LOCK/stamp" 2>/dev/null || :)" = "$STAMP" ] || exit 1
  [ "$(id -u 2>/dev/null || echo 1)" = 0 ] || exit 1
  [ ! -L "$WORK" ] || exit 1
  : > "$TMP_REPORT" || exit 1
  : > "$WORKER_LOG" || exit 1
  chmod 600 "$TMP_REPORT" "$WORKER_LOG" 2>/dev/null || true
  trap cleanup 0
  trap 'exit 1' HUP INT TERM
  exec >>"$TMP_REPORT" 2>>"$WORKER_LOG"
  exec 3>>"$WORKER_LOG"

  say "ROYAL ROAD WEBREADER IPC DIAGNOSTIC"
  say "Schema: RR-WEBREADER-READONLY-LIPC-DIAGNOSTIC-V1"
  say "Version: 1.0.0"
  say "Generated: $(date '+%Y-%m-%dT%H:%M:%S%z' 2>/dev/null || echo unknown)"
  say ""
  say "SAFETY AND SCOPE"
  say "- Standalone shell diagnostic; no extension or native module is loaded."
  say "- Uses lipc-probe -a without -v; only property names/access flags are inventoried."
  say "- Queries only Str properties marked strictly read-only (permission r)."
  say "- Uses lipc-get-prop only; no setters or action properties are called."
  say "- Does not read browser memory, command lines, environment, cookies, page text, or browser databases."
  say "- Does not start, stop, signal, or restart any Kindle process or service."
  say "- Does not change Kindle, browser, extension, or KPP settings."
  say "- URL credentials, query strings, and fragments are redacted."
  say "- If no read-only URI property is exposed, the report will say so."
  say ""
  say "DEVICE"
  say "UNAME=$(uname -a 2>/dev/null || echo unavailable)"
  if [ -r /etc/prettyversion.txt ]; then sed -n '1,8p' /etc/prettyversion.txt | sed 's/^/FIRMWARE=/'; else say "FIRMWARE=unavailable"; fi
  say "UPTIME=$(uptime 2>&1 || echo unavailable)"
  say ""
  say "LIPC_INVENTORY"
  build_inventory
  show_inventory
  snapshot immediate
  for WAIT in 30 60 90 120; do
    sleep 30
    LABEL=elapsed_"$WAIT"s
    snapshot "$LABEL"
  done
  say "============================================================"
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
mkdir "$LOCK" 2>/dev/null || { say "An IPC diagnostic is already running; not starting another."; exit 0; }
printf '%s\n' "$STAMP" > "$LOCK/stamp"
setsid /bin/sh -c 'sleep 1; exec /bin/sh "$1" --worker "$2"' sh "$SELF" "$STAMP" </dev/null >/dev/null 2>&1 &
printf '%s\n' "$!" > "$LOCK/pid" 2>/dev/null || true
say "WebReader IPC diagnostic started. Open Royal Road normally during the next two minutes."
say "It reads only strictly read-only LIPC URL/URI properties and uploads one report."
say "It does not load KPP extensions or restart Kindle applications; you may leave the launcher."
exit 0
