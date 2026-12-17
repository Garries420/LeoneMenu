# Leone Menu updates

GitHub Pages serves the files in `main` under `/docs`. In Settings → Pages,
choose **Deploy from a branch**, then **main** and **/docs**. The feed is
available at https://garries420.github.io/LeoneMenu/ after deployment.

## Update alliance skins and gang names

Edit `github-ready/alliance-skins.html`. Use the `alliance-skins` block for
skin IDs and the `alliance-gangs` block for gang names. Each gang row uses
`Short name | Full name | RRGGBB`, with a six-digit hexadecimal color.

Run `python tools/publish_skins.py` to stamp the page with the current Swedish
date and time, create a dated HTML file, and update `skins/latest.json`.
Publish `alliance-skins.html`, the new dated file, and `skins/latest.json`
together under `docs/`. Leone Menu checks the feed on startup, on reload,
hourly, and from Home. Version 1.2.0 and later apply the gang names, skin IDs,
and date together from that revision.

## Update the menu

1. Advance the menu version in `release.json`, `src/main.lua`, and `src/core/Updates.lua`. Carry over after 9 (for example, 1.1.9 to 1.2.0 and 1.9.9 to 2.0.0).
2. Write a short player-facing `note` in `release.json` (up to 100 printable ASCII characters without braces). Run `python tools/build.py --rar` with WinRAR installed to generate the full archive and update feed.
3. Create a GitHub release at the matching `v` tag and upload the complete `Leone Menu V<version>.rar` as its install asset.
4. After the release is visible, publish the generated `LeoneMenu.lua` and `leone-update-v2.json` together under `docs/`.

Starting with 1.2.2, the updater compares the required file count in the feed
with the count in the installed bundle. A larger package opens a GitHub download
prompt and leaves the running Lua intact. Include instructions to close GTA and
merge the RAR's moonloader folder into the GTA folder in the release notes.

For an equal or smaller count, Leone verifies the script, version, package
fingerprint field and every required file against the new bundle before saving
settings and reloading only Leone Menu. A missing or changed dependency blocks
installation with a chat message. Keep the generated package footer format
compatible with older readers. The independent alliance HTML is excluded.
Keep runtime at 5 while the bundled files are unchanged.

Clients through 1.2.1 still use their own restart procedure for the first
upgrade. Keep the retired leone-update.json feed offline.

To restore the previous script, close GTA and copy
`moonloader/config/Leone Menu/LeoneMenu.previous.lua` over `moonloader/LeoneMenu.lua`.
