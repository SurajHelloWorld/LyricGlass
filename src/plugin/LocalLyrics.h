// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
#pragma once

#include "LyricsTypes.h"

namespace lyricglass {

// Reads ONLY same-basename sidecar files (.ttml, .elrc, .lrc) and optional embedded
// lyrics tags from the active local file:// URL. Never scans music directories.
class LocalLyrics {
public:
    static LyricsDocument loadSidecarOrEmbedded(const TrackMetadata &meta, bool allowLocal = true);
};

} // namespace lyricglass
