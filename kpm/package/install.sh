#!/bin/sh
# KPM install hook. Installs active launchers and a private version-report helper.
# Retired-artifact cleanup is built into KPM-Update-All.
set -e
DOCS="/mnt/us/documents"
INTERNAL_DIR="$DOCS/.royalroadtools"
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

# Retire the failed same-tab bookmarklet in the package install hook itself.
# This runs during the upgrade, even when KPM Update All is still executing
# its previously installed cleanup function.
retire_legacy_inpage_test() {
  LEGACY_LAUNCHER="$DOCS/KPP-InPage-Text-Test-Install.sh"
  LEGACY_CACHE="/mnt/us/kmc/kpm/packages/royalroad-kindle-tools/scriptlets/KPP-InPage-Text-Test-Install.sh"

  for LEGACY_FILE in "$LEGACY_LAUNCHER" "$LEGACY_CACHE"; do
    if [ -f "$LEGACY_FILE" ] || [ -L "$LEGACY_FILE" ]; then
      if rm -f "$LEGACY_FILE" 2>/dev/null &&
         [ ! -e "$LEGACY_FILE" ] && [ ! -L "$LEGACY_FILE" ]; then
        say "Removed retired KPP bookmarklet installer: $LEGACY_FILE"
      else
        say "WARNING: Could not remove retired KPP bookmarklet installer: $LEGACY_FILE"
      fi
    fi
  done

  DB="/var/local/KPPBrowser.db"
  LEGACY_BACKUP="$INTERNAL_DIR/KPPBrowser.db.before-inpage-test"
  DB_CLEAN=0

  if [ ! -f "$DB" ]; then
    say "WARNING: KPP browser database is absent; leaving any old private backup untouched."
  elif ! command -v sqlite3 >/dev/null 2>&1; then
    say "WARNING: sqlite3 is unavailable; the retired KPP test bookmark was not checked."
  else
    TABLE_COUNT="$(sqlite3 -cmd '.timeout 5000' "$DB" "SELECT COUNT(*) FROM sqlite_master WHERE type='table' AND name='bookmark';" 2>/dev/null || true)"
    if [ "$TABLE_COUNT" != "1" ]; then
      say "WARNING: KPP bookmark table could not be verified; leaving browser data and old backup untouched."
    else
      EXISTING="$(sqlite3 -cmd '.timeout 5000' "$DB" "SELECT COUNT(*) FROM bookmark WHERE instr(url,'RR_INPAGE_TEXT_TEST_V1')>0;" 2>/dev/null || true)"
      case "$EXISTING" in
        0)
          DB_CLEAN=1
          ;;
        ''|*[!0-9]*)
          say "WARNING: Could not inspect the KPP test bookmark; leaving browser data and old backup untouched."
          ;;
        *)
          umask 077
          DB_BACKUP="$(mktemp "$INTERNAL_DIR/.KPPBrowser-retire-inpage.XXXXXX" 2>/dev/null || true)"
          if [ -n "$DB_BACKUP" ] &&
             sqlite3 -cmd '.timeout 5000' "$DB" ".backup '$DB_BACKUP'" >/dev/null 2>&1 &&
             [ -s "$DB_BACKUP" ]; then
            chmod 600 "$DB_BACKUP" 2>/dev/null || true
            if sqlite3 -cmd '.timeout 5000' "$DB" "BEGIN IMMEDIATE; DELETE FROM bookmark WHERE instr(url,'RR_INPAGE_TEXT_TEST_V1')>0; COMMIT;" >/dev/null 2>&1; then
              REMAINING="$(sqlite3 -cmd '.timeout 5000' "$DB" "SELECT COUNT(*) FROM bookmark WHERE instr(url,'RR_INPAGE_TEXT_TEST_V1')>0;" 2>/dev/null || true)"
              if [ "$REMAINING" = "0" ]; then
                rm -f "$DB_BACKUP"
                DB_CLEAN=1
                say "Removed the retired KPP bookmarklet entry; unrelated bookmarks were preserved."
              else
                say "WARNING: KPP bookmark removal could not be verified; private database backup retained at $DB_BACKUP"
              fi
            else
              say "WARNING: KPP bookmark database is busy or could not be updated; private database backup retained at $DB_BACKUP"
            fi
          else
            [ -z "$DB_BACKUP" ] || rm -f "$DB_BACKUP"
            say "WARNING: Could not create a private KPP bookmark database backup; no bookmark was changed."
          fi
          ;;
      esac
    fi
  fi

  if [ "$DB_CLEAN" -eq 1 ] && [ -f "$LEGACY_BACKUP" ]; then
    rm -f "$LEGACY_BACKUP" 2>/dev/null || say "WARNING: Could not remove obsolete private KPP bookmark backup."
  fi
}

retire_legacy_inpage_test


install_scriptlet() {
  SOURCE="$1"; DEST="$2"; TEMP="$DEST.new.$"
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
# It shares the exact three-line OAuth credential file with the separate KPM add-on.
install_dropbox_koreader_plugin() {
  SOURCE_ARCHIVE="files/dropbox.koplugin.tar.gz"
  KO_ROOT="/mnt/us/koreader"
  PLUGIN_ROOT="$KO_ROOT/plugins"
  PLUGIN_NAME="dropbox.koplugin"
  DEST_DIR="$PLUGIN_ROOT/$PLUGIN_NAME"
  STAGE_ROOT="$PLUGIN_ROOT/.dropbox-plugin-stage.$$"
  TEMP_DIR="$PLUGIN_ROOT/.$PLUGIN_NAME.new.$$"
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
  TEMP_DIR="$PLUGIN_ROOT/.$PLUGIN_NAME.new.$"
  BACKUP_DIR="$PLUGIN_ROOT/.$PLUGIN_NAME.backup.$"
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


say "Royal Road Kindle Tools — installing current toolset."
install_scriptlet "scriptlets/KPP-Native-Bridge-Export.sh" "$DOCS/KPP-Native-Bridge-Export.sh"
install_scriptlet "scriptlets/KPP-JavaScript-Bundle-Export.sh" "$DOCS/KPP-JavaScript-Bundle-Export.sh"
install_scriptlet "scriptlets/KPM-Update-All.sh" "$DOCS/KPM-Update-All.sh"
install_scriptlet "scriptlets/Inspect-USB-Screen.sh" "$DOCS/Inspect-USB-Screen.sh"

install_scriptlet "scriptlets/RoyalRoadTools-Version-Info.sh" "$INTERNAL_DIR/version-info.sh"
install_screenlockpin_plugin
install_dropbox_koreader_plugin

say "ScreenLockPin and the separate Dropbox KOReader plugin installation steps are complete."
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
say "Manual launchers installed: native bridge export, JavaScript bundle export, USB display inspection, and KPM updater."
say "The separate USB overlay package is not staged or reapplied by this package; any existing installation is left untouched."
say "The version-report helper is private; no version-report launcher is installed."
say "The version report is refreshed after KPM exits, not from inside the KPM install hook."
say "No diagnostic, native export, or report upload was executed by installation."
say "Package version: $PACKAGE_VERSION"
say "Installation complete."
