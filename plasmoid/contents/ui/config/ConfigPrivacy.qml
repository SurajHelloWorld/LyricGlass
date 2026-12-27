// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM
import "../js/Cache.js" as Cache

KCM.SimpleKCM {
    property alias cfg_offlineOnly: offlineCheck.checked
    property alias cfg_cacheExpireDays: expireSpin.value

    Kirigami.FormLayout {
        QQC2.CheckBox { id: offlineCheck; text: i18n("Offline-only mode (disable all network lookups)") }
        QQC2.SpinBox { id: expireSpin; Kirigami.FormData.label: i18n("Cache expiration (days):"); from: 1; to: 365 }

        RowLayout {
            Kirigami.FormData.label: i18n("Maintenance:")
            QQC2.Button {
                text: i18n("Clear Lyrics Cache")
                icon.name: "edit-clear"
                onClicked: {
                    Cache.clearAll();
                    statusLbl.text = i18n("Lyrics cache cleared.");
                }
            }
        }
        QQC2.Label { id: statusLbl; opacity: 0.85; visible: text.length > 0 }

        QQC2.Label {
            wrapMode: Text.Wrap
            opacity: 0.75
            text: i18n("LyricGlass never collects telemetry, uploads audio, scans your library, records the screen, uses KWallet, or downloads remote album art. Only minimal artist, title, album, and duration metadata are sent to explicitly enabled HTTPS lyric providers.")
        }
    }
}
