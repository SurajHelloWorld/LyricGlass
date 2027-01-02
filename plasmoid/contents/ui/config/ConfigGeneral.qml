// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    property alias cfg_enabled: enabledCheck.checked
    property alias cfg_detectionMode: modeCombo.currentIndex
    property alias cfg_pauseHideSeconds: pauseSpin.value
    property alias cfg_hideBehaviorNoLyrics: noLyricsCombo.currentIndex
    property alias cfg_hideWhenNoMusic: hideNoMusicCheck.checked
    property alias cfg_allowlist: allowField.text
    property alias cfg_blocklist: blockField.text

    Kirigami.FormLayout {
        QQC2.CheckBox { id: enabledCheck; Kirigami.FormData.label: i18n("Widget:"); text: i18n("Enable LyricGlass") }
        QQC2.CheckBox { id: hideNoMusicCheck; text: i18n("Hide widget when no music is playing") }
        QQC2.ComboBox {
            id: modeCombo
            Kirigami.FormData.label: i18n("Music detection:")
            model: [i18n("Strict"), i18n("Balanced (default)"), i18n("Permissive"), i18n("Always display supported media")]
        }
        QQC2.SpinBox { id: pauseSpin; Kirigami.FormData.label: i18n("Hide after pause (s):"); from: 1; to: 120 }
        QQC2.ComboBox {
            id: noLyricsCombo
            Kirigami.FormData.label: i18n("When lyrics unavailable:")
            model: [i18n("Hide widget"), i18n("Show title & artist (default)"), i18n("Show artwork"), i18n("Show instrumental indicator")]
        }
        QQC2.TextField { id: allowField; Kirigami.FormData.label: i18n("App allowlist:"); placeholderText: i18n("comma-separated") }
        QQC2.TextField { id: blockField; Kirigami.FormData.label: i18n("App blocklist:"); placeholderText: i18n("comma-separated") }
    }
}
