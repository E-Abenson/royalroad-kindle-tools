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

## Next test — correlate KPP windows with process IDs

Update the existing `KPP-WebKit-Process-Check.sh` launcher in place. Do not add another launcher or repeat the Dropbox setup.

The revised read-only test will:

1. Keep the existing scan of process names, executable paths, parent process identity, and WebKit/JavaScriptCore mappings.
2. Query the X11 window manager for `_NET_CLIENT_LIST` and `_NET_ACTIVE_WINDOW`.
3. For each managed window, read only `_NET_WM_PID` and `WM_CLASS`, then map the PID back to `/proc/PID/comm`, `/proc/PID/exe`, and whether WebKit is mapped.
4. Save the result to the same `Documents/KPP-WebKit-Process-Check.txt` path.
5. After the local file is safely saved, use the shared hidden Dropbox helper to upload a timestamped copy to the configured Dropbox folder.

The diagnostic must not read `WM_NAME`, `_NET_WM_NAME`, command lines, environment variables, process memory, cookies, browser history, URLs, HTML, or page text. It must not send LIPC requests, invoke browser actions, navigate, or reload. Its only network activity is the separate authenticated upload of the saved report to Dropbox using the existing refresh-token authorization. If `xprop` or the EWMH window properties are unavailable, it records that limitation and still uploads the report.

Run the same launcher while a normally accessible Royal Road chapter is open in KPP. It saves the report locally first, then automatically uploads a timestamped copy into the configured Dropbox destination (currently `/Kindle tests`). The hidden uploader uses the stored refresh token, Dropbox's `files.content.write` scope, and add/autorename mode; it does not overwrite prior reports. If upload fails, the local report remains and the launcher reports the failure. A window PID that matches a WebKit-mapped process will identify the top-level window owner; it will not by itself prove that a DOM-reading API exists. Use the result to select the correct executable/library for the next offline static inspection. Do not try guessed LIPC payloads or undocumented Chrome actions.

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
