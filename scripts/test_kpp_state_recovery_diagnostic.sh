#!/bin/sh
set -eu

SCRIPT="kpm/package/scriptlets/KPP-State-Recovery-Diagnostic.sh"

test -s "$SCRIPT" || { echo "FAIL: KPP state diagnostic is missing." >&2; exit 1; }
sh -n "$SCRIPT" || { echo "FAIL: KPP state diagnostic shell syntax failed." >&2; exit 1; }

must_contain() {
  grep -Fq -- "$2" "$1" || {
    echo "FAIL: $1 is missing required text: $2" >&2
    exit 1
  }
}
must_not_contain() {
  if grep -Fq -- "$2" "$1"; then
    echo "FAIL: $1 unexpectedly contains: $2" >&2
    exit 1
  fi
}

must_contain "$SCRIPT" 'KPP-STATE-RECOVERY-DIAGNOSTIC-V1'
must_contain "$SCRIPT" 'opkg_status_kppmods'
must_contain "$SCRIPT" 'kppmods-core-backup.tar.gz'
must_contain "$SCRIPT" 'royalroad-kppmods-recovery'
must_contain "$SCRIPT" 'last-good-disabled.json'
must_contain "$SCRIPT" 'pending-disabled.json'
must_contain "$SCRIPT" 'rollback-disabled.json'
must_contain "$SCRIPT" 'recovery-worker.log'
must_contain "$SCRIPT" 'watchdog.log'
must_contain "$SCRIPT" '"$TIMEOUT_BIN" 8'
must_contain "$SCRIPT" 'dropbox-auto-upload.sh'
must_contain "$SCRIPT" 'KPP-State-Recovery-Diagnostic-$STAMP.txt'
must_contain "$SCRIPT" 'URI AND SAMPLE VALUES REDACTED'
must_contain "$SCRIPT" 'No KPP Mods configuration, package, runtime cache, process, or browser state was changed.'

# The collector may only query service status; it must never control Upstart.
if grep -Eq '^[[:space:]]*/sbin/initctl[[:space:]]+(start|stop|restart|reload)' "$SCRIPT"; then
  echo "FAIL: diagnostic contains a mutating Upstart command." >&2
  exit 1
fi
if grep -Eq '^[[:space:]]*(/usr/bin/)?opkg[[:space:]]+(install|remove|upgrade|update)' "$SCRIPT"; then
  echo "FAIL: diagnostic contains a mutating opkg command." >&2
  exit 1
fi
if grep -Eq '^[[:space:]]*(/mnt/us/.eink-sdk/usr/bin/)?kppmod[[:space:]]+(enable|disable|reload|apply|reconcile)' "$SCRIPT"; then
  echo "FAIL: diagnostic contains a mutating kppmod command." >&2
  exit 1
fi
if grep -Eq '^[[:space:]]*/bin/sh[[:space:]]+"\$SDK_RUN"[[:space:]]+"\$SDK_START"' "$SCRIPT"; then
  echo "FAIL: diagnostic invokes the KPP Mods startup helper." >&2
  exit 1
fi
if grep -Eq '^[[:space:]]*reboot([[:space:]]|$)' "$SCRIPT"; then
  echo "FAIL: diagnostic contains a reboot command." >&2
  exit 1
fi

# Confirm upload failure does not trigger a deletion or a repair action.
must_contain "$SCRIPT" 'The launcher remains available; no KPP Mods changes were made.'
must_not_contain "$SCRIPT" 'opkg remove kppmods'
must_not_contain "$SCRIPT" '"$KPPMOD" apply'
must_not_contain "$SCRIPT" 'kppmods-start" "$@'

echo "PASS: KPP package registration, core backup, runtime, watchdog and crash evidence are collected without changing KPP state."
