// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    Kirigami.FormLayout {
        QQC2.Label {
            Kirigami.FormData.label: i18n("Widget ID:")
            text: "io.github.surajhelloworld.lyricglass"
        }
        QQC2.Label {
            Kirigami.FormData.label: i18n("Network isolation:")
            text: i18n("Out-of-process helper (lyricglass-helper)")
        }
        QQC2.Label {
            Kirigami.FormData.label: i18n("Optics:")
            text: i18n("Tier 1 Qt 6 SDF ShaderEffect (all KDE Plasma 6 distros)")
        }
    }
}
