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

## GTK widget-tree targeting

`rr_webview_probe.c` is a KPP Mods ABI v2 native extension whose current
manifest targets `webreader` only. It traverses GTK widget trees on the GTK
main loop, capped at 2,048 widgets and depth 32, to locate visible, mapped
WebKit views. It then internally matches the view's URI host against
`royalroad.com` and reads the page body's text content.

The page-read phase checks every 2.5 seconds and stops after a successful sample
or 24 passes (60 seconds). It records at most 768 UTF-8 bytes after whitespace
normalization. The URL is never logged; cookies, form values, JavaScript
execution and DOM modification are out of scope. The diagnostic sample must be
reviewed before it can be narrowed to a chapter-only extractor.

KPP Mods r32 supports native plugin injection into KPPMainApp and WebReader.
This extension deliberately declares no KPPMainApp module; unrelated
Mesquite/Pillow processes are not targeted.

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
