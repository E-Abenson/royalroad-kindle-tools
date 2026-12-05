#!/bin/sh
# Name: Prepare KPP Mods
# Controlled install of the official eInk SDK/opkg base and the upstream KPP Mods package.
# Does NOT activate KPP Mods. Activation is a separate action that restarts KPP.
set -eu
umask 077

DOCS=/mnt/us/documents
INTERNAL="$DOCS/.royalroadtools"
LOG="$INTERNAL/kppmods-setup.log"
SDK_ROOT=/mnt/us/.eink-sdk
SDK_ENV="$SDK_ROOT/control/env"
OPKG_CONF="$SDK_ROOT/opkg/opkg.conf"
SELF="$DOCS/Install-KPP-Mods.sh"
MARKER="$INTERNAL/kppmods-setup-complete"
LOCK=/tmp/royalroad-kppmods-setup.lock

# Pin both the bootstrap and package feed to one upstream repository snapshot.
# The raw GitHub URL uses an immutable commit, not a moving branch or redirect.
UPSTREAM_COMMIT=add26c1e2d5a5afbdeeb801c64d6820a8dd2bfd1
UPSTREAM_BASE="https://raw.githubusercontent.com/katadelos/eink-opkg-beta/$UPSTREAM_COMMIT"
INSTALLER_URL="$UPSTREAM_BASE/install.sh"
KPPMODS_VERSION=2.0.0+git.r32.172e9a9-r1

mkdir -p "$INTERNAL"
: >> "$LOG"
chmod 600 "$LOG"
exec >>"$LOG" 2>&1

say() { printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo now)" "$*"; }
fail() {
  say "ERROR: $*"
  if command -v eips >/dev/null 2>&1; then
    eips 1 1 "KPP Mods setup stopped; see private log"
  fi
  exit 1
}
cleanup() {
  [ -z "${TMP_INSTALLER:-}" ] || rm -f "$TMP_INSTALLER"
  rmdir "$LOCK" 2>/dev/null || true
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM

say "Starting the separate KPP Mods setup. No activation or KPP restart will be requested."

# Preflight: root, mounted userstore, native ABI and required stock tools.
[ "$(id -u)" = 0 ] || fail "This launcher must run with Kindle root privileges."
[ -d "$DOCS" ] || fail "Kindle Documents is not mounted."
[ -r /proc/mounts ] || fail "Cannot verify the mounted Kindle userstore."
MOUNT_COUNT="$(awk '$2 == "/mnt/us" {n++} END {print n+0}' /proc/mounts)"
[ "$MOUNT_COUNT" = 1 ] || fail "Expected exactly one mounted Kindle userstore at /mnt/us."
[ -x /usr/bin/curl ] || fail "The stock Kindle /usr/bin/curl is unavailable."
for TOOL in hexdump tar awk df grep sed opkg; do
  case "$TOOL" in
    opkg) : ;;
    *) command -v "$TOOL" >/dev/null 2>&1 || fail "Required stock command is missing: $TOOL." ;;
  esac
done

MACHINE="$(hexdump -s 18 -n 1 -e '1/1 "%u"' /bin/sh 2>/dev/null || :)"
FLAGS="$(hexdump -s 37 -n 1 -e '1/1 "%u"' /bin/sh 2>/dev/null || :)"
[ "$MACHINE" = 40 ] || fail "The Kindle shell is not the expected ARM32 ABI (ELF machine $MACHINE)."
case "$FLAGS" in ''|*[!0-9]*) fail "Could not read the Kindle ARM ABI flags." ;; esac
[ "$((FLAGS & 4))" -ne 0 ] || fail "This is not an ARM hard-float Kindle; refusing to install the kindlehf packages."
say "Device ABI preflight passed: ARM hard-float (kindlehf)."

# The SDK bootstrap downloads a 37 MB bundle and temporarily extracts its IPKs
# onto userstore. Keep substantial headroom and preserve /var/local cache space
# required by KPP Mods' later, separately-triggered activation.
available_kb() {
  df -Pk "$1" 2>/dev/null | awk 'NR > 1 && $4 ~ /^[0-9]+$/ {n=$4} END {if (n ~ /^[0-9]+$/) print n; else exit 1}'
}
USERSTORE_FREE="$(available_kb "$DOCS")" || fail "Could not determine free space on Kindle userstore."
VARLOCAL_FREE="$(available_kb /var/local)" || fail "Could not determine free space on /var/local."
SDK_READY=1
for REQUIRED in "$SDK_ENV" "$SDK_ROOT/control/activate" "$SDK_ROOT/control/run" "$SDK_ROOT/usr/bin/opkg" "$OPKG_CONF"; do
  [ -s "$REQUIRED" ] || SDK_READY=0
done
if [ "$SDK_READY" -eq 1 ]; then
  [ -x "$SDK_ROOT/usr/bin/opkg" ] || SDK_READY=0
fi

if [ "$SDK_READY" -eq 0 ]; then
  [ "$USERSTORE_FREE" -ge 163840 ] || fail "At least 160 MiB free is required on userstore for the SDK archive, temporary IPKs and installed files; found $((USERSTORE_FREE / 1024)) MiB."
else
  [ "$USERSTORE_FREE" -ge 32768 ] || fail "At least 32 MiB free is required on userstore to install KPP Mods; found $((USERSTORE_FREE / 1024)) MiB."
fi
[ "$VARLOCAL_FREE" -ge 32768 ] || fail "At least 32 MiB free is required on /var/local for the future KPP Mods runtime cache; found $((VARLOCAL_FREE / 1024)) MiB."

# Never mutate userstore during an SDK/KPP Mods USB handover.
if [ -f /var/run/eink-sdk-userstore.lock ]; then
  [ -r /var/run/kppmods/userstore ] || fail "A userstore handover lock exists but its state cannot be read; safely eject and retry."
  PHASE="$(cat /var/run/kppmods/userstore 2>/dev/null || :)"
  [ "$PHASE" = local ] || fail "Userstore is not in the local state (state: ${PHASE:-unknown}); safely eject and retry."
fi
mkdir "$LOCK" 2>/dev/null || fail "Another KPP Mods setup is already running."

# Re-run the upstream bootstrap if the SDK is absent or incomplete. It is
# designed to check/reinstall its seed packages and recreate its control files.
if [ "$SDK_READY" -eq 0 ]; then
  say "The eInk SDK/opkg base is absent or incomplete; running the pinned upstream bootstrap."
  TMP_INSTALLER="/tmp/royalroad-eink-opkg-install.$$"
  /usr/bin/curl -fL --connect-timeout 20 --max-time 90 "$INSTALLER_URL" -o "$TMP_INSTALLER" ||
    fail "Could not download the pinned upstream eInk SDK installer."
  [ -s "$TMP_INSTALLER" ] || fail "The downloaded SDK installer is empty."
  grep -Fq 'bootstrap "$@"' "$TMP_INSTALLER" ||
    fail "The downloaded file does not match the expected upstream bootstrap entry point."
  grep -Fq 'eink-opkg-bootstrap.lock' "$TMP_INSTALLER" ||
    fail "The downloaded installer failed its source sanity check."
  grep -Fq 'unsupported native ABI' "$TMP_INSTALLER" ||
    grep -Fq 'Unsupported native ABI' "$TMP_INSTALLER" ||
    fail "The downloaded installer does not contain the expected ARM ABI guard."
  /bin/sh "$TMP_INSTALLER" "$UPSTREAM_BASE" ||
    fail "The official eInk SDK bootstrap failed. It can be rerun; see the private log."
  rm -f "$TMP_INSTALLER"
  TMP_INSTALLER=
fi

# Verify the expected SDK layout before running opkg. Do not silently use an
# existing SDK configured against an unknown or mutable package feed.
for REQUIRED in "$SDK_ENV" "$SDK_ROOT/control/activate" "$SDK_ROOT/control/run" "$SDK_ROOT/usr/bin/opkg" "$OPKG_CONF"; do
  [ -s "$REQUIRED" ] || fail "The SDK bootstrap did not create the required file: $REQUIRED."
done
[ -x "$SDK_ROOT/usr/bin/opkg" ] || fail "The SDK opkg command is not executable."
grep -Fq "$UPSTREAM_BASE/kindlehf" "$OPKG_CONF" ||
  fail "The existing SDK package feed is not pinned to the reviewed upstream snapshot; leaving its configuration untouched."

say "Loading the SDK environment."
. "$SDK_ENV"
command -v opkg >/dev/null 2>&1 || fail "opkg is not available after loading the SDK environment."

# Refuse to overwrite an independently installed KPP Mods version.
INSTALLED_VERSION="$(opkg list-installed 2>/dev/null | awk '$1 == "kppmods" {print $3; exit}')"
if [ -n "$INSTALLED_VERSION" ] && [ "$INSTALLED_VERSION" != "$KPPMODS_VERSION" ]; then
  fail "A different KPP Mods version is already installed ($INSTALLED_VERSION); it was left untouched."
fi
if [ -n "$INSTALLED_VERSION" ]; then
  [ -x "$SDK_ROOT/usr/bin/kppmod" ] || fail "KPP Mods is recorded as installed but its CLI is missing; no overwrite was attempted."
  [ -x "$DOCS/kppmods.sh" ] || fail "KPP Mods is recorded as installed but its activation scriptlet is missing or not executable; no overwrite was attempted."
  say "The reviewed KPP Mods version is already installed; no package changes are needed."
else
  say "Refreshing the immutable upstream KindleHF package index."
  opkg update || fail "opkg could not update the pinned package index."
  say "Installing exactly KPP Mods $KPPMODS_VERSION; opkg verifies the package hash from the pinned index."
  opkg install "kppmods=$KPPMODS_VERSION" || fail "The pinned KPP Mods package could not be installed; the SDK is left available for diagnosis/retry."
  INSTALLED_VERSION="$(opkg list-installed 2>/dev/null | awk '$1 == "kppmods" {print $3; exit}')"
  [ "$INSTALLED_VERSION" = "$KPPMODS_VERSION" ] || fail "The installed KPP Mods version did not match the reviewed version."
fi

[ -x "$SDK_ROOT/usr/bin/kppmod" ] || fail "The KPP Mods CLI is missing."
[ -x "$DOCS/kppmods.sh" ] || fail "The separate KPP Mods activation scriptlet is missing or not executable."
[ ! -L "$DOCS/kppmods.sh" ] || fail "The KPP Mods activation scriptlet is unexpectedly a symbolic link."

{
  printf 'completed_at=%s\n' "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo unknown)"
  printf 'sdk_root=%s\n' "$SDK_ROOT"
  printf 'package=kppmods\n'
  printf 'package_version=%s\n' "$KPPMODS_VERSION"
  printf 'feed_commit=%s\n' "$UPSTREAM_COMMIT"
  printf 'activation=not-run\n'
  printf 'automatic_boot_start=not-configured\n'
} > "$MARKER"
chmod 600 "$MARKER"

# The installer is one-shot. If removal fails, the marker prevents KPM from
# recreating it on the next Update All run.
rm -f "$SELF" || say "WARNING: Setup succeeded but the temporary launcher could not be removed."
say "Setup complete. KPP Mods is installed but NOT activated."
say "No KPP restart, KPP Mods service start, or automatic boot integration was requested."
say "The upstream KPP Mods scriptlet is a separate action and will restart KPP, clearing navigation history."
if command -v eips >/dev/null 2>&1; then
  eips 1 1 "KPP Mods installed; activation remains separate."
fi
exit 0
