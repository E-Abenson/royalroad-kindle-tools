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

## Current page-text status — no working test

Two approaches have been investigated and retired:

- **Offscreen WebKit capture:** reopened the last-known URL in a separate browser instance. It did not share the active KPP session and could receive HTTP 403 / Cloudflare challenge content. It did not test the already-open tab.
- **Same-tab bookmarklet:** installed a JavaScript bookmark intended to inspect the currently displayed DOM. The user has already established that tapping JavaScript bookmarks in this Kindle KPP browser does not execute them. The bookmarklet approach therefore cannot be used as a test or as an installation feature and has been removed.

Static inspection of the native `invokeAction` callback shows that it forwards an action string through the `ChromeInvoke` / ChromeBar dispatch path. It is not a documented arbitrary-JavaScript interface, and there is no demonstrated result channel for returning page text. Its accepted payload remains unknown; no guessed values have been sent.

There is currently no working same-tab page-text test or chapter exporter in this repository. A new approach must use a KPP-supported browser action, extension hook, or native interface that can be verified from the code before any device-side test is attempted.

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
