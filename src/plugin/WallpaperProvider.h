// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
#pragma once

#include <QString>

namespace lyricglass {

// Reads the user's configured static wallpaper file path from Plasma's desktop
// config (~/.config/plasma-org.kde.plasma.desktop-appletsrc) so the Tier 1 SDF
// Liquid Glass ShaderEffect can refract the actual wallpaper across all Plasma 6
// distributions with zero screen recording or compositor API hacks.
class WallpaperProvider {
public:
    static QString resolveStaticWallpaperPath();
};

} // namespace lyricglass
