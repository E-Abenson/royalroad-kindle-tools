#!/bin/sh
# Comprehensive fixture test for both KPP Mods extension trees:
# sourceStore (/mnt/us/.eink-sdk) and active runtimeRoot (/var/local/kppmods/current).
set -eu

ROOT="$(mktemp -d "${TMPDIR:-/tmp}/rr-probe-recovery-test.XXXXXX")"
INSTALLER="kpm/package/scriptlets/Install-RR-WebView-Probe.sh"
EXTRACTED="$ROOT/recovery-function.sh"
trap 'rm -rf "$ROOT"' EXIT HUP INT TERM

awk '
  /^recover_legacy_extension_artifacts\(\) \{$/ { inside=1 }
  inside { print }
  inside && /^}$/ { exit }
' "$INSTALLER" > "$EXTRACTED"
[ -s "$EXTRACTED" ] || {
  echo "Could not extract the installer recovery function." >&2
  exit 1
}

say() { :; }
fail() { echo "Expected recovery failure: $*" >&2; exit 1; }
. "$EXTRACTED"

make_probe() {
  target="$1"
  mkdir -p "$target/lib"
  printf '%s\n' '{"id": "royalroad-webview-probe", "version": "1.0.8-r2"}' > "$target/manifest.json"
  printf '%s\n' 'fixture module' > "$target/lib/libkppmods-rr-webview-probe.so"
}

# Mirrors upstream KPP Mods r32 installedPackages(): every immediate
# extension directory with a manifest must have an ID matching its basename.
# Include hidden directories because std::filesystem::directory_iterator does.
simulate_kppmods_scan() {
  scan_root="$1"
  for candidate in "$scan_root"/* "$scan_root"/.[!.]* "$scan_root"/..?*; do
    [ -d "$candidate" ] || continue
    [ -e "$candidate/manifest.json" ] || continue
    dirname="${candidate##*/}"
    package_id="$(sed -n 's/.*"id"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$candidate/manifest.json" | head -n 1)"
    if [ "$package_id" != "$dirname" ]; then
      echo "Extension directory mismatch: $dirname" >&2
      return 1
    fi
  done
}

assert_no_legacy_scan_entries() {
  scan_root="$1"
  for candidate in "$scan_root"/.royalroad-webview-probe.backup.* "$scan_root"/.royalroad-webview-probe.new.*; do
    [ -e "$candidate" ] || [ -L "$candidate" ] || continue
    echo "Legacy transaction directory still blocks the scan path: $candidate" >&2
    exit 1
  done
}

# Case 1: exact reported failure, but under the active runtime cache.
PROBE_DIR="$ROOT/private-runtime"
TXN_ID=999999
RUNTIME_PARENT="$ROOT/var/local/kppmods/current/lib/kppmods/extensions"
RUNTIME_LIVE="$RUNTIME_PARENT/royalroad-webview-probe"
mkdir -p "$PROBE_DIR" "$RUNTIME_PARENT"
make_probe "$RUNTIME_LIVE"
make_probe "$RUNTIME_PARENT/.royalroad-webview-probe.backup.12122"
mkdir -p "$RUNTIME_PARENT/.royalroad-webview-probe.new.12123"
printf '%s\n' 'interrupted stage' > "$RUNTIME_PARENT/.royalroad-webview-probe.new.12123/partial"
if simulate_kppmods_scan "$RUNTIME_PARENT"; then
  echo "Fixture did not reproduce the upstream KPP Mods extension mismatch." >&2
  exit 1
fi
recover_legacy_extension_artifacts "$RUNTIME_PARENT" runtime 0
assert_no_legacy_scan_entries "$RUNTIME_PARENT"
simulate_kppmods_scan "$RUNTIME_PARENT" || {
  echo "KPP Mods still rejects the active runtime cache after recovery." >&2
  exit 1
}
[ -s "$PROBE_DIR/legacy-extension-artifacts/runtime/.royalroad-webview-probe.backup.12122/lib/libkppmods-rr-webview-probe.so" ]
[ -s "$PROBE_DIR/legacy-extension-artifacts/runtime/.royalroad-webview-probe.new.12123/partial" ]

# Case 2: sourceStore contains valid and incomplete old backups beside a live extension.
PROBE_DIR="$ROOT/private-source"
TXN_ID=999998
SOURCE_PARENT="$ROOT/mnt/us/.eink-sdk/usr/lib/kppmods/extensions"
SOURCE_LIVE="$SOURCE_PARENT/royalroad-webview-probe"
mkdir -p "$PROBE_DIR" "$SOURCE_PARENT"
make_probe "$SOURCE_LIVE"
make_probe "$SOURCE_PARENT/.royalroad-webview-probe.backup.22222"
mkdir -p "$SOURCE_PARENT/.royalroad-webview-probe.backup.22223"
printf '%s\n' 'incomplete backup' > "$SOURCE_PARENT/.royalroad-webview-probe.backup.22223/partial"
recover_legacy_extension_artifacts "$SOURCE_PARENT" source 1
assert_no_legacy_scan_entries "$SOURCE_PARENT"
[ -s "$PROBE_DIR/legacy-extension-artifacts/source/.royalroad-webview-probe.backup.22222/lib/libkppmods-rr-webview-probe.so" ]
[ -s "$PROBE_DIR/legacy-extension-artifacts/source/.royalroad-webview-probe.backup.22223/partial" ]

# Case 3: when no live source extension exists, restore only a complete backup.
PROBE_DIR="$ROOT/private-restore"
TXN_ID=999997
SOURCE_PARENT="$ROOT/extensions-restore"
SOURCE_LIVE="$SOURCE_PARENT/royalroad-webview-probe"
mkdir -p "$PROBE_DIR" "$SOURCE_PARENT"
make_probe "$SOURCE_PARENT/.royalroad-webview-probe.backup.33333"
recover_legacy_extension_artifacts "$SOURCE_PARENT" source 1
[ -s "$SOURCE_LIVE/manifest.json" ]
[ -s "$SOURCE_LIVE/lib/libkppmods-rr-webview-probe.so" ]
assert_no_legacy_scan_entries "$SOURCE_PARENT"

# Case 4: a cache-only valid backup is preserved, never restored as an extension.
PROBE_DIR="$ROOT/private-cache-only"
TXN_ID=999996
RUNTIME_PARENT="$ROOT/runtime-only"
mkdir -p "$PROBE_DIR" "$RUNTIME_PARENT"
make_probe "$RUNTIME_PARENT/.royalroad-webview-probe.backup.44444"
recover_legacy_extension_artifacts "$RUNTIME_PARENT" runtime 0
[ ! -e "$RUNTIME_PARENT/royalroad-webview-probe" ]
[ -s "$PROBE_DIR/legacy-extension-artifacts/runtime/.royalroad-webview-probe.backup.44444/manifest.json" ]

# Case 5: never follow a symlink masquerading as a transaction directory.
PROBE_DIR="$ROOT/private-symlink"
TXN_ID=999995
RUNTIME_PARENT="$ROOT/runtime-symlink"
mkdir -p "$PROBE_DIR" "$RUNTIME_PARENT" "$ROOT/outside"
make_probe "$ROOT/outside/backup"
ln -s "$ROOT/outside/backup" "$RUNTIME_PARENT/.royalroad-webview-probe.backup.55555"
if ( recover_legacy_extension_artifacts "$RUNTIME_PARENT" runtime 0 ); then
  echo "Recovery unexpectedly accepted a symlinked legacy backup." >&2
  exit 1
fi
[ -L "$RUNTIME_PARENT/.royalroad-webview-probe.backup.55555" ]

# Case 6: preserve old archived data and avoid overwriting it on a repeat run.
PROBE_DIR="$ROOT/private-collision"
TXN_ID=999994
RUNTIME_PARENT="$ROOT/runtime-collision"
mkdir -p "$PROBE_DIR/legacy-extension-artifacts/runtime/.royalroad-webview-probe.backup.66666" "$RUNTIME_PARENT"
printf '%s\n' 'old preserved content' > "$PROBE_DIR/legacy-extension-artifacts/runtime/.royalroad-webview-probe.backup.66666/old"
make_probe "$RUNTIME_PARENT/.royalroad-webview-probe.backup.66666"
recover_legacy_extension_artifacts "$RUNTIME_PARENT" runtime 0
[ -s "$PROBE_DIR/legacy-extension-artifacts/runtime/.royalroad-webview-probe.backup.66666/old" ]
[ -s "$PROBE_DIR/legacy-extension-artifacts/runtime/.royalroad-webview-probe.backup.66666.999994/manifest.json" ]
[ ! -e "$RUNTIME_PARENT/.royalroad-webview-probe.backup.66666" ]

# The installer must leave the immutable runtime cache to KPP Mods' own
# --prepare-runtime operation rather than moving files out of the active cache.
if grep -Fq 'recover_legacy_extension_artifacts "$RUNTIME_EXTENSION_PARENT" runtime 0' "$INSTALLER"; then
  echo "The probe installer still edits the active runtime cache directly." >&2
  exit 1
fi
grep -Fq 'runtime_cache=verified-r4' "$INSTALLER"

# Case 7: the KPM install hook must redeploy the repair launcher for an old
# r2 marker, then retire it only after the runtime-refresh verification marker is recorded.
INSTALL_HOOK="kpm/package/install.sh"
HOOK_FUNCTION="$ROOT/install-scriptlet-function.sh"
awk '
  /^install_scriptlet\(\) \{$/ { inside=1 }
  inside { print }
  inside && /^}$/ { exit }
' "$INSTALL_HOOK" > "$HOOK_FUNCTION"
[ -s "$HOOK_FUNCTION" ] || {
  echo "Could not extract install_scriptlet() from the KPM install hook." >&2
  exit 1
}
HOOK_ROOT="$ROOT/install-hook-fixture"
DOCS="$HOOK_ROOT/documents"
INTERNAL_DIR="$DOCS/.royalroadtools"
DROPBOX_ROOT="$HOOK_ROOT/private"
KPPMODS_PROBE_EXTENSION_DIR="$HOOK_ROOT/sdk/usr/lib/kppmods/extensions/royalroad-webview-probe"
mkdir -p "$DOCS" "$INTERNAL_DIR" "$DROPBOX_ROOT/kppmods" "$KPPMODS_PROBE_EXTENSION_DIR/lib" "$HOOK_ROOT/source"
printf '%s\n' '{"version": "1.0.8-r2"}' > "$KPPMODS_PROBE_EXTENSION_DIR/manifest.json"
printf '%s\n' 'native module fixture' > "$KPPMODS_PROBE_EXTENSION_DIR/lib/libkppmods-rr-webview-probe.so"
cat > "$DROPBOX_ROOT/kppmods/rr-webview-probe-installed" <<'MARKER'
installed_version=1.0.8-r2
extension_id=royalroad-webview-probe
native_target=KPPMainApp+webreader
MARKER
SOURCE="$HOOK_ROOT/source/Install-RR-WebView-Probe.sh"
DEST="$DOCS/Install-RR-WebView-Probe.sh"
printf '%s\n' 'new repair launcher' > "$SOURCE"
printf '%s\n' 'old launcher' > "$DEST"
say() { :; }
. "$HOOK_FUNCTION"
install_scriptlet "$SOURCE" "$DEST"
cmp -s "$SOURCE" "$DEST" || {
  echo "KPM install hook failed to redeploy the launcher for the old r2 marker." >&2
  exit 1
}
printf '%s\n' '{"version": "1.0.8-r4"}' > "$KPPMODS_PROBE_EXTENSION_DIR/manifest.json"
cat > "$DROPBOX_ROOT/kppmods/rr-webview-probe-installed" <<'MARKER'
installed_version=1.0.8-r4
runtime_recovery_schema=runtime-refresh-verified-v1
extension_id=royalroad-webview-probe
native_target=kppmainapp+webreader
enabled=false
activation=official-kppmods-start
runtime_cache=verified-r4
MARKER
printf '%s\n' 'old launcher' > "$DEST"
install_scriptlet "$SOURCE" "$DEST"
[ ! -e "$DEST" ] || {
  echo "KPM install hook did not retire the launcher after the verified deferred install." >&2
  exit 1
}
# A later KPM update must not resurrect the completed one-time installer while
# the probe remains safely disabled.
install_scriptlet "$SOURCE" "$DEST"
[ ! -e "$DEST" ] || {
  echo "KPM install hook resurrected the completed probe installer on update." >&2
  exit 1
}

echo "Active-cache mismatch reproduction, source/runtime migration, safe restoration, symlink refusal, collision preservation, and KPM repair-launcher gating passed."
