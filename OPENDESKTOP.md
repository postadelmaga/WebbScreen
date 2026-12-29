# openDesktop / KDE Store Listing

Material for updating the product listing on [openDesktop](https://www.opendesktop.org/p/2370853/) (also mirrored on `store.kde.org` and Plasma's *Get New Plugins…*).

- **Product URL**: https://www.opendesktop.org/p/2370853/
- **Category**: `Plasma 6` → `Plasma 6 Wallpaper Plugins` (`store.kde.org/browse?cat=715`)
- **Archive to upload**: `webbscreen-1.4.0.tar.gz` (generated via `tar -czf webbscreen-1.4.0.tar.gz -C package .`, same archive attached to the GitHub release). Upload as a **File** (not an external link) and archive/deactivate the previous version so Plasma proposes the upgrade.

## Title

```text
Webb Screen
```

## Summary / One-liner

```text
Always-fresh James Webb, Nancy Grace Roman and Hubble Space Telescope imagery on your desktop — every new release, sized for your screen, pure QML.
```

## Version

```text
1.4.0
```

## License

```text
GPL-3.0-or-later
```

## Link / Homepage

```text
https://github.com/postadelmaga/WebbScreen
```

## Tags

```text
plasma6 wallpaper wallpaper-plugin jwst james-webb roman hubble nasa esa astronomy space qml kde
```

## Description

```text
Webb Screen keeps your Plasma 6 desktop stocked with fresh imagery from the James Webb, Nancy Grace Roman and Hubble space telescopes. Every new release is picked up as it is published — each of its pictures, not just the press cover — sized for your screen, and named in a small card on the desktop.

Pure QML: nothing to compile. Downloads and cache housekeeping run through curl when Plasma's "executable" data engine (plasma5support) is present, and fall back cleanly to pure-QML HEAD probing and direct streaming when it is not.

SOURCES, EACH TOGGLEABLE
 • NASA Science — Webb (science.nasa.gov) — the stream that inherited webbtelescope.org. Every picture of every release, each with its native size and image credit; the main source.
 • NASA Science — Roman (science.nasa.gov) — official wide-field science imagery from the Nancy Grace Roman Space Telescope on science.nasa.gov (STScI).
 • NASA Science — Hubble (science.nasa.gov) — official science imagery from the Hubble Space Telescope on science.nasa.gov (STScI).
 • ESA/Webb (esawebb.org) — the same joint releases, plus ESA's own Picture of the Month, which appears nowhere else. A picture published by both is shown once.

THREE UPDATE POLICIES
 • Rotate on a schedule, from 5 seconds to 1 week.
 • Only when a source actually publishes a new image.
 • Manually, from the desktop context menu.
Rotating and polling are two independent clocks, so a short rotation interval never re-queries the APIs — it walks the pool already fetched. In schedule mode a brand-new release can be made to take over immediately. The next picture is fetched ahead of time, so moving on is immediate.

SIZED FOR YOUR SCREEN
Pictures are never shown enlarged. The plugin works out what your screen needs in physical pixels — fractional scaling included — and for the positioning you chose: cropped pictures must be both as wide and as tall as the screen, fitted ones must reach one edge, and those so tall or so wide that cropping would hide most of them are left out. By default you get NASA's original file up to 25 MB; a data-saving mode fetches just enough for your screen. Every download is verified and measured before it is shown, and a cached copy too small for a new screen is fetched again.

ONLY REAL PHOTOGRAPHS
On by default: artist concepts, illustrations, infographics, diagrams, spectra, compass and annotated versions and side-by-side comparisons are left out, as are Hubble-only frames filed in joint releases.

BROWSER-STYLE HISTORY
The last 15 images are remembered — title, caption, credit, link, cached path — so stepping back works even after the cache has pruned one: it is fetched again.

DESKTOP CONTEXT MENU
Previous / Next Wallpaper Image, About "…" (opens the source's page), Open Wallpaper Image, and Save a Copy to Pictures.

CAPTION CARD
A small card in any corner of the desktop names what you are looking at: the subject title, a short description and the credit line. Automatically stays clear of Plasma panels (availableScreenRect). Fully optional.

REQUIREMENTS
KDE Plasma 6, kpackagetool6 (kf6-package); curl and file (optional, for local disk caching and size verification).

INSTALL FROM THIS ARCHIVE
  kpackagetool6 --type Plasma/Wallpaper --install webbscreen-1.4.0.tar.gz
  systemctl --user restart plasma-plasmashell.service
Upgrading from an earlier version: use --upgrade instead of --install.
Then right-click the desktop → Configure Desktop and Wallpaper → wallpaper type "Webb Screen".

Source, issue tracker and installer script:
https://github.com/postadelmaga/WebbScreen

Licensed GPL-3.0-or-later. The images belong to their respective missions — NASA/ESA/CSA/STScI/Caltech-IPAC — and carry their own terms. This project is not affiliated with or endorsed by NASA, ESA, CSA, STScI or Caltech/IPAC.
```

## Changelog

```text
1.4.0 — sharper images: NASA's original file is preferred whenever it is within 25 MB, instead of a resized copy that could come out blurred, and pictures too tall or too wide to be cropped sensibly are skipped; the next image is downloaded in advance, so Next is immediate (not on metered connections); the current picture and the history now survive a Plasma restart; the caption changes together with the picture; redesigned, shorter settings, with sources as picture cards and maintenance under Advanced. Removed: the jwstapi.com source, the "Always the most recent" choice, stretched and tiled positioning, and the download size, check interval and minimum size options, which now take care of themselves.
1.3.1 — fixes Next and the rotation getting stuck when history could no longer be fetched, images skipped after a dropped connection, new releases lost after one failed download, "Always the most recent" ignoring Next, and repeats with a deep archive; tighter Hubble filtering of diagrams; Check Now only switches for something new; Empty Cache keeps the images on screen; a failing source is reported in settings.
1.3.0 — adds Hubble Space Telescope imagery (science.nasa.gov), multi-page NASA archive depth, ESA Graphics category and tighter non-sky filtering, telescope instrument on the caption card, readable filenames & desktop notifications when saving copies, metered-connection pause, multi-monitor cache protection, status/cache controls in settings, Italian translation and automated tests/CI.
1.2.0 — adds Nancy Grace Roman Space Telescope imagery (science.nasa.gov); fixes NASA dynamicimage >5000 px thumbnail fallback, rotation timer starvation during polls, async race conditions, HTML error cache validation and ComboBox Defaults sync; removes hard plasma5support import with pure-QML HEAD fallback; keeps the caption card clear of Plasma panels; surfaces the last error in settings.
1.1.0 — picks up new Webb releases again (the main source had stalled); every picture sized for your screen and fill mode, never enlarged; Flickr and the NASA Image Library dropped; see the GitHub release notes.
1.0.1 — fixes a freeze once every image in the pool had been shown; see the GitHub release notes.
1.0.0 — first public release.
```
