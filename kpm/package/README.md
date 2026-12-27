# Royal Road Kindle Tools — KPM package

This package provides a **read-only LIPC diagnostic for Kindle WebReader**, KPM maintenance, Dropbox upload support, and the existing KOReader plugins. The older standalone process-health diagnostic has been retired from installation and removed from the package cache. The native KPP Mods probe and project KPP recovery launchers are also retired from deployment.

## Installed launchers

- **KPM-Update-All** — refreshes repositories, upgrades packages, applies the deployment policy, removes retired launchers and cached scripts, and writes the version report.
- **RR-WebReader-IPC-Diagnostic** — a detached two-minute, read-only LIPC inventory and URI-property test. It lists relevant service/property names and access flags without verbose values, then queries only string properties whose access flag is strictly `r`. URL credentials, query strings, and fragments are redacted. It uploads a report to `/Kindle tests`.

## RR-WebReader-IPC-Diagnostic

Run **RR-WebReader-IPC-Diagnostic.sh** once, then use the Kindle normally and open Royal Road during the two-minute observation window. The worker runs independently, so the launcher does not need to remain open.

The report includes:
- Relevant WebReader, browser, and WebKit LIPC service/property names and access flags.
- Results from strictly read-only URI/URL string properties, if the firmware exposes any.
- The active application value when the read-only app-manager property is available.
- Repeated snapshots during the two-minute observation window.

It is deliberately limited. It does **not** load code into WebReader, read browser memory, cookies, page text, browser databases, process command lines, or environment variables. It does not use LIPC setters, events, action properties, or verbose property-value inventory. A URL is reported only if a suitable strictly read-only LIPC property exists.

The IPC diagnostic does not call the KPP Mods CLI, `opkg`, SDK activation, or any runtime command. It does not enable/disable extensions, edit settings, or start, stop, signal, or restart any Kindle process or service. Its local reports and upload-status files are stored under `/mnt/us/.royalroadtools/webreader-diagnostic/`. The private Dropbox helper uploads the completed report; if uploading fails, the local report is retained.

## Retired KPP-dependent tools

The deployment policy removes the old visible launchers for the native WebView probe, its runtime diagnostic, KPP-specific process/recovery diagnostics, the KPP setup launcher, and KPP Recovery. It also stops requesting installation of the native probe payload and the project recovery watchdog.

This is **not** an uninstall of upstream KPP Mods. The update does not remove the existing SDK, KPP Mods package, pre-existing extension files, or user data, and it does not change saved extension settings. It does not attempt to repair the Kindle UI or restart KPP. Do not use the retired KPP Recovery or native probe launchers.

## KPM cleanup

The installed/retired inventory exists in one `deployment-policy.tsv` file. The package installer and updater use that same list. Retired launchers are removed from the visible Documents root, and retired scripts are removed from the cached package directory. This specifically removes the superseded `RR-WebReader-Diagnostic.sh` while retaining `RR-WebReader-IPC-Diagnostic.sh`. Ordinary books, EPUBs, browser data, unrelated bookmarks, and other user files are preserved. Only a short cleanup count is added to `KPM-Update-All.log`.

## Dropbox support and KOReader plugin

The private uploader is installed outside Documents at `/mnt/us/.royalroadtools/dropbox-uploader/dropbox-auto-upload.sh`. The WebReader IPC diagnostic calls this helper after it has saved the report locally. It uses the existing private authorization file at `Documents/.royalroadtools/dropbox-uploader.conf`; no Dropbox sign-in is required for each report.

The manual **Dropbox for KOReader** plugin is installed at `/mnt/us/koreader/plugins/dropbox.koplugin`. Open **Tools → More tools → Dropbox → Browse and upload files** to select files and upload them with confirmation. The plugin also supplies the one-file **Upload to Dropbox** action in KOReader's long-press **Open with…** menu. It leaves local originals untouched and does not scan folders or upload files automatically.

### One-time Dropbox authorization

Dropbox sign-in is performed on the Windows PC, not on the Kindle. Download `Dropbox-PC-Setup.zip` from the latest GitHub release, extract it, and double-click `Dropbox-PC-Authorize.cmd`.

On the first run, the PC helper opens Dropbox in your normal Windows browser. Sign in and approve access there, then copy the one-time authorization code Dropbox displays and paste it into the PowerShell window. The helper stores a refresh token in the current Windows user's LocalAppData folder with user-only Windows permissions. Later runs reuse that authorization.

The helper starts a temporary, one-use transfer page on the PC. On the Kindle, open the printed local URL in the Browser, enter the six-digit PIN shown in PowerShell, and download `dropbox-uploader.txt`. The PC and Kindle must be on the same trusted private Wi-Fi network. The one-time importer stores the credentials and removes the downloaded transfer file after a successful import.

## USB overlay

The Rav Zvi USB Overlay Fix remains a separate optional KPM package. Routine Royal Road Kindle Tools upgrades do not reinstall or reapply it.

## Optional Batch Preparation

Batch Preparation remains separate from the regular KPM package. Existing KOReader Batch Preparation installations are not changed.
