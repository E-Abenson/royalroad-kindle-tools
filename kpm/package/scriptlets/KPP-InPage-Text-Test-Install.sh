#!/bin/sh
# Name: KPP In-Page Text Test Installer
# Installs one bookmarklet that reads text already rendered in the open KPP tab.
# The bookmarklet performs no network requests and does not access cookies.
set -eu
umask 077

DOCS="/mnt/us/documents"
INTERNAL="$DOCS/.royalroadtools"
DB="/var/local/KPPBrowser.db"
TITLE="RR In-Page Text Test"
MARKER="RR_INPAGE_TEXT_TEST_V1"
TMP_URL="$INTERNAL/.rr-inpage-test-url.$$"
BACKUP="$INTERNAL/KPPBrowser.db.before-inpage-test"
BACKUP_TMP="$BACKUP.tmp.$$"

say() { printf '%s\n' "$*"; }
fail() { say "IN-PAGE TEST BOOKMARK NOT INSTALLED: $*"; exit 1; }
cleanup() { rm -f "$TMP_URL" "$BACKUP_TMP"; }
trap cleanup 0 HUP INT TERM

mkdir -p "$INTERNAL" || fail "Could not prepare the private tools folder."
[ -f "$DB" ] || fail "KPP browser database not found. Open the built-in browser once, then run this installer again."
command -v sqlite3 >/dev/null 2>&1 || fail "sqlite3 is unavailable."
command -v od >/dev/null 2>&1 || fail "od is unavailable."
command -v tr >/dev/null 2>&1 || fail "tr is unavailable."

cat > "$TMP_URL" <<'RR_BOOKMARKLET'
javascript:/*RR_INPAGE_TEXT_TEST_V1*/(function(){try{var old=document.getElementById("rr-inpage-test-panel");if(old&&old.parentNode)old.parentNode.removeChild(old);var selectors=["div.chapter-inner.chapter-content",".chapter-inner.chapter-content",".chapter-content","#chapter-content",".chapter-body",".chapter-inner"];var node=null,source="none";for(var i=0;i<selectors.length;i++){try{node=document.querySelector(selectors[i]);if(node){source=selectors[i];break;}}catch(ignore){}}function getText(el){return el?String(el.innerText||el.textContent||"").replace(/\r\n?/g,"\n").replace(/[ \t]+\n/g,"\n").trim():"";}var chapter=getText(node),body=getText(document.body),all=chapter||body;var challenge=/cloudflare|challenge-platform|turnstile|verify you are human|just a moment|checking your browser|attention required/i.test((document.title||"")+"\n"+body.slice(0,6000));var status=challenge?"CHALLENGE PAGE DETECTED IN THE OPEN TAB":(node&&chapter.length>100?"CHAPTER ELEMENT FOUND":(body.length>100?"PAGE TEXT FOUND; CHAPTER ELEMENT NOT MATCHED":"NO READABLE PAGE TEXT"));var panel=document.createElement("div");panel.id="rr-inpage-test-panel";panel.style.cssText="position:fixed;z-index:2147483647;left:5px;right:5px;top:8px;max-height:92vh;overflow:auto;background:#fff;color:#000;border:3px solid #222;padding:10px;font:14px sans-serif;white-space:pre-wrap;box-sizing:border-box;";var heading=document.createElement("div");heading.style.cssText="font-weight:bold;font-size:16px;margin-bottom:8px;";heading.textContent="RR IN-PAGE TEXT TEST V1";panel.appendChild(heading);var details=document.createElement("div");details.textContent=status+"\nPage title: "+(document.title||"(none)")+"\nHost: "+(location.hostname||"(none)")+"\nMatched selector: "+source+"\nChapter-element characters: "+chapter.length+"\nWhole-page characters: "+body.length+"\nNetwork requests sent: NONE\nCookies accessed: NO\n\nTEXT PREVIEW (first 800 characters):\n\n"+(all?all.slice(0,800):"(empty)");panel.appendChild(details);var close=document.createElement("button");close.type="button";close.textContent="Close test report";close.style.cssText="font-size:16px;padding:8px;margin-top:10px;";close.onclick=function(){if(panel.parentNode)panel.parentNode.removeChild(panel);};panel.appendChild(close);document.body.appendChild(panel);}catch(e){alert("RR IN-PAGE TEST ERROR: "+String(e));}})();
RR_BOOKMARKLET

JS_URL="$(cat "$TMP_URL")"
case "$JS_URL" in
  javascript:/*"$MARKER"*) ;;
  *) fail "The diagnostic bookmarklet source failed validation." ;;
esac
URL_HEX="$(printf '%s' "$JS_URL" | od -An -tx1 | tr -d ' \n')"
[ -n "$URL_HEX" ] || fail "Could not encode the bookmarklet for SQLite."

TABLE_COUNT="$(sqlite3 -cmd '.timeout 5000' "$DB" "SELECT COUNT(*) FROM sqlite_master WHERE type='table' AND name='bookmark';" 2>/dev/null)"
[ "$TABLE_COUNT" = "1" ] || fail "The KPP bookmark table was not found."

# Preserve one private, restorable database snapshot before the first edit.
if [ ! -s "$BACKUP" ]; then
  rm -f "$BACKUP_TMP"
  if ! sqlite3 -cmd '.timeout 5000' "$DB" ".backup '$BACKUP_TMP'" >/dev/null 2>&1 || [ ! -s "$BACKUP_TMP" ]; then
    fail "Could not create the private browser-database backup; no bookmark was changed."
  fi
  mv -f "$BACKUP_TMP" "$BACKUP" || fail "Could not save the private browser-database backup."
  chmod 600 "$BACKUP" 2>/dev/null || true
fi

# Avoid overwriting an unrelated user bookmark with the same display title.
FOREIGN_COUNT="$(sqlite3 -cmd '.timeout 5000' "$DB" "SELECT COUNT(*) FROM bookmark WHERE title='$TITLE' AND instr(url,'$MARKER')=0;" 2>/dev/null)"
case "$FOREIGN_COUNT" in
  ''|*[!0-9]*) fail "Could not check for an existing bookmark title." ;;
  0) ;;
  *) TITLE="RR In-Page Text Test (KPM)" ;;
esac

if ! sqlite3 -cmd '.timeout 5000' "$DB" "BEGIN IMMEDIATE; DELETE FROM bookmark WHERE instr(url,'$MARKER')>0; DELETE FROM bookmark WHERE title='RR Chapter Session Test' AND url LIKE 'javascript:%'; DELETE FROM bookmark WHERE title='Royal Road Session Test' AND url LIKE 'javascript:%'; INSERT INTO bookmark(title,url) VALUES('$TITLE',CAST(X'$URL_HEX' AS TEXT)); COMMIT;" >/dev/null 2>&1; then
  fail "KPP did not accept the bookmark update. The private database backup was retained."
fi
VERIFY="$(sqlite3 -cmd '.timeout 5000' "$DB" "SELECT COUNT(*) FROM bookmark WHERE instr(url,'$MARKER')>0;" 2>/dev/null)"
[ "$VERIFY" = "1" ] || fail "The bookmark could not be verified. The private database backup was retained."

say "SUCCESS — '$TITLE' is installed in the Kindle browser."
say "Open the Royal Road chapter in KPP, then tap that bookmark."
say "It reads only the page already displayed in that tab; it does not reload the page or send a request."
say "A short text preview and character counts will appear on screen."
