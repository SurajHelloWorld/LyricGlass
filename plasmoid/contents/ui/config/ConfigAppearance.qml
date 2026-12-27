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
    property alias cfg_dispersionStrength: dispSpin.value
    property alias cfg_bevelWidth: bevelSpin.value
    property alias cfg_blurStrength: blurSpin.value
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
        QQC2.TextField { id: fontField; Kirigami.FormData.label: i18n("Font family:"); placeholderText: i18n("System default (e.g. Inter)") }
        QQC2.SpinBox { id: sizeSpin; Kirigami.FormData.label: i18n("Font size (px):"); from: 12; to: 64 }
        QQC2.ComboBox {
            id: weightCombo
            Kirigami.FormData.label: i18n("Font weight:")
            property int currentWeight: Font.Bold
            readonly property var weightMap: [Font.Normal, Font.DemiBold, Font.Bold, Font.ExtraBold]
            model: [i18n("Regular"), i18n("DemiBold"), i18n("Bold (default)"), i18n("ExtraBold")]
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
                currentIndex = idx >= 0 ? idx : 2;
            }
        }
        QQC2.ComboBox { id: alignCombo; Kirigami.FormData.label: i18n("Alignment:"); model: [i18n("Left"), i18n("Center"), i18n("Right")] }
        QQC2.CheckBox { id: shadowCheck; text: i18n("Text shadow") }
        QQC2.CheckBox { id: artCheck; text: i18n("Show album artwork & track info") }
        QQC2.CheckBox { id: ctrlCheck; text: i18n("Reveal playback controls on hover") }

        Kirigami.Separator { Kirigami.FormData.isSection: true; Kirigami.FormData.label: i18n("Liquid Glass Optics") }
        RowLayout {
            Kirigami.FormData.label: i18n("Wallpaper texture:")
            QQC2.TextField {
                id: wallpaperField
                Layout.fillWidth: true
                placeholderText: i18n("Optional local image for true refraction")
            }
            QQC2.Button {
                text: i18n("Browse…")
                onClicked: wpDialog.open()
            }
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
            text: i18n("LyricGlass automatically refracts your live KDE Plasma 6 desktop wallpaper. Select an image only if you want to override it. Never takes screenshots.")
        }
        QQC2.Slider {
            id: tintSlider
            Kirigami.FormData.label: i18n("Glass tint opacity:")
            from: 0.0; to: 0.55; stepSize: 0.01
        }
        QQC2.SpinBox { id: refractSpin; Kirigami.FormData.label: i18n("Refraction strength:"); from: 0; to: 60 }
        QQC2.SpinBox { id: dispSpin; Kirigami.FormData.label: i18n("Chromatic dispersion:"); from: 0; to: 10 }
        QQC2.SpinBox { id: bevelSpin; Kirigami.FormData.label: i18n("Bevel width (px):"); from: 12; to: 90 }
        QQC2.SpinBox { id: blurSpin; Kirigami.FormData.label: i18n("Interior blur:"); from: 0; to: 24 }
        QQC2.SpinBox { id: radiusSpin; Kirigami.FormData.label: i18n("Corner radius (px):"); from: 4; to: 56 }
        QQC2.CheckBox { id: reducedCheck; text: i18n("Reduced-effects mode (low GPU)") }
        QQC2.SpinBox { id: panelWidthSpin; Kirigami.FormData.label: i18n("Panel max width (px):"); from: 120; to: 900 }
    }
}
