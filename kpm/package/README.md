# Royal Road Kindle Tools — KPM package

This package installs the active KPP investigation launchers, KPM-Update-All, a private version-report helper, the KPM-managed ScreenLockPin plugin, and the separate manual Dropbox KOReader file-browser plugin. Cleanup is built into KPM-Update-All; no separate cleanup scriptlet or state file is installed.

## Installed launchers

- **KPP-Native-Bridge-Export** — manual native-binary export.
- **KPP-JavaScript-Bundle-Export** — manual Hermes bundle copy for offline inspection.
- **KPP-WebKit-Process-Check** — read-only check of active processes and WebKit mappings.
- **Inspect-USB-Screen** — read-only stock USB-connection display inspection.
- **KPM-Update-All** — repository refresh, package upgrade, cleanup, and version report.

There is currently **no working KPP page-text reader** in this package. The same-tab test was implemented as a JavaScript bookmarklet, but tapping JavaScript bookmarks in this Kindle browser does not execute them. The bookmarklet installer has therefore been removed. The previous offscreen WebKit experiment is retired too because it used a separate browser session and did not share the signed-in KPP session.

The native and Hermes investigations have not found a supported read-only interface for the active page's DOM, HTML, or text. KPP's `getLastOpenPage` returns history metadata. Its `invokeAction` property routes through a `ChromeInvoke` action-dispatch path, but its accepted payload and any page-reading capability remain unverified. No guessed action payloads are sent.

## Next test — identify the live WebKit process

Open a normally accessible Royal Road chapter in KPP, then run **KPP-WebKit-Process-Check** from the Kindle library. The report is saved as `Documents/KPP-WebKit-Process-Check.txt`. It lists process names, parent PIDs, executable paths, and the names of mapped WebKit/JavaScriptCore libraries. It does not read command lines, process memory, browser data, URLs, page source, or page text, and it sends no browser or network requests.

The native library references `PlugWebView` and `KPPStaticHTMLView`, but those strings may describe an embedded static-HTML component rather than the main Royal Road renderer. The test will show whether the helper is running during a chapter view and which process owns the WebKit mappings. A match is only a process-identification result, not proof that it owns the active chapter.

KPM Update All removes the obsolete bookmarklet installer and its marker-bearing bookmark, as well as the old offscreen test files. It preserves unrelated bookmarks, browser data, books, and EPUBs.

## Automatic cleanup

Cleanup logic is part of `KPM-Update-All.sh`; there is no cleanup helper, queue, completed-items ledger, or cleanup log. Each run checks fixed retired files and narrow generated-file patterns, without sweeping books, EPUBs, browser data, or unrelated files. Retired image directories are removed only when empty.

Only a brief cleanup count is added to the ordinary `KPM-Update-All.log`.

## USB overlay

The Rav Zvi USB Overlay Fix is maintained as a separate KPM package. It is not bundled or staged by this package, and routine Royal Road Kindle Tools upgrades do not reinstall or reapply it. Any already-installed USB overlay remains untouched.

## Dropbox plugin for KOReader

This package also installs the separate **Dropbox for KOReader** extension at `/mnt/us/koreader/plugins/dropbox.koplugin`. In KOReader, open **Tools → Dropbox → Browse and upload files**. Navigate Kindle storage, select one or more files, then choose **Upload selected**. Uploads require confirmation, show progress, and leave local originals untouched.

The manual file browser is independent of the KPM test-uploader workflow. Both use the same private three-line credential file, `Documents/.royalroadtools/dropbox-uploader.conf`: Dropbox App Key, offline refresh token, and KPM destination. The plugin preserves the third line and stores its own destination preference separately in KOReader settings.

## Optional Batch Preparation

The repair launcher and source archive are retained in `optional/batch-prepare/` in the repository only. A previously installed KOReader plugin is not removed or changed.
