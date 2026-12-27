// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PlasmaComponents
import io.github.SurajHelloWorld.LyricGlass

PlasmoidItem {
    id: root

    // Completely transparent desktop container — no Plasma frame, border, or empty box!
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground

    readonly property bool isPanel: Plasmoid.formFactor === PlasmaCore.Types.Horizontal
                                 || Plasmoid.formFactor === PlasmaCore.Types.Vertical
    readonly property bool inEditMode: Plasmoid.containment && Plasmoid.containment.editMode

    LyricGlassController {
        id: ctrl
        enabled: Plasmoid.configuration.enabled
        detectionMode: Plasmoid.configuration.detectionMode
        pauseHideSeconds: Plasmoid.configuration.pauseHideSeconds
        hideBehaviorNoLyrics: Plasmoid.configuration.hideBehaviorNoLyrics
        offlineOnly: Plasmoid.configuration.offlineOnly
        allowLocalLyrics: Plasmoid.configuration.allowLocalLyrics
        preferWordSync: Plasmoid.configuration.preferWordSync
        globalOffsetMs: Plasmoid.configuration.globalOffsetMs
        cacheMaxMB: Plasmoid.configuration.cacheMaxMB
        cacheExpireDays: Plasmoid.configuration.cacheExpireDays
        allowlist: Plasmoid.configuration.allowlist.length > 0 ? Plasmoid.configuration.allowlist.split(",") : []
        blocklist: Plasmoid.configuration.blocklist.length > 0 ? Plasmoid.configuration.blocklist.split(",") : []
        enabledProviders: Plasmoid.configuration.enabledProviders.length > 0 ? Plasmoid.configuration.enabledProviders.split(",") : []
        Component.onCompleted: start()
    }

    // Native Plasma context menu actions
    Plasmoid.contextualActions: [
        PlasmaCore.Action {
            text: i18n("Refresh Lyrics")
            icon.name: "view-refresh"
            onTriggered: ctrl.refreshLyrics()
        },
        PlasmaCore.Action {
            text: i18n("Show Current Track Anyway")
            icon.name: "view-visible"
            onTriggered: ctrl.forceShowCurrentTrack()
        },
        PlasmaCore.Action {
            text: i18n("Hide Temporarily")
            icon.name: "view-hidden"
            onTriggered: ctrl.hideTemporarily()
        },
        PlasmaCore.Action {
            text: ctrl.lockedBusName.length > 0 ? i18n("Unlock Player") : i18n("Lock to Current Player")
            icon.name: ctrl.lockedBusName.length > 0 ? "object-unlocked" : "object-locked"
            onTriggered: ctrl.lockedBusName = ctrl.lockedBusName.length > 0 ? "" : ctrl.activeBusName
        }
    ]

    toolTipMainText: ctrl.visible ? ctrl.trackTitle : i18n("LyricGlass")
    toolTipSubText: ctrl.visible
        ? (ctrl.trackArtist + (ctrl.providerName.length > 0 ? " · " + ctrl.providerName : ""))
        : i18n("Waiting for music")

    // Panel single-line representation (keep root Item visible so Plasma panel geometry stays stable).
    compactRepresentation: Item {
        Layout.maximumWidth: Plasmoid.configuration.panelMaxWidth
        Layout.preferredWidth: (ctrl.visible || root.inEditMode) ? Math.min(Plasmoid.configuration.panelMaxWidth, panelLabel.implicitWidth + 26) : 0
        Layout.fillHeight: true

        RowLayout {
            anchors.fill: parent
            anchors.margins: 4
            spacing: 6
            visible: ctrl.visible || root.inEditMode
            Rectangle {
                width: 6; height: 6; radius: 3
                color: ctrl.accentColor
                visible: ctrl.playing
            }
            PlasmaComponents.Label {
                id: panelLabel
                Layout.fillWidth: true
                elide: Text.ElideRight
                font.weight: Font.DemiBold
                text: {
                    if (ctrl.activeLineIndex >= 0 && ctrl.activeLineIndex < ctrl.lines.length)
                        return ctrl.lines[ctrl.activeLineIndex].text;
                    return ctrl.visible ? ctrl.trackTitle : (root.inEditMode ? i18n("LyricGlass") : "");
                }
            }
        }
        MouseArea {
            anchors.fill: parent
            onClicked: root.expanded = !root.expanded
        }
    }

    // Desktop & Panel-popup full representation
    fullRepresentation: Item {
        id: fullRoot
        implicitWidth: Plasmoid.configuration.layoutMode === 2 ? 480 : 600
        implicitHeight: Plasmoid.configuration.layoutMode === 2 ? 96
                      : Plasmoid.configuration.layoutMode === 3 ? 380 : 250

        readonly property int layoutMode: Plasmoid.configuration.layoutMode // 0=Floating, 1=LiquidGlass, 2=Compact, 3=Expanded
        readonly property bool useGlass: layoutMode === 1 || layoutMode === 3
        readonly property bool activeVisible: ctrl.visible || root.inEditMode

        onActiveVisibleChanged: if (activeVisible) ctrl.refreshWallpaper()

        opacity: !activeVisible ? 0.0 : (ctrl.dimmed ? 0.56 : 1.0)
        scale: activeVisible ? 1.0 : 0.96
        Behavior on opacity { enabled: !Plasmoid.configuration.reducedMotion; NumberAnimation { duration: 380; easing.type: Easing.OutCubic } }
        Behavior on scale { enabled: !Plasmoid.configuration.reducedMotion; NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }

        HoverHandler { id: hoverHandler }

        // Track pointer relative to widget for interactive Fresnel specular reflection
        MouseArea {
            id: ptrTracker
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.NoButton
            visible: fullRoot.useGlass && fullRoot.activeVisible
        }

        GlassSurface {
            anchors.fill: parent
            visible: fullRoot.useGlass && fullRoot.activeVisible
            wallpaperPath: ctrl.wallpaperPath
            accentColor: Plasmoid.configuration.colorSchemeMode === 1 ? Kirigami.Theme.highlightColor
                       : Plasmoid.configuration.colorSchemeMode === 2 ? "#ffffff"
                       : Plasmoid.configuration.colorSchemeMode === 3 ? "#cbd5e1"
                       : ctrl.accentColor
            cornerRadius: Plasmoid.configuration.cornerRadius
            bevelWidth: Plasmoid.configuration.bevelWidth
            refractionStrength: Plasmoid.configuration.refractionStrength
            dispersionStrength: Plasmoid.configuration.dispersionStrength
            blurStrength: Plasmoid.configuration.blurStrength
            tintOpacity: Plasmoid.configuration.glassTintOpacity
            reducedEffects: Plasmoid.configuration.reducedEffects
            trackDragPosition: root.inEditMode
            lightNorm: Qt.point(
                ptrTracker.containsMouse ? ptrTracker.mouseX / Math.max(1, width) : 0.35,
                ptrTracker.containsMouse ? ptrTracker.mouseY / Math.max(1, height) : 0.25
            )
        }

        // Subtle Edit Mode discoverability frame (invisible during normal use!)
        Rectangle {
            anchors.fill: parent
            visible: root.inEditMode && !ctrl.visible
            radius: Plasmoid.configuration.cornerRadius
            color: Qt.rgba(0.24, 0.68, 0.91, 0.08)
            border.width: 1
            border.color: Qt.rgba(0.24, 0.68, 0.91, 0.72)
            PlasmaComponents.Label {
                anchors.centerIn: parent
                text: i18n("LyricGlass · Hidden until music plays")
                opacity: 0.85
            }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: fullRoot.useGlass ? 20 : 8
            spacing: 8
            visible: fullRoot.activeVisible && ctrl.visible

            // Optional artwork & track metadata header
            RowLayout {
                Layout.fillWidth: true
                visible: fullRoot.useGlass && Plasmoid.configuration.showArtwork
                spacing: 12

                Image {
                    readonly property int sz: fullRoot.layoutMode === 3 ? 46 : 36
                    Layout.preferredWidth: sz
                    Layout.preferredHeight: sz
                    Layout.minimumWidth: sz
                    Layout.maximumWidth: sz
                    Layout.minimumHeight: sz
                    Layout.maximumHeight: sz
                    source: ctrl.artUrl
                    sourceSize: Qt.size(sz * 2, sz * 2)
                    fillMode: Image.PreserveAspectCrop
                    visible: ctrl.artUrl.length > 0
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1
                    PlasmaComponents.Label {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        font.weight: Font.Bold
                        text: ctrl.trackTitle
                    }
                    PlasmaComponents.Label {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        opacity: 0.68
                        font.pixelSize: 12
                        text: ctrl.trackArtist + (ctrl.providerName.length > 0 ? " · " + ctrl.providerName : "")
                    }
                }
            }

            // Synchronized lyrics viewport
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true

                ListView {
                    id: lyricsList
                    anchors.fill: parent
                    visible: ctrl.hasLyrics
                    model: ctrl.lines
                    spacing: 4
                    interactive: true
                    highlightRangeMode: ListView.StrictlyEnforceRange
                    preferredHighlightBegin: height * 0.34
                    preferredHighlightEnd: height * 0.66
                    highlightMoveDuration: Plasmoid.configuration.reducedMotion ? 0 : Plasmoid.configuration.scrollDurationMs
                    currentIndex: ctrl.activeLineIndex >= 0 ? ctrl.activeLineIndex : 0

                    delegate: LyricRow {
                        width: lyricsList.width
                        lineData: modelData
                        positionMs: ctrl.positionMs
                        isActive: index === ctrl.activeLineIndex
                        distanceFromActive: Math.abs(index - Math.max(0, ctrl.activeLineIndex))
                        wordHighlightEnabled: Plasmoid.configuration.wordHighlightEnabled
                        showShadow: Plasmoid.configuration.showTextShadow
                        fontFamily: Plasmoid.configuration.fontFamily
                        fontSize: Plasmoid.configuration.fontSize
                        fontWeight: Plasmoid.configuration.fontWeight
                        textAlign: Plasmoid.configuration.textAlignment === 0 ? Text.AlignLeft
                                 : Plasmoid.configuration.textAlignment === 2 ? Text.AlignRight
                                 : Text.AlignHCenter
                        reducedMotion: Plasmoid.configuration.reducedMotion
                        onClicked: function(ms) { ctrl.seekToMs(ms); }
                    }
                }

                WaveLoader {
                    anchors.centerIn: parent
                    active: ctrl.loading && Plasmoid.configuration.showLoadingAnimation
                    accentColor: ctrl.accentColor
                }
            }

            // Minimal hover-revealed transport & offset controls
            HoverControls {
                Layout.fillWidth: true
                controller: ctrl
                visible: Plasmoid.configuration.showControlsOnHover
                opacity: (hoverHandler.hovered || fullRoot.layoutMode === 3) ? 1.0 : 0.0
                Behavior on opacity { enabled: !Plasmoid.configuration.reducedMotion; NumberAnimation { duration: 220 } }
            }
        }
    }
}
