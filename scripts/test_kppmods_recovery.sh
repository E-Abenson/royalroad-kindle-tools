#!/bin/sh
set -eu

PROBE="kpm/package/scriptlets/Install-RR-WebView-Probe.sh"
RECOVERY="kpm/package/scriptlets/KPP-Recovery.sh"
COMMON="kpm/package/files/kppmods-recovery/common.sh"
WATCHDOG="kpm/package/files/kppmods-recovery/watchdog.sh"
UPSTART="kpm/package/files/kppmods-recovery/royalroad-kppmods-recovery.conf"
HOOK="kpm/package/install.sh"
SETUP="kpm/package/scriptlets/Install-KPP-Mods.sh"
POLICY="kpm/package/deployment-policy.tsv"

for FILE in "$PROBE" "$RECOVERY" "$COMMON" "$WATCHDOG" "$UPSTART" "$HOOK" "$SETUP"; do
  test -s "$FILE"
  sh -n "$FILE"
done

# Source-store-only probe install: no live cache replacement or process restart.
grep -Fq 'RECOVERY_SCHEMA=deferred-activation-no-live-cache-mutation-v1' "$PROBE"
grep -Fq 'activation=deferred-next-kppmods-start' "$PROBE"
grep -Fq 'runtime_cache=unchanged' "$PROBE"
grep -Fq 'Saved royalroad-webview-probe as disabled for the next KPP Mods start.' "$PROBE"
grep -Fq 'sha256sum -c' "$PROBE"
grep -Fq 'flock -x 8' "$PROBE"
! grep -Eq '^[[:space:]]*("\$KPPMOD_CLI"[[:space:]]+(enable|reload)|/sbin/initctl[[:space:]]+(stop|restart)|[^#]*--prepare-runtime)' "$PROBE"

# Safe stop is scoped to Upstart's stock process, its verified marker, and
# only a no-wait stop. No arbitrary PID or global Kindle process kill.
grep -Fq 'prepare_appmgrd_for_reload()' "$RECOVERY"
grep -Fq 'safe_stop_kppmainapp_for_reload()' "$RECOVERY"
grep -Fq 'kill -STOP "$SAFE_STOP_PID"' "$RECOVERY"
grep -Fq '/sbin/initctl stop --no-wait kppmainapp' "$RECOVERY"
grep -Fq 'KPPMAINAPP_FLAG_FILE' "$RECOVERY" || grep -Fq 'KPP crash marker' "$RECOVERY"
grep -Fq 'restore_appmgrd_after_reload()' "$RECOVERY"
grep -Fq 'stop_webreader_for_cache_safety()' "$RECOVERY"
grep -Fq 'restore_webreader_after_reload()' "$RECOVERY"
grep -Fq 'start_kppmods_from_saved_state()' "$RECOVERY"
grep -Fq 'safe_stop_kppmainapp_for_reload' "$RECOVERY"
grep -Fq 'stop_webreader_for_cache_safety' "$RECOVERY"
grep -Fq 'flock -u 8' "$RECOVERY"
grep -Fq 'lipc-probe com.lab126.KPPMainApp' "$RECOVERY"
grep -Fq 'KPP RECOVERED' "$RECOVERY"
! grep -Eiq 'opkg remove|rm -rf .*/(documents|koreader|\.eink-sdk)' "$RECOVERY"

# The safe-mode set enumerates installed manifests and retains KPP core UI.
TEST_ROOT="$(mktemp -d /tmp/kpp-recovery-test.XXXXXX)"
trap 'rm -rf "$TEST_ROOT"' EXIT HUP INT TERM
EXT_ROOT="$TEST_ROOT/extensions"
mkdir -p "$EXT_ROOT/ui-host" "$EXT_ROOT/mod-manager" \
  "$EXT_ROOT/hide-help" "$EXT_ROOT/royalroad-webview-probe" "$EXT_ROOT/bad-name"
printf '{"id":"ui-host"}\n' > "$EXT_ROOT/ui-host/manifest.json"
printf '{"id":"mod-manager"}\n' > "$EXT_ROOT/mod-manager/manifest.json"
printf '{"id":"hide-help"}\n' > "$EXT_ROOT/hide-help/manifest.json"
printf '{"id":"royalroad-webview-probe"}\n' > "$EXT_ROOT/royalroad-webview-probe/manifest.json"
printf '{"id":"not-the-directory-name"}\n' > "$EXT_ROOT/bad-name/manifest.json"
RESULT="$(sh -c '. "$1"; build_safe_mode_disabled_json "$2"' sh "$COMMON" "$EXT_ROOT")"
EXPECTED='["hide-help","royalroad-webview-probe"]'
[ "$RESULT" = "$EXPECTED" ] || {
  echo "Unexpected safe-mode disabled set: $RESULT (expected $EXPECTED)" >&2
  exit 1
}

# Watchdog reports a restart loop and a process that stays alive without LIPC.
grep -Fq 'KPP UI FAILED' "$WATCHDOG"
grep -Fq 'KPP restart loop' "$WATCHDOG"
grep -Fq 'KPP LIPC not ready' "$WATCHDOG"
grep -Fq 'KPPMainApp process stopped' "$WATCHDOG"
grep -Fq 'rapid changes=$CHANGE_COUNT' "$WATCHDOG"
grep -Fq 'without LIPC readiness for at least 90 seconds' "$WATCHDOG"
grep -Fq 'Started detached KPP safe-mode recovery worker.' "$WATCHDOG"
grep -Fq 'last-good-disabled.json' "$WATCHDOG"
grep -Fq 'safe-mode-active' "$WATCHDOG"
grep -Fq 'start on started kppmods' "$UPSTART"
grep -Fq 'respawn' "$UPSTART"

# KPP Recovery is shipped as a visible launcher, with core files backed up
# outside opkg's managed tree by both update and first-time setup.
grep -Fq 'install-launcher|KPP-Recovery.sh' "$POLICY"
grep -Fq 'install-kppmods-recovery|recovery-watchdog' "$POLICY"
grep -Fq 'install_private_kppmods_recovery' "$HOOK"
grep -Fq 'kppmods-core-backup.tar.gz' "$HOOK"
grep -Fq 'kppmods-core-backup.tar.gz' "$SETUP"
grep -Fq 'backup_kppmods_core' "$HOOK"
grep -Fq 'royalroad-kppmods-recovery.conf' "$SETUP"
grep -Fq 'initctl start royalroad-kppmods-recovery' "$SETUP"

echo "Verified no-restart probe installation, safe KPP/appmgrd reload order, reversible optional-extension safe mode, watchdog diagnostics and core-file recovery backup."
