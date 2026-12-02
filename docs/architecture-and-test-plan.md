# Architecture and staged test plan

## Goal

Investigate whether the Kindle's built-in KPP browser can read text from a page it has already rendered, without changing the browser application, reading process memory, or bypassing site access controls. The longer-term goal is a user-controlled offline copy of pages that are normally accessible to the user. This project is not an anti-bot bypass or a story downloader.

## Confirmed device facts

- Kindle firmware last reported: 5.18.1.1.1.
- The built-in browser can open Royal Road chapters.
- A separate Kindle-side WebKit request received HTTP 403 / Cloudflare challenge content.
- The KPP browser service exposes getter-only `getLastOpenPage` and `getAllSettings` properties, plus a write/action-style `invokeAction` property.
- `getLastOpenPage` returns the latest history row (title, URL, date), not the current page's HTML or text.
- The accepted `invokeAction` format remains unknown. No guessed payload has been sent.

## Completed native and JavaScript inspection

The native KPP executable exposes history, bookmarks, URL navigation, settings, and browser chrome operations. The inspected native bridge did not reveal a supported read-only page-text method. Its WebKit imports also did not show a DOM-reading bridge for the separate browser page.

The inspected Hermes bundle uses `BrowserDataProvider` for history, bookmarks, and navigation. It did not reveal a JavaScript-facing method that returns the active page's body text, HTML, or DOM.

These are scoped negative findings. They do not prove that page JavaScript running inside the open tab cannot access its own DOM.

## Current test — read the already-open KPP page

The separate offscreen WebKit experiment is retired. It reopened the last-known URL in a second browser instance. Because that instance did not share KPP's authenticated session, it could receive a CAPTCHA challenge even when the user had opened the chapter in KPP. That result did not test the existing tab.

The new test installs a bookmark named **RR In-Page Text Test** in KPP. During KPM Update All, the package installer attempts to add it automatically; if the browser database is unavailable, the installer launcher remains in Documents for a later retry.

1. Open the desired Royal Road chapter in the Kindle's built-in browser.
2. Open KPP's Bookmarks and tap **RR In-Page Text Test**.
3. Read the on-screen report, then close it to return to the same page.

The bookmarklet reads only the current tab's already-rendered DOM. It checks known Royal Road chapter selectors and falls back to the page body. It reports the page title, host, matched selector, character counts, and an 800-character preview. It makes no HTTP/XHR/fetch request, does not reload or navigate, and does not access cookies or browser history.

### Interpreting the result

- **CHAPTER ELEMENT FOUND** — the current page's chapter container and its visible text were readable by the bookmarklet.
- **PAGE TEXT FOUND; CHAPTER ELEMENT NOT MATCHED** — JavaScript could read the current page, but the current Royal Road markup needs selector investigation.
- **CHALLENGE PAGE DETECTED IN THE OPEN TAB** — KPP itself is currently displaying a challenge page; this does not indicate whether the chapter body would be readable after normal access.
- **NO READABLE PAGE TEXT** or no report — the current page DOM was not available to the bookmarklet, or KPP did not execute the bookmark.

The test does not solve, work around, or retry a challenge. It is a proof-of-access test only, not yet a file exporter.

## Safety and access limits

- Do not write LIPC properties or send events during static inspection.
- Do not send guessed values to `com.lab126.kppbrowser.invokeAction`.
- Do not inspect process memory, cookies, authenticated storage, or runtime browser history.
- Do not issue network requests as part of the in-page DOM test.
- Stop on an access-denial or challenge page; do not attempt CAPTCHA or proof-of-work circumvention.
- Preserve the existing KPP page: the bookmarklet only adds and later removes its own small report panel.

## Future stages

1. Run the same-tab DOM test on a normally accessible Royal Road chapter.
2. Use its report to decide whether KPP exposes the DOM, and whether the existing chapter selector is correct.
3. Only after this is confirmed, design a separate, explicit way to save text locally without changing KPP or bypassing access controls.
4. Validate completeness on a chapter the user can access normally before considering EPUB creation.

## Cleanup and versions

There is no separate cleanup launcher. Retired-artifact cleanup is built into KPM-Update-All and runs after a successful package upgrade. It removes the old offscreen helper, launcher, and old timestamped capture outputs. The current in-page test installer remains.

Cleanup is limited to fixed retired files and narrow generated-file patterns. Books, EPUBs, browser history, bookmarks, other browser data, the USB overlay, and unrelated user files are left alone.

Kindle-Version-Report.txt is regenerated after successful Update All and successful plugin repair.
