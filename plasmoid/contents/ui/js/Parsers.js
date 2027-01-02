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

function _isSkippedSpanRole(attrs) {
    var role = getAttr(attrs, "role").toLowerCase();
    return role.indexOf("translation") >= 0 || role.indexOf("roman") >= 0 || role.indexOf("x-bg") >= 0;
}

function parseTtml(xml, durationSec, preferWordStart, provider) {
    if (!xml || xml.length > MAX_BYTES || /<!DOCTYPE|<!ENTITY/i.test(xml)) return null;
    var limitMs = durationSec > 0 ? (durationSec + 10) * 1000 : 86410000;
    var pRe = /<(?:tt:)?p\b([^>]*)>([\s\S]*?)<\/(?:tt:)?p>/gi;
    var tagRe = /<(\/?)(?:tt:)?span\b([^>]*?)(\/?)>/gi;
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
        var hasTimedSpan = false;
        var cursor = 0;
        var skipDepth = 0;
        var stack = []; // active non-skipped span entries: { beginMs, endMs, startChar, textAccum }
        tagRe.lastIndex = 0;
        var tm;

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

        function emitTextSegment(rawHtml) {
            if (skipDepth > 0) return;
            var txt = unescapeXml(rawHtml.replace(/<br\s*\/?>/gi, " ").replace(/<[^>]+>/g, ""));
            if (!txt) return;
            var range = appendNormalized(txt);
            for (var si = 0; si < stack.length; ++si) {
                stack[si].hasText = true;
                stack[si].endChar = range.end;
                if (txt.trim().length > 0) stack[si].hasNonWs = true;
            }
        }

        while ((tm = tagRe.exec(pBody)) !== null) {
            if (tm.index > cursor) emitTextSegment(pBody.substring(cursor, tm.index));
            cursor = tm.index + tm[0].length;

            var isClose = tm[1] === "/";
            var sAttrs = tm[2] || "";
            var isSelfClose = tm[3] === "/";

            if (isClose) {
                if (skipDepth > 0) {
                    skipDepth -= 1;
                } else if (stack.length > 0) {
                    var closed = stack.pop();
                    if (closed.beginMs >= 0 && closed.beginMs <= limitMs && closed.hasNonWs && closed.endChar > closed.startChar) {
                        hasTimedSpan = true;
                        words.push({
                            beginMs: closed.beginMs,
                            endMs: closed.endMs > closed.beginMs ? closed.endMs : -1,
                            startChar: closed.startChar,
                            endChar: closed.endChar
                        });
                    }
                }
            } else if (!isSelfClose) {
                if (skipDepth > 0 || _isSkippedSpanRole(sAttrs)) {
                    skipDepth += 1;
                } else {
                    var b = parseTtmlTimeMs(getAttr(sAttrs, "begin"));
                    var e = parseTtmlTimeMs(getAttr(sAttrs, "end"));
                    var d = parseTtmlTimeMs(getAttr(sAttrs, "dur"));
                    if (e < 0 && b >= 0 && d > 0) e = b + d;
                    stack.push({ beginMs: b, endMs: e, startChar: built.length, endChar: built.length, hasNonWs: false });
                }
            }
        }
        if (cursor < pBody.length) emitTextSegment(pBody.substring(cursor));

        var lineText = built.replace(/^\s+/, "").replace(/\s+$/, "");
        var leadTrim = built.length - built.replace(/^\s+/, "").length;
        if (!lineText) continue;

        if (leadTrim > 0) {
            for (var li = 0; li < words.length; ++li) {
                words[li].startChar = Math.max(0, words[li].startChar - leadTrim);
                words[li].endChar = Math.max(words[li].startChar, words[li].endChar - leadTrim);
            }
        }

        // Preserve chronological order if nested timed spans closed inner-first
        words.sort(function(a, b) { return a.beginMs !== b.beginMs ? a.beginMs - b.beginMs : a.startChar - b.startChar; });

        var firstWordBegin = limitMs + 1;
        for (var wi = 0; wi < words.length; ++wi) {
            if (words[wi].beginMs >= 0 && words[wi].beginMs < firstWordBegin) firstWordBegin = words[wi].beginMs;
        }

        var lineStart = pBegin;
        if ((lineStart < 0 || preferWordStart) && firstWordBegin <= limitMs) {
            lineStart = firstWordBegin;
        }
        if (lineStart < 0 || lineStart > limitMs) continue;

        var wordFloor = firstWordBegin <= limitMs ? Math.min(lineStart, firstWordBegin) : lineStart;
        var validWords = [];
        for (var i = 0; i < words.length; ++i) {
            var w = words[i];
            var end = w.endMs > w.beginMs ? w.endMs : (i + 1 < words.length ? words[i + 1].beginMs : (pEnd > w.beginMs ? pEnd : w.beginMs + 500));
            var sCh = Math.max(0, Math.min(lineText.length, w.startChar));
            var eCh = Math.max(sCh, Math.min(lineText.length, w.endChar));
            if (w.beginMs >= wordFloor && end > w.beginMs && end <= limitMs && eCh > sCh) {
                validWords.push({ beginMs: w.beginMs, endMs: end, startChar: sCh, endChar: eCh, text: lineText.substring(sCh, eCh) });
            }
        }
        if (validWords.length > 0 && validWords[0].beginMs < lineStart) {
            lineStart = validWords[0].beginMs;
        }
        lines.push({ startMs: lineStart, endMs: pEnd > lineStart ? pEnd : -1, text: lineText, isRtl: detectRtl(lineText), script: detectScript(lineText), words: hasTimedSpan ? validWords : [] });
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

function parseYrc(text, durationSec, provider) {
    if (!text || text.length > MAX_BYTES) return null;
    var limitMs = durationSec > 0 ? (durationSec + 3) * 1000 : 86403000;
    var lineRe = /^\[(\d{1,9}),(\d{1,9})\]/;
    var wordRe = /\((\d{1,9}),(\d{1,9}),\d{1,9}\)/g;
    var rows = String(text).split("\n");
    var lines = [];
    for (var i = 0; i < rows.length && lines.length < MAX_LINES; ++i) {
        var raw = rows[i].replace(/\r$/, "");
        var lm = raw.match(lineRe);
        if (!lm) continue;
        var st = parseInt(lm[1], 10);
        var dur = parseInt(lm[2], 10);
        if (!(st >= 0 && st <= limitMs && dur > 0 && dur <= limitMs - st)) continue;
        var body = raw.substring(lm[0].length);
        wordRe.lastIndex = 0;
        var matches = [];
        var wm;
        while ((wm = wordRe.exec(body)) !== null && matches.length < 256) {
            matches.push({ idx: wm.index, end: wm.index + wm[0].length, begin: parseInt(wm[1], 10), len: parseInt(wm[2], 10) });
        }
        if (matches.length === 0 || matches[0].idx !== 0) continue;

        var lineText = "";
        var words = [];
        var prev = st;
        var ok = true;
        for (var j = 0; j < matches.length; ++j) {
            var cur = matches[j];
            var segEnd = (j + 1 < matches.length) ? matches[j + 1].idx : body.length;
            if (cur.begin < prev || cur.begin > st + dur + 50 || cur.len <= 0 || cur.len > limitMs - cur.begin || segEnd <= cur.end) {
                ok = false;
                break;
            }
            var part = normalizeNfc(body.substring(cur.end, segEnd));
            var sc = lineText.length;
            lineText += part;
            words.push({ beginMs: cur.begin, endMs: cur.begin + cur.len, startChar: sc, endChar: lineText.length, text: part });
            prev = cur.begin;
        }
        if (ok && words.length > 0 && lineText.trim().length > 0) {
            lines.push({ startMs: st, endMs: st + dur, text: lineText, isRtl: detectRtl(lineText), script: detectScript(lineText), words: words });
        }
    }
    if (lines.length < 2) return null;
    lines.sort(function(a, b) { return a.startMs - b.startMs; });
    return { quality: 3, format: "yrc", provider: provider || "NetEase", lines: lines };
}

function parseNetEaseJson(jsonStr, durationSec, provider) {
    if (!jsonStr || jsonStr.length > MAX_BYTES) return null;
    var j = null;
    try { j = JSON.parse(jsonStr); } catch (e) { return null; }
    if (!j || typeof j !== "object") return null;
    var prov = provider || "NetEase";
    var yrc = j.yrc && j.yrc.lyric ? String(j.yrc.lyric) : "";
    if (yrc) {
        var dy = parseYrc(yrc, durationSec, prov);
        if (dy) return dy;
    }
    var klyric = j.klyric && j.klyric.lyric ? String(j.klyric.lyric) : "";
    if (klyric) {
        var dk = parseYrc(klyric, durationSec, prov);
        if (dk) return dk;
    }
    var lrc = j.lrc && j.lrc.lyric ? String(j.lrc.lyric) : "";
    if (lrc) {
        var dl = parseLrc(lrc, prov);
        if (dl) return dl;
    }
    return null;
}

if (typeof module !== "undefined") {
    module.exports = { detectRtl, detectScript, parseTtml, parseQrc, parseYrc, parseNetEaseJson, parseLrc, parsePlain };
}
