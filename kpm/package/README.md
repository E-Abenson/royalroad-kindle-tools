# Royal Road Kindle Tools — KPM package

This package installs the maintenance and diagnostic launchers in Documents, plus a one-time **Install-KPP-Mods** setup launcher until the upstream SDK and KPP Mods packages are installed. It also maintains a private version-report helper, the private Dropbox automatic-upload support, the KPM-managed ScreenLockPin plugin, and the separate manual Dropbox KOReader file-browser plugin.

## Installed launchers

- **KPM-Update-All** — repository refresh, package upgrade, cleanup, and version report.
- **KPP-WebKit-Process-Check** — read-only process/WebKit and X11 window-owner check, with automatic Dropbox report upload.
- **Install-KPP-Mods** — one-time, explicit setup of the upstream eInk SDK/opkg base and upstream `kppmods` package. It removes its own Documents icon after success and is not re-created by later KPM updates.

The setup launcher downloads and runs the official eInk SDK bootstrap, then installs `kppmods` from the upstream KindleHF package feed. It writes a private log at `Documents/.royalroadtools/kppmods-setup.log`. It does **not** activate KPP Mods. The upstream package adds its own **KPP Mods** scriptlet; tapping that scriptlet is a separate action because activation restarts KPP and clears navigation history. Save any open Kindle activity before choosing to activate it. The existing KPP Mods installation is not removed by uninstalling Royal Road Kindle Tools.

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

## Dropbox support and KOReader plugin

The read-only KPP process-check launcher saves its report locally and then calls the private uploader at `Documents/.royalroadtools/dropbox-uploader/dropbox-auto-upload.sh`. The separate KPM support package maintains this helper and the one-time configuration importer under the hidden `.royalroadtools/dropbox-uploader/` directory.

KPM Update All migrates an older `Dropbox-Setup.sh` into that private directory and removes the visible Dropbox setup/test scripts, setup log, and loose transfer files. It preserves `Documents/.royalroadtools/dropbox-uploader.conf`, which is shared by the automatic uploader and KOReader plugin. There is no Dropbox setup or test launcher in Documents.

The manual **Dropbox for KOReader** extension is installed at `/mnt/us/koreader/plugins/dropbox.koplugin`. Open **Tools → More tools → Dropbox → Browse and upload files** to select files and upload them with confirmation. The plugin also supplies the one-file **Upload to Dropbox** action in KOReader's long-press **Open with…** menu. It leaves local originals untouched and does not scan folders or upload files automatically.

## Optional Batch Preparation

The repair launcher and source archive are retained in `optional/batch-prepare/` in the repository only. A previously installed KOReader plugin is not removed or changed.
