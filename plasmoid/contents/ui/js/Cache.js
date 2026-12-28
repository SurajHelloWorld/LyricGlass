.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
// Persistent SQLite lyrics & per-track offset cache via QtQuick.LocalStorage.
// Zero external dependencies, works identically on every KDE Plasma 6 distro.

.import QtQuick.LocalStorage as Sql

function _db() {
    var db = Sql.LocalStorage.openDatabaseSync("LyricGlassCache", "1.0", "LyricGlass Lyrics Cache", 16 * 1024 * 1024);
    db.transaction(function(tx) {
        tx.executeSql("CREATE TABLE IF NOT EXISTS lyrics (key TEXT PRIMARY KEY, payload TEXT, quality INT, createdAt INT, expiresAt INT)");
        tx.executeSql("CREATE TABLE IF NOT EXISTS offsets (key TEXT PRIMARY KEY, offsetMs INT)");
    });
    return db;
}

function _offsetKeyFromCacheKey(key) {
    return String(key || "").replace(/^v\d+\|/, "off|");
}

function makeKey(title, artist, album, durSec) {
    return [
        "v3",
        String(title || "").trim().toLowerCase(),
        String(artist || "").trim().toLowerCase(),
        String(album || "").trim().toLowerCase(),
        String(Math.round(Number(durSec || 0)))
    ].join("|");
}

function load(key, maxAgeDays) {
    var out = { hit: false, negative: false, doc: null, offsetMs: 0 };
    try {
        var now = Math.floor(Date.now() / 1000);
        var offKey = _offsetKeyFromCacheKey(key);
        var v2Key = String(key || "").replace(/^v\d+\|/, "v2|");
        _db().readTransaction(function(tx) {
            var o = tx.executeSql("SELECT offsetMs FROM offsets WHERE key = ?", [offKey]);
            if (o.rows.length === 0) o = tx.executeSql("SELECT offsetMs FROM offsets WHERE key = ?", [key]);
            if (o.rows.length === 0) o = tx.executeSql("SELECT offsetMs FROM offsets WHERE key = ?", [v2Key]);
            if (o.rows.length > 0) out.offsetMs = Number(o.rows.item(0).offsetMs) || 0;
            var rs = tx.executeSql("SELECT payload, quality, createdAt, expiresAt FROM lyrics WHERE key = ?", [key]);
            if (rs.rows.length === 0) return;
            var row = rs.rows.item(0);
            if (row.expiresAt > 0 && now >= row.expiresAt) return;
            if (maxAgeDays > 0 && (now - row.createdAt) > maxAgeDays * 86400) return;
            if (row.quality === 0) { out.hit = true; out.negative = true; return; }
            var doc = JSON.parse(row.payload);
            if (doc && doc.lines && doc.lines.length > 0) { doc.cached = true; out.hit = true; out.doc = doc; }
        });
    } catch (e) {}
    return out;
}

function save(key, doc) {
    if (!doc || !doc.lines || doc.lines.length === 0) return;
    try {
        var now = Math.floor(Date.now() / 1000);
        var newQuality = Number(doc.quality || 1);
        var payload = JSON.stringify(doc);
        if (payload.length > 512 * 1024) return;
        _db().transaction(function(tx) {
            // Never overwrite a higher-quality cached entry (e.g. Word-synced) with a lower-quality one.
            var prev = tx.executeSql("SELECT quality, expiresAt FROM lyrics WHERE key = ?", [key]);
            if (prev.rows.length > 0) {
                var pq = Number(prev.rows.item(0).quality || 0);
                var pexp = Number(prev.rows.item(0).expiresAt || 0);
                if (pq > newQuality && (pexp === 0 || pexp > now)) return;
            }
            tx.executeSql("INSERT OR REPLACE INTO lyrics (key, payload, quality, createdAt, expiresAt) VALUES (?, ?, ?, ?, 0)",
                          [key, payload, newQuality, now]);
        });
    } catch (e) {}
}

function saveNegative(key, ttlSec) {
    try {
        var now = Math.floor(Date.now() / 1000);
        _db().transaction(function(tx) {
            var prev = tx.executeSql("SELECT quality FROM lyrics WHERE key = ?", [key]);
            if (prev.rows.length > 0 && Number(prev.rows.item(0).quality || 0) > 0) return;
            tx.executeSql("INSERT OR REPLACE INTO lyrics (key, payload, quality, createdAt, expiresAt) VALUES (?, '', 0, ?, ?)",
                          [key, now, now + Math.max(60, ttlSec || 3600)]);
        });
    } catch (e) {}
}

function saveOffset(key, offsetMs) {
    try {
        var v = Math.max(-10000, Math.min(10000, Math.round(Number(offsetMs || 0))));
        var offKey = _offsetKeyFromCacheKey(key);
        _db().transaction(function(tx) {
            if (v === 0) tx.executeSql("DELETE FROM offsets WHERE key = ?", [offKey]);
            else tx.executeSql("INSERT OR REPLACE INTO offsets (key, offsetMs) VALUES (?, ?)", [offKey, v]);
        });
    } catch (e) {}
}

function clearAll() {
    try {
        _db().transaction(function(tx) {
            tx.executeSql("DELETE FROM lyrics");
        });
    } catch (e) {}
}
