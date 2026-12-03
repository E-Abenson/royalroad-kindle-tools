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

## Next test — identify the live WebKit process

The complete native export contains a useful but ambiguous lead in `libReactNative.so`:

- `/app/bin/PlugWebView %d %s %d %d`
- `com.lab126.KPPStaticHTMLView.socket`
- `KPPStaticHTMLViewUIDecoratorImplGTK`
- `WebViewUtils` and `getHTMLStringFromSource`

This may be KPP's embedded static-HTML helper, not the main Royal Road renderer. Do not assume the `PlugWebView` process owns the active browser page.

The next test is the read-only `KPP-WebKit-Process-Check.sh` launcher. Run it while a normally accessible Royal Road chapter is open in KPP. It scans process names and `/proc/PID/maps` metadata to report candidate process names, parent PIDs, executable paths, and mapped WebKit/JavaScriptCore library names. It deliberately does not read process command lines, process memory, environment variables, cookies, browser history, URLs, HTML, or page text. It does not send LIPC requests, browser actions, or network requests.

Interpretation:
- If `PlugWebView` is running and has WebKit mapped, it becomes a candidate for further static inspection; this alone does not prove it owns the Royal Road page.
- If WebKit is mapped only in `KPPMainAppV2`, continue investigating the main KPP process.
- If another process (such as a WebReader/browser helper) owns WebKit, target that process's executable and mappings instead.

The report is saved to `Documents/KPP-WebKit-Process-Check.txt`. Only after identifying the likely page-renderer process should the next native test try to identify a WebKit view and confirm that its host is `royalroad.com`. A DOM text query is a later stage; this process check does not read page text.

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

## Cleanup and versions

There is no separate cleanup launcher. Retired-artifact cleanup is built into KPM-Update-All and runs after a successful package upgrade. It removes both failed page-text experiments, including the bookmarklet launcher and its marker-bearing bookmark, while preserving unrelated browser bookmarks and data.

Cleanup is limited to fixed retired files and narrow generated-file patterns. Books, EPUBs, browser history, bookmarks, other browser data, the USB overlay, and unrelated user files are left alone.

Kindle-Version-Report.txt is regenerated after successful Update All and successful plugin repair.
