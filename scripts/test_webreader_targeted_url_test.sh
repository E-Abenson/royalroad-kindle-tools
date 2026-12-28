#!/bin/sh
set -eu
SCRIPT="kpm/package/scriptlets/RR-WebReader-Targeted-URL-Test.sh"
test -s "$SCRIPT"
sh -n "$SCRIPT"
grep -Fq 'verify_and_read com.lab126.appmgrd activeView' "$SCRIPT"
grep -Fq 'verify_and_read com.lab126.appmgrd peekHistoryView' "$SCRIPT"
grep -Fq 'verify_and_read com.lab126.kppbrowser getLastOpenPage' "$SCRIPT"
grep -Fq '$1=="r" && $2=="Str" && $3==target' "$SCRIPT"
grep -Fq 'lipc-get-prop "$SERVICE" "$PROPERTY"' "$SCRIPT"
grep -Fq 'sleep 30' "$SCRIPT"
grep -Fq 'RR-WebReader-Targeted-URL-Test-' "$SCRIPT"
grep -Fq 'dropbox-auto-upload.sh' "$SCRIPT"
if grep -Eiq 'lipc-set-prop|lipc-probe[[:space:]]+-v|lipc-probe[[:space:]]+-a|initctl[[:space:]]+(start|stop|restart)|killall|pkill|/proc/.*/(mem|environ|cmdline)|KPPBrowser[.]db|cookies' "$SCRIPT"; then
  echo "Targeted URL test contains a prohibited command or data source."
  exit 1
fi
echo "Targeted URL test is syntactically valid and limited to three verified read-only string properties."
