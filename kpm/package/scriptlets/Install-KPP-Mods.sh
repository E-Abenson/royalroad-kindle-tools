#!/bin/sh
# Name: Prepare / Install KPP Mods
# Stage 1 prepares the eInk SDK. Stage 2 installs KPP Mods and restarts KPP.
set -eu
umask 077

WORKER_MODE=0
if [ "${1:-}" = "--worker" ]; then
  WORKER_MODE=1
elif [ "$#" -ne 0 ]; then
  echo "This launcher does not accept user arguments." >&2
  exit 2
fi

DOCS=/mnt/us/documents
INTERNAL="$DOCS/.royalroadtools"
LOG="$INTERNAL/kppmods-setup.log"
SDK_ROOT=/mnt/us/.eink-sdk
SDK_ENV="$SDK_ROOT/control/env"
OPKG_CONF="$SDK_ROOT/opkg/opkg.conf"
SELF="$DOCS/Install-KPP-Mods.sh"
SDK_MARKER="$INTERNAL/eink-sdk-ready"
DONE_MARKER="$INTERNAL/kppmods-setup-complete"
LOCK=/tmp/royalroad-kppmods-setup.lock
LOCK_OWNED=0

# Pin the SDK installer and package feed to one immutable upstream snapshot.
UPSTREAM_COMMIT=add26c1e2d5a5afbdeeb801c64d6820a8dd2bfd1
UPSTREAM_BASE="https://raw.githubusercontent.com/katadelos/eink-opkg-beta/$UPSTREAM_COMMIT"
INSTALLER_URL="$UPSTREAM_BASE/install.sh"
KPPMODS_VERSION=2.0.0+git.r32.172e9a9-r1
BOOTSTRAP_RAN=0

mkdir -p "$INTERNAL"
: >> "$LOG"
chmod 600 "$LOG"
exec >>"$LOG" 2>&1

say() { printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo now)" "$*"; }
screen_status() {
  STATUS_TEXT="$(printf '%s\n' "$1" | awk '{print substr($0,1,28)}')"
  say "SCREEN: $STATUS_TEXT"
  if command -v eips >/dev/null 2>&1; then
    eips 1 1 "$STATUS_TEXT" >/dev/null 2>&1 || true
  fi
}
notify() { screen_status "$1"; }
fail() {
  say "ERROR: $*"
  notify "KPP Mods setup stopped - see log"
  exit 1
}
cleanup() {
  [ -z "${TMP_BOOTSTRAP_STATUS:-}" ] || rm -f "$TMP_BOOTSTRAP_STATUS"
  [ -z "${TMP_PATCHED:-}" ] || rm -f "$TMP_PATCHED"
  [ -z "${TMP_INSTALLER:-}" ] || rm -f "$TMP_INSTALLER"
  if [ "$LOCK_OWNED" -eq 1 ]; then
    rmdir "$LOCK" 2>/dev/null || true
  fi
}
run_bootstrap_with_progress() {
  TMP_BOOTSTRAP_STATUS="/tmp/royalroad-kppmods-bootstrap-status-$(date +%s)"
  rm -f "$TMP_BOOTSTRAP_STATUS"
  /bin/sh -c '
    if /bin/sh "$1" "$2"; then
      printf "0\n" > "$3"
    else
      result=$?
      printf "%s\n" "$result" > "$3"
    fi
  ' sh "$TMP_PATCHED" "$UPSTREAM_BASE" "$TMP_BOOTSTRAP_STATUS" &
  BOOTSTRAP_PID=$!
  ELAPSED=0
  while [ ! -s "$TMP_BOOTSTRAP_STATUS" ]; do
    sleep 10
    [ -s "$TMP_BOOTSTRAP_STATUS" ] && break
    ELAPSED=$((ELAPSED + 10))
    screen_status "SDK setup running ${ELAPSED}s"
  done
  wait "$BOOTSTRAP_PID" 2>/dev/null || true
  BOOTSTRAP_RESULT="$(cat "$TMP_BOOTSTRAP_STATUS" 2>/dev/null || :)"
  rm -f "$TMP_BOOTSTRAP_STATUS"
  TMP_BOOTSTRAP_STATUS=
  [ "$BOOTSTRAP_RESULT" = 0 ]
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM

if [ "$WORKER_MODE" -eq 1 ]; then
  [ -d "$LOCK" ] || fail "The detached KPP Mods worker has no setup lock; run the launcher again."
  LOCK_OWNED=1
fi

say "Starting controlled KPP Mods setup."
screen_status "Checking Kindle"

# Preflight: root, mounted userstore, native ABI and required stock tools.
[ "$(id -u)" = 0 ] || fail "This launcher must run with Kindle root privileges."
[ -d "$DOCS" ] || fail "Kindle Documents is not mounted."
[ -r /etc/prettyversion.txt ] || fail "Cannot verify the Kindle firmware version."
grep -Fq "Kindle 5.18.1.1.1" /etc/prettyversion.txt || fail "This installer is limited to the reviewed firmware 5.18.1.1.1; refusing to install on a different firmware."
[ -r /proc/mounts ] || fail "Cannot verify the mounted Kindle userstore."
MOUNT_COUNT="$(awk '$2 == "/mnt/us" {n++} END {print n+0}' /proc/mounts)"
[ "$MOUNT_COUNT" = 1 ] || fail "Expected exactly one mounted Kindle userstore at /mnt/us."
[ -x /usr/bin/curl ] || fail "The stock Kindle /usr/bin/curl is unavailable."
for TOOL in hexdump tar awk df grep sed; do
  command -v "$TOOL" >/dev/null 2>&1 || fail "Required stock command is missing: $TOOL."
done

MACHINE="$(hexdump -s 18 -n 1 -e '1/1 "%u"' /bin/sh 2>/dev/null || :)"
FLAGS="$(hexdump -s 37 -n 1 -e '1/1 "%u"' /bin/sh 2>/dev/null || :)"
[ "$MACHINE" = 40 ] || fail "The Kindle shell is not the expected ARM32 ABI (ELF machine $MACHINE)."
case "$FLAGS" in ''|*[!0-9]*) fail "Could not read the Kindle ARM ABI flags." ;; esac
[ "$((FLAGS & 4))" -ne 0 ] || fail "This is not an ARM hard-float Kindle; refusing to install KindleHF packages."
say "Device ABI preflight passed: ARM hard-float (kindlehf)."
screen_status "Checking storage"

# Never mutate userstore during an SDK USB handover.
if [ -f /var/run/eink-sdk-userstore.lock ]; then
  command -v flock >/dev/null 2>&1 || fail "The SDK userstore lock exists but flock is unavailable; safely eject and retry."
  exec 9</var/run/eink-sdk-userstore.lock
  flock -s 9 || fail "Could not acquire the read lock for the Kindle userstore."
  [ -r /var/run/kppmods/userstore ] || fail "A userstore handover lock exists but its state cannot be read; safely eject and retry."
  PHASE="$(cat /var/run/kppmods/userstore 2>/dev/null || :)"
  [ "$PHASE" = local ] || fail "Userstore is not in the local state (state: ${PHASE:-unknown}); safely eject and retry."
fi
if [ "$WORKER_MODE" -eq 0 ]; then
  mkdir "$LOCK" 2>/dev/null || fail "Another KPP Mods setup is already running."
  LOCK_OWNED=1
else
  [ -d "$LOCK" ] || fail "The detached KPP Mods worker lost its setup lock; run the launcher again."
fi

available_kb() {
  df -Pk "$1" 2>/dev/null | awk 'NR > 1 && $4 ~ /^[0-9]+$/ {n=$4} END {if (n ~ /^[0-9]+$/) print n; else exit 1}'
}
USERSTORE_FREE="$(available_kb "$DOCS")" || fail "Could not determine free space on Kindle userstore."
VARLOCAL_FREE="$(available_kb /var/local)" || fail "Could not determine free space on /var/local."

SDK_READY=1
for REQUIRED in "$SDK_ENV" "$SDK_ROOT/control/activate" "$SDK_ROOT/control/run" "$SDK_ROOT/usr/bin/opkg" "$OPKG_CONF"; do
  [ -s "$REQUIRED" ] || SDK_READY=0
done
if [ ! -x "$SDK_ROOT/usr/bin/opkg" ]; then SDK_READY=0; fi

# A stale marker must not block repair if the SDK files were later removed.
if [ -s "$SDK_MARKER" ] && [ "$SDK_READY" -eq 0 ]; then
  say "The SDK-ready marker exists but required SDK files are missing; clearing the stale marker and repeating stage 1."
  rm -f "$SDK_MARKER" || fail "Could not clear the stale SDK-ready marker."
fi

if [ "$SDK_READY" -eq 0 ]; then
  [ "$USERSTORE_FREE" -ge 163840 ] || fail "At least 160 MiB free is required on userstore for the SDK archive, temporary IPKs and installed files; found $((USERSTORE_FREE / 1024)) MiB."
else
  [ "$USERSTORE_FREE" -ge 32768 ] || fail "At least 32 MiB free is required on userstore for KPP Mods; found $((USERSTORE_FREE / 1024)) MiB."
fi
[ "$VARLOCAL_FREE" -ge 32768 ] || fail "At least 32 MiB free is required on /var/local for the future KPP Mods runtime cache; found $((VARLOCAL_FREE / 1024)) MiB."

# Prepare stage: do not install the KPP Mods package in this stage.
if [ ! -s "$SDK_MARKER" ]; then
  if [ "$SDK_READY" -eq 0 ]; then
    say "Stage 1/2: downloading and running the pinned eInk SDK/opkg bootstrap."
    screen_status "Downloading SDK installer"
    TMP_INSTALLER="/tmp/royalroad-eink-opkg-install-$(date +%s)"
    TMP_PATCHED="${TMP_INSTALLER}.patched"
    /usr/bin/curl -fL --connect-timeout 20 --max-time 90 "$INSTALLER_URL" -o "$TMP_INSTALLER" ||
      fail "Could not download the pinned upstream eInk SDK installer."
    [ -s "$TMP_INSTALLER" ] || fail "The downloaded SDK installer is empty."
    grep -Fq 'bootstrap "$@"' "$TMP_INSTALLER" ||
      fail "The downloaded file does not match the expected upstream bootstrap entry point."
    grep -Fq 'eink-opkg-bootstrap.lock' "$TMP_INSTALLER" ||
      fail "The downloaded installer failed its source sanity check."
    grep -Fq 'Unsupported native ABI' "$TMP_INSTALLER" ||
      fail "The downloaded installer does not contain the expected ARM ABI guard."
    [ "$(grep -Fc -- '--max-time 180 "$base/bootstrap/$platform.tar.gz" -o "$bundle"' "$TMP_INSTALLER")" = 1 ] ||
      fail "The pinned upstream SDK download command did not match the reviewed line; refusing to patch it."
    sed 's/--max-time 180 /--max-time 600 /' "$TMP_INSTALLER" > "$TMP_PATCHED" ||
      fail "Could not prepare the SDK download timeout adjustment."
    grep -Fq -- '--max-time 600 "$base/bootstrap/$platform.tar.gz" -o "$bundle"' "$TMP_PATCHED" ||
      fail "Could not verify the 600-second SDK download timeout adjustment."
    screen_status "Installing SDK"
    run_bootstrap_with_progress ||
      fail "The official eInk SDK bootstrap failed. It can be rerun; see the private log."
    rm -f "$TMP_INSTALLER" "$TMP_PATCHED"
    TMP_INSTALLER=
    TMP_PATCHED=
    BOOTSTRAP_RAN=1
  else
    say "Stage 1/2: the eInk SDK already exists; checking its layout and feed."
  fi

  screen_status "Verifying SDK files"
  for REQUIRED in "$SDK_ENV" "$SDK_ROOT/control/activate" "$SDK_ROOT/control/run" "$SDK_ROOT/usr/bin/opkg" "$OPKG_CONF"; do
    [ -s "$REQUIRED" ] || fail "The SDK bootstrap did not create the required file: $REQUIRED."
  done
  [ -x "$SDK_ROOT/usr/bin/opkg" ] || fail "The SDK opkg command is not executable."
  grep -Fq "$UPSTREAM_BASE/kindlehf" "$OPKG_CONF" ||
    fail "The SDK package feed is not pinned to the reviewed upstream snapshot; leaving its configuration untouched."
  if [ "$BOOTSTRAP_RAN" -eq 0 ]; then
    say "Activating the existing eInk SDK command links for the current boot."
    /bin/sh "$SDK_ROOT/control/activate" || fail "The existing eInk SDK could not be activated for this boot."
  else
    say "The official SDK bootstrap already activated the command links; skipping a duplicate activation."
  fi
  . "$SDK_ENV"
  command -v opkg >/dev/null 2>&1 || fail "The SDK environment does not expose opkg."
  opkg --version >/dev/null 2>&1 || fail "The SDK opkg executable could not run; the SDK is not ready."
  opkg list-installed >/dev/null 2>&1 || fail "The SDK opkg database could not be read; the SDK is not ready."

  {
    printf 'sdk_ready_at=%s\n' "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo unknown)"
    printf 'sdk_root=%s\n' "$SDK_ROOT"
    printf 'feed_commit=%s\n' "$UPSTREAM_COMMIT"
    printf 'next_stage=install-kppmods'
    printf '\n'
    printf 'next_stage_restarts_kpp=yes\n'
  } > "$SDK_MARKER"
  chmod 600 "$SDK_MARKER"
  screen_status "SDK ready"
  say "Stage 1/2 complete: eInk SDK/opkg is ready. KPP Mods has NOT been installed."
  say "The next tap installs the upstream KPP Mods package. Its post-install hook starts KPP Mods and restarts KPP, clearing browser navigation history."
  notify "SDK ready. Next tap installs KPP Mods."
  exit 0
fi

# Stage 2/2: only reached on a separate, deliberate launch after the SDK-ready
# marker exists. Upstream kppmods postinst runs kppmods-start and restarts KPP.
for REQUIRED in "$SDK_ENV" "$SDK_ROOT/control/activate" "$SDK_ROOT/control/run" "$SDK_ROOT/usr/bin/opkg" "$OPKG_CONF"; do
  [ -s "$REQUIRED" ] || fail "The SDK-ready marker exists but a required SDK file is missing: $REQUIRED."
done
[ -x "$SDK_ROOT/usr/bin/opkg" ] || fail "The SDK opkg command is not executable."
grep -Fq "$UPSTREAM_BASE/kindlehf" "$OPKG_CONF" ||
  fail "The SDK package feed no longer matches the reviewed snapshot; refusing installation."

if [ "$WORKER_MODE" -eq 0 ]; then
  command -v setsid >/dev/null 2>&1 || fail "setsid is required to keep the installer alive while the upstream package restarts KPP."
  say "Starting the second stage in a detached session so the KPP restart cannot terminate the installer."
  setsid /bin/sh -c 'sleep 2; exec /bin/sh "$1" --worker' sh "$SELF" </dev/null >/dev/null 2>&1 &
  say "Detached installation worker launched. It will update this private log."
  notify "KPP Mods setup running - see log."
  # The child inherits ownership of the lock and releases it on exit.
  trap - EXIT HUP INT TERM
  exit 0
fi

say "Detached worker reactivating the SDK for the current boot."
/bin/sh "$SDK_ROOT/control/activate" || fail "The eInk SDK could not be activated for the KPP Mods installation."
. "$SDK_ENV"
command -v opkg >/dev/null 2>&1 || fail "opkg is not available after loading the SDK environment."
grep -Fq "$UPSTREAM_BASE/kindlehf" "$OPKG_CONF" ||
  fail "The SDK package feed no longer matches the reviewed snapshot; refusing installation."

INSTALLED_VERSION="$(opkg list-installed 2>/dev/null | awk '$1 == "kppmods" {print $3; exit}')"
PACKAGE_INSTALLED_BY_THIS_RUN=0
if [ -n "$INSTALLED_VERSION" ] && [ "$INSTALLED_VERSION" != "$KPPMODS_VERSION" ]; then
  fail "A different KPP Mods version is already installed ($INSTALLED_VERSION); it was left untouched."
fi

if [ "$INSTALLED_VERSION" = "$KPPMODS_VERSION" ]; then
  say "The exact reviewed KPP Mods package is already installed; no package operation or KPP restart will be requested."
else
  say "WARNING: The next opkg operation runs the upstream KPP Mods post-install hook."
  say "That hook starts kppmods-start, activates KPP Mods and restarts KPP. Open browser navigation will be cleared."
  notify "Installing KPP Mods now. KPP WILL RESTART."
  sleep 2
  say "Stage 2/2: refreshing the pinned KindleHF package index."
  opkg update || fail "opkg could not update the pinned package index."
  say "Installing exactly KPP Mods $KPPMODS_VERSION. The upstream post-install hook will restart KPP."
  opkg install "kppmods=$KPPMODS_VERSION" ||
    fail "The KPP Mods package operation failed. The SDK remains installed; inspect this log before retrying."
  PACKAGE_INSTALLED_BY_THIS_RUN=1
fi

INSTALLED_VERSION="$(opkg list-installed 2>/dev/null | awk '$1 == "kppmods" {print $3; exit}')"
[ "$INSTALLED_VERSION" = "$KPPMODS_VERSION" ] || fail "The installed KPP Mods version does not match the reviewed version."
[ -x "$SDK_ROOT/usr/bin/kppmod" ] || fail "The KPP Mods CLI is missing after package installation."
[ -x "$DOCS/kppmods.sh" ] || fail "The upstream KPP Mods launcher is missing or not executable."
[ ! -L "$DOCS/kppmods.sh" ] || fail "The KPP Mods launcher is unexpectedly a symbolic link."

# Keep a private recovery copy outside the opkg-managed KPP Mods tree. This
# lets KPP Recovery restore core runtime files after an interrupted removal or
# partially completed package operation without requiring a fresh download.
RECOVERY_ROOT=/mnt/us/.royalroadtools/kppmods-recovery
if mkdir -p "$RECOVERY_ROOT" 2>/dev/null && [ ! -L "$RECOVERY_ROOT" ]; then
  RECOVERY_TEMP="$RECOVERY_ROOT/kppmods-core-backup.tar.gz.new.$$"
  set --
  set -- "$@" usr/bin/kppmod
  [ -e "$SDK_ROOT/usr/bin/kppmods-start" ] && set -- "$@" usr/bin/kppmods-start
  set -- "$@" usr/lib/kppmods usr/share/kppmods
  if tar -czf "$RECOVERY_TEMP" -C "$SDK_ROOT" "$@" &&
     tar -tzf "$RECOVERY_TEMP" | grep -Fq 'usr/bin/kppmod' &&
     tar -tzf "$RECOVERY_TEMP" | grep -Fq 'usr/lib/kppmods/' &&
     tar -tzf "$RECOVERY_TEMP" | grep -Fq 'usr/share/kppmods/'; then
    chmod 600 "$RECOVERY_TEMP" &&
      mv -f "$RECOVERY_TEMP" "$RECOVERY_ROOT/kppmods-core-backup.tar.gz" ||
      say "WARNING: KPP Mods installed, but its private core backup could not be committed."
    if [ -s "$RECOVERY_ROOT/kppmods-core-backup.tar.gz" ]; then
      say "Saved a private KPP Mods core backup for future recovery."
    fi
  else
    rm -f "$RECOVERY_TEMP"
    say "WARNING: KPP Mods installed, but its private core backup could not be created."
  fi
else
  say "WARNING: KPP Mods installed, but the private recovery directory is unavailable."
fi


# On a first-time KPP Mods installation the KPM package hook may have run
# before the SDK existed. Install the recovery Upstart job now that the core
# package and its live overlay are present.
RECOVERY_CONF_SOURCE="$RECOVERY_ROOT/royalroad-kppmods-recovery.conf"
SDK_CONF_DIR="$SDK_ROOT/usr/share/kppmods/upstart"
if [ -s "$RECOVERY_CONF_SOURCE" ] && [ -d "$SDK_ROOT/usr/share/kppmods" ]; then
  mkdir -p "$SDK_CONF_DIR" || fail "Could not create the KPP Mods Upstart source directory for recovery."
  RECOVERY_CONF_TEMP="$SDK_CONF_DIR/royalroad-kppmods-recovery.conf.new.$$"
  cp "$RECOVERY_CONF_SOURCE" "$RECOVERY_CONF_TEMP" &&
    chmod 644 "$RECOVERY_CONF_TEMP" &&
    mv -f "$RECOVERY_CONF_TEMP" "$SDK_CONF_DIR/royalroad-kppmods-recovery.conf" ||
    fail "Could not persist the independent KPP recovery Upstart definition."

  RUNTIME_CONF_DIR="/var/local/kppmods/current/share/kppmods/upstart"
  if [ -d "$RUNTIME_CONF_DIR" ] && [ ! -L "$RUNTIME_CONF_DIR" ]; then
    RUNTIME_CONF_TEMP="$RUNTIME_CONF_DIR/royalroad-kppmods-recovery.conf.new.$$"
    cp "$RECOVERY_CONF_SOURCE" "$RUNTIME_CONF_TEMP" &&
      chmod 644 "$RUNTIME_CONF_TEMP" &&
      mv -f "$RUNTIME_CONF_TEMP" "$RUNTIME_CONF_DIR/royalroad-kppmods-recovery.conf" ||
      say "WARNING: Recovery job saved for the next KPP Mods start; current cache copy failed."
  fi

  ACTIVE_OVERLAY="/var/run/kppmods-upstart"
  if [ -d "$ACTIVE_OVERLAY" ] && [ -f "$ACTIVE_OVERLAY/.kppmods" ]; then
    ACTIVE_CONF_TEMP="$ACTIVE_OVERLAY/royalroad-kppmods-recovery.conf.new.$$"
    cp "$RECOVERY_CONF_SOURCE" "$ACTIVE_CONF_TEMP" &&
      chmod 644 "$ACTIVE_CONF_TEMP" &&
      mv -f "$ACTIVE_CONF_TEMP" "$ACTIVE_OVERLAY/royalroad-kppmods-recovery.conf" ||
      fail "Could not install the recovery job in the active Upstart overlay."
    /sbin/initctl reload-configuration ||
      fail "Could not reload Upstart configuration for the KPP recovery watchdog."
    RECOVERY_STATUS="$(/sbin/initctl status royalroad-kppmods-recovery 2>&1 || :)"
    case "$RECOVERY_STATUS" in
      *start/running*)
        /sbin/initctl restart royalroad-kppmods-recovery ||
          say "WARNING: Updated watchdog could not be restarted; it will refresh on the next KPP Mods startup."
        ;;
      *)
        /sbin/initctl start royalroad-kppmods-recovery ||
          say "WARNING: Recovery watchdog will start on the next KPP Mods startup."
        ;;
    esac
    say "Installed and started the independent KPP recovery watchdog."
  else
    say "KPP Mods active overlay is unavailable; recovery watchdog is saved for its next normal startup."
  fi
else
  say "WARNING: Private KPP recovery Upstart definition is missing; run KPM Update All to restore recovery helpers."
fi

{
  printf 'completed_at=%s\n' "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo unknown)"
  printf 'sdk_root=%s\n' "$SDK_ROOT"
  printf 'package=kppmods\n'
  printf 'package_version=%s\n' "$KPPMODS_VERSION"
  printf 'feed_commit=%s\n' "$UPSTREAM_COMMIT"
  if [ "$PACKAGE_INSTALLED_BY_THIS_RUN" -eq 1 ]; then
    printf 'activation=started-by-upstream-postinst\n'
    printf 'kpp_restart=triggered-by-upstream-postinst\n'
  else
    printf 'activation=not-requested-existing-package\n'
    printf 'kpp_restart=not-triggered-by-this-run\n'
  fi
  printf 'automatic_boot_start=not-configured\n'
} > "$DONE_MARKER"
chmod 600 "$DONE_MARKER"

rm -f "$SELF" || say "WARNING: Installation succeeded but the temporary launcher could not be removed."
say "Stage 2/2 complete: KPP Mods package and launcher are present."
if [ "$PACKAGE_INSTALLED_BY_THIS_RUN" -eq 1 ]; then
  say "The upstream post-install hook activated KPP Mods and requested the KPP restart."
  notify "KPP Mods installed. KPP restart requested."
else
  say "The exact package was already installed; this run did not request a KPP restart or reactivation."
  notify "KPP Mods was already installed; no restart requested."
fi
say "No separate automatic boot integration was configured; after a future reboot, use the upstream KPP Mods launcher when ready."
exit 0
