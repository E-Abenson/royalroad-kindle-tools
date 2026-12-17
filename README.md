# Royal Road Kindle Tools

A focused KPM toolkit for read-only investigation of the Kindle's built-in KPP browser, plus KOReader maintenance.

## Kindle launchers

- **KPP-WebKit-Process-Check** — one-shot, consolidated, read-only KPP runtime collection. The KPPMainApp/WebReader probe starts it automatically in the background and uploads reports to the configured Dropbox folder; manual launch is only a fallback.
- **KPM-Update-All** — repository refresh, package upgrade, retired-artifact cleanup, and version report.
- **KPP Recovery** — safe-mode recovery and restoration of backed-up KPP Mods core files after an interrupted package operation.
- **RR-Probe-Runtime-Diagnostic** — one-time comparison of the installed probe, immutable runtime cache, live KPP Mods state and the exact native library mapped into browser processes. Uploads its report to Dropbox, then removes itself.

The native probe monitors visible WebKit views inside KPP's **WebReader** and **KPPMainApp**. It does not inspect the separate native Kindle Browser. A complete chapter extractor is still under development.

## WebView probe

The optional **Royal Road Content Diagnostic** is a read-only ARMHF extension for KPP Mods r32. Payload **1.0.8-r4** targets both **KPPMainApp** and **webreader**, scans GTK widget trees for visible, mapped WebKit views, and logs the full URL whenever one of up to eight tracked views changes navigation. Each URL is capped at 4096 bytes and includes its path, query string and fragment; an explicit flag marks truncation. A visible Royal Road view is then sampled from `.chapter-content` when available, with a body-text fallback capped at 768 UTF-8 bytes. It does not inspect cookies, execute JavaScript, or modify the DOM. It remains a diagnostic sample, not a full chapter exporter. Full URLs can contain sensitive query parameters, so Dropbox reports should be treated as private.

The one-time **Install Royal Road Content Diagnostic** launcher (tools **1.1.219**) verifies and stages the latest probe payload, preserves the probe's live enabled/disabled choice from the KPP Mods broker, and reconciles the saved setting before activation. It then invokes the official **KPP Mods startup helper**, which prepares the runtime cache and reloads the active KPP processes. The installer does not copy files into the runtime cache or reinstall the KPP Mods package. It verifies that the r4 manifest and native-library hash match in the source store and active cache, and checks the exact native library mapped into KPPMainApp/WebReader when those processes were running before the refresh. This activation restarts the KPP interface and clears open browser navigation; run it when losing the current browser page is acceptable.

The installer writes a deferred next-start state and does not rebuild the active runtime cache or restart KPP. Its `enabled=false` install-marker field describes that staged state; it is not a reading of the current Settings switch after the broker has subsequently been changed. The live `kppmod list` result is authoritative for the current enabled/available state. The installer saves failures locally first and queues the Dropbox upload separately, so network delays cannot block the Kindle screen.

The probe checks the visible WebKit view in both supported target processes. A mapped native module by itself does not establish that a Royal Road page is visible; the Dropbox reports distinguish KPPMainApp from WebReader and include each newly observed full URL. WebReader sends an automatic report as soon as it sees a visible, mapped Royal Road URL, even if chapter text is still loading.

## One-time probe runtime diagnostic

The **RR-Probe-Runtime-Diagnostic** launcher is a read-only investigation of version mismatches such as an r4 source-store payload while a browser process still reports v9. It records the current `kppmod list` enabled/available state; compares the source-store extension with the active runtime-cache copy by manifest, SHA-256 and embedded build marker; and inspects the exact library path, hash and version marker mapped into each running KPPMainApp/WebReader process. It includes current-process native status records with URI and page-sample values redacted. The report is uploaded automatically to `/Kindle tests`. It does not change extension settings or files, prepare/rebuild the runtime cache, or restart a Kindle process. The Documents launcher is removed only after Dropbox confirms the upload; failed uploads leave it available for another attempt.

## KPP crash recovery

KPM installs a separate **KPP Recovery** launcher and an Upstart watchdog outside KPPMainApp. The watchdog starts when either `appmgrd` or `kppmods` starts, so its monitor process does not live inside the browser process it is checking. It monitors KPPMainApp's Upstart PID and LIPC readiness, WebReader's active process and restart behaviour, and repeated KPPMainApp/WebReader PID changes. It does not treat the normal `stop/waiting` or unknown-job state as a crash merely because KPPMainApp has not been opened.

Before accepting an extension change, the watchdog retains the previous last-known-good disabled-extension state and an inventory of enabled extension manifests, JavaScript, JSON and native library files. A changed configuration or changed enabled extension is provisional. KPPMainApp must remain LIPC-ready for 60 seconds, and WebReader must remain healthy whenever it is active, before the new state is committed as last-known-good. If an active Upstart job has no process for 25 seconds, KPPMainApp remains without LIPC for 90 seconds, or the browser processes enter repeated restart loops, the watchdog records the incident. A newly enabled or modified extension associated with the provisional change is disabled while the previous settings for other extensions are preserved; a settings-only change restores the last-known-good configuration. When no safe baseline exists, recovery uses reversible safe mode.

The E-Ink display shows the detected condition and recovery result. Each incident report includes the extension IDs associated with the pending change, changed enabled-extension inventory, KPPMainApp/WebReader/appmgrd/KPP Mods state, selected recovery action, and the recovery log. The report is saved locally first; Dropbox upload is started separately so network delays do not block the recovery screen.

Safe mode disables optional KPP Mods extensions while retaining the core `ui-host` and `mod-manager` extensions. It does not remove extension packages, delete extension settings, reinstall KPP Mods, or remove user files. The recovery launcher uses a controlled `appmgrd`/KPPMainApp stop sequence, verifies the stock KPPMainApp PID and its crash-marker file before altering it, stops WebReader before any fallback runtime-cache rebuild, waits for KPPMainApp to become LIPC-ready, then restores `appmgrd`, the prior Kindle interface context, and WebReader if it had been running.

KPM Update All and the KPP Mods setup launcher keep a private backup of the KPP Mods core runtime files outside the opkg-managed SDK directories. If those files are missing after an interrupted package operation, **KPP Recovery** can restore the saved binaries, libraries, bundled extensions and startup definitions, then enter safe mode. This restores the SDK files; it does not recreate an opkg database registration if the package manager itself has removed that record.

A native extension crash can still cause a brief blank display before the independent watchdog detects it; no software can guarantee that every hard crash is invisible. The watchdog is intended to show the reason and recover the Kindle UI without making a KPP Mods reinstall the routine response. Actual Kindle-side operation must still be confirmed after installing the package; automated checks cannot emulate a physical Kindle or a native browser crash.

## KPM package version compatibility

Existing installations may report Royal Road Kindle Tools as **1.1.125**. The publishing workflow keeps the package on an increasing `1.1.x` version line above that compatibility floor, so updates remain installable through **KPM Update All**.

## KPM cleanup

Cleanup is built into **KPM-Update-All** and runs only after a successful package upgrade. There is no separate cleanup launcher, hidden helper, queue, completed-items history, or cleanup log. Each run checks the fixed retirement list; absent items are skipped and retired items that reappear are removed. Only a brief count appears in the ordinary `KPM-Update-All.log`.

The previous **KPP-Page-Text-Capture** experiment opened the URL in a separate offscreen WebKit instance, which did not share the existing KPP login session. It is retired as well. KPM Update All removes that launcher, helper, bookmarklet installer, its test bookmark, and old timestamped output files. Cleanup does not sweep books, EPUBs, unrelated bookmarks, or other browser data.

## Current page-text research status

The native and Hermes investigations have not identified a JavaScript bridge in React Native that returns the active page's DOM, HTML, or text. The read-only `getLastOpenPage` property returns history metadata, not page content. The write/action-style `invokeAction` property routes through KPP's `ChromeInvoke` action-dispatch path; no documented payload or evidence of JavaScript evaluation or page-text retrieval has been established. Further inspection of the Kindle's real WebKit library confirmed exports for `webkit_web_view_execute_script_return_str` and DOM interfaces. This is a promising native route, but it does not yet prove how to identify the correct live WebView instance, safely call the function, or manage its returned string. No guessed action payloads are sent.

The latest process report (generated on December 3, 2026 at 20:42:44 and uploaded the following morning) found four processes with `libwebkitgtk-1.0.so.0.7.2` mapped: `pillowd`, `webreader`, `mesquite`, and `KPPMainApp`. No process named `PlugWebView` appeared. Because all four processes mapped the same WebKit library, the mapping by itself does not identify which process owns the active Royal Road page.

The current **KPP-WebKit-Process-Check** launcher is the consolidated runtime collection, not one in a sequence of small tests. A single run records the relevant process tree and mapped browser/JavaScript/GTK/X11 libraries; queries active-window ownership using any available read-only method among `xprop`, `xdotool`, Python Xlib, and a Python `ctypes` call to Xlib; correlates selected processes with local X11 Unix sockets; inventories relevant command-line tools and Python modules; and records metadata for a small set of KPP application paths. It does not run disassembly, hashing, compression, recursive filesystem searches, or network discovery on the Kindle.

The report is deliberately compact and is uploaded automatically to the configured Dropbox folder. The local report is retained if the upload fails. The raw shell collector does not read command lines, environment variables, process memory, browser databases, cookies, credentials, browsing history, window titles, HTML, DOM, or JavaScript runtime values. The optional native probe does log complete WebView URLs when navigation changes and may include at most 768 bytes of visible Royal Road page text after a successful capture; it sends no LIPC requests or browser actions.

The substantive native and Hermes analysis remains off-device. The existing **128-ELF native export** and **KPPMainApp Hermes bundle** already supplied in the Library are to be reused; there is no reason to export or analyse them again on the Kindle. The full native export ZIP from 24 November is also already present. The consolidated report adds the live runtime facts that the static archives did not contain, but cannot guarantee that a supported page-text API exists.

The native test now uses the installed KPP Mods runtime. The first-stage module is bundled by this repository as a separate disabled-by-default extension and must be enabled deliberately by the user. The existing KPP-WebKit-Process-Check includes the extension's result in its Dropbox-uploaded report.

## USB overlay

The Rav Zvi USB Overlay Fix is a **separate KPM package** in the repository. Once installed, the main Royal Road Kindle Tools package does not bundle, stage, reinstall, or reapply it during updates. Existing USB overlay files and system changes are left untouched.

## Dropbox

Dropbox has two active upload paths, and neither requires a visible Dropbox launcher in the Kindle Documents library:

- **Automatic KPP reports:** the probe sends an initial waiting-state report after about one minute, a follow-up at about two minutes, and a report as soon as WebReader first sees a visible Royal Road URL. A page-text success also triggers a report. Failed launch attempts are retried at one-minute intervals, up to three attempts for each trigger. `KPP-WebKit-Process-Check` saves each report locally first, then calls the private helper at `/mnt/us/.royalroadtools/dropbox-uploader/dropbox-auto-upload.sh`. Uploads use the saved refresh-token authorization and add a timestamped copy to the configured Dropbox folder. The manual launcher remains available for on-demand snapshots.
- **Manual KOReader uploads:** the separate **Dropbox for KOReader** plugin lets you browse Kindle storage, select files, confirm the upload, and send them to Dropbox. It also provides the one-file `Upload to Dropbox` action in KOReader's long-press **Open with…** menu. This is manual and does not scan folders or upload automatically.

Both paths use the same private credential file, `Documents/.royalroadtools/dropbox-uploader.conf`. The main Royal Road Kindle Tools package owns the automatic uploader and one-time configuration importer under `/mnt/us/.royalroadtools/dropbox-uploader/`, outside Documents. There is no separate Dropbox KPM package. KPM Update All uninstalls the obsolete `dropbox-test-uploader` package, removes its old setup/test launchers and helpers, and restores the two required helpers from the core package. It preserves the shared credential file and the KOReader plugin.

#### One-time Dropbox authorization

Dropbox sign-in is performed on the **Windows PC**, not on the Kindle. Download `Dropbox-PC-Setup.zip` from the latest GitHub release, extract it, and double-click `Dropbox-PC-Authorize.cmd`.

On the first run, the PC helper opens Dropbox in your normal Windows browser. Sign in and approve access there, then copy the one-time authorization code Dropbox displays and paste it into the PowerShell window. The helper exchanges the code using PKCE and requests offline access. It stores the refresh token in the current Windows user's LocalAppData folder with user-only Windows permissions. Later runs reuse that saved authorization and do not ask you to sign in again.

The helper starts a temporary, one-use download page on the PC. On the Kindle, open the printed local URL in the Browser, enter the six-digit PIN shown in PowerShell, and download `dropbox-uploader.txt`. The PC and Kindle must be on the same private Wi-Fi network. This temporary transfer uses local HTTP, so use it only on a trusted private network, never public Wi-Fi. If Windows Firewall asks, allow PowerShell on private networks only.

The one-time importer is retained privately at `/mnt/us/.royalroadtools/dropbox-uploader/Dropbox-Setup.sh`; it stores the credentials securely and removes the downloaded transfer file after a successful import. No repeated sign-in is needed while the saved refresh token remains valid.

## Optional Batch Preparation

Batch Preparation is not part of the regular KPM package. Its optional repair script, patch helper, and compressed archive remain in `optional/batch-prepare/` in the repository only. They are not installed to Kindle Documents. An already-installed KOReader plugin is left untouched.
The core KPM package no longer builds or ships the unused safe-stop `kppmod` replacement binary. The WebView probe installer writes only to the SDK source store and defers activation until the next normal KPP Mods start; it leaves the live runtime cache untouched.
