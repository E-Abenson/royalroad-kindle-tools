#!/bin/sh
# KPM install hook. Installs active launchers and a private version-report helper.
# Retired-artifact cleanup is built into KPM-Update-All.
set -e
DOCS="/mnt/us/documents"
INTERNAL_DIR="$DOCS/.royalroadtools"
DROPBOX_ROOT="/mnt/us/.royalroadtools"
DROPBOX_DIR="$DROPBOX_ROOT/dropbox-uploader"
PROBE_SOURCE_EXTENSION_DIR="/mnt/us/.eink-sdk/usr/lib/kppmods/extensions/royalroad-webview-probe"
PROBE_SOURCE_MARKER="$DROPBOX_ROOT/kppmods/rr-webview-probe-source-installed"
POLICY="deployment-policy.tsv"
mkdir -p "$DOCS" "$INTERNAL_DIR"
# One-time migration from the former queue-based cleaner. This package install
# hook runs during KPM Update All, so legacy cleanup state is removed without
# installing a separate cleaner or creating replacement state files.
rm -f "$DOCS/RoyalRoadTools-Cleanup.sh" \
  "$DOCS/RoyalRoadTools-Cleanup-Queue.txt" \
  "$DOCS/RoyalRoadTools-Cleanup-Completed.txt" \
  "$DOCS/RoyalRoadTools-Cleanup.log" \
  "$INTERNAL_DIR/cleanup.sh"
say() { printf '%s\n' "$*"; }

probe_source_install_complete() {
  [ -s "$PROBE_SOURCE_MARKER" ] && [ ! -L "$PROBE_SOURCE_MARKER" ] &&
  grep -Fqx 'installed_version=1.0.8-r4' "$PROBE_SOURCE_MARKER" &&
  grep -Fqx 'source_store=verified-r4' "$PROBE_SOURCE_MARKER" &&
  grep -Fqx 'extension_settings_changed=no' "$PROBE_SOURCE_MARKER" &&
  grep -Fqx 'runtime_reload=requested-no' "$PROBE_SOURCE_MARKER" &&
  [ -d "$PROBE_SOURCE_EXTENSION_DIR" ] &&
  [ ! -L "$PROBE_SOURCE_EXTENSION_DIR" ] &&
  [ -d "$PROBE_SOURCE_EXTENSION_DIR/lib" ] &&
  [ ! -L "$PROBE_SOURCE_EXTENSION_DIR/lib" ] &&
  [ -s "$PROBE_SOURCE_EXTENSION_DIR/manifest.json" ] &&
  [ ! -L "$PROBE_SOURCE_EXTENSION_DIR/manifest.json" ] &&
  grep -Fq '"id": "royalroad-webview-probe"' "$PROBE_SOURCE_EXTENSION_DIR/manifest.json" &&
  grep -Fq '"version": "1.0.8-r4"' "$PROBE_SOURCE_EXTENSION_DIR/manifest.json" &&
  [ -s "$PROBE_SOURCE_EXTENSION_DIR/lib/libkppmods-rr-webview-probe.so" ] &&
  [ ! -L "$PROBE_SOURCE_EXTENSION_DIR/lib/libkppmods-rr-webview-probe.so" ] || return 1
  MARKED_NATIVE_SHA="$(sed -n 's/^native_sha256=//p' "$PROBE_SOURCE_MARKER")"
  CURRENT_NATIVE_SHA="$(sha256sum "$PROBE_SOURCE_EXTENSION_DIR/lib/libkppmods-rr-webview-probe.so" 2>/dev/null | awk '{print $1}')"
  [ -n "$MARKED_NATIVE_SHA" ] && [ "$MARKED_NATIVE_SHA" = "$CURRENT_NATIVE_SHA" ]
}

install_scriptlet() {
  SOURCE="$1"; DEST="$2"; TEMP="$DEST.new.$(date +%s)"
  # One-time launchers stay removed after their private completion marker exists.
  if [ "$(basename "$DEST")" = "Install-KPP-Mods.sh" ] && [ -f "$INTERNAL_DIR/kppmods-setup-complete" ] && [ -x "/mnt/us/.eink-sdk/usr/bin/kppmod" ] && [ -x "$DOCS/kppmods.sh" ]; then
    rm -f "$DEST"
    say "KPP Mods setup already completed; not reinstalling its one-time launcher."
    return 0
  fi
  if [ "$(basename "$DEST")" = "Install-RR-WebView-Probe.sh" ] &&
     probe_source_install_complete; then
    rm -f "$DEST"
    say "Royal Road Content Diagnostic r4 is verified in the SDK source store; not reinstalling the one-time launcher."
    return 0
  fi
  if [ "$(basename "$DEST")" = "RR-Probe-Runtime-Diagnostic.sh" ] &&
     [ -s "$DROPBOX_ROOT/kppmods/rr-probe-runtime-diagnostic-complete" ]; then
    rm -f "$DEST"
    say "Royal Road probe runtime diagnostic already uploaded; not reinstalling its one-time launcher."
    return 0
  fi
  if [ "$(basename "$DEST")" = "KPP-State-Recovery-Diagnostic.sh" ] &&
     [ -s "$DROPBOX_ROOT/kppmods-recovery/state-diagnostic-complete" ]; then
    rm -f "$DEST"
    say "KPP state and recovery diagnostic already uploaded; not reinstalling its one-time launcher."
    return 0
  fi
  if [ -f "$DEST" ] && cmp -s "$SOURCE" "$DEST"; then
    say "Already current; leaving unchanged: $(basename "$DEST")"
    return 0
  fi
  if [ -e "$DEST" ] || [ -L "$DEST" ]; then
    say "Updating active launcher: $(basename "$DEST")"
  else
    say "Installing active launcher: $(basename "$DEST")"
  fi
  cp "$SOURCE" "$TEMP" || { rm -f "$TEMP"; return 1; }
  chmod 755 "$TEMP" || { rm -f "$TEMP"; return 1; }
  mv -f "$TEMP" "$DEST"
}


# The USB overlay is a separate KPM package. Do not stage or reapply it here.



# Install the independent manual Dropbox file browser for KOReader.
# It shares the same private three-line credential file with the bundled automatic KPP uploader.
install_dropbox_koreader_plugin() {
  SOURCE_ARCHIVE="files/dropbox.koplugin.tar.gz"
  KO_ROOT="/mnt/us/koreader"
  PLUGIN_ROOT="$KO_ROOT/plugins"
  PLUGIN_NAME="dropbox.koplugin"
  DEST_DIR="$PLUGIN_ROOT/$PLUGIN_NAME"
  STAGE_ROOT="$PLUGIN_ROOT/.dropbox-plugin-stage.$$"
  TEMP_DIR="$PLUGIN_ROOT/.$PLUGIN_NAME.new.$$.$"
  BACKUP_DIR="$PLUGIN_ROOT/.$PLUGIN_NAME.backup.$$"
  MARKER_NAME=".royalroad-kpm-managed"

  if [ ! -d "$KO_ROOT" ]; then
    say "ERROR: KOReader root not found: $KO_ROOT"
    return 1
  fi
  if [ -L "$DEST_DIR" ]; then
    say "ERROR: Refusing to replace a symbolic link at $DEST_DIR."
    return 1
  fi
  if [ -e "$DEST_DIR" ] && {
    [ ! -f "$DEST_DIR/$MARKER_NAME" ] ||
    ! grep -Fqx "managed_by=royalroad-kindle-tools" "$DEST_DIR/$MARKER_NAME"
  }; then
    say "ERROR: An unmanaged Dropbox KOReader plugin already exists. It was left untouched."
    return 1
  fi
  if ! command -v tar >/dev/null 2>&1 ||
     [ ! -s "$SOURCE_ARCHIVE" ] ||
     ! tar -tzf "$SOURCE_ARCHIVE" >/dev/null 2>&1; then
    say "ERROR: The bundled Dropbox KOReader plugin archive is missing or corrupt."
    return 1
  fi

  ARCHIVE_LIST="$(tar -tzf "$SOURCE_ARCHIVE")"
  for SOURCE_FILE in _meta.lua main.lua pkce.lua; do
    if ! printf '%s\n' "$ARCHIVE_LIST" | grep -Fqx "dropbox.koplugin/$SOURCE_FILE"; then
      say "ERROR: Dropbox KOReader plugin archive is missing $SOURCE_FILE."
      return 1
    fi
  done
  ENTRY_COUNT="$(printf '%s\n' "$ARCHIVE_LIST" | wc -l | tr -d ' ')"
  if [ "$ENTRY_COUNT" != "3" ]; then
    say "ERROR: Dropbox KOReader plugin archive contains unexpected entries."
    return 1
  fi

  mkdir -p "$PLUGIN_ROOT"
  rm -rf "$STAGE_ROOT" "$TEMP_DIR" "$BACKUP_DIR"
  if ! mkdir "$STAGE_ROOT" || ! tar -xzf "$SOURCE_ARCHIVE" -C "$STAGE_ROOT"; then
    rm -rf "$STAGE_ROOT"
    say "ERROR: Could not extract the Dropbox KOReader plugin."
    return 1
  fi
  STAGED_PLUGIN="$STAGE_ROOT/dropbox.koplugin"
  if [ ! -s "$STAGED_PLUGIN/main.lua" ] ||
     [ ! -s "$STAGED_PLUGIN/pkce.lua" ] ||
     [ ! -s "$STAGED_PLUGIN/_meta.lua" ]; then
    rm -rf "$STAGE_ROOT"
    say "ERROR: The extracted Dropbox KOReader plugin is incomplete."
    return 1
  fi
  if ! cp -R "$STAGED_PLUGIN" "$TEMP_DIR"; then
    rm -rf "$STAGE_ROOT" "$TEMP_DIR"
    say "ERROR: Could not stage the Dropbox KOReader plugin."
    return 1
  fi

  # KOReader's MenuSorter needs an explicit sorting_hint for third-party
  # plugins. Without it, the plugin is loaded and enabled but is not placed
  # under Tools -> More tools. Patch the staged copy, not the source archive,
  # so reinstalling/upgrading the KPM package reliably repairs the menu.
  if ! grep -Fq 'sorting_hint = "more_tools"' "$TEMP_DIR/main.lua"; then
    PATCHED_MAIN="$TEMP_DIR/main.lua.patched"
    if ! awk '
      !inserted && /menu_items[.]dropbox[[:space:]]*=/ {
        print
        print "    sorting_hint = \"more_tools\","
        inserted = 1
        next
      }
      { print }
      END { if (!inserted) exit 1 }
    ' "$TEMP_DIR/main.lua" > "$PATCHED_MAIN"; then
      rm -rf "$STAGE_ROOT" "$TEMP_DIR"
      say "ERROR: Could not locate the Dropbox main-menu entry to place it under Tools > More tools."
      return 1
    fi
    if ! grep -Fq 'sorting_hint = "more_tools"' "$PATCHED_MAIN"; then
      rm -f "$PATCHED_MAIN"
      rm -rf "$STAGE_ROOT" "$TEMP_DIR"
      say "ERROR: Could not verify the Dropbox Tools menu placement patch."
      return 1
    fi
    if ! mv "$PATCHED_MAIN" "$TEMP_DIR/main.lua"; then
      rm -rf "$STAGE_ROOT" "$TEMP_DIR"
      say "ERROR: Could not apply the Dropbox Tools menu placement patch."
      return 1
    fi
    say "Placed Dropbox under Tools > More tools."
  fi

  if ! {
    printf '%s\n' "managed_by=royalroad-kindle-tools"
    printf '%s\n' "plugin=dropbox.koplugin"
    printf '%s\n' "plugin_version=1.0.0"
  } > "$TEMP_DIR/$MARKER_NAME"; then
    rm -rf "$STAGE_ROOT" "$TEMP_DIR"
    say "ERROR: Could not write the Dropbox plugin ownership marker."
    return 1
  fi
  chmod 644 "$TEMP_DIR/main.lua" "$TEMP_DIR/pkce.lua" "$TEMP_DIR/_meta.lua" "$TEMP_DIR/$MARKER_NAME"

  if [ -d "$DEST_DIR" ] &&
     [ -f "$DEST_DIR/$MARKER_NAME" ] &&
     grep -Fqx "managed_by=royalroad-kindle-tools" "$DEST_DIR/$MARKER_NAME" &&
     cmp -s "$TEMP_DIR/_meta.lua" "$DEST_DIR/_meta.lua" &&
     cmp -s "$TEMP_DIR/main.lua" "$DEST_DIR/main.lua" &&
     cmp -s "$TEMP_DIR/pkce.lua" "$DEST_DIR/pkce.lua" &&
     cmp -s "$TEMP_DIR/$MARKER_NAME" "$DEST_DIR/$MARKER_NAME" &&
     [ "$(find "$DEST_DIR" -type f | wc -l | tr -d ' ')" = "4" ]; then
    rm -rf "$STAGE_ROOT" "$TEMP_DIR" "$BACKUP_DIR"
    say "Dropbox KOReader plugin is already current; leaving it unchanged."
    return 0
  fi

  HAD_OLD=0
  if [ -e "$DEST_DIR" ]; then
    if ! mv "$DEST_DIR" "$BACKUP_DIR"; then
      rm -rf "$STAGE_ROOT" "$TEMP_DIR"
      say "ERROR: Could not preserve the existing managed Dropbox plugin."
      return 1
    fi
    HAD_OLD=1
  fi
  if ! mv "$TEMP_DIR" "$DEST_DIR"; then
    rm -rf "$TEMP_DIR"
    if [ "$HAD_OLD" -eq 1 ]; then mv "$BACKUP_DIR" "$DEST_DIR" || true; fi
    rm -rf "$STAGE_ROOT"
    say "ERROR: Could not install the Dropbox KOReader plugin."
    return 1
  fi
  rm -rf "$BACKUP_DIR" "$STAGE_ROOT"
  say "Installed the separate manual Dropbox KOReader file-browser plugin."
  say "It shares Documents/.royalroadtools/dropbox-uploader.conf with the KPM Dropbox uploader."
}

# Install the KPM-managed ScreenLockPin plugin into the existing KOReader tree.
# Plugin PIN/settings live in KOReader's settings.reader.lua, not in this code folder.
install_screenlockpin_plugin() {
  SOURCE_DIR="files/screenlockpin.koplugin"
  KO_ROOT="/mnt/us/koreader"
  PLUGIN_ROOT="$KO_ROOT/plugins"
  PLUGIN_NAME="screenlockpin.koplugin"
  DEST_DIR="$PLUGIN_ROOT/$PLUGIN_NAME"
  TEMP_DIR="$PLUGIN_ROOT/.$PLUGIN_NAME.new.$$.$"
  BACKUP_DIR="$PLUGIN_ROOT/.$PLUGIN_NAME.backup.$$"
  MARKER="$DEST_DIR/.royalroad-kpm-managed"

  if [ ! -d "$KO_ROOT" ]; then
    say "ERROR: KOReader root not found: $KO_ROOT"
    return 1
  fi
  if [ ! -d "$SOURCE_DIR" ] ||
     [ ! -s "$SOURCE_DIR/_meta.lua" ] ||
     [ ! -s "$SOURCE_DIR/main.lua" ]; then
    say "ERROR: Required bundled ScreenLockPin plugin files are missing."
    return 1
  fi

  # SHA256SUMS is optional. If a publisher supplies it, keep the integrity
  # check; otherwise do not block installation of the verified-in-repository
  # plugin source files merely because the checksum manifest is absent.
  if [ -s "$SOURCE_DIR/SHA256SUMS" ]; then
    if ! (cd "$SOURCE_DIR" && sha256sum -c SHA256SUMS); then
      say "ERROR: Bundled ScreenLockPin checksum validation failed."
      return 1
    fi
  else
    say "NOTICE: Bundled ScreenLockPin SHA256SUMS is absent; source checksum validation skipped."
  fi

  mkdir -p "$PLUGIN_ROOT"
  rm -rf "$TEMP_DIR" "$BACKUP_DIR"
  if ! mkdir "$TEMP_DIR"; then
    say "ERROR: Could not create temporary ScreenLockPin folder."
    return 1
  fi
  if ! cp -R "$SOURCE_DIR"/. "$TEMP_DIR"/; then
    rm -rf "$TEMP_DIR"
    say "ERROR: Could not stage ScreenLockPin files."
    return 1
  fi
  if [ -s "$TEMP_DIR/SHA256SUMS" ]; then
    if ! (cd "$TEMP_DIR" && sha256sum -c SHA256SUMS); then
      rm -rf "$TEMP_DIR"
      say "ERROR: Staged ScreenLockPin files failed checksum validation."
      return 1
    fi
  else
    say "NOTICE: Staged ScreenLockPin has no SHA256SUMS; staged checksum validation skipped."
  fi

  if [ -d "$DEST_DIR" ] &&
     [ -f "$MARKER" ] &&
     grep -Fqx "managed_by=royalroad-kindle-tools" "$MARKER"; then
    if cp "$MARKER" "$TEMP_DIR/.royalroad-kpm-managed" 2>/dev/null &&
       diff -qr "$TEMP_DIR" "$DEST_DIR" >/dev/null 2>&1; then
      rm -rf "$TEMP_DIR" "$BACKUP_DIR"
      say "ScreenLockPin v2026.10 is already current; leaving it unchanged."
      return 0
    fi
    rm -f "$TEMP_DIR/.royalroad-kpm-managed"
  fi

  HAD_OLD=0
  if [ -e "$DEST_DIR" ] || [ -L "$DEST_DIR" ]; then
    if ! mv "$DEST_DIR" "$BACKUP_DIR"; then
      rm -rf "$TEMP_DIR"
      say "ERROR: Could not preserve the existing ScreenLockPin folder."
      return 1
    fi
    HAD_OLD=1
  fi

  if ! mv "$TEMP_DIR" "$DEST_DIR"; then
    rm -rf "$TEMP_DIR"
    if [ "$HAD_OLD" -eq 1 ]; then
      mv "$BACKUP_DIR" "$DEST_DIR" || true
    fi
    say "ERROR: Could not install ScreenLockPin into $DEST_DIR."
    return 1
  fi

  if ! {
    printf '%s\n' "managed_by=royalroad-kindle-tools"
    printf '%s\n' "upstream_version=2026.10"
  } > "$MARKER"; then
    rm -rf "$DEST_DIR"
    if [ "$HAD_OLD" -eq 1 ]; then
      mv "$BACKUP_DIR" "$DEST_DIR" || true
    fi
    say "ERROR: Could not write ScreenLockPin ownership marker."
    return 1
  fi

  rm -rf "$BACKUP_DIR"
  say "Installed ScreenLockPin v2026.10 into $DEST_DIR."
  say "Existing KOReader PIN and preferences were left in settings.reader.lua."
}


install_private_dropbox_helper() {
  ITEM="$1"
  SOURCE="files/$ITEM"
  DEST_DIR="$DROPBOX_DIR"
  DEST="$DEST_DIR/$ITEM"
  TEMP="$DEST.new.$(date +%s)"

  case "$ITEM" in
    Dropbox-Setup.sh|dropbox-auto-upload.sh) ;;
    *) say "ERROR: Unsafe private Dropbox helper name: $ITEM"; return 1 ;;
  esac
  [ -s "$SOURCE" ] || { say "ERROR: Private Dropbox helper source is missing: $SOURCE"; return 1; }
  [ ! -L "$DROPBOX_ROOT" ] || { say "ERROR: Refusing to install Dropbox helpers through a symbolic link."; return 1; }
  mkdir -p "$DROPBOX_ROOT" "$DEST_DIR" || return 1
  [ ! -L "$DROPBOX_ROOT" ] && [ ! -L "$DEST_DIR" ] || { say "ERROR: Refusing to write through a Dropbox helper directory symlink."; return 1; }
  chmod 700 "$DROPBOX_ROOT" "$DEST_DIR" 2>/dev/null || true

  if [ -f "$DEST" ] && cmp -s "$SOURCE" "$DEST"; then
    chmod 700 "$DEST" 2>/dev/null || true
    say "Private Dropbox helper is already current: $ITEM"
    return 0
  fi
  rm -f "$TEMP"
  cp "$SOURCE" "$TEMP" || { rm -f "$TEMP"; return 1; }
  chmod 700 "$TEMP" || { rm -f "$TEMP"; return 1; }
  mv -f "$TEMP" "$DEST" || { rm -f "$TEMP"; return 1; }
  say "Installed private Dropbox helper: $ITEM"
}

install_private_x11_helper() {
  SOURCE="files/kpp-x11-active-window"
  DEST_DIR="$DROPBOX_ROOT/bin"
  DEST="$DEST_DIR/kpp-x11-active-window"
  TEMP="$DEST.new.$(date +%s)"

  [ -s "$SOURCE" ] || { say "ERROR: ARMHF X11 helper source is missing: $SOURCE"; return 1; }
  [ ! -L "$DROPBOX_ROOT" ] || { say "ERROR: Refusing to install the X11 helper through a symbolic link."; return 1; }
  mkdir -p "$DROPBOX_ROOT" "$DEST_DIR" || return 1
  [ ! -L "$DROPBOX_ROOT" ] && [ ! -L "$DEST_DIR" ] || { say "ERROR: Refusing to write through an X11 helper directory symlink."; return 1; }
  chmod 700 "$DROPBOX_ROOT" "$DEST_DIR" 2>/dev/null || true

  if [ -f "$DEST" ] && cmp -s "$SOURCE" "$DEST"; then
    chmod 700 "$DEST" 2>/dev/null || true
    say "Private ARMHF X11 helper is already current."
    return 0
  fi

  rm -f "$TEMP"
  cp "$SOURCE" "$TEMP" || { rm -f "$TEMP"; return 1; }
  chmod 700 "$TEMP" || { rm -f "$TEMP"; return 1; }
  mv -f "$TEMP" "$DEST" || { rm -f "$TEMP"; return 1; }
  say "Installed private read-only ARMHF X11 helper."
}

backup_kppmods_core() {
  SDK_ROOT="/mnt/us/.eink-sdk"
  RECOVERY_DIR="$DROPBOX_ROOT/kppmods-recovery"
  [ -x "$SDK_ROOT/usr/bin/kppmod" ] && [ -d "$SDK_ROOT/usr/lib/kppmods" ] &&
    [ -d "$SDK_ROOT/usr/share/kppmods" ] || {
      say "KPP Mods core backup skipped; core source-store files are not all present."
      return 0
    }
  [ ! -L "$DROPBOX_ROOT" ] && [ ! -L "$RECOVERY_DIR" ] || {
    say "ERROR: Refusing to write the KPP Mods core backup through a symbolic link."
    return 1
  }
  mkdir -p "$DROPBOX_ROOT" "$RECOVERY_DIR" || return 1
  chmod 700 "$DROPBOX_ROOT" "$RECOVERY_DIR" 2>/dev/null || true
  TEMP="$RECOVERY_DIR/kppmods-core-backup.tar.gz.new.$$"
  set --
  set -- "$@" usr/bin/kppmod
  [ -e "$SDK_ROOT/usr/bin/kppmods-start" ] && set -- "$@" usr/bin/kppmods-start
  set -- "$@" usr/lib/kppmods usr/share/kppmods
  rm -f "$TEMP"
  if ! tar -czf "$TEMP" -C "$SDK_ROOT" "$@"; then
    rm -f "$TEMP"
    say "ERROR: Could not create the private KPP Mods core backup."
    return 1
  fi
  MEMBERS="$(tar -tzf "$TEMP" 2>/dev/null)" || {
    rm -f "$TEMP"
    say "ERROR: The new KPP Mods core backup failed its archive check."
    return 1
  }
  printf '%s\n' "$MEMBERS" | grep -Fq 'usr/bin/kppmod' &&
  printf '%s\n' "$MEMBERS" | grep -Fq 'usr/lib/kppmods/' &&
  printf '%s\n' "$MEMBERS" | grep -Fq 'usr/share/kppmods/' || {
    rm -f "$TEMP"
    say "ERROR: The new KPP Mods core backup is missing required files."
    return 1
  }
  chmod 600 "$TEMP" || { rm -f "$TEMP"; return 1; }
  mv -f "$TEMP" "$RECOVERY_DIR/kppmods-core-backup.tar.gz" || {
    rm -f "$TEMP"
    return 1
  }
  say "Saved a private KPP Mods core backup outside the opkg-managed directories."
}

install_private_kppmods_recovery() {
  SOURCE_DIR="files/kppmods-recovery"
  PRIVATE_DIR="$DROPBOX_ROOT/kppmods-recovery"
  [ ! -L "$DROPBOX_ROOT" ] && [ ! -L "$PRIVATE_DIR" ] || {
    say "ERROR: Refusing to install KPP recovery files through a symbolic link."
    return 1
  }
  mkdir -p "$DROPBOX_ROOT" "$PRIVATE_DIR" || return 1
  chmod 700 "$DROPBOX_ROOT" "$PRIVATE_DIR" 2>/dev/null || true

  for ITEM in common.sh watchdog.sh; do
    SOURCE="$SOURCE_DIR/$ITEM"
    DEST="$PRIVATE_DIR/$ITEM"
    TEMP="$DEST.new.$$"
    [ -s "$SOURCE" ] || {
      say "ERROR: KPP recovery source file is missing: $SOURCE"
      return 1
    }
    if [ -f "$DEST" ] && cmp -s "$SOURCE" "$DEST"; then
      continue
    fi
    cp "$SOURCE" "$TEMP" || { rm -f "$TEMP"; return 1; }
    chmod 700 "$TEMP" || { rm -f "$TEMP"; return 1; }
    mv -f "$TEMP" "$DEST" || { rm -f "$TEMP"; return 1; }
  done


  SOURCE_CONF="$SOURCE_DIR/royalroad-kppmods-recovery.conf"
  DEST_CONF="$PRIVATE_DIR/royalroad-kppmods-recovery.conf"
  TEMP_CONF="$DEST_CONF.new.$$"
  [ -s "$SOURCE_CONF" ] || {
    say "ERROR: KPP recovery Upstart source file is missing."
    return 1
  }
  cp "$SOURCE_CONF" "$TEMP_CONF" || { rm -f "$TEMP_CONF"; return 1; }
  chmod 644 "$TEMP_CONF" || { rm -f "$TEMP_CONF"; return 1; }
  mv -f "$TEMP_CONF" "$DEST_CONF" || { rm -f "$TEMP_CONF"; return 1; }

  # Persist the Upstart job in the SDK source store so the next normal
  # kppmods-start cache build will include it. Also activate it in this boot
  # when the KPP Mods overlay is already mounted.
  SDK_ROOT="/mnt/us/.eink-sdk"
  SOURCE_CONF="$SOURCE_DIR/royalroad-kppmods-recovery.conf"
  SDK_CONF_DIR="$SDK_ROOT/usr/share/kppmods/upstart"
  if [ -s "$SDK_ROOT/usr/bin/kppmod" ] && [ -d "$SDK_ROOT/usr/share/kppmods" ]; then
    [ -s "$SOURCE_CONF" ] || {
      say "ERROR: KPP recovery Upstart source file is missing."
      return 1
    }
    mkdir -p "$SDK_CONF_DIR" || return 1
    TEMP="$SDK_CONF_DIR/royalroad-kppmods-recovery.conf.new.$$"
    cp "$SOURCE_CONF" "$TEMP" || { rm -f "$TEMP"; return 1; }
    chmod 644 "$TEMP" || { rm -f "$TEMP"; return 1; }
    mv -f "$TEMP" "$SDK_CONF_DIR/royalroad-kppmods-recovery.conf" || return 1

    RUNTIME_CONF_DIR="/var/local/kppmods/current/share/kppmods/upstart"
    if [ -d "$RUNTIME_CONF_DIR" ] && [ ! -L "$RUNTIME_CONF_DIR" ]; then
      TEMP="$RUNTIME_CONF_DIR/royalroad-kppmods-recovery.conf.new.$$"
      cp "$SOURCE_CONF" "$TEMP" && chmod 644 "$TEMP" &&
        mv -f "$TEMP" "$RUNTIME_CONF_DIR/royalroad-kppmods-recovery.conf" ||
        say "WARNING: Recovery job is saved for the next KPP Mods start; live runtime copy could not be updated."
    fi

    ACTIVE_OVERLAY="/var/run/kppmods-upstart"
    if [ -d "$ACTIVE_OVERLAY" ] && [ -f "$ACTIVE_OVERLAY/.kppmods" ]; then
      TEMP="$ACTIVE_OVERLAY/royalroad-kppmods-recovery.conf.new.$$"
      cp "$SOURCE_CONF" "$TEMP" && chmod 644 "$TEMP" &&
        mv -f "$TEMP" "$ACTIVE_OVERLAY/royalroad-kppmods-recovery.conf" || return 1
      /sbin/initctl reload-configuration >/dev/null 2>&1 || return 1
      RECOVERY_STATUS="$(/sbin/initctl status royalroad-kppmods-recovery 2>&1 || :)"
      case "$RECOVERY_STATUS" in
        *start/running*)
          /sbin/initctl restart royalroad-kppmods-recovery >/dev/null 2>&1 ||
            say "WARNING: Could not restart the updated watchdog; it will refresh on the next KPP Mods startup."
          ;;
        *)
          /sbin/initctl start royalroad-kppmods-recovery >/dev/null 2>&1 ||
            say "WARNING: The recovery job will start on the next KPP Mods startup."
          ;;
      esac
    else
      say "KPP Mods is not currently active; the recovery job will be loaded on its next normal startup."
    fi
  else
    say "KPP Mods core is not installed yet; recovery launcher and private helpers are ready for the later KPP Mods setup."
  fi

  backup_kppmods_core || return 1
  say "Installed the KPP recovery launcher, watchdog, safe-mode helper and core-file backup."
}
install_private_kppmods_probe_payload() {
  SOURCE="files/rr-webview-probe-payload.tar.gz"
  CHECKSUM_SOURCE="$SOURCE.sha256"
  DEST_DIR="$DROPBOX_ROOT/kppmods"
  DEST="$DEST_DIR/rr-webview-probe-payload.tar.gz"
  TEMP="$DEST.new.$(date +%s)"

  [ -s "$SOURCE" ] || { say "ERROR: Direct-install KPP Mods probe payload is missing: $SOURCE"; return 1; }
  [ -s "$CHECKSUM_SOURCE" ] || { say "ERROR: Direct-install KPP Mods probe checksum is missing: $CHECKSUM_SOURCE"; return 1; }
  [ ! -L "$DROPBOX_ROOT" ] || { say "ERROR: Refusing to install the KPP Mods probe through a symbolic link."; return 1; }
  mkdir -p "$DROPBOX_ROOT" "$DEST_DIR" || return 1
  [ ! -L "$DROPBOX_ROOT" ] && [ ! -L "$DEST_DIR" ] || { say "ERROR: Refusing to write through a KPP Mods probe directory symlink."; return 1; }
  chmod 700 "$DROPBOX_ROOT" "$DEST_DIR" 2>/dev/null || true

  if [ -f "$DEST" ] && cmp -s "$SOURCE" "$DEST" &&
     [ -f "$DEST.sha256" ] && cmp -s "$CHECKSUM_SOURCE" "$DEST.sha256"; then
    chmod 600 "$DEST" "$DEST.sha256" 2>/dev/null || true
    say "Private KPP Mods WebView probe payload is already current."
  else
    rm -f "$TEMP" "$TEMP.sha256"
    cp "$SOURCE" "$TEMP" || { rm -f "$TEMP"; return 1; }
    cp "$CHECKSUM_SOURCE" "$TEMP.sha256" || { rm -f "$TEMP" "$TEMP.sha256"; return 1; }
    chmod 600 "$TEMP" "$TEMP.sha256" || { rm -f "$TEMP" "$TEMP.sha256"; return 1; }
    mv -f "$TEMP" "$DEST" || { rm -f "$TEMP" "$TEMP.sha256"; return 1; }
    mv -f "$TEMP.sha256" "$DEST.sha256" || { rm -f "$DEST" "$TEMP.sha256"; return 1; }
    say "Installed the direct-install KPP Mods WebView probe payload outside Documents."
  fi


  # Remove only the obsolete IPK and checksum generated by the earlier,
  # incorrect opkg-based installer. These are project-owned private artifacts.
  rm -f "$DEST_DIR/kppmods-royalroad-webview-probe_1.0.0-r1_kindlehf.ipk" \
        "$DEST_DIR/kppmods-royalroad-webview-probe_1.0.0-r1_kindlehf.ipk.sha256"
}

policy_has() {
  awk -F '|' -v action="$1" -v item="$2" '$1 == action && $2 == item { found=1 } END { exit !found }' "$POLICY"
}

say "Royal Road Kindle Tools — applying deployment policy."
if [ ! -s "$POLICY" ]; then
  say "ERROR: deployment-policy.tsv is missing; refusing to deploy launchers or plugins."
  exit 1
fi
INSTALL_SCREENLOCKPIN_PLUGIN=0
INSTALL_DROPBOX_PLUGIN=0
INSTALL_KPPMODS_PROBE_PAYLOAD=0
while IFS='|' read -r ACTION ITEM; do
  case "$ACTION" in
    ""|"#"*) continue ;;
    install-launcher)
      case "$ITEM" in ""|*/*|*[!A-Za-z0-9._-]*) say "ERROR: Unsafe launcher name in policy: $ITEM"; exit 1 ;; esac
      [ -s "scriptlets/$ITEM" ] || { say "ERROR: Policy launcher missing: scriptlets/$ITEM"; exit 1; }
      install_scriptlet "scriptlets/$ITEM" "$DOCS/$ITEM"
      ;;
    install-private-helper)
      [ "$ITEM" = "RoyalRoadTools-Version-Info.sh" ] && [ -s "scriptlets/$ITEM" ] || { say "ERROR: Invalid private helper in deployment policy: $ITEM"; exit 1; }
      install_scriptlet "scriptlets/$ITEM" "$INTERNAL_DIR/version-info.sh"
      ;;
    install-private-dropbox-helper)
      install_private_dropbox_helper "$ITEM" || exit 1
      ;;
    install-plugin)
      case "$ITEM" in
        dropbox.koplugin) INSTALL_DROPBOX_PLUGIN=1 ;;
        screenlockpin.koplugin) INSTALL_SCREENLOCKPIN_PLUGIN=1 ;;
        *) say "ERROR: Unknown plugin in deployment policy: $ITEM"; exit 1 ;;
      esac
      ;;
    install-kppmods-probe-payload)
      [ "$ITEM" = "royalroad-webview-probe" ] || { say "ERROR: Unknown KPP Mods probe payload in deployment policy: $ITEM"; exit 1; }
      INSTALL_KPPMODS_PROBE_PAYLOAD=1
      ;;
    install-kppmods-recovery)
      [ "$ITEM" = "recovery-watchdog" ] || { say "ERROR: Unknown KPP Mods recovery option in deployment policy: $ITEM"; exit 1; }
      install_private_kppmods_recovery || exit 1
      ;;
    retire-launcher|retire-output)
      case "$ITEM" in ""|*/*|*[!A-Za-z0-9._-]*) say "ERROR: Unsafe retired filename in policy: $ITEM"; exit 1 ;; esac
      if [ -f "$DOCS/$ITEM" ] || [ -L "$DOCS/$ITEM" ]; then
        rm -f "$DOCS/$ITEM" || { say "ERROR: Could not remove retired item: $ITEM"; exit 1; }
        say "Removed retired item: $ITEM"
      fi
      ;;
    retire-cache|catalogue-package|optional-kpm-package) ;;
    *) say "ERROR: Unknown deployment-policy action: $ACTION"; exit 1 ;;
  esac
done < "$POLICY"
install_private_x11_helper || exit 1
[ "$INSTALL_KPPMODS_PROBE_PAYLOAD" -eq 1 ] && install_private_kppmods_probe_payload
[ "$INSTALL_SCREENLOCKPIN_PLUGIN" -eq 1 ] && install_screenlockpin_plugin
[ "$INSTALL_DROPBOX_PLUGIN" -eq 1 ] && install_dropbox_koreader_plugin
# Remove the old visible Dropbox setup/test launcher files. The importer and
# automatic uploader now live only under the private .royalroadtools directory.
rm -f "$DOCS/Dropbox-Setup.sh" "$DOCS/dropbox-setup.sh" \
  "$DOCS/Dropbox-Auto-Upload.sh" "$DOCS/dropbox-auto-upload.sh" \
  "$DOCS/Dropbox-Setup.log" "$DOCS/Dropbox-Test-Upload.sh" "$DOCS/dropbox-test-upload.sh" \
  "$DOCS/Dropbox-Test-Upload.log" "$DOCS/dropbox-test-upload.log"
# Remove the previous helpers from the hidden Documents subfolder after the new
# copies have been installed outside Documents. Keep the shared config file.
LEGACY_DROPBOX_DIR="$INTERNAL_DIR/dropbox-uploader"
rm -f "$LEGACY_DROPBOX_DIR/Dropbox-Setup.sh" "$LEGACY_DROPBOX_DIR/dropbox-auto-upload.sh" \
  "$LEGACY_DROPBOX_DIR/dropbox-setup.log" "$LEGACY_DROPBOX_DIR/Dropbox-Test-Upload.sh" \
  "$LEGACY_DROPBOX_DIR/dropbox-test-upload.sh" "$LEGACY_DROPBOX_DIR/Dropbox-Test-Upload.log" \
  "$LEGACY_DROPBOX_DIR/dropbox-test-upload.log"
rmdir "$LEGACY_DROPBOX_DIR" 2>/dev/null || true
# The obsolete test uploader can be nested under Downloads or another library
# folder. Remove only its known legacy filenames, including the reported typo.
if command -v find >/dev/null 2>&1; then
  find "$DOCS" \( -type f -o -type l \) \( -name 'dropbox-test-upload.sh' -o -name 'Dropbox-Test-Upload.sh' -o -name 'dropbox-test-ipload.sh' -o -name 'dropboc-test-ipload.sh' \) -exec rm -f {} \; 2>/dev/null || true
  if find "$DOCS" \( -type f -o -type l \) \( -name 'dropbox-test-upload.sh' -o -name 'Dropbox-Test-Upload.sh' -o -name 'dropbox-test-ipload.sh' -o -name 'dropboc-test-ipload.sh' \) -print 2>/dev/null | grep -q .; then
    say "ERROR: A legacy Dropbox test uploader remains somewhere under Documents."
    exit 1
  fi
fi
if [ -s "$INTERNAL_DIR/dropbox-uploader.conf" ]; then
  rm -f "$DOCS/dropbox-uploader.txt" "$DOCS/dropbox-uploader.conf" \
    "$DOCS/Downloads/dropbox-uploader.txt" "$DOCS/Downloads/dropbox-uploader.conf" \
    "/mnt/us/downloads/dropbox-uploader.txt" "/mnt/us/downloads/dropbox-uploader.conf" \
    "/mnt/us/Downloads/dropbox-uploader.txt" "/mnt/us/Downloads/dropbox-uploader.conf"
fi
say "Deployment policy applied: maintenance, diagnostics, KPP Mods setup, and the optional disabled WebView probe installer are managed."
say "The native exporter, Hermes exporter and USB screen inspector are retired and removed."
say "The existing Rav Zvi USB overlay remains separate and is not installed or reapplied by the core package."


say "Reading the package version from manifest.json..."
VERSION_COMPONENTS="$(sed -n '/"version"[[:space:]]*:/,/]/p' manifest.json | grep -E '^[[:space:]]*[0-9]+[[:space:],]*$' | tr -cd '0-9\n' | tr '\n' ' ')"
set -- $VERSION_COMPONENTS
if [ "$#" -ge 3 ]; then
  PACKAGE_VERSION="$1.$2.$3"
else
  PACKAGE_VERSION="unknown"
fi
say "Package version resolved as: $PACKAGE_VERSION"

STAMP_TEMP="$DOCS/.RoyalRoadTools-installed-version.txt.tmp.$$"
{
  printf 'version=%s\n' "$PACKAGE_VERSION"
  printf 'installed_at=%s\n' "$(date '+%Y-%m-%d %H:%M:%S')"
} > "$STAMP_TEMP"
if ! chmod 600 "$STAMP_TEMP"; then
  rm -f "$STAMP_TEMP"
  say "ERROR: Could not protect the installed-version stamp."
  exit 1
fi
if ! mv -f "$STAMP_TEMP" "$DOCS/.RoyalRoadTools-installed-version.txt"; then
  rm -f "$STAMP_TEMP"
  say "ERROR: Could not write the installed-version stamp."
  exit 1
fi

say "Retired-artifact cleanup is built into KPM-Update-All; no cleanup helper or temporary handoff is created."
say "Manual launchers installed: KPM Update All, KPP WebKit Process Check, and the one-time KPP Mods setup launcher (until setup succeeds)."
say "The separate USB overlay package is not staged or reapplied by this package; any existing installation is left untouched."
say "The version-report helper is private; no version-report launcher is installed."
say "The version report is refreshed after KPM exits, not from inside the KPM install hook."
say "No diagnostic, native export, or report upload was executed by installation."
say "Package version: $PACKAGE_VERSION"
say "Installation complete."
