// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
#pragma once

#include <QColor>
#include <QString>

namespace lyricglass {

// Extracts tasteful adaptive accent colors from LOCAL album artwork only.
// Remote artwork URLs are strictly ignored (privacy requirement).
class ArtworkPalette {
public:
    static QColor extractAccent(const QString &artUrl, const QColor &fallback = QColor(92, 214, 208));
};

} // namespace lyricglass
