# Royal Road Kindle Tools

A KPM package for a **standalone, shell-only Kindle WebReader diagnostic**, private Dropbox report uploads, and KOReader maintenance.

## Kindle launchers

- **RR-WebReader-Diagnostic** — passive two-minute observation of Kindle Home and WebReader health. It takes snapshots immediately and every 30 seconds, then uploads one report to Dropbox.
- **RR-WebReader-LIPC-Preflight** — a quick one-shot check of LIPC service listing, full metadata inventory, and targeted per-service probes. It records command exit codes and bounded output/error excerpts without querying property values.
- **RR-WebReader-IPC-Diagnostic** — a separate read-only LIPC inventory and URI-property test. It checks whether Kindle exposes a page URL through strictly read-only properties, without injecting code into WebReader.
- **RR-WebReader-Targeted-URL-Test** — a two-minute follow-up that reads only three verified read-only string properties: `appmgrd activeView`, `appmgrd peekHistoryView`, and `kppbrowser getLastOpenPage`. It records only sanitized URL/URI results.
- **KPM-Update-All** — repository refresh, package upgrade, retired-launcher cleanup, and version report.

## Standalone WebReader diagnostic

Run **RR-WebReader-Diagnostic.sh** once. It starts a detached POSIX shell worker, so you can use the Kindle normally and open Royal Road while it gathers information. The report is uploaded automatically to the configured Dropbox folder, normally `/Kindle tests`. A local copy is retained privately if the upload fails.

The report records read-only status for the stock `appmgrd` and `webreader` services, matching Kindle Home/WebReader processes, process memory and thread counts, mapped WebKit/GTK libraries, system memory/storage, and relevant recent system/kernel log entries.

This is intentionally a **passive shell script**, not a native browser extension. It never injects code into WebReader or Kindle Home; it does not call the KPP Mods CLI, `opkg`, SDK activation, or KPP runtime commands. It does not change extension settings, modify browser data, or start, stop, signal, or restart any process or service.

A shell-only process cannot safely call WebKit's in-process `webkit_web_view_get_uri()` function from outside the browser. The separate IPC diagnostic tests whether the Kindle exposes a read-only LIPC URL/URI property that can reveal the active page. It may find no such property; it reports only properties actually exposed and never guesses a URL.

The LIPC preflight separately checks `lipc-probe -l`, the full metadata inventory, and selected per-service metadata probes. On the tested Kindle, service listing and individual probes succeed while full inventory exits 1. The targeted URL test therefore bypasses full inventory and verifies/reads only the three specific read-only string properties already identified.

## Retiring the KPP-dependent approach

The previous native Royal Road WebView probe and the project KPP recovery launchers are no longer deployed. KPM Update All removes their visible launchers and stops staging the native probe payload or project recovery watchdog.

This is not an uninstall of upstream KPP Mods. It does not remove the existing SDK, KPP Mods package, pre-existing extension files, or user data, and it does not change saved extension settings. It does not attempt to repair or restart the Kindle UI. The standalone diagnostic does not depend on KPP Mods.

## KPM cleanup

Cleanup is built into **KPM-Update-All** and uses the shared `deployment-policy.tsv` inventory. It removes retired project launchers without sweeping books, EPUBs, browser data, unrelated bookmarks, or other user files. Only a brief count appears in the ordinary `KPM-Update-All.log`.

## Dropbox and KOReader

The private automatic uploader lives outside Documents at `/mnt/us/.royalroadtools/dropbox-uploader/dropbox-auto-upload.sh` and uses the existing private authorization file. The standalone diagnostic writes its local report first, then calls the uploader.

The separate **Dropbox for KOReader** plugin lets you browse Kindle storage, select files, confirm the upload, and send them to Dropbox. It also provides the one-file **Upload to Dropbox** action in KOReader's long-press **Open with…** menu. It leaves local originals untouched.

## USB overlay

The Rav Zvi USB Overlay Fix remains a separate optional KPM package. Routine Royal Road Kindle Tools upgrades do not reinstall or reapply it.

## Optional Batch Preparation

Batch Preparation is separate from the regular KPM package. Existing KOReader installations are left untouched.
