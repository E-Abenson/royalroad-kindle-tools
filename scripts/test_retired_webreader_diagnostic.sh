#!/bin/sh
set -eu

POLICY="kpm/package/deployment-policy.tsv"
OLD_SCRIPT="kpm/package/scriptlets/RR-WebReader-Diagnostic.sh"
NEW_SCRIPT="kpm/package/scriptlets/RR-WebReader-IPC-Diagnostic.sh"

test ! -e "$OLD_SCRIPT"
test -s "$NEW_SCRIPT"
grep -Fqx 'retire-launcher|RR-WebReader-Diagnostic.sh' "$POLICY"
grep -Fqx 'retire-cache|scriptlets/RR-WebReader-Diagnostic.sh' "$POLICY"
if grep -Fqx 'install-launcher|RR-WebReader-Diagnostic.sh' "$POLICY"; then
  echo "The superseded WebReader diagnostic is still configured for installation."
  exit 1
fi
grep -Fqx 'install-launcher|RR-WebReader-IPC-Diagnostic.sh' "$POLICY"
grep -Fq 'lipc-probe -a' "$NEW_SCRIPT"
grep -Fq 'lipc-get-prop' "$NEW_SCRIPT"
if grep -Eiq 'lipc-set-prop|lipc-send-event|lipc-wait-event|initctl[[:space:]]+(start|stop|restart)' "$NEW_SCRIPT"; then
  echo "The replacement diagnostic contains a state-changing LIPC/process operation."
  exit 1
fi
sh -n "$NEW_SCRIPT"

echo "The old WebReader diagnostic is retired; the read-only IPC diagnostic remains active."
