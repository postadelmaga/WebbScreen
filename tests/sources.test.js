/*
 * Unit tests for package/contents/code/sources.js (zero external dependencies).
 * Run with: node --test tests/*.test.js
 */

const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");

const SOURCES_PATH = path.join(__dirname, "..", "package", "contents", "code", "sources.js");
const SOURCES_CODE = fs.readFileSync(SOURCES_PATH, "utf8");

function loadSources(responder) {
    const requests = [];
    class XMLHttpRequest {
        static DONE = 4;
        open(method, url) {
            this._method = method;
            this._url = url;
            this._headers = {};
        }
        setRequestHeader(k, v) {
            this._headers[k] = v;
        }
        getResponseHeader(name) {
            const headers = this._respHeaders || {};
            const target = name.toLowerCase();
            for (const k of Object.keys(headers)) {
                if (k.toLowerCase() === target) {
                    return headers[k];
                }
            }
            return null;
        }
        send() {
            requests.push({ method: this._method, url: this._url, headers: this._headers });
            const reply = responder ? responder(this._method, this._url, this._headers) : { status: 404, body: "" };
            setImmediate(() => {
                this.readyState = 4;
                this.status = reply.status;
                this.responseText = reply.body || "";
                this._respHeaders = reply.headers || {};
                if (this.onreadystatechange) {
                    this.onreadystatechange();
                }
            });
        }
    }
    const sandbox = { XMLHttpRequest, console };
    vm.createContext(sandbox);
    vm.runInContext(SOURCES_CODE, sandbox, { filename: SOURCES_PATH });
    sandbox._requests = requests;
    return sandbox;
}

test("decodeEntities and stripHtml decode named, decimal, and hex entities in a single pass", () => {
    const s = loadSources();
    assert.equal(s.decodeEntities("Cat&rsquo;s Head &amp; &ldquo;Pillars&rdquo;"), "Cat’s Head & “Pillars”");
    assert.equal(s.decodeEntities("&#8217;&#x2014;"), "’—");
    assert.equal(s.decodeEntities("&amp;lt;script&amp;gt;"), "&lt;script&gt;");
    assert.equal(s.stripHtml("<p>Hello <b>Webb</b> &nbsp; world</p>"), "Hello Webb world");
    assert.equal(s.truncate("one two three four", 10), "one two…");
});

test("isPhotograph filters graphics, illustrations, spectra, compass, and non-sky press items", () => {
    const s = loadSources();
    assert.equal(s.isPhotograph({ title: "Cat's Head Nebula (Webb NIRCam Image)", mediaText: "Image: NASA, ESA, CSA, STScI", description: "A star-forming nebula." }), true);
    assert.equal(s.isPhotograph({ title: "Dwarf Galaxy NGC 4449", mediaText: "Image: NASA, ESA, Hubble", description: "Captured with ACS." }), true);

    assert.equal(s.isPhotograph({ title: "Exoplanet WASP-39 b (Artist’s Concept)" }), false);
    assert.equal(s.isPhotograph({ title: "Trifid Nebula (WFC3 Compass Image)" }), false);
    assert.equal(s.isPhotograph({ title: "Little Red Dot: Real and Simulated Graphic" }), false);
    assert.equal(s.isPhotograph({ title: "Cover page of the 2027 ESA/Hubble and ESA/Webb calendar" }), false);
    assert.equal(s.isPhotograph({ title: "Webb Sunshield Deployment Test" }), false);
    assert.equal(s.isPhotograph({ title: "Hebe's Stars in Context", mediaText: "This graphic shows the extreme properties of Hebe’s stars." }), false);
    assert.equal(s.isPhotograph({ title: "Haumea Interior", mediaText: "Artwork: NASA, ESA, STScI" }), false);
    assert.equal(s.isPhotograph({ title: "Spectrum Chart", mediaText: "Graphic: STScI" }), false);
});

test("isOwnMission separates Webb, Roman, and Hubble frames in joint releases", () => {
    const s = loadSources();
    assert.equal(s.isOwnMission({ source: "nasascience", title: "Cat's Head Nebula (Hubble WFC3 Image)", instrument: "WFC3/UVIS" }), false);
    assert.equal(s.isOwnMission({ source: "nasascience", title: "Cat's Head Nebula (Webb NIRCam Image)", instrument: "NIRCam" }), true);
    assert.equal(s.isOwnMission({ source: "nasascience", title: "Joint View (Hubble and Webb)", instrument: "Hubble: ACS · Webb: NIRCam" }), true);

    assert.equal(s.isOwnMission({ source: "nasaroman", title: "Abell 3128 (Roman WFI)", instrument: "WFI" }), true);
    assert.equal(s.isOwnMission({ source: "nasaroman", title: "Abell 3128 (Webb NIRCam)", instrument: "NIRCam" }), false);

    assert.equal(s.isOwnMission({ source: "nasahubble", title: "Cat's Head Nebula (Hubble WFC3 Image)", instrument: "WFC3/UVIS" }), true);
    assert.equal(s.isOwnMission({ source: "nasahubble", title: "Cat's Head Nebula (Webb NIRCam Image)", instrument: "NIRCam" }), false);
    assert.equal(s.isOwnMission({ source: "nasahubble", title: "Dwarf Galaxy NGC 4449", instrument: "ACS" }), true);
});

test("formatInstrument and extractInstrument normalize instrument labels", () => {
    const s = loadSources();
    assert.equal(s.formatInstrument("Hubble> ACS/WFC Webb> NIRCam"), "Hubble: ACS/WFC · Webb: NIRCam");
    assert.equal(s.formatInstrument("Webb: NIRCam; Hubble: WFC3/UVIS"), "Webb: NIRCam · Hubble: WFC3/UVIS");
    assert.equal(s.extractInstrument("Cat’s Head Nebula (Webb NIRCam and MIRI image)"), "NIRCam, MIRI");
    assert.equal(s.extractInstrument("Bringing hidden stars to light"), "");
});

test("nasaScienceCandidates caps dynamic renditions at 5000px and considers direct master when needed", () => {
    const s = loadSources();
    const master = {
        url: "https://assets.science.nasa.gov/content/dam/science/missions/webb/big.jpg",
        width: 8000,
        height: 4500
    };
    const cfg4k = { targetWidth: 3840, targetHeight: 2160, fillsScreen: true, matchScreen: false };
    const urls4k = s.nasaScienceCandidates(master, 25 * 1024 * 1024, cfg4k);
    assert.ok(urls4k.every(u => !/w=8000/.test(u)), "dynamicimage width must never exceed 5000");
    assert.ok(urls4k[0].includes("?w=5000&fit=clip"), "expected 5000px dynamic rendition first within 25MB budget");

    const cfg6k = { targetWidth: 6016, targetHeight: 3384, fillsScreen: true, matchScreen: false };
    const urls6k = s.nasaScienceCandidates(master, 100 * 1024 * 1024, cfg6k);
    assert.equal(urls6k[0], master.url, "5K+ screen should fall back to direct /content/dam/ master");
});

test("nasaScienceCandidates prefers an original within budget to a rendition of it", () => {
    const s = loadSources();
    const MB = 1024 * 1024;
    const cfg = { targetWidth: 1920, targetHeight: 1080, fillsScreen: true, matchScreen: false };
    const master = (size, extra) => ({ url: "https://assets.science.nasa.gov/content/dam/a.jpg",
                                       width: 4254, height: 4000, size: size, ...extra });
    const first = (m, c) => s.nasaScienceCandidates(m, 25 * MB, c || cfg)[0];
    assert.equal(first(master(14 * MB)), master().url);
    assert.match(first(master(30 * MB)), /dynamicimage/);
    assert.match(first(master(14 * MB, { url: "https://x/content/dam/a.tif" })), /dynamicimage/);
    assert.match(first(master(20 * MB, { width: 12000, height: 9000 })), /dynamicimage/, "too big for Qt to decode");
    const saving = { ...cfg, matchScreen: true };
    assert.match(first(master(14 * MB), saving), /w=1920/);
    assert.equal(first(master(3 * MB), saving), master().url);
});

test("pictures too tall or too wide to fill the screen are left out", () => {
    const s = loadSources();
    const cats = { url: "https://x/content/dam/cats.jpg", width: 4254, height: 11159, size: 14254942 };
    const cfg = { targetWidth: 1920, targetHeight: 1080, fillsScreen: true };
    assert.equal(s.nasaScienceCandidates(cats, 25e6, cfg).length, 0);
    assert.ok(s.nasaScienceCandidates(cats, 25e6, { ...cfg, fillsScreen: false }).length > 0);
    assert.equal(s.croppedTooFar(3000, 4000, cfg), false);
    assert.equal(s.croppedTooFar(12000, 2000, cfg), true);
});

test("esa() excludes items in ESA's category/graphics feed when photographsOnly is true", async () => {
    const mainFeed = `<?xml version="1.0"?><rss><channel>
        <item>
            <title>Hebe and GN-z11 (NIRCam Image)</title>
            <link>https://esawebb.org/images/weic2623a/</link>
            <description>Real Webb photo.</description>
            <pubDate>Fri, 18 Dec 2026 14:00:00 +0100</pubDate>
            <enclosure url="https://cdn.esawebb.org/archives/images/screen/weic2623a.jpg" type="image/jpeg"/>
        </item>
        <item>
            <title>Hebe's Stars in Context</title>
            <link>https://esawebb.org/images/weic2623b/</link>
            <description>Comparison of star populations.</description>
            <pubDate>Fri, 18 Dec 2026 14:00:00 +0100</pubDate>
            <enclosure url="https://cdn.esawebb.org/archives/images/screen/weic2623b.jpg" type="image/jpeg"/>
        </item>
    </channel></rss>`;
    const graphicsFeed = `<?xml version="1.0"?><rss><channel>
        <item>
            <title>Hebe's Stars in Context</title>
            <link>https://esawebb.org/images/weic2623b/</link>
            <enclosure url="https://cdn.esawebb.org/archives/images/screen/weic2623b.jpg" type="image/jpeg"/>
        </item>
    </channel></rss>`;

    const responder = (_m, url) => {
        if (url === "https://esawebb.org/images/feed/") return { status: 200, body: mainFeed };
        if (url === "https://esawebb.org/images/feed/category/graphics/") return { status: 200, body: graphicsFeed };
        return { status: 404, body: "" };
    };

    const s1 = loadSources(responder);
    const list1 = await new Promise(resolve => s1.esa({ photographsOnly: true }, (l, e) => {
        assert.equal(e, null);
        resolve(l);
    }));
    assert.deepEqual(Array.from(list1, x => x.id), ["esa:weic2623a"]);
    assert.equal(list1[0].instrument, "NIRCam");
    assert.equal(s1._requests.length, 2);

    const s2 = loadSources(responder);
    const list2 = await new Promise(resolve => s2.esa({ photographsOnly: false }, (l, e) => {
        assert.equal(e, null);
        resolve(l);
    }));
    assert.deepEqual(Array.from(list2, x => x.id), ["esa:weic2623a", "esa:weic2623b"]);
    assert.equal(s2._requests.length, 1);
});

test("fetchNasaScience paginates only when page 1 is full and tolerates extra-page errors", async () => {
    function makeItem(i) {
        return {
            id: i,
            slug: "img-" + i,
            date_gmt: "2026-12-01T00:00:00",
            link: "https://science.nasa.gov/asset/img-" + i,
            title: { rendered: "Nebula " + i + " (Webb NIRCam Image)" },
            excerpt: { rendered: "<p>Caption</p>" },
            acf: {
                credits: "Image: NASA, ESA, CSA, STScI",
                data_instrument: "NIRCam",
                downloads: [{ url: "https://assets.science.nasa.gov/content/dam/a" + i + ".jpg", width: 4000, height: 3000 }]
            }
        };
    }
    const page1Full = Array.from({ length: 100 }, (_, i) => makeItem(i + 1));
    const page2Items = [makeItem(101), makeItem(102)];

    const s = loadSources((_m, url) => {
        if (url.includes("&page=1&")) return { status: 200, body: JSON.stringify(page1Full) };
        if (url.includes("&page=2&")) return { status: 200, body: JSON.stringify(page2Items) };
        return { status: 400, body: JSON.stringify({ code: "rest_post_invalid_page_number" }) };
    });

    const entries = await new Promise(resolve => s.nasascience({
        photographsOnly: true,
        nasaPages: 3,
        maxBytes: 25 * 1024 * 1024
    }, (l, e) => {
        assert.equal(e, null);
        resolve(l);
    }));
    assert.equal(entries.length, 102);
    assert.equal(entries[0].instrument, "NIRCam");
    assert.equal(s._requests.length, 3);

    // Small archive (< 100 items on page 1) must NOT fetch page 2
    const sSmall = loadSources(() => ({ status: 200, body: JSON.stringify([makeItem(1), makeItem(2)]) }));
    const smallEntries = await new Promise(resolve => sSmall.nasaroman({
        photographsOnly: true,
        nasaPages: 3
    }, (l, e) => {
        assert.equal(e, null);
        resolve(l);
    }));
    assert.equal(smallEntries.length, 2);
    assert.equal(sSmall._requests.length, 1);
});

test("fetchAll preserves instrument metadata, deduplicates joint releases, and keeps preferred source", async () => {
    const nasaPayload = [{
        id: 1,
        slug: "cats-head",
        date_gmt: "2026-12-10T12:00:00",
        link: "https://science.nasa.gov/asset/cats-head",
        title: { rendered: "Cat’s Head Nebula (Webb NIRCam Image)" },
        excerpt: { rendered: "<p>Webb view</p>" },
        acf: {
            credits: "NASA, ESA, CSA, STScI",
            data_instrument: "NIRCam",
            downloads: [{ url: "https://assets.science.nasa.gov/content/dam/cats.jpg", width: 4000, height: 3000 }]
        }
    }];
    const esaFeed = `<?xml version="1.0"?><rss><channel><item>
        <title>Cat's Head Nebula (Webb NIRCam image)</title>
        <link>https://esawebb.org/images/weic2622c/</link>
        <description>ESA duplicate</description>
        <pubDate>Thu, 10 Dec 2026 12:00:00 +0000</pubDate>
        <enclosure url="https://cdn.esawebb.org/archives/images/screen/weic2622c.jpg" type="image/jpeg"/>
    </item></channel></rss>`;

    const s = loadSources((_m, url) => {
        if (url.includes("science.nasa.gov")) return { status: 200, body: JSON.stringify(nasaPayload) };
        if (url === "https://esawebb.org/images/feed/") return { status: 200, body: esaFeed };
        return { status: 200, body: "<rss><channel></channel></rss>" };
    });

    const { entries, errors } = await new Promise(resolve => s.fetchAll({
        enabledSources: ["nasascience", "esa"],
        photographsOnly: true,
        nasaPages: 1
    }, (entries, errors) => resolve({ entries, errors })));

    assert.deepEqual(Array.from(errors), []);
    assert.equal(entries.length, 1);
    assert.equal(entries[0].source, "nasascience");
    assert.equal(entries[0].instrument, "NIRCam");
    assert.equal("mediaText" in entries[0], false);
});

test("isPhotograph drops Hubble graphics that name no instrument", () => {
    const s = loadSources();
    const hubble = (title, instrument) => s.isPhotograph({ source: "nasahubble", title, instrument });
    assert.equal(hubble("NGC 1546", "WFC3/UVIS"), true);
    assert.equal(hubble("Energy Ladder", ""), false);
    assert.equal(hubble("Neptune Cloud Cover and Solar Cycle Over Three Decades", "WFPC2 and WFC3"), false);
    assert.equal(s.isPhotograph({ source: "esa", title: "N159 (wide view)", instrument: "" }), true);
});
