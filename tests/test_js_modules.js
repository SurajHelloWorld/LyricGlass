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

console.log(`All ${passed} JS module tests passed.`);
