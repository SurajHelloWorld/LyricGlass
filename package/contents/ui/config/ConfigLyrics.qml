// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    property alias cfg_preferWordSync: wordSyncCheck.checked
    property alias cfg_allowLocalLyrics: localCheck.checked
    property alias cfg_globalOffsetMs: offsetSpin.value
    property alias cfg_enabledProviders: providersField.text

    Kirigami.FormLayout {
        QQC2.CheckBox { id: wordSyncCheck; text: i18n("Prefer word/syllable synchronized lyrics") }
        QQC2.CheckBox { id: localCheck; text: i18n("Load local sidecar & embedded lyrics") }
        QQC2.SpinBox { id: offsetSpin; Kirigami.FormData.label: i18n("Global offset (ms):"); from: -10000; to: 10000; stepSize: 50 }
        QQC2.TextField {
            id: providersField
            Kirigami.FormData.label: i18n("Enabled providers:")
            placeholderText: "lrcred,betterlyrics,qq,netease,kugou,lrclib,lyricsovh"
        }
        QQC2.Label {
            wrapMode: Text.Wrap
            opacity: 0.72
            text: i18n("Optional credentials (LRC.RED contact email, Better Lyrics API key) are stored securely in KWallet when available.")
        }
    }
}
