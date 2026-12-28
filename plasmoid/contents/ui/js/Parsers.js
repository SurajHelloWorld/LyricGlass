.pragma library
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
// Safe TTML, QRC, enhanced LRC, standard LRC, KuGou base64 & plain parsers
// (pure QML/JS port from Gapless-Enhanced & LyricGlass C++ parsers).

var MAX_BYTES = 512 * 1024;
var MAX_LINES = 5000;

function detectRtl(text) {
    var rtl = 0, ltr = 0;
    for (var i = 0; i < text.length; ++i) {
        var c = text.charCodeAt(i);
        if ((c >= 0x0590 && c <= 0x08FF) || (c >= 0xFB1D && c <= 0xFEFC)) ++rtl;
        else if ((c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A)) ++ltr;
    }
    return rtl > 0 && rtl >= ltr;
}

function detectScript(text) {
    var s = String(text || "");
    var dev = 0, gur = 0, rtl = 0, indic = 0, lat = 0;
    for (var i = 0; i < s.length; ++i) {
        var c = s.charCodeAt(i);
        if ((c >= 0x0600 && c <= 0x06FF) || (c >= 0x0750 && c <= 0x077F) || (c >= 0x0870 && c <= 0x08FF) || (c >= 0xFB50 && c <= 0xFEFC) || (c >= 0x0590 && c <= 0x05FF)) ++rtl;
        else if (c >= 0x0900 && c <= 0x097F) ++dev;
        else if (c >= 0x0A00 && c <= 0x0A7F) ++gur;
        else if ((c >= 0x0980 && c <= 0x09FF) || (c >= 0x0A80 && c <= 0x0DFF)) ++indic;
        else if ((c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A)) ++lat;
    }
    var m = Math.max(rtl, dev, gur, indic);
    if (m === 0 || (lat > m * 2)) return "latin";
    if (rtl === m) return "urdu";
    if (dev === m) return "devanagari";
    if (gur === m) return "gurmukhi";
    return "indic";
}

function unescapeXml(s) {
    return String(s || "")
        .replace(/&lt;/g, "<").replace(/&gt;/g, ">")
        .replace(/&quot;/g, '"').replace(/&apos;/g, "'")
        .replace(/&#(\d+);/g, function(_, n) { return String.fromCharCode(parseInt(n, 10)); })
        .replace(/&#x([0-9a-fA-F]+);/g, function(_, n) { return String.fromCharCode(parseInt(n, 16)); })
        .replace(/&amp;/g, "&");
}

function parseTtmlTimeMs(raw) {
    var s = String(raw || "").trim();
    if (!s) return -1;
    if (s.indexOf(":") < 0) {
        if (s.endsWith("ms")) {
            var ms = parseFloat(s.slice(0, -2));
            return (ms >= 0 && ms <= 86400000) ? Math.round(ms) : -1;
        }
        var sec = parseFloat(s.endsWith("s") ? s.slice(0, -1) : s);
        return (sec >= 0 && sec <= 86400) ? Math.round(sec * 1000) : -1;
    }
    var parts = s.split(":");
    if (parts.length < 2 || parts.length > 3) return -1;
    var total = 0;
    for (var i = 0; i < parts.length; ++i) {
        var v = parseFloat(parts[i]);
        if (!(v >= 0 && v <= 86400) || (i > 0 && v >= 60)) return -1;
        total = total * 60 + v;
    }
    return total <= 86400 ? Math.round(total * 1000) : -1;
}

function getAttr(attrStr, name) {
    var re = new RegExp("(?:^|\\s)(?:[\\w-]+:)?" + name + "\\s*=\\s*([\"'])(.*?)\\1", "i");
    var m = attrStr.match(re);
    return m ? m[2] : "";
}

function normalizeNfc(s) {
    var str = String(s || "").replace(/\r/g, "").replace(/\u00A0/g, " ");
    if (typeof str.normalize === "function") {
        try { return str.normalize("NFC"); } catch (e) {}
    }
    return str;
}

function parseTtml(xml, durationSec, preferWordStart, provider) {
    if (!xml || xml.length > MAX_BYTES || /<!DOCTYPE|<!ENTITY/i.test(xml)) return null;
    var limitMs = durationSec > 0 ? (durationSec + 10) * 1000 : 86410000;
    var pRe = /<(?:tt:)?p\b([^>]*)>([\s\S]*?)<\/(?:tt:)?p>/gi;
    var spanRe = /<(?:tt:)?span\b([^>]*)>([\s\S]*?)<\/(?:tt:)?span>/gi;
    var lines = [];
    var pm;
    while ((pm = pRe.exec(xml)) !== null && lines.length < MAX_LINES) {
        var pAttrs = pm[1];
        var pBody = pm[2];
        var pBegin = parseTtmlTimeMs(getAttr(pAttrs, "begin"));
        var pEnd = parseTtmlTimeMs(getAttr(pAttrs, "end"));
        var pDur = parseTtmlTimeMs(getAttr(pAttrs, "dur"));
        if (pEnd < 0 && pBegin >= 0 && pDur > 0) pEnd = pBegin + pDur;

        var words = [];
        var built = "";
        var sm;
        spanRe.lastIndex = 0;
        var hasTimedSpan = false;
        var lastEnd = 0;

        function appendNormalized(rawPiece) {
            var piece = normalizeNfc(rawPiece);
            var startPos = built.length;
            for (var ci = 0; ci < piece.length; ++ci) {
                var ch = piece[ci];
                if (ch === " " || ch === "\t" || ch === "\n") {
                    if (built.length > 0 && built[built.length - 1] !== " ") {
                        built += " ";
                    }
                } else {
                    built += ch;
                }
            }
            return { start: startPos, end: built.length };
        }

        while ((sm = spanRe.exec(pBody)) !== null) {
            // Preserve whitespace or plain text sitting BETWEEN </span> and <span>!
            if (sm.index > lastEnd) {
                var between = unescapeXml(pBody.substring(lastEnd, sm.index).replace(/<br\s*\/?>/gi, " ").replace(/<[^>]+>/g, ""));
                if (between) appendNormalized(between);
            }
            lastEnd = sm.index + sm[0].length;

            var sAttrs = sm[1];
            var role = getAttr(sAttrs, "role").toLowerCase();
            if (role.indexOf("translation") >= 0 || role.indexOf("roman") >= 0 || role.indexOf("x-bg") >= 0) continue;

            var txt = unescapeXml(sm[2].replace(/<br\s*\/?>/gi, " ").replace(/<[^>]+>/g, ""));
            var b = parseTtmlTimeMs(getAttr(sAttrs, "begin"));
            var e = parseTtmlTimeMs(getAttr(sAttrs, "end"));
            var d = parseTtmlTimeMs(getAttr(sAttrs, "dur"));
            if (e < 0 && b >= 0 && d > 0) e = b + d;

            var range = appendNormalized(txt);
            if (b >= 0 && b <= limitMs && txt.trim().length > 0 && range.end > range.start) {
                hasTimedSpan = true;
                words.push({ beginMs: b, endMs: e > b ? e : -1, startChar: range.start, endChar: range.end });
            }
        }
        if (lastEnd < pBody.length) {
            var after = unescapeXml(pBody.substring(lastEnd).replace(/<br\s*\/?>/gi, " ").replace(/<[^>]+>/g, ""));
            if (after) appendNormalized(after);
        }

        var rawLine = hasTimedSpan ? built : normalizeNfc(unescapeXml(pBody.replace(/<br\s*\/?>/gi, " ").replace(/<[^>]+>/g, ""))).replace(/\s+/g, " ");
        var lineText = rawLine.replace(/\s+$/, "");
        if (!lineText) continue;

        var lineStart = pBegin;
        if ((lineStart < 0 || preferWordStart) && words.length > 0) {
            var first = limitMs + 1;
            for (var wi = 0; wi < words.length; ++wi) {
                if (words[wi].beginMs >= 0 && words[wi].beginMs < first) first = words[wi].beginMs;
            }
            if (first <= limitMs) lineStart = first;
        }
        if (lineStart < 0 || lineStart > limitMs) continue;

        var validWords = [];
        for (var i = 0; i < words.length; ++i) {
            var w = words[i];
            var end = w.endMs > w.beginMs ? w.endMs : (i + 1 < words.length ? words[i + 1].beginMs : (pEnd > w.beginMs ? pEnd : w.beginMs + 500));
            var sCh = Math.max(0, Math.min(lineText.length, w.startChar));
            var eCh = Math.max(sCh, Math.min(lineText.length, w.endChar));
            if (w.beginMs >= lineStart && end > w.beginMs && end <= limitMs && eCh > sCh) {
                validWords.push({ beginMs: w.beginMs, endMs: end, startChar: sCh, endChar: eCh, text: lineText.substring(sCh, eCh) });
            }
        }
        lines.push({ startMs: lineStart, endMs: pEnd > lineStart ? pEnd : -1, text: lineText, isRtl: detectRtl(lineText), script: detectScript(lineText), words: validWords });
    }
    if (lines.length === 0) return null;
    lines.sort(function(a, b) { return a.startMs - b.startMs; });
    var anyWord = lines.some(function(l) { return l.words.length > 0; });
    return { quality: anyWord ? 3 : 2, format: "ttml", provider: provider || "Better Lyrics", lines: lines };
}

function parseQrc(xml, durationSec, provider) {
    if (!xml || xml.length > MAX_BYTES || /<!DOCTYPE|<!ENTITY/i.test(xml)) return null;
    var m = xml.match(/LyricContent\s*=\s*(["'])([\s\S]*?)\1/i);
    if (!m) return null;
    var limitMs = durationSec > 0 ? (durationSec + 3) * 1000 : 86403000;
    var body = unescapeXml(m[2]).replace(/[ \t]*(?=\[\d+,\d+\])/g, "\n");
    var rows = body.split("\n");
    var lines = [];
    for (var i = 0; i < rows.length && lines.length < MAX_LINES; ++i) {
        var hm = rows[i].match(/^\[(\d+),(\d+)\]/);
        if (!hm) continue;
        var st = parseInt(hm[1], 10), len = parseInt(hm[2], 10);
        if (st < 0 || st > limitMs || len <= 0 || len > limitMs - st) continue;
        var rest = rows[i].substring(hm[0].length);
        var wRe = /([^()]*?)\((\d+),(\d+)\)/g, wm, text = "", words = [];
        while ((wm = wRe.exec(rest)) !== null) {
            var wt = wm[1], wb = parseInt(wm[2], 10), wl = parseInt(wm[3], 10);
            if (!wt || wb < st || wb > st + len + 50 || wl <= 0 || wl > limitMs - wb) continue;
            var sc = text.length; text += wt;
            words.push({ beginMs: wb, endMs: wb + wl, startChar: sc, endChar: text.length, text: wt });
        }
        if (words.length > 0) lines.push({ startMs: st, endMs: st + len, text: text, isRtl: detectRtl(text), script: detectScript(text), words: words });
    }
    return lines.length > 0 ? { quality: 3, format: "qrc", provider: provider || "QQ Music", lines: lines } : null;
}

function lrcTimeMs(min, sec, frac) {
    var ms = frac ? parseInt(frac, 10) : 0;
    if (frac && frac.length === 1) ms *= 100;
    else if (frac && frac.length === 2) ms *= 10;
    return (parseInt(min, 10) * 60 + parseInt(sec, 10)) * 1000 + ms;
}

function parseLrc(text, provider) {
    if (!text || text.length > MAX_BYTES) return null;
    var rows = text.split("\n"), lines = [], plain = [], offset = 0, hasEnh = false;
    var tagRe = /^\[(\d{1,4}):([0-5]?\d)(?:[.:](\d{1,3}))?\]/;
    var offRe = /^\[offset:([+-]?\d+)\]$/i;
    var wordRe = /<(\d{1,4}):([0-5]?\d)(?:[.:](\d{1,3}))?>/g;

    for (var i = 0; i < rows.length && lines.length < MAX_LINES; ++i) {
        var line = rows[i].trim().replace(/^\uFEFF/, "");
        var om = line.match(offRe);
        if (om) { offset = Math.max(-600000, Math.min(600000, parseInt(om[1], 10))); continue; }
        var times = [], tm;
        while ((tm = line.match(tagRe)) !== null) {
            times.push(lrcTimeMs(tm[1], tm[2], tm[3]));
            line = line.substring(tm[0].length);
        }
        if (times.length > 0) {
            var body = line.trim();
            for (var ti = 0; ti < times.length; ++ti) {
                var st = times[ti];
                wordRe.lastIndex = 0;
                var marks = [], mm;
                while ((mm = wordRe.exec(body)) !== null) {
                    marks.push({ idx: mm.index, len: mm[0].length, ms: lrcTimeMs(mm[1], mm[2], mm[3]) });
                }
                if (marks.length > 0) {
                    hasEnh = true;
                    var out = "", words = [], cursor = 0, prevMs = -1;
                    for (var mi = 0; mi < marks.length; ++mi) {
                        var seg = body.substring(cursor, marks[mi].idx);
                        var sc = out.length; out += seg;
                        if (prevMs >= st && marks[mi].ms > prevMs && seg.trim()) {
                            words.push({ beginMs: prevMs, endMs: marks[mi].ms, startChar: sc, endChar: out.length, text: seg });
                        }
                        prevMs = marks[mi].ms; cursor = marks[mi].idx + marks[mi].len;
                    }
                    var tail = body.substring(cursor);
                    if (tail) {
                        var tsc = out.length; out += tail;
                        if (prevMs >= st && tail.trim()) words.push({ beginMs: prevMs, endMs: prevMs + 600, startChar: tsc, endChar: out.length, text: tail });
                    }
                    var lead = out.length - out.replace(/^\s+/, "").length;
                    var trimmedOut = out.trim();
                    for (var wi = 0; wi < words.length; ++wi) {
                        words[wi].startChar = Math.max(0, words[wi].startChar - lead);
                        words[wi].endChar = Math.min(trimmedOut.length, Math.max(words[wi].startChar, words[wi].endChar - lead));
                    }
                    lines.push({ startMs: st, endMs: -1, text: trimmedOut, isRtl: detectRtl(trimmedOut), script: detectScript(trimmedOut), words: words });
                } else {
                    lines.push({ startMs: st, endMs: -1, text: body, isRtl: detectRtl(body), script: detectScript(body), words: [] });
                }
            }
        } else if (line && !(line[0] === "[" && line[line.length - 1] === "]") && plain.length < MAX_LINES) {
            plain.push(line);
        }
    }

    if (lines.length > 0) {
        for (var j = 0; j < lines.length; ++j) {
            lines[j].startMs = Math.max(0, lines[j].startMs + offset);
            for (var k = 0; k < lines[j].words.length; ++k) {
                lines[j].words[k].beginMs = Math.max(0, lines[j].words[k].beginMs + offset);
                lines[j].words[k].endMs = Math.max(lines[j].words[k].beginMs + 1, lines[j].words[k].endMs + offset);
            }
        }
        lines.sort(function(a, b) { return a.startMs - b.startMs; });
        return { quality: hasEnh ? 3 : 2, format: hasEnh ? "elrc" : "lrc", provider: provider || "LRCLIB", lines: lines };
    }
    return plain.length > 0 ? parsePlain(plain.join("\n"), provider) : null;
}

function parsePlain(text, provider) {
    if (!text || text.length > MAX_BYTES) return null;
    var raw = text.split("\n"), lines = [];
    for (var i = 0; i < raw.length && lines.length < MAX_LINES; ++i) {
        var s = normalizeNfc(raw[i]).trim();
        if (s) lines.push({ startMs: -1, endMs: -1, text: s, isRtl: detectRtl(s), script: detectScript(s), words: [] });
    }
    return lines.length > 0 ? { quality: 1, format: "plain", provider: provider || "Plain", lines: lines } : null;
}

if (typeof module !== "undefined") {
    module.exports = { detectRtl, detectScript, parseTtml, parseQrc, parseLrc, parsePlain };
}
