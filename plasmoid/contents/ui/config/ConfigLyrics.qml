// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    property alias cfg_preferWordSync: wordSyncCheck.checked
    property alias cfg_globalOffsetMs: offsetSpin.value
    property alias cfg_browserOffsetMs: browserOffsetSpin.value
    property alias cfg_enabledProviders: providersField.text
    property alias cfg_lrcRedContact: contactField.text

    Kirigami.FormLayout {
        QQC2.CheckBox { id: wordSyncCheck; text: i18n("Prefer word/syllable synchronized lyrics") }
        QQC2.SpinBox { id: offsetSpin; Kirigami.FormData.label: i18n("Global offset (ms):"); from: -10000; to: 10000; stepSize: 50 }
        QQC2.SpinBox { id: browserOffsetSpin; Kirigami.FormData.label: i18n("Browser offset (ms):"); from: -2000; to: 2000; stepSize: 50 }
        QQC2.Label {
            wrapMode: Text.Wrap
            opacity: 0.72
            font.pixelSize: 11
            text: i18n("Applies only to web browsers (Firefox, Chrome, Brave, Edge, etc.) so native players stay unaffected. Typical lag compensation is +100 to +250 ms.")
        }
        QQC2.TextField {
            id: providersField
            Kirigami.FormData.label: i18n("Enabled providers:")
            placeholderText: "lrcred,betterlyrics,qq,netease,kugou,lrclib,lyricsovh"
        }
        QQC2.Button {
            text: i18n("Reset Providers to Default (LRC.RED first)")
            icon.name: "edit-undo"
            onClicked: providersField.text = "lrcred,betterlyrics,qq,netease,kugou,lrclib,lyricsovh"
        }

        Kirigami.Separator { Kirigami.FormData.isSection: true; Kirigami.FormData.label: i18n("LRC.RED (Default Word-by-Word TTML)") }
        QQC2.TextField {
            id: contactField
            Kirigami.FormData.label: i18n("Contact email (optional):")
            placeholderText: i18n("you@example.com (optional)")
        }
        QQC2.Label {
            wrapMode: Text.Wrap
            opacity: 0.75
            font.pixelSize: 11
            text: i18n("LRC.RED is enabled by default using LyricGlass's identifying User-Agent header — no account or email is required. Optionally enter a contact email if you want it included in requests to lrc.red; it is sent ONLY to lrc.red and never logged.")
        }
    }
}
