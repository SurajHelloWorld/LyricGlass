// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
#pragma once

#include <QList>
#include <QString>
#include <QStringList>
#include <QtGlobal>

namespace lyricglass {

inline constexpr int kParserRevision = 1;
inline constexpr int kMaxLyricsBytes = 512 * 1024;
inline constexpr int kMaxFieldBytes = 4096;
inline constexpr int kMaxLines = 5000;
inline constexpr int kMaxWordsPerLine = 1500;
inline constexpr int kMaxDurationSec = 86400;

enum class SyncQuality {
    None = 0,
    Plain = 1,
    LineSynced = 2,
    WordSynced = 3,
    SyllableSynced = 4,
};

inline QString syncQualityName(SyncQuality q) {
    switch (q) {
    case SyncQuality::SyllableSynced: return QStringLiteral("syllable");
    case SyncQuality::WordSynced:     return QStringLiteral("word");
    case SyncQuality::LineSynced:     return QStringLiteral("line");
    case SyncQuality::Plain:          return QStringLiteral("plain");
    default:                          return QStringLiteral("none");
    }
}

inline SyncQuality parseSyncQuality(const QString &s) {
    if (s == QLatin1String("syllable")) return SyncQuality::SyllableSynced;
    if (s == QLatin1String("word"))     return SyncQuality::WordSynced;
    if (s == QLatin1String("line"))     return SyncQuality::LineSynced;
    if (s == QLatin1String("plain"))    return SyncQuality::Plain;
    return SyncQuality::None;
}

struct LyricWord {
    qint64 beginMs = 0;
    qint64 endMs = 0;
    int startChar = 0;   // UTF-16 code unit offset in LyricLine::text
    int endChar = 0;
    QString text;

    double progressAt(qint64 ms) const {
        if (ms <= beginMs) return 0.0;
        if (ms >= endMs) return 1.0;
        const qint64 span = qMax<qint64>(1, endMs - beginMs);
        return qBound(0.0, double(ms - beginMs) / double(span), 1.0);
    }
};

struct LyricLine {
    qint64 startMs = -1;     // -1 for plain/unsynced lines
    qint64 endMs = -1;
    QString text;
    QString translation;
    QString romanization;
    bool isBackground = false;
    bool isRtl = false;
    QList<LyricWord> words;

    bool hasWordTiming() const { return !words.isEmpty(); }
};

struct LyricsDocument {
    QList<LyricLine> lines;
    SyncQuality quality = SyncQuality::None;
    QString provider;
    QString providerUrl;
    QString format;          // ttml, qrc, yrc, elrc, lrc, plain
    QString rawText;
    double matchScore = 0.0;
    bool cached = false;
    bool instrumental = false;
    int parserRevision = kParserRevision;

    bool isValid() const {
        return instrumental || (!lines.isEmpty() && quality != SyncQuality::None);
    }

    int activeLineAt(qint64 posMs) const {
        if (quality < SyncQuality::LineSynced || lines.isEmpty()) return -1;
        int lo = 0;
        int hi = int(lines.size());
        while (lo < hi) {
            const int mid = lo + (hi - lo) / 2;
            if (lines[mid].startMs <= posMs) {
                lo = mid + 1;
            } else {
                hi = mid;
            }
        }
        return lo - 1;
    }

    int activeWordAt(int lineIdx, qint64 posMs) const {
        if (lineIdx < 0 || lineIdx >= lines.size()) return -1;
        const auto &words = lines[lineIdx].words;
        if (words.isEmpty()) return -1;
        int best = -1;
        qint64 bestBegin = -1;
        for (int i = 0; i < words.size(); ++i) {
            if (words[i].beginMs <= posMs && words[i].beginMs >= bestBegin) {
                best = i;
                bestBegin = words[i].beginMs;
            }
        }
        return best >= 0 ? best : 0;
    }
};

struct TrackMetadata {
    QString title;
    QString artist;
    QString album;
    QString albumArtist;
    QString genre;
    QString isrc;
    QString url;             // Kept strictly local; never sent over IPC to helper
    QString artUrl;          // Kept strictly local; never downloaded remotely
    int durationSec = 0;
    qint64 durationMs = 0;
    int trackNumber = 0;
    qint64 fileModified = 0;
    bool hasExplicitVideoHint = false;

    bool isMinimalValid() const {
        return !title.trimmed().isEmpty();
    }
};

struct LookupRequest {
    quint64 ticket = 0;
    QString title;
    QString artist;
    QString album;
    QString isrc;
    int durationSec = 0;
    bool preferWordSync = true;
    bool offlineOnly = false;
    QStringList enabledProviders;
    QString lrcRedContact;      // Passed ONLY to lrc.red request User-Agent
    QString betterLyricsKey;    // Passed ONLY to api.betterlyrics.org X-API-Key
};

struct LookupResult {
    quint64 ticket = 0;
    bool ok = false;
    bool transientError = false;
    QString errorMessage;
    LyricsDocument document;
};

} // namespace lyricglass
