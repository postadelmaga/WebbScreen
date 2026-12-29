# Webb Screen

A KDE Plasma 6 wallpaper plugin that keeps your desktop stocked with fresh
imagery from the James Webb, Nancy Grace Roman and Hubble space telescopes.

[![License: GPL v3+](https://img.shields.io/badge/License-GPLv3+-blue.svg)](LICENSE)
![Plasma 6](https://img.shields.io/badge/KDE-Plasma%206-1d99f3)
![Pure QML](https://img.shields.io/badge/QML-no%20compilation-brightgreen)
[![openDesktop](https://img.shields.io/badge/openDesktop-Webb%20Screen-f7941d)](https://www.opendesktop.org/p/2370853/)

![The wallpaper mid-rotation, with the caption card and the settings page open](screenshots/desktop.png)

New Webb, Roman and Hubble releases from NASA Science and ESA/Webb are merged into one stream, deduplicated and sorted newest first. The plugin picks a picture,
downloads the sharpest version up to 25 MB, and optionally
names it in a small card on the desktop. Nothing to compile — when Plasma's
`executable` data engine (`plasma5support`) is present, image downloads and cache
housekeeping run through `curl`; otherwise the plugin still loads without error
and falls back to pure-QML `HEAD` probing and direct HTTPS streaming.

## Requirements

- KDE Plasma 6 (Qt 6 / KF6)
- `kpackagetool6` (`kf6-package` / `kpackage`) — to install the plugin
- `curl`, `file`, coreutils and `plasma5support` — optional at runtime, used for
  local disk caching, image measurement, cache pruning and *Save a Copy to
  Pictures*; without `plasma5support` the plugin loads cleanly in pure-QML
  streaming mode (`XMLHttpRequest` `HEAD` probes + direct HTTPS loading)

## Install

From within Plasma: *Configure Desktop and Wallpaper* → **Get New Plugins…** →
search for *Webb Screen*. It is published on
[openDesktop](https://www.opendesktop.org/p/2370853/), which is the same
catalogue that button reads from.

From source:

```sh
git clone https://github.com/postadelmaga/WebbScreen.git
cd WebbScreen
./install.sh
systemctl --user restart plasma-plasmashell.service
```

Then right-click the desktop → *Configure Desktop and Wallpaper* → wallpaper
type **Webb Screen**.

`install.sh` upgrades an existing installation in place, so re-running it after
a `git pull` is enough. To remove the plugin and its image cache:

```sh
./uninstall.sh
```

## Sources

| Source | Notes |
| --- | --- |
| **NASA Science — Webb** (`science.nasa.gov`) | `webbtelescope.org` (STScI) has been retired and now redirects here. Read through the WordPress REST API as *science assets*: one record per picture rather than per press release, each titled for what it shows, classified (photograph, artist concept, infographic, spectrum, video…) and listing its native size. The latest 200 items, as the original file when it fits the download budget, otherwise as a rendition up to 5000 px wide. **The main source.** |
| **NASA Science — Roman** (`science.nasa.gov`) | Official Nancy Grace Roman Space Telescope wide-field science releases from the same NASA Science / STScI asset stream (`roman-images`), classified, filtered and sized the same way as Webb. |
| **NASA Science — Hubble** (`science.nasa.gov`) | Official Hubble Space Telescope science releases from the same NASA Science / STScI asset stream (`hubble-images`), filtered to keep Hubble observations and sized the same way as Webb. |
| **ESA/Webb** (`esawebb.org`) | RSS image feed (the last 25 images); the CDN serves `large` (full-resolution), `wallpaper5`, `wallpaper4` and `screen` variants. Carries the same joint releases as NASA, plus ESA's own *Picture of the Month*, which appears nowhere else. |

Each source is a picture card in the wallpaper settings: click it to switch the
source on or off.
All enabled sources are merged and sorted newest first. A joint release goes out
from ESA and NASA at once under the same title, so the same picture is
recognised by its title and day and kept once — the NASA copy, which states its
size and can be rendered at exactly the width the screen needs.

Three earlier sources have been dropped. jwstapi.com needed a key and returned raw
instrument previews rather than press-ready pictures. The NASA Image and Video Library indexes only
the July 2022 first-release set and nothing since. Flickr's keyless public feed
stops at 1024 px, so with the screen-width floor on it contributed nothing; with
a key it mirrored the NASA releases already fetched in full.

## Update policy

Three modes, chosen in the wallpaper settings:

- **Rotate on a schedule** — a new picture every 5 seconds … 1 week. The very
  short intervals are there for trying the plugin out.
- **Only when a new image is published** — the wallpaper stays put until a
  source publishes something new, then switches to it.
- **Manually** — only via *Next Wallpaper Image* in the desktop context menu.

Rotating and polling are two independent clocks. Rotation moves through the
images already listed, so it costs one download per change at any interval and
never re-queries the APIs. The sources are checked separately every three hours
(ten minutes after a check that failed), and a switch only happens when one is
actually due.

The next picture is downloaded a few seconds after the current one appears, so
*Next Wallpaper Image* is immediate. Not on a metered connection, and not when
waiting for new releases.

In schedule mode, *Switch as soon as a source publishes a new image* makes a
fresh release take over immediately instead of waiting its turn. You can also
advance by hand at any time from the desktop context menu.

A release counts as new when it is dated after the newest one seen so far.
When several pictures land at once — a release usually brings a NIRCam and a
MIRI view — the newest is shown and the rest come up next in the rotation.

Which picture gets chosen is configurable too: the most recent one not shown
yet, or a random one.

A picture that cannot be downloaded is set aside for ten minutes and then tried
again; it never counts as shown, and a new release that failed is offered again
at the next check. *Check Now*, under *Advanced* in the settings, queries the sources at once and
switches only if they have something new, or if a scheduled change is overdue;
settings you have just changed must be applied first.

## What counts as an image

*Only real photographs* (on by default) leaves out artist concepts,
illustrations, infographics, graphics, diagrams, spectra, compass and annotated
versions, side-by-side comparisons, and the occasional press photo of the
observatory itself.

The Hubble stream is not classified the way Webb's is, so a Hubble picture must
also name the instrument that took it. That removes the explanatory graphics, at
the price of the few real photographs NASA files without one.

science.nasa.gov classifies every picture, so for both NASA Science sources
(Webb and Roman) the request itself asks for photographs only, and credits are
checked too to catch untagged illustrations. ESA's main RSS feed omits
categories, so its `graphics` category feed is queried alongside it to drop
items filed under *Graphics*, and all sources' titles and captions are matched
as well — `(artist's concept)`, `transmission spectrum`, `(NIRCam Compass
Image)`, "An illustration of…".

Joint releases also file the other observatories' frames next to the mission's
own: the Hubble view of the Cat's Head Nebula sits in the Webb stream beside the
NIRCam and MIRI ones. A picture whose title or instrument names another
telescope and not the source's own mission (Webb or Roman) is left out whatever
this setting says.

## History

The last 15 images are remembered — title, caption, credit, link, the cached
path and the exact variant URL — so stepping back works even after the cache
has pruned one: it is fetched again. Going back does not discard what is ahead;
showing a *new* image does, browser style.

## Resolution and cache

Each source offers the same picture in several sizes. The *Quality* setting
decides which one is fetched; nothing over 25 MB ever is, and a fixed 20 KB floor
rejects error pages served with a 200.

- **Best** (default) — NASA's original file when it is within 25 MB, otherwise
  the largest version that is. It is also the file *Save a Copy to Pictures*
  hands you.
- **Save data** — the smallest version that still covers the screen: on a
  1920-wide screen a typical NASA Science release is then 5 MB instead of 22 MB.
  Originals up to 6 MB are still preferred.

The original comes first because NASA's rendition service cannot always be
trusted: for some pictures it enlarges a small proxy to the size asked for, and
the result has all the pixels and none of the detail. Nothing in the answer
gives that away. Originals over 60 megapixels are left to the service, because
Qt refuses to decode them.

ESA's wallpaper sizes are fixed crops, enlarged by ESA when the original is
smaller than they are, so they are only used once the original has proved too
big for the budget.

Two kinds of picture are left out:

- **Too small** — one that would be enlarged on screen. With *Scaled and
  cropped* a picture must be both as wide and as tall as the screen in physical
  pixels (a 1746×982 desktop at 110 % is 1920×1080); the other modes fit it
  inside, where reaching either edge is enough.
- **Too tall or too wide** — with *Scaled and cropped*, one that would lose more
  than two thirds to the crop. *Scaled, keep proportions* shows these whole.

Both rules are applied twice: to the size the source states, before anything is
requested, and to the downloaded file, measured with `file`, which catches the
pictures whose size no source states (ESA's originals). A cached copy that no
longer qualifies — a bigger screen, another positioning — is replaced the same
way.

science.nasa.gov renders its images on the fly up to 5000 px wide (wider
requests silently fall back to a 1280 px thumbnail on NASA's side) and answers
neither `Content-Length` nor range requests, so dynamic rendition sizes are
estimated from pixel count (PNG ≈ 1.6 bytes/pixel, JPEG ≈ 0.3 bytes/pixel) and
re-checked after download — a variant that blew the budget is deleted and the
next smaller one is tried. TIFF originals are always fetched as renditions, which
are JPEG.
Every download and cached file is verified with `file` (`image/*` MIME type and
pixel dimensions) so HTML error pages served with HTTP 200 can never enter the
cache.

Images are cached in `~/.cache/webbscreen/`; the *Keep on disk* setting bounds
how many are retained (20 by default, oldest pruned first). On multi-monitor
setups, each screen pins its currently displayed file (`.active-<screen>`) so
pruning on one monitor never deletes an image still shown on another. Rotating
back onto an image still on disk costs nothing: the cache is checked in the same
shell that would have run the `HEAD` probes, so a switch onto a cached picture
makes no network requests at all. A cache entry is per image, not per variant: a
copy still large enough for the screen is kept even after changing *Quality* —
*Empty Cache*, under *Advanced* in the settings, if you want those re-fetched. That keeps the images on screen at the moment, so
that the desktop is not left bare at the next login.

## Caption

A small card in a corner of the desktop (bottom right by default) names what
you are looking at: the subject title, the telescope instrument (`NIRCam`,
`MIRI`, `WFC3`, etc.), a short description of the subject, and the credit line.
It respects Plasma's panel-free desktop area (`availableScreenRect`) so it stays
clear of top, bottom or side panels. On by default; the description and
instrument lines can be left out, and the card can be moved to any of the four
corners — or hidden entirely — in the wallpaper settings.

## Desktop context menu

Right-click the desktop:

- **Previous Wallpaper Image** — step back through the last 15 images
- **Next Wallpaper Image** — forward through the history, or a new image once you are
  back at the end; straight from the cached pool either way
- **About "…"** — open the source's page for the current image
- **Open Wallpaper Image** — open the cached file
- **Save a Copy to Pictures** — save a readable copy to `~/Pictures/WebbScreen/`
  and display a desktop notification (via `notify-send` when installed)

## Translations

Translations live in `po/` (currently English and Italian) and are compiled into
`package/contents/locale/` and installed to `~/.local/share/locale/` by
`./install.sh`. Run `./po/build.sh` after changing UI strings.

## Testing

`contents/code/sources.js` and `contents/code/commands.js` are plain JavaScript
with no QML dependencies and are covered by zero-dependency Node.js tests:

```sh
node --test tests/*.test.js
```

## Notes and known limitations

- Automatic polls and rotations pause on metered network connections (detected
  via NetworkManager's `Metered` property through `busctl`/`nmcli`); manual
  switches from the desktop menu still work. Can be toggled in settings.
- QML's `XMLHttpRequest` has no timeout, so a stalled request would otherwise
  hang an update forever; a five-minute watchdog unblocks it and invalidates any
  late callbacks from the timed-out attempt.
- The last fetch or download error is surfaced directly at the top of the
  wallpaper settings page as well as in `journalctl`.
- Plasma does not reload a wallpaper plugin while it is running: after an
  upgrade, restart plasmashell.

## Contributing

Bug reports and pull requests are welcome. Since everything is interpreted QML
and JavaScript, the edit cycle is `./install.sh` followed by a plasmashell
restart; `journalctl --user -f -u plasma-plasmashell.service` shows the plugin's
warnings.

## License

GPL-3.0-or-later — see [LICENSE](LICENSE).

The images themselves belong to their respective missions and carry their own
(generally permissive) terms: NASA/ESA/CSA/STScI/Caltech-IPAC. This project is
not affiliated with or endorsed by NASA, ESA, CSA, STScI or Caltech/IPAC.

The four sample pictures on the source cards in the settings
(`contents/ui/sources/`) are cropped and reduced from:

- [NGC 604](https://science.nasa.gov/asset/webb/ngc-604-nircam-image/) — NASA, ESA, CSA, STScI
- [Dark Clouds in Rosette Nebula](https://science.nasa.gov/asset/hubble/dark-clouds-in-rosette-nebula/) —
  NASA, ESA, STScI; image processing: Joseph DePasquale (STScI)
- [Orion Nebula](https://science.nasa.gov/asset/roman/orion-nebula/) — NASA, STScI, Caltech/IPAC;
  image processing: Joseph DePasquale (STScI), Robert Hurt (Caltech/IPAC), Alyssa Pagan (STScI),
  Dario Fadda (STScI), Maxime Rizzo (NASA-GSFC)
- [Pillars of gas protecting protostars](https://esawebb.org/images/potm2611e/) — ESA/Webb, NASA & CSA
