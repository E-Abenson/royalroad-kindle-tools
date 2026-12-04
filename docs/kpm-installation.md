# Kindle installation and maintenance

## KPM Update All

Open **KPM-Update-All** to refresh repositories and upgrade installed KPM packages.

Only after the upgrade succeeds does Update All run its built-in retired-artifact cleanup and regenerate the version report. There is no separate cleanup launcher, helper, queue, completed-items history, or cleanup log. The ordinary `KPM-Update-All.log` contains only a brief cleanup count.

Cleanup removes only the fixed retired test launchers, outputs, stale cache entries, and named legacy project files. It preserves books, EPUBs, browser data, unrelated bookmarks, the USB overlay, and other user files.

## Current KPM launchers

- **KPM-Update-All** — repository refresh, package upgrade, retired-artifact cleanup, and version-report refresh.
- **KPP-WebKit-Process-Check** — read-only process/WebKit mapping and X11 window-owner metadata check. It writes `Documents/KPP-WebKit-Process-Check.txt`.

There is currently no working KPP page-text reader. The native bridge exporter, Hermes bundle exporter, USB screen inspector, offscreen page-capture experiment, and same-tab bookmarklet experiment are retired. JavaScript bookmarks are not a valid trigger on this device.

The next KPP test correlates the X11 window's `_NET_WM_PID` and `WM_CLASS` with the processes that have WebKit mapped. It does not read window titles, URLs, page content, or process memory, and it does not invoke LIPC or browser actions.

## Batch Preparation is optional

The optional repair launcher, patch helper, and source archive remain under `optional/batch-prepare/` in the repository only. They are not part of routine KPM installation. An already-installed KOReader plugin is left untouched.
