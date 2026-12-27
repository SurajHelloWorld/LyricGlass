// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents

RowLayout {
    id: root
    property var controller
    spacing: 6

    PlasmaComponents.ToolButton {
        icon.name: "media-skip-backward"
        enabled: controller.canGoPrevious
        onClicked: controller.previousTrack()
    }
    PlasmaComponents.ToolButton {
        icon.name: controller.playing ? "media-playback-pause" : "media-playback-start"
        enabled: controller.canPlayPause
        onClicked: controller.playPause()
    }
    PlasmaComponents.ToolButton {
        icon.name: "media-skip-forward"
        enabled: controller.canGoNext
        onClicked: controller.nextTrack()
    }
    Item { Layout.fillWidth: true }
    PlasmaComponents.ToolButton {
        icon.name: "view-refresh"
        PlasmaComponents.ToolTip.text: i18n("Refresh lyrics")
        PlasmaComponents.ToolTip.visible: hovered
        onClicked: controller.refreshLyrics()
    }
    PlasmaComponents.ToolButton {
        icon.name: "configure"
        PlasmaComponents.ToolTip.text: i18n("Sync offset: %1 ms", controller.trackOffsetMs)
        PlasmaComponents.ToolTip.visible: hovered
        onClicked: offsetMenu.open()
    }

    PlasmaComponents.Menu {
        id: offsetMenu
        PlasmaComponents.MenuItem { text: i18n("Earlier (-200 ms)"); onTriggered: controller.trackOffsetMs -= 200 }
        PlasmaComponents.MenuItem { text: i18n("Earlier (-50 ms)"); onTriggered: controller.trackOffsetMs -= 50 }
        PlasmaComponents.MenuItem { text: i18n("Reset offset"); onTriggered: controller.trackOffsetMs = 0 }
        PlasmaComponents.MenuItem { text: i18n("Later (+50 ms)"); onTriggered: controller.trackOffsetMs += 50 }
        PlasmaComponents.MenuItem { text: i18n("Later (+200 ms)"); onTriggered: controller.trackOffsetMs += 200 }
    }
}
