# Native KPP test research

## Read-only X11 active-window probe

`kpp_x11_active_window.c` and `kpp_x11_active_window_start.S` build the private ARMv7 hard-float executable `kpp-x11-active-window`. The CI workflow builds it without Kindle-side compilers and packages it with the core KPM package. The package installer places it at `/mnt/us/.royalroadtools/bin/kpp-x11-active-window`; it does not add a separate Kindle Library item.

The helper opens the Kindle's X display `:0` and requests only:

- The root window's `_NET_ACTIVE_WINDOW` property, falling back to the X input-focus window if it is unavailable.
- The active window's `_NET_WM_PID` property.
- The active window's `WM_CLASS` property, walking only the parent-window chain when the PID or class is absent.

It does not query `WM_NAME`, `_NET_WM_NAME`, window titles, browser URLs, page content, DOM, cookies, process memory, or LIPC. It sends no input and performs no browser action. Its only output is the window ID, process ID, class, and whether the active-window property or input-focus fallback was used.

The binary is position-independent and dynamically linked only to the Kindle-provided `libX11.so.6`, using `/lib/ld-linux-armhf.so.3`. The build validates the ELF architecture, hard-float ABI, interpreter, runtime dependency, and exact unresolved X11 symbol list. No compiler, development headers, or Python package is installed on the Kindle.

## Page-text research status

The offscreen WebKit page-capture experiment and the same-tab JavaScript bookmarklet experiment are both retired. The offscreen view did not share the active KPP session; JavaScript bookmarks do not execute when tapped in this Kindle browser.

The native KPP and Hermes bundle inspections have not identified a supported read-only interface for the active page's DOM, HTML, or text. KPP's `invokeAction` path remains an action-dispatch route with no verified payload or demonstrated page-text result channel. No guessed payloads are sent.

The next device step is the **Royal Road WebView Probe** described below. It is installed as a separate KPP Mods extension and stays disabled until explicitly enabled in KPP Mods Settings.


## Passive KPP WebView inventory extension

`rr_webview_probe.c` implements the KPP Mods ABI v2 entry point for the `kppmainapp` process. It resolves GTK/GLib enumeration functions and schedules a bounded read-only scan on the GTK main loop. It walks top-level GTK windows and prefers `gtk_container_forall()` for every `GtkContainer`, so GTK internal child widgets are included. The older `gtk_container_get_children()` traversal remains only as a compatibility fallback. Each widget is checked against the `WebKitWebView` GType and its runtime class name is recorded in a bounded type census. The summary also reports the actual registered WebKit GType name and which traversal API was used.

The module does **not** call any WebKit page-reading function. It does not evaluate JavaScript, query a URL or title, read cookies, access the DOM, or retrieve HTML or text. It logs one `RRWVPROBE v2` summary line when a WebKit view is found or the bounded scan expires. The line includes widget/window counts, poll count, truncation state, traversal method, type-census samples, and presence/absence of selected exported symbols.

The build is performed in GitHub Actions with the KindleHF ARM hard-float cross-compiler. CI requires an ELF32 ARM hard-float shared object with no DT_NEEDED libraries and only one unresolved symbol, `dlsym`, and verifies that `kppmod_init_v2` is exported. The deterministic tar.gz builder packages the extension manifest and module without an opkg post-install hook; this avoids silently activating or reloading KPP during package installation.

KPM Update All stages the versioned probe payload and restores **Install-RR-WebView-Probe** only when the recorded installed version is older. Running that launcher adds the probe ID to the persistent disabled set before replacing the module under the SDK source store, then refreshes the runtime cache without a `kppmod reconcile` call or deliberate KPP restart. It verifies that the extension is listed with `enabled=false` and records the installed version. The installer removes its Documents icon after success. After first install or update, enable the extension in KPP Mods Settings → Extensions to activate the current module.


After installation, explicitly enable **Royal Road WebView Probe** in KPP Mods Settings → Extensions. Enabling a native module may cause KPP to reload; do this only when comfortable reopening the browser page. Open a Royal Road chapter after enabling, allow the bounded scan up to three minutes, then run the existing **KPP-WebKit-Process-Check** launcher once. The report includes the `RRWVPROBE` log lines and uploads through the existing Dropbox helper. These results will identify the WebKit widget and the exact available symbol names; they will not yet contain page text.