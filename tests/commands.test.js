/*
 * Unit & shell execution tests for package/contents/code/commands.js.
 * Run with: node --test tests/*.test.js
 */

const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const vm = require("node:vm");
const { execFileSync, spawnSync } = require("node:child_process");

const COMMANDS_PATH = path.join(__dirname, "..", "package", "contents", "code", "commands.js");
const COMMANDS_CODE = fs.readFileSync(COMMANDS_PATH, "utf8");

function loadCommands() {
    const sandbox = { console };
    vm.createContext(sandbox);
    vm.runInContext(COMMANDS_CODE, sandbox, { filename: COMMANDS_PATH });
    return sandbox;
}

function quote(value) {
    return "'" + String(value).replace(/\0/g, "").replace(/'/g, "'\\''") + "'";
}

function runSh(script, env) {
    return spawnSync("/bin/sh", ["-c", script], {
        encoding: "utf8",
        env: env || process.env
    });
}

test("cacheStem, cacheFileName, safeFileName, and probe helpers", () => {
    const c = loadCommands();
    assert.equal(c.cacheStem("nasascience:cat's/head?1"), "nasascience_cat_s_head_1");
    assert.equal(c.cacheFileName("esa:weic2623a", "https://cdn.esawebb.org/weic2623a.PNG?w=100"), "esa_weic2623a.png");
    assert.equal(c.cacheFileName("esa:weic2623a", "https://cdn.esawebb.org/noext"), "esa_weic2623a.jpg");

    assert.equal(c.safeFileName("Cat's Head: Nebula / \"NIRCam\"?", "nasascience_cats.png"), "Cat's Head Nebula NIRCam.png");
    assert.equal(c.safeFileName("   ...   ", "fallback.jpg"), "fallback.jpg");

    assert.equal(c.resolvedFromCache("cached /tmp/a.jpg\n"), true);
    assert.equal(c.resolvedFromCache("12345 https://example.com/a.jpg\n"), false);
    assert.equal(c.probeResultUrl("cached /tmp/my file.jpg\n"), "/tmp/my file.jpg");
});

test("all generated shell commands pass /bin/sh -n syntax check", () => {
    const c = loadCommands();
    const scripts = [
        c.probeCommand(quote, "UA", ["https://example.com/a.jpg"], 100000, 1000),
        c.resolveCommand(quote, "UA", ["https://example.com/a.jpg"], 100000, 1000, "/tmp/c", "esa:1", { width: 1920, height: 1080, fillsScreen: true }),
        c.downloadCommand(quote, "UA", "/tmp/c", "https://example.com/a.jpg", "/tmp/c/a.jpg", 100000, { width: 1920, height: 1080, fillsScreen: false }, 1000),
        c.pinActiveCommand(quote, "/tmp/c", "a.jpg", "DP-1"),
        c.pruneCommand(quote, "/tmp/c", 5, "a.jpg", "DP-1"),
        c.saveCopyCommand(quote, "/tmp/c/a.jpg", "/tmp/pics", "Nebula.jpg"),
        c.notifyCommand(quote, "Saved", "/tmp/pics/Nebula.jpg", "document-save-symbolic"),
        c.cacheStatsCommand(quote, "/tmp/c"),
        c.meteredCheckCommand(),
        c.clearCacheCommand()
    ];
    for (const s of scripts) {
        const res = spawnSync("/bin/sh", ["-n", "-c", s], { encoding: "utf8" });
        assert.equal(res.status, 0, `Syntax error in script:\n${s}\n${res.stderr}`);
    }
});

test("pruneCommand protects images pinned by other monitors even when CachedImageCount is 1", () => {
    const c = loadCommands();
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), "webbscreen-prune-"));
    try {
        // Create 3 cached images with staggered mtimes (img1 oldest, img3 newest)
        const files = ["img1.jpg", "img2.jpg", "img3.jpg"];
        const now = Date.now() / 1000;
        files.forEach((f, idx) => {
            const p = path.join(dir, f);
            fs.writeFileSync(p, "data-" + f);
            fs.utimesSync(p, now - 300 + idx * 100, now - 300 + idx * 100);
        });

        // Monitor DP-1 pins the oldest image (img1.jpg)
        const pinRes = runSh(c.pinActiveCommand(quote, dir, "img1.jpg", "DP-1"));
        assert.equal(pinRes.status, 0, pinRes.stderr);

        // Monitor HDMI-1 prunes with keep=1 while displaying img3.jpg
        const pruneRes = runSh(c.pruneCommand(quote, dir, 1, "img3.jpg", "HDMI-1"));
        assert.equal(pruneRes.status, 0, pruneRes.stderr);

        assert.equal(fs.existsSync(path.join(dir, "img1.jpg")), true, "DP-1 pinned image must survive pruning");
        assert.equal(fs.existsSync(path.join(dir, "img2.jpg")), false, "unpinned old image should be pruned");
        assert.equal(fs.existsSync(path.join(dir, "img3.jpg")), true, "current HDMI-1 image must survive pruning");

        // Cache stats should count only the 2 real image files, ignoring .active-* dotfiles
        fs.writeFileSync(path.join(dir, "inprogress.jpg.123.part"), "partial");
        const statsRes = runSh(c.cacheStatsCommand(quote, dir));
        assert.equal(statsRes.status, 0, statsRes.stderr);
        const [count, bytes] = statsRes.stdout.trim().split(/\s+/).map(Number);
        assert.equal(count, 2);
        assert.equal(bytes, "data-img1.jpg".length + "data-img3.jpg".length);
    } finally {
        fs.rmSync(dir, { recursive: true, force: true });
    }
});

test("saveCopyCommand copies once and reports 'saved' then 'exists'", () => {
    const c = loadCommands();
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), "webbscreen-save-"));
    try {
        const src = path.join(dir, "src.jpg");
        const dstDir = path.join(dir, "Pictures");
        fs.writeFileSync(src, "jpeg-bytes");

        const first = runSh(c.saveCopyCommand(quote, src, dstDir, "My Nebula.jpg"));
        assert.equal(first.status, 0, first.stderr);
        assert.match(first.stdout.trim(), /^saved /);
        assert.equal(fs.readFileSync(path.join(dstDir, "My Nebula.jpg"), "utf8"), "jpeg-bytes");

        // Second run must report exists and not overwrite
        fs.writeFileSync(src, "different-bytes");
        const second = runSh(c.saveCopyCommand(quote, src, dstDir, "My Nebula.jpg"));
        assert.equal(second.status, 0, second.stderr);
        assert.match(second.stdout.trim(), /^exists /);
        assert.equal(fs.readFileSync(path.join(dstDir, "My Nebula.jpg"), "utf8"), "jpeg-bytes");
    } finally {
        fs.rmSync(dir, { recursive: true, force: true });
    }
});

test("meteredCheckCommand distinguishes metered (1/3) vs unmetered (2/4) and fails open", () => {
    const c = loadCommands();
    const binDir = fs.mkdtempSync(path.join(os.tmpdir(), "webbscreen-bin-"));
    try {
        const fakeBusctl = path.join(binDir, "busctl");
        const basePath = "/usr/bin:/bin";

        // Metered = 1 (yes) -> exit 0
        fs.writeFileSync(fakeBusctl, "#!/bin/sh\necho 'u 1'\n", { mode: 0o755 });
        let res = runSh(c.meteredCheckCommand(), { PATH: binDir + ":" + basePath });
        assert.equal(res.status, 0);

        // Metered = 3 (guess-yes) -> exit 0
        fs.writeFileSync(fakeBusctl, "#!/bin/sh\necho 'u 3'\n", { mode: 0o755 });
        res = runSh(c.meteredCheckCommand(), { PATH: binDir + ":" + basePath });
        assert.equal(res.status, 0);

        // Metered = 2 (no) -> exit 1
        fs.writeFileSync(fakeBusctl, "#!/bin/sh\necho 'u 2'\n", { mode: 0o755 });
        res = runSh(c.meteredCheckCommand(), { PATH: binDir + ":" + basePath });
        assert.equal(res.status, 1);

        // Metered = 4 (guess-no) -> exit 1
        fs.writeFileSync(fakeBusctl, "#!/bin/sh\necho 'u 4'\n", { mode: 0o755 });
        res = runSh(c.meteredCheckCommand(), { PATH: binDir + ":" + basePath });
        assert.equal(res.status, 1);
    } finally {
        fs.rmSync(binDir, { recursive: true, force: true });
    }
});

test("clearCacheCommand keeps the images on screen", () => {
    const c = loadCommands();
    const base = fs.mkdtempSync(path.join(os.tmpdir(), "webbscreen-clear-"));
    try {
        const dir = path.join(base, "webbscreen");
        const env = { ...process.env, XDG_CACHE_HOME: base };
        assert.equal(runSh(c.clearCacheCommand(), env).status, 0, "no cache directory yet");
        fs.mkdirSync(dir);
        fs.writeFileSync(path.join(dir, "shown.jpg"), "a");
        fs.writeFileSync(path.join(dir, "old.jpg"), "b");
        assert.equal(runSh(c.pinActiveCommand(quote, dir, "shown.jpg", "DP-1")).status, 0);
        assert.equal(runSh(c.clearCacheCommand(), env).status, 0);
        assert.deepEqual(fs.readdirSync(dir).sort(), [".active-DP-1", "shown.jpg"]);
    } finally {
        fs.rmSync(base, { recursive: true, force: true });
    }
});

test("probeCommand tells a passing failure from a final one", () => {
    const c = loadCommands();
    const binDir = fs.mkdtempSync(path.join(os.tmpdir(), "webbscreen-curl-"));
    try {
        const probe = c.probeCommand(quote, "UA", ["https://x/a.jpg", "https://x/b.jpg"], 100000, 1000);
        const cases = [["exit 6", 5], ["printf 'HTTP/2 503\\r\\n'", 5], ["printf 'HTTP/2 404\\r\\n'", 1],
                       ["printf 'HTTP/2 200\\r\\ncontent-length: 5000\\r\\n'", 0]];
        for (const [body, code] of cases) {
            fs.writeFileSync(path.join(binDir, "curl"), "#!/bin/sh\n" + body + "\n", { mode: 0o755 });
            assert.equal(runSh(probe, { PATH: binDir + ":/usr/bin:/bin" }).status, code, body);
        }
    } finally {
        fs.rmSync(binDir, { recursive: true, force: true });
    }
});

test("large_enough rejects small pictures and those cropped to less than a third", () => {
    const c = loadCommands();
    const check = (size, floor) => spawnSync("sh", ["-c",
        `file() { echo 'JPEG image data, density 72x72, ${size}, components 3'; }; `
        + c.largeEnoughFunction(floor) + "large_enough x"]).status === 0;
    const fill = { width: 1920, height: 1080, fillsScreen: true };
    assert.equal(check("4254x4000", fill), true);
    assert.equal(check("1919x1079", fill), true);
    assert.equal(check("1800x1200", fill), false);
    assert.equal(check("4254x11181", fill), false);
    assert.equal(check("12000x2000", fill), false);
    assert.equal(check("4254x11181", { ...fill, fillsScreen: false }), true);
});

test("cacheFileName names a TIFF rendered by NASA for the JPEG it is", () => {
    const c = loadCommands();
    assert.equal(c.cacheFileName("n:a", "https://x/dynamicimage/assets/a.tif?w=1920&fit=clip"), "n_a.jpg");
    assert.equal(c.cacheFileName("n:a", "https://x/content/dam/a.tif"), "n_a.tif");
});
