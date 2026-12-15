#!/bin/sh
# Shared, dependency-light helpers for the KPP recovery tools.

disabled_ids_from_file() {
  disabled_file="$1"
  [ -s "$disabled_file" ] || return 0
  tr -d '[:space:]' < "$disabled_file" |
    sed 's/^\[//;s/\]$//' |
    tr ',' '\n' |
    sed 's/^"//;s/"$//' |
    grep -E '^[a-z0-9.-]+$' || true
}

build_extension_ids() {
  extension_root="$1"
  for extension_dir in "$extension_root"/*; do
    [ -d "$extension_dir" ] || continue
    extension_id="$(basename "$extension_dir")"
    case "$extension_id" in
      ui-host|mod-manager) continue ;;
      ''|*[!a-z0-9.-]*) continue ;;
    esac
    manifest="$extension_dir/manifest.json"
    [ -s "$manifest" ] || continue
    grep -Eq "\"id\"[[:space:]]*:[[:space:]]*\"$extension_id\"" "$manifest" || continue
    printf '%s\n' "$extension_id"
  done | LC_ALL=C sort
}

build_enabled_extension_ids() {
  extension_root="$1"
  disabled_file="$2"
  disabled_ids="$(disabled_ids_from_file "$disabled_file")"
  extension_ids="$(build_extension_ids "$extension_root")"
  while IFS= read -r extension_id; do
    [ -n "$extension_id" ] || continue
    if ! printf '%s\n' "$disabled_ids" | grep -Fqx "$extension_id"; then
      printf '%s\n' "$extension_id"
    fi
  done <<EOF
$extension_ids
EOF
}

build_newly_enabled_ids() {
  old_enabled_ids="$1"
  new_enabled_ids="$2"
  while IFS= read -r extension_id; do
    [ -n "$extension_id" ] || continue
    if ! printf '%s\n' "$old_enabled_ids" | grep -Fqx "$extension_id"; then
      printf '%s\n' "$extension_id"
    fi
  done <<EOF
$new_enabled_ids
EOF
}

build_safe_mode_disabled_json() {
  extension_root="$1"
  result='['
  separator=
  for extension_dir in "$extension_root"/*; do
    [ -d "$extension_dir" ] || continue
    extension_id="$(basename "$extension_dir")"
    case "$extension_id" in
      ui-host|mod-manager) continue ;;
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

select_recovery_action() {
  config_pending="$1"
  has_last_good="$2"
  if [ "$config_pending" = 1 ] && [ "$has_last_good" = 1 ]; then
    printf '%s\n' '--restore-last-good'
  else
    printf '%s\n' '--safe-mode'
  fi
}
