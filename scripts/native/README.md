# Native KPP runtime evidence

## Bounded Royal Road WebReader text sample

The extension runs in `webreader` only. On the GTK main loop it makes a
bounded check every 2.5 seconds for up to 60 seconds, looking only at visible
and mapped WebKit views whose URI host matches `royalroad.com`. The URI is
used only for that internal host check and is never written to the report.

When a matching view has a body, the extension reads the body's text content,
normalizes whitespace, and records at most 768 UTF-8 bytes in the native status
log. The text sample is uploaded through the existing KPP WebKit diagnostic
report. It does not log the URL, inspect cookies, read form values, execute
JavaScript, or modify the DOM. If no readable Royal Road body appears within
the bounded wait, it records a reason code without page text.

This is a diagnostic sample, not yet the complete chapter extractor. A Kindle
run is still required to confirm that the sample contains the chapter body
rather than surrounding site navigation.

## One-pass KPP WebView inventory

`rr_webview_probe.c` is a KPP Mods ABI v2 native extension for the supported
`kppmainapp` and `webreader` jobs. It performs one bounded GTK widget-tree
inventory on the GTK main loop when each process starts. It does not install a
timer, poll, retry, or run a background loop. The pass is capped at 2,048
widgets and depth 32.

The snapshot records widget class counts, whether a WebKitWebView instance was
present, the registered WebKit GType name, and the presence of selected exported
WebKit/DOM symbols. It never calls page-reading APIs and does not read a URL,
title, cookie, DOM node, HTML, JavaScript value, or page text.

KPP Mods r32 supports native plugin injection into KPPMainApp and WebReader.
Mesquite and Pillow are included in the system-level process snapshot instead;
the extension is not forcibly injected into unsupported jobs.

## Raw process and X11 collector

`KPP-WebKit-Process-Check.sh` performs one short read-only snapshot. It reads
candidate `/proc` status/stat/maps records, mapped WebKit/GTK/X11 libraries,
X11 client window IDs, `_NET_WM_PID`, `WM_CLASS`, and matching local X11 socket
file descriptors. It does not inspect process memory, command lines, environment
variables, page properties, or browser storage.

The ARMHF helper `kpp_x11_active_window.c` reads a bounded list of up to 24
top-level X11 client identities from `_NET_CLIENT_LIST`, falling back to direct
root-window children. It also reads the active-window/focus identity. Only
window IDs, PIDs, and WM_CLASS are recorded; titles are never requested.

Collection is a single pass. The report is saved locally first, then uploaded
once through the already-configured private Dropbox helper. The Kindle does not
perform ELF inspection, disassembly, hashing, Python analysis, or network
discovery. Interpretation is done off-device.

## Build

GitHub Actions builds both native ARMHF binaries. The X11 helper links only
against the Kindle-provided `libX11.so.6` and ARMHF dynamic loader. The KPP Mods
module is freestanding, has no DT_NEEDED libraries, and has only `dlsym` as an
undefined symbol. No compiler or development headers are installed on the Kindle.
