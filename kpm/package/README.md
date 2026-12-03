# Royal Road Kindle Tools — KPM package

This package installs two user-facing launchers in Documents: **KPM-Update-All** for maintenance and **KPP-WebKit-Process-Check** for the next read-only browser investigation. It also maintains a private version-report helper, the KPM-managed ScreenLockPin plugin, and the separate manual Dropbox KOReader file-browser plugin.

## Installed launchers

- **KPM-Update-All** — repository refresh, package upgrade, cleanup, and version report.
- **KPP-WebKit-Process-Check** — read-only check of active processes and WebKit mappings.

The KPP native bridge exporter, Hermes bundle exporter, and USB screen inspector are retired. Their launchers and known output files are removed from existing installations. The Rav Zvi USB Overlay Fix remains a separate optional KPM package; the core package does not install or reapply it.

There is currently **no working KPP page-text reader** in this package. The same-tab test was implemented as a JavaScript bookmarklet, but tapping JavaScript bookmarks in this Kindle browser does not execute them. The bookmarklet installer has therefore been removed. The previous offscreen WebKit experiment is retired too because it used a separate browser session and did not share the signed-in KPP session.

The native and Hermes investigations have not found a supported read-only interface for the active page's DOM, HTML, or text. KPP's `getLastOpenPage` returns history metadata. Its `invokeAction` property routes through a `ChromeInvoke` action-dispatch path, but its accepted payload and any page-reading capability remain unverified. No guessed action payloads are sent.

## Next test — identify the live WebKit process

Open a normally accessible Royal Road chapter in KPP, then run **KPP-WebKit-Process-Check** from the Kindle library. The report is saved as `Documents/KPP-WebKit-Process-Check.txt`. It lists process names, parent PIDs, executable paths, and the names of mapped WebKit/JavaScriptCore libraries. It does not read command lines, process memory, browser data, URLs, page source, or page text, and it sends no browser or network requests.

The native library references `PlugWebView` and `KPPStaticHTMLView`, but those strings may describe an embedded static-HTML component rather than the main Royal Road renderer. The test will show whether the helper is running during a chapter view and which process owns the WebKit mappings. A match is only a process-identification result, not proof that it owns the active chapter.

KPM Update All removes retired launchers and generated files listed in deployment-policy.tsv, plus obsolete browser experiments and known package-cache remnants. It preserves KPP-WebKit-Process-Check, unrelated bookmarks, browser data, books, and EPUBs.

## Automatic cleanup

The installed/retired inventory exists in one `deployment-policy.tsv` file. The installer and updater use that same list, and CI rejects retired launchers if they return. After KPM upgrades the core package, the currently running updater invokes the newly installed cleanup-only mode, so the first run applies the new cleanup rules. There is no extra cleanup helper, queue, completed-items ledger, or cleanup log. Books, EPUBs, browser data, unrelated bookmarks, and the KPP WebKit process-check launcher are preserved.

Only a brief cleanup count is added to the ordinary `KPM-Update-All.log`.

## USB overlay

The Rav Zvi USB Overlay Fix is maintained as a separate KPM package. It is not bundled or staged by this package, and routine Royal Road Kindle Tools upgrades do not reinstall or reapply it. Any already-installed USB overlay remains untouched.

## Dropbox plugin for KOReader

This package also installs the separate **Dropbox for KOReader** extension at `/mnt/us/koreader/plugins/dropbox.koplugin`. In KOReader, open **Tools → Dropbox → Browse and upload files**. Navigate Kindle storage, select one or more files, then choose **Upload selected**. Uploads require confirmation, show progress, and leave local originals untouched.

The manual file browser is independent of the KPM test-uploader workflow. Both use the same private three-line credential file, `Documents/.royalroadtools/dropbox-uploader.conf`: Dropbox App Key, offline refresh token, and KPM destination. The plugin preserves the third line and stores its own destination preference separately in KOReader settings.

## Optional Batch Preparation

The repair launcher and source archive are retained in `optional/batch-prepare/` in the repository only. A previously installed KOReader plugin is not removed or changed.
