#!/bin/sh
set -eu

POLICY="kpm/package/deployment-policy.tsv"
INSTALLER="kpm/package/install.sh"
UPDATER="kpm/package/scriptlets/KPM-Update-All.sh"
OLD_SCRIPT="kpm/package/scriptlets/RR-WebReader-Diagnostic.sh"

# The obsolete process-health diagnostic must not ship in the package.
test ! -e "$OLD_SCRIPT"
grep -Fqx 'retire-launcher|RR-WebReader-Diagnostic.sh' "$POLICY"
grep -Fqx 'retire-cache|scriptlets/RR-WebReader-Diagnostic.sh' "$POLICY"
if grep -Fqx 'install-launcher|RR-WebReader-Diagnostic.sh' "$POLICY"; then
  echo "The retired WebReader health diagnostic is still configured for installation."
  exit 1
fi

# The two current LIPC tools remain installed and packaged.
for name in RR-WebReader-IPC-Diagnostic.sh RR-WebReader-LIPC-Preflight.sh; do
  test -s "kpm/package/scriptlets/$name"
  grep -Fqx "install-launcher|$name" "$POLICY"
done

# Both installation and KPM Update All must honor retire-cache entries.
grep -Fq 'retire-cache)' "$INSTALLER"
grep -Fq 'retire-cache)' "$UPDATER"

echo "The superseded WebReader health script is retired; both current LIPC diagnostics remain installed."
