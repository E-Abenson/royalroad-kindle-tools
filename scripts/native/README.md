# Native KPP runtime evidence

## Bounded Royal Road page-text sample

The extension runs independently in both `KPPMainApp` and `webreader`. Each
instance checks every 2.5 seconds on that process's GTK main loop, looking only
at visible and mapped WebKit views whose URI host matches `royalroad.com`.
This covers the two KPP processes observed in the December 13 reports: the
visible browser window was sometimes owned by KPPMainApp, while the earlier
extension targeted only WebReader. The URI is used only for the internal host
check and is never written to the report.

When a matching view has a DOM body, the extension prefers the
`.chapter-content` element, falls back to body text, normalizes whitespace,
and records at most 768 UTF-8 bytes in that process's native status log. The
sampled process stops monitoring after success. KPPMainApp alone starts the
initial waiting-state report so the two instances do not race to create
duplicate first reports; either process can start the later success report.
The collector runs in the background and uploads through the existing private
Dropbox helper. It does not log the URL, inspect cookies or form values,
execute JavaScript, modify the DOM, or read process memory.

If no Royal Road page is visible, each process keeps waiting and records a
brief status after the first minute and then every five minutes. It stops only
if a required GTK/WebKit API is unavailable or after a successful sample. The
automatic collector runs quietly and does not repaint the Kindle screen.

This is a diagnostic sample, not a complete chapter extractor. A Kindle run
is still required to confirm that the sample contains chapter text rather than
surrounding site navigation.

## GTK widget-tree targeting

`rr_webview_probe.c` is a KPP Mods ABI v2 native extension. Its manifest
declares the same module binary for `KPPMainApp` and `webreader`. Each
instance traverses its own GTK widget tree on that process's main loop, capped
at 2,048 widgets and depth 32, to locate visible, mapped WebKit views. It
internally matches the view's URI host against `royalroad.com`.

The page-read phase checks every 2.5 seconds until a successful sample or an
unavailable required API. After 24 passes it records a waiting status, then
repeats that status at five-minute intervals without stopping the monitor. It
records at most 768 UTF-8 bytes after whitespace normalization. The URL is
never logged; cookies, form values, JavaScript execution and DOM modification
are out of scope. The diagnostic sample must be reviewed before it can be
narrowed to a chapter-only extractor.

KPP Mods r32 supports native plugin injection into KPPMainApp and WebReader.
The manifest targets both observed KPP processes and does not target the
unrelated Mesquite/Pillow processes or the separate Chromium `kindle_browser`
process.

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

Collection is a single pass. The report is saved in the private helper folder,
then uploaded through the already-configured private Dropbox helper. The
KPPMainApp probe starts the initial waiting-state collector automatically;
either process starts a collector after it captures a page-text sample. No
manual collector launch is needed. The Kindle does not perform ELF inspection,
disassembly, hashing, Python analysis, or network discovery. Interpretation is
done off-device.

## Build

GitHub Actions builds both native ARMHF binaries. The X11 helper links only
against the Kindle-provided `libX11.so.6` and ARMHF dynamic loader. The KPP Mods
module is freestanding, has no DT_NEEDED libraries, and has only `dlsym` as an
undefined symbol. No compiler or development headers are installed on the Kindle.


## Installer and failure containment

The one-time installer updates only the extension source-store directory. It runs
`kppmod --prepare-runtime` and `kppmod list`; it must not run
`kppmod reconcile`, `kppmods-start`, the SDK control runner, Upstart commands,
or replace the installed `kppmod` executable. It records the KPPMainApp PID
before and after the cache-only operation. The current user-selected extension
state is preserved; first-time installs remain disabled.

If any step fails, the installer immediately keeps a timestamped local copy of
the complete log and updates the Kindle status. Dropbox upload is started in a
separate detached session. The installer never waits for OAuth refresh or
network upload to finish and never rolls back or restarts KPP Mods. A failure
therefore leaves the SDK runtime and running KPP process untouched; a failed
upload leaves the local report available.
