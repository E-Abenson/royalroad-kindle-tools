#!/bin/sh
# Dropbox configuration importer v1.1.0.
# Dropbox sign-in and token creation are performed by the Windows PC helper.
set -eu

DOCS="/mnt/us/documents"
INTERNAL="$DOCS/.royalroadtools"
HELPER_DIR="/mnt/us/.royalroadtools/dropbox-uploader"
CONF="$INTERNAL/dropbox-uploader.conf"
EXPECTED_APP_KEY="qvov9nlzw9d19u9"
LOG="$HELPER_DIR/dropbox-setup.log"
SOURCE=""
TEMP_CONF=""

umask 077
[ ! -L "/mnt/us/.royalroadtools" ] && [ ! -L "$HELPER_DIR" ] || {
    printf '%s\n' "Dropbox setup failed: refusing to use a symbolic-link helper directory."
    exit 1
}
mkdir -p "$DOCS" "$INTERNAL" "$HELPER_DIR" || {
    printf '%s\n' "Dropbox setup failed: cannot access private Kindle storage."
    exit 1
}
chmod 700 "$INTERNAL" "$HELPER_DIR" 2>/dev/null || true
: > "$LOG" || {
    printf '%s\n' "Dropbox setup failed: cannot create its private setup log."
    exit 1
}
chmod 600 "$LOG" 2>/dev/null || true

log() {
    printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || printf 'time-unknown')" "$*" >> "$LOG" 2>/dev/null || true
}

screen_message() {
    if command -v eips >/dev/null 2>&1; then
        eips 2 3 "$1" >/dev/null 2>&1 || true
        eips 2 5 "$2" >/dev/null 2>&1 || true
    fi
}

fail() {
    log "ERROR: $1"
    screen_message "Dropbox setup failed" "See private setup log"
    printf '%s\n' "Dropbox setup failed: $1" >&2
    exit 1
}

validate_config() {
    CONFIG_FILE="$1"
    APP_KEY="$(sed -n '1p' "$CONFIG_FILE" 2>/dev/null | tr -d '\r')"
    REFRESH_TOKEN="$(sed -n '2p' "$CONFIG_FILE" 2>/dev/null | tr -d '\r')"
    DESTINATION="$(sed -n '3p' "$CONFIG_FILE" 2>/dev/null | tr -d '\r')"

    [ "$APP_KEY" = "$EXPECTED_APP_KEY" ] || return 1
    REFRESH_LENGTH="$(printf '%s' "$REFRESH_TOKEN" | wc -c | tr -d '[:space:]')"
    [ "$REFRESH_LENGTH" -ge 20 ] || return 1
    case "$REFRESH_TOKEN" in
        *[[:space:]]*|'') return 1 ;;
    esac
    case "$DESTINATION" in
        /*) ;;
        *) DESTINATION="/Kindle tests" ;;
    esac
    return 0
}

log "Dropbox PC-authorization config import started; helper_version=1.1.0"
log "The Kindle does not perform Dropbox login, OAuth, or local web-server work."

mkdir -p "$INTERNAL" || fail "Could not create the private settings folder."
chmod 700 "$INTERNAL" "$HELPER_DIR" 2>/dev/null || true

# Kindle Browser downloads can land in Documents or a Downloads subfolder.
for CANDIDATE in \
    "$DOCS/dropbox-uploader.txt" \
    "$DOCS/Downloads/dropbox-uploader.txt" \
    "/mnt/us/downloads/dropbox-uploader.txt" \
    "/mnt/us/Downloads/dropbox-uploader.txt" \
    "$DOCS/dropbox-uploader.conf" \
    "$DOCS/Downloads/dropbox-uploader.conf" \
    "/mnt/us/downloads/dropbox-uploader.conf" \
    "/mnt/us/Downloads/dropbox-uploader.conf"; do
    if [ -s "$CANDIDATE" ]; then
        SOURCE="$CANDIDATE"
        break
    fi
done

if [ -z "$SOURCE" ]; then
    if [ -s "$CONF" ]; then
        validate_config "$CONF" || fail "The existing private Dropbox configuration is invalid. Create a fresh one with Dropbox-PC-Authorize.cmd on your Windows PC."
        log "A valid private Dropbox configuration already exists; no import was needed."
        screen_message "Dropbox is configured" "No Kindle sign-in required"
        printf '%s\n' "Dropbox is already configured. No sign-in is needed on the Kindle."
        printf '%s\n' "Private configuration: Documents/.royalroadtools/dropbox-uploader.conf"
        exit 0
    fi
    fail "No dropbox-uploader.txt was found. Run Dropbox-PC-Authorize.cmd on your Windows PC, download the text file to Kindle Documents, then run /mnt/us/.royalroadtools/dropbox-uploader/Dropbox-Setup.sh again."
fi

log "Found the PC-generated configuration file at $SOURCE."
validate_config "$SOURCE" || fail "The downloaded configuration file is invalid or belongs to a different Dropbox app."

TEMP_CONF="$CONF.tmp.$$"
trap 'if [ -n "$TEMP_CONF" ]; then rm -f "$TEMP_CONF"; fi' EXIT HUP INT TERM

{
    printf '%s\n' "$APP_KEY"
    printf '%s\n' "$REFRESH_TOKEN"
    printf '%s\n' "$DESTINATION"
} > "$TEMP_CONF" || fail "Could not write the private configuration file."

chmod 600 "$TEMP_CONF" || fail "Could not secure the private configuration file."
mv -f "$TEMP_CONF" "$CONF" || fail "Could not install the private configuration file."
TEMP_CONF=""

# Remove the downloaded copy from the visible Documents area after the private
# copy has been installed successfully.
rm -f "$SOURCE" || log "WARNING: could not remove the downloaded configuration copy."

log "PC-generated Dropbox configuration imported and secured; token value omitted."
screen_message "Dropbox configured" "Ready for file uploads"
printf '%s\n' "Dropbox configuration imported successfully."
printf '%s\n' "The refresh token is stored privately in Documents/.royalroadtools/."
printf '%s\n' "Dropbox is ready for automatic KPP report uploads and manual KOReader uploads. No Dropbox login is needed on the Kindle."
exit 0
