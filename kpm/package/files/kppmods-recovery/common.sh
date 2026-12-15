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

build_enabled_extension_inventory() {
  extension_root="$1"
  disabled_file="$2"
  disabled_ids="$(disabled_ids_from_file "$disabled_file")"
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
    if printf '%s\n' "$disabled_ids" | grep -Fqx "$extension_id"; then
      continue
    fi
    file_fingerprint="$(find "$extension_dir" -type f \( -name 'manifest.json' -o -name '*.so' -o -name '*.js' -o -name '*.json' \) -exec cksum {} \; 2>/dev/null | LC_ALL=C sort | cksum | awk '{print $1 ":" $2}')"
    printf '%s|%s\n' "$extension_id" "$file_fingerprint"
  done | LC_ALL=C sort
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

build_changed_enabled_ids() {
  old_inventory="$1"
  new_inventory="$2"
  while IFS='|' read -r extension_id fingerprint; do
    [ -n "$extension_id" ] || continue
    old_fingerprint="$(printf '%s\n' "$old_inventory" | awk -F '|' -v id="$extension_id" '$1 == id { print $2; exit }')"
    [ "$old_fingerprint" = "$fingerprint" ] || printf '%s\n' "$extension_id"
  done <<EOF
$new_inventory
EOF
}

build_disabled_json_with_ids() {
  current_disabled_file="$1"
  extra_ids="$2"
  all_ids="$( { disabled_ids_from_file "$current_disabled_file"; printf '%s\n' "$extra_ids"; } |
    awk 'NF && !seen[$0]++' | LC_ALL=C sort )"
  result='['
  separator=
  while IFS= read -r extension_id; do
    [ -n "$extension_id" ] || continue
    case "$extension_id" in
      ui-host|mod-manager) continue ;;
      ''|*[!a-z0-9.-]*) continue ;;
    esac
    result="$result$separator\"$extension_id\""
    separator=,
  done <<EOF
$all_ids
EOF
  printf '%s]\n' "$result"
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
  affected_extension_ids="$3"
  if [ "$config_pending" = 1 ] && [ "$has_last_good" = 1 ]; then
    if [ -n "$affected_extension_ids" ]; then
      printf '%s\n' '--disable-offending'
    else
      printf '%s\n' '--restore-last-good'
    fi
  else
    printf '%s\n' '--safe-mode'
  fi
}

should_trigger_missing_kpp_recovery() {
  upstart_status="$1"
  absent_seconds="$2"
  case "$upstart_status" in
    *start/running*)
      [ "$absent_seconds" -ge 25 ]
      ;;
    *stop/waiting*|*"Unknown job"*|*"unknown job"*)
      return 1
      ;;
    *)
      return 1
      ;;
  esac
}
