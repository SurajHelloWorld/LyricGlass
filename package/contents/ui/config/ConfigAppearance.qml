// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    property alias cfg_layoutMode: layoutCombo.currentIndex
    property alias cfg_fontFamily: fontField.text
    property alias cfg_fontSize: sizeSpin.value
    property alias cfg_textAlignment: alignCombo.currentIndex
    property alias cfg_showTextShadow: shadowCheck.checked
    property alias cfg_showArtwork: artCheck.checked
    property alias cfg_showControlsOnHover: ctrlCheck.checked
    property alias cfg_colorSchemeMode: colorCombo.currentIndex
    property alias cfg_refractionStrength: refractSpin.value
    property alias cfg_dispersionStrength: dispSpin.value
    property alias cfg_bevelWidth: bevelSpin.value
    property alias cfg_blurStrength: blurSpin.value
    property alias cfg_cornerRadius: radiusSpin.value
    property alias cfg_reducedEffects: reducedCheck.checked
    property alias cfg_panelMaxWidth: panelWidthSpin.value

    Kirigami.FormLayout {
        QQC2.ComboBox {
            id: layoutCombo
            Kirigami.FormData.label: i18n("Layout:")
            model: [i18n("Floating Lyrics (default)"), i18n("Liquid Glass"), i18n("Compact"), i18n("Expanded")]
        }
        QQC2.ComboBox {
            id: colorCombo
            Kirigami.FormData.label: i18n("Color palette:")
            model: [i18n("Adaptive artwork colors"), i18n("KDE accent color"), i18n("Pure white"), i18n("Monochrome")]
        }
        QQC2.TextField { id: fontField; Kirigami.FormData.label: i18n("Font family:"); placeholderText: i18n("System default (e.g. Inter)") }
        QQC2.SpinBox { id: sizeSpin; Kirigami.FormData.label: i18n("Font size (px):"); from: 12; to: 64 }
        QQC2.ComboBox { id: alignCombo; Kirigami.FormData.label: i18n("Alignment:"); model: [i18n("Left"), i18n("Center"), i18n("Right")] }
        QQC2.CheckBox { id: shadowCheck; text: i18n("Text shadow") }
        QQC2.CheckBox { id: artCheck; text: i18n("Show album artwork & track info") }
        QQC2.CheckBox { id: ctrlCheck; text: i18n("Reveal playback controls on hover") }
        Kirigami.Separator { Kirigami.FormData.isSection: true; Kirigami.FormData.label: i18n("Liquid Glass Optics") }
        QQC2.SpinBox { id: refractSpin; Kirigami.FormData.label: i18n("Refraction strength:"); from: 0; to: 60 }
        QQC2.SpinBox { id: dispSpin; Kirigami.FormData.label: i18n("Chromatic dispersion:"); from: 0; to: 10 }
        QQC2.SpinBox { id: bevelSpin; Kirigami.FormData.label: i18n("Bevel width (px):"); from: 12; to: 90 }
        QQC2.SpinBox { id: blurSpin; Kirigami.FormData.label: i18n("Interior blur:"); from: 0; to: 24 }
        QQC2.SpinBox { id: radiusSpin; Kirigami.FormData.label: i18n("Corner radius (px):"); from: 4; to: 56 }
        QQC2.CheckBox { id: reducedCheck; text: i18n("Reduced-effects mode (low GPU)") }
        QQC2.SpinBox { id: panelWidthSpin; Kirigami.FormData.label: i18n("Panel max width (px):"); from: 120; to: 900 }
    }
}
