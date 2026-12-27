// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
#pragma once

#include "LyricsTypes.h"

#include <QString>
#include <QStringList>

namespace lyricglass {

enum class DetectionMode {
    Strict = 0,      // >= 75
    Balanced = 1,    // >= 50 (default)
    Permissive = 2,  // >= 30
    Always = 3,      // >= 0
};

enum class PlayerTier {
    DedicatedMusic,
    GeneralMedia,
    Browser,
};

struct ClassificationResult {
    int score = 0;            // [0, 100]
    bool accepted = false;
    PlayerTier tier = PlayerTier::Browser;
    QStringList reasons;
};

class MusicClassifier {
public:
    static int thresholdFor(DetectionMode mode);
    static PlayerTier classifyPlayerTier(const QString &identity, const QString &desktopEntry, const QString &busName);
    static bool isMusicOrigin(const QString &url);

    static ClassificationResult classify(const QString &identity,
                                         const QString &desktopEntry,
                                         const QString &busName,
                                         const TrackMetadata &meta,
                                         DetectionMode mode,
                                         const QStringList &allowlist = {},
                                         const QStringList &blocklist = {},
                                         bool manualOverride = false);
};

} // namespace lyricglass
