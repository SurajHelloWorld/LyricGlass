// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
#pragma once

#include "LyricsTypes.h"

#include <QString>

namespace lyricglass {

struct CacheEntry {
    bool hit = false;
    bool negativeHit = false;
    qint64 savedTrackOffsetMs = 0;
    LyricsDocument document;
};

// Atomic XDG-compliant local lyrics & per-track offset cache.
class LyricsCache {
public:
    explicit LyricsCache(const QString &baseDir = {});

    QString cacheDir() const { return m_cacheDir; }
    static QString computeKey(const TrackMetadata &meta);

    CacheEntry load(const QString &key, int maxAgeDays = 30) const;
    bool save(const QString &key, const LyricsDocument &doc, qint64 trackOffsetMs = 0) const;
    bool saveNegative(const QString &key, int ttlSeconds = 3600) const;
    bool saveTrackOffset(const QString &key, qint64 offsetMs) const;
    qint64 loadTrackOffset(const QString &key) const;

    void enforceMaxSizeMB(int maxMB);
    void clearAll();

private:
    QString entryPath(const QString &key) const;
    QString offsetPath(const QString &key) const;
    void ensureDir() const;

    QString m_cacheDir;
};

} // namespace lyricglass
