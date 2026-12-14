#!/bin/sh
set -eu
INSTALLER="kpm/package/scriptlets/Install-RR-WebView-Probe.sh"
HOOK="kpm/package/install.sh"
MANIFEST="kppmods/royalroad-webview-probe/manifest.json"
BUILDER="scripts/native/build_rr_webview_probe_payload.py"
NATIVE="scripts/native/rr_webview_probe.c"
WORKFLOW=".github/workflows/publish-kpm.yml"

test -s "$INSTALLER" && test -s "$HOOK" && test -s "$MANIFEST"
test -s "$BUILDER" && test -s "$NATIVE"
sh -n "$INSTALLER"

grep -Fq 'TOOLS_VERSION=1.1.214' "$INSTALLER"
grep -Fq 'PROBE_VERSION=1.0.8-r3' "$INSTALLER"
grep -Fq 'INSTALL_SUCCEEDED=0' "$INSTALLER"
grep -Fq 'INSTALL_SUCCEEDED=1' "$INSTALLER"
grep -Fq 'FAILURE_DIAGNOSTICS_BEGIN' "$INSTALLER"
grep -Fq 'FAILURE_DIAGNOSTICS_END' "$INSTALLER"
grep -Fq 'diag_tree source "$EXTENSION_PARENT"' "$INSTALLER"
grep -Fq 'diag_tree runtime "$RUNTIME_EXTENSION_PARENT"' "$INSTALLER"
grep -Fq 'diag_command "kppmod-health"' "$INSTALLER"
grep -Fq 'diag_command "kppmod-list"' "$INSTALLER"
grep -Fq 'installer_exit "$?"' "$INSTALLER"
grep -Fq ': > "$LOG"' "$INSTALLER"
grep -Fq 'native_target=kppmainapp+webreader' "$INSTALLER"
grep -Fq '"$KPPMOD_CLI" "$ACTIVATION_COMMAND" royalroad-webview-probe </dev/null' "$INSTALLER"
grep -Fq 'Verified: KPP Mods reports royalroad-webview-probe enabled=true and both target processes have loaded the native module.' "$INSTALLER"
! grep -Fq 'mv -f "$TEMP_STATE" "$DISABLED_FILE"' "$INSTALLER"
grep -Fq 'Failure report saved locally; Dropbox upload queued in the background.' "$INSTALLER"
grep -Fq 'stage=${CURRENT_STAGE:-unknown}' "$INSTALLER"
grep -Fq 'DIAG_KPPMAINAPP_PID_BEFORE=${KPP_PID_BEFORE:-not-recorded}' "$INSTALLER"
grep -Fq 'KPP_PID_AFTER_ENABLE="$(find_kppmainapp_pid)"' "$INSTALLER"
grep -Fq 'KPPMainApp PID after activation:' "$INSTALLER"
grep -Fq 'safe_stop_kppmainapp_for_reload() {' "$INSTALLER"
grep -Fq 'prepare_appmgrd_for_reload() {' "$INSTALLER"
grep -Fq 'restore_appmgrd_after_reload() {' "$INSTALLER"
grep -Fq '/sbin/initctl stop --no-wait kppmainapp' "$INSTALLER"
grep -Fq 'kill -STOP "$SAFE_STOP_PID"' "$INSTALLER"
grep -Fq 'KPPMAINAPP_FLAG_FILE=' "$INSTALLER"
grep -Fq 'wait_for_probe_in_both_targets() {' "$INSTALLER"
grep -Fq 'probe_module_loaded_in_job kppmainapp' "$INSTALLER"
grep -Fq 'probe_module_loaded_in_job webreader' "$INSTALLER"
grep -Fq 'DIAG_PID="${DIAG_PROC##*/}"' "$INSTALLER"
grep -Fq 'DIAG_EXTENSION path=${DIAG_CHILD##*/}' "$INSTALLER"
if grep -Fq '\${' "$INSTALLER"; then
  echo "A shell diagnostic still contains a backslash-escaped variable expansion." >&2
  exit 1
fi

# The only self-removal must live inside the success-only worker EXIT handler.
test "$(grep -Fc 'rm -f "$SELF"' "$INSTALLER")" -eq 1
awk '/^installer_exit\(\) \{$/ { inside=1 } inside && /rm -f "\$SELF"/ { found=1 } inside && /^}$/ { exit !found } END { if (!found) exit 1 }' "$INSTALLER"

if grep -Eiq '/proc/[^ ]*/(mem|cmdline)|window[_ -]?title|page[_ -]?url|document[_ -]?url|browser[_ -]?history' "$INSTALLER"; then
  echo "Sensitive browser/process data collection was introduced into installer diagnostics."
  exit 1
fi

grep -Fq 'installed_version=1.0.8-r3' "$HOOK"
grep -Fq 'runtime_recovery_schema=runtime-cache-scan-cleanup-v2-kppmainapp-job-id' "$HOOK"
grep -Fq '"version": "1.0.8-r3"' "$HOOK"
grep -Fq 'native_target=kppmainapp+webreader' "$HOOK"
grep -Fq 'EXPECTED_VERSION = "1.0.8-r3"' "$BUILDER"
grep -Fq '"version": "1.0.8-r3"' "$MANIFEST"
grep -Fq '"process": "kppmainapp"' "$MANIFEST"
grep -Fq '"process": "webreader"' "$MANIFEST"
grep -Fq 'rr_is_kppmainapp_process_name' "$NATIVE"
grep -Fq 'rr_is_wait_upload_owner_for_process("kppmainapp")' scripts/native/test_rr_webview_probe.c
grep -Fq 'RRWVPROBE v9' "$NATIVE"
grep -Fq 'sh scripts/test_probe_installer_diagnostics.sh' "$WORKFLOW"

# Exercise the actual EXIT handler in a child shell. Successful workers may
# retire the launcher only after cleanup; failures and parent launchers must keep it.
TEST_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/rr-probe-exit-test.XXXXXX")"
trap 'rm -rf "$TEST_ROOT"' EXIT HUP INT TERM
EXIT_FUNCTION="$TEST_ROOT/installer-exit-function.sh"
awk '/^installer_exit\(\) \{$/ { inside=1 } inside { print } inside && /^}$/ { exit }' "$INSTALLER" > "$EXIT_FUNCTION"
test -s "$EXIT_FUNCTION"
RUNNER="$TEST_ROOT/run-exit-handler.sh"
cat > "$RUNNER" <<'RUNNER_EOF'
#!/bin/sh
set -eu
. "$EXIT_FUNCTION"
say() { :; }
cleanup() { [ -f "$SELF" ] || exit 91; : > "$TRACE"; }
screen_status() { :; }
emit_failure_diagnostics() { :; }
upload_failure_log_async() { :; }
restore_appmgrd_after_reload() { return 0; }
APPMGRD_STOPPED_BY_INSTALLER=0
SELF="$RUN_SELF"
TRACE="$RUN_TRACE"
WORKER_MODE="$RUN_WORKER_MODE"
INSTALL_SUCCEEDED="$RUN_INSTALL_SUCCEEDED"
FAILURE_RECORDED=0
installer_exit "$RUN_EXIT_STATUS"
RUNNER_EOF
chmod 755 "$RUNNER"

SUCCESS_LAUNCHER="$TEST_ROOT/success-launcher.sh"
SUCCESS_TRACE="$TEST_ROOT/success-trace"
printf '%s\n' 'running installer fixture' > "$SUCCESS_LAUNCHER"
env EXIT_FUNCTION="$EXIT_FUNCTION" RUN_SELF="$SUCCESS_LAUNCHER" RUN_TRACE="$SUCCESS_TRACE" RUN_WORKER_MODE=1 RUN_INSTALL_SUCCEEDED=1 RUN_EXIT_STATUS=0 sh "$RUNNER"
test ! -e "$SUCCESS_LAUNCHER"
test -f "$SUCCESS_TRACE"

FAILED_LAUNCHER="$TEST_ROOT/failed-launcher.sh"
FAILED_TRACE="$TEST_ROOT/failed-trace"
printf '%s\n' 'failed installer fixture' > "$FAILED_LAUNCHER"
if env EXIT_FUNCTION="$EXIT_FUNCTION" RUN_SELF="$FAILED_LAUNCHER" RUN_TRACE="$FAILED_TRACE" RUN_WORKER_MODE=1 RUN_INSTALL_SUCCEEDED=0 RUN_EXIT_STATUS=1 sh "$RUNNER"; then
  echo "The failure-path fixture unexpectedly returned success." >&2
  exit 1
else
  failure_status=$?
  test "$failure_status" -eq 1
fi
test -s "$FAILED_LAUNCHER"
test -f "$FAILED_TRACE"

PARENT_LAUNCHER="$TEST_ROOT/parent-launcher.sh"
PARENT_TRACE="$TEST_ROOT/parent-trace"
printf '%s\n' 'parent launcher fixture' > "$PARENT_LAUNCHER"
env EXIT_FUNCTION="$EXIT_FUNCTION" RUN_SELF="$PARENT_LAUNCHER" RUN_TRACE="$PARENT_TRACE" RUN_WORKER_MODE=0 RUN_INSTALL_SUCCEEDED=1 RUN_EXIT_STATUS=0 sh "$RUNNER"
test -s "$PARENT_LAUNCHER"
test -f "$PARENT_TRACE"

# Execute the actual tree diagnostic against a fixture to prove shell expansion.
DIAG_FUNCTION="$TEST_ROOT/diag-tree-function.sh"
awk '/^diag_tree\(\) \{$/ { inside=1 } inside { print } inside && /^}$/ { exit }' "$INSTALLER" > "$DIAG_FUNCTION"
test -s "$DIAG_FUNCTION"
DIAG_RUNNER="$TEST_ROOT/run-diag-tree.sh"
cat > "$DIAG_RUNNER" <<'DIAG_EOF'
#!/bin/sh
set -eu
. "$DIAG_FUNCTION"
say() { printf '%s\n' "$*"; }
diag_tree fixture "$TREE_ROOT"
DIAG_EOF
chmod 755 "$DIAG_RUNNER"
mkdir -p "$TEST_ROOT/tree/fixture-child"
printf '%s\n' '{"id":"fixture-child"}' > "$TEST_ROOT/tree/fixture-child/manifest.json"
DIAG_OUTPUT="$(env DIAG_FUNCTION="$DIAG_FUNCTION" TREE_ROOT="$TEST_ROOT/tree" sh "$DIAG_RUNNER")"
printf '%s\n' "$DIAG_OUTPUT" | grep -Fq 'DIAG_EXTENSION path=fixture-child'
if printf '%s\n' "$DIAG_OUTPUT" | grep -Fq '${DIAG_CHILD'; then
  echo "The diagnostic tree output left a literal variable placeholder." >&2
  exit 1
fi

echo "Verified safe appmgrd/KPPMainApp reload ordering, marker-scoped crash recovery, real module mappings in both target processes, fully expanded diagnostics, success-only launcher retirement, and failure-safe reporting."
