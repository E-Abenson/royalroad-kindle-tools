#!/bin/sh
set -eu
INSTALLER="kpm/package/scriptlets/Install-RR-WebView-Probe.sh"
HOOK="kpm/package/install.sh"
MANIFEST="kppmods/royalroad-webview-probe/manifest.json"
BUILDER="scripts/native/build_rr_webview_probe_payload.py"
NATIVE="scripts/native/rr_webview_probe.c"
WORKFLOW=".github/workflows/publish-kpm.yml"

test -s "$INSTALLER" && test -s "$HOOK" && test -s "$MANIFEST"
test -s "$BUILDER" && test -s "$NATIVE"
sh -n "$INSTALLER"

grep -Fq 'TOOLS_VERSION=1.1.209' "$INSTALLER"
grep -Fq 'PROBE_VERSION=1.0.8-r3' "$INSTALLER"
grep -Fq 'FAILURE_DIAGNOSTICS_BEGIN' "$INSTALLER"
grep -Fq 'FAILURE_DIAGNOSTICS_END' "$INSTALLER"
grep -Fq 'diag_tree source "$EXTENSION_PARENT"' "$INSTALLER"
grep -Fq 'diag_tree runtime "$RUNTIME_EXTENSION_PARENT"' "$INSTALLER"
grep -Fq 'diag_command "kppmod-health"' "$INSTALLER"
grep -Fq 'diag_command "kppmod-list"' "$INSTALLER"
grep -Fq 'installer_exit "$?"' "$INSTALLER"
grep -Fq ': > "$LOG"' "$INSTALLER"
grep -Fq 'native_target=kppmainapp+webreader' "$INSTALLER"
grep -Fq 'Failure report saved locally; Dropbox upload queued in the background.' "$INSTALLER"

if grep -Eiq '/proc/[^ ]*/(mem|cmdline|environ)|cookies?|window[_ -]?title|page[_ -]?url|document[_ -]?url|browser[_ -]?history' "$INSTALLER"; then
  echo "Sensitive browser/process data collection was introduced into installer diagnostics."
  exit 1
fi

grep -Fq 'installed_version=1.0.8-r3' "$HOOK"
grep -Fq 'runtime_recovery_schema=runtime-cache-scan-cleanup-v2-kppmainapp-job-id' "$HOOK"
grep -Fq '"version": "1.0.8-r3"' "$HOOK"
grep -Fq 'native_target=kppmainapp+webreader' "$HOOK"
grep -Fq 'EXPECTED_VERSION = "1.0.8-r3"' "$BUILDER"
grep -Fq '"version": "1.0.8-r3"' "$MANIFEST"
grep -Fq '"process": "kppmainapp"' "$MANIFEST"
grep -Fq '"process": "webreader"' "$MANIFEST"
grep -Fq 'rr_is_kppmainapp_process_name' "$NATIVE"
grep -Fq 'rr_is_wait_upload_owner_for_process("kppmainapp")' scripts/native/test_rr_webview_probe.c
grep -Fq 'RRWVPROBE v9' "$NATIVE"
grep -Fq 'sh scripts/test_probe_installer_diagnostics.sh' "$WORKFLOW"
echo "Verified lowercase KPPMainApp job target, payload/marker version alignment, complete failure diagnostics and non-sensitive asynchronous reporting."
