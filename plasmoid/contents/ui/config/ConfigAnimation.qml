// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    property alias cfg_wordHighlightEnabled: wordCheck.checked
    property alias cfg_wordAnimStyle: styleCombo.currentIndex
    property alias cfg_activeWordLift: liftCheck.checked
    property alias cfg_activeWordGlow: glowCheck.checked
    property alias cfg_inactiveDepthBlur: depthBlurCheck.checked
    property alias cfg_reducedMotion: motionCheck.checked
    property alias cfg_showLoadingAnimation: loadCheck.checked
    property alias cfg_scrollDurationMs: scrollSpin.value

    Kirigami.FormLayout {
        QQC2.CheckBox { id: wordCheck; text: i18n("Word-by-word synchronized lyrics") }
        QQC2.ComboBox {
            id: styleCombo
            enabled: wordCheck.checked
            Kirigami.FormData.label: i18n("Word animation style:")
            model: [
                i18n("Apple Sing Fluid (soft sweep + subtle lift)"),
                i18n("Editorial Fade (calm minimalist luminance)"),
                i18n("Luminous Sweep (accent-tinted bloom)")
            ]
        }
        QQC2.CheckBox {
            id: liftCheck
            enabled: wordCheck.checked && styleCombo.currentIndex !== 1
            text: i18n("Subtle active-word lift & sustain swell")
        }
        QQC2.CheckBox {
            id: glowCheck
            enabled: wordCheck.checked && styleCombo.currentIndex !== 1
            text: i18n("Soft halo bloom on singing word")
        }
        QQC2.CheckBox {
            id: depthBlurCheck
            text: i18n("Subtle depth-of-field blur on distant lines (Latin)")
        }
        Kirigami.Separator { Kirigami.FormData.isSection: true; Kirigami.FormData.label: i18n("Motion & Pacing") }
        QQC2.SpinBox { id: scrollSpin; Kirigami.FormData.label: i18n("Scroll glide duration (ms):"); from: 0; to: 1200; stepSize: 40 }
        QQC2.CheckBox { id: loadCheck; text: i18n("7-bar loading waveform (300 ms delay)") }
        QQC2.CheckBox { id: motionCheck; text: i18n("Reduced motion") }
        QQC2.Label {
            wrapMode: Text.Wrap
            opacity: 0.72
            font.pixelSize: 11
            text: i18n("Word-by-word highlighting activates whenever the provider returns word/syllable timing (Better Lyrics TTML, QQ Music QRC, enhanced LRC). Hindi, Punjabi & Urdu animate whole words cleanly without slicing conjuncts or matras.")
        }
    }
}
