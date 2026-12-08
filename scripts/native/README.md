# Native KPP runtime evidence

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
