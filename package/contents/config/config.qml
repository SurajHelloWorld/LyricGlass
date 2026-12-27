// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
import QtQuick
import org.kde.plasma.configuration

ConfigModel {
    ConfigCategory {
        name: i18n("General")
        icon: "preferences-system"
        source: "config/ConfigGeneral.qml"
    }
    ConfigCategory {
        name: i18n("Appearance")
        icon: "preferences-desktop-theme"
        source: "config/ConfigAppearance.qml"
    }
    ConfigCategory {
        name: i18n("Animation")
        icon: "preferences-desktop-effects"
        source: "config/ConfigAnimation.qml"
    }
    ConfigCategory {
        name: i18n("Lyrics")
        icon: "view-media-lyrics"
        source: "config/ConfigLyrics.qml"
    }
    ConfigCategory {
        name: i18n("Privacy")
        icon: "security-high"
        source: "config/ConfigPrivacy.qml"
    }
    ConfigCategory {
        name: i18n("Advanced")
        icon: "utilities-system-monitor"
        source: "config/ConfigAdvanced.qml"
    }
}
