#!/bin/sh
# Regression tests for retiring the risky KPP browser-process reload installer.
set -eu

POLICY="kpm/package/deployment-policy.tsv"
INSTALL_HOOK="kpm/package/install.sh"
PAYLOAD="kpm/package/files/rr-webview-probe-payload.tar.gz"
INSTALLER="kpm/package/scriptlets/Install-RR-WebView-Probe.sh"

# The live activation launcher must no longer ship or be installed.
test ! -e "$INSTALLER"
grep -Fqx 'retire-launcher|Install-RR-WebView-Probe.sh' "$POLICY"
! grep -Fqx 'install-launcher|Install-RR-WebView-Probe.sh' "$POLICY"
grep -Fq 'retire-launcher|retire-output)' "$INSTALL_HOOK"
grep -Fq 'rm -f "$DOCS/$ITEM"' "$INSTALL_HOOK"

# Keeping the checked archive private is safe: it does not extract or activate it.
test -s "$PAYLOAD"
grep -Fq 'install-kppmods-probe-payload|royalroad-webview-probe' "$POLICY"
grep -Fq 'install_private_kppmods_probe_payload()' "$INSTALL_HOOK"
! grep -Fq 'tar -xzf "$DEST"' "$INSTALL_HOOK"
! grep -Fq 'kppmod reload' "$INSTALL_HOOK"
! grep -Fq 'kppmods-start' "$INSTALL_HOOK"

echo "Verified risky probe launcher retirement, KPM removal policy, and inert private payload staging."
