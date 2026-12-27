// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
// Safe TTML/QRC/YRC/LRC/eLRC parsers adapted from Gapless-Enhanced (GPL-3.0).
#include "Parsers.h"

#include <QByteArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QXmlStreamReader>
#include <algorithm>

namespace lyricglass::parsers {

namespace {

bool hasUnsafeXmlDeclaration(const QString &xml) {
    return xml.contains(QStringLiteral("<!DOCTYPE"), Qt::CaseInsensitive)
        || xml.contains(QStringLiteral("<!ENTITY"), Qt::CaseInsensitive);
}

qint64 parseTtmlTimeMs(const QString &raw) {
    const QString s = raw.trimmed();
    if (s.isEmpty()) return -1;
    if (!s.contains(QLatin1Char(':'))) {
        if (s.endsWith(QStringLiteral("ms"))) {
            bool ok = false;
            const double v = s.left(s.size() - 2).toDouble(&ok);
            return (ok && v >= 0.0 && v <= 86400000.0) ? qint64(v + 0.5) : -1;
        }
        const QString num = s.endsWith(QLatin1Char('s')) ? s.left(s.size() - 1) : s;
        bool ok = false;
        const double v = num.toDouble(&ok);
        return (ok && v >= 0.0 && v <= 86400.0) ? qint64(v * 1000.0 + 0.5) : -1;
    }
    const QStringList parts = s.split(QLatin1Char(':'));
    if (parts.size() < 2 || parts.size() > 3) return -1;
    double total = 0.0;
    for (int i = 0; i < parts.size(); ++i) {
        bool ok = false;
        const double v = parts[i].toDouble(&ok);
        if (!ok || v < 0.0 || v > 86400.0 || (i > 0 && v >= 60.0)) return -1;
        total = total * 60.0 + v;
    }
    return total <= 86400.0 ? qint64(total * 1000.0 + 0.5) : -1;
}

void readTtmlBounds(const QXmlStreamAttributes &attrs, qint64 &beginMs, qint64 &endMs) {
    beginMs = -1;
    endMs = -1;
    qint64 durMs = -1;
    for (const auto &a : attrs) {
        const QString local = a.name().toString();
        const QString key = local.contains(QLatin1Char(':')) ? local.section(QLatin1Char(':'), -1) : local;
        if (key == QLatin1String("begin")) beginMs = parseTtmlTimeMs(a.value().toString());
        else if (key == QLatin1String("end")) endMs = parseTtmlTimeMs(a.value().toString());
        else if (key == QLatin1String("dur")) durMs = parseTtmlTimeMs(a.value().toString());
    }
    if (endMs < 0 && beginMs >= 0 && durMs > 0 && durMs <= 86400000 - beginMs) {
        endMs = beginMs + durMs;
    }
}

void finalizeLines(LyricsDocument &doc) {
    bool anyWord = false;
    bool anySynced = false;
    for (auto &line : doc.lines) {
        line.isRtl = detectRtl(line.text);
        if (line.startMs >= 0) anySynced = true;
        if (!line.words.isEmpty()) anyWord = true;
    }
    if (anySynced) {
        std::stable_sort(doc.lines.begin(), doc.lines.end(), [](const LyricLine &a, const LyricLine &b) {
            return a.startMs < b.startMs;
        });
    }
    if (anyWord) doc.quality = SyncQuality::WordSynced;
    else if (anySynced) doc.quality = SyncQuality::LineSynced;
    else if (!doc.lines.isEmpty()) doc.quality = SyncQuality::Plain;
    else doc.quality = SyncQuality::None;
}

qint64 parseLrcTimestamp(const QString &minStr, const QString &secStr, const QString &fracStr) {
    qint64 ms = 0;
    if (!fracStr.isEmpty()) {
        ms = fracStr.toLongLong();
        if (fracStr.size() == 1) ms *= 100;
        else if (fracStr.size() == 2) ms *= 10;
    }
    return (minStr.toLongLong() * 60 + secStr.toLongLong()) * 1000 + ms;
}

} // namespace

bool detectRtl(const QString &text) {
    int rtl = 0;
    int ltr = 0;
    for (const QChar ch : text) {
        const auto dir = ch.direction();
        if (dir == QChar::DirR || dir == QChar::DirAL || dir == QChar::DirRLE || dir == QChar::DirRLO) {
            ++rtl;
        } else if (dir == QChar::DirL) {
            ++ltr;
        }
    }
    return rtl > 0 && rtl >= ltr;
}

LyricsDocument parseTtml(const QString &xml, int durationSec, bool preferWordStart, const QString &provider, const QString &providerUrl) {
    LyricsDocument doc;
    if (xml.isEmpty() || xml.size() > kMaxLyricsBytes || hasUnsafeXmlDeclaration(xml)) return doc;
    const qint64 limitMs = durationSec > 0 ? (qint64(durationSec) + 3) * 1000 : 86403000;

    QXmlStreamReader reader(xml);
    reader.setNamespaceProcessing(false);
#if QT_VERSION >= QT_VERSION_CHECK(6, 4, 0)
    reader.setEntityExpansionLimit(0);
#endif

    struct SpanFrame {
        int depth = 0;
        qint64 beginMs = -1;
        qint64 endMs = -1;
        int startChar = 0;
        int childWordCount = 0;
        QString role;
    };

    int depth = 0;
    int bodyDepth = 0;
    int pDepth = 0;
    int skipDepth = 0;
    qint64 pBegin = -1;
    qint64 pEnd = -1;
    bool pIsBg = false;
    QString lineText;
    QString bgText;
    QList<SpanFrame> spans;
    QList<LyricWord> rawWords;

    auto emitParagraph = [&]() {
        if (rawWords.isEmpty() && pBegin < 0) return;
        std::stable_sort(rawWords.begin(), rawWords.end(), [](const LyricWord &a, const LyricWord &b) {
            return a.startChar < b.startChar;
        });
        qint64 lineStart = pBegin;
        if (lineStart < 0 && !rawWords.isEmpty()) {
            lineStart = rawWords.first().beginMs;
        }
        if (preferWordStart && !rawWords.isEmpty()) {
            qint64 first = limitMs + 1;
            for (const auto &w : rawWords) {
                if (w.beginMs >= 0 && w.beginMs <= limitMs && w.beginMs < first) first = w.beginMs;
            }
            if (first <= limitMs) lineStart = first;
        }
        if (lineStart < 0 || lineStart > limitMs || doc.lines.size() >= kMaxLines) return;

        // Clean whitespace around line while keeping accurate UTF-16 offsets for words.
        int leading = 0;
        while (leading < lineText.size() && lineText[leading].isSpace()) ++leading;
        int trailing = int(lineText.size());
        while (trailing > leading && lineText[trailing - 1].isSpace()) --trailing;
        QString cleaned = lineText.mid(leading, trailing - leading);
        for (QChar &ch : cleaned) {
            if (ch == '\n' || ch == '\r' || ch == '\t') ch = ' ';
        }
        if (cleaned.isEmpty()) return;

        LyricLine line;
        line.startMs = lineStart;
        line.endMs = (pEnd > lineStart && pEnd <= limitMs) ? pEnd : -1;
        line.text = cleaned;
        line.isBackground = pIsBg;

        for (int i = 0; i < rawWords.size(); ++i) {
            LyricWord w = rawWords[i];
            if (w.endMs <= w.beginMs) {
                if (i + 1 < rawWords.size()) w.endMs = rawWords[i + 1].beginMs;
                else w.endMs = pEnd;
            }
            const int adjStart = w.startChar - leading;
            const int adjEnd = w.endChar - leading;
            if (w.beginMs < lineStart || w.endMs <= w.beginMs || w.endMs > limitMs) continue;
            if (adjStart < 0 || adjEnd <= adjStart || adjEnd > cleaned.size()) continue;
            w.startChar = adjStart;
            w.endChar = adjEnd;
            w.text = cleaned.mid(adjStart, adjEnd - adjStart);
            if (!w.text.trimmed().isEmpty() && line.words.size() < kMaxWordsPerLine) {
                line.words.append(w);
            }
        }
        doc.lines.append(std::move(line));
    };

    while (!reader.atEnd()) {
        const auto token = reader.readNext();
        if (token == QXmlStreamReader::StartElement) {
            ++depth;
            if (depth > 256) return LyricsDocument{};
            const QString rawName = reader.name().toString();
            const QString local = rawName.contains(QLatin1Char(':')) ? rawName.section(QLatin1Char(':'), -1) : rawName;
            const auto attrs = reader.attributes();
            if (local == QLatin1String("body") && !bodyDepth) bodyDepth = depth;
            if (skipDepth) continue;

            QString role;
            for (const auto &a : attrs) {
                const QString n = a.name().toString();
                if (n == QLatin1String("role") || n.endsWith(QStringLiteral(":role"))) {
                    role = a.value().toString();
                    break;
                }
            }
            if (bodyDepth && (role.contains(QStringLiteral("translation")) || role.contains(QStringLiteral("roman")))) {
                skipDepth = depth;
                continue;
            }
            if (bodyDepth && role.contains(QStringLiteral("x-bg"))) {
                // Keep main lines clean from overlapping backing vocal duplicates in default layout.
                skipDepth = depth;
                continue;
            }
            if (bodyDepth && !pDepth && local == QLatin1String("p")) {
                pDepth = depth;
                pIsBg = false;
                lineText.clear();
                bgText.clear();
                spans.clear();
                rawWords.clear();
                readTtmlBounds(attrs, pBegin, pEnd);
            } else if (pDepth) {
                if (local == QLatin1String("span")) {
                    SpanFrame f;
                    f.depth = depth;
                    f.startChar = int(lineText.size());
                    f.childWordCount = int(rawWords.size());
                    f.role = role;
                    readTtmlBounds(attrs, f.beginMs, f.endMs);
                    if (spans.size() >= 128) return LyricsDocument{};
                    spans.append(f);
                } else if (local == QLatin1String("br")) {
                    lineText.append(QLatin1Char(' '));
                }
            }
        } else if (token == QXmlStreamReader::Characters) {
            if (pDepth && !skipDepth) {
                const QStringView chunk = reader.text();
                if (lineText.size() + chunk.size() < kMaxLyricsBytes) {
                    lineText.append(chunk);
                }
            }
        } else if (token == QXmlStreamReader::EndElement) {
            if (skipDepth) {
                if (skipDepth == depth) skipDepth = 0;
                --depth;
                continue;
            }
            if (!spans.isEmpty() && spans.last().depth == depth) {
                const SpanFrame f = spans.takeLast();
                // Retain the most granular timed spans rather than wrapper spans.
                if (f.beginMs >= 0 && f.beginMs <= limitMs && f.startChar < lineText.size()
                    && f.childWordCount == rawWords.size() && rawWords.size() < kMaxWordsPerLine) {
                    LyricWord w;
                    w.beginMs = f.beginMs;
                    w.endMs = f.endMs;
                    w.startChar = f.startChar;
                    w.endChar = int(lineText.size());
                    rawWords.append(w);
                }
            }
            if (pDepth == depth) {
                emitParagraph();
                pDepth = 0;
            }
            if (bodyDepth == depth) bodyDepth = 0;
            --depth;
        }
    }

    if (reader.hasError() || doc.lines.isEmpty()) return LyricsDocument{};
    doc.provider = provider;
    doc.providerUrl = providerUrl;
    doc.format = QStringLiteral("ttml");
    finalizeLines(doc);
    return doc;
}

LyricsDocument parseQrc(const QString &xml, int durationSec, const QString &provider) {
    LyricsDocument doc;
    if (xml.isEmpty() || xml.size() > kMaxLyricsBytes || hasUnsafeXmlDeclaration(xml)) return doc;
    QXmlStreamReader reader(xml);
#if QT_VERSION >= QT_VERSION_CHECK(6, 4, 0)
    reader.setEntityExpansionLimit(0);
#endif
    QString body;
    while (!reader.atEnd()) {
        if (reader.readNext() == QXmlStreamReader::StartElement && reader.name() == QLatin1String("Lyric_1")) {
            body = reader.attributes().value(QLatin1String("LyricContent")).toString();
            break;
        }
    }
    if (reader.hasError() || body.isEmpty()) return doc;

    static const QRegularExpression lineHdrRe(QStringLiteral(R"(^\[([0-9]+),([0-9]+)\])"));
    static const QRegularExpression wordRe(QStringLiteral(R"(([^()]*?)\(([0-9]+),([0-9]+)\))"));
    static const QRegularExpression sepRe(QStringLiteral(R"([ \t]*(?=\[[0-9]+,[0-9]+\]))"));
    const QString separated = body.replace(sepRe, QStringLiteral("\n"));
    const qint64 limitMs = durationSec > 0 ? (qint64(durationSec) + 3) * 1000 : 86403000;

    for (const QString &rawLine : separated.split(QLatin1Char('\n'))) {
        if (doc.lines.size() >= kMaxLines) break;
        const auto m = lineHdrRe.match(rawLine);
        if (!m.hasMatch()) continue;
        const qint64 startMs = m.captured(1).toLongLong();
        const qint64 lenMs = m.captured(2).toLongLong();
        if (startMs < 0 || startMs > limitMs || lenMs <= 0 || lenMs > limitMs - startMs) continue;

        const QString rest = rawLine.mid(m.capturedLength());
        LyricLine line;
        line.startMs = startMs;
        line.endMs = startMs + lenMs;

        auto it = wordRe.globalMatch(rest);
        while (it.hasNext() && line.words.size() < kMaxWordsPerLine) {
            const auto wm = it.next();
            const QString wordText = wm.captured(1);
            const qint64 begin = wm.captured(2).toLongLong();
            const qint64 wlen = wm.captured(3).toLongLong();
            if (wordText.isEmpty() || begin < startMs || begin > startMs + lenMs + 50 || wlen <= 0 || wlen > limitMs - begin) {
                continue;
            }
            LyricWord w;
            w.beginMs = begin;
            w.endMs = begin + wlen;
            w.startChar = int(line.text.size());
            line.text.append(wordText);
            w.endChar = int(line.text.size());
            w.text = wordText;
            line.words.append(w);
        }
        if (!line.words.isEmpty()) doc.lines.append(std::move(line));
    }

    if (doc.lines.isEmpty()) return LyricsDocument{};
    doc.provider = provider;
    doc.format = QStringLiteral("qrc");
    finalizeLines(doc);
    return doc;
}

LyricsDocument parseYrc(const QString &text, int durationSec, const QString &provider) {
    LyricsDocument doc;
    if (text.isEmpty() || text.size() > kMaxLyricsBytes) return doc;
    static const QRegularExpression lineRe(QStringLiteral(R"(^\[([0-9]{1,9}),([0-9]{1,9})\])"));
    static const QRegularExpression wordRe(QStringLiteral(R"(\(([0-9]{1,9}),([0-9]{1,9}),[0-9]{1,9}\))"));
    const qint64 limitMs = durationSec > 0 ? (qint64(durationSec) + 3) * 1000 : 86403000;

    for (const QString &rawLine : text.split(QLatin1Char('\n'))) {
        if (doc.lines.size() >= kMaxLines) break;
        const auto lm = lineRe.match(rawLine);
        if (!lm.hasMatch()) continue;
        const qint64 startMs = lm.captured(1).toLongLong();
        const qint64 durMs = lm.captured(2).toLongLong();
        if (startMs > limitMs || durMs <= 0 || durMs > limitMs - startMs) continue;

        const QString body = rawLine.mid(lm.capturedLength());
        QList<QRegularExpressionMatch> matches;
        auto it = wordRe.globalMatch(body);
        while (it.hasNext()) matches.append(it.next());
        if (matches.isEmpty() || matches.first().capturedStart() != 0) continue;

        LyricLine line;
        line.startMs = startMs;
        line.endMs = startMs + durMs;
        qint64 prev = startMs;
        bool ok = true;
        for (int i = 0; i < matches.size() && i < kMaxWordsPerLine; ++i) {
            const qint64 begin = matches[i].captured(1).toLongLong();
            const qint64 wlen = matches[i].captured(2).toLongLong();
            const qsizetype segStart = matches[i].capturedEnd();
            const qsizetype segEnd = (i + 1 < matches.size()) ? matches[i + 1].capturedStart() : body.size();
            if (begin < prev || begin > startMs + durMs + 50 || wlen <= 0 || wlen > limitMs - begin || segEnd <= segStart) {
                ok = false;
                break;
            }
            const QString part = body.mid(segStart, segEnd - segStart);
            LyricWord w;
            w.beginMs = begin;
            w.endMs = begin + wlen;
            w.startChar = int(line.text.size());
            line.text.append(part);
            w.endChar = int(line.text.size());
            w.text = part;
            line.words.append(w);
            prev = begin;
        }
        if (ok && !line.words.isEmpty()) doc.lines.append(std::move(line));
    }
    if (doc.lines.size() < 2) return LyricsDocument{};
    doc.provider = provider;
    doc.format = QStringLiteral("yrc");
    finalizeLines(doc);
    return doc;
}

static void parseEnhancedLrcLine(LyricLine &line, const QString &raw) {
    static const QRegularExpression markRe(QStringLiteral(R"(<([0-9]{1,4}):([0-5]?[0-9])(?:[.:]([0-9]{1,3}))?>)"));
    QList<QRegularExpressionMatch> marks;
    auto it = markRe.globalMatch(raw);
    while (it.hasNext()) marks.append(it.next());
    if (marks.isEmpty()) {
        line.text = raw;
        return;
    }

    QString out;
    qsizetype last = 0;
    qint64 prevMs = -1;
    for (const auto &m : marks) {
        const qint64 nextMs = parseLrcTimestamp(m.captured(1), m.captured(2), m.captured(3));
        const QString seg = raw.mid(last, m.capturedStart() - last);
        const int startChar = int(out.size());
        out.append(seg);
        if (prevMs >= line.startMs && nextMs > prevMs && !seg.trimmed().isEmpty() && line.words.size() < kMaxWordsPerLine) {
            LyricWord w;
            w.beginMs = prevMs;
            w.endMs = nextMs;
            w.startChar = startChar;
            w.endChar = int(out.size());
            w.text = seg;
            line.words.append(w);
        }
        prevMs = nextMs;
        last = m.capturedEnd();
    }
    const QString tail = raw.mid(last);
    if (!tail.isEmpty()) {
        const int startChar = int(out.size());
        out.append(tail);
        if (prevMs >= line.startMs && !tail.trimmed().isEmpty() && line.words.size() < kMaxWordsPerLine) {
            LyricWord w;
            w.beginMs = prevMs;
            w.endMs = prevMs + 600;
            w.startChar = startChar;
            w.endChar = int(out.size());
            w.text = tail;
            line.words.append(w);
        }
    }
    line.text = out.trimmed();
}

LyricsDocument parseLrc(const QString &text, const QString &provider) {
    LyricsDocument doc;
    if (text.isEmpty() || text.size() > kMaxLyricsBytes) return doc;
    static const QRegularExpression tagRe(QStringLiteral(R"(^\[([0-9]{1,4}):([0-5]?[0-9])(?:[.:]([0-9]{1,3}))?\])"));
    static const QRegularExpression offsetRe(QStringLiteral(R"(^\[offset:([+-]?[0-9]+)\]$)"), QRegularExpression::CaseInsensitiveOption);

    qint64 offsetMs = 0;
    QStringList plainLines;
    bool hasEnhanced = false;

    for (const QString &raw : text.split(QLatin1Char('\n'))) {
        QString line = raw.trimmed();
        if (line.startsWith(QChar(0xFEFF))) line.remove(0, 1);
        const auto offMatch = offsetRe.match(line);
        if (offMatch.hasMatch()) {
            offsetMs = qBound(qint64(-600000), offMatch.captured(1).toLongLong(), qint64(600000));
            continue;
        }
        QList<qint64> times;
        while (true) {
            const auto tm = tagRe.match(line);
            if (!tm.hasMatch()) break;
            times.append(parseLrcTimestamp(tm.captured(1), tm.captured(2), tm.captured(3)));
            line.remove(0, tm.capturedLength());
        }
        if (!times.isEmpty()) {
            const QString body = line.trimmed();
            for (const qint64 t : times) {
                if (doc.lines.size() >= kMaxLines) break;
                LyricLine entry;
                entry.startMs = t;
                parseEnhancedLrcLine(entry, body);
                if (!entry.words.isEmpty()) hasEnhanced = true;
                doc.lines.append(std::move(entry));
            }
        } else if (!line.isEmpty() && !(line.startsWith(QLatin1Char('[')) && line.endsWith(QLatin1Char(']')))) {
            if (plainLines.size() < kMaxLines) plainLines.append(line);
        }
    }

    if (!doc.lines.isEmpty()) {
        for (auto &l : doc.lines) {
            l.startMs = qMax<qint64>(0, l.startMs + offsetMs);
            for (auto &w : l.words) {
                w.beginMs = qMax<qint64>(0, w.beginMs + offsetMs);
                w.endMs = qMax<qint64>(w.beginMs + 1, w.endMs + offsetMs);
            }
        }
        doc.provider = provider;
        doc.format = hasEnhanced ? QStringLiteral("elrc") : QStringLiteral("lrc");
        finalizeLines(doc);
        return doc;
    }

    if (!plainLines.isEmpty()) {
        return parsePlain(plainLines.join(QLatin1Char('\n')), provider);
    }
    return doc;
}

LyricsDocument parseNetEaseJson(const QByteArray &json, int durationSec) {
    const auto doc = QJsonDocument::fromJson(json);
    if (!doc.isObject()) return {};
    const QJsonObject root = doc.object();

    const QString yrc = root.value(QStringLiteral("yrc")).toObject().value(QStringLiteral("lyric")).toString();
    if (!yrc.isEmpty()) {
        LyricsDocument parsed = parseYrc(yrc, durationSec, QStringLiteral("NetEase"));
        if (parsed.isValid()) return parsed;
    }
    const QString klyric = root.value(QStringLiteral("klyric")).toObject().value(QStringLiteral("lyric")).toString();
    if (!klyric.isEmpty()) {
        LyricsDocument parsed = parseYrc(klyric, durationSec, QStringLiteral("NetEase"));
        if (parsed.isValid()) return parsed;
    }
    const QString lrc = root.value(QStringLiteral("lrc")).toObject().value(QStringLiteral("lyric")).toString();
    if (!lrc.isEmpty()) {
        LyricsDocument parsed = parseLrc(lrc, QStringLiteral("NetEase"));
        if (parsed.quality >= SyncQuality::LineSynced) return parsed;
    }
    return {};
}

LyricsDocument parseKuGouDownloadJson(const QByteArray &json) {
    const auto doc = QJsonDocument::fromJson(json);
    if (!doc.isObject()) return {};
    const QByteArray b64 = doc.object().value(QStringLiteral("content")).toString().toLatin1();
    if (b64.isEmpty()) return {};
    const QByteArray raw = QByteArray::fromBase64(b64);
    if (raw.isEmpty() || raw.size() > kMaxLyricsBytes || raw.contains('\0')) return {};
    const QString text = QString::fromUtf8(raw);
    LyricsDocument parsed = parseLrc(text, QStringLiteral("KuGou"));
    return parsed.quality >= SyncQuality::LineSynced ? parsed : LyricsDocument{};
}

LyricsDocument parsePlain(const QString &text, const QString &provider) {
    LyricsDocument doc;
    if (text.isEmpty() || text.size() > kMaxLyricsBytes) return doc;
    for (const QString &raw : text.split(QLatin1Char('\n'))) {
        if (doc.lines.size() >= kMaxLines) break;
        const QString s = raw.trimmed();
        if (s.isEmpty()) continue;
        LyricLine line;
        line.startMs = -1;
        line.text = s;
        line.isRtl = detectRtl(s);
        doc.lines.append(std::move(line));
    }
    if (!doc.lines.isEmpty()) {
        doc.quality = SyncQuality::Plain;
        doc.provider = provider;
        doc.format = QStringLiteral("plain");
    }
    return doc;
}

LyricsDocument parseLocalLyrics(const QString &content, const QString &fileHint, int durationSec, const QString &sourceLabel) {
    if (content.trimmed().isEmpty()) return {};
    const QString lowHint = fileHint.toLower();
    if (lowHint.endsWith(QStringLiteral(".ttml")) || content.contains(QStringLiteral("<tt"))) {
        LyricsDocument d = parseTtml(content, durationSec, false, sourceLabel);
        if (d.isValid()) return d;
    }
    if (lowHint.endsWith(QStringLiteral(".qrc")) || content.contains(QStringLiteral("<QrcInfos"))) {
        LyricsDocument d = parseQrc(content, durationSec, sourceLabel);
        if (d.isValid()) return d;
    }
    if (lowHint.endsWith(QStringLiteral(".yrc"))) {
        LyricsDocument d = parseYrc(content, durationSec, sourceLabel);
        if (d.isValid()) return d;
    }
    return parseLrc(content, sourceLabel);
}

} // namespace lyricglass::parsers
