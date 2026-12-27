// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    Kirigami.FormLayout {
        QQC2.Label {
            Kirigami.FormData.label: i18n("Widget ID:")
            text: "io.github.SurajHelloWorld.LyricGlass"
        }
        QQC2.Label {
            Kirigami.FormData.label: i18n("Edition:")
            text: i18n("Pure QML + pre-baked Qt 6 shaders (.plasmoid, KDE Store)")
        }
        QQC2.Label {
            Kirigami.FormData.label: i18n("Dependencies:")
            text: i18n("KDE Plasma 6.0+ only (zero C++, zero KWallet, distro-independent)")
        }
        QQC2.Label {
            Kirigami.FormData.label: i18n("Optics:")
            text: i18n("Tier 1 Qt 6 SDF ShaderEffect (pre-baked .qsb bytecode)")
        }
        QQC2.Label {
            Kirigami.FormData.label: i18n("Storage:")
            text: i18n("QtQuick.LocalStorage SQLite cache + KConfig")
        }
    }
}
