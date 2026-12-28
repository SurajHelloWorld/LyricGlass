.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
// Pure-QML async multi-provider client (HTTPS allowlist, ticket cancellation,
// no custom restricted headers, works on every KDE Plasma 6 distro via KDE Store!).

.import "Matcher.js" as Matcher
.import "Parsers.js" as Parsers

var ALLOWED_HOSTS = {
    "lrc.red": true,
    "api.betterlyrics.org": true,
    "lyrics.kugou.com": true,
    "lrclib.net": true,
    "api.lyrics.ovh": true
};

var _activeXhrs = {};

function isAllowedHttps(url) {
    var m = String(url || "").match(/^https:\/\/([^\/:?#]+)(?:[\/:?#]|$)/i);
    return m !== null && Boolean(ALLOWED_HOSTS[m[1].toLowerCase()]);
}

function isValidContact(email) {
    var s = String(email || "").trim();
    if (!s || s.length > 160 || /[\s\r\n"';()<>]/.test(s)) return false;
    return /^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(s);
}

function isValidIsrc(raw) {
    return /^[A-Za-z]{2}[A-Za-z0-9]{3}\d{7}$/.test(String(raw || "").trim());
}

function matchLrcRedIsrc(body, title, artist, album, durSec) {
    var j = JSON.parse(body);
    var hits = j && j.hits;
    if (!Array.isArray(hits) || hits.length === 0) return "";
    var best = "", bestScore = -1;
    for (var i = 0; i < hits.length && i < 30; ++i) {
        var r = hits[i];
        if (!r || !isValidIsrc(r.isrc)) continue;
        var sc = Matcher.scoreCandidate(title, artist, album, durSec, r.title, r.artist, r.album, r.duration, 6.0);
        if (sc > bestScore) { bestScore = sc; best = String(r.isrc).trim().toUpperCase(); }
    }
    return best;
}

function cancelTicket(ticket) {
    var list = _activeXhrs[ticket];
    if (!list) return;
    for (var i = 0; i < list.length; ++i) {
        try { list[i].abort(); } catch (e) {}
    }
    delete _activeXhrs[ticket];
}

function _get(ticket, url, timeoutMs, cb, headers) {
    if (!isAllowedHttps(url)) { cb(false, 0, ""); return; }
    var xhr = new XMLHttpRequest();
    xhr.open("GET", url, true);
    xhr.timeout = timeoutMs || 6500;
    if (headers && typeof headers === "object") {
        for (var hk in headers) {
            if (headers.hasOwnProperty(hk) && headers[hk]) {
                try { xhr.setRequestHeader(hk, String(headers[hk])); } catch (e) {}
            }
        }
    }
    if (!_activeXhrs[ticket]) _activeXhrs[ticket] = [];
    _activeXhrs[ticket].push(xhr);
    var done = false;
    function finish(ok, status, body) {
        if (done) return;
        done = true;
        cb(ok, status, body);
    }
    xhr.onreadystatechange = function() {
        if (xhr.readyState === XMLHttpRequest.DONE) {
            var body = xhr.responseText || "";
            if (body.length > 512 * 1024) finish(false, xhr.status, "");
            else finish(xhr.status === 200, xhr.status, body);
        }
    };
    xhr.ontimeout = function() { finish(false, 0, ""); };
    xhr.onerror = function() { finish(false, 0, ""); };
    try { xhr.send(); } catch (e) { finish(false, 0, ""); }
}

function _b64DecodeUtf8(str) {
    var b64 = String(str || "").replace(/\s+/g, "");
    var chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/=";
    var out = [], i = 0;
    while (i < b64.length) {
        var e1 = chars.indexOf(b64[i++]), e2 = chars.indexOf(b64[i++]);
        var e3 = chars.indexOf(b64[i++]), e4 = chars.indexOf(b64[i++]);
        var n = (e1 << 18) | (e2 << 12) | ((e3 & 63) << 6) | (e4 & 63);
        out.push((n >> 16) & 255);
        if (e3 !== 64 && e3 >= 0) out.push((n >> 8) & 255);
        if (e4 !== 64 && e4 >= 0) out.push(n & 255);
    }
    var bytes = "";
    for (var j = 0; j < out.length; ++j) bytes += "%" + ("0" + out[j].toString(16)).slice(-2);
    try { return decodeURIComponent(bytes); } catch (e) { return ""; }
}

function lookup(ticket, meta, enabledCsv, onPartial, onFinished, options) {
    cancelTicket(ticket);
    var title = String(meta.title || "").trim();
    var artist = String(meta.artist || "").trim();
    var album = String(meta.album || "").trim();
    var dur = Math.max(0, Math.round(Number(meta.durationSec || 0)));
    var opts = options || {};
    var lrcRedContact = String(opts.lrcRedContact || "").trim();
    if (!title || !artist) { onFinished(ticket, null, false); return; }

    var enabled = {};
    var parts = String(enabledCsv || "lrcred,betterlyrics,qq,kugou,lrclib,lyricsovh").split(",");
    for (var i = 0; i < parts.length; ++i) enabled[parts[i].trim().toLowerCase()] = true;

    var best = null;
    var outstanding = 0;
    var phase2Started = false;
    var finished = false;
    var hadTransient = false;

    function consider(doc) {
        if (finished || !doc || !doc.lines || doc.lines.length === 0) return;
        if (!best || doc.quality > best.quality) {
            best = doc;
            if (best.quality >= 3) {
                finished = true;
                cancelTicket(ticket);
                onFinished(ticket, best, false);
            } else if (onPartial) {
                onPartial(ticket, best);
            }
        }
    }

    function doneOne(ok, status) {
        if (finished) return;
        if (!ok && status !== 404) hadTransient = true;
        outstanding = Math.max(0, outstanding - 1);
        if (outstanding === 0) {
            if (!phase2Started) { startPhase2(); return; }
            finished = true;
            delete _activeXhrs[ticket];
            onFinished(ticket, best, !best && hadTransient);
        }
    }

    var et = encodeURIComponent(title), ea = encodeURIComponent(artist), eb = encodeURIComponent(album);
    var ct = Matcher.cleanTitle(title), pa = Matcher.primaryArtist(artist);
    var rt = encodeURIComponent(ct), ra = encodeURIComponent(pa);

    function startPhase1() {
        var jobs = [];
        // Opt-in LRC.RED word-by-word TTML (identifying User-Agent scoped STRICTLY to lrc.red)
        if (enabled.lrcred && isValidContact(lrcRedContact)) {
            var redHeaders = {
                "User-Agent": "LyricGlass/0.1.0 (https://github.com/SurajHelloWorld/LyricGlass; " + lrcRedContact + ")"
            };
            jobs.push({
                run: function() {
                    var q = encodeURIComponent((ct || title) + " " + (pa || artist));
                    _get(ticket, "https://lrc.red/search.json?q=" + q, 6500, function(ok, st, body) {
                        if (!ok) { doneOne(false, st); return; }
                        var isrc = "";
                        try { isrc = matchLrcRedIsrc(body, title, artist, album, dur); } catch (e) {}
                        if (!isrc) { doneOne(true, st); return; }
                        _get(ticket, "https://lrc.red/s/" + encodeURIComponent(isrc) + ".ttml", 6500, function(ok2, st2, body2) {
                            if (ok2) {
                                try { consider(Parsers.parseTtml(body2, dur, false, "LRC.RED")); } catch (e) {}
                            }
                            doneOne(ok2, st2);
                        }, redHeaders);
                    }, redHeaders);
                }
            });
        }
        if (enabled.betterlyrics) {
            jobs.push({ url: "https://api.betterlyrics.org/getLyrics?s=" + et + "&a=" + ea + "&al=" + eb + "&d=" + dur,
                        parse: function(b) { var j = JSON.parse(b); return (!j.score || j.score >= 0.80) ? Parsers.parseTtml(j.ttml, dur, true, "Better Lyrics") : null; }});
            if (ct && pa && (ct !== title || pa !== artist)) {
                jobs.push({ url: "https://api.betterlyrics.org/getLyrics?s=" + rt + "&a=" + ra + "&al=&d=" + dur,
                            parse: function(b) { var j = JSON.parse(b); return (!j.score || j.score >= 0.80) ? Parsers.parseTtml(j.ttml, dur, true, "Better Lyrics") : null; }});
            }
        }
        if (enabled.qq) {
            jobs.push({ url: "https://api.betterlyrics.org/qq/getLyrics?s=" + et + "&a=" + ea + "&al=" + eb + "&d=" + dur,
                        parse: function(b) { var j = JSON.parse(b); return (!j.score || j.score >= 0.80) ? Parsers.parseQrc(j.lyrics, dur, "QQ Music") : null; }});
            if (ct && pa && (ct !== title || pa !== artist)) {
                jobs.push({ url: "https://api.betterlyrics.org/qq/getLyrics?s=" + rt + "&a=" + ra + "&al=&d=" + dur,
                            parse: function(b) { var j = JSON.parse(b); return (!j.score || j.score >= 0.80) ? Parsers.parseQrc(j.lyrics, dur, "QQ Music") : null; }});
            }
        }
        if (jobs.length === 0) { startPhase2(); return; }
        outstanding = jobs.length;
        jobs.forEach(function(job) {
            if (typeof job.run === "function") {
                job.run();
            } else {
                _get(ticket, job.url, 6500, function(ok, status, body) {
                    if (ok) { try { consider(job.parse(body)); } catch (e) {} }
                    doneOne(ok, status);
                });
            }
        });
    }

    function selectBestLrclib(body) {
        var arr = JSON.parse(body), bestRow = null, bestSc = -1;
        if (!Array.isArray(arr)) return null;
        for (var i = 0; i < arr.length && i < 35; ++i) {
            var r = arr[i];
            var sc = Matcher.scoreCandidate(title, artist, album, dur, r.trackName, r.artistName, r.albumName, r.duration, 4.5);
            if (sc < 0) continue;
            if (r.syncedLyrics) sc += 1000;
            if (sc > bestSc) { bestSc = sc; bestRow = r; }
        }
        if (!bestRow) return null;
        return bestRow.syncedLyrics
            ? Parsers.parseLrc(bestRow.syncedLyrics, "LRCLIB")
            : Parsers.parsePlain(bestRow.plainLyrics, "LRCLIB");
    }

    function matchKugouCandidate(body) {
        var j = JSON.parse(body);
        var list = j && j.candidates;
        if (!Array.isArray(list) || list.length === 0) return null;
        var bestC = null, bestSc = -1;
        for (var i = 0; i < list.length && i < 20; ++i) {
            var c = list[i];
            var cDur = Number(c.duration || 0) / 1000.0;
            var sc = Matcher.scoreCandidate(title, artist, album, dur, c.song, c.singer, "", cDur, 4.5);
            if (sc > bestSc) { bestSc = sc; bestC = c; }
        }
        if (!bestC || !bestC.id || !bestC.accesskey) return null;
        return "id=" + encodeURIComponent(String(bestC.id)) + "&accesskey=" + encodeURIComponent(String(bestC.accesskey));
    }

    function startPhase2() {
        phase2Started = true;
        var jobs = [];
        if (enabled.kugou) {
            jobs.push(function() {
                _get(ticket, "https://api.betterlyrics.org/kugou/getLyrics?s=" + et + "&a=" + ea + "&al=" + eb + "&d=" + dur, 6500, function(ok, st, body) {
                    if (ok) { try { var d = Parsers.parseLrc(JSON.parse(body).lyrics, "KuGou"); if (d && d.quality >= 2) consider(d); } catch (e) {} }
                    doneOne(ok, st);
                });
            });
            // Direct KuGou public search + UTF-8 base64 LRC download fallback (matches Gapless-Enhanced)
            jobs.push(function() {
                var kw = encodeURIComponent((pa || artist) + " " + (ct || title));
                _get(ticket, "https://lyrics.kugou.com/search?ver=1&man=yes&client=pc&keyword=" + kw + "&duration=" + (dur * 1000), 6500, function(ok, st, body) {
                    if (!ok) { doneOne(false, st); return; }
                    var args = null;
                    try { args = matchKugouCandidate(body); } catch (e) {}
                    if (!args) { doneOne(true, st); return; }
                    _get(ticket, "https://lyrics.kugou.com/download?ver=1&client=pc&" + args + "&fmt=lrc&charset=utf8", 6500, function(ok2, st2, body2) {
                        if (ok2) {
                            try {
                                var dl = JSON.parse(body2);
                                if (dl && dl.content) {
                                    var lrc = _b64DecodeUtf8(dl.content);
                                    var d = Parsers.parseLrc(lrc, "KuGou");
                                    if (d && d.quality >= 2) consider(d);
                                }
                            } catch (e) {}
                        }
                        doneOne(ok2, st2);
                    });
                });
            });
        }
        if (enabled.lrclib) {
            if (dur > 0) {
                jobs.push(function() {
                    _get(ticket, "https://lrclib.net/api/get?track_name=" + et + "&artist_name=" + ea + "&album_name=" + eb + "&duration=" + dur, 6500, function(ok, st, body) {
                        if (ok) { try { var j = JSON.parse(body); consider(j.syncedLyrics ? Parsers.parseLrc(j.syncedLyrics, "LRCLIB") : Parsers.parsePlain(j.plainLyrics, "LRCLIB")); } catch (e) {} }
                        doneOne(ok, st);
                    });
                });
            }
            jobs.push(function() {
                _get(ticket, "https://lrclib.net/api/search?track_name=" + rt + "&artist_name=" + ra, 6500, function(ok, st, body) {
                    if (ok) { try { consider(selectBestLrclib(body)); } catch (e) {} }
                    doneOne(ok, st);
                });
            });
            // Free-text recovery search (crucial for Hindi/Urdu/Punjabi & Bollywood indexing differences)
            jobs.push(function() {
                _get(ticket, "https://lrclib.net/api/search?q=" + rt + "%20" + ra, 6500, function(ok, st, body) {
                    if (ok) { try { consider(selectBestLrclib(body)); } catch (e) {} }
                    doneOne(ok, st);
                });
            });
        }
        if (enabled.lyricsovh && ct && pa) {
            jobs.push(function() {
                _get(ticket, "https://api.lyrics.ovh/v1/" + ra + "/" + rt, 6500, function(ok, st, body) {
                    if (ok) { try { consider(Parsers.parsePlain(JSON.parse(body).lyrics, "lyrics.ovh")); } catch (e) {} }
                    doneOne(ok, st);
                });
            });
        }
        if (jobs.length === 0) { finished = true; onFinished(ticket, best, false); return; }
        outstanding = jobs.length;
        for (var i = 0; i < jobs.length; ++i) jobs[i]();
    }

    startPhase1();
}

if (typeof module !== "undefined") {
    module.exports = { isAllowedHttps, isValidContact, isValidIsrc, matchLrcRedIsrc, _b64DecodeUtf8 };
}
