#!/bin/sh
# Name: Prepare KPP Mods
# Installs the official eInk SDK/opkg base and the upstream KPP Mods package.
# Deliberately does NOT activate KPP Mods; that is a separate, restart-causing action.
set -eu

DOCS=/mnt/us/documents
INTERNAL="$DOCS/.royalroadtools"
LOG="$INTERNAL/kppmods-setup.log"
SDK_ROOT=/mnt/us/.eink-sdk
SDK_ENV="$SDK_ROOT/control/env"
INSTALLER_URL=https://raw.githubusercontent.com/katadelos/eink-opkg-beta/e52f40d2e27587bba1ae8efce15e8c54025759a7/install.sh
SELF="$DOCS/Install-KPP-Mods.sh"
MARKER="$INTERNAL/kppmods-setup-complete"

mkdir -p "$INTERNAL"
exec >>"$LOG" 2>&1
say() { printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo now)" "$*"; }
fail() {
  say "ERROR: $*"
  if command -v eips >/dev/null 2>&1; then
    eips 1 1 "KPP Mods setup failed; see private log"
  fi
  exit 1
}

say "Starting the separate KPP Mods setup."
[ "$(id -u)" = 0 ] || fail "This launcher must run with Kindle root privileges."
[ -d "$DOCS" ] || fail "Kindle Documents is not mounted."
[ -x /usr/bin/curl ] || fail "The Kindle's /usr/bin/curl is unavailable."
[ -x /usr/bin/tar ] || fail "The Kindle's /usr/bin/tar is unavailable."

# Never run the bootstrap while USB file transfer owns the userstore.
if [ -f /var/run/eink-sdk-userstore.lock ] && [ -r /var/run/kppmods/userstore ]; then
  phase=$(cat /var/run/kppmods/userstore 2>/dev/null || :)
  case "$phase" in ''|local) ;; *) fail "USB file transfer is active; safely eject first." ;; esac
fi

if [ ! -s "$SDK_ENV" ] || [ ! -x "$SDK_ROOT/usr/bin/opkg" ]; then
  say "The eInk SDK is absent; downloading the official upstream bootstrap."
  TMP=/tmp/royalroad-kppmods-bootstrap.$$
  trap 'rm -f "$TMP"' EXIT HUP INT TERM
  /usr/bin/curl -fL --connect-timeout 20 --max-time 60 "$INSTALLER_URL" -o "$TMP" ||
    fail "Could not download the official eInk SDK installer."
  [ -s "$TMP" ] || fail "The downloaded SDK installer is empty."
  grep -Fq 'bootstrap "$@"' "$TMP" ||
    fail "The downloaded installer did not match the expected upstream script."
  grep -Fq 'eink-opkg-bootstrap.lock' "$TMP" ||
    fail "The downloaded installer failed its source sanity check."
  /bin/sh "$TMP" ||
    fail "The official eInk SDK bootstrap failed; rerun this launcher after reviewing the log."
  rm -f "$TMP"
  trap - EXIT HUP INT TERM
fi

[ -s "$SDK_ENV" ] || fail "The SDK environment file was not created."
[ -x "$SDK_ROOT/usr/bin/opkg" ] || fail "The SDK opkg executable was not created."
say "eInk SDK is present; loading its environment."
. "$SDK_ENV"
command -v opkg >/dev/null 2>&1 || fail "opkg is not available after loading the SDK environment."

# KPP Mods is installed from the upstream KindleHF feed, not copied or rebuilt
# by this project. opkg resolves and verifies the package dependencies.
say "Refreshing the upstream package index."
opkg update || fail "opkg update failed."
say "Installing the upstream KPP Mods package."
opkg install kppmods || fail "opkg could not install kppmods."
[ -s "$DOCS/kppmods.sh" ] || fail "KPP Mods installed but its upstream activation scriptlet was not found."
[ -x "$SDK_ROOT/usr/bin/kppmod" ] || fail "The installed KPP Mods CLI was not found."

{
  printf 'completed_at=%s\n' "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo unknown)"
  printf 'sdk_root=%s\n' "$SDK_ROOT"
  printf 'kppmods_cli=%s\n' "$SDK_ROOT/usr/bin/kppmod"
  printf 'activation=not-run\n'
} > "$MARKER"
chmod 600 "$MARKER"
rm -f "$SELF"

say "Setup complete. KPP Mods is installed but NOT activated."
say "No KPP restart was requested by this launcher."
say "When ready, tap the separate KPP Mods scriptlet in Documents. Upstream documents that activation restarts KPP and clears navigation history."
if command -v eips >/dev/null 2>&1; then
  eips 1 1 "KPP Mods installed. Tap KPP Mods only when ready to restart KPP."
fi
exit 0
