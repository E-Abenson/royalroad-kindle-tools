# Royal Road Kindle Tools — KPM package

This package installs the active KPP investigation launchers, KPM-Update-All, a private version-report helper, and the KPM-managed ScreenLockPin plugin. Cleanup is built into KPM-Update-All; no separate cleanup scriptlet or state file is installed.

## Installed launchers

- **KPP-Native-Bridge-Export** — manual native-binary export.
- **KPP-JavaScript-Bundle-Export** — manual Hermes bundle copy for offline inspection.
- **KPP-InPage-Text-Test-Install** — installs the same-tab diagnostic bookmark in the Kindle's built-in browser.
- **Inspect-USB-Screen** — read-only stock USB-connection display inspection.
- **KPM-Update-All** — repository refresh, package upgrade, cleanup, and version report.

The package installer automatically tries to install the **RR In-Page Text Test** bookmark during an update. If the browser database is unavailable or locked, the installer launcher remains in Documents and can be run again after closing the browser. It makes one private backup of the browser database before the first bookmark change, in `Documents/.royalroadtools/`.

## The current page-text test

1. Open the Royal Road chapter normally in the Kindle's built-in browser (KPP).
2. Open KPP's Bookmarks and tap **RR In-Page Text Test**.
3. The bookmarklet displays a small report over the page: whether it found a chapter-content element, the character counts, and the first 800 characters of text already rendered in the current tab.
4. Close the report to return to the same page.

This test reads the existing page DOM only. It does **not** open another browser, reload or navigate the tab, issue `fetch` / XHR requests, access cookies, read history, or attempt to solve or bypass a CAPTCHA. It can report that a challenge page is already showing in the current tab; that is a test result, not something it tries to circumvent.

A successful chapter-element result will establish that a bookmarklet can read chapter text from the currently displayed KPP page. It is only a proof of access, not yet an exporter or EPUB builder. If KPP blocks JavaScript bookmarks, or the active tab itself contains a challenge page, the report should make that distinction visible.

The former **KPP-Page-Text-Capture** launcher used a separate offscreen WebKit instance and received a different browser session. That experiment is retired. KPM Update All removes its launcher, private helper, and timestamped output files, while preserving books, EPUBs, browser history, bookmarks, and unrelated user files.

## Automatic cleanup

Cleanup logic is part of `KPM-Update-All.sh`; there is no cleanup helper, queue, completed-items ledger, or cleanup log. Each run checks fixed retired files and narrow generated-file patterns, without sweeping books, EPUBs, browser data, or unrelated files. Retired image directories are removed only when empty.

Only a brief cleanup count is added to the ordinary `KPM-Update-All.log`.

## USB overlay

The Rav Zvi USB Overlay Fix is maintained as a separate KPM package. It is not bundled or staged by this package, and routine Royal Road Kindle Tools upgrades do not reinstall or reapply it. Any already-installed USB overlay remains untouched.

## Optional Batch Preparation

The repair launcher and source archive are retained in `optional/batch-prepare/` in the repository only. A previously installed KOReader plugin is not removed or changed.
