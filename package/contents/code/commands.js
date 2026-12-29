/*
 * WebbScreen — the shell commands run through the executable data engine.
 * SPDX-FileCopyrightText: 2026 postadelmaga
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Kept apart from main.qml so they can be exercised without a running Plasma:
 * every builder takes a `quote` function (Shell.quote) and returns a string for
 * /bin/sh.
 */

/**
 * Walks `candidates` in preference order — biggest first — and prints
 * "<bytes> <url>" for the first usable one. With none, exits 1 when the server
 * answered for every variant, or 5 when a failure may pass (no connection, a
 * timeout, 429 or a 5xx) and the picture is worth another try later.
 * A variant is usable when it answers 200 and either fits the budget or
 * declines to say how big it is.
 *
 * Servers that render images on the fly (assets.science.nasa.gov) answer
 * neither Content-Length nor range requests, and such a variant is reported
 * with a size of 0. Walking past it to look for a measurable one further down
 * would be four HEAD requests and four seconds on every science.nasa.gov
 * switch to arrive back at the same answer: a candidate list comes from a
 * single host, so if the first variant cannot be measured, none of them can.
 * Over-budget renditions are caught after the fact instead — downloadCommand
 * exits 3 and main.qml retries with the smaller candidates.
 */
function probeCommand(quote, userAgent, candidates, maxBytes, minBytes) {
    let command = "t=0; for u in";
    candidates.forEach(function (url) { command += " " + quote(url); });
    command += "; do "
        + "h=$(curl -sIL --max-time 20 -A " + quote(userAgent) + " \"$u\" 2>/dev/null); "
        + "c=$(printf '%s' \"$h\" | awk '{sub(/\\r$/,\"\")} /^HTTP\\//{c=$2} END{print c+0}'); "
        + "l=$(printf '%s' \"$h\" | awk '{sub(/\\r$/,\"\")} /^HTTP\\//{v=0} tolower($1)==\"content-length:\"{v=$2} END{print v+0}'); "
        + "if [ \"$c\" = \"200\" ]; then "
        + "if [ \"$l\" -le 0 ]; then printf '0 %s\\n' \"$u\"; exit 0; fi; "
        + "if [ \"$l\" -le " + maxBytes + " ] && [ \"$l\" -ge " + minBytes + " ]; "
        + "then printf '%s %s\\n' \"$l\" \"$u\"; exit 0; fi; "
        + "fi; "
        + "case \"$c\" in 0|408|429|5??) t=1;; esac; "
        + "done; [ \"$t\" -eq 1 ] && exit 5; exit 1";
    return command;
}

/**
 * Defines the shell function `large_enough FILE`, which measures the image and
 * succeeds when it is drawn on this screen without being enlarged — the same
 * rule as largeEnough() in sources.js, applied to the real pixels rather than
 * to what a source claims. `floor` is { width, height, fillsScreen } in
 * physical pixels, or null to accept anything.
 *
 * `file` reports the size of every format the sources serve. A JPEG line
 * also carries the pixel density ("density 1x1") ahead of the size, hence the
 * two-digit minimum and the last match. Two pixels of rounding are let
 * through; without `file`, or when it cannot tell, the image passes.
 */
/**
 * Defines `is_image FILE`, which rejects non-image payloads (such as HTML error
 * pages served with HTTP 200 and no Content-Length) when `file` is available.
 */
function isImageFunction() {
    return "is_image() { "
        + "command -v file >/dev/null 2>&1 || return 0; "
        + "case \"$(file -b --mime-type -- \"$1\" 2>/dev/null)\" in "
        + "image/*) return 0;; *) return 1;; esac; }; ";
}

/// Same limit as MAX_CROP in sources.js: a picture filling the screen may lose
/// at most two thirds to the crop.
var MAX_CROP = 3;

function largeEnoughFunction(floor) {
    if (!floor) {
        return "large_enough() { return 0; }; ";
    }
    const width = Math.floor(floor.width);
    const height = Math.floor(floor.height);
    const join = floor.fillsScreen ? " && " : " || ";
    return "large_enough() { "
        + "command -v file >/dev/null 2>&1 || return 0; "
        + "d=$(file -b -- \"$1\" 2>/dev/null | grep -oE '[0-9]{2,} ?x ?[0-9]{2,}' | tail -n 1 | tr -d ' '); "
        + "[ -n \"$d\" ] || return 0; "
        + "w=${d%x*}; h=${d#*x}; "
        + (floor.fillsScreen
            ? "[ $((w * " + height * MAX_CROP + ")) -ge $((h * " + width + ")) ] || return 1; "
              + "[ $((h * " + width * MAX_CROP + ")) -ge $((w * " + height + ")) ] || return 1; "
            : "")
        + "[ $((w + 2)) -ge " + width + " ]" + join
        + "[ $((h + 2)) -ge " + height + " ]; }; ";
}

/**
 * Resolves what to put on screen for an entry: the copy already in the cache
 * if there is one large enough for the screen, otherwise the best variant to
 * fetch. Prints either "cached <path>" or probeCommand's "<bytes> <url>".
 *
 * A cached copy too small for the screen — fetched for a smaller one, or
 * before a fill mode that needs more — is deleted, so that the download
 * replaces it instead of finding it in the way.
 *
 * Rotating back onto a picture still on disk used to walk the whole candidate
 * list with a HEAD request each before finding out that the download would be
 * skipped anyway — several round trips to a CDN, every time, for a file
 * sitting in ~/.cache. The lookup costs one glob in the shell that was going
 * to be started regardless.
 *
 * cacheStem() leaves nothing the shell or the glob would treat as special,
 * which is what lets the stem sit unquoted next to the directory.
 */
function resolveCommand(quote, userAgent, candidates, maxBytes, minBytes, cacheDir, entryId, floor) {
    return isImageFunction()
        + largeEnoughFunction(floor)
        + "for f in " + quote(cacheDir) + "/" + cacheStem(entryId) + ".*; do "
        + "case \"$f\" in *.part) continue;; esac; "
        + "[ -s \"$f\" ] || continue; "
        + "if is_image \"$f\" && large_enough \"$f\"; then printf 'cached %s\\n' \"$f\"; exit 0; fi; "
        + "rm -f -- \"$f\"; "
        + "done; "
        + probeCommand(quote, userAgent, candidates, maxBytes, minBytes);
}

/// True when a resolveCommand result names a file already in the cache.
function resolvedFromCache(stdout) {
    return /^cached\s/.test(String(stdout).trim());
}

/// Parses a probeCommand result into the chosen URL, or "" when there is none.
function probeResultUrl(stdout) {
    const line = String(stdout).trim();
    const match = line.match(/^\S+\s+([\s\S]+)$/);
    return match ? match[1] : "";
}

/**
 * Downloads `url` into `destination` via a scratch file, unless it is already
 * there (a history step may land on a file that was never pruned).
 *
 * The scratch name carries the shell's PID so that two downloads landing on the
 * same file cannot tread on each other; combined with the atomic rename, the
 * worst a collision can cost is a duplicate transfer, never a torn file.
 *
 * Exit codes: 0 done, 1 cache directory unusable, 2 transfer failed or payload
 * is not a valid image, 3 the variant is over budget (curl exits 63 on
 * --max-filesize; the trailing wc check catches servers that stream without
 * announcing a length up front), 4 the image is smaller than the screen needs
 * (see largeEnoughFunction; `floor` may be omitted to accept any size).
 */
function downloadCommand(quote, userAgent, cacheDir, url, destination, maxBytes, floor, minBytes) {
    const quotedDestination = quote(destination);
    const minCheck = minBytes > 0
        ? "if [ \"$sz\" -lt " + Math.floor(minBytes) + " ]; then rm -f \"$tmp\"; exit 2; fi; "
        : "";
    return isImageFunction()
        + largeEnoughFunction(floor || null)
        + "mkdir -p " + quote(cacheDir) + " || exit 1; "
        + "if [ -s " + quotedDestination + " ] && is_image " + quotedDestination
        + " && large_enough " + quotedDestination + "; then exit 0; fi; "
        + "tmp=" + quotedDestination + "\".$$.part\"; "
        + "curl -sfL --max-time 240 --max-filesize " + maxBytes
        + " -A " + quote(userAgent)
        + " -o \"$tmp\" " + quote(url) + "; rc=$?; "
        + "if [ \"$rc\" -ne 0 ]; then rm -f \"$tmp\"; "
        + "[ \"$rc\" -eq 63 ] && exit 3; exit 2; fi; "
        + "sz=$(wc -c < \"$tmp\" 2>/dev/null || echo 0); "
        + "if [ \"$sz\" -gt " + maxBytes + " ]; then rm -f \"$tmp\"; exit 3; fi; "
        + minCheck
        + "if ! is_image \"$tmp\"; then rm -f \"$tmp\"; exit 2; fi; "
        + "if ! large_enough \"$tmp\"; then rm -f \"$tmp\"; exit 4; fi; "
        + "mv -f \"$tmp\" " + quotedDestination;
}

/// Safe suffix for per-screen active-image pin files inside the shared cache.
function screenStem(screenKey) {
    const clean = String(screenKey || "").replace(/[^A-Za-z0-9._-]/g, "_");
    return clean.length > 0 ? clean : "default";
}

/// Records which cached image this screen is currently displaying, so another
/// monitor pruning the shared cache does not delete an image still on screen.
function pinActiveCommand(quote, cacheDir, fileName, screenKey) {
    const pinFile = cacheDir + "/.active-" + screenStem(screenKey);
    return "mkdir -p " + quote(cacheDir) + " 2>/dev/null || exit 0; "
        + "printf '%s\\n' " + quote(fileName) + " > " + quote(pinFile);
}

/// Keeps the `keep` most recent images plus `keepFileName` and every image
/// pinned by an active monitor (`.active-*`), and sweeps stale .part files
/// left behind by interrupted downloads and abandoned pin files.
function pruneCommand(quote, cacheDir, keep, keepFileName, screenKey) {
    const pinStep = keepFileName
        ? "printf '%s\\n' " + quote(keepFileName) + " > " + quote(".active-" + screenStem(screenKey)) + "; "
        : "";
    return "cd " + quote(cacheDir) + " 2>/dev/null || exit 0; "
        + pinStep
        + "find . -maxdepth 1 -name '*.part' -mmin +60 -delete 2>/dev/null; "
        + "find . -maxdepth 1 -name '.active-*' -mtime +30 -delete 2>/dev/null; "
        + "pinned=$(printf '%s\\n' " + quote(keepFileName || "") + "; cat .active-* 2>/dev/null); "
        + "ls -1t 2>/dev/null | grep -v '\\.part$' | tail -n +" + (keep + 1) + " | "
        + "while IFS= read -r f; do "
        + "printf '%s\\n' \"$pinned\" | grep -Fxq -- \"$f\" || rm -f -- \"$f\"; "
        + "done";
}

/// Builds a readable, filesystem-safe filename from an image title while
/// keeping the extension from `fallbackName`.
function safeFileName(title, fallbackName) {
    const fallback = String(fallbackName || "wallpaper.jpg");
    const extMatch = fallback.match(/(\.[A-Za-z0-9]+)$/);
    const ext = extMatch ? extMatch[1].toLowerCase() : ".jpg";
    const cleaned = String(title || "")
        .replace(/[\/\\:*?"<>|\x00-\x1f]/g, " ")
        .replace(/\s+/g, " ")
        .trim()
        .replace(/^\.+|\.+$/g, "")
        .slice(0, 120)
        .trim();
    return cleaned.length > 0 ? (cleaned + ext) : fallback;
}

/// Copies `source` into `targetDir/name` without overwriting.
/// Prints "saved <path>" when copied, or "exists <path>" when already present.
function saveCopyCommand(quote, source, targetDir, name) {
    const dest = targetDir + "/" + name;
    return "mkdir -p " + quote(targetDir) + " && "
        + "if [ -e " + quote(dest) + " ]; then printf 'exists %s\\n' " + quote(dest) + "; exit 0; fi; "
        + "cp -- " + quote(source) + " " + quote(dest) + " && printf 'saved %s\\n' " + quote(dest);
}

/// Sends a best-effort desktop notification when `notify-send` is installed.
function notifyCommand(quote, summary, body, icon) {
    return "command -v notify-send >/dev/null 2>&1 || exit 0; "
        + "notify-send -a 'Webb Screen' -i " + quote(icon || "preferences-desktop-wallpaper")
        + " -- " + quote(summary) + " " + quote(body);
}

/// Prints "<count> <bytes>" for cached image files in `cacheDir` (excluding
/// dotfiles such as `.active-*` and in-flight `*.part` files).
function cacheStatsCommand(quote, cacheDir) {
    const dir = cacheDir ? quote(cacheDir) : "\"${XDG_CACHE_HOME:-$HOME/.cache}/webbscreen\"";
    return "d=" + dir + "; "
        + "[ -d \"$d\" ] || { printf '0 0\\n'; exit 0; }; "
        + "c=0; b=0; "
        + "for f in \"$d\"/*; do "
        + "[ -f \"$f\" ] || continue; "
        + "case \"$f\" in *.part) continue;; esac; "
        + "s=$(wc -c < \"$f\" 2>/dev/null || echo 0); "
        + "c=$((c + 1)); b=$((b + s)); "
        + "done; printf '%s %s\\n' \"$c\" \"$b\"";
}

/// Exits 0 when NetworkManager reports the active connection is metered
/// (explicitly or guessed, e.g. mobile hotspot), and 1 otherwise. Fails open
/// (exits 1) on systems without NetworkManager / busctl / nmcli.
function meteredCheckCommand() {
    return "if command -v busctl >/dev/null 2>&1; then "
        + "m=$(busctl get-property org.freedesktop.NetworkManager /org/freedesktop/NetworkManager "
        + "org.freedesktop.NetworkManager Metered 2>/dev/null | awk '{print $2}'); "
        + "case \"$m\" in 1|3) exit 0;; 0|2|4) exit 1;; esac; "
        + "fi; "
        + "if command -v nmcli >/dev/null 2>&1; then "
        + "nmcli -t -f GENERAL.METERED dev show 2>/dev/null | grep -qi 'yes' && exit 0; "
        + "fi; exit 1";
}

/// Empties the cache except for the images on screen right now (`.active-*`):
/// Plasma loads those again at the next login, possibly before the network is up.
function clearCacheCommand() {
    return "cd \"${XDG_CACHE_HOME:-$HOME/.cache}/webbscreen\" 2>/dev/null || exit 0; "
        + "pinned=$(cat .active-* 2>/dev/null); "
        + "for f in *; do "
        + "[ -f \"$f\" ] || continue; "
        + "printf '%s\\n' \"$pinned\" | grep -Fxq -- \"$f\" || rm -f -- \"$f\" || exit 1; "
        + "done";
}

/// The cache file name for an entry, minus the extension: every variant of
/// the same image shares it, so it doubles as the glob for "do we already
/// have this one?". Reduced to characters no shell and no glob reads as
/// special.
function cacheStem(entryId) {
    return String(entryId).replace(/[^A-Za-z0-9._-]/g, "_");
}

/// Cache file name for an entry, derived from its id and the chosen variant.
function cacheFileName(entryId, url) {
    const ext = String(url).match(/\.(jpe?g|png|tiff?|webp)(?:[?#]|$)/i);
    // NASA's rendition service turns TIFF masters into JPEG.
    if (ext && /^tif/i.test(ext[1]) && /\/dynamicimage\//.test(url)) {
        return cacheStem(entryId) + ".jpg";
    }
    return cacheStem(entryId) + (ext ? "." + ext[1].toLowerCase() : ".jpg");
}
