#!/bin/sh
set -eu

SCRIPT="kpm/package/scriptlets/RR-WebReader-LIPC-Preflight.sh"
test -s "$SCRIPT"
sh -n "$SCRIPT"

# The preflight uses the documented read-only listing and metadata forms.
grep -Fq 'lipc-probe -l' "$SCRIPT"
grep -Fq 'lipc-probe -a' "$SCRIPT"
grep -Fq 'lipc-probe "$SERVICE"' "$SCRIPT"
grep -Fq '2> "$ERR"' "$SCRIPT"
grep -Fq 'COMMAND_EXIT_CODE=$COMMAND_RC' "$SCRIPT"
grep -Fq 'RR-WebReader-LIPC-Preflight-' "$SCRIPT"
grep -Fq 'DROPBOX' "$SCRIPT"

# It must not request verbose live values or read/write LIPC properties.
if grep -Eiq 'lipc-probe[[:space:]]+-a[[:space:]]+-v|lipc-get-prop|lipc-set-prop|lipc-hash-prop|lipc-send-event|lipc-wait-event' "$SCRIPT"; then
  echo "LIPC preflight contains a verbose/value query or a state-changing LIPC operation."
  exit 1
fi

# It must not control processes/services, inspect browser internals, or edit settings.
if grep -Eiq 'initctl[[:space:]]+(start|stop|restart)|(^|[;&|[:space:]])kill[[:space:]]|(^|[;&|[:space:]])(reboot|shutdown)([[:space:]]|$)|/proc/[^ ]*/(mem|cmdline|environ)|KPPBrowser[.]db|disabled[.]json|/var/local/kppmods|/mnt/us/[.]eink-sdk' "$SCRIPT"; then
  echo "LIPC preflight contains a prohibited process, browser, or KPP operation."
  exit 1
fi

grep -Fq 'lipc-probe-unavailable' "$SCRIPT" || grep -Fq 'LIPC_PROBE=available' "$SCRIPT"
grep -Fq 'head -n 12' "$SCRIPT"
grep -Fq 'head -n 20' "$SCRIPT"
grep -Fq 'lipc-probe "$SERVICE"' "$SCRIPT"

echo "LIPC preflight is syntactically valid and limited to bounded, read-only service metadata probes."
