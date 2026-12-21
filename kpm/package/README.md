# Royal Road Kindle Tools — KPM package

This package installs the maintenance and diagnostic launchers in Documents, plus a staged **Install-KPP-Mods** launcher until the upstream SDK and KPP Mods packages are installed. It also maintains a private version-report helper, the private Dropbox automatic-upload support, the KPM-managed ScreenLockPin plugin, and the separate manual Dropbox KOReader file-browser plugin.

## Installed launchers

- **KPM-Update-All** — repository refresh, package upgrade, cleanup, and version report.
- **KPP-WebKit-Process-Check** — read-only process/WebKit and X11 window-owner check, with automatic Dropbox report upload. When present, the same report also includes the SDK-ready/completion markers and the last 80 lines of the private KPP Mods setup log, with sensitive-looking lines suppressed.
- **RR-Probe-Runtime-Diagnostic** — one-time read-only comparison of the probe in the SDK source store, active runtime cache and live browser processes, plus the broker's current enabled/available state. Automatically uploads its report to Dropbox and removes its launcher only after upload confirmation.
- **KPP-State-Recovery-Diagnostic** — one-time read-only check of the `kppmods` opkg registration, SDK core files and backup, runtime cache, Upstart jobs, browser processes, recovery watchdog/rollback state and recent crash messages. Automatically uploads to `/Kindle tests`; it does not repair, activate or restart anything.
- **Install Royal Road Content Diagnostic** — one-time source-store-only installer for the verified r4 probe. It does not activate KPP Mods, change extension settings or restart either browser process.
- **Install-KPP-Mods** — two-stage setup. The first tap prepares the eInk SDK only. A separate second tap installs KPP Mods; the upstream package post-install hook then activates it and restarts KPP. The temporary launcher removes itself after successful installation.

The first tap downloads and runs the official eInk SDK bootstrap from a pinned upstream repository snapshot. It checks the Kindle's ARM hard-float ABI, exact firmware 5.18.1.1.1, mounted userstore, at least 160 MiB free on userstore when the SDK is absent, and at least 32 MiB free on `/var/local` for the later KPP Mods runtime cache. It writes a private log at `Documents/.royalroadtools/kppmods-setup.log` and a hidden SDK-ready marker. It also activates the SDK's temporary command links for the current boot. **This first stage does not install KPP Mods or restart KPP.**

After the SDK-ready message, a second deliberate tap installs the pinned upstream KindleHF package `kppmods 2.0.0+git.r32.172e9a9-r1` from the same immutable snapshot. The package index supplies the SHA-256 values opkg uses to verify the KPP Mods package and its `toolchain-libstdcpp` dependency. If a different KPP Mods version is already installed, the launcher stops without upgrading or replacing it. If the SDK-ready marker was created before a reboot, the second stage reactivates the SDK's temporary command links before using opkg.

**Important: the upstream KPP Mods package runs `kppmods-start` from its automatic post-install hook. That means a new installation activates KPP Mods and restarts KPP as part of installation; it clears browser navigation history.** The launcher first starts a detached worker, then that worker warns immediately before installation. This mirrors the upstream launcher's use of a detached session so the KPP restart does not terminate the setup process before it can record the result. Do not start the second stage while you need to preserve an open browser session. If the exact reviewed package is already installed, the second stage verifies it and does not request another KPP restart. The package also installs a separate `kppmods.sh` scriptlet for manual activation after a future reboot. No automatic boot integration is configured by this project.

A failed SDK setup leaves the launcher in place and does not attempt a destructive rollback; the official bootstrap can be rerun to repair its seed-package setup. If package installation is interrupted, inspect the private log before retrying: the worker records the outcome, and the launcher detects the exact package if it was already installed rather than deliberately reinstalling it. Upstream documents that its active `mntus` wrapper and Upstart overlay live in RAM, so a normal Kindle restart clears those active overlays, but the SDK and installed package remain on userstore. Upstream also documents that there is no package rollback command. Uninstalling Royal Road Kindle Tools does not remove the eInk SDK or KPP Mods.

The KPP native bridge exporter, Hermes bundle exporter, and USB screen inspector are retired. Their launchers and known output files are removed from existing installations. The Rav Zvi USB Overlay Fix remains a separate optional KPM package; the core package does not install or reapply it.

## Royal Road Content Diagnostic

The optional ARMHF KPP Mods extension is displayed in Settings → Extensions as **Royal Road Content Diagnostic** (internal ID `royalroad-webview-probe`). It runs in KPPMainApp and WebReader. It checks every 2.5 seconds for a visible Royal Road WebView and continues while its host process remains alive, unless required APIs are missing or it captures a usable page-text sample. The first waiting-state report after about one minute is **not** a scan timeout.

For diagnosis, it records the full URI whenever one of up to eight tracked WebKit views changes navigation. Each URI is capped at 4096 bytes and has an explicit truncation indicator. Identical URLs are not repeatedly logged, so the temporary runtime log does not fill with duplicate snapshots. The records include visibility, mapping, view dimensions, and whether the host matched `royalroad.com`. Full paths, query strings and fragments are included. **Full URLs may contain private identifiers or sensitive query parameters**, so Dropbox reports from this version should be treated as sensitive. The separate raw process collector still does not read process memory, command lines, environment variables, cookies, browser databases, HTML or page text.

The monitor automatically uploads an initial waiting-state report at about 60 seconds and a follow-up report at about 120 seconds. If the follow-up uploader cannot start, it retries at the next minute, up to three attempts. As soon as WebReader sees a visible, mapped Royal Road URL, it also queues a URL report immediately—even if the chapter text has not finished loading—and retries a failed launch once per minute, up to three attempts. If the probe captures a usable Royal Road page-text sample first, it sends a success report immediately instead. You no longer need to run **KPP-WebKit-Process-Check** manually to obtain these reports; the launcher remains available for an on-demand snapshot.

The one-time **RR-Probe-Runtime-Diagnostic** launcher is separate from the native monitor. It compares the SDK source-store manifest and module hash against the active immutable runtime-cache copy, queries the live broker's `kppmod list` enabled/available state, and inspects the exact shared-library path, SHA-256 and embedded RRWVPROBE version marker mapped into each running KPPMainApp/WebReader process. It also includes redacted current-process probe status records. The report uploads automatically to `/Kindle tests`; it does not change settings or files, rebuild the cache, or restart KPP. It removes the visible launcher only after Dropbox confirms the upload.

When a visible Royal Road view is identified, the extension prefers the `.chapter-content` element and falls back to body text. A successful sample is limited to 768 UTF-8 bytes. The module never executes JavaScript or modifies the DOM, and it does not call unverified JavaScript-return APIs.

The one-time **Install-RR-WebView-Probe** launcher is included in this package again. It verifies the private r4 payload and installs the probe manifest and native module into the SDK source store at `/mnt/us/.eink-sdk/usr/lib/kppmods/extensions/royalroad-webview-probe`. It stages files outside the KPP Mods extension scan directory, verifies the copied files, and atomically replaces the previous source-store copy while preserving it for rollback if installation fails.

**This installer is source-store-only.** It does not call the KPP Mods command or startup helper, modify `disabled.json`, change the extension's enabled/disabled setting, access the active runtime cache, or restart KPPMainApp/WebReader. A successful install writes a completion marker with the native SHA-256 hash and removes the one-time launcher. KPM checks that marker against the current source-store manifest and module before suppressing the launcher on later updates.

Run **Install-RR-WebView-Probe** once after KPM Update All installs the new package. The existing enabled/disabled choice is preserved. The new r4 source will be picked up at the next normal KPP Mods startup; this installer does not force that startup and does not claim that r4 is already active in the current runtime. After a normal KPP Mods startup, use **RR-Probe-Runtime-Diagnostic** to confirm the source-store and active-runtime versions.

Open the Royal Road chapter inside KPP's **WebReader**, not the separate native Kindle browser. Once the new runtime has started, leave the chapter open for at least two minutes. The initial and follow-up reports, plus a report on first Royal Road navigation, upload automatically through the existing private Dropbox helper.

## KPP State and Recovery Diagnostic

The **KPP-State-Recovery-Diagnostic** launcher is intended for a Kindle where KPP Mods appears to have disappeared after a crash or restart. It checks the package-manager registration for `kppmods` separately from the SDK core files, the private core backup, the active runtime cache, KPPMainApp/WebReader Upstart and process state, the independent recovery watchdog, last-known-good/pending rollback files, and recent relevant crash records. It redacts probe URL and page-sample values and uploads one report to `/Kindle tests`.

This collector is strictly read-only. It does not run package install/removal, enable/disable/reload extensions, prepare the runtime cache, run the KPP Mods startup helper, control Upstart jobs, or reboot. It writes only its report and upload bookkeeping under the private Royal Road Tools directory. It removes its launcher only after Dropbox confirms upload; failed uploads leave the launcher available. The report distinguishes a missing package registration from missing core files and from a stopped or unhealthy KPP service. A backup archive of core files alone cannot restore a deleted opkg registration.

**Do not enable the Royal Road Content Diagnostic again while its activation crash is unresolved.** KPP Mods applies an extension-enable action by activating the new extension state and restarting the app-manager/browser jobs. A faulty native module can therefore crash the Kindle interface during the enable operation itself. Collect the state report first; do not use the native extension as a recovery or diagnostic tool.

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
