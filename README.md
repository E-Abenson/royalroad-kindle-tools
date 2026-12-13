# Royal Road Kindle Tools

A focused KPM toolkit for read-only investigation of the Kindle's built-in KPP browser, plus KOReader maintenance.

## Kindle launchers

- **KPP-WebKit-Process-Check** — one-shot, consolidated, read-only KPP runtime collection. The KPPMainApp/WebReader probe starts it automatically in the background and uploads reports to the configured Dropbox folder; manual launch is only a fallback.
- **KPM-Update-All** — repository refresh, package upgrade, retired-artifact cleanup, and version report.

The current native probe can take a small, read-only sample of visible Royal Road page text from the Kindle's built-in browser, whether its live WebView is hosted in KPPMainApp or WebReader. A complete chapter extractor is still under development.

## Next native WebView step

KPP Mods is installed and responding on the Kindle. The project includes an optional **Royal Road WebView Probe** extension, built off-device for ARM hard-float and bundled with KPM. First installs are disabled by default; updates preserve the existing enabled/disabled choice. The installer copies the verified payload into the KPP Mods SDK source store, runs only `kppmod --prepare-runtime`, and confirms discovery with `kppmod list`. It does **not** run `kppmod reconcile` or `kppmods-start`, call the SDK service runner, replace the `kppmod` executable, or restart KPP/Upstart. The Kindle's visible browser process is checked before and after installation so an unexpected change is recorded. The installer keeps a visible two-line status with elapsed time and redraws it about every three seconds.

Probe **1.0.8-r2** targets both `KPPMainApp` and `webreader`. The December 13 reports showed that the active KPP window could belong to `KPPMainApp`, while the earlier probe was installed only in `webreader`; it therefore never examined the process hosting that active window. KPP Mods r32 supports native injection into both processes, so the same read-only module is now loaded in both and scans each process's GTK tree for a visible, mapped Royal Road WebKit view.

The probe internally checks the view host against `royalroad.com`, prefers the `.chapter-content` DOM element, and falls back to body text. It records at most 768 UTF-8 bytes and does not log the page URL, inspect cookies, execute JavaScript, or modify the DOM. `KPPMainApp` owns the single initial waiting-state report to avoid duplicate reports; either process may trigger the later successful-sample report. Both use the existing private Dropbox uploader automatically.

After KPM Update All installs the new package, run **Install Royal Road WebView Probe** once. It refreshes the source-store cache without restarting KPP or replacing any KPP Mods runtime file. The new module is picked up on the next normal start of its target process; no Kindle reboot or KPP Mods reinstall is required. If installation fails, the complete log is saved locally first and Dropbox upload is queued separately in the background, so the installer screen does not wait for network I/O. Then open a normally accessible Royal Road chapter in the Kindle browser and leave it displayed. The probe uploads reports automatically; no manual process checker is required. This remains a diagnostic sample, not a complete chapter exporter.

## KPM package version compatibility

Existing installations may report Royal Road Kindle Tools as **1.1.125**. The publishing workflow keeps the package on an increasing `1.1.x` version line above that compatibility floor, so updates remain installable through **KPM Update All**.

## KPM cleanup

Cleanup is built into **KPM-Update-All** and runs only after a successful package upgrade. There is no separate cleanup launcher, hidden helper, queue, completed-items history, or cleanup log. Each run checks the fixed retirement list; absent items are skipped and retired items that reappear are removed. Only a brief count appears in the ordinary `KPM-Update-All.log`.

The previous **KPP-Page-Text-Capture** experiment opened the URL in a separate offscreen WebKit instance, which did not share the existing KPP login session. It is retired as well. KPM Update All removes that launcher, helper, bookmarklet installer, its test bookmark, and old timestamped output files. Cleanup does not sweep books, EPUBs, unrelated bookmarks, or other browser data.

## Current page-text research status

The native and Hermes investigations have not identified a JavaScript bridge in React Native that returns the active page's DOM, HTML, or text. The read-only `getLastOpenPage` property returns history metadata, not page content. The write/action-style `invokeAction` property routes through KPP's `ChromeInvoke` action-dispatch path; no documented payload or evidence of JavaScript evaluation or page-text retrieval has been established. Further inspection of the Kindle's real WebKit library confirmed exports for `webkit_web_view_execute_script_return_str` and DOM interfaces. This is a promising native route, but it does not yet prove how to identify the correct live WebView instance, safely call the function, or manage its returned string. No guessed action payloads are sent.

The latest process report (generated on December 3, 2026 at 20:42:44 and uploaded the following morning) found four processes with `libwebkitgtk-1.0.so.0.7.2` mapped: `pillowd`, `webreader`, `mesquite`, and `KPPMainApp`. No process named `PlugWebView` appeared. Because all four processes mapped the same WebKit library, the mapping by itself does not identify which process owns the active Royal Road page.

The current **KPP-WebKit-Process-Check** launcher is the consolidated runtime collection, not one in a sequence of small tests. A single run records the relevant process tree and mapped browser/JavaScript/GTK/X11 libraries; queries active-window ownership using any available read-only method among `xprop`, `xdotool`, Python Xlib, and a Python `ctypes` call to Xlib; correlates selected processes with local X11 Unix sockets; inventories relevant command-line tools and Python modules; and records metadata for a small set of KPP application paths. It does not run disassembly, hashing, compression, recursive filesystem searches, or network discovery on the Kindle.

The report is deliberately compact and is uploaded automatically to the configured Dropbox folder. The local report is retained if the upload fails. It never reads command lines, environment variables, process memory, browser databases, cookies, credentials, browsing history, page URLs, window titles, HTML, DOM, JavaScript runtime values, or page text; it sends no LIPC requests or browser actions.

The substantive native and Hermes analysis remains off-device. The existing **128-ELF native export** and **KPPMainApp Hermes bundle** already supplied in the Library are to be reused; there is no reason to export or analyse them again on the Kindle. The full native export ZIP from 24 November is also already present. The consolidated report adds the live runtime facts that the static archives did not contain, but cannot guarantee that a supported page-text API exists.

The native test now uses the installed KPP Mods runtime. The first-stage module is bundled by this repository as a separate disabled-by-default extension and must be enabled deliberately by the user. The existing KPP-WebKit-Process-Check includes the extension's result in its Dropbox-uploaded report.

## USB overlay

The Rav Zvi USB Overlay Fix is a **separate KPM package** in the repository. Once installed, the main Royal Road Kindle Tools package does not bundle, stage, reinstall, or reapply it during updates. Existing USB overlay files and system changes are left untouched.

## Dropbox

Dropbox has two active upload paths, and neither requires a visible Dropbox launcher in the Kindle Documents library:

- **Automatic KPP reports:** `KPP-WebKit-Process-Check` saves its local report first, then calls the private helper at `/mnt/us/.royalroadtools/dropbox-uploader/dropbox-auto-upload.sh`. Uploads use the saved refresh-token authorization and add a timestamped copy to the configured Dropbox folder. If upload fails, the local report remains on the Kindle.
- **Manual KOReader uploads:** the separate **Dropbox for KOReader** plugin lets you browse Kindle storage, select files, confirm the upload, and send them to Dropbox. It also provides the one-file `Upload to Dropbox` action in KOReader's long-press **Open with…** menu. This is manual and does not scan folders or upload automatically.

Both paths use the same private credential file, `Documents/.royalroadtools/dropbox-uploader.conf`. The main Royal Road Kindle Tools package owns the automatic uploader and one-time configuration importer under `/mnt/us/.royalroadtools/dropbox-uploader/`, outside Documents. There is no separate Dropbox KPM package. KPM Update All uninstalls the obsolete `dropbox-test-uploader` package, removes its old setup/test launchers and helpers, and restores the two required helpers from the core package. It preserves the shared credential file and the KOReader plugin.

#### One-time Dropbox authorization

Dropbox sign-in is performed on the **Windows PC**, not on the Kindle. Download `Dropbox-PC-Setup.zip` from the latest GitHub release, extract it, and double-click `Dropbox-PC-Authorize.cmd`.

On the first run, the PC helper opens Dropbox in your normal Windows browser. Sign in and approve access there, then copy the one-time authorization code Dropbox displays and paste it into the PowerShell window. The helper exchanges the code using PKCE and requests offline access. It stores the refresh token in the current Windows user's LocalAppData folder with user-only Windows permissions. Later runs reuse that saved authorization and do not ask you to sign in again.

The helper starts a temporary, one-use download page on the PC. On the Kindle, open the printed local URL in the Browser, enter the six-digit PIN shown in PowerShell, and download `dropbox-uploader.txt`. The PC and Kindle must be on the same private Wi-Fi network. This temporary transfer uses local HTTP, so use it only on a trusted private network, never public Wi-Fi. If Windows Firewall asks, allow PowerShell on private networks only.

The one-time importer is retained privately at `/mnt/us/.royalroadtools/dropbox-uploader/Dropbox-Setup.sh`; it stores the credentials securely and removes the downloaded transfer file after a successful import. No repeated sign-in is needed while the saved refresh token remains valid.

## Optional Batch Preparation

Batch Preparation is not part of the regular KPM package. Its optional repair script, patch helper, and compressed archive remain in `optional/batch-prepare/` in the repository only. They are not installed to Kindle Documents. An already-installed KOReader plugin is left untouched.
The core KPM package no longer builds or ships the unused safe-stop `kppmod` replacement binary. The WebView probe installer leaves the installed KPP Mods runtime untouched; the only runtime action is `kppmod --prepare-runtime`.
