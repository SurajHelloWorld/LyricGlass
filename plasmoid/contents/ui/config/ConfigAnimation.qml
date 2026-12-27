// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    property alias cfg_wordHighlightEnabled: wordCheck.checked
    property alias cfg_reducedMotion: motionCheck.checked
    property alias cfg_showLoadingAnimation: loadCheck.checked
    property alias cfg_scrollDurationMs: scrollSpin.value

    Kirigami.FormLayout {
        QQC2.CheckBox { id: wordCheck; text: i18n("Progressive word-by-word highlighting") }
        QQC2.CheckBox { id: loadCheck; text: i18n("7-bar loading waveform (300 ms delay)") }
        QQC2.CheckBox { id: motionCheck; text: i18n("Reduced motion") }
        QQC2.SpinBox { id: scrollSpin; Kirigami.FormData.label: i18n("Scroll smoothing (ms):"); from: 0; to: 1200; stepSize: 40 }
    }
}
