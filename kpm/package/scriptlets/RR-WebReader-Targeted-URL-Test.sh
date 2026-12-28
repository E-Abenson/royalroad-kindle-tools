#!/bin/sh
# Targeted, read-only WebReader URL-property diagnostic.
set -u
umask 077

DOCS=/mnt/us/documents
SELF="$DOCS/RR-WebReader-Targeted-URL-Test.sh"
ROOT=/mnt/us/.royalroadtools
WORK="$ROOT/webreader-diagnostic"
DROPBOX="$ROOT/dropbox-uploader/dropbox-auto-upload.sh"
LOCK=/tmp/rr-webreader-targeted-url-test.lock
STAMP="$(date '+%Y%m%d-%H%M%S' 2>/dev/null || echo unknown)"
META=
REPORT=
TMP_REPORT=
REMOTE="RR-WebReader-Targeted-URL-Test-$STAMP.txt"

say() { printf '%s\n' "$*"; }

safe_url() {
  printf '%s' "$1" |
    sed -e 's#://[^/@[:space:]]*@#://[credentials-redacted]@#g' \
        -e 's/[?].*/?[query-redacted]/' \
        -e 's/#.*/#[fragment-redacted]/' |
    tr '\r\n\t' '   ' | cut -c 1-512
}

cleanup() {
  [ -z "$META" ] || rm -f "$META"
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

verify_and_read() {
  SERVICE="$1"
  PROPERTY="$2"
  META="$WORK/.rr-targeted-meta-$STAMP-$$"
  : > "$META" || {
    say "PROPERTY service=$SERVICE property=$PROPERTY result=metadata-temp-failed"
    return
  }
  chmod 600 "$META" 2>/dev/null || true

  lipc-probe "$SERVICE" > "$META" 2>&1
  PROBE_RC=$?
  if [ "$PROBE_RC" -ne 0 ]; then
    say "PROPERTY service=$SERVICE property=$PROPERTY result=service-probe-failed exit_code=$PROBE_RC"
    rm -f "$META"; META=
    return
  fi

  if ! awk -v target="$PROPERTY" '$1=="r" && $2=="Str" && $3==target { found=1 } END { exit(found ? 0 : 1) }' "$META"; then
    say "PROPERTY service=$SERVICE property=$PROPERTY result=not-declared-strict-readonly-string"
    rm -f "$META"; META=
    return
  fi
  rm -f "$META"; META=

  VALUE="$(lipc-get-prop "$SERVICE" "$PROPERTY" 2>/dev/null)"
  READ_RC=$?
  VALUE="$(printf '%s' "$VALUE" | tr '\r\n\t' '   ' | cut -c 1-1024)"
  if [ "$READ_RC" -ne 0 ]; then
    say "PROPERTY service=$SERVICE property=$PROPERTY result=read-failed exit_code=$READ_RC"
    return
  fi

  case "$VALUE" in
    http://*|https://*)
      say "PROPERTY service=$SERVICE property=$PROPERTY result=url value=$(safe_url "$VALUE")"
      ;;
    about:*)
      say "PROPERTY service=$SERVICE property=$PROPERTY result=internal-uri value=$(safe_url "$VALUE")"
      ;;
    "")
      say "PROPERTY service=$SERVICE property=$PROPERTY result=empty"
      ;;
    *)
      say "PROPERTY service=$SERVICE property=$PROPERTY result=non-web-value-not-recorded"
      ;;
  esac
}

snapshot() {
  say "============================================================"
  say "SAMPLE=$1"
  say "SAMPLE_TIME=$(date '+%Y-%m-%dT%H:%M:%S%z' 2>/dev/null || echo unknown)"
  verify_and_read com.lab126.appmgrd activeView
  verify_and_read com.lab126.appmgrd peekHistoryView
  verify_and_read com.lab126.kppbrowser getLastOpenPage
}

worker() {
  REPORT="$WORK/$REMOTE"
  TMP_REPORT="$REPORT.tmp"
  [ -d "$LOCK" ] || exit 1
  [ "$(cat "$LOCK/stamp" 2>/dev/null || :)" = "$STAMP" ] || exit 1
  [ "$(id -u 2>/dev/null || echo 1)" = 0 ] || exit 1
  [ ! -L "$WORK" ] || exit 1
  : > "$TMP_REPORT" || exit 1
  chmod 600 "$TMP_REPORT" 2>/dev/null || true
  trap cleanup 0
  trap 'exit 1' HUP INT TERM
  exec >>"$TMP_REPORT"

  say "ROYAL ROAD WEBREADER TARGETED URL-PROPERTY TEST"
  say "Schema: RR-WEBREADER-TARGETED-URL-TEST-V1"
  say "Version: 1.0.0"
  say "Generated: $(date '+%Y-%m-%dT%H:%M:%S%z' 2>/dev/null || echo unknown)"
  say ""
  say "SAFETY AND SCOPE"
  say "- Queries only three named properties after verifying each is declared r Str."
  say "- Uses lipc-probe <service> for metadata and lipc-get-prop for those three properties only."
  say "- Records URL/URI values only; other values are classified and discarded."
  say "- URL credentials, query strings, and fragments are redacted."
  say "- Does not run lipc-probe -a or -v."
  say "- Does not call setters, events, action properties, or hash properties."
  say "- Does not read browser memory, command lines, environment, cookies, page text, or browser storage databases."
  say "- Does not start, stop, signal, or restart any Kindle process or service."
  say "- Does not change Kindle, browser, extension, or KPP settings."
  say ""
  say "DEVICE"
  say "UNAME=$(uname -a 2>/dev/null || echo unavailable)"
  if [ -r /etc/prettyversion.txt ]; then sed -n '1,8p' /etc/prettyversion.txt | sed 's/^/FIRMWARE=/'; else say "FIRMWARE=unavailable"; fi
  say ""
  snapshot immediate
  for WAIT in 30 60 90 120; do
    sleep 30
    snapshot "elapsed_${WAIT}s"
  done
  say "============================================================"
  say "END OF REPORT"
  say "Finished: $(date '+%Y-%m-%dT%H:%M:%S%z' 2>/dev/null || echo unknown)"
  say "Local report: $REPORT"
  mv -f "$TMP_REPORT" "$REPORT" || exit 1
  TMP_REPORT=
  chmod 600 "$REPORT" 2>/dev/null || true

  UPLOAD_LOG="$WORK/RR-WebReader-Targeted-URL-Test-$STAMP-upload.log"
  UPLOAD_STATUS="$WORK/RR-WebReader-Targeted-URL-Test-$STAMP-upload.status"
  if [ -x "$DROPBOX" ]; then
    if "$DROPBOX" "$REPORT" "$REMOTE" > "$UPLOAD_LOG" 2>&1; then
      printf 'upload=success\nremote_name=%s\n' "$REMOTE" > "$UPLOAD_STATUS"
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
mkdir "$LOCK" 2>/dev/null || { say "A targeted URL test is already running; not starting another."; exit 0; }
printf '%s\n' "$STAMP" > "$LOCK/stamp"
setsid /bin/sh -c 'sleep 1; exec /bin/sh "$1" --worker "$2"' sh "$SELF" "$STAMP" </dev/null >/dev/null 2>&1 &
printf '%s\n' "$!" > "$LOCK/pid" 2>/dev/null || true
say "Targeted URL-property test started. Keep Royal Road open during the next two minutes."
say "It reads only three verified read-only string properties and uploads one report."
say "No KPP extension is loaded and no Kindle process is restarted."
exit 0
