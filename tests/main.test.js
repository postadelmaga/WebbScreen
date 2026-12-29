/*
 * Tests for the image selection logic in package/contents/ui/main.qml.
 * The functions are lifted out of the QML file and run against a fake shell,
 * so that nothing here needs Plasma or the network.
 * Run with: node --test tests/*.test.js
 */

const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");

const CONTENTS = path.join(__dirname, "..", "package", "contents");
const read = file => fs.readFileSync(path.join(CONTENTS, file), "utf8");
const FUNCTIONS = [...read("ui/main.qml").split("contextualActions:")[0]
    .matchAll(/^    function (\w+)\([\s\S]*?^    }$/gm)].map(m => [m[1], m[0]]);

function loadLibrary(file) {
    const sandbox = { console };
    vm.createContext(sandbox);
    vm.runInContext(read(file), sandbox);
    return sandbox;
}

const isResolve = c => c.includes("cached %s");
const isDownload = c => c.includes("--max-filesize");
const isMetered = c => c.includes("Metered");

function succeed(command) {
    if (isResolve(command)) {
        return { code: 0, stdout: "0 " + command.match(/for u in '([^']+)'/)[1] };
    }
    return { code: isMetered(command) ? 1 : 0 };
}

function wallpaper(config, run, entries, errors) {
    const Sources = loadLibrary("code/sources.js");
    Sources.fetchAll = (cfg, done) => done(entries, errors || []);
    const timer = () => ({ interval: 0, running: false,
        start() { this.running = true; }, restart() { this.running = true; }, stop() { this.running = false; } });
    const root = {
        width: 1920, height: 1080, imageFillMode: 2, cacheDir: "/c", domain: "d", historyLimit: 15,
        pool: [], queue: [], attempt: 0, poolFetchedAt: 0, poolTtlMs: 900000, checkIntervalMs: 10800000, operationId: 0, busy: false,
        prefetchedId: "", prefetchingId: "", prefetchOp: 0, prefetchWaiter: null,
        rejected: {}, retryAfterMs: 600000, freshEntries: [], pendingNewest: 0, sourceErrors: "",
        configuration: {
            UpdateMode: 0, UpdateIntervalSeconds: 300, SwitchOnNewImage: true,
            Selection: 0, CurrentTitle: "", SkipOnMetered: false,
            CachedImageCount: 20, CurrentImagePath: "/c/current", CurrentId: "current", History: "",
            HistoryIndex: -1, SeenIds: [], LastUpdateTime: new Date().toISOString(), LastKnownNewestTime: "",
            ...config
        }
    };
    const context = {
        root, Sources, Commands: loadLibrary("code/commands.js"),
        Image: { PreserveAspectCrop: 2 },
        Screen: { width: 1920, height: 1080, devicePixelRatio: 1, name: "X" },
        shell: {
            isAvailable: () => true, quote: s => "'" + s + "'",
            run: (command, callback) => {
                const result = { stdout: "", stderr: "", ...run(command) };
                if (callback) {
                    callback(result);
                }
            }
        },
        checkTimer: timer(), rotateTimer: timer(), prefetchTimer: timer(), i18nd: (d, s) => s, console: { log() {}, warn() {} }
    };
    vm.createContext(context);
    for (const [name, source] of FUNCTIONS) {
        vm.runInContext(source, context);
        root[name] = context[name];
    }
    return root;
}

const entry = (n, date) => ({
    id: "e" + n, title: "T" + n, description: "", credit: "", sourceName: "", infoUrl: "",
    date: date || 1e12 - n * 1e9, candidates: ["https://x/" + n + ".jpg"]
});
const entries = count => Array.from({ length: count }, (_, i) => entry(i));
const KNOWN = new Date(1.5e12).toISOString();

test("images that failed offline are not counted as shown and come back", () => {
    let offline = true;
    const w = wallpaper({}, c => offline && isResolve(c) ? { code: 5 } : succeed(c), entries(60));
    for (let i = 0; i < 3; ++i) {
        w.advance(false);
    }
    assert.deepEqual([...w.configuration.SeenIds], ["current"]);
    offline = false;
    w.rejected = {}; // ten minutes later
    w.advance(false);
    assert.equal(w.configuration.CurrentId, "e0");
});

test("a lasting failure does not end the cycle or stall the rotation", () => {
    const seen = ["e2", "e1", "e3"];
    const w = wallpaper({ CurrentId: "e3", SeenIds: seen },
        c => isResolve(c) && c.includes("/0.jpg") ? { code: 5 } : succeed(c), entries(4));
    const shown = [];
    for (let i = 0; i < 4; ++i) {
        w.rejected = {}; // an interval longer than the ten minutes' grace
        w.advance(false);
        shown.push(w.configuration.CurrentId);
    }
    assert.deepEqual(shown, ["e2", "e1", "e3", "e2"]);
    assert.equal(w.configuration.SeenIds.includes("e0"), false);
});

test("history that can no longer be fetched does not block the way forward", () => {
    const history = [1, 2, 3].map(n => ({ id: "h" + n, path: "/c/h" + n, url: "https://x/h" + n, title: "" }));
    const w = wallpaper({ CurrentId: "h1", History: JSON.stringify(history), HistoryIndex: 0 },
        c => c.startsWith("[ -s") ? { code: 1 } : isDownload(c) && /\/h[23]/.test(c) ? { code: 3 } : succeed(c),
        entries(5));
    w.advance(true);
    assert.equal(w.configuration.CurrentId, "e0");
    assert.equal(w.configuration.HistoryIndex, 1);
    w.advance(true);
    assert.equal(w.configuration.CurrentId, "e1");
});

test("automatic rotation does not re-download history on a metered connection", () => {
    const history = [1, 2].map(n => ({ id: "h" + n, path: "/c/h" + n, url: "https://x/h" + n, title: "" }));
    let downloads = 0;
    const w = wallpaper({ CurrentId: "h1", History: JSON.stringify(history), HistoryIndex: 0, SkipOnMetered: true },
        c => {
            downloads += isDownload(c) ? 1 : 0;
            return isMetered(c) ? { code: 0 } : c.startsWith("[ -s") ? { code: 1 } : succeed(c);
        }, entries(5));
    w.advance(false);
    assert.equal(downloads, 0);
    assert.equal(w.busy, false);
    w.advance(true);
    assert.equal(w.configuration.CurrentId, "h2");
});

test("a new release that failed to download is offered again at the next poll", () => {
    let failing = true;
    const w = wallpaper({ UpdateMode: 1, LastKnownNewestTime: KNOWN },
        c => failing && isResolve(c) && c.includes("/98.jpg") ? { code: 5 } : succeed(c),
        [entry(99, 2.1e12), entry(98, 2e12), ...entries(5)]);
    w.update(false);
    assert.equal(w.configuration.CurrentId, "e99");
    w.update(false);
    assert.equal(w.configuration.CurrentId, "e99", "a sibling already superseded does not take over");

    failing = true;
    const w2 = wallpaper({ UpdateMode: 1, LastKnownNewestTime: KNOWN },
        c => failing && isResolve(c) ? { code: 5 } : succeed(c), [entry(99, 2e12), ...entries(5)]);
    w2.update(false);
    assert.equal(w2.configuration.CurrentId, "current");
    failing = false;
    w2.rejected = {};
    w2.update(false);
    assert.equal(w2.configuration.CurrentId, "e99");
    assert.equal(w2.configuration.LastKnownNewestTime, new Date(2e12).toISOString());
});

test("an unusable picture is fetched once, then passed over", () => {
    let downloads = 0;
    const w = wallpaper({}, c => {
        if (isDownload(c) && c.includes("/0.jpg")) {
            ++downloads;
            return { code: 4 };
        }
        return succeed(c);
    }, entries(10));
    w.advance(false);
    assert.equal(w.configuration.CurrentId, "e1");
    w.advance(false);
    assert.equal(w.configuration.CurrentId, "e2");
    assert.equal(downloads, 1);
});

test("the next image is prefetched, and is the one shown next even at random", () => {
    for (const Selection of [0, 1]) {
        const w = wallpaper({ Selection }, succeed, entries(30));
        w.advance(false);
        const onScreen = w.configuration.CurrentId;
        w.prefetchNext(3);
        assert.equal(w.configuration.CurrentId, onScreen);
        const next = w.prefetchedId;
        assert.ok(next.length > 0 && next !== onScreen);
        w.advance(false);
        assert.equal(w.configuration.CurrentId, next);
    }
});

test("a switch to the image being prefetched waits for it instead of fetching it twice", () => {
    for (const code of [0, 4]) {
        let downloads = 0;
        let finish = null;
        const w = wallpaper({}, c => {
            downloads += isDownload(c) && c.includes("/1.jpg") ? 1 : 0;
            return succeed(c);
        }, entries(5));
        w.advance(false);
        const fetchEntry = w.fetchEntry;
        w.fetchEntry = (entry, candidates, alive, done) => {
            w.fetchEntry = fetchEntry;
            finish = () => done(code === 0 ? { path: "/c/e1.jpg", url: "u", downloaded: true } : { permanent: true });
        };
        w.prefetchNext(3);
        w.advance(true);
        assert.equal(w.busy, true);
        assert.equal(w.configuration.CurrentId, "e0");
        finish();
        assert.equal(w.configuration.CurrentId, code === 0 ? "e1" : "e2");
        assert.equal(w.busy, false);
        assert.equal(downloads, code === 0 ? 1 : 0);
    }
});

test("nothing is prefetched on a metered connection or while waiting for releases", () => {
    let downloads = 0;
    const count = c => {
        downloads += isDownload(c) ? 1 : 0;
        return isMetered(c) ? { code: 0 } : succeed(c);
    };
    const metered = wallpaper({ SkipOnMetered: true }, count, []);
    metered.pool = entries(5);
    metered.prefetchNext(3);
    assert.equal(metered.prefetchingId, "");
    const waiting = wallpaper({ UpdateMode: 1 }, count, []);
    waiting.pool = entries(5);
    waiting.prefetchNext(3);
    assert.equal(downloads, 0);
});

test("the list of shown images survives a restart with a deep archive", () => {
    const w = wallpaper({ SeenIds: entries(1200).map(e => e.id), CurrentId: "e1199" }, succeed, entries(1500));
    w.advance(false);
    assert.equal(w.configuration.CurrentId, "e1200");
});

test("Check Now switches only for something new, in every mode", () => {
    for (const UpdateMode of [0, 1, 2]) {
        const config = { UpdateMode, SwitchOnNewImage: false, LastKnownNewestTime: KNOWN };
        const idle = wallpaper(config, succeed, entries(5));
        idle.update(false, true);
        assert.equal(idle.configuration.CurrentId, "current");
        assert.ok(idle.configuration.LastCheckTime);
        assert.equal(idle.busy, false);
        const fresh = wallpaper(config, succeed, [entry(99, 2e12), ...entries(5)]);
        fresh.update(false, true);
        assert.equal(fresh.configuration.CurrentId, "e99");
    }
});

test("a failing source is reported even when the others answer", () => {
    const w = wallpaper({}, succeed, entries(5), ["esa: HTTP 403"]);
    w.advance(true);
    assert.equal(w.configuration.CurrentId, "e0");
    assert.equal(w.configuration.LastStatusMessage, "esa: HTTP 403");
});
