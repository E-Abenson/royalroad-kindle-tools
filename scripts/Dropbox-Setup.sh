#!/bin/sh
# Dropbox setup — create the Kindle browser bookmark and authorize Dropbox with OAuth PKCE.
# The public App Key is built in. No shell prompt, App Secret, or token copy is needed.
set -eu

APP_KEY="qvov9nlzw9d19u9"
REDIRECT_URI="http://localhost:18981/cgi-bin/callback.cgi"
REDIRECT_ENCODED="http%3A%2F%2Flocalhost%3A18981%2Fcgi-bin%2Fcallback.cgi"
INTERNAL="/mnt/us/documents/.royalroadtools"
CONF="$INTERNAL/dropbox-uploader.conf"
AUTH_STATE="$INTERNAL/.dropbox-oauth-state"
AUTH_RESULT="$INTERNAL/.dropbox-oauth-result"
WEBROOT="$INTERNAL/.dropbox-oauth-web"
DB="/var/local/KPPBrowser.db"
BOOKMARK_TITLE="Dropbox Test Uploader Setup"
BOOKMARK_URL="http://localhost:18981/"
PORT="18981"
SERVER_PID=""

say_error() {
    if command -v eips >/dev/null 2>&1; then
        eips 2 3 "Dropbox setup failed"
        eips 2 5 "$1"
    fi
    printf '%s\n' "Dropbox setup failed: $1" >&2
    exit 1
}

cleanup() {
    if [ -n "$SERVER_PID" ]; then
        kill "$SERVER_PID" 2>/dev/null || true
        wait "$SERVER_PID" 2>/dev/null || true
    fi
    rm -f "$AUTH_STATE" "$AUTH_RESULT"
    rm -rf "$WEBROOT"
}
trap cleanup EXIT HUP INT TERM

for CMD in curl openssl busybox sqlite3; do
    command -v "$CMD" >/dev/null 2>&1 || say_error "Required Kindle command missing: $CMD"
done

[ -f "$DB" ] || say_error "Kindle browser bookmark database was not found."
mkdir -p "$INTERNAL"
chmod 700 "$INTERNAL"

STATE="$(openssl rand -hex 16)" || say_error "Could not generate authorization state."
VERIFIER="$(openssl rand -hex 32)" || say_error "Could not generate PKCE verifier."
CHALLENGE="$(printf '%s' "$VERIFIER" | openssl dgst -sha256 -binary | openssl base64 | tr '+/' '-_' | tr -d '=\r\n')"
[ -n "$CHALLENGE" ] || say_error "Could not generate PKCE challenge."
printf '%s\n%s\n' "$STATE" "$VERIFIER" > "$AUTH_STATE"
chmod 600 "$AUTH_STATE"

AUTH_URL="https://www.dropbox.com/oauth2/authorize?client_id=$APP_KEY&response_type=code&redirect_uri=$REDIRECT_ENCODED&token_access_type=offline&code_challenge=$CHALLENGE&code_challenge_method=S256&scope=files.content.write&state=$STATE"

rm -rf "$WEBROOT"
mkdir -p "$WEBROOT/cgi-bin"
chmod 700 "$WEBROOT" "$WEBROOT/cgi-bin"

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

cat > "$WEBROOT/cgi-bin/callback.cgi" <<'CGI'
#!/bin/sh
printf 'Content-Type: text/html; charset=utf-8\r\n\r\n'

APP_KEY="__APP_KEY__"
REDIRECT_URI="__REDIRECT_URI__"
CONF="__CONF__"
AUTH_STATE="__AUTH_STATE__"
AUTH_RESULT="__AUTH_RESULT__"

page_error() {
    printf '%s\n' '<!doctype html><html><head><meta charset="utf-8"><title>Dropbox setup</title></head><body><h2>Dropbox was not connected</h2><p>Authorization could not be completed. Close this page and run Dropbox-Setup.sh again.</p></body></html>'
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

if [ -n "$OAUTH_ERROR" ] || [ -z "$CODE" ] || [ -z "$VERIFIER" ] || [ "$RECEIVED_STATE" != "$EXPECTED_STATE" ]; then
    page_error
fi

TOKEN_JSON="$(curl -fsS --connect-timeout 15 --max-time 60 \
    -X POST "https://api.dropbox.com/oauth2/token" \
    --data-urlencode "code=$CODE" \
    --data-urlencode "grant_type=authorization_code" \
    --data-urlencode "redirect_uri=$REDIRECT_URI" \
    --data-urlencode "code_verifier=$VERIFIER" \
    --data-urlencode "client_id=$APP_KEY" 2>/dev/null || true)"

REFRESH_TOKEN="$(printf '%s' "$TOKEN_JSON" | sed -n 's/.*"refresh_token"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p')"
[ -n "$REFRESH_TOKEN" ] || page_error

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
    page_error
fi
chmod 600 "$TEMP_CONF"
if ! mv -f "$TEMP_CONF" "$CONF"; then
    rm -f "$TEMP_CONF"
    page_error
fi

printf '%s\n' "complete" > "$AUTH_RESULT"
printf '%s\n' '<!doctype html><html><head><meta charset="utf-8"><title>Dropbox connected</title></head><body><h2>Dropbox connected successfully</h2><p>Your authorization is saved privately on this Kindle. You can close this browser page.</p></body></html>'
exit 0
CGI

sed \
    -e "s|__APP_KEY__|$APP_KEY|g" \
    -e "s|__REDIRECT_URI__|$REDIRECT_URI|g" \
    -e "s|__CONF__|$CONF|g" \
    -e "s|__AUTH_STATE__|$AUTH_STATE|g" \
    -e "s|__AUTH_RESULT__|$AUTH_RESULT|g" \
    "$WEBROOT/cgi-bin/callback.cgi" > "$WEBROOT/cgi-bin/callback.cgi.tmp"
mv -f "$WEBROOT/cgi-bin/callback.cgi.tmp" "$WEBROOT/cgi-bin/callback.cgi"
chmod 700 "$WEBROOT/cgi-bin/callback.cgi"
chmod 600 "$WEBROOT/index.html"

busybox httpd -f -p "127.0.0.1:$PORT" -h "$WEBROOT" >/dev/null 2>&1 &
SERVER_PID="$!"
sleep 1
if ! curl -fsS --connect-timeout 3 "$BOOKMARK_URL" >/dev/null 2>&1; then
    say_error "Could not start the local Dropbox authorization page."
fi

# Discover the bookmark table and its actual title/URL columns instead of
# assuming one particular KPPBrowser.db schema.
TABLE_LIST="$(sqlite3 "$DB" "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' ORDER BY CASE WHEN lower(name) LIKE '%bookmark%' THEN 0 ELSE 1 END;" 2>/dev/null || true)"
BOOKMARK_TABLE=""
BOOKMARK_TITLE_COL=""
BOOKMARK_URL_COL=""
BOOKMARK_COL_INFO=""
for TABLE in $TABLE_LIST; do
    case "$TABLE" in ""|*[!A-Za-z0-9_]*) continue ;; esac
    COL_INFO="$(sqlite3 -separator '|' "$DB" "PRAGMA table_info(\"$TABLE\");" 2>/dev/null || true)"
    TITLE_COL="$(printf '%s\n' "$COL_INFO" | awk -F'|' 'tolower($2) == "title" || tolower($2) == "name" { print $2; exit }')"
    URL_COL="$(printf '%s\n' "$COL_INFO" | awk -F'|' 'tolower($2) == "url" || tolower($2) == "uri" || tolower($2) == "href" { print $2; exit }')"
    if [ -n "$TITLE_COL" ] && [ -n "$URL_COL" ]; then
        case "$TITLE_COL:$URL_COL" in *[!A-Za-z0-9_:]*) continue ;; esac
        BOOKMARK_TABLE="$TABLE"
        BOOKMARK_TITLE_COL="$TITLE_COL"
        BOOKMARK_URL_COL="$URL_COL"
        BOOKMARK_COL_INFO="$COL_INFO"
        break
    fi
done
[ -n "$BOOKMARK_TABLE" ] || say_error "Could not identify a bookmark table with title and URL columns in KPPBrowser.db."

BOOKMARK_COUNT="$(sqlite3 "$DB" "SELECT COUNT(*) FROM \"$BOOKMARK_TABLE\" WHERE \"$BOOKMARK_URL_COL\"='$BOOKMARK_URL';" 2>/dev/null || true)"
case "$BOOKMARK_COUNT" in ''|*[!0-9]*) say_error "Could not read the browser bookmark table." ;; esac

if [ "$BOOKMARK_COUNT" -eq 0 ]; then
    BACKUP="$INTERNAL/.KPPBrowser-before-dropbox-bookmark-$.db"
    if ! sqlite3 "$DB" ".backup '$BACKUP'" >/dev/null 2>&1; then
        say_error "Could not safely back up the Kindle browser bookmarks."
    fi

    INSERT_COLUMNS="\"$BOOKMARK_TITLE_COL\",\"$BOOKMARK_URL_COL\""
    INSERT_VALUES="'$BOOKMARK_TITLE','$BOOKMARK_URL'"
    # Supply harmless defaults for any additional mandatory columns found in
    # this firmware's schema; primary keys and columns with defaults are left
    # to SQLite.
    while IFS='|' read -r CID COL_NAME COL_TYPE NOT_NULL DEFAULT_VALUE PRIMARY_KEY; do
        case "$COL_NAME" in ""|"$BOOKMARK_TITLE_COL"|"$BOOKMARK_URL_COL"|*[!A-Za-z0-9_]*) continue ;; esac
        if [ "$NOT_NULL" = "1" ] && [ -z "$DEFAULT_VALUE" ] && [ "$PRIMARY_KEY" = "0" ]; then
            TYPE_UPPER="$(printf '%s' "$COL_TYPE" | tr '[:lower:]' '[:upper:]')"
            case "$TYPE_UPPER" in
                *INT*|*REAL*|*NUM*|*BOOL*) DEFAULT_SQL="0" ;;
                *BLOB*) DEFAULT_SQL="X''" ;;
                *) DEFAULT_SQL="''" ;;
            esac
            INSERT_COLUMNS="$INSERT_COLUMNS,\"$COL_NAME\""
            INSERT_VALUES="$INSERT_VALUES,$DEFAULT_SQL"
        fi
    done <<EOF_COLUMNS
$BOOKMARK_COL_INFO
EOF_COLUMNS

    INSERT_SQL="BEGIN IMMEDIATE; INSERT INTO \"$BOOKMARK_TABLE\" ($INSERT_COLUMNS) SELECT $INSERT_VALUES WHERE NOT EXISTS (SELECT 1 FROM \"$BOOKMARK_TABLE\" WHERE \"$BOOKMARK_URL_COL\"='$BOOKMARK_URL'); COMMIT;"
    SQL_ERROR="$(sqlite3 "$DB" "$INSERT_SQL" 2>&1)" || {
        rm -f "$BACKUP"
        say_error "The browser rejected the bookmark insert: $SQL_ERROR"
    }
    BOOKMARK_COUNT="$(sqlite3 "$DB" "SELECT COUNT(*) FROM \"$BOOKMARK_TABLE\" WHERE \"$BOOKMARK_URL_COL\"='$BOOKMARK_URL';" 2>/dev/null || true)"
    case "$BOOKMARK_COUNT" in ''|*[!0-9]*) rm -f "$BACKUP"; say_error "Could not verify the Dropbox setup bookmark." ;; esac
    if [ "$BOOKMARK_COUNT" -lt 1 ]; then
        rm -f "$BACKUP"
        say_error "The bookmark row was not present after insertion."
    fi
    rm -f "$BACKUP"
fi

if command -v eips >/dev/null 2>&1; then
    eips 2 3 "Dropbox setup bookmark added."
    eips 2 5 "Open Web Browser > Bookmarks"
    eips 2 7 "Tap: Dropbox Test Uploader Setup"
fi
printf '%s\n' "Bookmark added: $BOOKMARK_TITLE ($BOOKMARK_URL)"
printf '%s\n' "Open the Kindle Web Browser, choose Bookmarks, and tap '$BOOKMARK_TITLE'."
printf '%s\n' "This setup will wait up to 10 minutes for you to authorize Dropbox."

WAITED=0
while [ ! -s "$AUTH_RESULT" ] && [ "$WAITED" -lt 600 ]; do
    sleep 1
    WAITED=$((WAITED + 1))
    if [ $((WAITED % 60)) -eq 0 ] && command -v eips >/dev/null 2>&1; then
        REMAINING=$((600 - WAITED))
        eips 2 7 "Waiting for Dropbox authorization: ${REMAINING}s left"
    fi
done

RESULT="$(cat "$AUTH_RESULT" 2>/dev/null || true)"
if [ "$RESULT" = "complete" ]; then
    if command -v eips >/dev/null 2>&1; then
        eips 2 3 "Dropbox connected successfully."
        eips 2 5 "Authorization saved on Kindle."
    fi
    printf '%s\n' "Dropbox connected. Private authorization saved in Documents/.royalroadtools."
    exit 0
fi

say_error "Authorization was not completed within 10 minutes. Run Dropbox-Setup.sh again to restart the local page."
