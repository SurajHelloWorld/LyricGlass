// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM
import io.github.surajhelloworld.lyricglass

KCM.SimpleKCM {
    property alias cfg_preferWordSync: wordSyncCheck.checked
    property alias cfg_allowLocalLyrics: localCheck.checked
    property alias cfg_globalOffsetMs: offsetSpin.value
    property alias cfg_enabledProviders: providersField.text

    LyricGlassSettings { id: lgSettings }

    Kirigami.FormLayout {
        QQC2.CheckBox { id: wordSyncCheck; text: i18n("Prefer word/syllable synchronized lyrics") }
        QQC2.CheckBox { id: localCheck; text: i18n("Load local sidecar & embedded lyrics") }
        QQC2.SpinBox { id: offsetSpin; Kirigami.FormData.label: i18n("Global offset (ms):"); from: -10000; to: 10000; stepSize: 50 }
        QQC2.TextField {
            id: providersField
            Kirigami.FormData.label: i18n("Enabled providers:")
            placeholderText: "lrcred,betterlyrics,qq,netease,kugou,lrclib,lyricsovh"
        }

        Kirigami.Separator { Kirigami.FormData.isSection: true; Kirigami.FormData.label: i18n("Optional Provider Credentials") }

        QQC2.Label {
            wrapMode: Text.Wrap
            opacity: 0.78
            text: lgSettings.usingKWallet
                ? i18n("Stored securely in KWallet (never logged or committed).")
                : i18n("KWallet unavailable — stored in owner-only (0600) XDG config.")
        }

        RowLayout {
            Kirigami.FormData.label: i18n("LRC.RED contact email:")
            QQC2.TextField {
                id: contactField
                placeholderText: lgSettings.hasSecret("lrcred.contact") ? i18n("Saved (enter to replace)") : i18n("you@example.com")
                echoMode: TextInput.Normal
            }
            QQC2.Button {
                text: i18n("Save")
                onClicked: {
                    if (lgSettings.saveSecret("lrcred.contact", contactField.text)) {
                        contactField.text = "";
                        contactField.placeholderText = i18n("Saved");
                    }
                }
            }
            QQC2.Button {
                text: i18n("Clear")
                onClicked: {
                    lgSettings.clearSecret("lrcred.contact");
                    contactField.text = "";
                    contactField.placeholderText = i18n("you@example.com");
                }
            }
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Better Lyrics API key:")
            QQC2.TextField {
                id: keyField
                placeholderText: lgSettings.hasSecret("betterlyrics.key") ? i18n("Saved (enter to replace)") : i18n("Optional key")
                echoMode: TextInput.Password
            }
            QQC2.Button {
                text: i18n("Save")
                onClicked: {
                    if (lgSettings.saveSecret("betterlyrics.key", keyField.text)) {
                        keyField.text = "";
                        keyField.placeholderText = i18n("Saved");
                    }
                }
            }
            QQC2.Button {
                text: i18n("Clear")
                onClicked: {
                    lgSettings.clearSecret("betterlyrics.key");
                    keyField.text = "";
                    keyField.placeholderText = i18n("Optional key");
                }
            }
        }
    }
}
