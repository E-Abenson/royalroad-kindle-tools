# Royal Road Kindle Tools — KPM package

This package installs the maintenance and diagnostic launchers in Documents, plus a staged **Install-KPP-Mods** launcher until the upstream SDK and KPP Mods packages are installed. It also maintains a private version-report helper, the private Dropbox automatic-upload support, the KPM-managed ScreenLockPin plugin, and the separate manual Dropbox KOReader file-browser plugin.

## Installed launchers

- **KPM-Update-All** — repository refresh, package upgrade, cleanup, and version report.
- **KPP-WebKit-Process-Check** — read-only process/WebKit and X11 window-owner check, with automatic Dropbox report upload. When present, the same report also includes the SDK-ready/completion markers and the last 80 lines of the private KPP Mods setup log, with sensitive-looking lines suppressed.
- **Install-KPP-Mods** — two-stage setup. The first tap prepares the eInk SDK only. A separate second tap installs KPP Mods; the upstream package post-install hook then activates it and restarts KPP. The temporary launcher removes itself after successful installation.

The first tap downloads and runs the official eInk SDK bootstrap from a pinned upstream repository snapshot. It checks the Kindle's ARM hard-float ABI, exact firmware 5.18.1.1.1, mounted userstore, at least 160 MiB free on userstore when the SDK is absent, and at least 32 MiB free on `/var/local` for the later KPP Mods runtime cache. It writes a private log at `Documents/.royalroadtools/kppmods-setup.log` and a hidden SDK-ready marker. It also activates the SDK's temporary command links for the current boot. **This first stage does not install KPP Mods or restart KPP.**

After the SDK-ready message, a second deliberate tap installs the pinned upstream KindleHF package `kppmods 2.0.0+git.r32.172e9a9-r1` from the same immutable snapshot. The package index supplies the SHA-256 values opkg uses to verify the KPP Mods package and its `toolchain-libstdcpp` dependency. If a different KPP Mods version is already installed, the launcher stops without upgrading or replacing it. If the SDK-ready marker was created before a reboot, the second stage reactivates the SDK's temporary command links before using opkg.

**Important: the upstream KPP Mods package runs `kppmods-start` from its automatic post-install hook. That means a new installation activates KPP Mods and restarts KPP as part of installation; it clears browser navigation history.** The launcher first starts a detached worker, then that worker warns immediately before installation. This mirrors the upstream launcher's use of a detached session so the KPP restart does not terminate the setup process before it can record the result. Do not start the second stage while you need to preserve an open browser session. If the exact reviewed package is already installed, the second stage verifies it and does not request another KPP restart. The package also installs a separate `kppmods.sh` scriptlet for manual activation after a future reboot. No automatic boot integration is configured by this project.

A failed SDK setup leaves the launcher in place and does not attempt a destructive rollback; the official bootstrap can be rerun to repair its seed-package setup. If package installation is interrupted, inspect the private log before retrying: the worker records the outcome, and the launcher detects the exact package if it was already installed rather than deliberately reinstalling it. Upstream documents that its active `mntus` wrapper and Upstart overlay live in RAM, so a normal Kindle restart clears those active overlays, but the SDK and installed package remain on userstore. Upstream also documents that there is no package rollback command. Uninstalling Royal Road Kindle Tools does not remove the eInk SDK or KPP Mods.

The KPP native bridge exporter, Hermes bundle exporter, and USB screen inspector are retired. Their launchers and known output files are removed from existing installations. The Rav Zvi USB Overlay Fix remains a separate optional KPM package; the core package does not install or reapply it.

There is currently **no working KPP page-text reader** in this package. The same-tab test was implemented as a JavaScript bookmarklet, but tapping JavaScript bookmarks in this Kindle browser does not execute them. The bookmarklet installer has therefore been removed. The previous offscreen WebKit experiment is retired too because it used a separate browser session and did not share the signed-in KPP session.

The native and Hermes investigations have not found a supported read-only interface for the active page's DOM, HTML, or text. KPP's `getLastOpenPage` returns history metadata. Its `invokeAction` property routes through a `ChromeInvoke` action-dispatch path, but its accepted payload and any page-reading capability remain unverified. No guessed action payloads are sent.

## Latest test result and next step

The December 3, 2026 process report found `libwebkitgtk-1.0.so.0.7.2` mapped in four processes: `pillowd`, `webreader`, `mesquite`, and `KPPMainApp`. No `PlugWebView` process appeared. This means that merely finding WebKit loaded is not enough to identify the active Royal Road renderer.

The next test updates the existing **KPP-WebKit-Process-Check** launcher in place. It will also query the X11 window manager's `_NET_CLIENT_LIST` and `_NET_ACTIVE_WINDOW`, then retrieve only each window's `_NET_WM_PID` and `WM_CLASS`. It joins the window PID to the process name, executable, and WebKit mapping. It deliberately does not read window titles, URLs, page content, command lines, environment variables, or process memory. If `xprop` or the window-manager properties are unavailable, it records that and stops.

Run the same launcher while a normally accessible Royal Road chapter is open in KPP. It overwrites the same local `Documents/KPP-WebKit-Process-Check.txt` report; no extra Kindle icon or visible upload launcher is added. Once the local report has been saved, the launcher calls the hidden reusable Dropbox helper and uploads a timestamped copy to the folder in the existing private config (currently `/Kindle tests`). Each upload uses Dropbox add/autorename mode, so previous reports are not overwritten. If upload fails or Dropbox is not configured, the report remains on the Kindle and the launcher displays a warning. The helper refreshes the saved authorization automatically; no repeated sign-in is needed. A window-owner match identifies the top-level KPP window process, not a DOM-reading API. The result will guide the next offline static inspection.

KPM Update All removes retired launchers and generated files listed in deployment-policy.tsv, plus obsolete browser experiments and known package-cache remnants. It preserves KPP-WebKit-Process-Check, unrelated bookmarks, browser data, books, and EPUBs.

## KPP Mods safety and recovery

The upstream KPP Mods build guide lists `kindlehf` against firmware **5.18.1.1.1**, matching the firmware reported by this Kindle. This confirms the intended build target, not that every native extension is guaranteed to work on every device. The setup is split into two taps to avoid installing the SDK and activating KPP Mods in one step.

The first tap only prepares the eInk SDK/opkg base. It does **not** install KPP Mods or restart KPP. Once the launcher reports that the SDK is ready, a second deliberate tap installs the KPP Mods package. **That second step automatically activates KPP Mods and restarts KPP inside the upstream package's post-install hook; browser navigation history is cleared.** The launcher warns and displays `KPP WILL RESTART` before starting that step. Do not use the second tap while you need to preserve an open browser session.

If stage 1 fails, the launcher remains in Documents and records details in `Documents/.royalroadtools/kppmods-setup.log`. The SDK bootstrap is designed to check its seed-package state and can be rerun, but this project does not claim an automatic rollback of a partially installed SDK. If stage 2 fails or is interrupted by the KPP restart, inspect the same private log before retrying. The launcher checks whether the exact reviewed KPP Mods version is already installed and avoids deliberately reinstalling it.

The upstream runtime uses temporary RAM overlays for its `mntus` wrapper and Upstart jobs. A normal Kindle restart clears those active overlays, but it does **not** uninstall the SDK or KPP Mods package from userstore. The package also installs a separate `kppmods.sh` launcher for manual activation after a future reboot; this project does not configure automatic boot startup. Upstream does not provide a general package rollback command. Uninstalling Royal Road Kindle Tools does not remove the eInk SDK or KPP Mods.

## Automatic cleanup

The installed/retired inventory exists in one `deployment-policy.tsv` file. The installer and updater use that same list, and CI rejects retired launchers if they return. After KPM upgrades the core package, the currently running updater invokes the newly installed cleanup-only mode, so the first run applies the new cleanup rules. There is no extra cleanup helper, queue, completed-items ledger, or cleanup log. Books, EPUBs, browser data, unrelated bookmarks, and the KPP WebKit process-check launcher are preserved.

Only a brief cleanup count is added to the ordinary `KPM-Update-All.log`.

## USB overlay

The Rav Zvi USB Overlay Fix is maintained as a separate KPM package. It is not bundled or staged by this package, and routine Royal Road Kindle Tools upgrades do not reinstall or reapply it. Any already-installed USB overlay remains untouched.

## Dropbox support and KOReader plugin

The read-only KPP process-check launcher saves its report locally and then calls the private uploader at `/mnt/us/.royalroadtools/dropbox-uploader/dropbox-auto-upload.sh`. The core Royal Road Kindle Tools package installs both executable helpers under `/mnt/us/.royalroadtools/dropbox-uploader/`, outside Documents and the Kindle library. The separate legacy Dropbox KPM add-on is retired.

KPM Update All uninstalls the old `dropbox-test-uploader` KPM package, removes setup/test scripts from both the visible Documents root and the former hidden Documents subfolder, then restores the two required helpers outside Documents. It preserves `Documents/.royalroadtools/dropbox-uploader.conf`, which is shared by the automatic uploader and KOReader plugin. No Dropbox setup or test launcher is installed in Documents.

The manual **Dropbox for KOReader** extension is installed at `/mnt/us/koreader/plugins/dropbox.koplugin`. Open **Tools → More tools → Dropbox → Browse and upload files** to select files and upload them with confirmation. The plugin also supplies the one-file **Upload to Dropbox** action in KOReader's long-press **Open with…** menu. It leaves local originals untouched and does not scan folders or upload files automatically.

## Optional Batch Preparation

The repair launcher and source archive are retained in `optional/batch-prepare/` in the repository only. A previously installed KOReader plugin is not removed or changed.
