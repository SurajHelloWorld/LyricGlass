.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
// Confidence-based music vs. non-music classifier (KDE Store pure-QML edition).

function thresholdFor(mode) {
    if (mode === 0) return 75; // Strict
    if (mode === 2) return 30; // Permissive
    if (mode === 3) return 0;  // Always
    return 50;                 // Balanced (default)
}

function classifyPlayerTier(identity, desktopEntry) {
    var combined = (String(identity || "") + " " + String(desktopEntry || "")).toLowerCase();
    var dedicated = ["gapless","g4music","spotify","strawberry","elisa","audacious","rhythmbox",
        "clementine","tauon","deadbeef","amberol","lollypop","quodlibet","qmmp","cmus","mpd",
        "ncspot","feishin","nuclear","tidal","deezer","applemusic","youtubemusic","ytmdesktop","pear-desktop","cider"];
    for (var i = 0; i < dedicated.length; ++i) {
        if (combined.indexOf(dedicated[i]) >= 0) return "music";
    }
    var browsers = ["chrome","chromium","brave","firefox","edge","vivaldi","opera","zen","librewolf","plasma-browser-integration"];
    for (var j = 0; j < browsers.length; ++j) {
        if (combined.indexOf(browsers[j]) >= 0) return "browser";
    }
    var general = ["vlc","mpv","celluloid","haruna","smplayer","totem","mplayer","dragon","kodi"];
    for (var k = 0; k < general.length; ++k) {
        if (combined.indexOf(general[k]) >= 0) return "general";
    }
    return "browser";
}

function matchesList(csv, identity, desktopEntry) {
    if (!csv) return false;
    var items = String(csv).split(",");
    var idL = String(identity || "").toLowerCase();
    var deL = String(desktopEntry || "").toLowerCase();
    for (var i = 0; i < items.length; ++i) {
        var t = items[i].trim().toLowerCase();
        if (t.length > 0 && (idL.indexOf(t) >= 0 || deL.indexOf(t) >= 0)) return true;
    }
    return false;
}

function classify(info, mode, allowCsv, blockCsv, manualOverride) {
    var tier = classifyPlayerTier(info.identity, info.desktopEntry);
    var reasons = [];

    if (matchesList(blockCsv, info.identity, info.desktopEntry)) {
        return { score: 0, accepted: false, tier: tier, reasons: ["Blocked by user blocklist"] };
    }
    if (manualOverride) {
        return { score: 100, accepted: true, tier: tier, reasons: ["Manual override"] };
    }
    var title = String(info.title || "").trim();
    if (!title) return { score: 0, accepted: false, tier: tier, reasons: ["Empty title"] };

    var score = 0;
    if (matchesList(allowCsv, info.identity, info.desktopEntry)) {
        score += 60; reasons.push("Allowlisted app (+60)");
    }
    if (tier === "music") { score += 45; reasons.push("Dedicated music player (+45)"); }
    else if (tier === "general") { score += 15; reasons.push("General media player (+15)"); }
    else { reasons.push("Browser / unknown player (+0)"); }

    var artist = String(info.artist || "").trim();
    var album = String(info.album || "").trim();
    if (artist) { score += 15; reasons.push("Artist + title (+15)"); }
    if (album) { score += 10; reasons.push("Album metadata (+10)"); }

    var titleL = title.toLowerCase();
    var artistL = artist.toLowerCase();
    var allText = titleL + " " + artistL + " " + album.toLowerCase();

    if (/\b(official\s+(music\s+|lyrical\s+)?video|official\s+audio|lyric(?:s|al)?\s+video|lyrical|music\s+video|full\s+(?:video\s+|audio\s+)?song|video\s+song|audio\s+song|full\s+audio|visualizer|unplugged|acoustic|remix|live\s+at)\b/.test(titleL)) {
        score += 30; reasons.push("Official music indicator (+30)");
    }
    if (artistL.indexOf("vevo") >= 0 || artistL.endsWith("- topic")) {
        score += 25; reasons.push("Music channel indicator (+25)");
    }

    if (/\b(podcast|audiobook|how\s+to|tutorial|walkthrough|gameplay|let'?s\s+play|review|unboxing|interview|lecture|webinar|keynote|livestream|episode|ep\.?\s*\d+|chapter\s+\d+|season\s+\d+|s\d+e\d+|trailer|teaser|vlog|reaction|news|debate|advertisement|sponsored)\b/.test(allText)) {
        score -= 45; reasons.push("Non-music indicator (-45)");
    }

    var dur = Number(info.durationSec || 0);
    if (dur > 0) {
        if (dur < 35) { score -= 50; reasons.push("Clip <35s / likely ad (-50)"); }
        else if (dur >= 60 && dur <= 600) { score += 5; reasons.push("Typical song duration (+5)"); }
        else if (dur > 900 && tier !== "music") { score -= 25; reasons.push("Long non-music media >15m (-25)"); }
    }

    score = Math.max(0, Math.min(100, score));
    return { score: score, accepted: score >= thresholdFor(mode), tier: tier, reasons: reasons };
}

if (typeof module !== "undefined") {
    module.exports = { thresholdFor, classifyPlayerTier, classify };
}
