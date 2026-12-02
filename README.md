# Royal Road Kindle Tools

A focused KPM toolkit for read-only investigation of the Kindle's built-in KPP browser, plus KOReader maintenance.

## Kindle launchers

- **KPP-Native-Bridge-Export** — manual native-binary export.
- **KPP-JavaScript-Bundle-Export** — manual Hermes bundle copy for offline inspection.
- **KPP-InPage-Text-Test-Install** — installs a bookmarklet that reads the page already open in KPP.
- **Inspect-USB-Screen** — read-only stock USB-connection display inspection.
- **KPM-Update-All** — repository refresh, package upgrade, retired-artifact cleanup, and version report.

The current page test runs inside the existing KPP tab. It reads the rendered DOM and shows a short preview, without opening a second browser, reloading the page, sending network requests, or accessing cookies.

## KPM package version compatibility

Existing installations may report Royal Road Kindle Tools as **1.1.125**. The publishing workflow keeps the package on an increasing `1.1.x` version line above that compatibility floor, so updates remain installable through **KPM Update All**.

## KPM cleanup

Cleanup is built into **KPM-Update-All** and runs only after a successful package upgrade. There is no separate cleanup launcher, hidden helper, queue, completed-items history, or cleanup log. Each run checks the fixed retirement list; absent items are skipped and retired items that reappear are removed. Only a brief count appears in the ordinary `KPM-Update-All.log`.

The previous **KPP-Page-Text-Capture** experiment opened the URL in a separate offscreen WebKit instance, which did not share the existing KPP login session. It is retired. KPM Update All removes that launcher, its private helper, and its timestamped output files. The new same-tab test installer is retained. Cleanup does not sweep books, EPUBs, browser history, bookmarks, or unrelated files.

## The in-page test

After KPM installs or updates the package, open a Royal Road chapter in the Kindle browser and tap **RR In-Page Text Test** in KPP's Bookmarks. The report shows whether a chapter-content element was found, text character counts, page title/host, and the first 800 characters of text already rendered in that tab.

The test does not send HTTP requests or try to bypass anti-bot controls. If it detects a challenge page, it reports that the challenge is what is currently displayed. A successful result is only proof that page JavaScript can read the current DOM; it is not yet a page exporter.

## USB overlay

The Rav Zvi USB Overlay Fix is a **separate KPM package** in the repository. Once installed, the main Royal Road Kindle Tools package does not bundle, stage, reinstall, or reapply it during updates. Existing USB overlay files and system changes are left untouched.

## Dropbox tools

The repository contains two separate Dropbox tools. The KPM Dropbox Test Uploader handles one explicitly supplied test result. **Dropbox for KOReader** is a different plugin: browse Kindle storage, select one or more files manually, confirm the upload, and send them to your configured Dropbox folder. It does not automatically scan folders or upload files.

Both use the same private credential file at `Documents/.royalroadtools/dropbox-uploader.conf`. The KOReader plugin preserves the KPM destination line and stores its own destination preference separately in KOReader settings.

## Optional Batch Preparation

Batch Preparation is not part of the regular KPM package. Its optional repair script, patch helper, and compressed archive remain in `optional/batch-prepare/` in the repository only. They are not installed to Kindle Documents. An already-installed KOReader plugin is left untouched.
