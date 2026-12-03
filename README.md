# Royal Road Kindle Tools

A focused KPM toolkit for read-only investigation of the Kindle's built-in KPP browser, plus KOReader maintenance.

## Kindle launchers

- **KPP-Native-Bridge-Export** — manual native-binary export.
- **KPP-JavaScript-Bundle-Export** — manual Hermes bundle copy for offline inspection.
- **KPP-WebKit-Process-Check** — read-only check of which Kindle processes have WebKit mapped.
- **Inspect-USB-Screen** — read-only stock USB-connection display inspection.
- **KPM-Update-All** — repository refresh, package upgrade, retired-artifact cleanup, and version report.

There is currently **no working KPP page-text reader** in this toolkit. The Kindle browser on this device does not execute JavaScript bookmarks when tapped, so the attempted same-tab bookmarklet test has been retired.

## KPM package version compatibility

Existing installations may report Royal Road Kindle Tools as **1.1.125**. The publishing workflow keeps the package on an increasing `1.1.x` version line above that compatibility floor, so updates remain installable through **KPM Update All**.

## KPM cleanup

Cleanup is built into **KPM-Update-All** and runs only after a successful package upgrade. There is no separate cleanup launcher, hidden helper, queue, completed-items history, or cleanup log. Each run checks the fixed retirement list; absent items are skipped and retired items that reappear are removed. Only a brief count appears in the ordinary `KPM-Update-All.log`.

The previous **KPP-Page-Text-Capture** experiment opened the URL in a separate offscreen WebKit instance, which did not share the existing KPP login session. It is retired as well. KPM Update All removes that launcher, helper, bookmarklet installer, its test bookmark, and old timestamped output files. Cleanup does not sweep books, EPUBs, unrelated bookmarks, or other browser data.

## Current page-text research status

The native and Hermes investigations have not identified a supported read-only KPP interface that returns the active page's DOM, HTML, or text. The read-only `getLastOpenPage` property returns history metadata, not page content. The write/action-style `invokeAction` property routes through KPP's `ChromeInvoke` action-dispatch path; no documented payload or evidence of JavaScript evaluation or page-text retrieval has been established. No guessed action payloads are sent.

The next concrete test is **KPP-WebKit-Process-Check**. With a normally accessible Royal Road chapter open in KPP, run the launcher from the Kindle library. It records process names, parent PIDs, executable paths, and mapped WebKit/JavaScriptCore library names. It does not read process memory, command lines, URLs, cookies, history, page HTML, or text, and it sends no browser actions or network requests.

The native React Native library contains references to a separate `PlugWebView` helper and `KPPStaticHTMLView`. That may be an embedded static-HTML component rather than the Royal Road renderer. The process check will establish whether that helper exists while the chapter is open and which process actually has WebKit mapped. It does not claim to read the chapter yet.

## USB overlay

The Rav Zvi USB Overlay Fix is a **separate KPM package** in the repository. Once installed, the main Royal Road Kindle Tools package does not bundle, stage, reinstall, or reapply it during updates. Existing USB overlay files and system changes are left untouched.

## Dropbox tools

The repository contains two separate Dropbox tools. The KPM Dropbox Test Uploader handles one explicitly supplied test result. **Dropbox for KOReader** is a different plugin: browse Kindle storage, select one or more files manually, confirm the upload, and send them to your configured Dropbox folder. It does not automatically scan folders or upload files.

The Dropbox Test Uploader setup launcher opens a Kindle browser authorization page and uses OAuth PKCE; its public App Key is preconfigured, so no shell prompt or App Secret is needed. The refresh token is saved privately on the Kindle. Both Dropbox tools use the same private credential file at `Documents/.royalroadtools/dropbox-uploader.conf`. The KOReader plugin preserves the KPM destination line and stores its own destination preference separately in KOReader settings.

## Optional Batch Preparation

Batch Preparation is not part of the regular KPM package. Its optional repair script, patch helper, and compressed archive remain in `optional/batch-prepare/` in the repository only. They are not installed to Kindle Documents. An already-installed KOReader plugin is left untouched.
