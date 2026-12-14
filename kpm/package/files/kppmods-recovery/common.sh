#!/bin/sh
# Shared, dependency-light helpers for the KPP recovery tools.

build_safe_mode_disabled_json() {
  extension_root="$1"
  result='['
  separator=
  for extension_dir in "$extension_root"/*; do
    [ -d "$extension_dir" ] || continue
    extension_id="$(basename "$extension_dir")"
    case "$extension_id" in
      ui-host|mod-manager) continue ;;
    esac
    case "$extension_id" in
      ''|*[!a-z0-9.-]*) continue ;;
    esac
    manifest="$extension_dir/manifest.json"
    [ -s "$manifest" ] || continue
    grep -Eq "\"id\"[[:space:]]*:[[:space:]]*\"$extension_id\"" "$manifest" || continue
    result="$result$separator\"$extension_id\""
    separator=,
  done
  printf '%s]\n' "$result"
}
