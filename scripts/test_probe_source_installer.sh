#!/bin/sh
# Verify the restored probe installer stages r4 in the SDK source store only.
set -eu

INSTALLER="kpm/package/scriptlets/Install-RR-WebView-Probe.sh"
POLICY="kpm/package/deployment-policy.tsv"
INSTALL_HOOK="kpm/package/install.sh"

test -s "$INSTALLER"
sh -n "$INSTALLER"
grep -Fq 'TOOLS_VERSION=1.1.221' "$INSTALLER"
grep -Fq 'PROBE_VERSION=1.0.8-r4' "$INSTALLER"
grep -Fq 'EXTENSION_PARENT="$SDK_ROOT/usr/lib/kppmods/extensions"' "$INSTALLER"
grep -Fq 'source_store=verified-r4' "$INSTALLER"
grep -Fq 'extension_settings_changed=no' "$INSTALLER"
grep -Fq 'runtime_reload=requested-no' "$INSTALLER"
grep -Fq 'sha256sum -c' "$INSTALLER"
grep -Fq 'cmp -s "$STAGED_EXTENSION/manifest.json" "$NEW_EXTENSION_DIR/manifest.json"' "$INSTALLER"
grep -Fq 'cmp -s "$STAGED_EXTENSION/lib/libkppmods-rr-webview-probe.so"' "$INSTALLER"
grep -Fq 'install-launcher|Install-RR-WebView-Probe.sh' "$POLICY"
! grep -Fq 'retire-launcher|Install-RR-WebView-Probe.sh' "$POLICY"

# The installer must not activate, enable/disable, reload, or restart KPP.
! grep -Fq 'disabled.json' "$INSTALLER"
! grep -Fq '/var/local/kppmods' "$INSTALLER"
! grep -Fq '/sbin/initctl' "$INSTALLER"
! grep -Fq 'kppmods-start' "$INSTALLER"
! grep -Fq 'control/activate' "$INSTALLER"
! grep -Fq 'kppmod reload' "$INSTALLER"
! grep -Fq 'kppmod enable' "$INSTALLER"
! grep -Fq 'kppmod disable' "$INSTALLER"
! grep -Fq 'killall' "$INSTALLER"
! grep -Fq 'pkill' "$INSTALLER"

# KPM only retires the one-time launcher after a verifiable source-store marker
# matches the manifest and the installed native-module hash.
grep -Fq 'probe_source_install_complete()' "$INSTALL_HOOK"
grep -Fq 'rr-webview-probe-source-installed' "$INSTALL_HOOK"
grep -Fq 'source_store=verified-r4' "$INSTALL_HOOK"
grep -Fq 'native_sha256=' "$INSTALLER"
grep -Fq 'extension_settings_changed=no' "$INSTALL_HOOK"
grep -Fq 'runtime_reload=requested-no' "$INSTALL_HOOK"

# Exercise the exact KPM completion predicate against positive and negative fixtures.
TEST_ROOT="$(mktemp -d /tmp/rr-probe-source-installer-test.XXXXXX)"
trap 'rm -rf "$TEST_ROOT"' EXIT HUP INT TERM
FUNCTION_FILE="$TEST_ROOT/probe-source-complete.sh"
awk '
  /^probe_source_install_complete\(\) \{$/ { inside=1 }
  inside { print }
  inside && /^}$/ { exit }
' "$INSTALL_HOOK" > "$FUNCTION_FILE"
test -s "$FUNCTION_FILE"

PROBE_SOURCE_MARKER="$TEST_ROOT/private/rr-webview-probe-source-installed"
PROBE_SOURCE_EXTENSION_DIR="$TEST_ROOT/sdk/usr/lib/kppmods/extensions/royalroad-webview-probe"
mkdir -p "$TEST_ROOT/private" "$PROBE_SOURCE_EXTENSION_DIR/lib"
printf '%s\n' '{"id": "royalroad-webview-probe", "version": "1.0.8-r4"}' > "$PROBE_SOURCE_EXTENSION_DIR/manifest.json"
printf '%s\n' 'verified native module fixture' > "$PROBE_SOURCE_EXTENSION_DIR/lib/libkppmods-rr-webview-probe.so"
NATIVE_SHA="$(sha256sum "$PROBE_SOURCE_EXTENSION_DIR/lib/libkppmods-rr-webview-probe.so" | awk '{print $1}')"
cat > "$PROBE_SOURCE_MARKER" <<MARKER
installed_version=1.0.8-r4
source_store=verified-r4
native_sha256=$NATIVE_SHA
tools_version=1.1.221
extension_settings_changed=no
runtime_reload=requested-no
MARKER

if ! sh -c '. "$1"; probe_source_install_complete' sh "$FUNCTION_FILE"; then
  # Run again with the test fixture paths exported into the function's shell.
  if ! PROBE_SOURCE_MARKER="$PROBE_SOURCE_MARKER" \
       PROBE_SOURCE_EXTENSION_DIR="$PROBE_SOURCE_EXTENSION_DIR" \
       sh -c '. "$1"; probe_source_install_complete' sh "$FUNCTION_FILE"; then
    echo "KPM failed to recognize a verified r4 source-store install." >&2
    exit 1
  fi
fi

printf '%s\n' 'not-the-module-hash' > "$PROBE_SOURCE_MARKER"
if PROBE_SOURCE_MARKER="$PROBE_SOURCE_MARKER" \
   PROBE_SOURCE_EXTENSION_DIR="$PROBE_SOURCE_EXTENSION_DIR" \
   sh -c '. "$1"; probe_source_install_complete' sh "$FUNCTION_FILE"; then
  echo "KPM accepted a source-store marker with a mismatched native hash." >&2
  exit 1
fi

printf '%s\n' 'wrong version' > "$PROBE_SOURCE_EXTENSION_DIR/manifest.json"
cat > "$PROBE_SOURCE_MARKER" <<MARKER
installed_version=1.0.8-r4
source_store=verified-r4
native_sha256=$NATIVE_SHA
tools_version=1.1.221
extension_settings_changed=no
runtime_reload=requested-no
MARKER
if PROBE_SOURCE_MARKER="$PROBE_SOURCE_MARKER" \
   PROBE_SOURCE_EXTENSION_DIR="$PROBE_SOURCE_EXTENSION_DIR" \
   sh -c '. "$1"; probe_source_install_complete' sh "$FUNCTION_FILE"; then
  echo "KPM accepted a marker after the source-store manifest changed." >&2
  exit 1
fi

echo "PASS: r4 source-store installer safety, payload checks, and KPM completion gate."
