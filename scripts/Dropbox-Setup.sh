#!/bin/sh
# Dropbox setup helper v1.0.5.
# Persistent diagnostics are written to Documents/Dropbox-Setup.log.
set -eu

SCRIPT_VERSION="1.0.6"
DOCS="/mnt/us/documents"
LOG=""

# Open the log before doing any setup work; use one fallback path if needed.
for LOG_CANDIDATE in "$DOCS/Dropbox-Setup.log" "/mnt/us/Dropbox-Setup.log" "/tmp/Dropbox-Setup.log"; do
    if (umask 077; : > "$LOG_CANDIDATE") 2>/dev/null; then
        LOG="$LOG_CANDIDATE"
        break
    fi
done
if [ -z "$LOG" ]; then
    printf '%s\n' "Dropbox setup could not create a diagnostic log in Documents, /mnt/us, or /tmp."
    exit 1
fi
log() {
    LOG_NOW="$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || printf 'time-unknown')"
    printf '[%s] %s\n' "$LOG_NOW" "$*" >> "$LOG" 2>/dev/null || true
}
log "============================================================"
log "Dropbox setup diagnostics starting; helper_version=$SCRIPT_VERSION"
log "Launcher path: $0"
log "Device time: $(date 2>/dev/null || printf 'unavailable')"
log "Diagnostic log path: $LOG"

INTERNAL="$DOCS/.royalroadtools"
CONF="$INTERNAL/dropbox-uploader.conf"
AUTH_STATE="$INTERNAL/.dropbox-oauth-state"
AUTH_RESULT="$INTERNAL/.dropbox-oauth-result"
WEBROOT="$INTERNAL/.dropbox-oauth-web"
HTTPD_LOG="$INTERNAL/.dropbox-httpd-startup.log"
CURL_ERROR="$INTERNAL/.dropbox-local-curl-error"
PROBE_TMP="$INTERNAL/.dropbox-lipc-probe"
LIPC_READ_TMP="$INTERNAL/.dropbox-lipc-read"
LIPC_SERVICE="com.lab126.kppbrowser"
BOOKMARK_TITLE="Dropbox Test Uploader Setup"
BOOKMARK_URL="http://localhost:18981/"
PORT="18981"
SERVER_PID=""

mkdir -p "$DOCS" 2>/dev/null || {
    printf '%s\n' "Dropbox setup could not access Documents."
    exit 1
}
: > "$LOG" 2>/dev/null || {
    printf '%s\n' "Dropbox setup could not create Documents/Dropbox-Setup.log."
    exit 1
}
chmod 600 "$LOG" 2>/dev/null || true

screen_message() {
    if command -v eips >/dev/null 2>&1; then
        eips 2 3 "$1" >/dev/null 2>&1 || true
        eips 2 5 "$2" >/dev/null 2>&1 || true
    fi
}

say_error() {
    log "ERROR: $1"
    screen_message "Dropbox setup failed" "See Documents/Dropbox-Setup.log"
    printf '%s\n' "Dropbox setup failed: $1" >&2
    exit 1
}

cleanup() {
    EXIT_CODE=$?
    trap - EXIT
    log "Finishing setup; exit code=$EXIT_CODE"
    if [ -n "$SERVER_PID" ]; then
        if kill -0 "$SERVER_PID" >/dev/null 2>&1; then
            if kill "$SERVER_PID" >/dev/null 2>&1; then
                log "Stopped local HTTP server pid=$SERVER_PID"
            else
                log "WARNING: could not stop local HTTP server pid=$SERVER_PID"
            fi
            wait "$SERVER_PID" 2>/dev/null || true
        else
            log "Local HTTP server pid=$SERVER_PID was already stopped"
        fi
    fi
    rm -f "$AUTH_STATE" "$AUTH_RESULT" "$HTTPD_LOG" "$CURL_ERROR" "$PROBE_TMP" "$LIPC_READ_TMP"
    rm -rf "$WEBROOT"
    log "Temporary OAuth state and web files removed; diagnostic log retained at $LOG"
    return "$EXIT_CODE"
}
trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

log "============================================================"
log "Dropbox setup initialization complete."
log "Device time: $(date 2>/dev/null || printf 'unavailable')"
if [ -r /etc/prettyversion.txt ]; then
    DEVICE_VERSION="$(cat /etc/prettyversion.txt 2>/dev/null | tr '\r\n' '  ')"
    log "Firmware: $DEVICE_VERSION"
elif [ -r /etc/firmware_version ]; then
    DEVICE_VERSION="$(cat /etc/firmware_version 2>/dev/null | tr '\r\n' '  ')"
    log "Firmware: $DEVICE_VERSION"
else
    log "Firmware version file not found"
fi
log "Running identity: $(id 2>/dev/null || printf 'unavailable')"
log "Diagnostic log: $LOG"
log "Bookmark target: title='$BOOKMARK_TITLE' url='$BOOKMARK_URL'"
log "LIPC service target: $LIPC_SERVICE property=insertBookmark"

mkdir -p "$INTERNAL" || say_error "Could not create the private setup folder."
chmod 700 "$INTERNAL" 2>/dev/null || true

for CMD in curl openssl busybox lipc-set-prop; do
    if command -v "$CMD" >/dev/null 2>&1; then
        log "Required command present: $CMD ($(command -v "$CMD"))"
    else
        say_error "Required Kindle command missing: $CMD"
    fi
done
if command -v lipc-probe >/dev/null 2>&1; then
    log "Optional diagnostic command present: lipc-probe"
else
    log "WARNING: lipc-probe is unavailable; browser-service discovery will be limited"
fi
if command -v lipc-get-prop >/dev/null 2>&1; then
    log "Optional diagnostic command present: lipc-get-prop"
else
    log "WARNING: lipc-get-prop is unavailable; read-back diagnostics will be limited"
fi

log "Generating OAuth PKCE values (values intentionally omitted from log)."
STATE="$(openssl rand -hex 16)" || say_error "Could not generate authorization state."
VERIFIER="$(openssl rand -hex 32)" || say_error "Could not generate PKCE verifier."
CHALLENGE="$(printf '%s' "$VERIFIER" | openssl dgst -sha256 -binary | openssl base64 | tr '+/' '-_' | tr -d '=\r\n')"
[ -n "$CHALLENGE" ] || say_error "Could not generate PKCE challenge."
printf '%s\n%s\n' "$STATE" "$VERIFIER" > "$AUTH_STATE" || say_error "Could not save private authorization state."
chmod 600 "$AUTH_STATE" || say_error "Could not secure private authorization state."
log "OAuth state and PKCE verifier created and stored with private permissions."

REDIRECT_URI="http://localhost:18981/cgi-bin/callback.cgi"
REDIRECT_ENCODED="http%3A%2F%2Flocalhost%3A18981%2Fcgi-bin%2Fcallback.cgi"
APP_KEY="qvov9nlzw9d19u9"
AUTH_URL="https://www.dropbox.com/oauth2/authorize?client_id=$APP_KEY&response_type=code&redirect_uri=$REDIRECT_ENCODED&token_access_type=offline&code_challenge=$CHALLENGE&code_challenge_method=S256&scope=files.content.write&state=$STATE"

log "Preparing temporary local authorization page."
rm -rf "$WEBROOT"
mkdir -p "$WEBROOT/cgi-bin" || say_error "Could not create the temporary authorization page folder."
chmod 700 "$WEBROOT" "$WEBROOT/cgi-bin" 2>/dev/null || true

cat > "$WEBROOT/index.html" <<EOF_HTML
<!doctype html>
<html>
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Connect Dropbox</title>
<style>
body{font-family:sans-serif;margin:2em;line-height:1.5;color:#222}
main{max-width:34em;margin:auto}
a{display:block;padding:1em;margin:1.5em 0;background:#1769aa;color:white;text-align:center;text-decoration:none;font-weight:bold;border-radius:8px}
.note{font-size:.9em;color:#555}
</style>
</head>
<body>
<main>
<h2>Connect your Dropbox</h2>
<p>Tap the button below and sign in to Dropbox. Approve the requested upload permission to finish setup.</p>
<a href="$AUTH_URL">AUTHORIZE DROPBOX</a>
<p class="note">This setup uses secure PKCE authorization. An App Secret is not needed. The refresh token will be stored privately on this Kindle.</p>
<p class="note">Setup only connects your account. It does not select, scan, or upload any files.</p>
</main>
</body>
</html>
EOF_HTML
[ -s "$WEBROOT/index.html" ] || say_error "The local authorization page was not created."
chmod 600 "$WEBROOT/index.html" || say_error "Could not set authorization page permissions."
log "Authorization page created; OAuth URL and PKCE values are not written to the log."

cat > "$WEBROOT/cgi-bin/callback.cgi" <<'CGI'
#!/bin/sh
printf 'Content-Type: text/html; charset=utf-8\r\n\r\n'

APP_KEY="__APP_KEY__"
REDIRECT_URI="__REDIRECT_URI__"
CONF="__CONF__"
AUTH_STATE="__AUTH_STATE__"
AUTH_RESULT="__AUTH_RESULT__"
LOG_FILE="__LOG_FILE__"

callback_log() {
    NOW="$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || printf 'time-unknown')"
    printf '[%s] CALLBACK: %s\n' "$NOW" "$*" >> "$LOG_FILE" 2>/dev/null || true
}

page_error() {
    callback_log "FAILED: $1"
    printf '%s\n' '<!doctype html><html><head><meta charset="utf-8"><title>Dropbox setup</title></head><body><h2>Dropbox was not connected</h2><p>Authorization could not be completed. Close this page and run Dropbox-Setup.sh again. See Dropbox-Setup.log for diagnostics.</p></body></html>'
    printf '%s\n' "failed" > "$AUTH_RESULT"
    exit 0
}

get_param() {
    printf '%s\n' "$QUERY_STRING" | tr '&' '\n' | awk -F= -v wanted="$1" '$1 == wanted { sub(/^[^=]*=/, ""); print; exit }'
}

CODE="$(get_param code)"
RECEIVED_STATE="$(get_param state)"
OAUTH_ERROR="$(get_param error)"
EXPECTED_STATE="$(sed -n '1p' "$AUTH_STATE" 2>/dev/null || true)"
VERIFIER="$(sed -n '2p' "$AUTH_STATE" 2>/dev/null || true)"

HAS_CODE="no"
HAS_STATE="no"
HAS_ERROR="no"
[ -n "$CODE" ] && HAS_CODE="yes"
[ -n "$RECEIVED_STATE" ] && HAS_STATE="yes"
[ -n "$OAUTH_ERROR" ] && HAS_ERROR="yes"
callback_log "Callback reached; code_present=$HAS_CODE state_present=$HAS_STATE oauth_error_present=$HAS_ERROR (values omitted)."

if [ -n "$OAUTH_ERROR" ]; then
    page_error "Dropbox returned an OAuth error."
fi
if [ -z "$CODE" ]; then
    page_error "OAuth callback did not include an authorization code."
fi
if [ -z "$VERIFIER" ]; then
    page_error "Private PKCE verifier was missing."
fi
if [ "$RECEIVED_STATE" != "$EXPECTED_STATE" ]; then
    page_error "OAuth state did not match."
fi
callback_log "OAuth state check passed; exchanging authorization code for refresh token."

TOKEN_ERROR="$AUTH_STATE.curl-error"
TOKEN_RC=0
if TOKEN_JSON="$(curl -fsS --connect-timeout 15 --max-time 60 \
    -X POST "https://api.dropbox.com/oauth2/token" \
    --data-urlencode "code=$CODE" \
    --data-urlencode "grant_type=authorization_code" \
    --data-urlencode "redirect_uri=$REDIRECT_URI" \
    --data-urlencode "code_verifier=$VERIFIER" \
    --data-urlencode "client_id=$APP_KEY" 2>"$TOKEN_ERROR")"; then
    TOKEN_RC=0
else
    TOKEN_RC=$?
    TOKEN_JSON=""
fi
if [ -s "$TOKEN_ERROR" ]; then
    callback_log "Token endpoint wrote curl diagnostics; contents omitted to protect authorization data."
fi
rm -f "$TOKEN_ERROR"

REFRESH_TOKEN="$(printf '%s' "$TOKEN_JSON" | sed -n 's/.*"refresh_token"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p')"
if [ -z "$REFRESH_TOKEN" ]; then
    callback_log "Token exchange failed; curl_exit=$TOKEN_RC refresh_token_present=no. Response body omitted."
    page_error "Token exchange did not return a refresh token."
fi
callback_log "Token exchange succeeded; refresh token received (value omitted)."

DESTINATION="/Kindle tests"
if [ -s "$CONF" ]; then
    OLD_DESTINATION="$(sed -n '3p' "$CONF" 2>/dev/null || true)"
    case "$OLD_DESTINATION" in /*) DESTINATION="$OLD_DESTINATION" ;; esac
fi

TEMP_CONF="$CONF.tmp.$$"
if ! {
    printf '%s\n' "$APP_KEY"
    printf '%s\n' "$REFRESH_TOKEN"
    printf '%s\n' "$DESTINATION"
} > "$TEMP_CONF"; then
    rm -f "$TEMP_CONF"
    page_error "Could not write the private Dropbox configuration."
fi
if ! chmod 600 "$TEMP_CONF"; then
    rm -f "$TEMP_CONF"
    page_error "Could not secure the private Dropbox configuration."
fi
if ! mv -f "$TEMP_CONF" "$CONF"; then
    rm -f "$TEMP_CONF"
    page_error "Could not install the private Dropbox configuration."
fi

callback_log "Dropbox configuration saved at the private path; token value omitted."
if ! printf '%s\n' "complete" > "$AUTH_RESULT"; then
    page_error "Could not notify the setup helper that authorization completed."
fi
callback_log "Setup helper notified that authorization completed."
printf '%s\n' '<!doctype html><html><head><meta charset="utf-8"><title>Dropbox connected</title></head><body><h2>Dropbox connected successfully</h2><p>Your authorization is saved privately on this Kindle. You can close this browser page.</p></body></html>'
exit 0
CGI

sed \
    -e "s|__APP_KEY__|$APP_KEY|g" \
    -e "s|__REDIRECT_URI__|$REDIRECT_URI|g" \
    -e "s|__CONF__|$CONF|g" \
    -e "s|__AUTH_STATE__|$AUTH_STATE|g" \
    -e "s|__AUTH_RESULT__|$AUTH_RESULT|g" \
    -e "s|__LOG_FILE__|$LOG|g" \
    "$WEBROOT/cgi-bin/callback.cgi" > "$WEBROOT/cgi-bin/callback.cgi.tmp" || say_error "Could not prepare the OAuth callback handler."
mv -f "$WEBROOT/cgi-bin/callback.cgi.tmp" "$WEBROOT/cgi-bin/callback.cgi" || say_error "Could not install the OAuth callback handler."
chmod 700 "$WEBROOT/cgi-bin/callback.cgi" || say_error "Could not set callback permissions."
log "OAuth callback handler prepared; it logs callback stages but never token/code values."

log "Starting local HTTP server on 127.0.0.1:$PORT."
busybox httpd -f -p "127.0.0.1:$PORT" -h "$WEBROOT" > "$HTTPD_LOG" 2>&1 &
SERVER_PID="$!"
sleep 1
if ! kill -0 "$SERVER_PID" >/dev/null 2>&1; then
    log "ERROR: local HTTP server process did not stay running; pid=$SERVER_PID"
    if [ -s "$HTTPD_LOG" ]; then
        while IFS= read -r LINE; do log "HTTPD: $LINE"; done < "$HTTPD_LOG"
    fi
    say_error "Could not start the local Dropbox authorization page."
fi
log "Local HTTP server process is alive; pid=$SERVER_PID."
if curl -fsS --connect-timeout 3 "$BOOKMARK_URL" -o /dev/null 2>"$CURL_ERROR"; then
    log "Local HTTP page check succeeded for $BOOKMARK_URL."
else
    CURL_RC=$?
    log "ERROR: local HTTP page check failed; curl_exit=$CURL_RC."
    if [ -s "$CURL_ERROR" ]; then
        while IFS= read -r LINE; do log "LOCAL HTTP CHECK: $LINE"; done < "$CURL_ERROR"
    fi
    say_error "Could not start the local Dropbox authorization page."
fi

log "Checking whether the Kindle Browser LIPC service is registered."
BROWSER_SERVICE_SEEN="unknown"
if command -v lipc-probe >/dev/null 2>&1; then
    if lipc-probe -a -v > "$PROBE_TMP" 2>&1; then
        if grep -Fq "$LIPC_SERVICE" "$PROBE_TMP"; then
            BROWSER_SERVICE_SEEN="yes"
            log "LIPC probe: browser service is registered."
        else
            BROWSER_SERVICE_SEEN="no"
            log "WARNING: LIPC probe did not list $LIPC_SERVICE."
        fi
        for PROPERTY in insertBookmark isBookmarkPresent getAllSettings getLastOpenPage; do
            if grep -Fq "$PROPERTY" "$PROBE_TMP"; then
                log "LIPC probe: property listed: $PROPERTY."
            else
                log "LIPC probe: property not listed: $PROPERTY."
            fi
        done
    else
        PROBE_RC=$?
        log "WARNING: lipc-probe failed; exit=$PROBE_RC."
        if [ -s "$PROBE_TMP" ]; then
            while IFS= read -r LINE; do log "LIPC PROBE: $LINE"; done < "$PROBE_TMP"
        fi
    fi
else
    log "WARNING: cannot inspect LIPC service registry because lipc-probe is missing."
fi
rm -f "$PROBE_TMP"

if command -v lipc-get-prop >/dev/null 2>&1; then
    if lipc-get-prop "$LIPC_SERVICE" getAllSettings > "$LIPC_READ_TMP" 2>&1; then
        log "LIPC read test: getAllSettings succeeded (settings value omitted)."
    else
        READ_RC=$?
        log "LIPC read test: getAllSettings failed; exit=$READ_RC."
        if [ -s "$LIPC_READ_TMP" ]; then
            while IFS= read -r LINE; do log "LIPC read diagnostic: $LINE"; done < "$LIPC_READ_TMP"
        fi
    fi
    rm -f "$LIPC_READ_TMP"
fi

if [ "$BROWSER_SERVICE_SEEN" = "no" ]; then
    log "IMPORTANT: Browser service was not visible before insertBookmark; the request may not be handled while Browser is closed."
fi
screen_message "Adding Dropbox bookmark..." "Diagnostics: Documents/Dropbox-Setup.log"

BOOKMARK_JSON="{\"title\":\"$BOOKMARK_TITLE\",\"url\":\"$BOOKMARK_URL\"}"
log "Calling insertBookmark with title and URL JSON (no OAuth values included)."
if LIPC_OUTPUT="$(lipc-set-prop "$LIPC_SERVICE" insertBookmark "$BOOKMARK_JSON" 2>&1)"; then
    LIPC_RC=0
else
    LIPC_RC=$?
fi
log "LIPC insertBookmark command exit=$LIPC_RC."
if [ -n "$LIPC_OUTPUT" ]; then
    while IFS= read -r LINE; do log "LIPC insertBookmark output: $LINE"; done <<EOF_LIPC_OUTPUT
$LIPC_OUTPUT
EOF_LIPC_OUTPUT
fi
if [ "$LIPC_RC" -ne 0 ]; then
    say_error "Kindle Browser LIPC bookmark call failed; see Dropbox-Setup.log."
fi

log "LIPC command returned success. This confirms the command call only; it does not independently confirm that the bookmark appeared in the Browser UI."
if command -v lipc-probe >/dev/null 2>&1; then
    if lipc-probe -a -v > "$PROBE_TMP" 2>&1; then
        if grep -Fq "$LIPC_SERVICE" "$PROBE_TMP"; then
            log "Post-call LIPC probe: browser service remains registered."
        else
            log "WARNING: post-call LIPC probe did not list the browser service."
        fi
    else
        POST_PROBE_RC=$?
        log "WARNING: post-call LIPC probe failed; exit=$POST_PROBE_RC."
    fi
    rm -f "$PROBE_TMP"
fi

screen_message "Dropbox bookmark request sent" "See Dropbox-Setup.log if missing"
printf '%s\n' "Bookmark request sent to Kindle Browser: $BOOKMARK_TITLE ($BOOKMARK_URL)"
printf '%s\n' "The helper cannot confirm that the bookmark appeared in the Browser UI."
printf '%s\n' "Diagnostics are saved at $LOG."
printf '%s\n' "Open Web Browser > Bookmarks and look for '$BOOKMARK_TITLE'."
printf '%s\n' "Setup will wait up to 10 minutes for Dropbox authorization."

log "Waiting up to 600 seconds for the OAuth callback."
WAITED=0
while [ ! -s "$AUTH_RESULT" ] && [ "$WAITED" -lt 600 ]; do
    sleep 1
    WAITED=$((WAITED + 1))
    if [ $((WAITED % 60)) -eq 0 ]; then
        log "Still waiting for OAuth callback; elapsed_seconds=$WAITED."
        if command -v eips >/dev/null 2>&1; then
            REMAINING=$((600 - WAITED))
            eips 2 7 "Waiting for Dropbox: ${REMAINING}s left" >/dev/null 2>&1 || true
        fi
    fi
done

RESULT="$(cat "$AUTH_RESULT" 2>/dev/null || true)"
if [ "$RESULT" = "complete" ]; then
    log "OAuth callback completed successfully."
    screen_message "Dropbox connected successfully" "Authorization saved privately"
    printf '%s\n' "Dropbox connected. Private authorization saved in Documents/.royalroadtools."
    exit 0
fi
if [ "$RESULT" = "failed" ]; then
    say_error "Dropbox authorization failed; see Documents/Dropbox-Setup.log."
fi

log "OAuth callback timed out after 600 seconds."
say_error "Authorization was not completed within 10 minutes. See Documents/Dropbox-Setup.log and run Dropbox-Setup.sh again."
