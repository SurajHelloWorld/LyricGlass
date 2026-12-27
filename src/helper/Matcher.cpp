// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
// Recording-aware matching adapted and expanded from Gapless-Enhanced (GPL-3.0).
#include "Matcher.h"

#include <QRegularExpression>
#include <cmath>

namespace lyricglass::matcher {

namespace {

const QRegularExpression &noiseSuffixRe() {
    static const QRegularExpression re(
        QStringLiteral(
            R"(\s*(?:\(|\[)\s*(?:official\s+(?:music\s+)?(?:video|audio|lyric\s+video|hd|4k|visualizer)|)"
            R"(lyric(?:s)?\s+video|full\s+(?:video|audio|song)|hd\s+video|4k\s+video|)"
            R"(from\s+[^)\]]+|feat\.?\s+[^)\]]+|ft\.?\s+[^)\]]+|featuring\s+[^)\]]+|)"
            R"(remaster(?:ed)?(?:\s+\d{4})?|explicit|clean(?:\s+version)?|album\s+version|radio\s+edit|)"
            R"(original\s+motion\s+picture\s+soundtrack|ost|bollywood[^)\]]*)\s*(?:\)|\]))"),
        QRegularExpression::CaseInsensitiveOption);
    return re;
}

const QRegularExpression &dashNoiseRe() {
    static const QRegularExpression re(
        QStringLiteral(
            R"(\s*[-–—|]\s*(?:official\s+(?:music\s+)?(?:video|audio)|lyric(?:s)?\s+video|)"
            R"(from\s+["“']?[^|]+["”']?|remaster(?:ed)?(?:\s+\d{4})?|hd|4k|visualizer|)"
            R"(full\s+song|audio|video)\s*$)"),
        QRegularExpression::CaseInsensitiveOption);
    return re;
}

const QRegularExpression &bollywoodPipeRe() {
    static const QRegularExpression re(
        QStringLiteral(R"(\s*\|\s*[^|]+$)"));
    return re;
}

const QRegularExpression &variantRe() {
    static const QRegularExpression re(
        QStringLiteral(
            R"((?:^|[\s(\[-])(live|acoustic|remix|unplugged|instrumental|karaoke|slowed|reverb|lofi|lo-fi|cover|version)(?:$|[\s)\]-]))"),
        QRegularExpression::CaseInsensitiveOption);
    return re;
}

} // namespace

QString cleanTitle(const QString &title) {
    QString s = title.trimmed();
    // Repeatedly strip trailing bracketed/dashed noise tokens while preserving variant tags.
    for (int pass = 0; pass < 4; ++pass) {
        const QString prev = s;
        s.remove(noiseSuffixRe());
        s.remove(dashNoiseRe());
        // Bollywood/Indian YouTube music titles often append "| Movie Name | Singer".
        const int pipeIdx = s.indexOf(QLatin1Char('|'));
        if (pipeIdx > 2) {
            s = s.left(pipeIdx);
        }
        s = s.trimmed();
        if (s == prev) break;
    }
    return s;
}

QString primaryArtist(const QString &artist) {
    QString s = artist.trimmed();
    static const QStringList kSeps = {
        QStringLiteral(","),
        QStringLiteral(";"),
        QStringLiteral(" & "),
        QStringLiteral(" feat. "),
        QStringLiteral(" feat "),
        QStringLiteral(" ft. "),
        QStringLiteral(" ft "),
        QStringLiteral(" featuring "),
        QStringLiteral(" x "),
        QStringLiteral(" × "),
        QStringLiteral(" | "),
        QStringLiteral(" - Topic"),
    };
    const QString low = s.toLower();
    qsizetype cut = s.size();
    for (const auto &sep : kSeps) {
        const qsizetype idx = low.indexOf(sep.toLower());
        if (idx > 0 && idx < cut) cut = idx;
    }
    s = s.left(cut).trimmed();
    if (s.endsWith(QStringLiteral(" - Topic"), Qt::CaseInsensitive)) {
        s.chop(8);
    }
    return s.trimmed();
}

QString normalizeKey(const QString &input) {
    const QString folded = input.normalized(QString::NormalizationForm_KC).toCaseFolded();
    QString out;
    out.reserve(folded.size());
    for (const QChar ch : folded) {
        if (ch.isLetterOrNumber() || ch.isMark()) {
            out.append(ch);
        }
    }
    return out;
}

bool keysEqual(const QString &a, const QString &b) {
    const QString na = normalizeKey(a);
    const QString nb = normalizeKey(b);
    return !na.isEmpty() && na == nb;
}

bool validIsrc(const QString &isrc) {
    if (isrc.size() != 12) return false;
    for (const QChar ch : isrc) {
        if (!((ch >= '0' && ch <= '9') || (ch >= 'A' && ch <= 'Z') || (ch >= 'a' && ch <= 'z'))) {
            return false;
        }
    }
    return true;
}

QString recordingVariant(const QString &title) {
    const auto m = variantRe().match(title);
    if (!m.hasMatch()) return {};
    QString v = m.captured(1).toLower();
    if (v == QLatin1String("lo-fi")) v = QStringLiteral("lofi");
    if (v == QLatin1String("version")) return {};
    return v;
}

int scoreCandidate(const QString &queryTitle,
                   const QString &queryArtist,
                   const QString &queryAlbum,
                   int queryDurationSec,
                   const QString &candTitle,
                   const QString &candArtist,
                   const QString &candAlbum,
                   double candDurationSec,
                   double maxDurationDeltaSec) {
    // Reject mismatched recording variants (e.g. Live vs Studio, Acoustic vs Original, Remix vs Original)
    const QString qVar = recordingVariant(queryTitle);
    const QString cVar = recordingVariant(candTitle);
    if (qVar != cVar) return -1;

    const bool titleExact = keysEqual(queryTitle, candTitle);
    const QString qClean = cleanTitle(queryTitle);
    const QString cClean = cleanTitle(candTitle);
    const bool titleMatch = titleExact || keysEqual(qClean, cClean);
    if (!titleMatch) return -1;

    const bool artistExact = keysEqual(queryArtist, candArtist);
    const QString qPrimary = primaryArtist(queryArtist);
    const QString cPrimary = primaryArtist(candArtist);
    const bool artistMatch = artistExact || keysEqual(qPrimary, cPrimary);
    if (!artistMatch) return -1;

    if (queryDurationSec > 0) {
        if (candDurationSec <= 0.0) return -1;
        const double delta = std::fabs(candDurationSec - double(queryDurationSec));
        if (delta > maxDurationDeltaSec) return -1;
        int score = 100;
        if (titleExact) score += 20;
        if (artistExact) score += 20;
        if (!queryAlbum.isEmpty() && keysEqual(queryAlbum, candAlbum)) score += 12;
        score -= int(delta * 3.0);
        return score;
    }

    int score = 80;
    if (titleExact) score += 20;
    if (artistExact) score += 20;
    if (!queryAlbum.isEmpty() && keysEqual(queryAlbum, candAlbum)) score += 12;
    return score;
}

} // namespace lyricglass::matcher
