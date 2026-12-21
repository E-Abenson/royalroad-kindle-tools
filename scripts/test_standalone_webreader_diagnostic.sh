#!/bin/sh
set -eu

SCRIPT="kpm/package/scriptlets/RR-WebReader-Diagnostic.sh"
test -s "$SCRIPT"
sh -n "$SCRIPT"

# The standalone diagnostic must remain passive: it may observe service status,
# but it must never invoke KPP Mods, package management, LIPC setters, or
# process/service control.
if grep -Eiq '(^|[;&|[:space:]])(kppmod|opkg)([[:space:]]|$)|kppmods-start|lipc-set-prop|initctl[[:space:]]+(start|stop|restart)|(^|[;&|[:space:]])kill[[:space:]]|(^|[;&|[:space:]])(reboot|shutdown)([[:space:]]|$)' "$SCRIPT"; then
  echo "Standalone WebReader diagnostic contains a prohibited state-changing command."
  exit 1
fi

grep -Fq 'capture_service_status appmgrd' "$SCRIPT"
grep -Fq 'capture_service_status webreader' "$SCRIPT"
grep -Fq '/proc/[0-9]*' "$SCRIPT"
grep -Fq 'PROCESS_SNAPSHOT=' "$SCRIPT"
grep -Fq 'RECENT SYSTEM AND KERNEL LOGS' "$SCRIPT"
grep -Fq 'webkit' "$SCRIPT"
grep -Fq 'DROPBOX_HELPER' "$SCRIPT"
grep -Fq 'RR-WebReader-Diagnostic-' "$SCRIPT"
grep -Fq 'sleep 30' "$SCRIPT"
grep -Fq 'WebKit' "$SCRIPT"
grep -Fq 'query-redacted' "$SCRIPT"

# No browser data, credentials, process memory, or mutable KPP state is read.
if grep -Eiq '/proc/[^ ]*/(mem|cmdline|environ)|KPPBrowser[.]db|disabled[.]json|/var/local/kppmods|/mnt/us/[.]eink-sdk' "$SCRIPT"; then
  echo "Standalone WebReader diagnostic reads a forbidden private/browser/KPP state source."
  exit 1
fi

echo "Standalone WebReader diagnostic is syntactically valid and contains only passive shell observations."
