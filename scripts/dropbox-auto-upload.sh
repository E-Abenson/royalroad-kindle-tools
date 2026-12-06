#!/bin/sh
# Reusable Dropbox uploader for automated Kindle diagnostic reports.
# Uses the existing private three-line config; it never performs an interactive login.
set -eu
umask 077
DOCS="/mnt/us/documents"
INTERNAL="$DOCS/.royalroadtools"
HELPER_DIR="/mnt/us/.royalroadtools/dropbox-uploader"
CONF="$INTERNAL/dropbox-uploader.conf"
say() { printf '%s\n' "$*"; }
fail() { say "Dropbox auto-upload failed: $1" >&2; exit 1; }
LOCAL_FILE=""
REMOTE_NAME=""
[ "$#" -ge 1 ] && LOCAL_FILE="$1"
[ "$#" -ge 2 ] && REMOTE_NAME="$2"
[ -n "$LOCAL_FILE" ] || fail "no local report file was supplied."
[ -f "$LOCAL_FILE" ] && [ -r "$LOCAL_FILE" ] || fail "the report file does not exist or cannot be read."
[ -s "$CONF" ] || fail "Dropbox is not configured; run Dropbox-Setup.sh first."
command -v curl >/dev/null 2>&1 || fail "curl is not available on this Kindle."
APP_KEY="$(sed -n '1p' "$CONF" 2>/dev/null | tr -d '\r')"
REFRESH_TOKEN="$(sed -n '2p' "$CONF" 2>/dev/null | tr -d '\r')"
DESTINATION="$(sed -n '3p' "$CONF" 2>/dev/null | tr -d '\r')"
[ "$APP_KEY" = "qvov9nlzw9d19u9" ] || fail "the saved Dropbox app key is missing or invalid."
[ -n "$REFRESH_TOKEN" ] || fail "the saved Dropbox refresh token is missing."
TOKEN_LENGTH="$(printf '%s' "$REFRESH_TOKEN" | wc -c | tr -d '[:space:]')"
[ "$TOKEN_LENGTH" -ge 20 ] || fail "the saved Dropbox refresh token is incomplete."
case "$REFRESH_TOKEN" in *[[:space:]]*) fail "the saved Dropbox refresh token contains invalid whitespace." ;; esac
[ -n "$DESTINATION" ] || DESTINATION="/Kindle tests"
case "$DESTINATION" in /*) ;; *) fail "the configured Dropbox destination is not an absolute folder path." ;; esac
[ "$DESTINATION" != "/" ] || fail "the configured Dropbox destination must be a folder, not the Dropbox root."
printf '%s' "$DESTINATION" | grep -Eq '^[A-Za-z0-9 /._-]+$' || fail "the configured Dropbox folder contains characters that cannot safely be used in an upload path."
case "$DESTINATION" in *//*|*/../*|*/..|*/./*|*/.) fail "the configured Dropbox folder contains an unsafe path component." ;; esac
DESTINATION="$(printf '%s' "$DESTINATION" | sed 's#/*$##')"
if [ -z "$REMOTE_NAME" ]; then REMOTE_NAME="$(basename "$LOCAL_FILE")"; fi
case "$REMOTE_NAME" in ""|*/*|*\\*|*\"*|*[!A-Za-z0-9._-]*) fail "the remote filename is invalid." ;; esac
REMOTE_PATH="$DESTINATION/$REMOTE_NAME"
TMP_DIR="$HELPER_DIR/.dropbox-auto-upload.$$"
mkdir "$TMP_DIR" 2>/dev/null || fail "could not create a private temporary upload directory."
trap 'rm -rf "$TMP_DIR"' EXIT HUP INT TERM
REFRESH_FILE="$TMP_DIR/refresh-token"
TOKEN_RESPONSE="$TMP_DIR/token-response.json"
AUTH_HEADER="$TMP_DIR/auth-header.txt"
UPLOAD_RESPONSE="$TMP_DIR/upload-response.json"
printf '%s' "$REFRESH_TOKEN" > "$REFRESH_FILE"
unset REFRESH_TOKEN
chmod 600 "$REFRESH_FILE"
say "Refreshing the saved Dropbox authorization..."
if ! curl -fLsS --connect-timeout 10 --max-time 35 \
  --data-urlencode "grant_type=refresh_token" \
  --data-urlencode "client_id=$APP_KEY" \
  --data-urlencode "refresh_token@$REFRESH_FILE" \
  --output "$TOKEN_RESPONSE" \
  "https://api.dropbox.com/oauth2/token"; then
  fail "Dropbox authorization could not be refreshed. The local report has been kept."
fi
ACCESS_TOKEN="$(sed -n 's/.*"access_token"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$TOKEN_RESPONSE" | sed -n '1p')"
[ -n "$ACCESS_TOKEN" ] || fail "Dropbox did not return an access token. The local report has been kept."
printf 'Authorization: Bearer %s\n' "$ACCESS_TOKEN" > "$AUTH_HEADER"
unset ACCESS_TOKEN
chmod 600 "$AUTH_HEADER"
UPLOAD_ARGS="{\"path\":\"$REMOTE_PATH\",\"mode\":\"add\",\"autorename\":true,\"mute\":true}"
say "Uploading report to Dropbox..."
if ! curl -fLsS --connect-timeout 10 --max-time 120 \
  --request POST \
  --header "@$AUTH_HEADER" \
  --header "Dropbox-API-Arg: $UPLOAD_ARGS" \
  --header "Content-Type: application/octet-stream" \
  --data-binary "@$LOCAL_FILE" \
  --output "$UPLOAD_RESPONSE" \
  "https://content.dropboxapi.com/2/files/upload"; then
  fail "Dropbox rejected the upload or the connection failed. The local report has been kept."
fi
grep -Fq '"path_display"' "$UPLOAD_RESPONSE" || fail "Dropbox did not confirm the uploaded file. The local report has been kept."
say "SUCCESS: Uploaded $REMOTE_PATH"
exit 0
