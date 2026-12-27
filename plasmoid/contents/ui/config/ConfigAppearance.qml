// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import QtQuick.Dialogs as Dialogs
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    property alias cfg_layoutMode: layoutCombo.currentIndex
    property alias cfg_fontFamily: fontField.text
    property alias cfg_fontSize: sizeSpin.value
    property alias cfg_fontWeight: weightCombo.currentWeight
    property alias cfg_textAlignment: alignCombo.currentIndex
    property alias cfg_showTextShadow: shadowCheck.checked
    property alias cfg_showArtwork: artCheck.checked
    property alias cfg_showControlsOnHover: ctrlCheck.checked
    property alias cfg_colorSchemeMode: colorCombo.currentIndex
    property alias cfg_customAccentColor: customColorField.text
    property alias cfg_wallpaperPath: wallpaperField.text
    property alias cfg_refractionStrength: refractSpin.value
    property alias cfg_dispersionStrength: dispSlider.value
    property alias cfg_bevelWidth: bevelSpin.value
    property alias cfg_blurStrength: blurSpin.value
    property alias cfg_blurAlgorithm: blurAlgoCombo.currentIndex
    property alias cfg_roundnessX10: roundnessSpin.value
    property alias cfg_refractIORx100: iorSpin.value
    property alias cfg_specStrengthPct: specSpin.value
    property alias cfg_realtimeRefraction: realtimeCheck.checked
    property alias cfg_glassTintOpacity: tintSlider.value
    property alias cfg_cornerRadius: radiusSpin.value
    property alias cfg_reducedEffects: reducedCheck.checked
    property alias cfg_panelMaxWidth: panelWidthSpin.value

    Dialogs.FileDialog {
        id: wpDialog
        title: i18n("Select Wallpaper Image for Liquid Glass Refraction")
        nameFilters: [i18n("Images (*.png *.jpg *.jpeg *.webp *.avif)")]
        onAccepted: wallpaperField.text = selectedFile.toString()
    }

    Kirigami.FormLayout {
        QQC2.ComboBox {
            id: layoutCombo
            Kirigami.FormData.label: i18n("Layout:")
            model: [i18n("Floating Lyrics (default)"), i18n("Liquid Glass"), i18n("Compact"), i18n("Expanded")]
        }
        QQC2.ComboBox {
            id: colorCombo
            Kirigami.FormData.label: i18n("Color palette:")
            model: [i18n("KDE accent color"), i18n("Pure white"), i18n("Monochrome"), i18n("Custom color")]
        }
        QQC2.TextField {
            id: customColorField
            visible: colorCombo.currentIndex === 3
            Kirigami.FormData.label: i18n("Custom accent:")
            placeholderText: "#5cd6d0"
        }
        QQC2.TextField { id: fontField; Kirigami.FormData.label: i18n("Font family:"); placeholderText: i18n("Auto (Inter / SF Pro / Noto)") }
        QQC2.SpinBox { id: sizeSpin; Kirigami.FormData.label: i18n("Font size (px):"); from: 12; to: 64 }
        QQC2.ComboBox {
            id: weightCombo
            Kirigami.FormData.label: i18n("Font weight:")
            property int currentWeight: Font.DemiBold
            readonly property var weightMap: [Font.Normal, Font.DemiBold, Font.Bold, Font.ExtraBold]
            model: [i18n("Regular"), i18n("DemiBold (default)"), i18n("Bold"), i18n("ExtraBold")]
            onCurrentIndexChanged: {
                if (currentIndex >= 0 && currentIndex < weightMap.length)
                    currentWeight = weightMap[currentIndex];
            }
            onCurrentWeightChanged: {
                var idx = weightMap.indexOf(currentWeight);
                if (idx >= 0 && currentIndex !== idx)
                    currentIndex = idx;
            }
            Component.onCompleted: {
                var idx = weightMap.indexOf(currentWeight);
                currentIndex = idx >= 0 ? idx : 1;
            }
        }
        QQC2.ComboBox { id: alignCombo; Kirigami.FormData.label: i18n("Alignment:"); model: [i18n("Left"), i18n("Center"), i18n("Right")] }
        QQC2.CheckBox { id: shadowCheck; text: i18n("Soft text shadow") }
        QQC2.CheckBox { id: artCheck; text: i18n("Show album artwork & track info") }
        QQC2.CheckBox { id: ctrlCheck; text: i18n("Reveal playback controls on hover") }

        Kirigami.Separator { Kirigami.FormData.isSection: true; Kirigami.FormData.label: i18n("Liquid Glass Optics") }
        QQC2.ComboBox {
            id: blurAlgoCombo
            Kirigami.FormData.label: i18n("Blur algorithm:")
            model: [i18n("Dual Kawase (fast, default)"), i18n("Gaussian (smooth half-res)")]
        }
        QQC2.SpinBox { id: blurSpin; Kirigami.FormData.label: i18n("Blur radius (px):"); from: 0; to: 64 }
        QQC2.Slider {
            id: tintSlider
            Kirigami.FormData.label: i18n("Glass tint opacity:")
            from: 0.0; to: 0.55; stepSize: 0.01
        }
        QQC2.SpinBox { id: refractSpin; Kirigami.FormData.label: i18n("Refraction scale:"); from: 0; to: 140 }
        QQC2.SpinBox { id: bevelSpin; Kirigami.FormData.label: i18n("Edge bevel width (px):"); from: 8; to: 90 }
        QQC2.SpinBox { id: iorSpin; Kirigami.FormData.label: i18n("IOR (×100):"); from: 100; to: 250; stepSize: 5 }
        QQC2.Slider {
            id: dispSlider
            Kirigami.FormData.label: i18n("Chromatic dispersion:")
            from: 0.0; to: 1.0; stepSize: 0.02
        }
        QQC2.SpinBox { id: specSpin; Kirigami.FormData.label: i18n("Specular highlight (%):"); from: 0; to: 100; stepSize: 5 }
        QQC2.SpinBox { id: radiusSpin; Kirigami.FormData.label: i18n("Corner radius (px):"); from: 4; to: 100 }
        QQC2.SpinBox { id: roundnessSpin; Kirigami.FormData.label: i18n("Squircle roundness (×10):"); from: 20; to: 100; stepSize: 5 }
        QQC2.CheckBox { id: realtimeCheck; text: i18n("Realtime refraction (for video/animated wallpapers)") }
        RowLayout {
            Kirigami.FormData.label: i18n("Wallpaper override:")
            QQC2.TextField {
                id: wallpaperField
                Layout.fillWidth: true
                placeholderText: i18n("Automatic (live Plasma wallpaper)")
            }
            QQC2.Button { text: i18n("Browse…"); onClicked: wpDialog.open() }
            QQC2.Button {
                icon.name: "edit-clear"
                visible: wallpaperField.text.length > 0
                onClicked: wallpaperField.text = ""
            }
        }
        QQC2.Label {
            wrapMode: Text.Wrap
            opacity: 0.72
            font.pixelSize: 11
            text: i18n("Multi-pass Dual Kawase / Gaussian + Snell-on-a-dome refraction samples your live KDE Plasma 6 wallpaper automatically — zero GPU cost at rest, never takes screenshots.")
        }
        QQC2.CheckBox { id: reducedCheck; text: i18n("Reduced-effects mode (low GPU)") }
        QQC2.SpinBox { id: panelWidthSpin; Kirigami.FormData.label: i18n("Panel max width (px):"); from: 120; to: 900 }
    }
}
