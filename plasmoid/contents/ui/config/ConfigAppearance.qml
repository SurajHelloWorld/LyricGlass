// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import QtQuick.Dialogs as Dialogs
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    property alias cfg_layoutMode: layoutCombo.currentIndex
    property alias cfg_fontStyleMode: fontStyleCombo.currentIndex
    property alias cfg_fontFamily: fontField.text
    property alias cfg_customFontFile: fontFileField.text
    property alias cfg_fontSize: sizeSpin.value
    property alias cfg_fontWeight: weightCombo.currentWeight
    property alias cfg_letterSpacingTenths: trackingSpin.value
    property alias cfg_textAlignment: alignCombo.currentIndex
    property alias cfg_compactShowNextLine: compactNextCheck.checked
    property alias cfg_compactUseGlass: compactGlassCheck.checked
    property alias cfg_showTextShadow: shadowCheck.checked
    property alias cfg_showArtwork: artCheck.checked
    property alias cfg_showControlsOnHover: ctrlCheck.checked
    property alias cfg_colorSchemeMode: colorCombo.currentIndex
    property alias cfg_customAccentColor: customColorField.text
    property alias cfg_customTextColor: customTextField.text
    property alias cfg_inactiveOpacityPct: inactiveOpacitySpin.value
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
    property alias cfg_glassBrightnessPct: brightnessSpin.value
    property alias cfg_glassSaturationPct: saturationSpin.value
    property alias cfg_glassContrastPct: contrastSpin.value
    property alias cfg_cornerRadius: radiusSpin.value
    property alias cfg_reducedEffects: reducedCheck.checked
    property alias cfg_panelMaxWidth: panelWidthSpin.value

    Dialogs.FileDialog {
        id: wpDialog
        title: i18n("Select Wallpaper Image for Liquid Glass Refraction")
        nameFilters: [i18n("Images (*.png *.jpg *.jpeg *.webp *.avif)")]
        onAccepted: wallpaperField.text = selectedFile.toString()
    }

    Dialogs.FileDialog {
        id: fontDialog
        title: i18n("Select Local Font File (e.g. SF-Pro-Display-Bold.ttf)")
        nameFilters: [i18n("Font files (*.ttf *.otf *.ttc)")]
        onAccepted: fontFileField.text = selectedFile.toString()
    }

    Kirigami.FormLayout {
        Kirigami.Separator { Kirigami.FormData.isSection: true; Kirigami.FormData.label: i18n("Layout") }
        QQC2.ComboBox {
            id: layoutCombo
            Kirigami.FormData.label: i18n("Layout mode:")
            model: [
                i18n("Floating Lyrics (pure wallpaper)"),
                i18n("Liquid Glass (frosted card + mini art)"),
                i18n("Compact (single-line bar)"),
                i18n("Expanded (full card + progress bar)")
            ]
        }
        QQC2.CheckBox {
            id: compactNextCheck
            visible: layoutCombo.currentIndex === 2
            text: i18n("Show upcoming second line in Compact mode")
        }
        QQC2.CheckBox {
            id: compactGlassCheck
            visible: layoutCombo.currentIndex === 2
            text: i18n("Use Liquid Glass pill in Compact mode")
        }
        QQC2.CheckBox { id: artCheck; visible: layoutCombo.currentIndex === 1 || layoutCombo.currentIndex === 3; text: i18n("Show album artwork & track info") }
        QQC2.CheckBox { id: ctrlCheck; text: i18n("Reveal playback controls on hover") }
        QQC2.SpinBox { id: panelWidthSpin; Kirigami.FormData.label: i18n("Panel max width (px):"); from: 120; to: 900 }

        Kirigami.Separator { Kirigami.FormData.isSection: true; Kirigami.FormData.label: i18n("Typography & Multilingual Fonts") }
        QQC2.ComboBox {
            id: fontStyleCombo
            Kirigami.FormData.label: i18n("Font style:")
            model: [
                i18n("Modern Sans (SF Pro / Inter / Manrope)"),
                i18n("Rounded Soft (SF Rounded / Nunito / Quicksand)"),
                i18n("Editorial Serif (Newsreader / Lora / Playfair)"),
                i18n("System Default"),
                i18n("Custom Font"),
                i18n("Stylized Display (Syne / Sora / Space Grotesk)"),
                i18n("Editorial Italic Serif (Album Liner Notes)")
            ]
        }
        QQC2.TextField {
            id: fontField
            visible: fontStyleCombo.currentIndex === 4
            Kirigami.FormData.label: i18n("Custom font family:")
            placeholderText: i18n("e.g. SF Pro Display, Inter, Manrope")
        }
        RowLayout {
            Kirigami.FormData.label: i18n("Local font file:")
            QQC2.TextField {
                id: fontFileField
                Layout.fillWidth: true
                placeholderText: i18n("Optional .ttf/.otf (e.g. SF-Pro-Display-Bold.ttf)")
            }
            QQC2.Button { text: i18n("Browse…"); onClicked: fontDialog.open() }
            QQC2.Button {
                icon.name: "edit-clear"
                visible: fontFileField.text.length > 0
                onClicked: fontFileField.text = ""
            }
        }
        QQC2.SpinBox { id: sizeSpin; Kirigami.FormData.label: i18n("Font size (px):"); from: 14; to: 64 }
        QQC2.SpinBox {
            id: trackingSpin
            Kirigami.FormData.label: i18n("Letter spacing (×0.1 px):")
            from: -20; to: 40; stepSize: 1
        }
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
        QQC2.Label {
            wrapMode: Text.Wrap
            opacity: 0.72
            font.pixelSize: 11
            text: i18n("Hindi (Devanagari), Punjabi (Gurmukhi), and Urdu automatically use native shaping (Text.NativeRendering), dedicated installed script fonts, and zero letter-spacing adjustment.")
        }

        Kirigami.Separator { Kirigami.FormData.isSection: true; Kirigami.FormData.label: i18n("Color Palette") }
        QQC2.ComboBox {
            id: colorCombo
            Kirigami.FormData.label: i18n("Palette preset:")
            model: [
                i18n("KDE Accent Color"),
                i18n("Pure White Glass"),
                i18n("Monochrome / Neutral"),
                i18n("Warm Amber"),
                i18n("Cool Ice"),
                i18n("Midnight Dark"),
                i18n("Custom Colors")
            ]
        }
        QQC2.TextField {
            id: customColorField
            visible: colorCombo.currentIndex === 6
            Kirigami.FormData.label: i18n("Glass tint (hex):")
            placeholderText: "#5cd6d0"
        }
        QQC2.TextField {
            id: customTextField
            visible: colorCombo.currentIndex === 6
            Kirigami.FormData.label: i18n("Lyric text (hex):")
            placeholderText: "#ffffff"
        }
        QQC2.SpinBox {
            id: inactiveOpacitySpin
            Kirigami.FormData.label: i18n("Inactive line opacity (%):")
            from: 15; to: 90; stepSize: 5
        }

        Kirigami.Separator { Kirigami.FormData.isSection: true; Kirigami.FormData.label: i18n("Liquid Glass Optics & Adjustments") }
        QQC2.ComboBox {
            id: blurAlgoCombo
            Kirigami.FormData.label: i18n("Blur algorithm:")
            model: [
                i18n("Dual Kawase (fast, default)"),
                i18n("Gaussian (half-res, balanced)"),
                i18n("Gaussian (full-res, crispest)")
            ]
        }
        QQC2.SpinBox { id: blurSpin; Kirigami.FormData.label: i18n("Blur radius (px):"); from: 0; to: 64 }
        QQC2.SpinBox { id: brightnessSpin; Kirigami.FormData.label: i18n("Glass brightness (%):"); from: 40; to: 160; stepSize: 5 }
        QQC2.SpinBox { id: saturationSpin; Kirigami.FormData.label: i18n("Glass vibrancy / saturation (%):"); from: 0; to: 200; stepSize: 5 }
        QQC2.SpinBox { id: contrastSpin; Kirigami.FormData.label: i18n("Glass contrast (%):"); from: 50; to: 160; stepSize: 5 }
        QQC2.Slider {
            id: tintSlider
            Kirigami.FormData.label: i18n("Glass tint opacity:")
            from: 0.0; to: 0.65; stepSize: 0.01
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
        QQC2.CheckBox { id: realtimeCheck; text: i18n("Always force realtime refraction (video/animated wallpapers auto-enable)") }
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
        QQC2.CheckBox { id: reducedCheck; text: i18n("Reduced-effects mode (low GPU)") }
    }
}
