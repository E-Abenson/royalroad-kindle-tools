# Royal Road Kindle Tools — KPM package

This package now provides a **standalone, shell-only WebReader diagnostic**, KPM maintenance, Dropbox upload support, and the existing KOReader plugins. The native KPP Mods probe and project KPP recovery launchers are retired from deployment.

## Installed launchers

- **KPM-Update-All** — refreshes the package, applies the deployment policy, removes retired launchers, and writes the version report.
- **RR-WebReader-Diagnostic** — a standalone POSIX shell monitor. It starts a detached worker, records passive snapshots immediately and at 30-second intervals for two minutes, then uploads one report to `/Kindle tests`.
- **RR-WebReader-LIPC-Preflight** — a quick one-shot LIPC command diagnostic. It tests service listing, full metadata inventory, and targeted per-service metadata probes, recording exit codes and bounded stdout/stderr excerpts. It never requests property values. The report uploads to `/Kindle tests`.
- **RR-WebReader-IPC-Diagnostic** — a separate two-minute, read-only LIPC inventory and URI-property test. It lists property names/access flags without verbose values, then queries only `Str` properties whose access flag is strictly `r`. It uploads a separate report to `/Kindle tests`.
  
## RR-WebReader-Diagnostic

Run **RR-WebReader-Diagnostic.sh** once, then use the Kindle normally and open Royal Road during the observation window. The worker runs independently, so the script does not need to remain open.

The report includes:
- Read-only Upstart status for the stock `appmgrd` and `webreader` services.
- Process state, parent PID, resident memory, thread count, executable path, and whether WebKit/GTK libraries are mapped for the Kindle Home and WebReader processes.
- Memory and userstore/system-storage snapshots.
- Relevant recent system and kernel log entries, with URL query strings redacted.

It is deliberately limited. It does **not** retrieve the live WebKit URL, page text, browser history, cookies, process memory, command lines, or environment variables. A normal shell process cannot safely call WebKit's in-process `webkit_web_view_get_uri()` function from outside the browser. This diagnostic therefore reports process and service health rather than claiming to identify the active Royal Road page.

Neither launcher loads a native module into WebReader or Kindle Home. They do not call the KPP Mods CLI, `opkg`, SDK activation, or any runtime command. It does not enable/disable extensions, edit settings, or start, stop, signal, or restart any Kindle process or service. Its only local writes are private report and upload-status files under `/mnt/us/.royalroadtools/webreader-diagnostic/`. The Dropbox helper uploads the completed report; if uploading fails, the local report is retained.

The LIPC preflight runs only `lipc-probe -l`, `lipc-probe -a`, and targeted `lipc-probe <service>` metadata listings, all without `-v`. It stores limited output excerpts and exit codes so failures can be diagnosed without dumping live values. Run it with Royal Road open so its service is present while the probe executes.

## Retired KPP-dependent tools

The deployment policy removes the old visible launchers for the native WebView probe, its runtime diagnostic, KPP-specific process/recovery diagnostics, the KPP setup launcher, and KPP Recovery. It also stops requesting installation of the native probe payload and the project recovery watchdog.

This is **not** an uninstall of upstream KPP Mods. The update does not remove the existing SDK, KPP Mods package, pre-existing extension files, or user data, and it does not change saved extension settings. It does not attempt to repair the Kindle UI or restart KPP. Do not use the retired KPP Recovery or native probe launchers.

## KPM cleanup

The installed/retired inventory exists in one `deployment-policy.tsv` file. The package installer and updater use that same list. Retired launchers are removed from the visible Documents root; ordinary books, EPUBs, browser data, unrelated bookmarks, and other user files are preserved. Only a short cleanup count is added to `KPM-Update-All.log`.

## Dropbox support and KOReader plugin

The private uploader is installed outside Documents at `/mnt/us/.royalroadtools/dropbox-uploader/dropbox-auto-upload.sh`. The standalone WebReader diagnostic calls this helper after it has saved the report locally. It uses the existing private authorization file at `Documents/.royalroadtools/dropbox-uploader.conf`; no Dropbox sign-in is required for each report.

The manual **Dropbox for KOReader** plugin is installed at `/mnt/us/koreader/plugins/dropbox.koplugin`. Open **Tools → More tools → Dropbox → Browse and upload files** to select files and upload them with confirmation. The plugin also supplies the one-file **Upload to Dropbox** action in KOReader's long-press **Open with…** menu. It leaves local originals untouched and does not scan folders or upload files automatically.

### One-time Dropbox authorization

Dropbox sign-in is performed on the Windows PC, not on the Kindle. Download `Dropbox-PC-Setup.zip` from the latest GitHub release, extract it, and double-click `Dropbox-PC-Authorize.cmd`.

On the first run, the PC helper opens Dropbox in your normal Windows browser. Sign in and approve access there, then copy the one-time authorization code Dropbox displays and paste it into the PowerShell window. The helper stores a refresh token in the current Windows user's LocalAppData folder with user-only Windows permissions. Later runs reuse that authorization.

The helper starts a temporary, one-use transfer page on the PC. On the Kindle, open the printed local URL in the Browser, enter the six-digit PIN shown in PowerShell, and download `dropbox-uploader.txt`. The PC and Kindle must be on the same trusted private Wi-Fi network. The one-time importer stores the credentials and removes the downloaded transfer file after a successful import.

## USB overlay

The Rav Zvi USB Overlay Fix remains a separate optional KPM package. Routine Royal Road Kindle Tools upgrades do not reinstall or reapply it.

## Optional Batch Preparation

Batch Preparation remains separate from the regular KPM package. Existing KOReader Batch Preparation installations are not changed.
