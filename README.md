# Royal Road Kindle Tools

A focused KPM toolkit for read-only investigation of the Kindle's built-in KPP browser, plus KOReader maintenance.

## Kindle launchers

- **KPP-Native-Bridge-Export** — manual native-binary export.
- **KPP-JavaScript-Bundle-Export** — manual Hermes bundle copy for offline inspection.
- **KPP-Page-Text-Capture** — the current experimental Royal Road page-fetch test.
- **Inspect-USB-Screen** — read-only stock USB-connection display inspection.
- **KPM-Update-All** — repository refresh, package upgrade, retired-artifact cleanup, and version report.

The working exporters remain. Their automated export-test harness has been removed.

## KPM package version compatibility

Existing installations may report Royal Road Kindle Tools as **1.1.125**. The publishing workflow keeps the package on an increasing `1.1.x` version line above that compatibility floor, so updates remain installable through **KPM Update All**.

## KPM cleanup

Cleanup is built into **KPM-Update-All** and runs only after a successful package upgrade. There is no separate cleanup launcher, hidden helper, queue, completed-items history, or cleanup log. Each run checks the fixed retirement list; absent items are skipped and retired items that reappear are removed. Only a brief count appears in the ordinary `KPM-Update-All.log`.

Cleanup removes retired browser/KPP test launchers and diagnostics while retaining **KPP-Page-Text-Capture** as the one current page-fetch test. Its saved `RoyalRoad-Page-Capture-*.txt` results are preserved. Cleanup also removes obsolete upload helpers, feature/deletion URLs, the old test bookmark, stale package-cache scriptlets, old Batch Preparation repair files, and exact project-managed legacy screensaver images. It does not sweep books, EPUBs, browser data, or unrelated images. Directories are removed only when empty.

## USB overlay

The Rav Zvi USB Overlay Fix is a **separate KPM package** in the repository. Once installed, the main Royal Road Kindle Tools package does not bundle, stage, reinstall, or reapply it during updates. Existing USB overlay files and system changes are left untouched.



For clarity, **KPP-Page-Text-Capture** is the only page-fetch test retained in the active KPM package. Its timestamped capture files are user results, not disposable test artifacts.

## Optional Batch Preparation

Batch Preparation is not part of the regular KPM package. Its optional repair script, patch helper, and compressed archive remain in `optional/batch-prepare/` in the repository only. They are not installed to Kindle Documents. An already-installed KOReader plugin is left untouched.


## Experimental KPP Royal Road page-text capture

The KPM package includes an experimental **KPP-Page-Text-Capture** launcher. It reads only KPP's latest-page history metadata and opens that Royal Road address in a separate GTK offscreen WebKit view to extract visible text. It does not use bookmarklets, does not inject into the running browser, and does not navigate or modify the existing browser window. The separate WebKit instance does not share KPP's cookies or login state, so authenticated pages or anti-bot challenges may prevent capture. The helper is compiled for the Kindle's ARM hard-float ABI against the matching exported firmware libraries, but it has not yet been runtime-tested on the device. See [the KPM package documentation](kpm/package/README.md) for its limitations.


## Dropbox for KOReader

The repository contains two separate Dropbox tools. The KPM Dropbox Test Uploader is a one-file uploader for an explicitly supplied test result. **Dropbox for KOReader** is a different plugin: browse Kindle storage, select one or more files manually, confirm the upload, and send them to `/Kindle tests` (or another configured Dropbox folder). It does not depend on a KPM test being run, and it never uploads files without your selection.

Both use the same private credential file at `/mnt/us/documents/.royalroadtools/dropbox-uploader.conf`. It contains the App Key, offline refresh token, and KPM destination on separate lines. The KOReader plugin preserves the KPM destination line and stores its own chosen destination in KOReader settings.
