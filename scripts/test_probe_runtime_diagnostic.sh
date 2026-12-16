#!/bin/sh
set -eu

ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
DIAG="$ROOT/kpm/package/scriptlets/RR-Probe-Runtime-Diagnostic.sh"
POLICY="$ROOT/kpm/package/deployment-policy.tsv"
INSTALL="$ROOT/kpm/package/install.sh"
UNINSTALL="$ROOT/kpm/package/uninstall.sh"

test -s "$DIAG"
sh -n "$DIAG"

for required in \
  "RR-PROBE-RUNTIME-DIAGNOSTIC-V1" \
  'SOURCE_EXT="$SDK_ROOT/usr/lib/kppmods/extensions/royalroad-webview-probe"' \
  'RUNTIME_EXT="$RUNTIME_CURRENT/lib/kppmods/extensions/royalroad-webview-probe"' \
  "libkppmods-rr-webview-probe.so" \
  "/proc/" \
  "kppmod_list" \
  "kppmod_health" \
  "skipped=timeout-utility-unavailable" \
  "PROBE_MODULE_MAP" \
  "PROBE_MAPPED_OBJECT_SHA256" \
  "PROBE_MAPPED_OBJECT_MARKER" \
  "/map_files/" \
  "RRWVPROBE" \
  "SOURCE_RUNTIME_COMPARISON" \
  "dropbox-auto-upload.sh" \
  "/Kindle tests/" \
  "rr-probe-runtime-diagnostic-complete" \
  "The current KPP Mods broker list is the authority"; do
  grep -Fq "$required" "$DIAG" || {
    echo "Missing runtime-diagnostic requirement: $required" >&2
    exit 1
  }
done

grep -Fq 'install-launcher|RR-Probe-Runtime-Diagnostic.sh' "$POLICY"
grep -Fq 'RR-Probe-Runtime-Diagnostic.sh' "$UNINSTALL"
grep -Fq 'rr-probe-runtime-diagnostic-complete' "$UNINSTALL"
grep -Fq 'RR-Probe-Runtime-Diagnostic.sh' "$INSTALL"

# This diagnostic must never mutate KPP Mods or reload the live Kindle UI.
if grep -Eq 'kppmod[[:space:]]+(enable|disable|reload|apply)|--prepare-runtime|initctl[[:space:]]+(stop|restart)' "$DIAG"; then
  echo "The diagnostic contains a forbidden KPP Mods or UI mutation." >&2
  exit 1
fi
if grep -Eq '/proc/[^ ]*/(mem|cmdline|environ)' "$DIAG"; then
  echo "The diagnostic attempts to read private process data." >&2
  exit 1
fi

echo "Read-only Royal Road probe runtime diagnostic checks passed."
