.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
// Recording-aware track matching for LyricGlass (KDE Store pure-QML edition).

function cleanTitle(title) {
    var s = String(title || "").trim();
    var bracketNoise = /\s*(?:\(|\[)\s*(?:official\s+(?:music\s+)?(?:video|audio|lyric\s+video|hd|4k|visualizer)|lyric(?:s)?\s+video|full\s+(?:video|audio|song)|hd\s+video|4k\s+video|from\s+[^)\]]+|feat\.?\s+[^)\]]+|ft\.?\s+[^)\]]+|featuring\s+[^)\]]+|remaster(?:ed)?(?:\s+\d{4})?|explicit|clean(?:\s+version)?|album\s+version|radio\s+edit|original\s+motion\s+picture\s+soundtrack|ost)\s*(?:\)|\])/ig;
    var dashNoise = /\s*[-–—|]\s*(?:official\s+(?:music\s+)?(?:video|audio)|lyric(?:s)?\s+video|from\s+["“']?[^|]+["”']?|remaster(?:ed)?(?:\s+\d{4})?|hd|4k|visualizer|full\s+song|audio|video)\s*$/i;
    for (var pass = 0; pass < 4; ++pass) {
        var prev = s;
        s = s.replace(bracketNoise, "").replace(dashNoise, "");
        var pipeIdx = s.indexOf("|");
        if (pipeIdx > 2) s = s.substring(0, pipeIdx);
        s = s.trim();
        if (s === prev) break;
    }
    return s;
}

function primaryArtist(artist) {
    var s = String(artist || "").trim();
    var low = s.toLowerCase();
    var seps = [",", ";", " & ", " feat. ", " feat ", " ft. ", " ft ", " featuring ", " x ", " × ", " | ", " - topic"];
    var cut = s.length;
    for (var i = 0; i < seps.length; ++i) {
        var idx = low.indexOf(seps[i]);
        if (idx > 0 && idx < cut) cut = idx;
    }
    s = s.substring(0, cut).trim();
    if (s.toLowerCase().endsWith(" - topic")) s = s.substring(0, s.length - 8).trim();
    return s;
}

function normalizeKey(input) {
    var s = String(input || "");
    if (typeof s.normalize === "function") s = s.normalize("NFKC");
    return s.toLowerCase().replace(/[^\p{L}\p{N}\p{M}]+/gu, "");
}

function keysEqual(a, b) {
    var na = normalizeKey(a);
    var nb = normalizeKey(b);
    return na.length > 0 && na === nb;
}

function recordingVariant(title) {
    var m = String(title || "").match(/(?:^|[\s(\[-])(live|acoustic|remix|unplugged|instrumental|karaoke|slowed|reverb|lofi|lo-fi|cover)(?:$|[\s)\]-])/i);
    if (!m) return "";
    var v = m[1].toLowerCase();
    return v === "lo-fi" ? "lofi" : v;
}

function scoreCandidate(qTitle, qArtist, qAlbum, qDurSec, cTitle, cArtist, cAlbum, cDurSec, maxDelta) {
    var limit = (typeof maxDelta === "number") ? maxDelta : 3.0;
    if (recordingVariant(qTitle) !== recordingVariant(cTitle)) return -1;

    var titleExact = keysEqual(qTitle, cTitle);
    var titleMatch = titleExact || keysEqual(cleanTitle(qTitle), cleanTitle(cTitle));
    if (!titleMatch) return -1;

    var artistExact = keysEqual(qArtist, cArtist);
    var artistMatch = artistExact || keysEqual(primaryArtist(qArtist), primaryArtist(cArtist));
    if (!artistMatch) return -1;

    if (qDurSec > 0) {
        if (!(cDurSec > 0)) return -1;
        var delta = Math.abs(cDurSec - qDurSec);
        if (delta > limit) return -1;
        return 100 + (titleExact ? 20 : 0) + (artistExact ? 20 : 0)
             + (qAlbum && keysEqual(qAlbum, cAlbum) ? 12 : 0) - Math.floor(delta * 3);
    }
    return 80 + (titleExact ? 20 : 0) + (artistExact ? 20 : 0)
         + (qAlbum && keysEqual(qAlbum, cAlbum) ? 12 : 0);
}

// Node.js test hook (ignored by QML engine)
if (typeof module !== "undefined") {
    module.exports = { cleanTitle, primaryArtist, normalizeKey, keysEqual, recordingVariant, scoreCandidate };
}
