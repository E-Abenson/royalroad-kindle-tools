#!/bin/sh
set -eu

RECOVERY="kpm/package/scriptlets/KPP-Recovery.sh"
COMMON="kpm/package/files/kppmods-recovery/common.sh"
WATCHDOG="kpm/package/files/kppmods-recovery/watchdog.sh"
UPSTART="kpm/package/files/kppmods-recovery/royalroad-kppmods-recovery.conf"
HOOK="kpm/package/install.sh"
SETUP="kpm/package/scriptlets/Install-KPP-Mods.sh"
POLICY="kpm/package/deployment-policy.tsv"

must_contain() {
  FILE="$1"; NEEDLE="$2"
  grep -Fq -- "$NEEDLE" "$FILE" || {
    echo "FAIL: $FILE is missing required text: $NEEDLE" >&2
    exit 1
  }
}
must_not_contain() {
  FILE="$1"; NEEDLE="$2"
  if grep -Fq -- "$NEEDLE" "$FILE"; then
    echo "FAIL: $FILE unexpectedly contains: $NEEDLE" >&2
    exit 1
  fi
}

for FILE in "$RECOVERY" "$COMMON" "$WATCHDOG" "$HOOK" "$SETUP"; do
  test -s "$FILE" || { echo "FAIL: missing/empty file $FILE" >&2; exit 1; }
  sh -n "$FILE" || { echo "FAIL: shell syntax failed for $FILE" >&2; exit 1; }
done
test -s "$UPSTART" || { echo "FAIL: Upstart watchdog job file is missing." >&2; exit 1; }

# The restored installer only stages the extension in the SDK source store.
must_contain "$POLICY" 'install-launcher|Install-RR-WebView-Probe.sh'
must_contain "kpm/package/scriptlets/Install-RR-WebView-Probe.sh" 'runtime_reload=requested-no'
must_contain "kpm/package/scriptlets/Install-RR-WebView-Probe.sh" 'extension_settings_changed=no'
must_not_contain "kpm/package/scriptlets/Install-RR-WebView-Probe.sh" 'disabled.json'
must_not_contain "kpm/package/scriptlets/Install-RR-WebView-Probe.sh" 'kppmods-start'
must_not_contain "kpm/package/scriptlets/Install-RR-WebView-Probe.sh" '/sbin/initctl'

# Worker lock handoff: the UI launcher does not reserve the lock its child needs.
PARENT_BLOCK="$(sed -n '/^if \[ "\$WORKER" -eq 0 \]; then$/,/^fi$/p' "$RECOVERY")"
printf '%s\n' "$PARENT_BLOCK" | grep -Fq 'setsid /bin/sh -c' || {
  echo "FAIL: Recovery parent does not start a detached worker." >&2; exit 1;
}
if printf '%s\n' "$PARENT_BLOCK" | grep -Fq 'mkdir "$LOCK"'; then
  echo "FAIL: Recovery parent still takes the worker lock." >&2; exit 1
fi
must_contain "$RECOVERY" 'if ! mkdir "$LOCK"'
must_contain "$RECOVERY" '--restore-last-good'
must_contain "$RECOVERY" '--restore-previous-good'
must_contain "$RECOVERY" '--disable-offending'
must_contain "$RECOVERY" 'rollback-disabled.json'
must_contain "$RECOVERY" 'previous-good-disabled.json'
must_contain "$RECOVERY" 'safe_stop_kppmainapp_for_reload()'
must_contain "$RECOVERY" 'restore_appmgrd_after_reload()'
must_contain "$RECOVERY" 'stop_webreader_for_cache_safety()'
must_contain "$RECOVERY" 'restore_webreader_after_reload()'
must_contain "$RECOVERY" 'restore_appmgrd_after_reload || fail "appmgrd could not relaunch the saved Kindle UI context."'

# Regression: the appmgrd context launch must precede the KPPMainApp LIPC
# readiness check. Waiting for KPPMainApp before asking appmgrd to launch it
# caused the recovery worker to time out with a blank Kindle screen.
APP_RESTORE_BLOCK="$(sed -n '/^restore_appmgrd_after_reload() {/,/^}/p' "$RECOVERY")"
printf '%s\\n' "$APP_RESTORE_BLOCK" | grep -Fq '/usr/bin/lipc-set-prop com.lab126.appmgrd start "$RESUME_CONTEXT"' || {
  echo "FAIL: appmgrd restoration does not explicitly relaunch the Kindle UI context." >&2; exit 1;
}
if printf '%s\\n' "$APP_RESTORE_BLOCK" | grep -Fq 'lipc-probe com.lab126.KPPMainApp'; then
  echo "FAIL: appmgrd restoration still waits for KPPMainApp before launching the UI." >&2; exit 1
fi
CONTEXT_START_LINE="$(grep -nF '/usr/bin/lipc-set-prop com.lab126.appmgrd start "$RESUME_CONTEXT"' "$RECOVERY" | head -n 1 | cut -d: -f1)"
KPP_LIPC_PROBE_LINE="$(grep -nF '/usr/bin/lipc-probe com.lab126.KPPMainApp' "$RECOVERY" | head -n 1 | cut -d: -f1)"
[ -n "$CONTEXT_START_LINE" ] && [ -n "$KPP_LIPC_PROBE_LINE" ] && [ "$CONTEXT_START_LINE" -lt "$KPP_LIPC_PROBE_LINE" ] || {
  echo "FAIL: Kindle Home must be requested before the KPPMainApp readiness probe." >&2; exit 1;
}
must_contain "$RECOVERY" 'APPMGRD_RESTORE_ATTEMPTS" -lt 2'
must_contain "$RECOVERY" 'KPP Mods broker is still unavailable after 25 seconds'
must_contain "$RECOVERY" 'PARTIAL SUCCESS: Kindle UI and WebReader were restored in safe mode'
must_contain "$RECOVERY" 'APPMGRD_CONTEXT_REQUESTED=1'
must_contain "$RECOVERY" 'A request to launch the saved Kindle UI context was accepted by appmgrd before the readiness failure.'
BROKER_HEALTH_LINE="$(grep -nF 'KPPMODS_HEALTH_OUTPUT=' "$RECOVERY" | tail -n 1 | cut -d: -f1)"
WEBREADER_RESTORE_LINE="$(grep -nF 'restore_webreader_after_reload || fail' "$RECOVERY" | tail -n 1 | cut -d: -f1)"
[ "$WEBREADER_RESTORE_LINE" -lt "$BROKER_HEALTH_LINE" ] || {
  echo "FAIL: KPP Mods health waiting must not delay restoration of WebReader." >&2; exit 1;
}

APP_RESTORE_LINE="$(grep -nF 'restore_appmgrd_after_reload || fail' "$RECOVERY" | tail -n 1 | cut -d: -f1)"
WAIT_UI_LINE="$(grep -nF 'screen_status "Restoring Kindle UI"' "$RECOVERY" | tail -n 1 | cut -d: -f1)"
[ "$APP_RESTORE_LINE" -lt "$WAIT_UI_LINE" ] || {
  echo "FAIL: appmgrd must be restarted before waiting for KPPMainApp LIPC." >&2; exit 1;
}
must_contain "$RECOVERY" 'KPP RECOVERED'
must_not_contain "$RECOVERY" 'opkg remove'

# Exercise the same helper functions used on the Kindle, using fixture manifests.
TEST_ROOT="$(mktemp -d /tmp/kpp-recovery-test.XXXXXX)"
trap 'rm -rf "$TEST_ROOT"' EXIT HUP INT TERM
EXT_ROOT="$TEST_ROOT/extensions"
mkdir -p "$EXT_ROOT/ui-host" "$EXT_ROOT/mod-manager" \
  "$EXT_ROOT/hide-help" "$EXT_ROOT/royalroad-webview-probe" "$EXT_ROOT/bad-name"
printf '{"id":"ui-host"}\n' > "$EXT_ROOT/ui-host/manifest.json"
printf '{"id":"mod-manager"}\n' > "$EXT_ROOT/mod-manager/manifest.json"
printf '{"id":"hide-help"}\n' > "$EXT_ROOT/hide-help/manifest.json"
printf '{"id":"royalroad-webview-probe"}\n' > "$EXT_ROOT/royalroad-webview-probe/manifest.json"
printf '{"id":"different-id"}\n' > "$EXT_ROOT/bad-name/manifest.json"
OLD_DISABLED="$TEST_ROOT/old-disabled.json"
NEW_DISABLED="$TEST_ROOT/new-disabled.json"
printf '["hide-help","royalroad-webview-probe"]\n' > "$OLD_DISABLED"
printf '["hide-help"]\n' > "$NEW_DISABLED"
OLD_ENABLED="$(sh -c '. "$1"; build_enabled_extension_ids "$2" "$3"' sh "$COMMON" "$EXT_ROOT" "$OLD_DISABLED")"
NEW_ENABLED="$(sh -c '. "$1"; build_enabled_extension_ids "$2" "$3"' sh "$COMMON" "$EXT_ROOT" "$NEW_DISABLED")"
NEWLY_ENABLED="$(sh -c '. "$1"; build_newly_enabled_ids "$2" "$3"' sh "$COMMON" "$OLD_ENABLED" "$NEW_ENABLED")"
SAFE_MODE="$(sh -c '. "$1"; build_safe_mode_disabled_json "$2"' sh "$COMMON" "$EXT_ROOT")"
[ "$OLD_ENABLED" = "" ] || { echo "FAIL: old enabled list not empty: $OLD_ENABLED" >&2; exit 1; }
[ "$NEW_ENABLED" = "royalroad-webview-probe" ] || { echo "FAIL: enabled list wrong: $NEW_ENABLED" >&2; exit 1; }
[ "$NEWLY_ENABLED" = "royalroad-webview-probe" ] || { echo "FAIL: newly enabled diff wrong: $NEWLY_ENABLED" >&2; exit 1; }
mkdir -p "$EXT_ROOT/hide-help/lib"
printf 'old native module' > "$EXT_ROOT/hide-help/lib/libextension.so"
INVENTORY_DISABLED="$TEST_ROOT/inventory-disabled.json"
printf '[]\n' > "$INVENTORY_DISABLED"
OLD_INVENTORY="$(sh -c '. "$1"; build_enabled_extension_inventory "$2" "$3"' sh "$COMMON" "$EXT_ROOT" "$INVENTORY_DISABLED")"
printf 'new native module' > "$EXT_ROOT/hide-help/lib/libextension.so"
NEW_INVENTORY="$(sh -c '. "$1"; build_enabled_extension_inventory "$2" "$3"' sh "$COMMON" "$EXT_ROOT" "$INVENTORY_DISABLED")"
CHANGED_IDS="$(sh -c '. "$1"; build_changed_enabled_ids "$2" "$3"' sh "$COMMON" "$OLD_INVENTORY" "$NEW_INVENTORY")"
TARGETED_DISABLED="$(sh -c '. "$1"; build_disabled_json_with_ids "$2" "$3"' sh "$COMMON" "$INVENTORY_DISABLED" "$CHANGED_IDS")"
[ "$CHANGED_IDS" = "hide-help" ] || { echo "FAIL: changed active extension not detected: $CHANGED_IDS" >&2; exit 1; }
[ "$TARGETED_DISABLED" = '["hide-help"]' ] || { echo "FAIL: targeted disabled JSON wrong: $TARGETED_DISABLED" >&2; exit 1; }
[ "$SAFE_MODE" = '["hide-help","royalroad-webview-probe"]' ] || { echo "FAIL: safe-mode JSON wrong: $SAFE_MODE" >&2; exit 1; }
RESTORE_ACTION="$(sh -c '. "$1"; select_recovery_action "$2" "$3" "$4"' sh "$COMMON" 1 1 "")"
OFFENDING_ACTION="$(sh -c '. "$1"; select_recovery_action "$2" "$3" "$4"' sh "$COMMON" 1 1 "hide-help")"
SAFE_ACTION="$(sh -c '. "$1"; select_recovery_action "$2" "$3" "$4"' sh "$COMMON" 0 1 "")"
FIRST_BOOT_ACTION="$(sh -c '. "$1"; select_recovery_action "$2" "$3" "$4"' sh "$COMMON" 1 0 "hide-help")"
[ "$RESTORE_ACTION" = '--restore-last-good' ] || { echo "FAIL: settings-only change did not select last-good rollback." >&2; exit 1; }
[ "$OFFENDING_ACTION" = '--disable-offending' ] || { echo "FAIL: changed extension did not select targeted disable." >&2; exit 1; }
[ "$SAFE_ACTION" = '--safe-mode' ] || { echo "FAIL: unrelated incident should select safe mode." >&2; exit 1; }
[ "$FIRST_BOOT_ACTION" = '--safe-mode' ] || { echo "FAIL: no-baseline incident should select safe mode." >&2; exit 1; }
IDLE_STOP_ACTION="$(sh -c '. "$1"; if should_trigger_missing_kpp_recovery "$2" "$3"; then echo recover; else echo idle; fi' sh "$COMMON" 'stop/waiting' 300)"
UNKNOWN_JOB_ACTION="$(sh -c '. "$1"; if should_trigger_missing_kpp_recovery "$2" "$3"; then echo recover; else echo idle; fi' sh "$COMMON" 'Unknown job: kppmainapp' 300)"
ACTIVE_MISSING_ACTION="$(sh -c '. "$1"; if should_trigger_missing_kpp_recovery "$2" "$3"; then echo recover; else echo idle; fi' sh "$COMMON" 'kppmainapp start/running' 26)"
ACTIVE_STARTING_ACTION="$(sh -c '. "$1"; if should_trigger_missing_kpp_recovery "$2" "$3"; then echo recover; else echo idle; fi' sh "$COMMON" 'kppmainapp start/running' 2)"
[ "$IDLE_STOP_ACTION" = idle ] || { echo "FAIL: an unopened KPPMainApp must not trigger recovery." >&2; exit 1; }
[ "$UNKNOWN_JOB_ACTION" = idle ] || { echo "FAIL: an absent KPP job must not trigger automatic recovery." >&2; exit 1; }
[ "$ACTIVE_MISSING_ACTION" = recover ] || { echo "FAIL: an active Upstart job with a missing process was not detected." >&2; exit 1; }
[ "$ACTIVE_STARTING_ACTION" = idle ] || { echo "FAIL: a short process startup interval triggered recovery too early." >&2; exit 1; }

# Prove watchdog catches failure before first PID observation, loops, WebReader faults,
# identifies newly enabled extensions, waits through a health-check window and reports to Dropbox.
must_contain "$WATCHDOG" 'KPPMainApp Upstart job reports start/running but no process'
must_contain "$WATCHDOG" 'KPPMainApp restart loop'
must_contain "$WATCHDOG" 'KPPMainApp LIPC did not become ready'
must_contain "$WATCHDOG" 'WebReader restart loop'
must_contain "$WATCHDOG" 'Provisional KPP activation/update detected'
must_contain "$WATCHDOG" '60 seconds of KPPMainApp LIPC health'
must_contain "$WATCHDOG" 'newly_enabled_extensions='
must_contain "$WATCHDOG" 'changed_enabled_extensions='
must_contain "$WATCHDOG" 'build_enabled_extension_inventory'
must_contain "$WATCHDOG" 'build_changed_enabled_ids'
must_contain "$WATCHDOG" 'rollback-disabled.json'
must_contain "$WATCHDOG" 'kppmod_extensions='
must_contain "$WATCHDOG" 'select_recovery_action "$CONFIG_PENDING" "$HAS_LAST_GOOD" "$AFFECTED_EXTENSION_IDS"'
must_contain "$WATCHDOG" 'should_trigger_missing_kpp_recovery "$KPP_STATUS" "$ABSENT_SECONDS"'
must_contain "$COMMON" '--restore-last-good'
must_contain "$COMMON" '--disable-offending'
must_contain "$COMMON" '--safe-mode'
must_contain "$WATCHDOG" 'select_recovery_action'
must_contain "$WATCHDOG" 'Dropbox helper unavailable'
must_contain "$UPSTART" 'start on (started appmgrd or started kppmods)'
must_contain "$UPSTART" 'respawn'
must_contain "$POLICY" 'install-launcher|KPP-Recovery.sh'
must_contain "$POLICY" 'install-kppmods-recovery|recovery-watchdog'
must_contain "$HOOK" 'install_private_kppmods_recovery()'
must_contain "$HOOK" 'kppmods-core-backup.tar.gz'
must_contain "$HOOK" 'backup_kppmods_core'
must_contain "$SETUP" 'kppmods-core-backup.tar.gz'
must_contain "$SETUP" 'royalroad-kppmods-recovery.conf.new.$$'

echo "PASS: recovery lock handoff, last-good state, automatic rollback, safe mode, independent watchdog, health checks, and Dropbox reports."
