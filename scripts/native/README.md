# Native KPP test research

The previous experimental helper in this directory opened a second, offscreen WebKit view for the last-known Royal Road URL. It was retired because the new WebKit instance did not share the current KPP browser session and could receive a CAPTCHA challenge.

The active test is now `kpm/package/scriptlets/KPP-InPage-Text-Test-Install.sh`. It installs a bookmarklet that reads only the DOM already rendered in the open KPP tab. No native helper or offscreen browser is required.
