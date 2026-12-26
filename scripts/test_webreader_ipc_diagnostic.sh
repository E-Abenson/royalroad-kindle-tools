#!/bin/sh
set -eu

SCRIPT="kpm/package/scriptlets/RR-WebReader-IPC-Diagnostic.sh"
test -s "$SCRIPT"
sh -n "$SCRIPT"

# The IPC diagnostic may inventory LIPC and GET only properties marked
# strictly read-only in lipc-probe's access flags.
grep -Fq 'lipc-probe -a' "$SCRIPT"
grep -Fq 'lipc-get-prop' "$SCRIPT"
grep -Fq 'permission == "r" && type == "Str"' "$SCRIPT"
grep -Fq 'QUERY_URI|' "$SCRIPT"
grep -Fq 'query-redacted' "$SCRIPT"

# Never use verbose inventory (which includes live values), setters, hash
# property calls, events, service control, or process signals.
if grep -Eiq 'lipc-probe[[:space:]]+-a[[:space:]]+-v|lipc-set-prop|lipc-hash-prop|lipc-send-event|lipc-wait-event|initctl[[:space:]]+(start|stop|restart)|(^|[;&|[:space:]])kill[[:space:]]|(^|[;&|[:space:]])(reboot|shutdown)([[:space:]]|$)' "$SCRIPT"; then
  echo "WebReader IPC diagnostic contains a prohibited or state-changing operation."
  exit 1
fi

# Do not inspect process memory, arguments, environment, or browser databases.
if grep -Eiq '/proc/[^ ]*/(mem|cmdline|environ)|KPPBrowser[.]db|disabled[.]json|/var/local/kppmods|/mnt/us/[.]eink-sdk' "$SCRIPT"; then
  echo "WebReader IPC diagnostic reads a prohibited private/browser/KPP data source."
  exit 1
fi

grep -Fq 'sleep 30' "$SCRIPT"
grep -Fq 'RR-WebReader-IPC-Diagnostic-' "$SCRIPT"
grep -Fq 'DROPBOX' "$SCRIPT"

echo "WebReader IPC diagnostic is syntactically valid and restricted to read-only LIPC inspection."
