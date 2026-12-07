#!/bin/sh
# Name: Install Royal Road WebView Probe
# One-time install. The extension is registered disabled; this script never enables it.
set -eu
umask 077

DOCS=/mnt/us/documents
SELF="$DOCS/Install-RR-WebView-Probe.sh"
PROJECT_ROOT=/mnt/us/.royalroadtools
PROBE_DIR="$PROJECT_ROOT/kppmods"
PACKAGE_NAME=kppmods-royalroad-webview-probe_1.0.0-r1_kindlehf.ipk
PACKAGE="$PROBE_DIR/$PACKAGE_NAME"
CHECKSUM="$PACKAGE.sha256"
SDK_ROOT=/mnt/us/.eink-sdk
SDK_ENV="$SDK_ROOT/control/env"
STATE_DIR="$SDK_ROOT/var/lib/kppmods"
DISABLED_FILE="$STATE_DIR/disabled.json"
LOG="$PROBE_DIR/rr-webview-probe-install.log"
LOCK=/tmp/rr-webview-probe-install.lock
STATE_BACKUP="/tmp/rr-webview-probe-disabled-$$.backup"
STATE_EXISTED=0
LOCK_OWNED=0
WORKER_MODE=0

if [ "$#" -eq 1 ] && [ "$1" = "--worker" ]; then
  WORKER_MODE=1
elif [ "$#" -ne 0 ]; then
  echo "This one-time installer does not accept user arguments." >&2
  exit 2
fi

mkdir -p "$PROBE_DIR"
: >> "$LOG"
chmod 600 "$LOG"
exec >>"$LOG" 2>&1

say() {
  printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo now)" "$*"
}
screen_status() {
  if command -v eips >/dev/null 2>&1; then
    eips 1 1 "$1" >/dev/null 2>&1 || true
  fi
}
upload_failure_log() {
  # Release the shared SDK userstore lock before network I/O so a later USB
  # handover is never blocked by a Dropbox upload.
  exec 9<&- 2>/dev/null || true
  UPLOAD_HELPER="/mnt/us/.royalroadtools/dropbox-uploader/dropbox-auto-upload.sh"
  if [ -x "$UPLOAD_HELPER" ] && [ -s "$LOG" ]; then
    UPLOAD_STAMP="$(date '+%Y%m%d-%H%M%S' 2>/dev/null || echo unknown)"
    say "Uploading the private installer failure log to Dropbox."
    if "$UPLOAD_HELPER" "$LOG" "RR-WebView-Probe-Install-Failure-$UPLOAD_STAMP.txt"; then
      return 0
    fi
    say "WARNING: Failure-log upload did not complete; the local private log was kept."
  else
    say "WARNING: Dropbox upload helper is unavailable; the local private log was kept."
  fi
  return 1
}
fail() {
  say "ERROR: $*"
  if upload_failure_log; then
    screen_status "Install failed - failure log uploaded"
  else
    screen_status "Install failed - private log retained"
  fi
  exit 1
}
cleanup() {
  rm -f "$STATE_BACKUP"
  if [ "$LOCK_OWNED" -eq 1 ]; then
    rmdir "$LOCK" 2>/dev/null || true
  fi
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM

if [ "$WORKER_MODE" -eq 0 ]; then
  [ "$(id -u)" = 0 ] || {
    echo "This installer must be launched with Kindle root privileges." >&2
    exit 1
  }
  command -v setsid >/dev/null 2>&1 || {
    echo "The detached worker utility is unavailable; no installation was started." >&2
    exit 1
  }
  mkdir "$LOCK" 2>/dev/null || {
    echo "The WebView probe installer is already running." >&2
    exit 1
  }
  say "Starting detached one-time WebView probe installation."
  screen_status "Preparing WebView probe"
  setsid /bin/sh -c 'sleep 2; exec /bin/sh "$1" --worker' sh "$SELF" \
    </dev/null >/dev/null 2>&1 &
  exit 0
fi

[ -d "$LOCK" ] || fail "The detached worker has no installation lock; tap the launcher again."
LOCK_OWNED=1
[ "$(id -u)" = 0 ] || fail "Root privileges are required."
[ -s "$SDK_ENV" ] || fail "The eInk SDK environment is missing; complete KPP Mods setup first."
[ -s "$PACKAGE" ] || fail "The bundled WebView probe IPK is missing from the private installation folder."

# Do not race the SDK userstore handover used by the USB overlay.
if [ -f /var/run/eink-sdk-userstore.lock ]; then
  command -v flock >/dev/null 2>&1 || fail "The SDK userstore lock exists but flock is unavailable."
  exec 9</var/run/eink-sdk-userstore.lock
  flock -sn 9 || fail "The SDK userstore is busy; safely eject USB and retry when the Kindle is back in local mode."
  if [ -r /var/run/kppmods/userstore ]; then
    USERSTORE_PHASE="$(cat /var/run/kppmods/userstore 2>/dev/null || :)"
    [ "$USERSTORE_PHASE" = local ] || fail "The SDK userstore is not local; safely eject USB and retry."
  fi
fi

. "$SDK_ENV"
OPKG="$(command -v opkg 2>/dev/null || :)"
KPPMOD_CLI="$(command -v kppmod 2>/dev/null || :)"
[ -n "$OPKG" ] && [ -x "$OPKG" ] || fail "The SDK opkg command is unavailable."
[ -n "$KPPMOD_CLI" ] && [ -x "$KPPMOD_CLI" ] || fail "The KPP Mods command is unavailable."

MODS_STATUS="$("$OPKG" status kppmods 2>/dev/null || :)"
printf '%s\n' "$MODS_STATUS" | grep -Fq 'Version: 2.0.0+git.r32.172e9a9-r1' ||
  fail "The installed KPP Mods version is not the reviewed 2.0.0+git.r32.172e9a9-r1 build."

HEALTH_OUTPUT="$("$KPPMOD_CLI" --request health </dev/null 2>&1)" ||
  fail "KPP Mods did not answer its health request: $HEALTH_OUTPUT"
case "$HEALTH_OUTPUT" in
  *'"ready":true'*) ;;
  *) fail "KPP Mods is not ready: $HEALTH_OUTPUT" ;;
esac

if command -v sha256sum >/dev/null 2>&1 && [ -s "$CHECKSUM" ]; then
  (cd "$PROBE_DIR" && sha256sum -c "$PACKAGE_NAME.sha256") ||
    fail "The bundled extension package failed its SHA-256 check."
else
  say "NOTICE: sha256sum is unavailable; package integrity relies on the KPM-delivered bundle."
fi

# Persist the disabled ID BEFORE opkg makes the package visible to KPP Mods.
# Existing disabled IDs are preserved. KPP Mods serializes this as a JSON array.
mkdir -p "$STATE_DIR"
[ ! -L "$DISABLED_FILE" ] || fail "Refusing to edit a symlink at the disabled-state file."
if [ -s "$DISABLED_FILE" ]; then
  cp "$DISABLED_FILE" "$STATE_BACKUP" || fail "Could not back up the existing disabled-extension list."
  STATE_EXISTED=1
  if ! grep -Fq '"royalroad-webview-probe"' "$DISABLED_FILE"; then
    TEMP_STATE="$DISABLED_FILE.new.$"
    # KPP Mods writes this std::set as compact, single-line JSON via
    # boost::json::serialize (for example: ["fake-registration","koreader"]).
    # Validate the complete string-array shape before editing any user state.
    if [ "$(awk 'END { print NR }' "$DISABLED_FILE")" -ne 1 ] ||
       ! grep -Eq '^[[:space:]]*\[([[:space:]]*"[-A-Za-z0-9._]+"([[:space:]]*,[[:space:]]*"[-A-Za-z0-9._]+")*)?[[:space:]]*\][[:space:]]*
else
  printf '%s\n' '["fake-registration","koreader","royalroad-webview-probe"]' > "$DISABLED_FILE" ||
    fail "Could not create the disabled-extension list."
  say "Created the upstream default disabled set plus royalroad-webview-probe."
fi
chmod 600 "$DISABLED_FILE" 2>/dev/null || true

KPP_PID_BEFORE=""
for PROC in /proc/[0-9]*; do
  EXE="$(readlink "$PROC/exe" 2>/dev/null || :)"
  case "$EXE" in
    */KPPMainAppV2) KPP_PID_BEFORE="$(basename "$PROC")"; break ;;
  esac
done

INSTALLED_STATUS="$("$OPKG" status kppmods-royalroad-webview-probe 2>/dev/null || :)"
if printf '%s\n' "$INSTALLED_STATUS" | grep -Fq 'Version: 1.0.0-r1'; then
  say "The reviewed probe package is already installed; refreshing its disabled state."
else
  screen_status "Installing disabled WebView probe"
  say "Installing the passive WebView probe IPK (no activation post-install hook)."
  if "$OPKG" install "$PACKAGE"; then
    say "opkg installation succeeded."
  else
    OPKG_RC=$?
    say "ERROR: opkg install failed (exit $OPKG_RC)."
    INSTALLED_STATUS="$("$OPKG" status kppmods-royalroad-webview-probe 2>/dev/null || :)"
    if ! printf '%s\n' "$INSTALLED_STATUS" | grep -Fq 'Version: 1.0.0-r1'; then
      if [ "$STATE_EXISTED" -eq 1 ] && [ -s "$STATE_BACKUP" ]; then
        cp "$STATE_BACKUP" "$DISABLED_FILE" || true
      elif [ "$STATE_EXISTED" -eq 0 ]; then
        rm -f "$DISABLED_FILE"
      fi
    fi
    fail "Could not install the WebView probe. See the private install log."
  fi
fi

say "Preparing KPP Mods runtime cache."
"$KPPMOD_CLI" --prepare-runtime ||
  fail "KPP Mods could not refresh its runtime cache; the extension ID remains disabled."
say "Reconciling KPP Mods while the extension remains disabled."
"$KPPMOD_CLI" reconcile ||
  fail "KPP Mods could not register the disabled extension; its disabled marker was retained."

KPP_PID_AFTER=""
for PROC in /proc/[0-9]*; do
  EXE="$(readlink "$PROC/exe" 2>/dev/null || :)"
  case "$EXE" in
    */KPPMainAppV2) KPP_PID_AFTER="$(basename "$PROC")"; break ;;
  esac
done
if [ "$KPP_PID_BEFORE" = "$KPP_PID_AFTER" ] && [ -n "$KPP_PID_AFTER" ]; then
  say "KPPMainApp PID unchanged ($KPP_PID_AFTER); the current browser process was preserved."
else
  say "NOTICE: KPPMainApp PID changed (before=$KPP_PID_BEFORE after=$KPP_PID_AFTER)."
fi

LIST_OUTPUT="$("$KPPMOD_CLI" list 2>&1)" ||
  fail "Could not verify the extension list: $LIST_OUTPUT"
PROBE_ENTRY="$(printf '%s\n' "$LIST_OUTPUT" | tr '{' '\n' | grep -F 'royalroad-webview-probe' | head -n 1)"
[ -n "$PROBE_ENTRY" ] ||
  fail "The probe package does not appear in kppmod list after installation."
printf '%s\n' "$PROBE_ENTRY" | grep -Fq '"enabled":false' ||
  fail "The probe extension is not confirmed disabled; do not enable or proceed until inspected."

{
  printf '%s\n' "installed_version=1.0.0-r1"
  printf '%s\n' "extension_id=royalroad-webview-probe"
  printf '%s\n' "enabled=false"
  printf '%s\n' "native_target=kppmainapp"
  printf '%s\n' "installed_at=$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo unknown)"
} > "$PROBE_DIR/rr-webview-probe-installed"

rm -f "$SELF"
say "SUCCESS: WebView probe installed and verified disabled."
say "No page URL, title, cookie, page text, JavaScript or DOM data has been read."
say "Next action: deliberately enable Royal Road WebView Probe in KPP Mods Settings > Extensions."
screen_status "Probe installed - disabled by default"
exit 0
 "$DISABLED_FILE"; then
      fail "The KPP Mods disabled-state file is not a valid compact JSON string array; it was left unchanged."
    fi
    if grep -Eq '^[[:space:]]*\[[[:space:]]*\][[:space:]]*
else
  printf '%s\n' '["fake-registration","koreader","royalroad-webview-probe"]' > "$DISABLED_FILE" ||
    fail "Could not create the disabled-extension list."
  say "Created the upstream default disabled set plus royalroad-webview-probe."
fi
chmod 600 "$DISABLED_FILE" 2>/dev/null || true

KPP_PID_BEFORE=""
for PROC in /proc/[0-9]*; do
  EXE="$(readlink "$PROC/exe" 2>/dev/null || :)"
  case "$EXE" in
    */KPPMainAppV2) KPP_PID_BEFORE="$(basename "$PROC")"; break ;;
  esac
done

INSTALLED_STATUS="$("$OPKG" status kppmods-royalroad-webview-probe 2>/dev/null || :)"
if printf '%s\n' "$INSTALLED_STATUS" | grep -Fq 'Version: 1.0.0-r1'; then
  say "The reviewed probe package is already installed; refreshing its disabled state."
else
  screen_status "Installing disabled WebView probe"
  say "Installing the passive WebView probe IPK (no activation post-install hook)."
  if "$OPKG" install "$PACKAGE"; then
    say "opkg installation succeeded."
  else
    OPKG_RC=$?
    say "ERROR: opkg install failed (exit $OPKG_RC)."
    INSTALLED_STATUS="$("$OPKG" status kppmods-royalroad-webview-probe 2>/dev/null || :)"
    if ! printf '%s\n' "$INSTALLED_STATUS" | grep -Fq 'Version: 1.0.0-r1'; then
      if [ "$STATE_EXISTED" -eq 1 ] && [ -s "$STATE_BACKUP" ]; then
        cp "$STATE_BACKUP" "$DISABLED_FILE" || true
      elif [ "$STATE_EXISTED" -eq 0 ]; then
        rm -f "$DISABLED_FILE"
      fi
    fi
    fail "Could not install the WebView probe. See the private install log."
  fi
fi

say "Preparing KPP Mods runtime cache."
"$KPPMOD_CLI" --prepare-runtime ||
  fail "KPP Mods could not refresh its runtime cache; the extension ID remains disabled."
say "Reconciling KPP Mods while the extension remains disabled."
"$KPPMOD_CLI" reconcile ||
  fail "KPP Mods could not register the disabled extension; its disabled marker was retained."

KPP_PID_AFTER=""
for PROC in /proc/[0-9]*; do
  EXE="$(readlink "$PROC/exe" 2>/dev/null || :)"
  case "$EXE" in
    */KPPMainAppV2) KPP_PID_AFTER="$(basename "$PROC")"; break ;;
  esac
done
if [ "$KPP_PID_BEFORE" = "$KPP_PID_AFTER" ] && [ -n "$KPP_PID_AFTER" ]; then
  say "KPPMainApp PID unchanged ($KPP_PID_AFTER); the current browser process was preserved."
else
  say "NOTICE: KPPMainApp PID changed (before=$KPP_PID_BEFORE after=$KPP_PID_AFTER)."
fi

LIST_OUTPUT="$("$KPPMOD_CLI" list 2>&1)" ||
  fail "Could not verify the extension list: $LIST_OUTPUT"
PROBE_ENTRY="$(printf '%s\n' "$LIST_OUTPUT" | tr '{' '\n' | grep -F 'royalroad-webview-probe' | head -n 1)"
[ -n "$PROBE_ENTRY" ] ||
  fail "The probe package does not appear in kppmod list after installation."
printf '%s\n' "$PROBE_ENTRY" | grep -Fq '"enabled":false' ||
  fail "The probe extension is not confirmed disabled; do not enable or proceed until inspected."

{
  printf '%s\n' "installed_version=1.0.0-r1"
  printf '%s\n' "extension_id=royalroad-webview-probe"
  printf '%s\n' "enabled=false"
  printf '%s\n' "native_target=kppmainapp"
  printf '%s\n' "installed_at=$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo unknown)"
} > "$PROBE_DIR/rr-webview-probe-installed"

rm -f "$SELF"
say "SUCCESS: WebView probe installed and verified disabled."
say "No page URL, title, cookie, page text, JavaScript or DOM data has been read."
say "Next action: deliberately enable Royal Road WebView Probe in KPP Mods Settings > Extensions."
screen_status "Probe installed - disabled by default"
exit 0
 "$DISABLED_FILE"; then
      printf '%s\n' '["royalroad-webview-probe"]' > "$TEMP_STATE"
    else
      sed -E 's/\][[:space:]]*$/,\"royalroad-webview-probe\"]/' "$DISABLED_FILE" > "$TEMP_STATE"
    fi
    grep -Eq '^[[:space:]]*\[([[:space:]]*"[-A-Za-z0-9._]+"([[:space:]]*,[[:space:]]*"[-A-Za-z0-9._]+")*)?[[:space:]]*\][[:space:]]*
else
  printf '%s\n' '["fake-registration","koreader","royalroad-webview-probe"]' > "$DISABLED_FILE" ||
    fail "Could not create the disabled-extension list."
  say "Created the upstream default disabled set plus royalroad-webview-probe."
fi
chmod 600 "$DISABLED_FILE" 2>/dev/null || true

KPP_PID_BEFORE=""
for PROC in /proc/[0-9]*; do
  EXE="$(readlink "$PROC/exe" 2>/dev/null || :)"
  case "$EXE" in
    */KPPMainAppV2) KPP_PID_BEFORE="$(basename "$PROC")"; break ;;
  esac
done

INSTALLED_STATUS="$("$OPKG" status kppmods-royalroad-webview-probe 2>/dev/null || :)"
if printf '%s\n' "$INSTALLED_STATUS" | grep -Fq 'Version: 1.0.0-r1'; then
  say "The reviewed probe package is already installed; refreshing its disabled state."
else
  screen_status "Installing disabled WebView probe"
  say "Installing the passive WebView probe IPK (no activation post-install hook)."
  if "$OPKG" install "$PACKAGE"; then
    say "opkg installation succeeded."
  else
    OPKG_RC=$?
    say "ERROR: opkg install failed (exit $OPKG_RC)."
    INSTALLED_STATUS="$("$OPKG" status kppmods-royalroad-webview-probe 2>/dev/null || :)"
    if ! printf '%s\n' "$INSTALLED_STATUS" | grep -Fq 'Version: 1.0.0-r1'; then
      if [ "$STATE_EXISTED" -eq 1 ] && [ -s "$STATE_BACKUP" ]; then
        cp "$STATE_BACKUP" "$DISABLED_FILE" || true
      elif [ "$STATE_EXISTED" -eq 0 ]; then
        rm -f "$DISABLED_FILE"
      fi
    fi
    fail "Could not install the WebView probe. See the private install log."
  fi
fi

say "Preparing KPP Mods runtime cache."
"$KPPMOD_CLI" --prepare-runtime ||
  fail "KPP Mods could not refresh its runtime cache; the extension ID remains disabled."
say "Reconciling KPP Mods while the extension remains disabled."
"$KPPMOD_CLI" reconcile ||
  fail "KPP Mods could not register the disabled extension; its disabled marker was retained."

KPP_PID_AFTER=""
for PROC in /proc/[0-9]*; do
  EXE="$(readlink "$PROC/exe" 2>/dev/null || :)"
  case "$EXE" in
    */KPPMainAppV2) KPP_PID_AFTER="$(basename "$PROC")"; break ;;
  esac
done
if [ "$KPP_PID_BEFORE" = "$KPP_PID_AFTER" ] && [ -n "$KPP_PID_AFTER" ]; then
  say "KPPMainApp PID unchanged ($KPP_PID_AFTER); the current browser process was preserved."
else
  say "NOTICE: KPPMainApp PID changed (before=$KPP_PID_BEFORE after=$KPP_PID_AFTER)."
fi

LIST_OUTPUT="$("$KPPMOD_CLI" list 2>&1)" ||
  fail "Could not verify the extension list: $LIST_OUTPUT"
PROBE_ENTRY="$(printf '%s\n' "$LIST_OUTPUT" | tr '{' '\n' | grep -F 'royalroad-webview-probe' | head -n 1)"
[ -n "$PROBE_ENTRY" ] ||
  fail "The probe package does not appear in kppmod list after installation."
printf '%s\n' "$PROBE_ENTRY" | grep -Fq '"enabled":false' ||
  fail "The probe extension is not confirmed disabled; do not enable or proceed until inspected."

{
  printf '%s\n' "installed_version=1.0.0-r1"
  printf '%s\n' "extension_id=royalroad-webview-probe"
  printf '%s\n' "enabled=false"
  printf '%s\n' "native_target=kppmainapp"
  printf '%s\n' "installed_at=$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo unknown)"
} > "$PROBE_DIR/rr-webview-probe-installed"

rm -f "$SELF"
say "SUCCESS: WebView probe installed and verified disabled."
say "No page URL, title, cookie, page text, JavaScript or DOM data has been read."
say "Next action: deliberately enable Royal Road WebView Probe in KPP Mods Settings > Extensions."
screen_status "Probe installed - disabled by default"
exit 0
 "$TEMP_STATE" ||
      fail "The updated disabled-state data did not pass JSON-array validation; the original was left unchanged."
    grep -Fq '"royalroad-webview-probe"' "$TEMP_STATE" ||
      fail "Could not verify the disabled-extension list update."
    mv -f "$TEMP_STATE" "$DISABLED_FILE" ||
      fail "Could not save the disabled-extension list."
    say "Added royalroad-webview-probe to the existing disabled-extension set."
  else
    say "The probe ID was already present in the disabled-extension set."
  fi
else
  printf '%s\n' '["fake-registration","koreader","royalroad-webview-probe"]' > "$DISABLED_FILE" ||
    fail "Could not create the disabled-extension list."
  say "Created the upstream default disabled set plus royalroad-webview-probe."
fi
chmod 600 "$DISABLED_FILE" 2>/dev/null || true

KPP_PID_BEFORE=""
for PROC in /proc/[0-9]*; do
  EXE="$(readlink "$PROC/exe" 2>/dev/null || :)"
  case "$EXE" in
    */KPPMainAppV2) KPP_PID_BEFORE="$(basename "$PROC")"; break ;;
  esac
done

INSTALLED_STATUS="$("$OPKG" status kppmods-royalroad-webview-probe 2>/dev/null || :)"
if printf '%s\n' "$INSTALLED_STATUS" | grep -Fq 'Version: 1.0.0-r1'; then
  say "The reviewed probe package is already installed; refreshing its disabled state."
else
  screen_status "Installing disabled WebView probe"
  say "Installing the passive WebView probe IPK (no activation post-install hook)."
  if "$OPKG" install "$PACKAGE"; then
    say "opkg installation succeeded."
  else
    OPKG_RC=$?
    say "ERROR: opkg install failed (exit $OPKG_RC)."
    INSTALLED_STATUS="$("$OPKG" status kppmods-royalroad-webview-probe 2>/dev/null || :)"
    if ! printf '%s\n' "$INSTALLED_STATUS" | grep -Fq 'Version: 1.0.0-r1'; then
      if [ "$STATE_EXISTED" -eq 1 ] && [ -s "$STATE_BACKUP" ]; then
        cp "$STATE_BACKUP" "$DISABLED_FILE" || true
      elif [ "$STATE_EXISTED" -eq 0 ]; then
        rm -f "$DISABLED_FILE"
      fi
    fi
    fail "Could not install the WebView probe. See the private install log."
  fi
fi

say "Preparing KPP Mods runtime cache."
"$KPPMOD_CLI" --prepare-runtime ||
  fail "KPP Mods could not refresh its runtime cache; the extension ID remains disabled."
say "Reconciling KPP Mods while the extension remains disabled."
"$KPPMOD_CLI" reconcile ||
  fail "KPP Mods could not register the disabled extension; its disabled marker was retained."

KPP_PID_AFTER=""
for PROC in /proc/[0-9]*; do
  EXE="$(readlink "$PROC/exe" 2>/dev/null || :)"
  case "$EXE" in
    */KPPMainAppV2) KPP_PID_AFTER="$(basename "$PROC")"; break ;;
  esac
done
if [ "$KPP_PID_BEFORE" = "$KPP_PID_AFTER" ] && [ -n "$KPP_PID_AFTER" ]; then
  say "KPPMainApp PID unchanged ($KPP_PID_AFTER); the current browser process was preserved."
else
  say "NOTICE: KPPMainApp PID changed (before=$KPP_PID_BEFORE after=$KPP_PID_AFTER)."
fi

LIST_OUTPUT="$("$KPPMOD_CLI" list 2>&1)" ||
  fail "Could not verify the extension list: $LIST_OUTPUT"
PROBE_ENTRY="$(printf '%s\n' "$LIST_OUTPUT" | tr '{' '\n' | grep -F 'royalroad-webview-probe' | head -n 1)"
[ -n "$PROBE_ENTRY" ] ||
  fail "The probe package does not appear in kppmod list after installation."
printf '%s\n' "$PROBE_ENTRY" | grep -Fq '"enabled":false' ||
  fail "The probe extension is not confirmed disabled; do not enable or proceed until inspected."

{
  printf '%s\n' "installed_version=1.0.0-r1"
  printf '%s\n' "extension_id=royalroad-webview-probe"
  printf '%s\n' "enabled=false"
  printf '%s\n' "native_target=kppmainapp"
  printf '%s\n' "installed_at=$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo unknown)"
} > "$PROBE_DIR/rr-webview-probe-installed"

rm -f "$SELF"
say "SUCCESS: WebView probe installed and verified disabled."
say "No page URL, title, cookie, page text, JavaScript or DOM data has been read."
say "Next action: deliberately enable Royal Road WebView Probe in KPP Mods Settings > Extensions."
screen_status "Probe installed - disabled by default"
exit 0
