# Native KPP test research

## Read-only X11 active-window probe

`kpp_x11_active_window.c` and `kpp_x11_active_window_start.S` build the private ARMv7 hard-float executable `kpp-x11-active-window`. The CI workflow builds it without Kindle-side compilers and packages it with the core KPM package. The package installer places it at `Documents/.royalroadtools/bin/kpp-x11-active-window`; it does not add a separate Kindle Library item.

The helper opens the Kindle's X display `:0` and requests only:

- The root window's `_NET_ACTIVE_WINDOW` property, falling back to the X input-focus window if it is unavailable.
- The active window's `_NET_WM_PID` property.
- The active window's `WM_CLASS` property, walking only the parent-window chain when the PID or class is absent.

It does not query `WM_NAME`, `_NET_WM_NAME`, window titles, browser URLs, page content, DOM, cookies, process memory, or LIPC. It sends no input and performs no browser action. Its only output is the window ID, process ID, class, and whether the active-window property or input-focus fallback was used.

The binary is position-independent and dynamically linked only to the Kindle-provided `libX11.so.6`, using `/lib/ld-linux-armhf.so.3`. The build validates the ELF architecture, hard-float ABI, interpreter, runtime dependency, and exact unresolved X11 symbol list. No compiler, development headers, or Python package is installed on the Kindle.

## Page-text research status

The offscreen WebKit page-capture experiment and the same-tab JavaScript bookmarklet experiment are both retired. The offscreen view did not share the active KPP session; JavaScript bookmarks do not execute when tapped in this Kindle browser.

The native KPP and Hermes bundle inspections have not identified a supported read-only interface for the active page's DOM, HTML, or text. KPP's `invokeAction` path remains an action-dispatch route with no verified payload or demonstrated page-text result channel. No guessed payloads are sent.

The next device step is to install the new package via KPM Update All and run the existing `KPP-WebKit-Process-Check` launcher while a normally accessible Royal Road chapter is open. The result will correlate the active KPP window PID to the existing process/WebKit inventory. This is process/window metadata only; it does not inspect the current page or process memory.
