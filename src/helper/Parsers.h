// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
// Safe lyrics format parsers adapted from Gapless-Enhanced (GPL-3.0).
#pragma once

#include "LyricsTypes.h"

namespace lyricglass::parsers {

// Rejects XML with <!DOCTYPE / <!ENTITY and enforces nesting/size bounds.
LyricsDocument parseTtml(const QString &xml, int durationSec, bool preferWordStart, const QString &provider, const QString &providerUrl = {});
LyricsDocument parseQrc(const QString &xml, int durationSec, const QString &provider = QStringLiteral("QQ Music"));
LyricsDocument parseYrc(const QString &text, int durationSec, const QString &provider = QStringLiteral("NetEase"));
LyricsDocument parseLrc(const QString &text, const QString &provider = QStringLiteral("LRCLIB"));
LyricsDocument parseNetEaseJson(const QByteArray &json, int durationSec);
LyricsDocument parseKuGouDownloadJson(const QByteArray &json);
LyricsDocument parsePlain(const QString &text, const QString &provider);

// Returns true if text predominantly contains RTL characters (Arabic, Urdu, Persian, Hebrew).
bool detectRtl(const QString &text);

// Auto-detects format from filename extension or payload content for local sidecar / embedded lyrics.
LyricsDocument parseLocalLyrics(const QString &content, const QString &fileHint, int durationSec, const QString &sourceLabel);

} // namespace lyricglass::parsers
