/*
 * WebbScreen — James Webb Space Telescope wallpapers for KDE Plasma 6.
 * SPDX-FileCopyrightText: 2026 postadelmaga
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import QtCore
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Effects
import QtQuick.Window

import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid

import "../code/commands.js" as Commands
import "../code/sources.js" as Sources

WallpaperItem {
    id: root

    readonly property string domain: "plasma_wallpaper_org.kde.webbscreen"

    readonly property string cacheDir:
        Sources.stripFileUrl(StandardPaths.writableLocation(StandardPaths.GenericCacheLocation)) + "/webbscreen"
    readonly property string picturesDir:
        Sources.stripFileUrl(StandardPaths.writableLocation(StandardPaths.PicturesLocation)) + "/WebbScreen"

    /// Settings saved by older versions may still say "stretched" or "tiled".
    readonly property int imageFillMode:
        root.configuration.FillMode === Image.PreserveAspectFit || root.configuration.FillMode === Image.Pad
            ? root.configuration.FillMode : Image.PreserveAspectCrop
    readonly property url imageSource: {
        const path = root.configuration.CurrentImagePath;
        if (path.length === 0) {
            return "";
        }
        return /^[a-z]+:\/\//.test(path) ? path : "file://" + path.split("/").map(encodeURIComponent).join("/");
    }

    /// True while a source query or a download is in flight.
    property bool busy: false
    /// Last error, surfaced in the config dialog (via LastStatusMessage) and on the console.
    property string statusMessage: ""
    /// Monotonic generation token: bumped whenever a new operation starts,
    /// the pool is invalidated, or the watchdog times out, so stale async
    /// callbacks cannot clobber newer state.
    property int operationId: 0
    /// Guards against infinite refetch loops when a file cannot be decoded.
    property string lastFailedPath: ""

    /// Usable desktop area excluding Plasma panels (relative to the wallpaper
    /// item). On a desktop containment, ContainmentItem inherits PlasmoidItem
    /// and exposes a reactive `availableScreenRect`; on the lock screen or in
    /// previews, fall back to the full wallpaper bounds.
    readonly property rect availableArea: {
        let item = root.parent;
        while (item) {
            const rect = item.availableScreenRect;
            if (rect !== undefined && rect.width > 0 && rect.height > 0) {
                const x = Math.max(0, Math.min(rect.x, root.width));
                const y = Math.max(0, Math.min(rect.y, root.height));
                const w = Math.max(0, Math.min(rect.width, root.width - x));
                const h = Math.max(0, Math.min(rect.height, root.height - y));
                return Qt.rect(x, y, w, h);
            }
            item = item.parent;
        }
        return Qt.rect(0, 0, root.width, root.height);
    }

    function setStatus(message) {
        const text = String(message || "");
        root.statusMessage = text;
        root.configuration.LastStatusMessage = text;
    }

    /// Everything the sources returned last time, newest first, never reordered.
    property var pool: []
    /// The pool ordered for the switch in progress.
    property var queue: []
    property int attempt: 0
    property double poolFetchedAt: 0
    /// Entries that could not be used, by id, with the time (ms) until which
    /// they are passed over: Infinity for a picture that can never do under the
    /// current settings, a few minutes when the network may be to blame. Kept
    /// apart from SeenIds, so a dropped connection never counts as "shown".
    property var rejected: ({})
    readonly property int retryAfterMs: 10 * 60 * 1000
    /// Releases the switch in progress is meant to show, and the date to record
    /// as the newest known one once it has settled (0 when there is none).
    property var freshEntries: []
    property double pendingNewest: 0
    /// Sources that failed during the last query while others answered.
    property string sourceErrors: ""

    /// How often the sources are asked for new releases, which come out a few
    /// times a week. A failed check is repeated after `retryAfterMs`.
    readonly property int checkIntervalMs: 3 * 60 * 60 * 1000
    /// How long a fetched pool may be reused before a switch queries the
    /// sources again. Longer than the interval above, so that rotation leaves
    /// that to the regular check, whatever its own pace.
    readonly property int poolTtlMs: 2 * root.checkIntervalMs

    /// The next image, fetched ahead of time so that switching to it is
    /// immediate: the id of the one in the cache, and of the one on its way.
    property string prefetchedId: ""
    property string prefetchingId: ""
    /// Bumped to abandon a prefetch, as operationId is for a switch.
    property int prefetchOp: 0
    /// Set when a switch needs the very image being prefetched: called once
    /// that is settled, instead of downloading the same file twice.
    property var prefetchWaiter: null

    /// What the caption card describes. Follows the picture on screen, not the
    /// configuration, which changes before the new picture is decoded.
    property var caption: ({ title: "", instrument: "", description: "", credit: "", sourceName: "" })

    /* ------------------------------------------------------------ helpers */

    function sourceConfig() {
        const enabled = [];
        if (root.configuration.SourceNasaScience) {
            enabled.push("nasascience");
        }
        if (root.configuration.SourceNasaRoman) {
            enabled.push("nasaroman");
        }
        if (root.configuration.SourceNasaHubble) {
            enabled.push("nasahubble");
        }
        if (root.configuration.SourceEsa) {
            enabled.push("esa");
        }
        return {
            enabledSources: enabled,
            maxBytes: root.maxBytes(),
            targetWidth: root.targetWidth(),
            targetHeight: root.targetHeight(),
            fillsScreen: root.fillsScreen(),
            matchScreen: root.configuration.MatchScreenResolution,
            photographsOnly: root.configuration.PhotographsOnly
        };
    }

    /// No file larger than this is ever fetched.
    function maxBytes() {
        return 25 * 1024 * 1024;
    }

    /**
     * The smallest image worth putting on this screen, for the size check run
     * on the downloaded file. Mirrors what sourceConfig() hands the sources for
     * the variants they offer.
     */
    function sizeFloor() {
        return {
            width: root.targetWidth(),
            height: root.targetHeight(),
            fillsScreen: root.fillsScreen()
        };
    }

    /// Cropping covers the whole screen, so the picture has to
    /// be both wide and tall enough; the other modes fit it inside, where
    /// reaching either edge is enough.
    function fillsScreen() {
        return root.imageFillMode === Image.PreserveAspectCrop;
    }

    /// The screen in physical pixels: the widest and the tallest this desktop
    /// spans. It is the floor under which a variant is too small to bother
    /// with, and — when MatchScreenResolution is on — also the ceiling, since
    /// the Image decodes no more than this anyway.
    ///
    /// Floored, never rounded: on a fractionally scaled output the logical size
    /// times the scale factor lands just above the panel's real pixel count
    /// (1746 x 1.1 = 1920.6 on a 1920 px screen), and rounding up would reject
    /// the 1920-wide variant that matches the screen exactly — which is the one
    /// width every source offers.
    function targetWidth() {
        return Math.floor(Math.max(root.width, Screen.width) * Screen.devicePixelRatio);
    }

    function targetHeight() {
        return Math.floor(Math.max(root.height, Screen.height) * Screen.devicePixelRatio);
    }

    /// A sanity floor only: enough to reject error pages served with a 200.
    function minBytes() {
        return 20 * 1024;
    }

    /// True when the last switch is at least `ms` old (the rotation interval
    /// by default), or when there has never been one.
    function intervalElapsed(ms) {
        const last = Date.parse(root.configuration.LastUpdateTime);
        if (isNaN(last)) {
            return true;
        }
        return (Date.now() - last) >= (ms === undefined ? root.rotateIntervalMs() : ms);
    }

    function rotateIntervalMs() {
        return Math.max(5, root.configuration.UpdateIntervalSeconds) * 1000;
    }

    /// How many images back you can step. Each entry carries what the caption
    /// needs plus the variant URL, so a pruned image can be fetched again.
    readonly property int historyLimit: 15
    readonly property bool canGoBack: root.configuration.HistoryIndex > 0

    function historyList() {
        try {
            const parsed = JSON.parse(root.configuration.History || "[]");
            return Array.isArray(parsed) ? parsed : [];
        } catch (e) {
            return [];
        }
    }

    function recordHistory(entry, path, sourceUrl) {
        let list = root.historyList();
        const index = root.configuration.HistoryIndex;
        // Showing something new drops whatever was ahead of the cursor.
        if (index >= 0 && index < list.length - 1) {
            list = list.slice(0, index + 1);
        }
        if (list.length === 0 || list[list.length - 1].id !== entry.id) {
            list.push({
                id: entry.id,
                title: entry.title,
                description: entry.description,
                credit: entry.credit,
                instrument: entry.instrument || "",
                sourceName: entry.sourceName,
                infoUrl: entry.infoUrl,
                path: path,
                url: sourceUrl
            });
        }
        if (list.length > root.historyLimit) {
            list = list.slice(list.length - root.historyLimit);
        }
        root.configuration.History = JSON.stringify(list);
        return list.length - 1;
    }

    function resetPool() {
        root.operationId++;
        root.busy = false;
        root.pool = [];
        root.poolFetchedAt = 0;
        root.rejected = {};
        root.freshEntries = [];
        root.pendingNewest = 0;
        root.sourceErrors = "";
        root.cancelPrefetch();
        root.rescheduleTimer();
    }

    function poolIsFresh() {
        return root.pool.length > 0 && (Date.now() - root.poolFetchedAt) < root.poolTtlMs;
    }

    function screenKey() {
        return (Screen && Screen.name) ? String(Screen.name) : "default";
    }

    /// The name of a file directly inside the cache, "" for anything else.
    function cachedFileName(pathOrUrl) {
        const path = String(pathOrUrl || "");
        const prefix = root.cacheDir + "/";
        const fileName = path.indexOf(prefix) === 0 ? path.slice(prefix.length) : "";
        return fileName.indexOf("/") === -1 ? fileName : "";
    }

    function pinCurrentInCache(pathOrUrl) {
        if (!shell.isAvailable()) {
            return;
        }
        const fileName = root.cachedFileName(pathOrUrl);
        if (fileName.length > 0) {
            shell.run(Commands.pinActiveCommand(shell.quote, root.cacheDir, fileName, root.screenKey()), null);
        }
    }

    /// Runs `proceed()` unless this is an automatic operation on a metered
    /// network connection and SkipOnMetered is enabled.
    function runIfUnmetered(force, op, proceed) {
        if (force || !root.configuration.SkipOnMetered || !shell.isAvailable()) {
            proceed();
            return;
        }
        shell.run(Commands.meteredCheckCommand(), function (result) {
            if (op !== root.operationId) {
                return;
            }
            if (result.code === 0) {
                console.log("WebbScreen: skipping automatic download on metered connection");
                root.busy = false;
                root.retryCheckSoon();
                root.ensureRotation();
                return;
            }
            proceed();
        });
    }

    function markSeen(id) {
        const seen = (root.configuration.SeenIds || []).filter(entryId => entryId !== id);
        seen.push(id);
        // Fixed, and above what every source at full depth can offer: a cap
        // derived from the pool would cut the list short whenever the pool is
        // not loaded yet, as after every Plasma restart.
        root.configuration.SeenIds = seen.slice(Math.max(0, seen.length - 2000));
    }

    /// Passes over an entry: for good when `permanent`, otherwise for a while.
    function reject(entry, permanent) {
        root.rejected[entry.id] = permanent ? Infinity : Date.now() + root.retryAfterMs;
        if (permanent) {
            root.markSeen(entry.id);
        }
    }

    function isRejected(entry) {
        return root.rejected[entry.id] > Date.now();
    }

    /**
     * Records the newest release date once a switch has settled. A new release
     * that failed for a passing reason stays "new", so the next poll offers it
     * again instead of losing it.
     */
    function settleNewest() {
        if (root.pendingNewest <= 0) {
            return;
        }
        let newest = root.pendingNewest;
        root.freshEntries.forEach(entry => {
            if (root.isRejected(entry) && root.rejected[entry.id] !== Infinity) {
                newest = Math.min(newest, entry.date - 1);
            }
        });
        root.configuration.LastKnownNewestTime = new Date(newest).toISOString();
        root.freshEntries = [];
        root.pendingNewest = 0;
    }

    /* ------------------------------------------------------------ scheduling */

    /**
     * Two independent schedules: checkTimer polls the sources for new releases,
     * rotateTimer moves through the images already fetched.
     */
    function rescheduleTimer() {
        if (root.configuration.UpdateMode === 2) {
            checkTimer.stop();
            rotateTimer.stop();
            return;
        }
        checkTimer.interval = root.checkIntervalMs;
        checkTimer.restart();
        root.restartRotation();
    }

    /// After a check that got no answer: do not wait for the next regular one.
    function retryCheckSoon() {
        checkTimer.interval = root.retryAfterMs;
    }

    /**
     * Restarts only the rotation clock. Kept apart from rescheduleTimer() so
     * that switching an image never pushes back the source poll — otherwise a
     * short rotation interval would starve it completely.
     */
    function restartRotation() {
        if (root.configuration.UpdateMode !== 0) {
            rotateTimer.stop();
            return;
        }
        rotateTimer.interval = root.rotateIntervalMs();
        rotateTimer.restart();
    }

    /**
     * Starts the rotation clock if it is not already running, without pushing
     * back a countdown already in progress. Used by paths that did not switch
     * the wallpaper (such as a source poll finding nothing due) so polling
     * never starves a longer rotation interval.
     */
    function ensureRotation() {
        if (root.configuration.UpdateMode !== 0) {
            rotateTimer.stop();
            return;
        }
        rotateTimer.interval = root.rotateIntervalMs();
        if (!rotateTimer.running) {
            rotateTimer.start();
        }
    }

    /// Steps back through the images already shown.
    function previous() {
        if (root.busy || !root.canGoBack) {
            return;
        }
        const op = ++root.operationId;
        root.showHistoryAt(root.configuration.HistoryIndex - 1, -1, op, true);
    }

    /**
     * Shows the history entry at `index`, refetching it when the cache no longer
     * holds it. `direction` says which way to keep looking if that fails; past
     * the newest entry a new image is picked, so that a stretch of history that
     * can no longer be fetched does not block the way forward. Unless `manual`,
     * nothing is downloaded on a metered connection.
     */
    function showHistoryAt(index, direction, op, manual) {
        if (op !== root.operationId) {
            return;
        }
        const list = root.historyList();
        const item = list[index];
        if (!item) {
            root.busy = false;
            root.ensureRotation();
            return;
        }
        if (!shell.isAvailable() || /^[a-z]+:\/\//.test(item.path)) {
            root.applyEntry(item, item.path, index);
            return;
        }
        function tryNextHistory() {
            const next = index + direction;
            if (next >= 0 && next < list.length) {
                root.showHistoryAt(next, direction, op, manual);
            } else if (direction > 0) {
                root.showNew(manual);
            } else {
                // Nothing left in this direction. Clearing `busy` is not
                // enough: make sure rotation stays armed.
                root.busy = false;
                root.ensureRotation();
            }
        }
        root.busy = true;
        shell.run("[ -s " + shell.quote(item.path) + " ]", function (result) {
            if (op !== root.operationId) {
                return;
            }
            if (result.code === 0) {
                root.applyEntry(item, item.path, index);
                return;
            }
            if (!item.url || !/^https?:\/\//.test(item.url)) {
                tryNextHistory();
                return;
            }
            // Pruned from the cache: fetch that exact variant again.
            root.runIfUnmetered(manual, op, function () {
                shell.run(Commands.downloadCommand(shell.quote, Sources.UA, root.cacheDir,
                                                   item.url, item.path, root.maxBytes(),
                                                   null, root.minBytes()),
                          function (download) {
                    if (op !== root.operationId) {
                        return;
                    }
                    if (download.code === 0) {
                        root.applyEntry(item, item.path, index);
                        return;
                    }
                    tryNextHistory();
                });
            });
        });
    }

    /**
     * Moves to the next image: forward through the history when the cursor is
     * behind, otherwise a new one, reusing the last fetched pool when it is
     * still fresh so the switch costs one download instead of a full round of
     * source queries.
     */
    function advance(manual) {
        if (root.busy) {
            return;
        }
        const history = root.historyList();
        const index = root.configuration.HistoryIndex;
        if (index >= 0 && index < history.length - 1) {
            const op = ++root.operationId;
            root.showHistoryAt(index + 1, 1, op, !!manual);
            return;
        }
        root.showNew(!!manual);
    }

    /// Picks an image from the pool, whatever the history still holds ahead.
    function showNew(manual) {
        root.busy = false;
        if (root.configuration.CurrentId.length > 0) {
            root.markSeen(root.configuration.CurrentId);
        }
        if (!root.poolIsFresh()) {
            root.update(true, manual);
            return;
        }
        const op = ++root.operationId;
        root.busy = true;
        root.runIfUnmetered(manual, op, function () {
            if (op !== root.operationId) {
                return;
            }
            root.queue = root.orderPool(root.pool);
            root.attempt = 0;
            root.tryNextCandidate(op);
        });
    }

    /**
     * Queries the enabled sources and, when a change is due, switches the
     * wallpaper. `force` bypasses the update policy; `userInitiated` (defaults
     * to `force`) also bypasses the metered-connection guard. Without `force`,
     * a user-initiated update is an explicit check: it runs in every mode and
     * switches if there is something new.
     */
    function update(force, userInitiated) {
        if (root.busy) {
            return;
        }
        const manual = userInitiated !== undefined ? !!userInitiated : !!force;
        if (!force && !manual && root.configuration.UpdateMode === 2) {
            return;
        }
        const op = ++root.operationId;
        root.busy = true;
        root.runIfUnmetered(manual, op, function () {
            if (op !== root.operationId) {
                return;
            }
            Sources.fetchAll(root.sourceConfig(), function (entries, errors) {
                if (op !== root.operationId) {
                    return;
                }
                root.onEntriesFetched(entries, errors, force, manual, op);
            });
        });
    }

    function onEntriesFetched(entries, errors, force, manual, op) {
        root.configuration.LastCheckTime = new Date().toISOString();
        if (entries.length === 0) {
            root.retryCheckSoon();
            root.busy = false;
            root.setStatus(errors.length > 0 ? errors.join(" · ") : i18nd(root.domain, "No images found"));
            console.warn("WebbScreen:", root.statusMessage);
            root.ensureRotation();
            return;
        }
        root.sourceErrors = errors.join(" · ");
        root.setStatus(root.sourceErrors);
        if (errors.length > 0) {
            console.warn("WebbScreen:", root.sourceErrors);
        }
        if (checkTimer.interval !== root.checkIntervalMs) {
            checkTimer.interval = root.checkIntervalMs;
        }
        root.pool = entries;
        root.poolFetchedAt = Date.now();

        // New means dated after the newest release seen so far. Comparing the
        // head of the list instead would also fire whenever a source is down
        // for one check and back for the next, and would switch to whatever
        // happened to be first — possibly a picture already shown.
        const known = Date.parse(root.configuration.LastKnownNewestTime);
        const newest = entries[0].date; // entries come newest first
        const seen = root.configuration.SeenIds || [];
        const fresh = isNaN(known) ? [] : entries.filter(entry =>
            entry.date > known && seen.indexOf(entry.id) === -1);
        root.freshEntries = [];
        root.pendingNewest = newest > 0 && (isNaN(known) || newest > known) ? newest : 0;

        // Waiting for new releases is the whole point of mode 1, so there it
        // does not depend on the checkbox.
        const switchToNew = fresh.length > 0
            && (manual || root.configuration.SwitchOnNewImage || root.configuration.UpdateMode === 1);
        const dueAnyway = force
            || root.configuration.CurrentImagePath.length === 0
            || (root.configuration.UpdateMode === 0 && root.intervalElapsed());
        if (switchToNew) {
            root.freshEntries = fresh; // recorded by settleNewest() afterwards
        } else {
            root.settleNewest();
        }

        if (!dueAnyway && !switchToNew) {
            root.busy = false;
            prefetchTimer.restart();
            root.ensureRotation();
            return;
        }

        if (switchToNew) {
            const freshOther = fresh.filter(entry => entry.id !== root.configuration.CurrentId);
            const primary = freshOther.length > 0 ? freshOther : fresh;
            if (dueAnyway) {
                // A change is due with or without the new release, so have
                // something to fall back on if that cannot be fetched.
                const inPrimary = {};
                primary.forEach(entry => { inPrimary[entry.id] = true; });
                root.queue = primary.concat(root.orderPool(entries).filter(entry => !inPrimary[entry.id]));
            } else {
                root.queue = primary;
            }
        } else {
            root.queue = root.orderPool(entries);
        }
        root.attempt = 0;
        root.tryNextCandidate(op);
    }

    /**
     * The pool in the order it should be tried, starting with the image
     * prefetched for this switch.
     */
    function orderPool(entries) {
        let usable = entries.filter(entry => !root.isRejected(entry));
        if (usable.length === 0) {
            usable = entries.slice();
        }
        const seen = root.configuration.SeenIds || [];
        let unseen = usable.filter(entry => seen.indexOf(entry.id) === -1);
        // Tried once the unseen ones have all failed, longest ago first: a
        // picture that keeps failing must not hold up the rotation.
        let fallback = usable.filter(entry => seen.indexOf(entry.id) !== -1
                                              && entry.id !== root.configuration.CurrentId)
                             .sort((a, b) => seen.indexOf(a.id) - seen.indexOf(b.id));
        // With unseen images merely set aside for now the cycle is not over.
        if (!entries.some(entry => seen.indexOf(entry.id) === -1)) {
            fallback = [];
            // Every image in the pool has been shown. Start a new cycle rather
            // than handing back the whole pool newest-first: that list is the
            // same on every tick, so the first downloadable entry in it would
            // be picked again and again — and since recordHistory() refuses to
            // append the image already at the end of the history, the wallpaper
            // would sit on that one picture for good. Only what is on screen
            // stays marked, which also guarantees the next pick is a different
            // image.
            const current = root.configuration.CurrentId;
            root.configuration.SeenIds = current.length > 0 ? [current] : [];
            unseen = usable.filter(entry => entry.id !== current);
            if (unseen.length === 0) {
                unseen = usable.slice();
            }
        }
        if (root.configuration.Selection === 1) {
            for (let i = unseen.length - 1; i > 0; --i) {
                const j = Math.floor(Math.random() * (i + 1));
                const tmp = unseen[i];
                unseen[i] = unseen[j];
                unseen[j] = tmp;
            }
        }
        const ready = unseen.findIndex(entry => entry.id === root.prefetchingId || entry.id === root.prefetchedId);
        if (ready > 0) {
            unseen.unshift(unseen.splice(ready, 1)[0]);
        }
        return unseen.concat(fallback);
    }

    /* ------------------------------------------------------------ downloading */

    function tryNextCandidate(op) {
        if (op !== root.operationId) {
            return;
        }
        // Generous, because a source can advertise entries whose variants all
        // turn out to be unusable.
        if (root.attempt >= Math.min(8, root.queue.length)) {
            root.busy = false;
            root.settleNewest();
            root.setStatus(i18nd(root.domain, "No usable image variant found"));
            console.warn("WebbScreen:", root.statusMessage);
            root.ensureRotation();
            return;
        }
        root.tryEntry(root.queue[root.attempt++], op);
    }

    /// Fetches `entry` and puts it on screen, or moves on to the next candidate.
    function tryEntry(entry, op) {
        if (entry.id === root.prefetchingId) {
            root.prefetchWaiter = function () {
                if (op !== root.operationId) {
                    return;
                }
                if (root.isRejected(entry)) {
                    root.tryNextCandidate(op);
                } else {
                    root.tryEntry(entry, op);
                }
            };
            return;
        }
        root.fetchEntry(entry, entry.candidates, () => op === root.operationId, function (result) {
            if (!result.path) {
                root.reject(entry, result.permanent);
                root.tryNextCandidate(op);
                return;
            }
            root.applyImage(entry, result.path, result.url);
            if (result.downloaded) {
                root.pruneCache(root.cachedFileName(result.path));
            }
        });
    }

    /**
     * Gets a usable variant of `entry` into the cache, unless one is there, and
     * calls done({ path, url, downloaded }), or done({ permanent }) when there
     * is none. Gives up silently once alive() is false.
     */
    function fetchEntry(entry, candidates, alive, done) {
        if (candidates.length === 0) {
            done({ permanent: true });
            return;
        }
        if (!shell.isAvailable()) {
            // Pure-QML fallback (no plasma5support): probe candidates with
            // XMLHttpRequest HEAD and stream the best fitting variant directly.
            Sources.probeCandidates(candidates, root.maxBytes(), root.minBytes(), function (url) {
                if (alive()) {
                    done(url ? { path: url, url: url, downloaded: false } : { permanent: false });
                }
            });
            return;
        }

        shell.run(Commands.resolveCommand(shell.quote, Sources.UA, candidates, root.maxBytes(),
                                          root.minBytes(), root.cacheDir, entry.id,
                                          root.sizeFloor()),
                  function (result) {
            if (!alive()) {
                return;
            }
            if (result.code !== 0 || result.stdout.trim().length === 0) {
                // 1: the server answered and no variant will do.
                done({ permanent: result.code === 1 });
                return;
            }
            const resolved = Commands.probeResultUrl(result.stdout);
            if (Commands.resolvedFromCache(result.stdout)) {
                done({ path: resolved, url: root.variantMatching(entry, resolved), downloaded: false });
                return;
            }
            root.download(entry, resolved, candidates, alive, done);
        });
    }

    /**
     * The variant URL to remember for a copy that was already in the cache.
     * Which one it was downloaded from is not recorded anywhere, and the
     * history only needs a URL that would fetch this picture again if the
     * file is pruned, so the extension picks the closest candidate.
     */
    function variantMatching(entry, path) {
        const fileName = String(path).replace(/^.*\//, "");
        return entry.candidates.find(candidate =>
            Commands.cacheFileName(entry.id, candidate) === fileName) || entry.candidates[0];
    }

    function download(entry, url, candidates, alive, done) {
        const destination = root.cacheDir + "/" + Commands.cacheFileName(entry.id, url);
        const command = Commands.downloadCommand(shell.quote, Sources.UA, root.cacheDir,
                                                 url, destination, root.maxBytes(),
                                                 root.sizeFloor(), root.minBytes());

        shell.run(command, function (result) {
            if (!alive()) {
                return;
            }
            if (result.code === 3) {
                // Only knowable after the fact for on-the-fly renditions: the
                // variant blew the budget, so retry with the smaller ones.
                root.fetchEntry(entry, candidates.filter(candidate => candidate !== url), alive, done);
                return;
            }
            if (result.code === 4) {
                // Wrong size or shape for the screen, measured. Every size a
                // source states was checked before the download, so this is a
                // picture whose size was not stated — an original, which the
                // other variants are cut from: none of them would do better.
                done({ permanent: true });
                return;
            }
            if (result.code !== 0) {
                console.warn("WebbScreen: download failed for", url, result.stderr);
                done({ permanent: false });
                return;
            }
            done({ path: destination, url: url, downloaded: true });
        });
    }

    /* ------------------------------------------------------------ prefetching */

    function cancelPrefetch() {
        root.prefetchOp++;
        root.prefetchedId = "";
        root.prefetchingId = "";
        root.prefetchWaiter = null;
    }

    /// The entry the next switch will ask for, undefined when a new cycle would
    /// have to start first.
    function upcoming() {
        const seen = root.configuration.SeenIds || [];
        const unseen = root.pool.filter(entry => !root.isRejected(entry) && seen.indexOf(entry.id) === -1
                                                 && entry.id !== root.configuration.CurrentId);
        return unseen.find(entry => entry.id === root.prefetchedId)
            || unseen[root.configuration.Selection === 1 ? Math.floor(Math.random() * unseen.length) : 0];
    }

    /**
     * Downloads the next image in the background. Not while waiting for new
     * releases, where nobody knows what comes next, nor on a metered connection.
     */
    function prefetchNext(attempts) {
        if (root.busy || root.prefetchingId.length > 0 || !shell.isAvailable()
                || root.configuration.UpdateMode === 1) {
            return;
        }
        const entry = root.upcoming();
        if (!entry || entry.id === root.prefetchedId) {
            return;
        }
        const op = ++root.prefetchOp;
        const alive = () => op === root.prefetchOp;
        root.prefetchedId = "";
        root.prefetchingId = entry.id;

        function settle(result) {
            root.prefetchingId = "";
            if (result.path) {
                root.prefetchedId = entry.id;
                if (result.downloaded) {
                    root.pruneCache(root.cachedFileName(root.configuration.CurrentImagePath));
                }
            } else if (!result.skipped) {
                root.reject(entry, result.permanent);
            }
            const waiter = root.prefetchWaiter;
            root.prefetchWaiter = null;
            if (waiter) {
                waiter();
            } else if (!result.path && !result.skipped && attempts > 1) {
                root.prefetchNext(attempts - 1);
            }
        }

        function fetch() {
            root.fetchEntry(entry, entry.candidates, alive, settle);
        }

        if (!root.configuration.SkipOnMetered) {
            fetch();
            return;
        }
        shell.run(Commands.meteredCheckCommand(), function (result) {
            if (!alive()) {
                return;
            }
            if (result.code === 0) {
                settle({ skipped: true });
            } else {
                fetch();
            }
        });
    }

    /// Installs a brand new image and appends it to the history.
    function applyImage(entry, pathOrUrl, sourceUrl) {
        root.markSeen(entry.id);
        root.settleNewest();
        const index = root.recordHistory(entry, pathOrUrl, sourceUrl || pathOrUrl);
        root.applyEntry(entry, pathOrUrl, index);
    }

    /// Puts an entry on screen. Shared by new images and history navigation, so
    /// it must not touch the history itself.
    function applyEntry(entry, pathOrUrl, historyIndex) {
        root.configuration.CurrentImagePath = pathOrUrl;
        root.configuration.CurrentId = entry.id;
        root.configuration.CurrentTitle = entry.title;
        root.configuration.CurrentDescription = entry.description;
        root.configuration.CurrentCredit = entry.credit;
        root.configuration.CurrentInstrument = entry.instrument || "";
        root.configuration.CurrentSourceName = entry.sourceName;
        root.configuration.CurrentInfoUrl = entry.infoUrl;
        root.configuration.HistoryIndex = historyIndex;
        root.configuration.LastUpdateTime = new Date().toISOString();
        root.pinCurrentInCache(pathOrUrl);
        root.setStatus(root.sourceErrors);
        root.busy = false;
        root.restartRotation();
        prefetchTimer.restart();
    }

    function pruneCache(keepFileName) {
        const command = Commands.pruneCommand(shell.quote, root.cacheDir,
                                              Math.max(1, root.configuration.CachedImageCount),
                                              keepFileName, root.screenKey());
        shell.run(command, null);
    }

    function saveCopy() {
        const path = root.configuration.CurrentImagePath;
        if (path.length === 0 || /^[a-z]+:\/\//.test(path)) {
            return;
        }
        const fallbackName = path.replace(/^.*\//, "");
        const name = Commands.safeFileName(root.configuration.CurrentTitle, fallbackName);
        shell.run(Commands.saveCopyCommand(shell.quote, path, root.picturesDir, name),
                  function (result) {
                      if (result.code === 0) {
                          const alreadyExists = /^exists\s/.test(result.stdout.trim());
                          const summary = alreadyExists
                              ? i18nd(root.domain, "Already saved in Pictures")
                              : i18nd(root.domain, "Saved copy to Pictures");
                          const body = root.picturesDir + "/" + name;
                          console.log("WebbScreen:", summary, body);
                          shell.run(Commands.notifyCommand(shell.quote, summary, body, "document-save-symbolic"), null);
                      } else {
                          const summary = i18nd(root.domain, "Could not save copy");
                          console.warn("WebbScreen: saveCopy failed", result.stderr);
                          shell.run(Commands.notifyCommand(shell.quote, summary, result.stderr || root.picturesDir, "dialog-error"), null);
                      }
                  });
    }

    function nextImage() {
        root.advance(true);
    }

    /* ------------------------------------------------------------ actions */

    contextualActions: [
        PlasmaCore.Action {
            text: i18nd(root.domain, "Previous Wallpaper Image")
            icon.name: "media-skip-backward-symbolic"
            enabled: !root.busy && root.canGoBack
            onTriggered: root.previous()
        },
        PlasmaCore.Action {
            text: i18nd(root.domain, "Next Wallpaper Image")
            icon.name: "media-skip-forward-symbolic"
            enabled: !root.busy
            onTriggered: root.nextImage()
        },
        PlasmaCore.Action {
            text: root.configuration.CurrentTitle.length > 0
                ? i18ndc(root.domain, "@action:inmenu Placeholder is the title of the image", "About “%1”", root.configuration.CurrentTitle)
                : i18ndc(root.domain, "@action:inmenu", "About This Image")
            icon.name: "help-about-symbolic"
            visible: root.configuration.CurrentInfoUrl.length > 0
            onTriggered: Qt.openUrlExternally(root.configuration.CurrentInfoUrl)
        },
        PlasmaCore.Action {
            text: i18nd(root.domain, "Open Wallpaper Image")
            icon.name: "document-open"
            visible: root.imageSource.toString().length > 0
            onTriggered: Qt.openUrlExternally(root.imageSource)
        },
        PlasmaCore.Action {
            text: i18nd(root.domain, "Save a Copy to Pictures")
            icon.name: "document-save-symbolic"
            visible: shell.available
                     && root.configuration.CurrentImagePath.length > 0
                     && !/^[a-z]+:\/\//.test(root.configuration.CurrentImagePath)
            onTriggered: root.saveCopy()
        }
    ]

    /* ------------------------------------------------------------ presentation */

    Rectangle {
        anchors.fill: parent
        color: root.configuration.Color
        Behavior on color {
            ColorAnimation { duration: Kirigami.Units.longDuration }
        }
    }

    // Behind a Loader rather than merely hidden: the blur is off by default and
    // only makes sense for the fill modes that leave a gap, so most desktops
    // have no reason to carry a second decoded copy of the image and a
    // full-screen effect pipeline at all.
    Loader {
        anchors.fill: parent
        active: root.configuration.Blur
                && root.imageFillMode !== Image.PreserveAspectCrop

        sourceComponent: Item {
            Image {
                id: blurSource
                anchors.fill: parent
                visible: false
                asynchronous: true
                cache: false
                autoTransform: true
                fillMode: Image.PreserveAspectCrop
                source: root.imageSource
                sourceSize: Qt.size(480, 480)
            }

            MultiEffect {
                anchors.fill: parent
                source: blurSource
                autoPaddingEnabled: false
                blurEnabled: true
                blur: 1.0
                blurMax: 64
                visible: blurSource.status === Image.Ready
            }
        }
    }

    QQC2.StackView {
        id: imageView
        anchors.fill: parent

        readonly property size targetSize: Qt.size(imageView.width * Screen.devicePixelRatio,
                                                   imageView.height * Screen.devicePixelRatio)
        property Item pendingImage
        property bool skipAnimation: true

        onTargetSizeChanged: Qt.callLater(imageView.loadImage)

        function loadImage() {
            if (root.imageSource.toString().length === 0) {
                return;
            }
            // Until the containment has given us a size, targetSize is 0x0 —
            // which Image reads as "no limit" and decodes the file at its
            // native resolution: some 60 MB of pixels for a 3840x3840 release,
            // thrown away the moment the real size arrives. Waiting costs
            // nothing, onTargetSizeChanged comes straight back here.
            if (imageView.width <= 0 || imageView.height <= 0) {
                return;
            }
            if (imageView.pendingImage) {
                imageView.pendingImage.statusChanged.disconnect(imageView.replaceWhenLoaded);
                imageView.pendingImage.destroy();
                imageView.pendingImage = null;
            }
            imageView.skipAnimation = imageView.empty;
            imageView.pendingImage = imageComponent.createObject(imageView, {
                "source": root.imageSource,
                "fillMode": root.imageFillMode,
                "opacity": imageView.skipAnimation ? 1 : 0,
                "sourceSize": imageView.targetSize,
                "width": imageView.width,
                "height": imageView.height,
            });
            imageView.pendingImage.statusChanged.connect(imageView.replaceWhenLoaded);
            imageView.replaceWhenLoaded();
        }

        function replaceWhenLoaded() {
            if (!imageView.pendingImage || imageView.pendingImage.status === Image.Loading) {
                return;
            }
            if (imageView.pendingImage.status === Image.Error) {
                // The cached file vanished (cleared cache, new machine) or cannot
                // be decoded: remove any corrupt local copy and refetch once per
                // path so a broken image cannot loop forever.
                const failedPath = root.configuration.CurrentImagePath;
                imageView.pendingImage.statusChanged.disconnect(imageView.replaceWhenLoaded);
                imageView.pendingImage.destroy();
                imageView.pendingImage = null;
                if (failedPath.length > 0 && failedPath !== root.lastFailedPath) {
                    root.lastFailedPath = failedPath;
                    root.configuration.CurrentImagePath = "";
                    if (shell.isAvailable() && !/^[a-z]+:\/\//.test(failedPath)) {
                        shell.run("rm -f -- " + shell.quote(failedPath), function () {
                            root.update(true);
                        });
                    } else {
                        root.update(true);
                    }
                }
                return;
            }
            root.lastFailedPath = "";
            root.caption = {
                title: root.configuration.CurrentTitle,
                instrument: root.configuration.CurrentInstrument,
                description: root.configuration.CurrentDescription,
                credit: root.configuration.CurrentCredit,
                sourceName: root.configuration.CurrentSourceName
            };
            imageView.pendingImage.statusChanged.disconnect(imageView.replaceWhenLoaded);
            imageView.replace(imageView.pendingImage, {},
                              imageView.skipAnimation ? QQC2.StackView.Immediate : QQC2.StackView.Transition);
            imageView.pendingImage = null;
        }

        Component {
            id: imageComponent

            Image {
                asynchronous: true
                cache: false
                autoTransform: true
                smooth: true

                QQC2.StackView.onActivated: root.accentColorChanged()
                QQC2.StackView.onDeactivated: destroy()
                QQC2.StackView.onRemoved: destroy()
            }
        }

        replaceEnter: Transition {
            OpacityAnimator {
                id: enterAnimator
                to: 1
                duration: Math.round(Kirigami.Units.veryLongDuration * 5)
            }
        }
        replaceExit: Transition {
            PauseAnimation {
                duration: enterAnimator.duration + 500
            }
        }
    }

    InfoOverlay {
        x: root.availableArea.x
        y: root.availableArea.y
        width: root.availableArea.width
        height: root.availableArea.height
        visible: root.configuration.ShowInfoOverlay && title.length > 0
        corner: root.configuration.InfoOverlayCorner
        title: root.caption.title
        instrument: root.configuration.ShowInfoDescription ? root.caption.instrument : ""
        description: root.configuration.ShowInfoDescription ? root.caption.description : ""
        credit: root.caption.credit
        sourceName: root.caption.sourceName
    }

    /* ------------------------------------------------------------ wiring */

    Shell {
        id: shell
    }

    // Plasma keeps what a wallpaper writes to its configuration in memory only,
    // until asked to save it. Without this a restart goes back to the picture
    // and the history of days ago.
    Connections {
        target: root.configuration
        function onValueChanged() {
            saveTimer.restart();
        }
    }

    Timer {
        id: saveTimer
        interval: 1000 // one write for all the values a switch changes
        onTriggered: root.configuration.writeConfig()
    }

    Timer {
        id: checkTimer
        repeat: true
        triggeredOnStart: false
        onTriggered: {
            // Belt and braces. Rotation is rearmed by whichever path finishes a
            // switch, so any future path that returns early without doing so
            // would stop the wallpaper for the rest of the session. This is the
            // one clock that keeps running regardless, so it puts the other one
            // back on its feet.
            if (root.configuration.UpdateMode === 0 && !rotateTimer.running && !root.busy) {
                root.restartRotation();
            }
            root.update(false);
        }
    }

    /**
     * Nothing downstream is guaranteed to answer: QML's XMLHttpRequest has no
     * timeout, so a single stalled request leaves fetchAll waiting for a
     * callback that never arrives, pinning `busy` and killing rotation until
     * the next Plasma restart. This puts a ceiling on any one update.
     */
    Timer {
        id: watchdog
        interval: 300000
        repeat: false
        onTriggered: {
            root.operationId++;
            root.setStatus(i18nd(root.domain, "Timed out while fetching an image"));
            console.warn("WebbScreen:", root.statusMessage);
            root.busy = false;
            root.ensureRotation();
        }
    }

    Timer {
        id: rotateTimer
        repeat: true
        triggeredOnStart: false
        onTriggered: root.advance(false)
    }

    /// Leaves the new picture time to be decoded and faded in first.
    Timer {
        id: prefetchTimer
        interval: 3000
        repeat: false
        onTriggered: root.prefetchNext(3)
    }

    /// Pruning drops pins that look abandoned; this keeps the one of an image
    /// that stays on screen for weeks (manual mode, rare releases) current.
    Timer {
        interval: 24 * 60 * 60 * 1000
        running: true
        repeat: true
        onTriggered: root.pinCurrentInCache(root.configuration.CurrentImagePath)
    }

    /**
     * Plasma restarts more often than the sources publish — a session login, a
     * crash, an install. Querying every API five seconds into each of those is
     * work for an answer we already have, so it is skipped while the last
     * switch is more recent than the poll interval; checkTimer picks the
     * check up from there.
     */
    Timer {
        id: startupTimer
        interval: 5000
        repeat: false
        onTriggered: {
            if (root.configuration.CurrentImagePath.length > 0
                    && !root.intervalElapsed(checkTimer.interval)) {
                return;
            }
            root.update(false);
        }
    }

    onBusyChanged: root.busy ? watchdog.restart() : watchdog.stop()

    onImageSourceChanged: Qt.callLater(imageView.loadImage)
    onImageFillModeChanged: Qt.callLater(imageView.loadImage)

    Connections {
        target: root.configuration

        // Changing the sources invalidates the cached pool, otherwise a source
        // just switched off would keep supplying images for another 15 minutes.
        function onSourceNasaScienceChanged() { root.resetPool(); }
        function onSourceNasaRomanChanged() { root.resetPool(); }
        function onSourceNasaHubbleChanged() { root.resetPool(); }
        function onSourceEsaChanged() { root.resetPool(); }
        function onMatchScreenResolutionChanged() { root.resetPool(); }
        // The size floor depends on whether the picture has to fill the screen.
        function onFillModeChanged() { root.resetPool(); }
        function onPhotographsOnlyChanged() { root.resetPool(); }
        function onUpdateModeChanged() { root.rescheduleTimer(); }
        function onUpdateIntervalSecondsChanged() { root.rescheduleTimer(); }
        function onSelectionChanged() {
            root.cancelPrefetch();
            prefetchTimer.restart();
        }
        function onRefreshRequestedChanged() {
            if (root.configuration.RefreshRequested > 0) {
                root.resetPool();
                root.update(false, true);
            }
        }
    }

    Component.onCompleted: {
        root.pinCurrentInCache(root.configuration.CurrentImagePath);
        imageView.loadImage();
        rescheduleTimer();
        startupTimer.start();
    }
}
