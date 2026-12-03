# Royal Road Kindle Tools — KPM package

This package installs one user-facing launcher in Documents: **KPM-Update-All**. It also maintains a private version-report helper, the KPM-managed ScreenLockPin plugin, and the separate manual Dropbox KOReader file-browser plugin.

## One deployment policy

`deployment-policy.tsv` is the single source of truth for what is installed, what is retired, and which standalone KPM packages are optional. The core installer, KPM Update All cleanup, repository-index publisher, and build validation all consume or verify this same file. The only Documents launcher in the current policy is KPM Update All.

The former KPP JavaScript bundle exporter, native bridge exporter, USB screen inspector, and Rav Zvi overlay installer launcher are retired. Their launchers and known output files are removed from existing installations; their source files are excluded from the new core package. The Rav Zvi overlay itself remains a separate optional package and is not removed.

There is currently **no working KPP page-text reader** in this package. The same-tab test was implemented as a JavaScript bookmarklet, but tapping JavaScript bookmarks in this Kindle browser does not execute them. The bookmarklet installer has therefore been removed. The previous offscreen WebKit experiment is retired too because it used a separate browser session and did not share the signed-in KPP session.

The native and Hermes investigations have not found a supported read-only interface for the active page's DOM, HTML, or text. KPP's `getLastOpenPage` returns history metadata. Its `invokeAction` property routes through a `ChromeInvoke` action-dispatch path, but its accepted payload and any page-reading capability remain unverified. No guessed action payloads are sent.

KPM Update All removes obsolete browser experiments, retired launchers and outputs listed in deployment-policy.tsv, and their known package-cache remnants. It preserves unrelated bookmarks, browser data, books, and EPUBs.

## Automatic cleanup

The active/retired inventory exists only in `deployment-policy.tsv`, not as separate conflicting install and cleanup lists. CI rejects retired launchers if they reappear in the build. After a KPM upgrade, the running updater explicitly invokes the newly installed KPM Update All in cleanup-only mode, so the first run applies the new policy instead of stale rules. There is no extra cleanup helper, queue, completed-items ledger, or cleanup log. The cleanup preserves books, EPUBs, browser data, unrelated bookmarks, and unrelated files.

Only a brief cleanup count is added to the ordinary `KPM-Update-All.log`.

## USB overlay

The Rav Zvi USB Overlay Fix remains a separate optional KPM package for manual recovery or installation. It is not bundled, staged, or installed by this core package. Existing overlay files and the custom USB background are left untouched by core cleanup.

## Dropbox plugin for KOReader

This package also installs the separate **Dropbox for KOReader** extension at `/mnt/us/koreader/plugins/dropbox.koplugin`. In KOReader, open **Tools → Dropbox → Browse and upload files**. Navigate Kindle storage, select one or more files, then choose **Upload selected**. Uploads require confirmation, show progress, and leave local originals untouched.

The manual file browser is independent of the KPM test-uploader workflow. Both use the same private three-line credential file, `Documents/.royalroadtools/dropbox-uploader.conf`: Dropbox App Key, offline refresh token, and KPM destination. The plugin preserves the third line and stores its own destination preference separately in KOReader settings.

## Optional Batch Preparation

The repair launcher and source archive are retained in `optional/batch-prepare/` in the repository only. A previously installed KOReader plugin is not removed or changed.
