.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
// Recording-aware track matching for LyricGlass (KDE Store pure-QML edition).
// NOTE: Qt 6 QJSEngine does NOT support ES2018 \p{L}/\p{N}/\p{M} regex escapes,
// so normalizeKey strips whitespace & punctuation via explicit Unicode ranges while
// preserving ALL Indic, Urdu/Arabic, CJK, Cyrillic, Latin letters, digits & matras.

function cleanTitle(title) {
    var s = String(title || "").trim();
    var bracketNoise = /\s*(?:\(|\[)\s*(?:official\s+(?:music\s+|lyrical\s+)?(?:video|audio|lyric(?:s)?\s+video|hd|4k|visualizer)|lyric(?:s|al)?\s+video|lyrical|full\s+(?:video\s+song|audio\s+song|video|audio|song)|video\s+song|audio\s+song|hd\s+video|4k\s+video|from\s+[^)\]]+|feat\.?\s+[^)\]]+|ft\.?\s+[^)\]]+|featuring\s+[^)\]]+|remaster(?:ed)?(?:\s+\d{4})?|explicit|clean(?:\s+version)?|album\s+version|radio\s+edit|original\s+motion\s+picture\s+soundtrack|ost)\s*(?:\)|\])/ig;
    var dashNoise = /\s*[-–—|]\s*(?:official\s+(?:music\s+|lyrical\s+)?(?:video|audio)|lyric(?:s|al)?\s+video|lyrical|from\s+["“']?[^|]+["”']?|remaster(?:ed)?(?:\s+\d{4})?|hd|4k|visualizer|full\s+(?:video\s+|audio\s+)?song|video\s+song|audio\s+song|audio|video)\s*$/i;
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

function splitTitleArtist(rawTitle) {
    var s = String(rawTitle || "").trim();
    var m = s.match(/^(.+?)\s+[-–—]\s+(.+)$/);
    if (!m) return { title: s, artist: "" };
    var left = m[1].trim();
    var right = m[2].trim();
    if (!left || !right) return { title: s, artist: "" };
    return { artist: left, title: right };
}

function splitArtists(artist) {
    var s = String(artist || "").trim();
    if (!s) return [];
    var cleaned = s.replace(/\s+-\s+topic$/i, "");
    var parts = cleaned.split(/\s*(?:,|;|&|\bfeat\.?|\bft\.?|\bfeaturing\b|\bx\b|×|\|)\s*/i);
    var out = [];
    for (var i = 0; i < parts.length; ++i) {
        var p = parts[i].trim();
        if (p) out.push(p);
    }
    return out;
}

function primaryArtist(artist) {
    var list = splitArtists(artist);
    return list.length > 0 ? list[0] : String(artist || "").trim();
}

// Explicit Qt 6 QJSEngine-safe Unicode punctuation/whitespace stripper.
// Preserves Hindi (Devanagari), Punjabi (Gurmukhi/Shahmukhi), Urdu/Arabic, Bengali,
// Gujarati, Tamil, Telugu, Kannada, Malayalam, CJK, Hangul, Cyrillic, Latin + combining marks.
var _STRIP_RE = /[\s\u0000-\u002F\u003A-\u0040\u005B-\u0060\u007B-\u00BF\u00D7\u00F7\u060C\u061B\u061F\u0640\u066A-\u066D\u06D4\u0964\u0965\u2000-\u206F\u2E00-\u2E7F\u3000-\u303F\uFEFF\uFF00-\uFF0F\uFF1A-\uFF20\uFF3B-\uFF40\uFF5B-\uFF65]+/g;

function normalizeKey(input) {
    var s = String(input || "");
    if (typeof s.normalize === "function") {
        try { s = s.normalize("NFKC"); } catch (e) {}
    }
    return s.toLowerCase().replace(_STRIP_RE, "");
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

function _isGenericCompilationAlbum(album) {
    var a = String(album || "").trim().toLowerCase();
    if (!a) return false;
    return /^(?:bollywood|various artists|greatest hits|best of|superhits|love songs|romantic hits|hits|top hits|party hits|singles|compilation)$/.test(a);
}

function _matchAlbum(qAlbum, cAlbum, cTitle) {
    if (!qAlbum) return false;
    if (keysEqual(qAlbum, cAlbum)) return true;
    var nq = normalizeKey(qAlbum);
    if (nq.length < 3) return false;
    var nc = normalizeKey(cAlbum);
    if (nc && (nc.indexOf(nq) >= 0 || nq.indexOf(nc) >= 0)) return true;
    // Match Bollywood soundtrack style: cTitle contains `(From "Brahmastra")`
    var fm = String(cTitle || "").match(/\bfrom\s+["“']?([^)"”'\]]+)/i);
    if (fm && keysEqual(qAlbum, fm[1])) return true;
    return false;
}

function scoreCandidate(qTitle, qArtist, qAlbum, qDurSec, cTitle, cArtist, cAlbum, cDurSec, maxDelta) {
    var limit = (typeof maxDelta === "number") ? maxDelta : 4.5;
    if (recordingVariant(qTitle) !== recordingVariant(cTitle)) return -1;

    var titleExact = keysEqual(qTitle, cTitle);
    var titleMatch = titleExact || keysEqual(cleanTitle(qTitle), cleanTitle(cTitle));
    if (!titleMatch) return -1;

    var artistExact = keysEqual(qArtist, cArtist);
    var artistBonus = 0;
    if (artistExact) {
        artistBonus = 24;
    } else if (keysEqual(primaryArtist(qArtist), primaryArtist(cArtist))) {
        artistBonus = 18;
    } else {
        // Handle multi-artist/soundtrack credits where singer isn't listed first
        // (e.g. "Pritam, Arijit Singh, Amitabh Bhattacharya" for query "Arijit Singh").
        var qList = splitArtists(qArtist);
        var cList = splitArtists(cArtist);
        var qNorms = {};
        for (var qi = 0; qi < qList.length; ++qi) {
            var qn = normalizeKey(qList[qi]);
            if (qn) qNorms[qn] = true;
        }
        var found = false;
        for (var ci = 0; ci < cList.length; ++ci) {
            var cn = normalizeKey(cList[ci]);
            if (cn && qNorms[cn]) { found = true; break; }
        }
        if (!found) return -1;
        artistBonus = 8;
    }

    var albumBonus = _matchAlbum(qAlbum, cAlbum, cTitle) ? 26 : 0;
    var compPenalty = _isGenericCompilationAlbum(cAlbum) ? 18 : 0;
    // Prefer official "(From ...)" soundtrack recordings slightly over stripped re-uploads.
    var soundtrackBonus = /\(\s*from\s+/i.test(String(cTitle || "")) && !compPenalty ? 10 : 0;

    if (qDurSec > 0) {
        if (!(cDurSec > 0)) return -1;
        var delta = Math.abs(cDurSec - qDurSec);
        if (delta > limit) return -1;
        return 100 + (titleExact ? 8 : 0) + artistBonus + albumBonus + soundtrackBonus - compPenalty - Math.floor(delta * 3);
    }
    return 80 + (titleExact ? 8 : 0) + artistBonus + albumBonus + soundtrackBonus - compPenalty;
}

function isSameTrackEnrichment(prevInfo, nextInfo) {
    if (!prevInfo || !nextInfo) return false;
    var pt = String(prevInfo.title || "").trim();
    var nt = String(nextInfo.title || "").trim();
    if (!pt || !nt) return false;
    if (recordingVariant(pt) !== recordingVariant(nt)) return false;
    if (!keysEqual(cleanTitle(pt), cleanTitle(nt))) return false;

    var pa = String(prevInfo.artist || "").trim();
    var na = String(nextInfo.artist || "").trim();
    if (pa && !na) return false;
    if (pa && na && !keysEqual(primaryArtist(pa), primaryArtist(na))) {
        // Allow staged artist list expansion when one primary artist matches the other's credit list.
        var pNorm = normalizeKey(primaryArtist(pa));
        var nNorm = normalizeKey(primaryArtist(na));
        var pList = splitArtists(pa).map(normalizeKey);
        var nList = splitArtists(na).map(normalizeKey);
        if (nList.indexOf(pNorm) < 0 && pList.indexOf(nNorm) < 0) return false;
    }

    var pd = Number(prevInfo.durationSec || 0);
    var nd = Number(nextInfo.durationSec || 0);
    if (pd > 0 && nd > 0 && Math.abs(pd - nd) > 2.5) return false;
    return true;
}

// Node.js test hook (ignored by QML engine)
if (typeof module !== "undefined") {
    module.exports = { cleanTitle, splitTitleArtist, splitArtists, primaryArtist, normalizeKey, keysEqual, recordingVariant, scoreCandidate, isSameTrackEnrichment };
}
