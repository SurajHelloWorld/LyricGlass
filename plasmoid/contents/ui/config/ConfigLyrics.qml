// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    property alias cfg_preferWordSync: wordSyncCheck.checked
    property alias cfg_globalOffsetMs: offsetSpin.value
    property alias cfg_enabledProviders: providersField.text
    property alias cfg_lrcRedContact: contactField.text

    Kirigami.FormLayout {
        QQC2.CheckBox { id: wordSyncCheck; text: i18n("Prefer word/syllable synchronized lyrics") }
        QQC2.SpinBox { id: offsetSpin; Kirigami.FormData.label: i18n("Global offset (ms):"); from: -10000; to: 10000; stepSize: 50 }
        QQC2.TextField {
            id: providersField
            Kirigami.FormData.label: i18n("Enabled providers:")
            placeholderText: "lrcred,betterlyrics,qq,kugou,lrclib,lyricsovh"
        }

        Kirigami.Separator { Kirigami.FormData.isSection: true; Kirigami.FormData.label: i18n("LRC.RED (Word-by-Word TTML)") }
        QQC2.TextField {
            id: contactField
            Kirigami.FormData.label: i18n("Contact email:")
            placeholderText: i18n("you@example.com (required by lrc.red)")
        }
        QQC2.Label {
            wrapMode: Text.Wrap
            opacity: 0.75
            font.pixelSize: 11
            text: i18n("LRC.RED requires an identifying contact email in the User-Agent header. LyricGlass stores no hardcoded email and sends this value ONLY to lrc.red — never to any other provider, and never logged. Leave blank to use Better Lyrics, QQ Music, KuGou, LRCLIB & lyrics.ovh keylessly.")
        }
    }
}
