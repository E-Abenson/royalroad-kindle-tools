# Royal Road Kindle Tools — KPM package

This package installs two user-facing launchers in Documents: **KPM-Update-All** for maintenance and **KPP-WebKit-Process-Check** for the next read-only browser investigation. It also maintains a private version-report helper, the KPM-managed ScreenLockPin plugin, and the separate manual Dropbox KOReader file-browser plugin.

## Installed launchers

- **KPM-Update-All** — repository refresh, package upgrade, cleanup, and version report.
- **KPP-WebKit-Process-Check** — read-only process/WebKit and X11 window-owner check, with automatic Dropbox report upload.

The KPP native bridge exporter, Hermes bundle exporter, and USB screen inspector are retired. Their launchers and known output files are removed from existing installations. The Rav Zvi USB Overlay Fix remains a separate optional KPM package; the core package does not install or reapply it.

There is currently **no working KPP page-text reader** in this package. The same-tab test was implemented as a JavaScript bookmarklet, but tapping JavaScript bookmarks in this Kindle browser does not execute them. The bookmarklet installer has therefore been removed. The previous offscreen WebKit experiment is retired too because it used a separate browser session and did not share the signed-in KPP session.

The native and Hermes investigations have not found a supported read-only interface for the active page's DOM, HTML, or text. KPP's `getLastOpenPage` returns history metadata. Its `invokeAction` property routes through a `ChromeInvoke` action-dispatch path, but its accepted payload and any page-reading capability remain unverified. No guessed action payloads are sent.

## Latest test result and next step

The December 3, 2026 process report found `libwebkitgtk-1.0.so.0.7.2` mapped in four processes: `pillowd`, `webreader`, `mesquite`, and `KPPMainApp`. No `PlugWebView` process appeared. This means that merely finding WebKit loaded is not enough to identify the active Royal Road renderer.

The next test updates the existing **KPP-WebKit-Process-Check** launcher in place. It will also query the X11 window manager's `_NET_CLIENT_LIST` and `_NET_ACTIVE_WINDOW`, then retrieve only each window's `_NET_WM_PID` and `WM_CLASS`. It joins the window PID to the process name, executable, and WebKit mapping. It deliberately does not read window titles, URLs, page content, command lines, environment variables, or process memory. If `xprop` or the window-manager properties are unavailable, it records that and stops.

Run the same launcher while a normally accessible Royal Road chapter is open in KPP. It overwrites the same local `Documents/KPP-WebKit-Process-Check.txt` report; no extra Kindle icon or visible upload launcher is added. Once the local report has been saved, the launcher calls the hidden reusable Dropbox helper and uploads a timestamped copy to the folder in the existing private config (currently `/Kindle tests`). Each upload uses Dropbox add/autorename mode, so previous reports are not overwritten. If upload fails or Dropbox is not configured, the report remains on the Kindle and the launcher displays a warning. The helper refreshes the saved authorization automatically; no repeated sign-in is needed. A window-owner match identifies the top-level KPP window process, not a DOM-reading API. The result will guide the next offline static inspection.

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
