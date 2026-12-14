# Architecture and staged test plan

## Goal

Investigate whether the Kindle's built-in KPP browser can read text from a page it has already rendered, without changing the browser application, reading process memory, or bypassing site access controls. The longer-term goal is a user-controlled offline copy of pages that are normally accessible to the user. This project is not an anti-bot bypass or a story downloader.

## Confirmed device facts

- Kindle firmware last reported: 5.18.1.1.1.
- The built-in browser can open Royal Road chapters.
- A separate Kindle-side WebKit request received HTTP 403 / Cloudflare challenge content.
- The KPP browser service exposes getter-only `getLastOpenPage` and `getAllSettings` properties, plus a write/action-style `invokeAction` property.
- `getLastOpenPage` returns the latest history row (title, URL, date), not the current page's HTML or text.
- The native `invokeAction` callback forwards its string through the ChromeBar `ChromeInvoke` action-dispatch path. Its accepted payload remains unverified, and this does not establish a JavaScript-evaluation or page-content API. No guessed payload has been sent.

## Completed native and JavaScript inspection

The native KPP executable exposes history, bookmarks, URL navigation, settings, and browser chrome operations. The inspected native bridge did not reveal a supported read-only page-text method.

The inspected Hermes bundle uses `BrowserDataProvider` for history, bookmarks, and navigation. It did not reveal a JavaScript-facing method that returns the active page's body text, HTML, or DOM.

These are scoped negative findings. They do not prove that an internal browser component cannot access its own DOM, but no supported KPP extension or invocation route for doing so has been established.

## Current page-text status — bounded dual-process diagnostic pending device confirmation

Two approaches have been investigated and retired:

- **Offscreen WebKit capture:** reopened the last-known URL in a separate browser instance. It did not share the active KPP session and could receive HTTP 403 / Cloudflare challenge content. It did not test the already-open tab.
- **Same-tab bookmarklet:** installed a JavaScript bookmark intended to inspect the currently displayed DOM. The user has already established that tapping JavaScript bookmarks in this Kindle KPP browser does not execute them. The bookmarklet approach therefore cannot be used as a test or as an installation feature and has been removed.

Static inspection of the native `invokeAction` callback shows that it forwards an action string through the `ChromeInvoke` / ChromeBar dispatch path. It is not a documented arbitrary-JavaScript interface, and there is no demonstrated result channel for returning page text. Its accepted payload remains unknown; no guessed values have been sent.

The native KPP Mods probe is now a same-tab diagnostic candidate, but it has not yet captured a chapter sample. The next package targets both supported KPP Mods processes; a device report must confirm which process sees the visible Royal Road WebView before treating capture as working. There is still no chapter exporter.

## Latest process-check result — December 3, 2026

The user ran `KPP-WebKit-Process-Check` on the evening of December 3; the report records generation at 20:42:44 and was uploaded to Dropbox on December 4. It found four relevant processes, all with `libwebkitgtk-1.0.so.0.7.2` mapped:

- `pillowd` — `/usr/bin/pillowd`
- `webreader` — `/usr/bin/webreader`
- `mesquite` — `/usr/bin/mesquite`
- `KPPMainApp` — `/app/bin/KPPMainAppV2`

No process named `PlugWebView` appeared. Since the same WebKit library is mapped in all four processes, library presence alone does not identify the owner of the open Royal Road page. The report is useful: it rules out the earlier simple interpretation that only KPPMainApp has WebKit mapped, but it does not yet tell us which process owns the visible KPP browser window.

## Implemented next test — correlate KPP windows with process IDs

The existing `KPP-WebKit-Process-Check.sh` launcher now calls a private native ARMHF helper at `/mnt/us/.royalroadtools/bin/kpp-x11-active-window`. It is installed by the core KPM package and does not add a visible Kindle Library item or a separate uploader.

The helper opens the Kindle X display `:0` and reads only the root `_NET_ACTIVE_WINDOW` property (falling back to X input focus), then `_NET_WM_PID` and `WM_CLASS` on that window and its ancestors as needed. It never requests window titles or page/browser data. The launcher joins the PID to the existing `/proc` process inventory, then saves and uploads the report using the existing private Dropbox helper at `/mnt/us/.royalroadtools/dropbox-uploader/dropbox-auto-upload.sh`. It does not navigate, reload, send input, write LIPC properties, send LIPC events, or inspect process memory. The only LIPC-backed operation retained by the diagnostic is the read-only KPP Mods health check.

The ARMv7 hard-float executable is built during the GitHub Actions package build. It is position-independent, uses the Kindle's existing `libX11.so.6`, and does not require a Kindle-side compiler or Python. CI checks the ELF architecture, hard-float ABI, dynamic interpreter, single runtime dependency, and unresolved X11 symbols.

The next device run is the existing `KPP-WebKit-Process-Check` launcher, with a normally accessible Royal Road chapter open in KPP. This should identify the active window owner process if the Kindle X server exposes the standard properties. A PID match identifies the X11 client process only; it does not by itself prove that a DOM-reading API exists.
## Safety and access limits

- Do not write LIPC properties or send events during static inspection.
- Do not send guessed values to `com.lab126.kppbrowser.invokeAction`.
- Do not inspect process memory, cookies, authenticated storage, or runtime browser history.
- Do not issue network requests as part of the in-page DOM test.
- Stop on an access-denial or challenge page; do not attempt CAPTCHA or proof-of-work circumvention.
- Do not suggest JavaScript bookmarks as a trigger for this KPP browser.
- Do not invoke undocumented Chrome actions or LIPC payloads on the device.

## Future stages

1. Continue static inspection for a KPP-supported trigger or extension point that reaches the active browser view.
2. Verify its accepted inputs and output path from the implementation; do not send trial payloads to the device.
3. If a read-only page-text capability is identified, build a small test with visible progress and an explicit result before designing a local chapter exporter.
4. Validate completeness on a chapter the user can access normally before considering EPUB creation.

## Diagnostic report upload convention

Future diagnostic launchers should save their local report completely and atomically before attempting upload. They should then call the installed private helper at `/mnt/us/.royalroadtools/dropbox-uploader/dropbox-auto-upload.sh`, passing the local file path and a safe timestamped remote filename. The helper reuses `Documents/.royalroadtools/dropbox-uploader.conf` and keeps its scripts and temporary files outside the library, refreshes the OAuth access token without interactive sign-in, and uploads to the configured KPM destination with add/autorename semantics. It never deletes the local report. A missing helper, invalid configuration, or upload failure must be reported clearly and must leave the local report available. The helper is bundled in the core Royal Road Kindle Tools package, so diagnostic launchers do not duplicate OAuth or upload code. KPM Update All uninstalls the retired `dropbox-test-uploader` add-on and restores the helper from the core package; setup/test launchers and logs are not left in the visible Documents library.

## Cleanup and versions

There is no separate cleanup launcher. Retired-artifact cleanup is built into KPM-Update-All and runs after a successful package upgrade. It removes both failed page-text experiments, including the bookmarklet launcher and its marker-bearing bookmark, while preserving unrelated browser bookmarks and data.

Cleanup is limited to fixed retired files and narrow generated-file patterns. Books, EPUBs, browser history, bookmarks, other browser data, the USB overlay, and unrelated user files are left alone.

Kindle-Version-Report.txt is regenerated after successful Update All and successful plugin repair.

## 2026-12-08 — investigation of the zero-WebView probe result

The uploaded KPP runtime snapshot from 13:03:49 shows that the native probe is loaded in KPPMainApp PID 30811, the process maps `libwebkitgtk-1.0.so.0.7.2`, the WebKit type and several WebKit/DOM symbols are present, and KPP Mods is healthy. The probe nevertheless reported `windows=4 widgets=507 webkit_views=0 truncated=no`. Its active X11 window owner at collection time was `blanket` PID 3301, so that snapshot does not prove the Royal Road browser window was foregrounded when the report was taken.

Source review found that probe v1 traversed containers exclusively with `gtk_container_get_children()`. GTK documents that this returns non-internal children only; GTK also provides `gtk_container_forall()` to enumerate internal children. Thus the v1 zero-view result was a possible false negative, not evidence that the entire GTK tree lacked WebKit. The existing scan also did not report the registered WebKit GType name or a census of encountered widget classes.

Probe v2 therefore prefers `gtk_container_forall()`, keeps `gtk_container_get_children()` only as a compatibility fallback, reports the actual WebKit GType name, and logs a bounded widget-type census. It remains read-only and still does not call WebKit page-reading functions or inspect page content. The extension version is now `1.0.1-r1`; KPM Update All will restore the one-time installer only when that probe version is not yet recorded. The installer replaces the module in the SDK source store, refreshes the runtime cache without `kppmod reconcile`, and leaves the extension disabled until deliberately re-enabled in KPP Mods Settings.

Interpretation of the next report:
- `child_traversal=forall` confirms that internal GTK children were included.
- `webkit_gtype_name=WebKitWebView` confirms the exact GType registered by the loaded WebKit library.
- A positive `webkit_views` count identifies at least one live WebKit widget in KPPMainApp.
- A second zero count with a full type census would make the current KPPMainApp widget-tree hypothesis weaker; then inspect the foreground window/process and the other WebKit-mapped processes before attempting any page-text API.

No browser action, LIPC write, JavaScript execution, URL access, cookie access, DOM read, or page-text read is part of this diagnostic.


## 2026-12-13 — expand probe target to both live KPP processes

Two new Dropbox reports were generated on December 13 at 12:39:59 and 12:42:21.
The first recorded KPPMainApp as a mapped WebKit process and showed an active
window with an unavailable WM_CLASS/PID 3310. The second showed the active
X11 window owned by KPPMainApp, while a separate `kindle_browser` Chromium
process was present but inactive. Both reports showed the v1.0.6-r1 probe
loaded only in WebReader, with three WebKit widgets found there but zero
visible Royal Road views. Thus neither report tested chapter capture in the
process that owned the active KPP window.

KPP Mods r32 supports native plugin injection into both `KPPMainApp` and
`webreader`. Probe v1.0.7-r1 therefore declares the same native module for
both process contexts. The native code accepts only those two contexts and
continues to match a visible, mapped WebKit view's URI internally against
`royalroad.com`. It prefers `.chapter-content` and retains the bounded body
fallback. The separate Chromium `kindle_browser` process, Mesquite and Pillow
are not targeted because this package's verified KPP Mods extension point is
for KPPMainApp and WebReader.

The KPPMainApp instance owns the initial waiting-state Dropbox report to avoid
two competing initial uploads; either process may trigger a later sample
report. Status lines include the process name so the uploaded report can show
which process located the WebView. The next required verification is the
v1.0.7-r1 device report. It must show a visible Royal Road view in at least one
target process and a page-text sample before this can be called a successful
page-text diagnostic.


## 2026-12-13 — probe installer recovery and no-restart correction

The new probe installer uploaded
`RR-WebView-Probe-Install-Failure-20261213-185842.txt`. The log shows that
the payload checksum and direct copy into the KPP Mods SDK source store passed.
The failure occurred later, when the installer replaced the KPP Mods
`kppmod` executable with the safe-stop backport and invoked the full
`kppmods-start` service sequence. That sequence stopped KPP Mods services and
then reported `kppmod: Could not start Upstart job KPPMainApp`. The installer
then entered a synchronous failure-log Dropbox upload, leaving its visible
screen on the upload stage while the network helper could run for up to its
configured timeout. The user restarted the Kindle successfully.

Installer v1.0.8-r1 removes the entire runtime-replacement/restart path. It
does not install or replace `kppmod`, call the SDK control runner,
`kppmods-start`, `kppmod reconcile`, Upstart, or any KPP restart command.
After copying the verified probe payload, it runs only
`kppmod --prepare-runtime` and a read-only `kppmod list`. It records the
KPPMainApp PID before and after these steps. The existing enabled/disabled
choice is preserved; first installations remain disabled. The package
installer no longer stages the safe-stop runtime as an input to the probe
installer.

Failure handling is now local-first: the installer writes a timestamped
snapshot of its full log into the private project folder, immediately displays
that it has saved the log, and starts Dropbox upload in a detached session.
It does not wait for network activity. Upload output and completion status go
to separate private files. A missing helper or failed upload cannot block
the installer screen, and no failure path attempts to restart or reinstall
KPP Mods. CI now explicitly rejects reintroduction of the old restart and
synchronous-upload commands.


## 2026-12-13 — probe installer rollback-directory correction

The uploaded report `RR-WebView-Probe-Install-Failure-20261213-200321.txt` shows that payload verification, source-store copy, cache preparation, and the KPPMainApp PID-preservation check all succeeded. The final `kppmod list` failed with `Extension directory mismatch: .royalroad-webview-probe.backup.12122`. The installer had temporarily moved the previous extension into a hidden backup directory *inside* the directory KPP Mods scans, then called `kppmod list` before deleting that backup. The scanner therefore rejected the installer's own rollback directory.

Probe installer v1.0.8-r2 moves the rollback copy to the private project directory outside the KPP Mods extension scan path. The old extension remains recoverable there until the new extension passes discovery; failure cleanup restores it. A runtime guard refuses any backup path that resolves under the scanned extension parent, and CI asserts that the backup path remains outside it. No KPP restart, runtime replacement, or KPP Mods reinstall is introduced.


## 2026-12-13 — probe installer version guard correction

The first v1.1.205 installation report failed during staged-manifest validation: the packaged installer still declared `PROBE_VERSION=1.0.8-r1`, while the signed/checksummed payload manifest had already been bumped to `1.0.8-r2`. The payload was valid; the installer rejected it because its expected version was stale. The installer constant is now aligned to `1.0.8-r2`, and CI explicitly asserts that the packaged installer expects the same version as the payload builder and extension manifest. This is separate from the earlier backup-directory collision and is the direct cause of the latest failure.


## 2026-12-14 — recovery of legacy probe rollback directories

The 2026-12-14 Dropbox reports show that the v1.1.206 installer was still blocked before it could inspect the extension list. KPP Mods reported `Extension directory mismatch: .royalroad-webview-probe.backup.12122`. This directory was residue from a pre-v1.1.206 installer that had created its rollback copy inside the scanned extension directory. Moving future rollback directories outside the scan root did not remove that older residue.

The installer now migrates recognized legacy `.royalroad-webview-probe.backup.<pid>` and `.royalroad-webview-probe.new.<pid>` directories out of the KPP Mods scan root before calling `kppmod list`. It restores a backup only when its manifest and native module validate as the Royal Road probe; incomplete legacy transaction directories are still moved out of the scan root and preserved for inspection, never deleted or loaded. If the live extension directory is missing, it restores one valid backup in place first so KPP Mods can report the prior enabled state; otherwise it preserves old backups under the private project directory instead of deleting them. New install staging directories, like rollback directories, are now created outside the scan root. CI exercises both migration and restore paths using a filesystem fixture. No KPP restart, executable replacement, or KPP Mods reinstall is introduced.


## 2026-12-14 — active KPP Mods runtime-cache recovery

The latest Dropbox report (2026-12-14 06:22) still failed with `Extension directory mismatch: .royalroad-webview-probe.backup.12122`. The v1.1.207 recovery only scanned the canonical SDK source directory. The pinned KPP Mods r32 source proves that `installedPackages()` enumerates `runtimeRoot + "/extensions"`, where `runtimeRoot` is `/var/local/kppmods/current/lib/kppmods`; the cache is built from `/mnt/us/.eink-sdk/usr/lib/kppmods`. Thus an orphaned directory in the active generated runtime cache remained visible to KPP even after source-store cleanup.

The installer now scans and safely migrates known legacy transaction directories from both the canonical SDK source tree and the exact active runtime-cache scan tree. Valid source-store backups can be restored when the live source extension is missing; cache-only backups are preserved outside the scan root and never restored as runtime extensions. It then runs `kppmod --prepare-runtime` before the first `kppmod list`, so state inspection happens only after both scan roots are clean. A recovery-schema marker prevents the KPM install hook from suppressing this repair launcher just because old r2 source files already exist.

CI now reproduces the exact upstream scanner failure with a hidden `.backup.12122` directory in a fixture at the active runtime-cache path, verifies that KPP's directory-ID check fails before recovery and passes after recovery, and exercises source/cache migration, valid backup restoration, incomplete artifact preservation, symlink refusal, and collision preservation. No KPP restart, runtime executable replacement, or KPP Mods reinstall is introduced.


## 2026-12-14 — KPPMainApp process target and complete installer diagnostics

The 14:03 Israel-time consolidated runtime report recorded the probe marker as 1.0.8-r2 and enabled=true. WebReader emitted repeated RRWVPROBE v8 status rows, but the KPPMainApp process status file contained no probe rows. The same report showed three WebKit widgets in WebReader, zero WebKit widgets reported by the KPPMainApp probe, and an X11 active-window owner belonging to the status-bar driver at collection time. That report did not prove a page capture succeeded.

Review of the pinned KPP Mods r32 manifest documentation identified a process identifier mismatch: native module modules[].process values are KPP job IDs, not display/process names. The KPPMainApp job ID is kppmainapp, whereas the previous manifest incorrectly used KPPMainApp. The WebReader entry already used its correct lowercase job ID. The new 1.0.8-r3 payload targets kppmainapp and webreader; the native code also recognizes the lowercase KPPMainApp context for process filtering and ownership of the initial waiting-state diagnostic upload.

The probe's next diagnostic version reports independent counts for WebKit widgets, visible widgets, mapped widgets, URI-present views, Royal Road-host matches, and zero-sized matching views. These counts distinguish an absent URI, a non-Royal-Road view, a hidden/unmapped view, and a valid view whose body text is not yet ready. URI strings remain internal and are never written to logs.

Installer failures now include a fresh per-attempt log and a structured diagnostic section: core/payload versions, recovery schema, stage and run ID, local and UTC timestamps, installer/payload/checksum hashes, payload members, KPP setup and probe markers, disabled-extension state, shallow listings and manifest identifiers from both KPP scan roots, relevant process metadata (Name, State, PPid, Threads, VmRSS, executable path), plus captured kppmod health and kppmod list output with exit codes. It does not collect page URLs, titles, cookies, browser history, JavaScript, DOM text, process command lines, environment variables, or process memory. Dropbox upload remains detached and non-blocking; unexpected shell exits use the same local-first report path. The installer still does not restart or replace KPP Mods or KPPMainApp.

This source/CI correction is not considered device-confirmed until a new Dropbox report shows the kppmainapp module initialized and identifies whether a visible Royal Road WebView was found.

## 2026-12-14 — deferred probe activation and independent KPP recovery

The latest Dropbox failure reports at 19:51, 20:02 and 20:47 Israel time all reached the activation stage after verifying and copying the 1.0.8-r3 payload. The final 20:47 report was produced by tools build 1.1.213 and ended with the error **Could not start Upstart job KPPMainApp** after approximately 128 seconds. Its follow-up diagnostics nevertheless showed a healthy KPP Mods broker, a discovered probe entry, and live KPPMainApp/WebReader processes. This is an activation/restart failure, not a bad payload checksum or missing extension archive. The device was still running an older installer than the then-current 1.1.214 release.

The 1.1.215 probe installer therefore changes the install contract. It verifies and atomically copies the extension into the SDK source store, migrates only known old probe transaction directories out of the two scan paths, and retains/restores a valid legacy source backup when the canonical source extension is absent. It writes the probe ID into the persistent disabled-extension set under KPP Mods' state lock. It does not call the kppmod enable/reload commands, runtime-cache preparation, kppmods-start, Upstart stop/restart, or any appmgrd/KPPMainApp/WebReader reload. The current broker and active immutable runtime cache are left unchanged; the probe becomes available, disabled, after the next normal KPP Mods start. The user can then enable it from Settings → Extensions after KPP is stable. This is deliberately a deferred activation rather than claiming that a one-click live reload succeeded.

The latest consolidated diagnostic also showed script-loading errors referencing an older runtime-cache directory (runtime.GvLIcl) after a cache transition. This is consistent with a cache-lifecycle hazard: the KPP runtime may still request resources from an older immutable runtime path after the current-cache pointer has moved. The user-side probe installer no longer invokes the cache preparation/switch operation while KPP processes are live. The upstream KPP Mods runtime's cache collector itself has not been modified by this repository, so this change does not claim to repair every upstream cache-lifetime issue.

The KPM package now also installs a separate KPP Recovery launcher, shared safe-mode helper and Upstart watchdog. The watchdog monitors the KPPMainApp Upstart PID and LIPC readiness from a process outside KPPMainApp. It requests recovery after repeated PID changes within a two-minute window, a previously observed KPPMainApp process remaining absent, or a running process that fails to register with LIPC for 90 seconds. The E-Ink display reports the detected condition, and a bounded diagnostic snapshot is saved locally and queued for Dropbox. The watchdog preserves the last-known-good disabled-extension set and does not replace it with the all-disabled safe-mode set after recovery.

KPP Recovery applies a reversible safe mode by disabling optional extension IDs from installed manifests while retaining the core ui-host and mod-manager extensions. It preserves package directories, extension settings and user data. Before activation it stops appmgrd, saves the prior Settings context when applicable, and uses the r32-compatible controlled KPPMainApp stop. It also stops WebReader before any fallback runtime-cache preparation and restores WebReader if it had been running: it validates the Upstart-owned stock executable, pauses that exact PID, validates the process's crash-marker path and inode, asks Upstart for a no-wait stop, clears only the verified marker, and then waits for stop/waiting. After KPP is LIPC-ready it restores appmgrd and the previous Kindle interface context. The launcher also restores the saved KPP Mods core binaries, libraries, bundled extensions and startup definitions if those source-store files are missing.

KPM Update All and the first-time KPP Mods setup launcher keep that core-file backup under /mnt/us/.royalroadtools/kppmods-recovery/, outside opkg-managed SDK directories. This supports file restoration after an interrupted removal or partially completed package operation. The recovery routine restores core source-store files; it does not recreate an opkg database record if opkg itself has removed that record. The automatic watchdog is installed as part of the KPP Mods Upstart overlay, so a complete loss of the KPP Mods service can stop the watchdog; the visible KPP Recovery launcher remains the manual recovery route in that case.

The system cannot promise that every native extension crash will be visually invisible. A hard native crash occurs inside the Kindle UI process and may briefly blank the display before an external process can detect it. The safety objective is to detect repeated/stuck startup, display the likely condition, enter safe mode, and avoid making a full KPP Mods reinstall the routine recovery step. Device confirmation is still required after the 1.1.215 package is installed through KPM Update All; CI validates the scripts and package contents but cannot simulate Kindle firmware, Upstart, LIPC or e-ink rendering.

