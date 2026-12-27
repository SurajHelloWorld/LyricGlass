// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 SurajHelloWorld
// 7-bar framerate-independent VSync waveform loader inspired by Gapless-Enhanced (GPL-3.0).
import QtQuick

Row {
    id: root
    property bool active: false
    property color accentColor: "#5cd6d0"
    property real phase: 0

    spacing: 6
    visible: active

    FrameAnimation {
        running: root.active
        onTriggered: root.phase += Math.min(0.05, frameTime) * 5.8
    }

    Repeater {
        model: 7
        Rectangle {
            readonly property int rel: index - 3
            readonly property real pulse: 0.5 + 0.5 * Math.cos(root.phase - rel * 0.82)
            width: 4.5
            height: 6 + (24 - 4 * Math.abs(rel)) * pulse
            radius: width / 2
            color: root.accentColor
            opacity: 0.35 + pulse * 0.60
            anchors.verticalCenter: parent.verticalCenter
        }
    }
}
