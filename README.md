# Royal Road Kindle Tools

A focused KPM toolkit for read-only investigation of the Kindle's built-in KPP browser, plus KOReader maintenance.

## Kindle launchers

- **KPP-WebKit-Process-Check** — one-shot, consolidated, read-only KPP runtime collection: relevant processes and mapped libraries, X11 window ownership through available query methods, X11 socket clients, tool/Python-module availability, KPP application file metadata, and whether the optional KPP Mods/eink-sdk native-extension prerequisites are already present. It uploads one compact report automatically to the configured Dropbox folder; it does not install KPP Mods or restart KPP.
- **KPM-Update-All** — repository refresh, package upgrade, retired-artifact cleanup, and version report.

There is currently **no working KPP page-text reader** in this toolkit. The Kindle browser on this device does not execute JavaScript bookmarks when tapped, so the attempted same-tab bookmarklet test has been retired.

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

The next native test depends on KPP Mods because it provides a documented in-process native-module loader for KPPMainApp. KPP Mods itself requires the eink-sdk/opkg runtime and root installation; it is not included in this repository's current KPM packages. The existing KPP-WebKit-Process-Check run now reports whether those prerequisites are already present. That check is read-only: it does not install KPP Mods, enable a plugin, or restart KPP. If the prerequisites are missing, the report will make that blocker explicit rather than attempting an unsafe bootstrap.

## USB overlay

The Rav Zvi USB Overlay Fix is a **separate KPM package** in the repository. Once installed, the main Royal Road Kindle Tools package does not bundle, stage, reinstall, or reapply it during updates. Existing USB overlay files and system changes are left untouched.

## Dropbox

Dropbox has two active upload paths, and neither requires a visible Dropbox launcher in the Kindle Documents library:

- **Automatic KPP reports:** `KPP-WebKit-Process-Check` saves its local report first, then calls the private helper at `Documents/.royalroadtools/dropbox-uploader/dropbox-auto-upload.sh`. Uploads use the saved refresh-token authorization and add a timestamped copy to the configured Dropbox folder. If upload fails, the local report remains on the Kindle.
- **Manual KOReader uploads:** the separate **Dropbox for KOReader** plugin lets you browse Kindle storage, select files, confirm the upload, and send them to Dropbox. It also provides the one-file `Upload to Dropbox` action in KOReader's long-press **Open with…** menu. This is manual and does not scan folders or upload automatically.

Both paths use the same private credential file, `Documents/.royalroadtools/dropbox-uploader.conf`. The KPM support package keeps only the automatic uploader and one-time configuration importer under the hidden `.royalroadtools/dropbox-uploader/` folder. Its installer no longer places any Dropbox setup/test scripts in Documents or reinstalls the retired single-file test helpers. **KPM Update All moves the old setup importer there and removes the visible Dropbox setup/test launchers, setup log, and loose transfer files.** It preserves the shared credential file and the KOReader plugin.

#### One-time Dropbox authorization

Dropbox sign-in is performed on the **Windows PC**, not on the Kindle. Download `Dropbox-PC-Setup.zip` from the latest GitHub release, extract it, and double-click `Dropbox-PC-Authorize.cmd`.

On the first run, the PC helper opens Dropbox in your normal Windows browser. Sign in and approve access there, then copy the one-time authorization code Dropbox displays and paste it into the PowerShell window. The helper exchanges the code using PKCE and requests offline access. It stores the refresh token in the current Windows user's LocalAppData folder with user-only Windows permissions. Later runs reuse that saved authorization and do not ask you to sign in again.

The helper starts a temporary, one-use download page on the PC. On the Kindle, open the printed local URL in the Browser, enter the six-digit PIN shown in PowerShell, and download `dropbox-uploader.txt`. The PC and Kindle must be on the same private Wi-Fi network. This temporary transfer uses local HTTP, so use it only on a trusted private network, never public Wi-Fi. If Windows Firewall asks, allow PowerShell on private networks only.

The one-time importer is retained privately at `Documents/.royalroadtools/dropbox-uploader/Dropbox-Setup.sh`; it stores the credentials securely and removes the downloaded transfer file after a successful import. No repeated sign-in is needed while the saved refresh token remains valid.

## Optional Batch Preparation

Batch Preparation is not part of the regular KPM package. Its optional repair script, patch helper, and compressed archive remain in `optional/batch-prepare/` in the repository only. They are not installed to Kindle Documents. An already-installed KOReader plugin is left untouched.
