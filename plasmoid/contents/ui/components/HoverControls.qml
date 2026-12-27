// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents

RowLayout {
    id: root
    property bool playing: false
    property bool canGoPrevious: false
    property bool canPlayPause: false
    property bool canGoNext: false
    property int trackOffsetMs: 0

    signal previousClicked()
    signal playPauseClicked()
    signal nextClicked()
    signal refreshClicked()
    signal adjustOffset(int deltaMs)
    signal resetOffset()

    spacing: 6

    PlasmaComponents.ToolButton {
        icon.name: "media-skip-backward"
        enabled: root.canGoPrevious
        onClicked: root.previousClicked()
    }
    PlasmaComponents.ToolButton {
        icon.name: root.playing ? "media-playback-pause" : "media-playback-start"
        enabled: root.canPlayPause
        onClicked: root.playPauseClicked()
    }
    PlasmaComponents.ToolButton {
        icon.name: "media-skip-forward"
        enabled: root.canGoNext
        onClicked: root.nextClicked()
    }
    Item { Layout.fillWidth: true }
    PlasmaComponents.ToolButton {
        icon.name: "view-refresh"
        PlasmaComponents.ToolTip.text: i18n("Refresh lyrics")
        PlasmaComponents.ToolTip.visible: hovered
        onClicked: root.refreshClicked()
    }
    PlasmaComponents.ToolButton {
        icon.name: "configure"
        PlasmaComponents.ToolTip.text: i18n("Sync offset: %1 ms", root.trackOffsetMs)
        PlasmaComponents.ToolTip.visible: hovered
        onClicked: offsetMenu.open()
    }

    PlasmaComponents.Menu {
        id: offsetMenu
        PlasmaComponents.MenuItem { text: i18n("Earlier (-200 ms)"); onTriggered: root.adjustOffset(-200) }
        PlasmaComponents.MenuItem { text: i18n("Earlier (-50 ms)"); onTriggered: root.adjustOffset(-50) }
        PlasmaComponents.MenuItem { text: i18n("Reset offset"); onTriggered: root.resetOffset() }
        PlasmaComponents.MenuItem { text: i18n("Later (+50 ms)"); onTriggered: root.adjustOffset(50) }
        PlasmaComponents.MenuItem { text: i18n("Later (+200 ms)"); onTriggered: root.adjustOffset(200) }
    }
}
