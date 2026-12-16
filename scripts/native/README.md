# Native KPP runtime evidence

## Royal Road Content Diagnostic

The optional ARMHF KPP Mods extension is displayed in Settings → Extensions as
**Royal Road Content Diagnostic** (internal ID `royalroad-webview-probe`).
Payload `1.0.8-r4` targets both KPP Mods r32 process jobs: `kppmainapp`
(KPPMainApp) and `webreader` (WebReader). It does not target the separate
native Kindle Browser, Mesquite, or Pillow.

Each process polls its GTK widget tree every 2.5 seconds, with a cap of 2,048
widgets and depth 32. The probe tracks up to eight WebKit views per process.
Whenever a tracked view's URI changes, it records the full URI, including path,
query string, and fragment, plus the process, view index, visibility/mapping,
view dimensions, Royal Road host-match result, and truncation flag. Each URL
is capped at 4,096 bytes. URLs may include private identifiers or sensitive
query parameters; Dropbox reports containing these records must be treated as
sensitive. Identical URLs are not repeatedly logged.

A visible, mapped WebView whose host matches `royalroad.com` marks the
Royal Road page as seen. WebReader then queues an automatic diagnostic upload
immediately, even when the page text has not finished loading. A failed
uploader launch is retried at one-minute intervals, up to three attempts.
This is separate from the general startup reports: KPPMainApp sends an initial
waiting-state report at about 60 seconds and a follow-up at about 120 seconds,
with up to three one-minute retries if the uploader cannot be started. A
successful page-text sample sends a success report immediately instead.

The page-read phase prefers the `.chapter-content` element, falls back to
body text, normalizes whitespace, and records at most 768 UTF-8 bytes. It
never accesses cookies, executes JavaScript, modifies the DOM, or calls
unverified JavaScript-return APIs. The sample is diagnostic only, not a
complete chapter exporter. The raw process collector itself does not inspect
page data; it includes only the bounded URL/status records written by this
native probe.

## Raw process and X11 collector

`KPP-WebKit-Process-Check.sh` performs one short, read-only snapshot. It reads
candidate `/proc` status/stat/maps records, mapped WebKit/GTK/X11 libraries,
X11 client window IDs, `_NET_WM_PID`, `WM_CLASS`, and matching local X11 socket
file descriptors. It does not inspect process memory, command lines, environment
variables, browser databases, cookies, HTML, or DOM. It includes the native
probe's full-URL records from the per-process KPP Mods status logs and preserves
those records even if a query parameter contains words such as `token` or
`password`.

The ARMHF helper `kpp_x11_active_window.c` reads a bounded list of up to 24
top-level X11 client identities from `_NET_CLIENT_LIST`, falling back to direct
root-window children. It also reads the active-window/focus identity. Only
window IDs, PIDs, and WM_CLASS are recorded; titles are never requested.

Collection is a single pass. The report is saved in the private helper folder,
then uploaded through the already-configured private Dropbox helper. The probe
starts the initial, follow-up, URL-triggered, and page-text-success reports in
the background; manual collector launch is only a fallback or on-demand
snapshot. The Kindle does not perform ELF inspection, disassembly, hashing,
Python analysis, or network discovery. Interpretation is done off-device.

## Build

GitHub Actions builds both native ARMHF binaries. The X11 helper links only
against the Kindle-provided `libX11.so.6` and ARMHF dynamic loader. The KPP Mods
module is freestanding, has no DT_NEEDED libraries, and has only `dlsym` as an
undefined symbol. No compiler or development headers are installed on the Kindle.

## Installer and failure containment

The one-time installer updates only the extension source-store directory. It
stages and verifies the payload and preserves the disabled-extension state.
It deliberately does not force a live cache rebuild, restart KPP, or replace
the KPP Mods executable. A normal subsequent KPP Mods startup loads the new
native payload; after that startup, enable **Royal Road Content Diagnostic**
in Settings → Extensions if it is disabled.

If any installer step fails, it retains a timestamped local copy of the
complete log and queues the Dropbox upload in a separate detached session.
The installer does not wait for OAuth refresh or network upload to finish.
A failed upload leaves the local report available.
