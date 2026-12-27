// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
#include "WallpaperProvider.h"

#include <QDir>
#include <QFileInfo>
#include <QSettings>
#include <QStandardPaths>
#include <QUrl>

namespace lyricglass {

QString WallpaperProvider::resolveStaticWallpaperPath() {
    const QString cfg = QStandardPaths::writableLocation(QStandardPaths::ConfigLocation)
                        + QStringLiteral("/plasma-org.kde.plasma.desktop-appletsrc");
    if (!QFileInfo::exists(cfg)) return {};

    QSettings settings(cfg, QSettings::IniFormat);
    for (const QString &group : settings.childGroups()) {
        if (!group.startsWith(QStringLiteral("Containments"))) continue;
        const QString imgKey = group + QStringLiteral("/Wallpaper/org.kde.image/General/Image");
        QString val = settings.value(imgKey).toString().trimmed();
        if (val.isEmpty()) continue;
        if (val.startsWith(QStringLiteral("file://"))) {
            val = QUrl(val).toLocalFile();
        }
        if (QFileInfo::exists(val) && QFileInfo(val).isFile()) {
            return val;
        }
    }
    return {};
}

} // namespace lyricglass
