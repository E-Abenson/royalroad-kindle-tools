# Native KPP test research

The offscreen WebKit page-capture experiment and the same-tab JavaScript bookmarklet experiment are both retired. The offscreen view did not share the active KPP session; JavaScript bookmarks do not execute when tapped in this Kindle browser.

The native KPP and Hermes bundle inspections have not identified a supported read-only interface for the active page's DOM, HTML, or text. KPP's `invokeAction` path remains an action-dispatch route with no verified payload or demonstrated page-text result channel. No guessed payloads are sent.

The active investigation is the read-only `KPP-WebKit-Process-Check` launcher in `kpm/package/scriptlets/`. The December 3, 2026 report found WebKit mapped in `pillowd`, `webreader`, `mesquite`, and `KPPMainApp`, so the next test correlates X11 window PIDs and window classes with those processes. This is process/window metadata only; it does not inspect the current page or process memory.
