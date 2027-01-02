#!/usr/bin/env node
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
// Automated unit tests for the pure-QML KDE Store JS modules.

const assert = require("assert");
const fs = require("fs");
const path = require("path");
const vm = require("vm");

const jsDir = path.join(__dirname, "..", "plasmoid", "contents", "ui", "js");

function loadQmlJs(filename, mocks = {}) {
    const raw = fs.readFileSync(path.join(jsDir, filename), "utf8");
    const cleaned = raw
        .replace(/^\.pragma\s+library\s*$/gm, "")
        .replace(/^\.import\s+.*$/gm, "");
    const mod = { exports: {} };
    const ctx = Object.assign({ module: mod, exports: mod.exports, console }, mocks);
    vm.runInNewContext(cleaned, ctx, { filename });
    return mod.exports;
}

const Matcher = loadQmlJs("Matcher.js");
const Classifier = loadQmlJs("Classifier.js");
const Parsers = loadQmlJs("Parsers.js");
const Providers = loadQmlJs("Providers.js", { Matcher, Parsers });

let passed = 0;
function test(name, fn) {
    fn();
    passed += 1;
    console.log("  PASS  " + name);
}

test("Matcher cleans Bollywood/YouTube suffixes and preserves variants", () => {
    assert.strictEqual(Matcher.cleanTitle("Tum Hi Ho (Official Music Video) | Aashiqui 2"), "Tum Hi Ho");
    assert.strictEqual(Matcher.cleanTitle("Kesariya (From \"Brahmastra\")"), "Kesariya");
    assert.strictEqual(Matcher.cleanTitle("Song Name (Remastered 2024)"), "Song Name");
    assert.strictEqual(Matcher.primaryArtist("Arijit Singh, Pritam"), "Arijit Singh");
    assert.strictEqual(Matcher.primaryArtist("Artist Name - Topic"), "Artist Name");
    assert.strictEqual(Matcher.recordingVariant("Blinding Lights (Acoustic)"), "acoustic");
    assert.strictEqual(Matcher.recordingVariant("Song (Lo-Fi)"), "lofi");
    assert.ok(Matcher.scoreCandidate("Song (Live)", "Artist", "", 200, "Song", "Artist", "", 200) < 0);
    assert.ok(Matcher.scoreCandidate("Tum Hi Ho (Official Video)", "Arijit Singh, Mithoon", "Aashiqui 2", 262, "Tum Hi Ho", "Arijit Singh", "Aashiqui 2", 262) >= 100);
    assert.ok(Matcher.scoreCandidate("Track", "Artist", "", 200, "Track", "Artist", "", 215) < 0);
});

test("Matcher handles Hindi Devanagari, Punjabi Gurmukhi & Urdu punctuation cleanly", () => {
    assert.strictEqual(Matcher.normalizeKey("तुम ही हो।"), "तुमहीहो");
    assert.strictEqual(Matcher.normalizeKey("ਸਤਿ ਸ੍ਰੀ ਅਕਾਲ!"), "ਸਤਿ" + "ਸ੍ਰੀ" + "ਅਕਾਲ");
    assert.strictEqual(Matcher.normalizeKey("تم ہی ہو، میری زندگی؟"), "تمہیہومیریزندگی");
    assert.ok(Matcher.keysEqual("तुम ही हो", "तुम ही हो!"));
    assert.ok(Matcher.keysEqual("ਸਤਿ ਸ੍ਰੀ ਅਕਾਲ", "ਸਤਿ-ਸ੍ਰੀ-ਅਕਾਲ"));
    assert.ok(Matcher.keysEqual("تم ہی ہو", "تم ہی ہو؟"));
    const split = Matcher.splitTitleArtist("Arijit Singh - Tum Hi Ho");
    assert.strictEqual(split.artist, "Arijit Singh");
    assert.strictEqual(split.title, "Tum Hi Ho");
    assert.strictEqual(Matcher.cleanTitle("Kesariya (Lyrical Video) | Brahmastra"), "Kesariya");
});

test("Classifier distinguishes music from tutorials, podcasts, and ads", () => {
    const flac = Classifier.classify({ identity: "Strawberry", desktopEntry: "strawberry", title: "Nights", artist: "Frank Ocean", album: "Blonde", durationSec: 307 }, 1, "", "", false);
    assert.strictEqual(flac.accepted, true);
    assert.ok(flac.score >= 75);

    const ytMusic = Classifier.classify({ identity: "Chromium", desktopEntry: "chromium", title: "Midnight Drive (Official Music Video)", artist: "Synthwave - Topic", album: "", durationSec: 210 }, 1, "", "", false);
    assert.strictEqual(ytMusic.accepted, true);

    const bollywoodLyrical = Classifier.classify({ identity: "Firefox", desktopEntry: "firefox", title: "Tum Hi Ho (Lyrical Video)", artist: "Arijit Singh", album: "", durationSec: 262 }, 1, "", "", false);
    assert.strictEqual(bollywoodLyrical.accepted, true);

    const ytTut = Classifier.classify({ identity: "Firefox", desktopEntry: "firefox", title: "How to install Linux Tutorial", artist: "Tech Channel", album: "", durationSec: 840 }, 1, "", "", false);
    assert.strictEqual(ytTut.accepted, false);

    const podcast = Classifier.classify({ identity: "Spotify", desktopEntry: "spotify", title: "Tech Talk Episode 42", artist: "Host", album: "", durationSec: 3600 }, 1, "", "", false);
    assert.strictEqual(podcast.accepted, false);

    const ad = Classifier.classify({ identity: "Spotify", desktopEntry: "spotify", title: "Buy Now!", artist: "Ad", album: "", durationSec: 15 }, 1, "", "", false);
    assert.strictEqual(ad.accepted, false);

    const blocked = Classifier.classify({ identity: "Spotify", desktopEntry: "spotify", title: "Song", artist: "Artist", album: "Album", durationSec: 200 }, 3, "", "spotify", false);
    assert.strictEqual(blocked.accepted, false);

    const override = Classifier.classify({ identity: "Firefox", desktopEntry: "firefox", title: "How to install Linux", artist: "Channel", album: "", durationSec: 840 }, 0, "", "", true);
    assert.strictEqual(override.accepted, true);
});

test("Parsers reject DTD/XXE payloads safely", () => {
    const xxe = '<!DOCTYPE foo [<!ENTITY xxe SYSTEM "file:///etc/passwd">]><tt><body/>&xxe;</tt>';
    assert.strictEqual(Parsers.parseTtml(xxe, 100, true, "Test"), null);
    assert.strictEqual(Parsers.parseQrc(xxe, 100, "Test"), null);
});

test("Parsers parse TTML word timings, preferWordStart, and inter-span Hindi spacing", () => {
    const ttml = `<tt><body><div>
      <p begin="00:01.000" end="00:05.000">
        <span begin="00:01.400" end="00:02.000">Hello </span>
        <span begin="00:02.000" end="00:03.000">world</span>
        <span ttm:role="x-roman" begin="00:01.400" end="00:03.000">ignored</span>
      </p>
      <p begin="00:06.000" end="00:10.000">
        <span begin="00:06.000" end="00:07.000">तुम</span> <span begin="00:07.000" end="00:08.000">ही</span> <span begin="00:08.000" end="00:09.000">हो</span>
      </p>
    </div></body></tt>`;
    const doc = Parsers.parseTtml(ttml, 60, true, "Better Lyrics");
    assert.ok(doc !== null);
    assert.strictEqual(doc.quality, 3);
    assert.strictEqual(doc.format, "ttml");
    assert.strictEqual(doc.lines.length, 2);
    assert.strictEqual(doc.lines[0].startMs, 1400);
    assert.strictEqual(doc.lines[0].text, "Hello world");
    assert.strictEqual(doc.lines[0].words.length, 2);
    assert.strictEqual(doc.lines[1].text, "तुम ही हो");
    assert.strictEqual(doc.lines[1].script, "devanagari");
    assert.strictEqual(doc.lines[1].words.length, 3);
    assert.strictEqual(doc.lines[1].text.slice(doc.lines[1].words[1].startChar, doc.lines[1].words[1].endChar), "ही");
});

test("Parsers parse QRC word timings", () => {
    const qrc = '<QrcInfos><Lyric_1 LyricType="1" LyricContent="[1000,2500]Hel(1000,500)lo (1500,800)World(2300,1200)"/></QrcInfos>';
    const doc = Parsers.parseQrc(qrc, 60, "QQ Music");
    assert.ok(doc !== null);
    assert.strictEqual(doc.quality, 3);
    assert.strictEqual(doc.format, "qrc");
    assert.strictEqual(doc.lines[0].words.length, 3);
});

test("Parsers parse enhanced LRC with leading whitespace trimmed cleanly", () => {
    const elrc = "[offset:100]\n[00:01.00] <00:01.00>Hello <00:01.50>world\n[00:04.00]Next line";
    const doc = Parsers.parseLrc(elrc, "Test");
    assert.ok(doc !== null);
    assert.strictEqual(doc.quality, 3);
    assert.strictEqual(doc.format, "elrc");
    assert.strictEqual(doc.lines[0].startMs, 1100);
    assert.strictEqual(doc.lines[0].text, "Hello world");
    assert.strictEqual(doc.lines[0].words[0].startChar, 0);
    assert.strictEqual(doc.lines[0].text.slice(doc.lines[0].words[0].startChar, doc.lines[0].words[0].endChar), "Hello ");
    assert.strictEqual(doc.lines[0].words[0].beginMs, 1100);
});

test("Parsers detect Urdu RTL and Hindi/Punjabi/Urdu scripts", () => {
    assert.strictEqual(Parsers.detectRtl("تم ہی ہو میری زندگی"), true);
    assert.strictEqual(Parsers.detectRtl("तुम ही हो मेरी ज़िंदगी"), false);
    assert.strictEqual(Parsers.detectScript("تم ہی ہو میری زندگی"), "urdu");
    assert.strictEqual(Parsers.detectScript("तुम ही हो मेरी ज़िंदगी"), "devanagari");
    assert.strictEqual(Parsers.detectScript("ਤੂੰ ਮੇਰੀ ਜ਼ਿੰਦਗੀ"), "gurmukhi");
    assert.strictEqual(Parsers.detectScript("Hello world"), "latin");
    const plain = Parsers.parsePlain("تم ہی ہو\nतुम ही हो\nਤੂੰ ਮੇਰੀ", "Plain");
    assert.strictEqual(plain.lines[0].isRtl, true);
    assert.strictEqual(plain.lines[0].script, "urdu");
    assert.strictEqual(plain.lines[1].isRtl, false);
    assert.strictEqual(plain.lines[1].script, "devanagari");
    assert.strictEqual(plain.lines[2].script, "gurmukhi");
});

test("Providers enforce strict HTTPS allowlist, LRC.RED matching, and UTF-8 base64 decoding", () => {
    assert.strictEqual(Providers.isAllowedHttps("https://lrc.red/search.json?q=a"), true);
    assert.strictEqual(Providers.isAllowedHttps("https://lrc.red/s/USUM71609734.ttml"), true);
    assert.strictEqual(Providers.isAllowedHttps("https://lrclib.net/api/get?track_name=a"), true);
    assert.strictEqual(Providers.isAllowedHttps("https://api.betterlyrics.org/getLyrics?s=a"), true);
    assert.strictEqual(Providers.isAllowedHttps("https://api.lyrics.ovh/v1/a/b"), true);
    assert.strictEqual(Providers.isAllowedHttps("http://lrclib.net/api/get"), false);
    assert.strictEqual(Providers.isAllowedHttps("https://evil.example.com/lrclib.net"), false);
    assert.strictEqual(Providers.isAllowedHttps("https://lrclib.net.evil.com/api"), false);

    assert.strictEqual(Providers.isValidContact("listener@example.com"), true);
    assert.strictEqual(Providers.isValidContact("bad\nemail@example.com"), false);
    assert.strictEqual(Providers.isValidContact("not-an-email"), false);
    assert.strictEqual(Providers.isValidIsrc("usug11600976"), true);
    assert.strictEqual(Providers.isValidIsrc("../etc/passwd"), false);

    const hits = JSON.stringify({
        hits: [
            { isrc: "WRONG0000001", title: "Starboy (Remix)", artist: "The Weeknd", album: "Starboy", duration: 230 },
            { isrc: "usug11600976", title: "Starboy", artist: "The Weeknd, Daft Punk", album: "Starboy", duration: 230 }
        ]
    });
    assert.strictEqual(Providers.matchLrcRedIsrc(hits, "Starboy (Official Video)", "The Weeknd", "Starboy", 231), "USUG11600976");
    assert.strictEqual(Providers._b64DecodeUtf8(Buffer.from("तुम ही हो", "utf8").toString("base64")), "तुम ही हो");
});

test("Matcher matches Bollywood multi-artist credits and prefers official soundtrack over generic compilation", () => {
    const sc = Matcher.scoreCandidate("Kesariya", "Arijit Singh", "Brahmastra", 268,
        'Kesariya (From "Brahmastra")', "Pritam, Arijit Singh, Amitabh Bhattacharya",
        "Brahmastra (Original Motion Picture Soundtrack)", 268.165, 6.0);
    assert.ok(sc >= 100, "Expected multi-artist soundtrack match, got " + sc);

    const ost = Matcher.scoreCandidate("Tum Hi Ho", "Arijit Singh", "", 262,
        'Tum Hi Ho (From "Aashiqui 2")', "Arijit Singh",
        "Aashiqui 2 (Original Motion Picture Soundtrack)", 261.974, 6.0);
    const comp = Matcher.scoreCandidate("Tum Hi Ho", "Arijit Singh", "", 262,
        "Tum Hi Ho", "Arijit Singh", "Bollywood", 262.014, 6.0);
    assert.ok(ost > comp, `Expected OST (${ost}) > generic compilation (${comp})`);
});

test("Parsers strip nested x-bg spans without leaking backing-vocal words", () => {
    const ttml = `<tt><body><div>
      <p begin="02:19.610" end="02:23.809">
        <span begin="02:19.610" end="02:19.899">I'm</span> <span begin="02:19.899" end="02:20.059">just</span> <span begin="02:20.059" end="02:20.353">calling</span> <span begin="02:20.353" end="02:20.726">back</span> <span ttm:role="x-bg"><span begin="02:21.720" end="02:22.154">(Back</span> <span begin="02:22.154" end="02:22.889">again)</span></span>
      </p>
      <p begin="00:05.005" end="00:08.000">
        <span begin="00:05.000" end="00:05.500">Early</span> <span begin="00:05.500" end="00:06.000">word</span>
      </p>
    </div></body></tt>`;
    const doc = Parsers.parseTtml(ttml, 200, false, "LRC.RED");
    assert.ok(doc !== null);
    assert.strictEqual(doc.quality, 3);
    assert.strictEqual(doc.lines[0].text, "Early word");
    assert.strictEqual(doc.lines[0].words.length, 2);
    assert.strictEqual(doc.lines[1].text, "I'm just calling back");
    assert.strictEqual(doc.lines[1].words.length, 4);
});

test("Providers migrate legacy defaults, allow keyless LRC.RED, and run LRC.RED in Phase 0 with ISRC fallback", () => {
    assert.strictEqual(
        Providers.normalizeEnabledProviders("betterlyrics,qq,kugou,lrclib,lyricsovh"),
        "lrcred,betterlyrics,qq,netease,kugou,lrclib,lyricsovh"
    );
    assert.strictEqual(
        Providers.normalizeEnabledProviders("lrcred,betterlyrics,qq,kugou,lrclib,lyricsovh"),
        "lrcred,betterlyrics,qq,netease,kugou,lrclib,lyricsovh"
    );
    assert.strictEqual(Providers.normalizeEnabledProviders(""), "lrcred,betterlyrics,qq,netease,kugou,lrclib,lyricsovh");
    assert.strictEqual(Providers.normalizeEnabledProviders("betterlyrics,lrclib"), "betterlyrics,lrclib");

    assert.ok(Providers.buildLrcRedUserAgent("").startsWith("LyricGlass/"));
    assert.ok(Providers.buildLrcRedUserAgent("user@example.com").includes("user@example.com"));
    assert.ok(!Providers.buildLrcRedUserAgent("invalid email").includes("invalid"));

    const calls = [];
    const responses = {
        "https://lrc.red/search.json?q=Tum%20Hi%20Ho%20Arijit%20Singh": {
            status: 200,
            body: JSON.stringify({
                hits: [
                    { isrc: "QZDTV2000017", title: "Tum Hi Ho", artist: "Arijit Singh", album: "Bollywood", duration: 262.014 },
                    { isrc: "INS181303031", title: 'Tum Hi Ho (From "Aashiqui 2")', artist: "Arijit Singh", album: "Aashiqui 2", duration: 261.974 }
                ]
            })
        },
        "https://lrc.red/s/INS181303031.ttml": {
            status: 200,
            body: '<tt><body><div><p begin="10.0" end="12.0"><span begin="10.0" end="10.5">Hum</span> <span begin="10.5" end="11.0">tere</span></p></div></body></tt>'
        },
        "https://lrc.red/s/QZDTV2000017.ttml": {
            status: 200,
            body: '<tt><body><div><p begin="10.0" end="12.0">Hum tere</p></div></body></tt>'
        }
    };

    function MockXHR() { this.headers = {}; this.readyState = 0; }
    MockXHR.DONE = 4;
    MockXHR.prototype.open = function(method, url) { this.url = url; };
    MockXHR.prototype.setRequestHeader = function(k, v) { this.headers[k] = v; };
    MockXHR.prototype.abort = function() {};
    MockXHR.prototype.send = function() {
        calls.push({ url: this.url, headers: this.headers });
        const r = responses[this.url] || { status: 404, body: "" };
        this.status = r.status;
        this.responseText = r.body;
        this.readyState = 4;
        if (this.onreadystatechange) this.onreadystatechange();
    };

    const MockProviders = loadQmlJs("Providers.js", { Matcher, Parsers, XMLHttpRequest: MockXHR });
    let resultDoc = null;
    MockProviders.lookup(
        1,
        { title: "Tum Hi Ho", artist: "Arijit Singh", album: "", durationSec: 262 },
        "betterlyrics,qq,kugou,lrclib,lyricsovh",
        null,
        (t, doc) => { resultDoc = doc; },
        { lrcRedContact: "" }
    );
    assert.ok(resultDoc !== null, "Expected LRC.RED result with empty contact email");
    assert.strictEqual(resultDoc.provider, "LRC.RED");
    assert.strictEqual(resultDoc.quality, 3);
    assert.strictEqual(calls.length, 2, "Should hit only lrc.red search + TTML without calling Better Lyrics");
    assert.ok(calls[0].url.startsWith("https://lrc.red/search.json"));
    assert.ok(calls[0].headers["User-Agent"].startsWith("LyricGlass/"));
});

test("Matcher detects staged browser metadata enrichment safely", () => {
    const base = { title: "Starboy", artist: "", album: "", durationSec: 0 };
    const withArtist = { title: "Starboy", artist: "The Weeknd", album: "", durationSec: 0 };
    const withDur = { title: "Starboy", artist: "The Weeknd", album: "", durationSec: 230 };
    const withAlbum = { title: "Starboy", artist: "The Weeknd", album: "Starboy", durationSec: 230.6 };
    const withSuffix = { title: "Starboy (Official Video)", artist: "The Weeknd, Daft Punk", album: "Starboy", durationSec: 230.4 };

    assert.strictEqual(Matcher.isSameTrackEnrichment(base, withArtist), true);
    assert.strictEqual(Matcher.isSameTrackEnrichment(withArtist, withDur), true);
    assert.strictEqual(Matcher.isSameTrackEnrichment(withDur, withAlbum), true);
    assert.strictEqual(Matcher.isSameTrackEnrichment(withAlbum, withSuffix), true);

    // Reject genuinely different songs, variants, missing artist regressions, or big duration shifts
    assert.strictEqual(Matcher.isSameTrackEnrichment(withAlbum, { title: "Blinding Lights", artist: "The Weeknd", album: "After Hours", durationSec: 200 }), false);
    assert.strictEqual(Matcher.isSameTrackEnrichment(withAlbum, { title: "Starboy (Remix)", artist: "The Weeknd", album: "Starboy", durationSec: 230 }), false);
    assert.strictEqual(Matcher.isSameTrackEnrichment(withAlbum, { title: "Starboy", artist: "The Weeknd", album: "Starboy", durationSec: 260 }), false);
    assert.strictEqual(Matcher.isSameTrackEnrichment(withArtist, base), false);
    assert.strictEqual(Matcher.isSameTrackEnrichment(base, withDur), true);
});

test("Cache normalized fallback reuses native-player lyrics for browsers safely", () => {
    const lyricsTable = new Map();
    const offsetsTable = new Map();
    const normTable = new Map();
    const rowsObj = (arr) => ({ length: arr.length, item: (i) => arr[i] });
    const mockTx = {
        executeSql(sql, params = []) {
            if (sql.startsWith("CREATE TABLE")) return { rows: rowsObj([]) };
            if (sql.startsWith("SELECT offsetMs FROM offsets")) {
                const v = offsetsTable.get(params[0]);
                return { rows: rowsObj(v === undefined ? [] : [{ offsetMs: v }]) };
            }
            if (sql.startsWith("INSERT OR REPLACE INTO offsets")) {
                offsetsTable.set(params[0], params[1]);
                return { rows: rowsObj([]) };
            }
            if (sql.startsWith("SELECT quality, expiresAt FROM lyrics")) {
                const r = lyricsTable.get(params[0]);
                return { rows: rowsObj(r ? [{ quality: r.quality, expiresAt: r.expiresAt }] : []) };
            }
            if (sql.startsWith("SELECT payload, quality, createdAt, expiresAt FROM lyrics")) {
                const r = lyricsTable.get(params[0]);
                return { rows: rowsObj(r ? [r] : []) };
            }
            if (sql.startsWith("INSERT OR REPLACE INTO lyrics")) {
                lyricsTable.set(params[0], { payload: params[1], quality: params[2], createdAt: params[3], expiresAt: params[4] });
                return { rows: rowsObj([]) };
            }
            if (sql.startsWith("INSERT OR REPLACE INTO norm_index")) {
                normTable.set(params[0] + "::" + params[2], { normKey: params[0], durSec: params[1], cacheKey: params[2], updatedAt: params[3] });
                return { rows: rowsObj([]) };
            }
            if (sql.includes("FROM norm_index n JOIN lyrics l")) {
                const hits = [];
                for (const n of normTable.values()) {
                    if (n.normKey !== params[0]) continue;
                    const l = lyricsTable.get(n.cacheKey);
                    if (!l || l.quality <= 0) continue;
                    hits.push({ cacheKey: n.cacheKey, durSec: n.durSec, payload: l.payload, quality: l.quality, createdAt: l.createdAt, expiresAt: l.expiresAt, updatedAt: n.updatedAt });
                }
                hits.sort((a, b) => (b.quality - a.quality) || (b.updatedAt - a.updatedAt));
                return { rows: rowsObj(hits) };
            }
            if (sql === "DELETE FROM lyrics") { lyricsTable.clear(); return { rows: rowsObj([]) }; }
            if (sql === "DELETE FROM norm_index") { normTable.clear(); return { rows: rowsObj([]) }; }
            return { rows: rowsObj([]) };
        }
    };
    const MockSql = {
        LocalStorage: {
            openDatabaseSync: () => ({
                transaction: (fn) => fn(mockTx),
                readTransaction: (fn) => fn(mockTx)
            })
        }
    };
    const Cache = loadQmlJs("Cache.js", { Sql: MockSql, Matcher });
    const spotifyMeta = { title: "Starboy", artist: "The Weeknd", album: "Starboy", durationSec: 230.2 };
    const spotifyKey = Cache.makeKey(spotifyMeta.title, spotifyMeta.artist, spotifyMeta.album, spotifyMeta.durationSec);
    Cache.save(spotifyKey, { quality: 3, provider: "LRC.RED", lines: [{ startMs: 0, text: "I'm tryna put you" }] }, spotifyMeta);
    Cache.saveOffset(spotifyKey, -150);

    // Browser metadata: title suffix, missing album, rounded duration off by 1s
    const chromeMeta = { title: "Starboy (Official Video)", artist: "The Weeknd, Daft Punk", album: "", durationSec: 231 };
    const chromeKey = Cache.makeKey(chromeMeta.title, chromeMeta.artist, chromeMeta.album, chromeMeta.durationSec);
    assert.notStrictEqual(chromeKey, spotifyKey);
    const hit = Cache.load(chromeKey, 30, chromeMeta);
    assert.strictEqual(hit.hit, true);
    assert.strictEqual(hit.doc.provider, "LRC.RED");
    assert.strictEqual(hit.offsetMs, -150);

    // Different variant & huge duration delta must NOT reuse the cached entry
    const remixMeta = { title: "Starboy (Remix)", artist: "The Weeknd", album: "", durationSec: 230 };
    assert.strictEqual(Cache.load(Cache.makeKey(remixMeta.title, remixMeta.artist, remixMeta.album, remixMeta.durationSec), 30, remixMeta).hit, false);
    const extendedMeta = { title: "Starboy", artist: "The Weeknd", album: "", durationSec: 290 };
    assert.strictEqual(Cache.load(Cache.makeKey(extendedMeta.title, extendedMeta.artist, extendedMeta.album, extendedMeta.durationSec), 30, extendedMeta).hit, false);

    Cache.clearAll();
    assert.strictEqual(Cache.load(chromeKey, 30, chromeMeta).hit, false);
});

test("Parsers parse NetEase YRC word timings and prefer YRC over LRC", () => {
    const yrc = [
        "[1000,1500](1000,500,0)Hello (1500,1000,0)world",
        "[3000,1200](3000,600,0)Second (3600,600,0)line"
    ].join("\n");
    const doc = Parsers.parseYrc(yrc, 60, "NetEase");
    assert.ok(doc !== null);
    assert.strictEqual(doc.quality, 3);
    assert.strictEqual(doc.format, "yrc");
    assert.strictEqual(doc.provider, "NetEase");
    assert.strictEqual(doc.lines.length, 2);
    assert.strictEqual(doc.lines[0].text, "Hello world");
    assert.strictEqual(doc.lines[0].words.length, 2);
    assert.strictEqual(doc.lines[0].words[1].beginMs, 1500);
    assert.strictEqual(doc.lines[0].words[1].endMs, 2500);

    // JSON helper prefers YRC over LRC, and falls back to LRC cleanly
    const jsonYrc = JSON.stringify({ yrc: { lyric: yrc }, lrc: { lyric: "[00:01.00]Plain LRC line" } });
    const parsedYrc = Parsers.parseNetEaseJson(jsonYrc, 60, "NetEase");
    assert.strictEqual(parsedYrc.format, "yrc");
    assert.strictEqual(parsedYrc.quality, 3);

    const jsonLrc = JSON.stringify({ yrc: { lyric: "" }, lrc: { lyric: "[00:01.00]Fallback line" } });
    const parsedLrc = Parsers.parseNetEaseJson(jsonLrc, 60, "NetEase");
    assert.strictEqual(parsedLrc.format, "lrc");
    assert.strictEqual(parsedLrc.quality, 2);
    assert.strictEqual(parsedLrc.provider, "NetEase");

    // Reject malformed / single-line YRC
    assert.strictEqual(Parsers.parseYrc("[1000,1000](1000,500,0)Only one", 60, "NetEase"), null);
    assert.strictEqual(Parsers.parseNetEaseJson("{bad json", 60, "NetEase"), null);
});

test("Providers allow music.163.com HTTPS and resolve NetEase YRC with multi-artist matching", () => {
    assert.strictEqual(Providers.isAllowedHttps("https://music.163.com/api/search/get?s=a"), true);
    assert.strictEqual(Providers.isAllowedHttps("https://music.163.com/api/song/lyric?id=1"), true);
    assert.strictEqual(Providers.isAllowedHttps("http://music.163.com/api/search/get?s=a"), false);
    assert.strictEqual(Providers.isAllowedHttps("https://music.163.com.evil.example/api"), false);

    const calls = [];
    const responses = {
        "https://music.163.com/api/search/get?s=Kesariya%20Arijit%20Singh&type=1&limit=10&offset=0": {
            status: 200,
            body: JSON.stringify({
                result: {
                    songs: [
                        { id: 111, name: "Kesariya (Remix)", artists: [{ name: "DJ X" }], album: { name: "Mix" }, duration: 268000 },
                        { id: 222, name: 'Kesariya (From "Brahmastra")', artists: [{ name: "Pritam" }, { name: "Arijit Singh" }], album: { name: "Brahmastra" }, duration: 268100 }
                    ]
                }
            })
        },
        "https://music.163.com/api/song/lyric?id=222&lv=1&kv=1&yv=1": {
            status: 200,
            body: JSON.stringify({
                yrc: {
                    lyric: "[1000,1500](1000,700,0)Kesariya (1700,800,0)tera\n[3000,1400](3000,700,0)Ishq (3700,700,0)hai"
                },
                lrc: { lyric: "[00:01.00]Kesariya tera" }
            })
        }
    };
    function MockXHR() { this.headers = {}; this.readyState = 0; }
    MockXHR.DONE = 4;
    MockXHR.prototype.open = function(method, url) { this.url = url; };
    MockXHR.prototype.setRequestHeader = function(k, v) { this.headers[k] = v; };
    MockXHR.prototype.abort = function() {};
    MockXHR.prototype.send = function() {
        calls.push(this.url);
        const r = responses[this.url] || { status: 404, body: "" };
        this.status = r.status;
        this.responseText = r.body;
        this.readyState = 4;
        if (this.onreadystatechange) this.onreadystatechange();
    };
    const MockProviders = loadQmlJs("Providers.js", { Matcher, Parsers, XMLHttpRequest: MockXHR });
    let resultDoc = null;
    MockProviders.lookup(
        7,
        { title: "Kesariya", artist: "Arijit Singh", album: "Brahmastra", durationSec: 268 },
        "netease",
        null,
        (t, doc) => { resultDoc = doc; },
        {}
    );
    assert.ok(resultDoc !== null);
    assert.strictEqual(resultDoc.provider, "NetEase");
    assert.strictEqual(resultDoc.format, "yrc");
    assert.strictEqual(resultDoc.quality, 3);
    assert.strictEqual(calls.length, 2);
});

console.log(`All ${passed} JS module tests passed.`);
