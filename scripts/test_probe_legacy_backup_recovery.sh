#!/bin/sh
# Exercise the exact recovery function embedded in the Kindle installer.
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

assert_no_legacy_scan_entries() {
  for candidate in "$EXTENSION_PARENT"/.royalroad-webview-probe.backup.* "$EXTENSION_PARENT"/.royalroad-webview-probe.new.*; do
    [ -e "$candidate" ] || [ -L "$candidate" ] || continue
    echo "Legacy transaction directory still blocks the scan path: $candidate" >&2
    exit 1
  done
}

# Case 1: keep the live extension; archive an old backup and an interrupted stage.
PROBE_DIR="$ROOT/private-one"
EXTENSION_PARENT="$ROOT/extensions-one"
EXTENSION_DIR="$EXTENSION_PARENT/royalroad-webview-probe"
BACKUP_DIR="$PROBE_DIR/.royalroad-webview-probe.backup.test"
BACKUP_MOVED=0
mkdir -p "$PROBE_DIR" "$EXTENSION_PARENT"
make_probe "$EXTENSION_DIR"
make_probe "$EXTENSION_PARENT/.royalroad-webview-probe.backup.12122"
mkdir -p "$EXTENSION_PARENT/.royalroad-webview-probe.backup.12124"
printf '%s\\n' 'incomplete backup' > "$EXTENSION_PARENT/.royalroad-webview-probe.backup.12124/partial"
mkdir -p "$EXTENSION_PARENT/.royalroad-webview-probe.new.12123"
printf '%s\n' 'partial stage' > "$EXTENSION_PARENT/.royalroad-webview-probe.new.12123/partial"
recover_legacy_extension_artifacts
assert_no_legacy_scan_entries
[ -s "$EXTENSION_DIR/manifest.json" ]
[ -s "$PROBE_DIR/legacy-extension-artifacts/.royalroad-webview-probe.backup.12122/lib/libkppmods-rr-webview-probe.so" ]
[ -s "$PROBE_DIR/legacy-extension-artifacts/.royalroad-webview-probe.backup.12124/partial" ]
[ -s "$PROBE_DIR/legacy-extension-artifacts/.royalroad-webview-probe.new.12123/partial" ]

# Case 2: when no live extension exists, restore a valid backup in place so
# kppmod list can still observe the previous installation and enable state.
PROBE_DIR="$ROOT/private-two"
EXTENSION_PARENT="$ROOT/extensions-two"
EXTENSION_DIR="$EXTENSION_PARENT/royalroad-webview-probe"
BACKUP_DIR="$PROBE_DIR/.royalroad-webview-probe.backup.test"
BACKUP_MOVED=0
mkdir -p "$PROBE_DIR" "$EXTENSION_PARENT"
make_probe "$EXTENSION_PARENT/.royalroad-webview-probe.backup.22222"
recover_legacy_extension_artifacts
[ -s "$EXTENSION_DIR/manifest.json" ]
[ -s "$EXTENSION_DIR/lib/libkppmods-rr-webview-probe.so" ]
assert_no_legacy_scan_entries

# Case 3: never follow or move a symlink masquerading as an old backup.
PROBE_DIR="$ROOT/private-three"
EXTENSION_PARENT="$ROOT/extensions-three"
EXTENSION_DIR="$EXTENSION_PARENT/royalroad-webview-probe"
BACKUP_DIR="$PROBE_DIR/.royalroad-webview-probe.backup.test"
BACKUP_MOVED=0
mkdir -p "$PROBE_DIR" "$EXTENSION_PARENT" "$ROOT/outside"
make_probe "$ROOT/outside/backup"
ln -s "$ROOT/outside/backup" "$EXTENSION_PARENT/.royalroad-webview-probe.backup.33333"
if ( recover_legacy_extension_artifacts ); then
  echo "Recovery unexpectedly accepted a symlinked legacy backup." >&2
  exit 1
fi
[ -L "$EXTENSION_PARENT/.royalroad-webview-probe.backup.33333" ]

echo "Legacy probe backup/staging migration, missing-live-extension restoration, and symlink refusal passed."
