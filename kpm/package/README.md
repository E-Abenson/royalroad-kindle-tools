# Royal Road Kindle Tools — KPM package

This package installs the maintenance and diagnostic launchers in Documents, plus a staged **Install-KPP-Mods** launcher until the upstream SDK and KPP Mods packages are installed. It also maintains a private version-report helper, the private Dropbox automatic-upload support, the KPM-managed ScreenLockPin plugin, and the separate manual Dropbox KOReader file-browser plugin.

## Installed launchers

- **KPM-Update-All** — repository refresh, package upgrade, cleanup, and version report.
- **KPP-WebKit-Process-Check** — read-only process/WebKit and X11 window-owner check, with automatic Dropbox report upload. When present, the same report also includes the SDK-ready/completion markers and the last 80 lines of the private KPP Mods setup log, with sensitive-looking lines suppressed.
- **Install-KPP-Mods** — two-stage setup. The first tap prepares the eInk SDK only. A separate second tap installs KPP Mods; the upstream package post-install hook then activates it and restarts KPP. The temporary launcher removes itself after successful installation.
- **Install-RR-WebView-Probe** — one-time installation of an optional native WebView inventory extension. It is installed into KPP Mods as **disabled**, and the installer verifies that state before removing its Documents icon. It does not enable the module or intentionally restart KPP.

The first tap downloads and runs the official eInk SDK bootstrap from a pinned upstream repository snapshot. It checks the Kindle's ARM hard-float ABI, exact firmware 5.18.1.1.1, mounted userstore, at least 160 MiB free on userstore when the SDK is absent, and at least 32 MiB free on `/var/local` for the later KPP Mods runtime cache. It writes a private log at `Documents/.royalroadtools/kppmods-setup.log` and a hidden SDK-ready marker. It also activates the SDK's temporary command links for the current boot. **This first stage does not install KPP Mods or restart KPP.**

After the SDK-ready message, a second deliberate tap installs the pinned upstream KindleHF package `kppmods 2.0.0+git.r32.172e9a9-r1` from the same immutable snapshot. The package index supplies the SHA-256 values opkg uses to verify the KPP Mods package and its `toolchain-libstdcpp` dependency. If a different KPP Mods version is already installed, the launcher stops without upgrading or replacing it. If the SDK-ready marker was created before a reboot, the second stage reactivates the SDK's temporary command links before using opkg.

**Important: the upstream KPP Mods package runs `kppmods-start` from its automatic post-install hook. That means a new installation activates KPP Mods and restarts KPP as part of installation; it clears browser navigation history.** The launcher first starts a detached worker, then that worker warns immediately before installation. This mirrors the upstream launcher's use of a detached session so the KPP restart does not terminate the setup process before it can record the result. Do not start the second stage while you need to preserve an open browser session. If the exact reviewed package is already installed, the second stage verifies it and does not request another KPP restart. The package also installs a separate `kppmods.sh` scriptlet for manual activation after a future reboot. No automatic boot integration is configured by this project.

A failed SDK setup leaves the launcher in place and does not attempt a destructive rollback; the official bootstrap can be rerun to repair its seed-package setup. If package installation is interrupted, inspect the private log before retrying: the worker records the outcome, and the launcher detects the exact package if it was already installed rather than deliberately reinstalling it. Upstream documents that its active `mntus` wrapper and Upstart overlay live in RAM, so a normal Kindle restart clears those active overlays, but the SDK and installed package remain on userstore. Upstream also documents that there is no package rollback command. Uninstalling Royal Road Kindle Tools does not remove the eInk SDK or KPP Mods.

The KPP native bridge exporter, Hermes bundle exporter, and USB screen inspector are retired. Their launchers and known output files are removed from existing installations. The Rav Zvi USB Overlay Fix remains a separate optional KPM package; the core package does not install or reapply it.

## Passive KPP WebView inventory extension

The KPM package carries a versioned ARMHF KPP Mods extension named **Royal Road WebView Probe**. KPM Update All stages its payload privately and restores the one-time **Install-RR-WebView-Probe** launcher only when the installed probe version is older. Run that launcher when it appears. It checks KPP Mods health, writes the extension ID to the persistent disabled set before replacing the module in the SDK source store, refreshes the runtime cache without running reconciliation or deliberately restarting KPP, verifies that the new extension is listed as disabled, records its installed version, and removes its Documents launcher. Regular KPM updates do not reinstall the probe once the current version is recorded.

The extension is deliberately **not enabled automatically**. It is a native module in KPPMainApp's process, and a native crash cannot be isolated from the host process. Probe v2 performs a bounded, passive GTK widget-tree inventory. It prefers `gtk_container_forall()`, which includes internal GTK children, and falls back to `gtk_container_get_children()` only when necessary. It reports the traversal method, actual WebKit GType name, and a bounded census of GTK widget classes. It does not call WebKit's script-execution functions or read the current page's URL, title, cookies, HTML, DOM, or text. It logs a line prefixed `RRWVPROBE v2`.

After the installer succeeds, enable **Royal Road WebView Probe** under KPP Mods Settings → Extensions. After any probe update, enable it again there to activate the replacement module. Enabling it may reload KPP and clear the current browser navigation position, so reopen the Royal Road chapter afterwards. Allow the bounded scan up to three minutes, then run the existing **KPP-WebKit-Process-Check** launcher once. The report collects `RRWVPROBE` lines from the system log, the live KPP Mods native-diagnostic files under `/var/run/kppmods/native/` for the current KPPMainApp PID, and the summary from `kppmod status`. The report is uploaded through the existing private Dropbox helper to the configured destination.

Probe v2 still does **not** retrieve page text. Its fuller widget traversal and type census should establish whether the earlier zero-view result was caused by GTK's internal-child omission or whether the relevant page view is hosted elsewhere. Only after a live WebKit object is identified will we consider a read-only page-text call with a verified function signature; no guessed function signature is invoked in this pass.

There is currently **no working KPP page-text reader** in this package. The same-tab test was implemented as a JavaScript bookmarklet, but tapping JavaScript bookmarks in this Kindle browser does not execute them. The bookmarklet installer has therefore been removed. The previous offscreen WebKit experiment is retired too because it used a separate browser session and did not share the signed-in KPP session.

The native and Hermes investigations have not found a supported read-only interface for the active page's DOM, HTML, or text. KPP's `getLastOpenPage` returns history metadata. Its `invokeAction` property routes through a `ChromeInvoke` action-dispatch path, but its accepted payload and any page-reading capability remain unverified. No guessed action payloads are sent.

## Latest test result and next step

The latest Kindle runtime report confirms that KPP Mods is active: Upstart reports `start/running`, the broker health check returns `ready=true`, and `NATIVE_PROBE_PREREQUISITE=ready`. The same report shows that KPPMainApp maps the Kindle's GTK and WebKit libraries.

The package also installs the optional native WebView probe described above. Its module is packaged separately and remains disabled until you enable it in KPP Mods Settings → Extensions.

The probe is built for ARMv7 hard-float in GitHub Actions; no compiler, Python, or runtime compilation is needed on the Kindle. Once KPM Update All has copied its one-time installer, run **Install-RR-WebView-Probe**, then deliberately enable the extension. After reopening the chapter and allowing the scan to finish, use **KPP-WebKit-Process-Check** once to upload the result through the existing private Dropbox helper.

A window-owner match identifies the active X11 client process. It does not establish that a DOM-reading API exists; the matching executable and libraries will guide the next offline static inspection.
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
