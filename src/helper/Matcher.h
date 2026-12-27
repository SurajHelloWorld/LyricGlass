// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
// Recording-aware track matching inspired by Gapless-Enhanced (GPL-3.0).
#pragma once

#include <QString>

namespace lyricglass::matcher {

// Strips noisy streaming/video suffixes (Official Music Video, feat., From "Film",
// Remastered, Explicit/Clean, Bollywood "| Movie" suffixes) while PRESERVING
// meaningful recording modifiers such as Live, Acoustic, Remix, Unplugged, Instrumental.
QString cleanTitle(const QString &title);

// Extracts the primary artist before separators (",", ";", " & ", " feat. ", " ft. ", " x ").
QString primaryArtist(const QString &artist);

// Case-folded, NFKC-normalized alphanumeric+combining-mark key (supports Devanagari,
// Gurmukhi, Arabic/Urdu, CJK, and Latin scripts safely).
QString normalizeKey(const QString &input);

bool keysEqual(const QString &a, const QString &b);
bool validIsrc(const QString &isrc);

// Returns a recording-variant signature ("live", "acoustic", "remix", "instrumental",
// "unplugged", "slowed", "reverb") so live/acoustic/remix recordings are never confused
// with studio originals.
QString recordingVariant(const QString &title);

// Scores a candidate match. Returns -1 if rejected (wrong artist, mismatched variant,
// or duration outside maxDurationDeltaSec).
int scoreCandidate(const QString &queryTitle,
                   const QString &queryArtist,
                   const QString &queryAlbum,
                   int queryDurationSec,
                   const QString &candTitle,
                   const QString &candArtist,
                   const QString &candAlbum,
                   double candDurationSec,
                   double maxDurationDeltaSec = 3.0);

} // namespace lyricglass::matcher
