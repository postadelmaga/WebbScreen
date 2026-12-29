# openDesktop / KDE Store listing

Texts for the [product page](https://www.opendesktop.org/p/2370853/), which also
feeds `store.kde.org` and Plasma's *Get New Plugins…*.

For each release: upload the `webbscreen-<version>.tar.gz` attached to the GitHub
release as a **File**, archive the previous one, then update the version and the
changelog. The release workflow takes its notes from the changelog line below,
which must start with `<version> — `.

| Field | Value |
| --- | --- |
| Title | Webb Screen |
| Version | 1.4.0 |
| Category | Plasma 6 → Plasma 6 Wallpaper Plugins |
| License | GPL-3.0-or-later |
| Homepage | https://github.com/postadelmaga/WebbScreen |
| Tags | plasma6 wallpaper wallpaper-plugin jwst james-webb roman hubble nasa esa astronomy space qml kde |

## Summary

```text
Fresh James Webb, Hubble and Nancy Grace Roman imagery on your desktop, sized for your screen.
```

## Description

```text
Webb Screen turns your Plasma 6 desktop into a window on the universe, with the latest pictures from the James Webb, Hubble and Nancy Grace Roman space telescopes, straight from NASA and ESA.

 • Sharp on your screen: original files up to 25 MB, never enlarged. A data-saving mode is available.
 • Real photographs only, if you like: no artist concepts, diagrams or charts.
 • Changes on a schedule, when a new image is published, or by hand from the desktop menu.
 • The next picture is downloaded in advance, so moving on is quick.
 • Go back through the last 15 images, open the current one, read about it or save a copy.
 • An optional caption tells you what you are looking at.
 • Pauses automatic downloads on metered connections.

Pure QML, nothing to compile. Requires Plasma 6; curl and file are recommended, for keeping images on disk.

After installing, right-click the desktop → Configure Desktop and Wallpaper → Wallpaper type "Webb Screen". After an upgrade, log out and back in, or run:
  systemctl --user restart plasma-plasmashell.service

Source code and issues: https://github.com/postadelmaga/WebbScreen

The images belong to their respective missions (NASA/ESA/CSA/STScI/Caltech-IPAC) and carry their own terms. This project is not affiliated with or endorsed by them.
```

## Changelog

```text
1.4.0 — sharper images, taken from NASA's original files; the next image is downloaded in advance; picture and history survive a Plasma restart; redesigned, shorter settings. Removed: the jwstapi.com source, "Always the most recent", stretched and tiled positioning, and the size and check interval options.
1.3.1 — fixes the rotation getting stuck, images skipped or repeated, and new releases lost after a failed download; better filtering of Hubble diagrams.
1.3.0 — adds Hubble images, the instrument on the caption, a pause on metered connections and the Italian translation.
1.2.0 — adds Nancy Grace Roman images; fixes low resolution NASA images and rotation problems; keeps the caption clear of panels.
1.1.0 — picks up new Webb releases again; every picture is sized for your screen, never enlarged.
1.0.1 — fixes a freeze once every image had been shown.
1.0.0 — first public release.
```
